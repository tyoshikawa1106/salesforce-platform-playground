export const VISIBLE_FIELD_ROWS = 5;

const labels = {
    DESCRIPTION: '********',
    RECORD_ID: 'レコードID',
    EMAIL: '架空メール（レコード ID@example.com）',
    PHONE: '都道府県別の局番＋連番（計10文字、都道府県が空欄なら03、未対応なら0X）',
    COMPANY: '株式会社＋リードのレコードID（18桁）',
    TEXT: 'テスト用文字列（テスト＋レコード ID）',
    FIRST_NAME: '****',
    STREET: '◯◯◯◯ ◯◯◯◯'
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
