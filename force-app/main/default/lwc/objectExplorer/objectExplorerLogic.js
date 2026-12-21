import { createDiagnosticDetails } from 'c/lwcDiagnosticUtils';
import { normalizeClassify, createOwnerOptions } from './objectExplorerClassifyLogic';
import { compareFieldLabels, fieldTypeLabel, fieldTypeGroup } from './objectExplorerFieldLogic';

// 両モードで共通の項目列と初期幅（px）
const COMMON_COLUMNS = [
    ['項目ラベル', 180, 'label'],
    ['API名', 200, 'apiName'],
    ['データ型', 180, 'typeLabel'],
    ['カスタム', 96]
];
// オブジェクト構造に表示する列と初期幅（px）
const STRUCTURE_COLUMNS = [
    ...COMMON_COLUMNS,
    ['項目変更履歴', 140],
    ['説明', 240, 'description'],
    ['ヘルプテキスト', 240, 'help'],
    ['コンプライアンス分類', 264, 'compliance'],
    ['データ機密度', 200, 'security'],
    ['項目の利用状況', 200, 'status'],
    ['データ所有者ID', 200, 'owner'],
    ['作成日', 160, 'createdDate'],
    ['作成者', 160, 'createdBy'],
    ['最終更新日', 160, 'modifiedDate'],
    ['最終更新者', 160, 'modifiedBy']
];
// 分類の編集欄に必要な初期幅（px）
const CLASSIFICATION_COLUMNS = [
    ...COMMON_COLUMNS,
    ['コンプライアンス分類', 264],
    ['データ機密度', 200],
    ['項目の利用状況', 200],
    ['データ所有者', 264]
];

/** 項目一覧の列幅と列見出し */
export function fieldTableColumns(isReference) {
    // 分類の入力欄とアイコン列には表示切り替え用のキーを定義しない。
    return isReference ? STRUCTURE_COLUMNS : CLASSIFICATION_COLUMNS;
}

/**
 * 項目一覧の索引
 */
function indexFields(fields) {
    // 検索条件で順番が変わらない索引を元データとは別に保持
    return [...fields].sort(compareFieldLabels).map((field) => ({
        field: { ...field, typeLabel: fieldTypeLabel(field) },
        type: fieldTypeGroup(field),
        label: field.label.toLowerCase(),
        apiName: field.apiName.toLowerCase()
    }));
}
/**
 * 項目一覧の表示データ
 */
export function fieldListView(fields, search, type, previous, classifyData, trackedOnly = false, customOnly) {
    // 分類値の変更では項目定義と検索条件は変わらない
    if (
        previous?.source === fields &&
        previous.search === search &&
        previous.type === type &&
        previous.trackedOnly === trackedOnly &&
        previous.customOnly === customOnly &&
        previous.classifyData === classifyData
    ) {
        // 入力が同じ場合は表示結果を再利用
        return previous;
    }
    // 入力のたびに全項目を整列・加工せず取得時の索引を共有
    const reusable = previous?.source === fields && previous.classifyData === classifyData;
    // 分類モードでは項目自体が編集可能な定義だけを一覧へ含める
    const index = reusable
        ? previous.index
        : indexFields(classifyData ? fields.filter((field) => classifyData[field.apiName]?.editable) : fields);
    // 型候補も加工済みの索引から一度だけ生成
    const typeOptions = reusable
        ? previous.typeOptions
        : [
              { label: 'すべてのデータ型', value: '' },
              ...[...new Set(index.map((entry) => entry.type))]
                  .sort((a, b) => a.localeCompare(b, 'ja'))
                  .map((value) => ({ label: value, value }))
          ];
    // 検索語は各項目の比較前に一度だけ正規化
    const needle = (search || '').trim().toLowerCase();
    // 絞り込みでも整列済みの順序と項目モデルを維持
    const rows = index
        .filter(
            (entry) =>
                (customOnly === undefined || Boolean(entry.field.custom) === customOnly) &&
                (!trackedOnly || entry.field.historyTracked === true) &&
                (!type || entry.type === type) &&
                (entry.label.includes(needle) || entry.apiName.includes(needle))
        )
        .map((entry) => entry.field);
    // 依存元と索引を同じモデルで管理し、別オブジェクトの値を持ち越さない
    return { source: fields, search, type, trackedOnly, customOnly, index, rows, typeOptions, classifyData };
}

