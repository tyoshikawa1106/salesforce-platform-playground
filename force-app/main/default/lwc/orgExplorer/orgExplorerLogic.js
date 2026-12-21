import { createDiagnosticDetails } from 'c/lwcDiagnosticUtils';

// 異体字や結合文字を含む名前も、カード間で同じ書記素境界を使う。
const initialsSegmenter = new Intl.Segmenter('ja', { granularity: 'grapheme' });

/**
 * 組織図データの初期化
 */
export function createGraph() {
    // 個人情報を永続領域へ保存しない状態を返す。
    return { nodes: {}, selectedKey: '' };
}

/**
 * 階層ページのノード抽出
 */
export function structurePageNodes(response) {
    // 過去の全ノードをコピーせず現在のページだけを変換
    const nodes = {};
    // 応答ページの各ノードへ同じページの集計情報を対応付ける。
    response.nodes.forEach((node) => {
        // 未集計の人数をゼロと推定しない。
        const memberCount = response.memberCounts?.[node.recordId];
        // 同じページで可視確認した所属ロールだけをカードへ対応させる。
        const role = response.cardRoles?.[node.recordId];
        // 構造以外の応答へカード専用の関連先を混入させない。
        nodes[node.key] = { ...node, memberCount, role };
    });
    // 元の応答や取得済み索引を変更しない。
    return nodes;
}

/**
 * 階層ページからの組織図作成
 */
export function createStructureGraph(index, rootId, kind = 'ROLE') {
    // 未指定の起点で複数の最上位ロールとその親子関係を保持
    if (!rootId)
        // 起点が未選択でも候補用のノード情報を維持
        return { ...createGraph(), nodes: { ...index } };
    // 起点が削除・非可視なら別の枝へ切り替えない。
    const root = index[`${kind}:${rootId}`];
    // 非表示の起点から別の枝を組み立てない。
    if (!root)
        // 指定された起点が参照できない場合はグラフを作らない
        return null;
    // 親の列挙を一度で終え、深さに比例した再検索を避ける。
    const children = new Map();
    // 全体を一度だけ走査して親ごとの子を索引化する。
    Object.values(index).forEach((node) => {
        // 同じ親に属する兄弟を同じ配列へまとめる。
        const siblings = children.get(node.parentKey) || [];
        // 現在の子ノードの識別子を索引へ追加
        siblings.push(node.key);
        // 後続の兄弟も同じ索引を参照できるよう保持
        children.set(node.parentKey, siblings);
    });
    // 他の枝の名前や人数は表示用キャッシュへ残さない。
    const nodes = {};
    // 選択した起点から配下だけを順に探索する。
    const queue = [root.key];
    // 循環や重複で同じノードを再探索しない。
    const seen = new Set(queue);
    // 追加された配下も末尾まで順次処理
    for (let position = 0; position < queue.length; position += 1) {
        // 今回の探索対象をキューから確定
        const key = queue[position];
        // 起点の親だけを切り離し、配下の接続は維持
        nodes[key] = key === root.key ? { ...root, parentKey: '' } : index[key];
        // 循環した入力でも有限回で完了する。
        (children.get(key) || []).forEach((childKey) => {
            // 未処理の子だけを次の探索対象へ追加
            if (!seen.has(childKey)) {
                // 追加時点で訪問済みにして重複を防ぐ。
                seen.add(childKey);
                // 配下の探索を再帰ではなくキューで継続する。
                queue.push(childKey);
            }
        });
    }
    // 組織図の表示対象を部分木へ限定する。
    return { ...createGraph(), nodes, isSubtree: Boolean(index[root.parentKey]) };
}

/**
 * 起点候補の表示データ
 */
export function lookupCandidate(node) {
    // 非公開値が入力へ混在しても参照状態を優先する。
    const department = node.departmentState === 'VALUE' ? node.department : '';
    // 未登録や参照不能の役職を補足表示へ変換しない。
    const title = node.titleState === 'VALUE' ? node.title : '';
    // 未入力候補と氏名検索で同じ表示契約を使用
    return { targetId: node.recordId, label: node.label, description: [department, title].filter(Boolean).join(' • ') };
}

