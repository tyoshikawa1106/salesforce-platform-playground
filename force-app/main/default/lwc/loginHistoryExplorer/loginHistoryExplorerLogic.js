import TIME_ZONE from '@salesforce/i18n/timeZone';

// よく確認する履歴列を先頭に並べ、組織で追加された項目は末尾に表示する。
const HISTORY_WIDTHS = {
    LoginTime: 150, UserId: 170, LoginType: 175, Status: 160, SourceIp: 145, Application: 135,
    Browser: 115, Platform: 120, ForwardedForIp: 185, CountryIso: 100, LoginUrl: 230, LoginSubType: 155,
    AuthMethodReference: 180, AuthContextClassRef: 200, TlsProtocol: 140, CipherSuite: 200,
    ApiType: 120, ApiVersion: 130, ClientVersion: 175, OptionsIsGet: 155, OptionsIsPost: 155,
    AuthenticationServiceId: 175, LoginGeoId: 185, Id: 170
};
const FILTER_COLUMNS = {
    userId: 'UserId', loginType: 'LoginType', status: 'Status',
    sourceIp: 'SourceIp', application: 'Application', browser: 'Browser', platform: 'Platform',
    loginUrl: 'LoginUrl', loginSubType: 'LoginSubType', tlsProtocol: 'TlsProtocol',
    forwardedForIp: 'ForwardedForIp', countryIso: 'CountryIso', authMethodReference: 'AuthMethodReference',
    authContextClassRef: 'AuthContextClassRef', cipherSuite: 'CipherSuite', apiType: 'ApiType', apiVersion: 'ApiVersion',
    clientVersion: 'ClientVersion', optionsIsGet: 'OptionsIsGet', optionsIsPost: 'OptionsIsPost',
    authenticationServiceId: 'AuthenticationServiceId', loginGeoId: 'LoginGeoId', recordId: 'Id'
};

// 対象月・日別集計・CSV の日時を Salesforce 利用者のタイムゾーンに揃える。
const CLOCK = new Intl.DateTimeFormat('en-GB', {
    timeZone: TIME_ZONE, year: 'numeric', month: '2-digit', day: '2-digit',
    hour: '2-digit', minute: '2-digit', second: '2-digit', hourCycle: 'h23'
});

// ブラウザーの言語に依存しない検索日付と表示時刻を作る。
export function localTime(date) {
    // 日時の区切り文字は固定し、タイムゾーン変換は Intl に任せる。
    const p = Object.fromEntries(CLOCK.formatToParts(date).map(part => [part.type, part.value]));
    // ソートと日単位の絞り込みに同じ年月日を使う。
    return p.year + '-' + p.month + '-' + p.day + ' ' + p.hour + ':' + p.minute + ':' + p.second;
}

// 年の境界を越えて対象月を移動する。
export function shiftMonth(month, delta) {
    // 月末の日数による繰り上がりを避けて月初から移動する。
    const date = new Date(month + '-01T00:00:00Z');
    // 表示月には UTC の年月だけを利用する。
    date.setUTCMonth(date.getUTCMonth() + delta);
    return date.toISOString().slice(0, 7);
}

// 未指定条件は Apex へ渡さず、未選択の参照 ID を空文字にしない。
export function searchRequest(month, filters, cutoff) {
    // 月初日は Apex 側で実行ユーザーの午前0時として解釈する。
    const request = { monthStart: month + '-01', cutoff };
    const historyFilter = {};
    for (const [key, value] of Object.entries(filters)) {
        if (!value) continue;
        if (['day', 'userId', 'status', 'sourceIp', 'loginType', 'recordId'].includes(key)) request[key] = value;
        else if (Object.hasOwn(FILTER_COLUMNS, key)) historyFilter[key] = value;
    }
    if (Object.keys(historyFilter).length) request.historyFilter = historyFilter;
    return request;
}

// CSV に含める履歴本体の全項目を、一覧の表示状態から独立して確定する。
export function historyFields(labels) {
    const known = Object.keys(HISTORY_WIDTHS).filter(name => Object.hasOwn(labels, name));
    const additional = Object.keys(labels).filter(name => !Object.hasOwn(HISTORY_WIDTHS, name)).sort();
    return [...known, ...additional];
}

// Salesforce の項目ラベルから表の列定義を作る。
export function columnsFor(labels) {
    return historyFields(labels).map(fieldName => ({
        fieldName: fieldName === 'UserId' ? 'userDisplayName' : fieldName,
        label: fieldName === 'UserId' ? 'ユーザー氏名' : labels[fieldName],
        type: 'text', initialWidth: HISTORY_WIDTHS[fieldName] || 160,
        wrapText: true, hideDefaultActions: true
    }));
}

// 表示とCSV用には実行ユーザーの現地時刻を使う。
export function displayRow(row, displayNames) {
    const formatted = { ...row, LoginTime: localTime(new Date(row.LoginTime)).replace(/-/g, '/') };
    if (displayNames) formatted.userDisplayName = displayNames[row.UserId] || row.UserId;
    return formatted;
}



// 全ページを保持せず、分類ごとの件数だけを積み上げる。
export function addToGroups(totals, page) {
    // 日別のキーは検索に使うローカル日付と一致させる。
    const dimensions = Object.entries(totals);
    for (const row of page.records) {
        // ユーザー名が同一でも ID 単位で集計する。
        const day = localTime(new Date(row.LoginTime)).slice(0, 10);
        // 空欄も集計件数に含める。
        for (const [key, groups] of dimensions) {
            // 分類内で同じ値の履歴だけをまとめる。
            const raw = key === 'day' ? day : row[FILTER_COLUMNS[key]];
            const value = raw == null ? '' : String(raw);
            const existing = groups.get(value);
            if (existing) {
                existing.count++;
                continue;
            }
            // ユーザー以外の表示名は取得値をそのまま使う。
            const label = key === 'userId' ? page.usernames[value] || value : value;
            // 空欄の棒は件数のみ表示する。
            groups.set(value, { label: label || '-', count: 1, filter: value ? { [key]: value } : null });
        }
    }
}