/**
 * 分類設定の編集サマリー
 */
export function classifySummary(edits, fields = []) {
    // 件数と対象のAPI名を同じ結果へまとめる
    const result = { changeCount: 0, inputErrorCount: 0, saveErrors: [] };
    // 保存エラーがあるときだけ表示名の索引を作る
    let labels;
    // 同じ行の変更判定を集計と絞り込みで共有
    for (const [apiName, state] of Object.entries(edits)) {
        // 編集状態を変更せず失敗理由に表示名を付与
        if (state.error) {
            // 最初の失敗時にだけAPI名と表示名の索引を作成
            labels ??= new Map(fields.map((field) => [field.apiName, field.label]));
            // ラベル未取得時はAPI名で保存エラーを識別
            result.saveErrors.push({ apiName, label: labels.get(apiName) || apiName, message: state.error });
        }
        // 分類値と所有者IDの比較は各行で一度だけ行う
        const changed = classifyChanged(state);
        // 未確定入力は変更件数と分けて数える
        const invalid = hasInvalidClassifyInput(state);
        // 一つの行で複数属性が変わっても一件として扱う
        if (changed) {
            // 保存対象となる変更件数に加算
            result.changeCount += 1;
        }
        // 入力エラーのある行を数える
        if (invalid) {
            // 修正の必要な入力件数に加算
            result.inputErrorCount += 1;
        }
    }
    // ページ位置に依存しない一覧全体の集計
    return result;
}

/**
 * 分類設定エラーのグループ化
 */
export function classificationErrorGroups(csvErrors, saveErrors) {
    // 画面に並べるエラーの上限を設定
    const limit = 5;
    // 原因別のエラーを格納
    const groups = [];
    // CSVの先頭のエラーを表示行に変換
    const csvRows = csvErrors.slice(0, limit).map((error) => ({
        key: error.line ?? 'file',
        text: error.line ? `${error.line}行目：${error.message}` : error.message
    }));
    // 取込エラーがある場合だけ見出しを追加
    if (csvRows.length) {
        // CSVの違反行を一つの案内に集約
        groups.push({ label: 'CSVの検証エラー', rows: csvRows });
    }
    // 残りの表示枠に保存エラーを配置
    const failedFields = saveErrors.slice(0, limit - csvRows.length).map((error) => ({
        key: error.apiName,
        text: `${error.label}（${error.apiName}）：${error.message}`
    }));
    // 保存に失敗した項目があれば追加
    if (failedFields.length) {
        // 保存できなかった項目を入力検証の失敗と区別
        groups.push({ label: '保存失敗の詳細', title: '保存できなかった項目', rows: failedFields });
    }
    // 取込と保存のエラー件数を合算
    const total = csvErrors.length + saveErrors.length;
    // 表示枠を超えた件数の案内を追加
    if (total > limit) {
        // 全件数と実際に表示した範囲を先頭に案内
        groups[0].summary = `全${total}件のうち先頭${limit}件を表示しています。`;
    }
    // 原因別のエラー一覧を返却
    return groups;
}

/**
 * 表示対象のリレーション
 */
export function visibleRelations(data, kind = 'standard') {
    // 空応答も正常な初期状態として扱う
    return (data?.relations || [])
        .map((relation) => {
            // 画面に表示する種類の関連項目だけを検索対象にも使用
            const links = relation.links.filter(
                (link) => relation.direction === 'OUT' || link.polymorphic === (kind === 'polymorphic')
            );
            // 検索入力のたびに項目名を連結し直さない
            const searchText = [relation.label, relation.apiName, ...links.flatMap((link) => [link.label, link.field])]
                .join(' ')
                .toLocaleLowerCase();
            // 表示用の関連と検索用文字列を同じ生成時点で揃える
            return { ...relation, links, searchText };
        })
        .filter((relation) => relation.links.length)
        .sort((a, b) => a.label.localeCompare(b.label, 'ja') || a.apiName.localeCompare(b.apiName));
}
/**
 * リレーションカードの配置
 */