/**
 * ロール階層一覧
 */
export function roleHierarchyView(nodes, targetId, direction = 'children') {
    // 上司モードのユーザーをロールとして公開しない。
    const root = nodes[`ROLE:${targetId}`];
    // 解除済みまたは非表示のロールでは階層を作らない。
    if (!root || root.kind !== 'ROLE')
        // ロール以外の起点を階層選択から除外
        return null;
    // 参照可能なロールだけを候補と集計の共通母集団にする。
    const roles = Object.values(nodes).filter((node) => node.kind === 'ROLE');
    // 行ごとに全体を再走査せず直下件数を一度で集計
    const childCounts = new Map();
    // 孫以下は直接所属する親の件数にだけ加える。
    roles.forEach((node) => {
        // 自己参照を下位ロールへ数えない。
        if (node.parentKey && node.parentKey !== node.key)
            // 親キーごとに直下のノード数を集計
            childCounts.set(node.parentKey, (childCounts.get(node.parentKey) || 0) + 1);
    });
    // 孫以下や別の枝を含めず、名称とIDで順序を固定
    const children = roles
        .filter(
            (node) =>
                node.key !== root.key &&
                (direction === 'parent' ? node.key === root.parentKey : node.parentKey === root.key)
        )
        .sort(
            (left, right) => left.label.localeCompare(right.label, 'ja') || left.recordId.localeCompare(right.recordId)
        )
        .map((node) => ({
            key: node.key,
            label: node.label,
            selectLabel: `${node.label}を選択`,
            // 未集計の人数をゼロと見なさず、カードと同じ参照可能な人数を表示
            summary: `メンバー ${Number.isInteger(node.memberCount) ? `${node.memberCount}人` : '—'} ｜ 下位ロール ${childCounts.get(node.key) || 0}件`
        }));
    // 一覧の有無を描画時に再計算しない。
    return {
        rootLabel: root.label,
        children,
        hasChildren: children.length > 0,
        listLabel: direction === 'parent' ? '上位ロール' : '下位ロール',
        emptyMessage: direction === 'parent' ? '参照できる上位ロールはありません。' : '直下の下位ロールはありません。'
    };
}

/**
 * 上司階層順の候補一覧
 */
export function managerBrowseCandidates(index) {
    /**
     * ノードの並べ替え
     */
    const compareNodes = (left, right) =>
        left.label.localeCompare(right.label, 'ja') || left.key.localeCompare(right.key);
    // 構造へ混在したロールを上司候補として扱わない。
    const nodes = Object.values(index).filter((node) => node.kind === 'USER');
    // 参照できない親は現在の表示条件における最上位として扱う。
    const keys = new Set(nodes.map((node) => node.key));
    // 階層ごとの候補を一度の走査で組み立てる。
    const children = new Map();
    // 最上位から幅優先で候補を列挙する。
    const queue = [];
    // 各上司を最上位か直属候補へ一度だけ分類
    nodes.forEach((node) => {
        // 自己参照も上位候補の探索を妨げないよう独立させる。
        if (!keys.has(node.parentKey) || node.parentKey === node.key) {
            // 参照可能な親がない上司を探索の開始点にする。
            queue.push(node);
        } else {
            // 同じ上司の配下を氏名順のまま保持
            const siblings = children.get(node.parentKey) || [];
            // 同じ上司の直属候補をまとめて保持
            siblings.push(node);
            // 以後の直属候補も同じ配列へ統合する。
            children.set(node.parentKey, siblings);
        }
    });
    // 上限超過の有無だけを判定できる件数まで取り出す。
    const candidates = [];
    // 最上位の同じ階層から氏名順で探索を開始
    let level = queue.sort(compareNodes);
    // 深さにかかわらず候補上限で探索を止める。
    while (level.length && candidates.length < 21) {
        // 次の階層は親をまたいで氏名順に並べる。
        const next = [];
        // 同じ階層の候補を順序どおり公開する。
        for (const node of level) {
            // 現在階層を下位の上司より先に候補へ追加
            candidates.push(lookupCandidate(node));
            // 上限超過を確認できたら余分な子孫を探索しない。
            if (candidates.length === 21)
                // 追加候補の有無が判明した時点で探索を終了
                break;
            // 各ユーザーは一つの親に属するため重複追加しない。
            next.push(...(children.get(node.key) || []));
        }
        // 次の階層も氏名とIDで表示順を固定
        level = next.sort(compareNodes);
    }
    // 画面へ保持する候補数を制限し、続きは氏名入力で検索
    return { results: candidates.slice(0, 20), hasMore: candidates.length > 20 };
}

