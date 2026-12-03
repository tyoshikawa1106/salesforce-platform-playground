const labels = {
    RECORD_ID: 'レコードID',
    EMAIL: '架空メール（レコード ID@example.com）',
    PHONE: '都道府県別の局番＋連番（計10文字、都道府県が空欄なら03、未対応なら0X）',
    TEXT: 'テスト用文字列（テスト＋レコード ID）',
    FIRST_NAME: '****',
    STREET: '◯◯◯◯ ◯◯◯◯'
};

// Describe が返す型の順序と日本語の見出しを固定
const sectionLabels = {
    STRING: 'テキスト型項目',
    TEXTAREA: 'テキストエリア型項目',
    EMAIL: 'メール型項目',
    PHONE: '電話型項目',
    PICKLIST: '選択リスト型項目'
};

/**
 * マスキング対象のセクション一覧
 */
export function createSections(fields) {
    const rows = [...fields].sort((first, second) => first.label.localeCompare(second.label, 'ja'));
    return Object.entries(sectionLabels).map(([key, label]) => ({
        key, label,
        rows: rows.filter((field) => field.dataType === key).map((field) => ({
            value: field.value,
            label: field.label,
            method: labels[field.methods[0]]
        }))
    })).filter((section) => section.rows.length);
}