export function buildRelationBoard(data, relations, selectedKey, incomingTerm = '', outgoingTerm = '') {
    // 起点自身を関連先の候補から除外
    const shown = relations.filter((row) => row.apiName !== data.apiName);
    /**
     * リレーションカードの表示データ
     */
    const card = (row, root = false) => ({
        key: row.key || 'root',
        apiName: row.apiName,
        label: row.label,
        className: `c-node slds-no-space slds-text-align_left slds-is-relative slds-text-body_small slds-grid slds-grid_vertical slds-p-around_x-small${root ? ' slds-m-top_small' : ''}${(row.key || 'root') === selectedKey ? ' c-selected' : ''}`,
        selected: (row.key || 'root') === selectedKey,
        count: root ? '' : `${row.links.length}項目で関連`,
        links: root
            ? []
            : row.links
                  .slice(0, 2)
                  .map((link) => ({ key: link.field, text: `${link.label} (${link.field})：${link.kind}` })),
        more: !root && row.links.length > 2 ? `ほか${row.links.length - 2}件` : ''
    });
    // 大文字小文字と前後空白の変換は検索語ごとに一度だけ行う
    const incomingNeedle = incomingTerm.trim().toLocaleLowerCase();
    // 左右の検索語を混ぜず同じ変換を適用
    const outgoingNeedle = outgoingTerm.trim().toLocaleLowerCase();
    // 参照元の関連を抽出
    const incoming = shown.filter((row) => row.direction === 'IN');
    // 参照先の関連を抽出
    const outgoing = shown.filter((row) => row.direction === 'OUT');
    // 起点と左右の絞り込み結果をカードに変換
    return {
        root: card(data, true),
        incoming: incoming.filter((row) => row.searchText.includes(incomingNeedle)).map((row) => card(row)),
        outgoing: outgoing.filter((row) => row.searchText.includes(outgoingNeedle)).map((row) => card(row)),
        incomingTotal: incoming.length,
        outgoingTotal: outgoing.length
    };
}

/**
 * 分類編集値の初期化
 */
export function createClassifyEdits(rows) {
    // 編集可能な項目だけを初期化
    return Object.fromEntries(
        Object.entries(rows)
            .filter(([, row]) => row.editable && typeof row.ownerId === 'string' && typeof row.ownerLabel === 'string')
            .map(([apiName, row]) => {
                // 比較に使う分類値の表記を統一
                const original = normalizeClassify(row);
                // 現在の所有者のIDと表示名を保持
                const owner = { value: row.ownerId, label: row.ownerLabel };
                // 元の値を維持して編集用の状態を項目別に作成
                return [
                    apiName,
                    {
                        original,
                        draft: { ...original },
                        originalOwner: owner,
                        owner,
                        ownerOptions: createOwnerOptions([], owner),
                        ownerSearch: '',
                        error: ''
                    }
                ];
            })
    );
}
/**
 * 分類設定の変更判定
 */
function classifyChanged(state) {
    // 編集開始前の行を変更ありと扱わない
    if (!state?.original) {
        // 初期値がない項目は変更対象から除外
        return false;
    }
    // 候補を比較する前に分類の並びと空値を揃える
    const original = normalizeClassify(state.original);
    // 同じ変換を項目ごとに繰り返さない
    const draft = normalizeClassify(state.draft);
    // 所有者は表示名や識別名ではなくIDで比較
    return (
        ['complianceGroup', 'securityClassification', 'businessStatus'].some((key) => original[key] !== draft[key]) ||
        state.originalOwner.value !== state.owner.value
    );
}
/**
 * 現在値を含む選択肢
 */
function includeCurrentOptions(options, values) {
    // 有効な候補を元の順番で維持
    const result = [...options];
    // 同じ値を重複させない
    const present = new Set(options.map((option) => option.value));
    // 既存値を勝手に未設定へ変えない
    for (const value of values.filter(Boolean)) {
        // 組織の有効な選択肢はラベルもそのまま使用
        if (present.has(value)) {
            // 既存の選択肢と同じ値を重複して追加しない
            continue;
        }
        // 有効な候補でないことが分かる表示にする
        result.push({ label: `${value}（現在の値）`, value });
        // 同じ既存値は一度だけ追加
        present.add(value);
    }
    // 元の候補は変更しない
    return result;
}
/**
 * 選択値の表示名
 */