/**
 * 公開状態に応じた項目の表示値
 */
export function fieldText(value, state) {
    // 権限不足を未登録と同一視しない。
    if (state === 'UNAVAILABLE') {
        // 参照不能の固定表示を返す。
        return '参照権限なし';
    }
    // 空値だけを未登録として扱う。
    return state === 'VALUE' && value ? value : '未登録';
}

/**
 * カードの選択状態
 */
function cardSelection(row, selected) {
    // 座標や所属情報を含めず、選択に依存する値だけを返す。
    return {
        selected,
        cardClass: 'c-card slds-scrollable_none' + (selected ? ' c-selected' : ''),
        ariaLabel: `${row.label} ${row.status}${row.memberCountText ? ` ${row.memberCountText}` : ''}${selected ? ' 選択中' : ''}`
    };
}

/**
 * 選択カードの表示更新
 */
export function selectView(model, selectedKey) {
    // 同じ選択では表示モデル自体も再利用
    let changed = false;
    // 新旧の選択カードだけを更新し、他のカードの参照を維持
    const rows = model.rows.map((row) => {
        // 選択の対象は現在表示されているカードに限定する。
        const selected = row.key === selectedKey;
        // 選択状態が変わらない行は子部品へ渡す値を作り直さない。
        if (row.selected === selected)
            // 選択状態が同じ行は再生成せず再利用
            return row;
        // 再描画が必要な行があることを記録
        changed = true;
        // 配置済みの座標と情報はそのまま引き継ぐ。
        return { ...row, ...cardSelection(row, selected) };
    });
    // 線・寸法・件数は構造の更新時だけ変わる。
    return changed ? { ...model, rows } : model;
}

/**
 * ロール・上司階層の右方向の親子配置
 */
