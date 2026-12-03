import { createLogDetails } from 'c/lwcLoggerUtils';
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
        return { ...createGraph(), nodes: { ...index } };
    // 起点が削除・非可視なら別の枝へ切り替えない。
    const root = index[`${kind}:${rootId}`];
    // 非表示の起点から別の枝を組み立てない。
    if (!root)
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
    return { ...createGraph(), nodes, isRoleSubtree: kind === 'ROLE' && Boolean(index[root.parentKey]) };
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
        return null;
    // 参照可能なロールだけを候補と集計の共通母集団にする。
    const roles = Object.values(nodes).filter((node) => node.kind === 'ROLE');
    // 行ごとに全体を再走査せず直下件数を一度で集計
    const childCounts = new Map();
    // 孫以下は直接所属する親の件数にだけ加える。
    roles.forEach((node) => {
        // 自己参照を下位ロールへ数えない。
        if (node.parentKey && node.parentKey !== node.key)
            childCounts.set(node.parentKey, (childCounts.get(node.parentKey) || 0) + 1);
    });
    // 孫以下や別の枝を含めず、名称とIDで順序を固定
    const children = roles.filter((node) => node.key !== root.key && (direction === 'parent' ? node.key === root.parentKey : node.parentKey === root.key))
        .sort((left, right) => left.label.localeCompare(right.label, 'ja') || left.recordId.localeCompare(right.recordId))
        .map((node) => ({
            key: node.key,
            label: node.label,
            selectLabel: `${node.label}を選択`,
            // 未集計の人数をゼロと見なさず、カードと同じ参照可能な人数を表示
            summary: `メンバー ${Number.isInteger(node.memberCount) ? `${node.memberCount}人` : '—'} ｜ 下位ロール ${childCounts.get(node.key) || 0}件`
        }));
    // 一覧の有無を描画時に再計算しない。
    return { rootLabel: root.label, children, hasChildren: children.length > 0, listLabel: direction === 'parent' ? '上位ロール' : '下位ロール', emptyMessage: direction === 'parent' ? '参照できる上位ロールはありません。' : '直下の下位ロールはありません。' };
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
 * 上司カードの部分木の配置
 */