function choiceLabel(value, options) {
    // 空値は表示せず、未知の値は取得値を維持
    return value ? options.find((option) => option.value === value)?.label || value : '';
}
/**
 * 所有者候補の表示データ
 */
function ownerLookupView(apiName, edit, info) {
    // 所有者IDのない表示名を選択済みの値として扱わない
    const owner = edit?.owner || { value: info?.ownerId || '', label: info?.ownerLabel || '' };
    // 選択済みの行は検索候補を開かない
    const open = Boolean(edit?.ownerOpen) && !owner.value;
    // 閉じたルックアップでは候補ごとの変換を省く
    const candidates = open
        ? (edit.ownerOptions || [])
              .filter((option) => option.value)
              .map((option, index) => ({
                  ...option,
                  // 候補のIDからユーザーまたは公開グループのアイコンを選ぶ。
                  objectApiName: option.value.startsWith('00G') ? 'Group' : 'User',
                  id: `owner-${apiName}-${index}`,
                  selected: index === edit.ownerActive,
                  optionClass: `slds-media slds-listbox__option slds-listbox__option_entity slds-listbox__option_has-meta${index === edit.ownerActive ? ' slds-has-focus' : ''}`
              }))
        : [];
    // キーボード選択が候補内にある場合だけ読み上げ対象を指定
    const active = candidates[edit?.ownerActive];
    // 表示名と候補の位置は同じIDに結び付ける
    return {
        ownerObjectApiName: owner.value.startsWith('00G') ? 'Group' : 'User',
        ownerTypeLabel: owner.value.startsWith('00G') ? '公開グループ' : 'ユーザー',
        ownerFormClass: `slds-combobox__form-element slds-input-has-icon ${owner.value ? 'slds-input-has-icon_left-right' : 'slds-input-has-icon_right'}`,
        ownerLabel: owner.value ? owner.label : '',
        ownerSearch: edit?.ownerSearch || '',
        ownerSelected: Boolean(owner.value),
        ownerOpen: open,
        ownerLoading: open && Boolean(edit?.ownerLoading),
        ownerContainerClass: `slds-combobox_container${owner.value ? ' slds-has-selection' : ''}`,
        ownerComboboxClass: `slds-combobox slds-dropdown-trigger slds-dropdown-trigger_click${open ? ' slds-is-open' : ''}`,
        ownerListId: `owners-${apiName}`,
        ownerActiveId: active?.id || null,
        ownerCandidates: candidates
    };
}

/**
 * 項目ごとの分類保存結果
 */
function classifyResult(apiName, state, classify, result) {
    // 選択位置や表示名による別項目への対応付けを拒否
    if (!state || result?.apiName !== apiName) {
        // 送信した項目と照合できない応答を拒否
        throw new Error('保存結果の対象項目を確認できませんでした。');
    }
    // 失敗した行は値と基準値を保持して理由だけを更新
    if (!result.success) {
        // 編集内容を維持して失敗理由を反映
        return { edit: { ...state, error: result.message }, classify };
    }
    // 保存後にサーバーがIDを照合した候補だけを採用
    const owner = result.owner;
    // 所有者が別のIDなら成功として反映しない
    if (!owner || owner.value !== state.owner.value || !owner.label) {
        // 更新後の所有者が不明な場合は確定を保留
        throw new Error('保存後の所有者を確認できませんでした。');
    }
    // 再取得できた分類値を次の編集の基準へ揃える
    const latest = normalizeClassify(result.latest);
    // 現在値の候補を重複させず、検索結果を維持
    const ownerOptions = createOwnerOptions(
        state.ownerOptions.filter((option) => option.value !== owner.value && option.value !== ''),
        owner
    );
    // 編集行と保存済みの表示値を同じ結果から更新
    return {
        edit: {
            ...state,
            original: latest,
            draft: { ...latest },
            originalOwner: owner,
            owner,
            ownerOptions,
            error: ''
        },
        classify: { ...classify, ...latest, ownerId: owner.value, ownerLabel: owner.label }
    };
}

/**
 * 分類設定の表示行
 */