function hierarchyLayout(keys, roots, children, cardWidth, cardHeight, isSubtree) {
    // ノード別の描画位置を管理
    const positions = new Map();
    // 階層ごとの囲み枠を保持
    const frames = [];
    // 枠とカードの間隔を確保
    const padding = 24;
    // 描画領域の外周に余白を設定
    const outerMargin = 16;
    // 最初の枠を左端の余白に配置
    let frameX = outerMargin;
    // 図の最小幅を確保
    let width = 600;
    // 図の最小高を確保
    let height = 420;
    // 可視の最上位を先に置き、親子関係が循環した孤立ノードも一度だけ配置する。
    for (const root of [...roots, ...keys]) {
        // 配置済みの起点を除外
        if (positions.has(root))
            // 配置済みの枝は再走査を省略
            continue;
        // 起点を最上位として階層の走査を開始
        const stack = [{ key: root, depth: 0 }];
        // 枠の左端から先頭列の位置を算出
        const columnX = frameX + padding;
        // 外周と枠の余白から先頭行を決定
        const top = outerMargin + padding;
        // 最初のカードを上端に配置
        let y = top;
        // 先頭行を階層変化の比較対象から除外
        let previousDepth = -1;
        // 先頭列を枠の右端計算の基準に設定
        let right = columnX;
        // 深さ優先で最初の子を親と同じ行に置き、兄弟に戻ると次の行へ移る。
        while (stack.length) {
            // 次に配置するノードと階層を取得
            const { key, depth } = stack.pop();
            // 同じノードの重複配置を防止
            if (positions.has(key))
                // 同じノードを別の位置に重複配置しない
                continue;
            // 全体表示では最上位直下の枝同士に広い間隔を取る。
            if (depth <= previousDepth)
                // 階層の深さに応じた縦の余白を確保
                y += cardHeight + (depth === 1 && !isSubtree ? 32 : 16);
            // 次のノードとの段差判定に現在の深さを保持
            previousDepth = depth;
            // 階層の深さに合わせてカードを右に配置
            const x = columnX + depth * (cardWidth + 80);
            // ノードごとの座標と深さを描画用に登録
            positions.set(key, { x, y, depth });
            // 最も右にあるカードの端まで幅を拡張
            right = Math.max(right, x + cardWidth);
            // 下位のノードを取得
            const siblings = children.get(key);
            // 取り出すときに元の順序になるよう兄弟を逆順に登録
            for (let index = siblings.length - 1; index >= 0; index -= 1)
                stack.push({ key: siblings[index], depth: depth + 1 });
        }
        // 最上位と全配下のカードから上下左右に同じ余白を取り、枠を含む描画範囲を確定する。
        const frame = {
            key: root,
            x: frameX,
            y: outerMargin,
            width: right - columnX + padding * 2,
            height: y - top + cardHeight + padding * 2
        };
        // 枝を囲む枠を描画対象に追加
        frames.push(frame);
        // 右端の枠と外側の余白を収める幅を確保
        width = Math.max(width, frame.x + frame.width + outerMargin);
        // 下端の枠と外側の余白を収める高さを確保
        height = Math.max(height, frame.y + frame.height + outerMargin);
        // 枠線の間を32px空けて次の最上位を配置する。
        frameX += frame.width + 32;
    }
    // 配置結果と必要な描画領域を返却
    return { positions, frames, width, height };
}

/**
 * 組織図の配置と表示データ
 */