// 履歴の検索条件を引き継げる順序付きのグラフを作る。
export function chartGroups(totals, labels) {
    // 日付だけは新しい順、ほかの分類は件数順にする。
    const titles = { userId: 'ユーザー名', day: '日付' };
    for (const [key, field] of Object.entries(FILTER_COLUMNS)) {
        if (key !== 'userId' && labels[field]) titles[key] = labels[field];
    }
    // 共通グラフの入力形式に合わせる。
    return Object.entries(titles).map(([key, title]) => ({
        key, title, rows: [...totals[key].values()].sort((a, b) => (key === 'day' ? b.label.localeCompare(a.label) : b.count - a.count || a.label.localeCompare(b.label)))
    }));
}

// 引用符・改行を含むセルも単一の CSV 項目として保存する。
export function csvLine(row, fields) {
    // null の値は空欄で表現する。
    return fields.map(key => '"' + String(row[key] ?? '').replace(/"/g, '""') + '"').join(',') + '\n';
}

// 対象月と出力時刻をファイル名から判別できるようにする。
export function csvFilename(period, month, date) {
    // 全期間出力では対象月を含めない。
    const scope = period === 'all' ? 'All' : (period === 'results' ? 'SearchResults' : 'Monthly') + month.replace('-', '');
    // 実行ユーザーの日時にミリ秒を加える。
    const stamp = localTime(date).replace(/\D/g, '') + String(date.getMilliseconds()).padStart(3, '0');
    return 'LoginHistory' + scope + '_' + stamp + '.csv';
}

// 履歴画面が開いた1件のCSV確認を、月変更・画面離脱・権限失効時に閉じる。
export function loginHistoryExportSignal() {
    let aborted = false;
    let closeModal;
    return {
        get aborted() { return aborted; },
        addEventListener(type, listener) {
            if (type === 'abort') closeModal = listener;
        },
        removeEventListener(type, listener) {
            if (type === 'abort' && closeModal === listener) closeModal = undefined;
        },
        cancel() {
            if (aborted) return;
            aborted = true;
            closeModal?.();
            closeModal = undefined;
        }
    };
}

// 候補の値と表示名は、対象月に実在する履歴行から組み立てる。
export function needsRecordMatch(request) {
    return Boolean(request.status || Object.keys(request.historyFilter || {}).length);
}

export function filterCaptions(labels) {
    return Object.fromEntries(Object.entries(FILTER_COLUMNS).map(([key, column]) =>
        [key, { userId: 'ユーザー', sourceIp: 'IPアドレス' }[key] || labels[column]]));
}

export function filterLabel(key, value, username) {
    if (key === 'userId') return username || value;
    return value;
}

export function emptyFilterGroups() {
    return Object.fromEntries(Object.keys(FILTER_COLUMNS).map(key => [key, new Map()]));
}

export function collectFilterValues(groups, page) {
    for (const [key, column] of Object.entries(FILTER_COLUMNS)) {
        for (const record of page.records) {
            const raw = record[column];
            const value = raw == null ? '' : String(raw);
            if (value && !groups[key].has(value)) {
                const label = filterLabel(key, value, page.displayNames?.[value] || page.usernames[value]);
                const code = key === 'userId' ? page.usernames[value] : undefined;
                groups[key].set(value, { value, label, code });
            }
        }
    }
}

export function sortedFilterValues(groups) {
    return Object.fromEntries(Object.entries(groups).map(([key, group]) => [
        key, [...group.values()].sort((a, b) => a.label.localeCompare(b.label, 'ja'))
    ]));
}

export function filterControls(labels, values, choices, active, term, matches, index, start, username) {
    const captions = filterCaptions(labels);
    return Object.entries(captions).filter(([key]) => labels?.[FILTER_COLUMNS[key]]).map(([key, label]) => {
        const selected = values[key];
        const open = key === active && !selected;
        const listId = key + '-choices';
        return {
            key, label, open, total: matches.length, selected: Boolean(selected), listId, controlledList: open ? listId : undefined, clearLabel: label + 'の選択を解除',
            text: selected ? choices?.[key]?.find(item => item.value === selected)?.label || filterLabel(key, selected, username) : open ? term : '',
            activeId: open && index >= 0 ? listId + '-' + index : undefined,
            objectApiName: key === 'userId' ? 'User' : undefined,
            containerClass: 'slds-combobox_container' + (selected ? ' slds-has-selection' : ''),
            controlClass: 'slds-combobox__form-element slds-input-has-icon ' +
                (selected ? 'slds-input-has-icon_left-right' : 'slds-input-has-icon_right'),
            inputClass: 'slds-input slds-combobox__input' + (selected ? ' slds-combobox__input-value' : ''),
            comboClass: 'slds-combobox slds-dropdown-trigger slds-dropdown-trigger_click' + (open ? ' slds-is-open' : ''),
            options: open ? matches.slice(start, start + 30).map((item, offset) => ({
                ...item, id: listId + '-' + (start + offset), active: index === start + offset,
                position: start + offset + 1,
                optionClass: 'slds-listbox__option slds-listbox__option_entity slds-media slds-media_small' + (index === start + offset ? ' slds-has-focus' : '')
            })) : []
        };
    });
}