function managerLayout(keys, roots, children, cardWidth, cardHeight) {
    // 上司カードの寸法と余白から同階層と親子の間隔を決める。
    const columnStep = cardWidth + 32;
    const levelStep = cardHeight + 64;
    // 各深さの左右端を使って、空いた列を別の枝で共有
    const layouts = new Map();
    // 循環した枝を再び展開しない。
    const measuring = new Set();
    /**
     * 同じ階層のカード間隔の計算
     */
    function measureReady(key) {
        // 計算済みの部分木を再利用
        if (layouts.has(key))
            return layouts.get(key);
        // 子が一つなら親子は同じ横座標になる。深い段を先頭に置いた輪郭に親を足す。
        const childKeys = children.get(key);
        const onlyChild = childKeys.length === 1 ? layouts.get(childKeys[0]) : null;
        if (onlyChild) {
            const { left, right, min, width } = onlyChild;
            left.push(0);
            right.push(0);
            // 相対位置は既定の0。子には配置に使う値だけを残す。
            onlyChild.left = [];
            onlyChild.right = [];
            const layout = { left, right, min, width, shifts: new Map() };
            layouts.set(key, layout);
            return layout;
        }
        // 子部分木を並べた輪郭を保持
        const leftContour = [];
        // 深さごとの右端を保持
        const rightContour = [];
        // 各子の親からの横位置を保持
        const shifts = new Map();
        // 子部分木を取得順で配置する。
        childKeys.forEach((child) => {
            // 子の各深さの範囲を取得
            const layout = layouts.get(child) || { left: [0], right: [0] };
            // 最初の子は原点から配置する。
            let shift = 0;
            // 存在する深さ同士の重なりだけを避ける。
            layout.left.forEach((edge, index) => {
                const depth = layout.left.length - 1 - index;
                // 同じ深さに既存のカードがある場合だけ間隔を取る。
                if (rightContour[depth] !== undefined)
                    shift = Math.max(shift, rightContour[depth] + columnStep - edge);
            });
            // 子の位置を保存
            shifts.set(child, shift);
            // 輪郭を今回の部分木へ更新
            layout.left.forEach((edge, index) => {
                const depth = layout.left.length - 1 - index;
                // 既存の左端と新しい左端を統合する。
                leftContour[depth] = Math.min(leftContour[depth] ?? Infinity, edge + shift);
                // 右端も同じ位置補正で統合する。
                rightContour[depth] = Math.max(rightContour[depth] ?? -Infinity, layout.right[index] + shift);
            });
        });
        // 親を最初と最後の子の中央へ置く。
        const offsets = [...shifts.values()];
        // 葉では自分自身を原点にする。
        const center = offsets.length ? (offsets[0] + offsets[offsets.length - 1]) / 2 : 0;
        // 子の位置を親の原点からの相対座標へ揃える。
        for (const [child, shift] of shifts) shifts.set(child, shift - center);
        // 根を深さゼロに加えた左輪郭を作る。
        const leftEdges = leftContour.reverse().map((edge) => edge - center);
        leftEdges.push(0);
        // 同じ原点から右輪郭を作る。
        const rightEdges = rightContour.reverse().map((edge) => edge - center);
        rightEdges.push(0);
        // 外側の範囲は複数ルートの間隔に使う。
        const min = leftEdges.reduce((edge, value) => Math.min(edge, value), 0);
        // 部分木の必要な幅を確定
        const layout = {
            left: leftEdges,
            right: rightEdges,
            min,
            width: rightEdges.reduce((edge, value) => Math.max(edge, value), 0) - min + columnStep,
            shifts
        };
        // 計算結果を保存
        layouts.set(key, layout);
        // 輪郭は親への統合後に不要となるため、深い階層で保持し続けない。
        for (const child of children.get(key)) {
            // 循環中の未確定ノードには触れない。
            const childLayout = layouts.get(child);
            // 配置に必要な幅と相対位置だけを残す。
            if (childLayout) {
                // 各深さの輪郭は親側へ統合済み。
                childLayout.left = [];
                // 右輪郭も同時に解放
                childLayout.right = [];
            }
        }
        // 相対位置と輪郭を返す。
        return layout;
    }
    /**
     * 部分木の輪郭の計算
     */
    function measure(key) {
        // 配置時は確定済みの相対位置を再利用
        if (layouts.has(key))
            return layouts.get(key);
        // 次の子を示す走査位置を明示的なスタックで保持
        const stack = [{ key, index: 0 }];
        // 最初のノードを現在の測定経路に加える。
        measuring.add(key);
        // 階層の深さに比例した関数呼び出しを発生させない。
        while (stack.length) {
            // 子の測定が終わるまで親のフレームを保持
            const frame = stack[stack.length - 1];
            // 次に測定する子を取得
            const child = children.get(frame.key)[frame.index];
            // 子が残っていれば先に測定する。
            if (child !== undefined) {
                // 同じ子を繰り返し訪問しない。
                frame.index += 1;
                // 循環する辺では子を葉として扱い、再訪問しない。
                if (!layouts.has(child) && !measuring.has(child)) {
                    // 子の測定位置を保持
                    stack.push({ key: child, index: 0 });
                    // 現在の経路へ追加して循環を検知する。
                    measuring.add(child);
                }
            } else {
                // すべての子の測定後に従来と同じ配置計算を行う。
                measureReady(frame.key);
                // 親へ制御を戻す。
                stack.pop();
                // 確定したノードを測定中の経路から除く。
                measuring.delete(frame.key);
            }
        }
        // 確定した幅と相対位置を返す。
        return layouts.get(key);
    }
    // 配置と同時に高さを確定し、全行の再走査と巨大な引数配列を避ける。
    let height = 420;
    // SVGの端点を計算する座標を保持
    const positions = new Map();
    /**
     * ノードの配置
     */
    function place(rootKey, rootLeft) {
        // 親から子の表示順序を明示的なスタックへ保持
        const stack = [{ key: rootKey, left: rootLeft, depth: 0 }];
        // 深い上司階層でも関数呼び出しを積み重ねない。
        while (stack.length) {
            // 次のカードの絶対座標を取り出す。
            const { key, left, depth } = stack.pop();
            // 循環と重複を切り離す。
            if (positions.has(key))
                continue;
            // 固定寸法のカードを部分木の中央に配置する。
            const x = left + 16;
            // 階層間の間隔を固定
            const y = 24 + depth * levelStep;
            // 最下段のカードと下余白までを描画領域へ含める。
            height = Math.max(height, y + cardHeight + 24);
            // 線とカードで同じ座標を共有
            positions.set(key, { x, y, depth });
            // 親の測定済み相対位置を再利用
            const layout = measure(key);
            // 逆順に積み、元の取得順で親子を描画する。
            for (let index = children.get(key).length - 1; index >= 0; index -= 1) {
                // 同じ深さのカードが重ならない相対座標を適用
                const child = children.get(key)[index];
                // 子を次の深さへ配置する。
                stack.push({ key: child, left: left + (layout.shifts.get(child) || 0), depth: depth + 1 });
            }
        }
    }
    // 複数ルートも一つの森として配置する。
    let left = 24;
    // 可視な起点から走査する。
    roots.forEach((key) => {
        // このルートの部分木を配置する。
        place(key, left - (measure(key).min || 0));
        // 隣のルートへ進める。
        left += measure(key).width;
    });
    // 純粋な循環だけの入力も有限の独立カードとして表示
    keys.filter((key) => !positions.has(key)).forEach((key) => {
        // 既訪問判定で循環を切る。
        place(key, left - (measure(key).min || 0));
        // 別ルートとの重なりを避ける。
        left += measure(key).width;
    });
    return { positions, width: Math.max(600, left + 24), height };
}