export function buildView(graph, mode, fieldLabels = {}) {
    // 表示する情報量に合わせてカードの高さを決める。
    const cardHeight = mode === 'MANAGER' ? 144 : 104;
    // 長いロール名や上司の所属情報が収まる幅を配置と描画で共用する。
    const cardWidth = 300;
    // 部分木へ絞り込んだ索引を表示対象の唯一の情報源にする。
    const keys = Object.keys(graph.nodes);
    // 非表示の親への線は描かない。
    const visible = new Set(keys);
    // 子一覧を一度だけ組み立てる。
    const children = new Map(keys.map((key) => [key, []]));
    // 木の起点を保持
    const roots = [];
    // 可視集合内にある親子だけを接続する。
    keys.forEach((key) => {
        // サーバーで可視確認した親キーを使用
        const parent = graph.nodes[key].parentKey;
        // 自己参照を親子線として描かない。
        if (parent !== key && visible.has(parent)) {
            // 同じ親の子を取得順に追加
            children.get(parent).push(key);
        } else {
            // 省略区間や不可視境界を越えて直結しない。
            roots.push(key);
        }
    });
    // カードの情報と選択状態は二つの配置で共用する。
    const { positions, frames, width, height } = hierarchyLayout(
        keys,
        roots,
        children,
        cardWidth,
        cardHeight,
        graph.isSubtree
    );
    // 座標と深さから表示行を構成
    const rows = Array.from(positions, ([key, { x, y, depth }]) => {
        // 配置した位置に対応するノード情報を取得
        const node = graph.nodes[key];
        // 選択を色だけで表現しない。
        const selected = graph.selectedKey === key;
        // 有効状態は取得済みノードの値をそのまま読み上げる。
        const status = node.kind === 'USER' ? (node.isActive ? '有効' : '無効') : 'ロール';
        // 子部品が描画だけを担当できるモデルを作成する。
        // 人数を読み上げにも含め、未集計とゼロ件を区別
        const memberCountText = Number.isInteger(node.memberCount) ? `メンバー ${node.memberCount}人` : '';
        // 配置計算と同じノードからカードの表示値を組み立てる。
        return {
            ...node,
            ...cardSelection({ label: node.label, status, memberCountText }, selected),
            managerCard: mode === 'MANAGER' && node.kind === 'USER',
            status,
            memberCountText,
            depth,
            initials: initialsSegmenter.segment(node.label).containing(0)?.segment ?? '',
            titleText: node.kind === 'USER' ? fieldText(node.title, node.titleState) : status,
            showDepartment:
                mode === 'MANAGER' && node.kind === 'USER' && ['VALUE', 'EMPTY'].includes(node.departmentState),
            showTitle: mode === 'MANAGER' && node.kind === 'USER' && ['VALUE', 'EMPTY'].includes(node.titleState),
            showRole: mode === 'MANAGER' && node.kind === 'USER' && ['VALUE', 'EMPTY'].includes(node.role?.state),
            roleText: mode === 'MANAGER' && node.kind === 'USER' ? fieldText(node.role?.name, node.role?.state) : '',
            // ラベルはサーバーで参照が許可された項目定義から受け取る。
            departmentLabel: fieldLabels.department || '',
            titleLabel: fieldLabels.title || '',
            roleLabel: fieldLabels.role || '',
            departmentText: node.kind === 'USER' ? fieldText(node.department, node.departmentState) : '',
            // 等倍復帰ではCSS文字列を解析せず配置済みの数値を使う。
            layout: { x, y, width: cardWidth, height: cardHeight },
            style: `left:${x}px;top:${y}px;width:${cardWidth}px;height:${cardHeight}px;`
        };
    });
    // SVGの接続線を数値座標だけから生成
    const edges = rows
        .filter((row) => positions.has(row.parentKey) && row.key !== row.parentKey && row.depth > 0)
        .map((row) => {
            // 両端の配置済み座標を取得
            const parent = positions.get(row.parentKey);
            // 子の座標を取得
            const child = positions.get(row.key);
            // 親の右辺中央を線の始点にする。
            const right = parent.x + cardWidth;
            // 列の中間で同じ親の子へ分岐する。
            const branchX = (right + child.x) / 2;
            // 子の左辺中央まで直交線を描く。
            return {
                key: row.key,
                d: `M${right},${parent.y + cardHeight / 2} H${branchX} V${child.y + cardHeight / 2} H${child.x}`
            };
        });
    // 可視な範囲だけの大きさを返す。
    return {
        rows,
        edges,
        frames: mode === 'ROLE' ? frames : [],
        width,
        height,
        countText: `${mode === 'ROLE' ? '表示ロール数' : '表示上司数'}：${rows.length}`
    };
}

/**
 * 選択したメンバーの表示名
 */
export function memberSelectionLabel(node, mode) {
    // 未選択では見出しの対象名称を空にする。
    if (!node)
        // ノードがない場合は補足欄を空にする
        return '';
    // 上司モードで登録済みの役職だけを補足へ使用
    const title = mode === 'MANAGER' && node.titleState === 'VALUE' ? node.title?.trim() : '';
    // 未登録・非参照の役職で区切りだけを表示しない。
    return [node.label, title].filter(Boolean).join('・');
}

/**
 * メンバー一覧の表示行
 */
export function memberView(nodes = [], urls = {}) {
    // 可視なユーザーだけを、生成済みリンクと同じ行へ対応させる。
    return nodes
        .filter((node) => node.kind === 'USER')
        .map((node) => ({
            ...node,
            userUrl: urls[node.recordId],
            managerUrl: urls[node.managerId]
        }));
}

/**
 * プロフィールリンク対象のユーザー ID
 */
export function memberProfileIds(nodes = []) {
    // ロールや未設定の関連先をリンク候補へ含めない。
    return [
        ...new Set(
            nodes
                .filter((node) => node.kind === 'USER')
                .flatMap((node) => [node.recordId, node.managerId])
                .filter(Boolean)
        )
    ];
}