function classifyRow(field, context) {
    // 表示モデルと再利用判定で同じ入力を使用
    const { classifyData, edits, options, canEdit } = context;
    // 分類未取得を空の分類値と混同しない
    const info = classifyData[field.apiName];
    // 入力中の値はページ移動後も同じAPI名へ結び付ける
    const edit = canEdit ? edits[field.apiName] : undefined;
    // 編集開始済みの行では最新取得した値を表示
    const values = edit?.draft || info || {};
    // 複数選択を個別の値へ戻す
    const compliance = (values.complianceGroup || '').split(';').filter(Boolean);
    // 既存の無効値も表示できるよう基準値を候補へ含める
    const original = edit?.original || values;
    // 表示と候補で同じ選択リスト順を使用し、廃止済みの既存値は末尾に保持
    const complianceOptions = includeCurrentOptions(
        options.ComplianceGroup,
        (original.complianceGroup || '').split(';')
    );
    // ハイライトと読み上げで同じ変更判定を使う
    const changed = classifyChanged(edit);
    // ハイライトとエラー表示で同じ入力状態を使う
    const inputErrors = Object.values(edit?.inputErrors || {}).filter(Boolean);
    // ラベル・型と分類の表示状態をまとめる
    return {
        ...field,
        ...values,
        editing: Boolean(edit),
        reason: info?.reason === '分類情報を設定できない項目です。' ? '' : info?.reason || '',
        rowClass: changed || inputErrors.length ? 'c-row-changed' : '',
        changed,
        complianceValues: compliance,
        unavailable: !info,
        complianceComboboxClass: `c-compliance slds-combobox slds-dropdown-trigger slds-dropdown-trigger_click${edit?.complianceOpen ? ' slds-is-open' : ''}`,
        complianceOpen: Boolean(edit?.complianceOpen),
        compliancePopupId: `compliance-${field.apiName}`,
        compliancePopupClass: edit?.complianceAbove
            ? 'slds-popover slds-popover_full-width slds-is-absolute c-compliance-options c-compliance-options-above'
            : 'slds-popover slds-popover_full-width slds-is-absolute c-compliance-options',
        complianceOptions,
        securityOptions: [
            { label: '-- なし --', value: '' },
            ...includeCurrentOptions(options.SecurityClassification, [original.securityClassification])
        ],
        businessOptions: [
            { label: '-- なし --', value: '' },
            ...includeCurrentOptions(options.BusinessStatus, [original.businessStatus])
        ],
        // 空値は候補ラベルを入力欄へ表示せず、保存用の空文字とは分ける
        securityInputValue: values.securityClassification || undefined,
        businessInputValue: values.businessStatus || undefined,
        complianceLabel: complianceOptions
            .filter((option) => compliance.includes(option.value))
            .map((option) => choiceLabel(option.value, options.ComplianceGroup))
            .join(','),
        securityLabel: choiceLabel(values.securityClassification, options.SecurityClassification),
        businessLabel: choiceLabel(values.businessStatus, options.BusinessStatus),
        ...ownerLookupView(field.apiName, edit, info),
        // 項目自体が編集対象外のときだけ設定不可とし、権限による参照専用は保存値を維持
        ...(!info?.editable
            ? {
                  complianceLabel: '設定不可',
                  securityLabel: '設定不可',
                  businessLabel: '設定不可',
                  ownerLabel: '設定不可'
              }
            : {}),
        error: inputErrors.join(' / ') || edit?.error || ''
    };
}
/**
 * 分類設定の一覧表示
 */
export function classifyFieldView(context, previous) {
    // 項目定義・分類値・編集状態を同じAPI名へ対応付ける
    const { fields, classifyData, edits, options, canEdit } = context;
    // ページ外の行を蓄積せず、現在表示する行だけを次のキャッシュにする
    const entries = new Map();
    // 各行の依存元が変わった場合だけ表示モデルを作り直す
    const rows = fields.map((field) => {
        // 権限がない状態では編集値を表示へ混ぜない
        const edit = canEdit ? edits[field.apiName] : undefined;
        // 分類読取・保存後の値もキャッシュの一致条件に含める
        const info = classifyData[field.apiName];
        // 同じページ内の直前の行だけを参照
        const cached = previous?.entries.get(field.apiName);
        // 候補定義や編集権限が変わった場合はすべての行を更新
        const entry =
            previous?.options === options &&
            previous.canEdit === canEdit &&
            cached?.field === field &&
            cached.edit === edit &&
            cached.info === info
                ? cached
                : { field, edit, info, row: classifyRow(field, context) };
        // 行番号ではなくAPI名で再利用先を固定
        entries.set(field.apiName, entry);
        // 変更されていない行は同じ表示モデルを返す
        return entry.row;
    });
    // 次回の比較に必要なページ内の依存元だけ保持
    return { entries, rows, options, canEdit };
}