/**
 * 最上位ごとのロールツリーと右方向の親子配置
 */
function roleLayout(keys, roots, children, cardWidth, cardHeight, isRoleSubtree) {
    const positions = new Map();
    const frames = [];
    const padding = 24;
    const outerMargin = 16;
    let frameX = outerMargin;
    let width = 600;
    let height = 420;
    // 可視の最上位を先に置き、親子関係が循環した孤立ノードも一度だけ配置する。
    for (const root of [...roots, ...keys]) {
        if (positions.has(root))
            continue;
        const stack = [{ key: root, depth: 0 }];
        const columnX = frameX + padding;
        const top = outerMargin + padding;
        let y = top;
        let previousDepth = -1;
        let right = columnX;
        // 深さ優先で最初の子を親と同じ行に置き、兄弟に戻ると次の行へ移る。
        while (stack.length) {
            const { key, depth } = stack.pop();
            if (positions.has(key))
                continue;
            // 全体表示では最上位直下の枝同士に広い間隔を取る。
            if (depth <= previousDepth)
                y += cardHeight + (depth === 1 && !isRoleSubtree ? 32 : 16);
            previousDepth = depth;
            const x = columnX + depth * (cardWidth + 80);
            positions.set(key, { x, y, depth });
            right = Math.max(right, x + cardWidth);
            const siblings = children.get(key);
            for (let index = siblings.length - 1; index >= 0; index -= 1)
                stack.push({ key: siblings[index], depth: depth + 1 });
        }
        // 最上位と全配下のカードから上下左右に同じ余白を取り、枠を含む描画範囲を確定する。
        const frame = {
            key: root, x: frameX, y: outerMargin,
            width: right - columnX + padding * 2,
            height: y - top + cardHeight + padding * 2
        };
        frames.push(frame);
        width = Math.max(width, frame.x + frame.width + outerMargin);
        height = Math.max(height, frame.y + frame.height + outerMargin);
        // 枠線の間を32px空けて次の最上位を配置する。
        frameX += frame.width + 32;
    }
    return { positions, frames, width, height };
}

/**
 * 組織図の配置と表示データ
 */