/**
 * ユーザープロフィールのページ参照
 */
export function userProfileReference(recordId) {
    // ユーザー設定画面ではなく標準のユーザープロフィールを対象にする。
    return { type: 'standard__recordPage', attributes: { recordId, objectApiName: 'User', actionName: 'view' } };
}

/**
 * メンバー一覧の列定義
 */
export function memberColumns(fields = [], labels = {}) {
    // 任意のクライアント入力を項目定義として使わない。
    const definitions = [
        {
            fieldName: 'userUrl',
            type: 'url',
            typeAttributes: { label: { fieldName: 'label' }, target: '_blank' }
        },
        {
            fieldName: 'email',
            type: 'readOnlyEmail'
        },
        { fieldName: 'department', type: 'text' },
        { fieldName: 'title', type: 'text' },
        {
            label: 'マネージャー',
            fieldName: 'managerUrl',
            type: 'url',
            typeAttributes: { label: { fieldName: 'managerName' }, target: '_blank' }
        },
        { fieldName: 'employeeNumber', type: 'text' },
        { label: 'プロファイル', fieldName: 'profileName', type: 'text' },
        { label: 'ロール', fieldName: 'roleName', type: 'text' },
        { fieldName: 'isActive', type: 'readOnlyCheckbox', typeAttributes: { label: labels.isActive } }
    ];
    // 許可された列だけに同じ応答の項目ラベルを対応させる。
    return definitions.flatMap((column) => {
        // リンク列も表示元のUser項目で権限とラベルを照合
        const field = column.typeAttributes?.label?.fieldName || column.fieldName;
        // 参照列だけ固定見出しを優先し、その他は項目情報に従う。
        const label = column.label || labels[field];
        // 権限のない列や空の見出しを表示しない。
        return fields.includes(field) && label
            ? [
                  {
                      ...column,
                      label,
                      hideDefaultActions: column.type === 'readOnlyCheckbox',
                      wrapText: false,
                      cellAttributes: { class: 'slds-text-body_small' }
                  }
              ]
            : [];
    });
}

/**
 * メンバー一覧のページ表示
 */
export function memberPageLabel(index, memberCount, hasNext) {
    // 表示番号は成功した取得位置に対応する。
    const current = index + 1;
    // 未集計を0件と推定せず、分かっているページ位置だけを表示
    if (!Number.isInteger(memberCount) || memberCount < 0)
        // 次ページがある間は総ページ数を未確定として表示
        return `${current} / ${hasNext ? '—' : current}`;
    // 人数は表示せず、空一覧も先頭の1ページとして扱う。
    const pages = Math.max(1, current + (hasNext ? 1 : 0), Math.ceil(Math.min(memberCount, 100000) / 1000));
    // 全ユーザーの追加取得や件数照会を行わない。
    return `${current} / ${pages}`;
}
/**
 * 画面のファイル名を固定した診断情報の生成
 */
export const clientErrorDetails = createDiagnosticDetails.bind(null, 'orgExplorer.js');

/**
 * 画面に表示できる診断情報
 */
export function safeClientDiagnostic(code) {
    // レコード値・URL・例外本文を含まない固定の表示だけを許可
    const reasons = {
        'ORG-JS-DOM-TARGET': 'ドラッグの操作対象でDOMのclosest機能を利用できません。',
        'ORG-JS-MODEL':
            '組織図の描画データが不正です。rowsは配列、各行のkeyは空でない文字列、edgesは描画用配列、widthとheightは正の有限数値である必要があります。',
        'ORG-JS-UNEXPECTED': '組織図の操作中に想定外の値または機能が使用されました。'
    };
    // 未知のコードやオブジェクト由来のプロパティ名を採用しない
    return typeof code === 'string' && Object.prototype.hasOwnProperty.call(reasons, code)
        ? { code, reason: reasons[code] }
        : { code: 'ORG-JS-UNEXPECTED', reason: reasons['ORG-JS-UNEXPECTED'] };
}
