/**
 * 項目のデータ型名
 */
export function fieldTypeLabel(field) {
    // DescribeのID型を参照関係と誤表示しない
    if (String(field.type || '').toUpperCase() === 'ID') {
        // 識別子を独立した型として表示
        return 'ID';
    }
    // Salesforceの型表記を取得したまま基準にする
    const label = field.typeLabel || '';
    // 半角・全角の空括弧を表示とCSVで統一して除去
    return String(field.type || '').toUpperCase() === 'REFERENCE'
        ? label.replace(/\s*(?:\(\s*\)|（\s*）)\s*$/u, '')
        : label;
}

/**
 * データ型の分類
 */
export function fieldTypeGroup(field) {
    // 表示と同じ型名を分類の基準に使用
    const label = fieldTypeLabel(field);
    // 参照型は参照先の表記を区別
    if (String(field.type || '').toUpperCase() === 'REFERENCE') {
        // 参照先名を除いた型名で分類
        return label.replace(/\s*[（(].*[）)]\s*$/u, '').trim();
    }
    // 桁数と小数点以下の指定を除いて分類
    return label.replace(/\s*[（(][\d\s,，、.]*[）)]/gu, '').trim();
}

/**
 * 項目ラベルの並べ替え
 */
export function compareFieldLabels(a, b) {
    // ラベル未取得の呼出元でも項目の識別子を維持
    return (a.label || a.apiName).localeCompare(b.label || b.apiName, 'ja') || a.apiName.localeCompare(b.apiName);
}

/**
 * 項目構造の表示データ
 */
export function structureFieldView(fields, locale, timeZone, previous) {
    // ページ移動や関連カードの描画では日時整形を繰り返さない
    if (previous?.source === fields && previous.locale === locale && previous.timeZone === timeZone) {
        // 同じ表示条件の整形済み行を再利用
        return previous;
    }
    // フィルター済みの行順をそのまま保ち、再整列しない
    return { source: fields, locale, timeZone, rows: formatStructureRows(fields, locale, timeZone) };
}

/**
 * 項目構造の表示行
 */
export function formatStructureRows(fields, locale, timeZone) {
    // 対象なしでフォーマッターを生成しない
    if (!fields.length) {
        // 対象項目がない場合は空の一覧を返却
        return [];
    }
    // Salesforceの言語とタイムゾーンに合わせ、分単位まで表示
    const formatter = new Intl.DateTimeFormat(locale?.replace('_', '-'), {
        timeZone,
        year: 'numeric',
        month: '2-digit',
        day: '2-digit',
        hour: '2-digit',
        minute: '2-digit'
    });
    // 同じ行順で説明・ヘルプテキストの空欄と監査情報を表示用に整形
    return fields.map((field) => ({
        ...field,
        typeLabel: fieldTypeLabel(field),
        historyUntracked: field.historyTracked === false,
        descriptionDisplay: field.description || '—',
        helpDisplay: field.help || '—',
        createdAudit: auditDisplay(field.createdDate, field.createdByName, field.createdById, formatter),
        modifiedAudit: auditDisplay(field.lastModifiedDate, field.lastModifiedByName, field.lastModifiedById, formatter)
    }));
}

/**
 * 監査情報の表示値
 */
function auditDisplay(date, userName, userId, formatter) {
    // 取得対象外の日時を補完せず、ユーザー名やリンクも表示しない
    if (!date) {
        // 日時とユーザー名は未設定でリンクも非表示
        return { dateText: '—', userName: '—', url: '' };
    }
    // 画面とCSVで同じ日時表記を使用
    const dateText = formatter.format(new Date(date));
    // 同じAPI応答のユーザーIDだけを内部レコードリンクに使用
    const url = /^005[A-Za-z0-9]{12}(?:[A-Za-z0-9]{3})?$/u.test(userId || '') ? `/lightning/r/User/${userId}/view` : '';
    // 画面とCSVに日時と名前を別々に渡す
    return { dateText, userName: userName || '—', url: userName ? url : '' };
}
