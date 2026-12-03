export const VISIBLE_FIELD_ROWS = 5;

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
    const fixedNames = new Set(standardTargets.map((target) => target.name));
    const additions = Object.keys(preview).filter((name) => !fixedNames.has(name)).sort()
        .map((name) => ({ name, label: preview[name].objectLabel, additional: true }));
    return [...standardTargets, ...additions].map((target) => {
        const entry = preview[target.name];
        return {
            ...target,
            count: entry.recordCount,
            groups: createSectionGroups(entry.fields, target.label),
            manualInput: (entry.initialFieldNames ?? []).join('\n')
        };
    });
}

const labels = {
    DESCRIPTION: '********',
    RECORD_ID: 'レコードID',
    EMAIL: '架空メール（レコード ID@example.com）',
    PHONE: '都道府県別の局番＋連番（計10文字、都道府県が空欄なら03、未対応なら0X）',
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
    const groups = [
        { key: 'identity', labels: { STRING: objectLabel + '名', TEXTAREA: '住所', PICKLIST: '選択リスト型項目' } },
        { key: 'activity', labels: { DESCRIPTION: '活動情報' } },
        { key: 'communication', labels: { EMAIL: 'メール型項目', PHONE: '電話型項目' } }
    ];
    const rows = [...fields].sort((first, second) => first.label.localeCompare(second.label, 'ja'));
    return groups.map((group) => ({
        key: group.key,
        sections: Object.entries(group.labels).map(([key, label]) => {
            const sectionRows = rows.filter((field) => (field.methods[0] === 'DESCRIPTION' ? 'DESCRIPTION' : field.dataType) === key).map((field) => ({
                value: field.value,
                label: field.label,
                method: labels[field.methods[0]]
            }));
            const scrollable = group.key === 'communication' && sectionRows.length > VISIBLE_FIELD_ROWS;
            return {
                key, label, rows: sectionRows,
                tableClass: scrollable ? 'c-table c-table-scroll slds-scrollable' : 'c-table',
                tableRole: scrollable ? 'region' : null,
                regionLabel: scrollable ? label : null,
                tabIndex: scrollable ? 0 : null
            };
        }).filter((section) => section.rows.length)
    })).filter((group) => group.sections.length);
}


/**
 * 選択済みを除いたラベル・API名の部分一致候補
 * @param {Array} choices 組織の候補
 * @param {Array} targets 現在の対象
 * @param {string} search 検索文字列
 * @returns {Array} 表示ラベル順の選択肢
 */
export function additionalOptions(choices, targets, search) {
    const selected = new Set(targets.map((target) => target.name));
    const term = search.trim().toLowerCase();
    return choices.filter(({ label, value }) =>
        !selected.has(value) && (label.toLowerCase().includes(term) || value.toLowerCase().includes(term))
    ).sort((a, b) => a.label.localeCompare(b.label, 'ja') || a.value.localeCompare(b.value));
}