/**
 * 変更された分類設定の抽出
 */
export function classifyChanges(edits) {
    // 保存対象をページや検索条件から独立して抽出
    return Object.entries(edits)
        .filter(([, state]) => classifyChanged(state))
        .map(([apiName, state]) => {
            // 比較用の順序と空値を統一
            const original = normalizeClassify(state.original);
            // 同じ正規化を編集値にも適用
            const normalizedDraft = normalizeClassify(state.draft);
            // 保存に必要な分類と所有者IDだけを送信し、識別名や表示名は含めない
            const draft = {
                complianceGroup: normalizedDraft.complianceGroup,
                securityClassification: normalizedDraft.securityClassification,
                businessStatus: normalizedDraft.businessStatus,
                ownerId: state.owner.value
            };
            // 表示用の明細を組み立てず保存用の基準値と変更値だけを返す
            return { apiName, original: { ...original, ownerId: state.originalOwner.value }, draft };
        });
}

/**
 * 分類設定の入力検証
 */
function hasInvalidClassifyInput(state) {
    // 所有者と各分類属性のエラーを別々に保持
    return Object.values(state?.inputErrors || {}).some(Boolean);
}

// 大量の候補があってもDOMへ展開する件数を固定
const OBJECT_OPTION_WINDOW = 40;
// スクロール中に表示枠の前後が空にならない余白
const OBJECT_OPTION_OVERSCAN = 5;

/**
 * オブジェクト候補の表示開始位置
 */
export function objectOptionStart(count, scrollTop, rowHeight = 0) {
    // 初回計測までは先頭の候補を描画してSLDSの自然な行高を取得
    if (!rowHeight) {
        // 候補の先頭を基準に表示
        return 0;
    }
    // 末尾とスクロール前後の余白を同じ境界に揃える
    return Math.min(
        Math.max(0, count - OBJECT_OPTION_WINDOW),
        Math.max(0, Math.floor(scrollTop / rowHeight) - OBJECT_OPTION_OVERSCAN)
    );
}

/**
 * オブジェクト候補の表示範囲
 */
export function objectOptionWindow(options, activeIndex, scrollTop, rowHeight = 0) {
    // 末尾でも描画範囲が配列を超えないよう先頭位置を制限
    const start = objectOptionStart(options.length, scrollTop, rowHeight);
    // 描画範囲の外側を同じ高さの余白として維持
    const end = Math.min(options.length, start + OBJECT_OPTION_WINDOW);
    // 候補IDと表示名を同じ行に維持し、全件中の位置も読み上げへ渡す
    const items = options.slice(start, end).map((option, index) => ({
        ...option,
        domId: `object-option-${option.value}`,
        selected: start + index === activeIndex,
        position: start + index + 1,
        total: options.length,
        className: `slds-media slds-listbox__option slds-listbox__option_entity slds-listbox__option_has-meta${start + index === activeIndex ? ' slds-has-focus' : ''}`
    }));
    // 余白と候補行を同じモデルから返す
    return {
        items,
        start,
        topStyle: `height:${start * rowHeight}px`,
        bottomStyle: `height:${(options.length - end) * rowHeight}px`
    };
}

/**
 * 選択候補のスクロール位置
 */
export function objectOptionScrollTop(index, scrollTop, viewportHeight, rowHeight) {
    // SLDSで描画された候補の実測高から座標を算出
    const top = index * rowHeight;
    // 表示枠より上の候補は上端へ合わせる
    if (top < scrollTop) {
        // 現在のスクロール位置を維持
        return top;
    }
    // 表示枠より下の候補は下端へ合わせ、範囲内なら動かさない
    return Math.max(scrollTop, top + rowHeight - viewportHeight);
}

