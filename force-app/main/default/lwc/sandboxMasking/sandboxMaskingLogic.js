const labels = {
    RECORD_ID: 'レコードID',
    EMAIL: '架空メール（レコード ID@example.com）',
    PHONE: '都道府県別の局番＋連番（計10文字、都道府県が空欄なら03、未対応なら0X）',
    TEXT: 'テスト用文字列（テスト＋レコード ID）',
    FIRST_NAME: '****',
    STREET: '◯◯◯◯ ◯◯◯◯'
};

// Describe が返す型の順序と日本語の見出しを固定する
const sectionLabels = {
    STRING: 'テキスト',
    TEXTAREA: 'テキストエリア',
    EMAIL: 'メール',
    PHONE: '電話',
    PICKLIST: '選択リスト'
};

// 項目があるセクションだけを表示し、各項目の置換方法を維持する
export function createSections(fields) {
    const rows = [...fields].sort((first, second) => first.label.localeCompare(second.label, 'ja'));
    return Object.entries(sectionLabels).map(([key, label]) => ({
        key, label,
        rows: rows.filter((field) => field.dataType === key).map((field) => ({
            value: field.value,
            label: field.label + ' (' + field.value + ')',
            method: labels[field.methods[0]]
        }))
    })).filter((section) => section.rows.length);
}
