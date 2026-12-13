import TIME_ZONE from '@salesforce/i18n/timeZone';

// よく確認する履歴列を先頭に並べ、組織で追加された項目は末尾に表示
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

/**
 * ローカル日時の表示
 */
export function localTime(date) {
    // 日時の区切り文字は固定し、タイムゾーン変換は Intl に任せる。
    const p = Object.fromEntries(CLOCK.formatToParts(date).map(part => [part.type, part.value]));
    // ソートと日単位の絞り込みに同じ年月日を使う。
    return p.year + '-' + p.month + '-' + p.day + ' ' + p.hour + ':' + p.minute + ':' + p.second;
}

/**
 * 対象月の移動
 */
export function shiftMonth(month, delta) {
    // 月末の日数による繰り上がりを避けて月初から移動
    const date = new Date(month + '-01T00:00:00Z');
    // 表示月には UTC の年月だけを利用する。
    date.setUTCMonth(date.getUTCMonth() + delta);
    return date.toISOString().slice(0, 7);
}

/**
 * 履歴の検索条件
 */
export function searchRequest(month, filters, cutoff) {
    // 月初日は Apex 側で実行ユーザーの午前0時として解釈する。
    const request = { monthStart: month + '-01', cutoff };
    const historyFilter = {};
    for (const [key, value] of Object.entries(filters)) {
        if (!value)
            continue;
        if (['day', 'userId', 'status', 'sourceIp', 'loginType', 'recordId'].includes(key))
            request[key] = value;
        else if (Object.hasOwn(FILTER_COLUMNS, key))
            historyFilter[key] = value;
    }
    if (Object.keys(historyFilter).length)
        request.historyFilter = historyFilter;
    return request;
}

/** ログイン履歴の列見出し */
export function historyLabels(labels) {
    // 項目のキーを保持し、画面とCSVに使う見出しだけを整える。
    return Object.fromEntries(Object.entries(labels).map(([field, label]) => {
        // ID参照項目の末尾だけを除去し、ほかの項目名は組織の表記に従う。
        const heading = field.toLowerCase().endsWith('id') ? label.replace(/\s*ID$/iu, '') : label;
        // 履歴の主キーが単にIDと表示される場合も見出しを空にしない。
        return [field, heading || (field === 'Id' ? 'ログイン履歴' : field.replace(/Id$/u, ''))];
    }));
}

/**
 * 履歴の表示項目
 */
export function historyFields(labels) {
    const known = Object.keys(HISTORY_WIDTHS).filter(name => Object.hasOwn(labels, name));
    const additional = Object.keys(labels).filter(name => !Object.hasOwn(HISTORY_WIDTHS, name)).sort();
    return [...known, ...additional];
}

/**
 * 一覧の列定義
 */
export function columnsFor(labels) {
    return historyFields(labels).map(fieldName => ({
        fieldName: fieldName === 'UserId' ? 'userDisplayName' : fieldName,
        label: fieldName === 'UserId' ? 'ユーザー氏名' : labels[fieldName],
        type: 'text', initialWidth: HISTORY_WIDTHS[fieldName] || 160,
        wrapText: true, hideDefaultActions: true, cellAttributes: { class: 'slds-text-body_small slds-border_right' }
    }));
}

/**
 * 履歴の表示行
 */
export function displayRow(row, displayNames) {
    const formatted = { ...row, LoginTime: localTime(new Date(row.LoginTime)).replace(/-/g, '/') };
    if (displayNames)
        formatted.userDisplayName = displayNames[row.UserId] || row.UserId;
    return formatted;
}



/**
 * グラフ集計への加算
 */
export function addToGroups(totals, page) {
    // 日別のキーは検索に使うローカル日付と一致させる。
    const dimensions = Object.entries(totals);
    for (const row of page.records) {
        // ユーザー名が同一でも ID 単位で集計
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
            // 空欄の棒は件数のみ表示
            groups.set(value, { label: label || '-', count: 1, filter: value ? { [key]: value } : null });
        }
    }
}

/**
 * グラフ用の集計結果
 */