/**
 * 分類設定の保存単位への分割
 */
export function classifyBatches(changes) {
    // 最後の端数も同じ保存経路へ渡す
    return Array.from({ length: Math.ceil(changes.length / 10) }, (_, index) =>
        changes.slice(index * 10, (index + 1) * 10)
    );
}

/**
 * 項目 API 名による保存結果の照合
 */
export function applyClassifyBatch(changes, edits, classifyData, results) {
    // 件数違いを部分成功として扱わない
    if (!Array.isArray(results) || results.length !== changes.length) {
        // 送信件数と異なる結果の反映を防止
        throw new Error('保存結果の件数が一致しません。最新状態を確認してください。');
    }
    // 未定義や文字列の成否を成功・失敗へ暗黙変換しない
    if (results.some((result) => typeof result?.apiName !== 'string' || typeof result.success !== 'boolean')) {
        // 不正な保存応答の再確認を案内
        throw new Error('保存結果の形式を確認できませんでした。最新状態を確認してください。');
    }
    // 重複や別の項目の結果を更新行へ対応づけない
    const index = new Map(results.map((result) => [result.apiName, result]));
    // 要求と応答の完全な対応を先に確認
    if (index.size !== changes.length || changes.some((change) => !index.has(change.apiName))) {
        // 別項目の結果による上書きを防止
        throw new Error('保存結果の対象項目が一致しません。最新状態を確認してください。');
    }
    // 全体のコピーはバッチごとに一度だけ作り、入力の参照を変更しない
    const next = { edits: { ...edits }, classifyData: { ...classifyData }, successCount: 0, failureCount: 0 };
    // 各結果は同じAPI名の行だけを生成
    for (const change of changes) {
        // 応答の並びではなく要求の識別子で取得
        const result = index.get(change.apiName);
        // 所有者と対象の照合に失敗した場合はバッチ全体を返さない
        const updated = classifyResult(change.apiName, edits[change.apiName], classifyData[change.apiName], result);
        // 元データとは別のMapへ変更された行だけを反映
        next.edits[change.apiName] = updated.edit;
        // 失敗行の保存済み値は元の参照を維持
        next.classifyData[change.apiName] = updated.classify;
        // 成否はサーバーで確認できた項目だけ集計
        next.successCount += Number(result.success);
        // 確認済みの拒否を失敗件数へ加算
        next.failureCount += Number(!result.success);
    }
    // すべての検証が完了した一括結果だけを画面へ渡す
    return next;
}

/**
 * 画面のファイル名を固定した診断情報の生成
 */
export const clientErrorDetails = createDiagnosticDetails.bind(null, 'objectExplorer.js');

/**
 * API エラーの診断コード抽出
 */
export function apiDiagnosticCode(message = '') {
    // 自由文やAPI応答本文を診断コードとして扱わない
    return typeof message === 'string'
        ? message.match(
              /\[(OE-(?:AUTH-401|IDENTITY-MISMATCH|API-HTTP-[1-5]\d{2}|API-(?:CONNECTION|TIMEOUT|BUDGET|RESPONSE|ID-MISMATCH)|ORG-(?:MISMATCH|RESPONSE)))\]/
          )?.[1] || ''
        : '';
}

/**
 * 画面に表示できる診断情報
 */
export function safeClientDiagnostic(code) {
    // レコード値・URL・例外本文を含まない固定の表示だけを許可
    const reasons = {
        'OE-JS-AUDIT-DATA': 'API応答の項目監査情報がオブジェクト形式ではありません。',
        'OE-JS-AUDIT-VIEW': '取得済みの項目監査情報を表示用に加工できませんでした。',
        'OE-JS-UNEXPECTED': '画面処理で想定外の値または機能が使用されました。処理場所とエラーコードを確認してください。'
    };
    // 未知のコードやオブジェクト由来のプロパティ名を採用しない
    return typeof code === 'string' && Object.prototype.hasOwnProperty.call(reasons, code)
        ? { code, reason: reasons[code] }
        : { code: 'OE-JS-UNEXPECTED', reason: reasons['OE-JS-UNEXPECTED'] };
}
