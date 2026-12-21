// 項目表に表示する行数
export const VISIBLE_FIELD_ROWS = 5;

// 既定対象を画面に表示する順番
const standardTargets = [
    { name: 'Account', label: '取引先' },
    { name: 'Contact', label: '取引先責任者' },
    { name: 'Lead', label: 'リード' },
    { name: 'Task', label: 'ToDo' },
    { name: 'Event', label: '行動' }
];

/**
 * 既定5件と環境で指定した追加オブジェクトの初期表示
 * @param {Object} preview オブジェクト別の件数、適用ルール、手動設定の初期値
 * @returns {Array} 画面に表示する順番のオブジェクトと編集可能な入力値
 */
export function createInitialTargets(preview) {
    // 初期値が既定対象と重複しないよう照合
    const fixedNames = new Set(standardTargets.map((target) => target.name));
    // 追加対象をAPI名順で既定対象の後ろへ配置
    const additions = Object.keys(preview)
        .filter((name) => !fixedNames.has(name))
        .sort()
        .map((name) => ({
            name,
            label: preview[name].objectLabel,
            additional: true,
            removeLabel: `${preview[name].objectLabel}を取り除く`
        }));
    // 初期応答を編集可能な表示モデルへ変換
    return [...standardTargets, ...additions].map((target) => {
        // 対象に対応するサーバーの件数・項目を取得
        const entry = preview[target.name];
        // 項目の表示情報をまとめる
        return {
            ...target,
            count: entry.recordCount,
            manualRequired: Boolean(target.additional && !entry.fields.length),
            groups: createSectionGroups(entry.fields, target.label),
            manualInput: (entry.initialFieldNames ?? []).join('\n')
        };
    });
}

// 画面に表示する置換方法の説明
const labels = {
    DESCRIPTION: '********',
    RECORD_ID: 'レコードID',
    EMAIL: '架空メール（レコード ID@example.com）',
    PHONE: '全対象共通の10桁の連番（0005111222～0009999999）',
    COMPANY: '株式会社＋リードのレコードID（18桁）',
    TEXT: 'テスト用文字列（テスト＋レコード ID）',
    FIRST_NAME: '********',
    STREET: '********'
};

/**
 * オブジェクトの名称・住所と連絡先の表を組み立てる
 * @param {Array} fields 対象項目と置換方法
 * @param {string} objectLabel オブジェクトの表示名
 * @returns {Array} 対象項目がある表を含む表示グループ
 */
export function createSectionGroups(fields, objectLabel) {
    // 固定項目・活動説明・自動抽出した連絡先の表示順
    const groups = [
        { key: 'identity', labels: { STRING: objectLabel + '名', TEXTAREA: '住所', PICKLIST: '選択リスト型項目' } },
        { key: 'activity', labels: { DESCRIPTION: '活動情報' } },
        { key: 'communication', labels: { EMAIL: 'メール型項目', PHONE: '電話型項目' } }
    ];
    // 対象の各表に読みやすいラベル順で配置
    const rows = [...fields].sort((first, second) => first.label.localeCompare(second.label, 'ja'));
    // 対象項目があるグループと表だけを返す
    return groups
        .map((group) => ({
            key: group.key,
            sections: Object.entries(group.labels)
                .map(([key, label]) => {
                    // 項目型と置換方法から表示先を決定
                    const sectionRows = rows
                        .filter(
                            (field) => (field.methods[0] === 'DESCRIPTION' ? 'DESCRIPTION' : field.dataType) === key
                        )
                        .map((field) => ({
                            value: field.value,
                            label: field.label,
                            method: labels[field.methods[0]]
                        }));
                    // 連絡先が5行を超える場合は表内でスクロール
                    const scrollable = group.key === 'communication' && sectionRows.length > VISIBLE_FIELD_ROWS;
                    // 項目の表示情報をまとめる
                    return {
                        key,
                        label,
                        rows: sectionRows,
                        tableClass: scrollable ? 'c-table c-table-scroll slds-scrollable' : 'c-table',
                        tableRole: scrollable ? 'region' : null,
                        regionLabel: scrollable ? label : null,
                        tabIndex: scrollable ? 0 : null
                    };
                })
                .filter((section) => section.rows.length)
        }))
        .filter((group) => group.sections.length);
}

/**
 * 選択済みを除いたラベル・API名の部分一致候補
 * @param {Array} choices 組織の候補
 * @param {Array} targets 現在の対象
 * @param {string} search 検索文字列
 * @param {Array} pending 確定待ちのオブジェクト
 * @returns {Array} API名順の選択肢
 */
export function additionalOptions(choices, targets, search, pending) {
    // 既定対象と選択中のピルを除き、ピルを外した対象は再選択できる
    const selected = new Set(
        [...targets.filter((target) => !target.additional), ...pending].map((target) => target.name)
    );
    // 入力の大文字・小文字と前後の余白を正規化
    const term = search.trim().toLowerCase();
    // Userと選択済みを除き、API名とラベルで候補を絞り込む
    return choices
        .filter(
            ({ label, value }) =>
                value.toLowerCase() !== 'user' &&
                !selected.has(value) &&
                (label.toLowerCase().includes(term) || value.toLowerCase().includes(term))
        )
        .sort((a, b) => a.value.localeCompare(b.value));
}