export function chartGroups(totals, labels) {
    // 日付だけは新しい順、ほかの分類は件数順にする。
    const titles = { userId: 'ユーザー名', day: '日付' };
    for (const [key, field] of Object.entries(FILTER_COLUMNS)) {
        if (key !== 'userId' && labels[field])
            titles[key] = labels[field];
    }
    // 共通グラフの入力形式に合わせる。
    return Object.entries(titles).map(([key, title]) => ({
        key, title, rows: [...totals[key].values()].sort((a, b) => (key === 'day' ? b.label.localeCompare(a.label) : b.count - a.count || a.label.localeCompare(b.label)))
    }));
}

/**
 * CSV の行作成
 */
export function csvLine(row, fields) {
    // null の値は空欄で表現する。
    return fields.map(key => {
        // 数値の符号は維持し、文字列の数式だけを無効化
        const value = row[key];
        // 空白に続く数式や先頭の制御文字も保護
        const safe = typeof value === 'string' && /^(?:[\t\r\n]|\s*[=+@＝＋－＠-])/u.test(value) ? "'" + value : value;
        // 改行はセル内に残し、引用符を二重化
        return '"' + String(safe ?? '').replace(/"/g, '""') + '"';
    }).join(',') + '\n';
}

/**
 * CSV ファイル名
 */
export function csvFilename(period, month, date) {
    // 全期間出力では対象月を含めない。
    const scope = period === 'all' ? 'All' : (period === 'results' ? 'SearchResults' : 'Monthly') + month.replace('-', '');
    // 実行ユーザーの日時にミリ秒を加える。
    const stamp = localTime(date).replace(/\D/g, '') + String(date.getMilliseconds()).padStart(3, '0');
    return 'LoginHistory' + scope + '_' + stamp + '.csv';
}

/**
 * エクスポートの中断通知
 */
export function loginHistoryExportSignal() {
    let aborted = false;
    let closeModal;
    return {
        /**
         * 処理が中断されたかを返す
         */
        get aborted() {
            return aborted;
        },
        /**
         * 中断通知のリスナーを登録する
         */
        addEventListener(type, listener) {
            if (type === 'abort')
                closeModal = listener;
        },
        /**
         * 中断通知のリスナーを解除する
         */
        removeEventListener(type, listener) {
            if (type === 'abort' && closeModal === listener)
                closeModal = undefined;
        },
        /**
         * 処理を中断してリスナーに通知する
         */
        cancel() {
            if (aborted)
                return;
            aborted = true;
            closeModal?.();
            closeModal = undefined;
        }
    };
}

/**
 * レコード単位の照合要否
 */
export function needsRecordMatch(request) {
    return Boolean(request.status || Object.keys(request.historyFilter || {}).length);
}

/**
 * 絞り込み項目の表示名
 */
export function filterCaptions(labels) {
    return Object.fromEntries(Object.entries(FILTER_COLUMNS).map(([key, column]) =>
        [key, { userId: 'ユーザー', sourceIp: 'IPアドレス' }[key] || labels[column]]));
}

/**
 * 絞り込み条件の表示名
 */
export function filterLabel(key, value, username) {
    if (key === 'userId')
        return username || value;
    return value;
}

/**
 * 絞り込み候補グループの初期化
 */
export function emptyFilterGroups() {
    return Object.fromEntries(Object.keys(FILTER_COLUMNS).map(key => [key, new Map()]));
}

/**
 * 履歴から絞り込み候補を収集
 */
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

/**
 * 絞り込み候補の並べ替え
 */
export function sortedFilterValues(groups) {
    return Object.fromEntries(Object.entries(groups).map(([key, group]) => [
        key, [...group.values()].sort((a, b) => a.label.localeCompare(b.label, 'ja'))
    ]));
}

/**
 * 絞り込み操作に使う表示情報
 */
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
            comboClass: 'slds-combobox slds-dropdown-trigger slds-dropdown-trigger_click' + (open ? ' slds-is-open' : ''),
            options: open ? matches.slice(start, start + 30).map((item, offset) => ({
                ...item, id: listId + '-' + (start + offset), active: index === start + offset,
                position: start + offset + 1,
                optionClass: 'slds-listbox__option slds-listbox__option_entity slds-media slds-media_small' + (index === start + offset ? ' slds-has-focus' : '')
            })) : []
        };
    });
}