export function buildView(graph, mode, fieldLabels = {}) {
    // 上司カードは所属情報を収め、ロールカードの寸法は維持
    const cardHeight = mode === 'MANAGER' ? 144 : 104;
    // 上司カードは部署・役職・ロール名を読みやすい横幅にする。
    const cardWidth = mode === 'MANAGER' ? 300 : 220;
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
    const { positions, frames = [], width, height } = mode === 'ROLE'
        ? roleLayout(keys, roots, children, cardWidth, cardHeight, graph.isRoleSubtree)
        : managerLayout(keys, roots, children, cardWidth, cardHeight);
    const rows = Array.from(positions, ([key, { x, y, depth }]) => {
        const node = graph.nodes[key];
        // 選択を色だけで表現しない。
        const selected = graph.selectedKey === key;
        // 有効状態は取得済みノードの値をそのまま読み上げる。
        const status = node.kind === 'USER' ? (node.isActive ? '有効' : '無効') : 'ロール';
        // 子部品が描画だけを担当できるモデルを作成する。
        // 人数を読み上げにも含め、未集計とゼロ件を区別
        const memberCountText = Number.isInteger(node.memberCount)
            ? `メンバー ${node.memberCount}人`
            : '';
        // 配置計算と同じノードからカードの表示値を組み立てる。
        return {
            ...node,
            ...cardSelection({ label: node.label, status, memberCountText }, selected),
            managerCard: mode === 'MANAGER' && node.kind === 'USER',
            status,
            memberCountText,
            depth,
            initials: node.label.slice(0, 1),
            titleText: node.kind === 'USER' ? fieldText(node.title, node.titleState) : status,
            showDepartment:
                mode === 'MANAGER' && node.kind === 'USER' && ['VALUE', 'EMPTY'].includes(node.departmentState),
            showTitle: mode === 'MANAGER' && node.kind === 'USER' && ['VALUE', 'EMPTY'].includes(node.titleState),
            showRole: mode === 'MANAGER' && node.kind === 'USER' && ['VALUE', 'EMPTY'].includes(node.role?.state),
            roleText:
                mode === 'MANAGER' && node.kind === 'USER' ? fieldText(node.role?.name, node.role?.state) : '',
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
        .filter((row) => positions.has(row.parentKey) && row.key !== row.parentKey && (mode !== 'ROLE' || row.depth > 0))
        .map((row) => {
            // 両端の配置済み座標を取得
            const parent = positions.get(row.parentKey);
            // 子の座標を取得
            const child = positions.get(row.key);
            // ロールは親の右辺から子の左辺へつなぎ、兄弟への分岐を列間の中央に置く。
            if (mode === 'ROLE') {
                const right = parent.x + cardWidth;
                const branchX = (right + child.x) / 2;
                return { key: row.key, d: `M${right},${parent.y + cardHeight / 2} H${branchX} V${child.y + cardHeight / 2} H${child.x}` };
            }
            // 上下の中間で直交線を曲げる。
            const middle = (parent.y + cardHeight + child.y) / 2;
            // サーバー文字列をSVGへ挿入しない。
            return {
                key: row.key,
                d: `M${parent.x + cardWidth / 2},${parent.y + cardHeight} V${middle} H${child.x + cardWidth / 2} V${child.y}`
            };
        });
    // 可視な範囲だけの大きさを返す。
    return {
        rows,
        edges,
        frames,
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
        return fields.includes(field) && label ? [{ ...column, label }] : [];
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
        return `${current} / ${hasNext ? '—' : current}`;
    // 人数は表示せず、空一覧も先頭の1ページとして扱う。
    const pages = Math.max(1, current + (hasNext ? 1 : 0), Math.ceil(Math.min(memberCount, 100000) / 50));
    // 全ユーザーの追加取得や件数照会を行わない。
    return `${current} / ${pages}`;
}
/**
 * 画面エラーの診断情報
 */
export function clientErrorDetails(error, operation, phase) {
    // 例外名がなければ Salesforce の応答形式から種類を判定
    const errorType = typeof error?.name === 'string' && /^(?:Error|[A-Za-z]+Error)$/.test(error.name)
        ? error.name : (error?.body ? 'SalesforceError' : 'Error');
    // 処理名・発生箇所・エラー種別から診断情報を作成
    return createLogDetails({ source: 'orgExplorer.js', operation, phase, errorType, stack: error?.stack });
}


/**
 * 画面に表示できる診断情報
 */
export function safeClientDiagnostic(code) {
    // レコード値・URL・例外本文を含まない固定の表示だけを許可
    const reasons = {
        'ORG-JS-DOM-TARGET': 'ドラッグの操作対象でDOMのclosest機能を利用できません。',
        'ORG-JS-MODEL': '組織図の描画データが不正です。rowsは配列、各行のkeyは空でない文字列、edgesは描画用配列、widthとheightは正の有限数値である必要があります。',
        'ORG-JS-UNEXPECTED': '組織図の操作中に想定外の値または機能が使用されました。'
    };
    // 未知のコードやオブジェクト由来のプロパティ名を採用しない
    return typeof code === 'string' && Object.prototype.hasOwnProperty.call(reasons, code) ? { code, reason: reasons[code] } : { code: 'ORG-JS-UNEXPECTED', reason: reasons['ORG-JS-UNEXPECTED'] };
}