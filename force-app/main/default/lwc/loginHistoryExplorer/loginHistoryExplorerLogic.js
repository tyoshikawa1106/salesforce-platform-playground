import TIME_ZONE from '@salesforce/i18n/timeZone';

// よく確認する履歴列を先頭に並べ、組織で追加された項目は末尾に表示
const HISTORY_WIDTHS = {
    LoginTime: 150,
    UserId: 170,
    LoginType: 175,
    Status: 160,
    SourceIp: 145,
    Application: 135,
    Browser: 115,
    Platform: 120,
    ForwardedForIp: 185,
    CountryIso: 100,
    LoginUrl: 230,
    LoginSubType: 155,
    AuthMethodReference: 180,
    AuthContextClassRef: 200,
    TlsProtocol: 140,
    CipherSuite: 200,
    ApiType: 120,
    ApiVersion: 130,
    ClientVersion: 175,
    OptionsIsGet: 155,
    OptionsIsPost: 155,
    AuthenticationServiceId: 175,
    LoginGeoId: 185,
    Id: 170
};
// 絞り込み項目を履歴上の列に対応付け
const FILTER_COLUMNS = {
    userId: 'UserId',
    loginType: 'LoginType',
    status: 'Status',
    sourceIp: 'SourceIp',
    application: 'Application',
    browser: 'Browser',
    platform: 'Platform',
    loginUrl: 'LoginUrl',
    loginSubType: 'LoginSubType',
    tlsProtocol: 'TlsProtocol',
    forwardedForIp: 'ForwardedForIp',
    countryIso: 'CountryIso',
    authMethodReference: 'AuthMethodReference',
    authContextClassRef: 'AuthContextClassRef',
    cipherSuite: 'CipherSuite',
    apiType: 'ApiType',
    apiVersion: 'ApiVersion',
    clientVersion: 'ClientVersion',
    optionsIsGet: 'OptionsIsGet',
    optionsIsPost: 'OptionsIsPost',
    authenticationServiceId: 'AuthenticationServiceId',
    loginGeoId: 'LoginGeoId',
    recordId: 'Id'
};

// 対象月・日別集計・CSV の日時を Salesforce 利用者のタイムゾーンに揃える。
const CLOCK = new Intl.DateTimeFormat('en-GB', {
    timeZone: TIME_ZONE,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    second: '2-digit',
    hourCycle: 'h23'
});

/**
 * ローカル日時の表示
 */
export function localTime(date) {
    // 日時の区切り文字は固定し、タイムゾーン変換は Intl に任せる。
    const p = Object.fromEntries(CLOCK.formatToParts(date).map((part) => [part.type, part.value]));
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
    // 検索用の年月だけを抽出
    return date.toISOString().slice(0, 7);
}

/**
 * 履歴の検索条件
 */
export function searchRequest(month, filters, cutoff) {
    // 月初日は Apex 側で実行ユーザーの午前0時として解釈する。
    const request = { monthStart: month + '-01', cutoff };
    // 列単位で照合する条件を格納
    const historyFilter = {};
    // 検索条件ごとに要求内の格納先を決定
    for (const [key, value] of Object.entries(filters)) {
        // 未入力の条件を除外
        if (!value)
            // 未指定の条件を要求から省略
            continue;
        // 個別に指定できる検索条件を区別
        if (['day', 'userId', 'status', 'sourceIp', 'loginType', 'recordId'].includes(key))
            // 直接検索できる値を要求の直下へ設定
            request[key] = value;
        // 履歴明細で照合できる項目かを確認
        else if (Object.hasOwn(FILTER_COLUMNS, key))
            // 明細照合用の条件に値を追加
            historyFilter[key] = value;
    }
    // 列条件がある場合だけ要求に追加
    if (Object.keys(historyFilter).length)
        // 指定された明細条件を検索要求へ連結
        request.historyFilter = historyFilter;
    // 指定のある条件をまとめて返却
    return request;
}

/** ログイン履歴の列見出し */
export function historyLabels(labels) {
    // 項目のキーを保持し、画面とCSVに使う見出しだけを整える。
    return Object.fromEntries(
        Object.entries(labels).map(([field, label]) => {
            // ID参照項目の末尾だけを除去し、ほかの項目名は組織の表記に従う。
            const heading = field.toLowerCase().endsWith('id') ? label.replace(/\s*ID$/iu, '') : label;
            // 履歴の主キーが単にIDと表示される場合も見出しを空にしない。
            return [field, heading || (field === 'Id' ? 'ログイン履歴' : field.replace(/Id$/u, ''))];
        })
    );
}

/**
 * 履歴の表示項目
 */
export function historyFields(labels) {
    // 定義済みの列を表示順に抽出
    const known = Object.keys(HISTORY_WIDTHS).filter((name) => Object.hasOwn(labels, name));
    // 組織固有の追加列を抽出
    const additional = Object.keys(labels)
        .filter((name) => !Object.hasOwn(HISTORY_WIDTHS, name))
        .sort();
    // 既知の列の後ろに追加列を配置
    return [...known, ...additional];
}

/**
 * 一覧の列定義
 */
export function columnsFor(labels) {
    // 表示順と見出しから一覧列を生成
    return historyFields(labels).map((fieldName) => ({
        fieldName: fieldName === 'UserId' ? 'userDisplayName' : fieldName,
        label: fieldName === 'UserId' ? 'ユーザー氏名' : labels[fieldName],
        type: 'text',
        initialWidth: HISTORY_WIDTHS[fieldName] || 160,
        wrapText: false,
        hideDefaultActions: false,
        cellAttributes: { class: 'slds-text-body_small' }
    }));
}

/**
 * 履歴の表示行
 */
export function displayRow(row, displayNames) {
    // ログイン日時を現地時刻に変換
    const formatted = { ...row, LoginTime: localTime(new Date(row.LoginTime)).replace(/-/g, '/') };
    // 氏名を取得できた場合だけ表示に反映
    if (displayNames)
        // 表示名が得られない場合はユーザーIDを表示
        formatted.userDisplayName = displayNames[row.UserId] || row.UserId;
    // 画面と出力で共用する履歴行を返却
    return formatted;
}

/**
 * グラフ集計への加算
 */
export function addToGroups(totals, page) {
    // 日別のキーは検索に使うローカル日付と一致させる。
    const dimensions = Object.entries(totals);
    // ページ内の履歴を内訳別に集計
    for (const row of page.records) {
        // ユーザー名が同一でも ID 単位で集計
        const day = localTime(new Date(row.LoginTime)).slice(0, 10);
        // 空欄も集計件数に含める。
        for (const [key, groups] of dimensions) {
            // 分類内で同じ値の履歴だけをまとめる。
            const raw = key === 'day' ? day : row[FILTER_COLUMNS[key]];
            // 未設定の集計値を空文字に統一
            const value = raw == null ? '' : String(raw);
            // 同じ値の集計済み区分を検索
            const existing = groups.get(value);
            // 既存の区分に件数を加算
            if (existing) {
                // 同じ分類の出現件数を加算
                existing.count++;
                // 集計済みの分類は新規作成を省略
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
    // 絞り込み項目ごとに対応する表示ラベルを参照
    for (const [key, field] of Object.entries(FILTER_COLUMNS)) {
        // ユーザー以外は項目名を見出しに使用
        if (key !== 'userId' && labels[field])
            // 組織のラベルを検索条件の見出しに使用
            titles[key] = labels[field];
    }
    // 共通グラフの入力形式に合わせる。
    return Object.entries(titles).map(([key, title]) => ({
        key,
        title,
        rows: [...totals[key].values()].sort((a, b) => {
            // 日別は日付の降順、その他は件数の降順とラベルの昇順で比較する。
            return key === 'day' ? b.label.localeCompare(a.label) : b.count - a.count || a.label.localeCompare(b.label);
        })
    }));
}

/**
 * CSV の行作成
 */
export function csvLine(row, fields) {
    // null の値は空欄で表現する。
    return (
        fields
            .map((key) => {
                // 数値の符号は維持し、文字列の数式だけを無効化
                const value = row[key];
                // 空白に続く数式や先頭の制御文字も保護
                const safe =
                    typeof value === 'string' && /^(?:[\t\r\n]|\s*[=+@＝＋－＠-])/u.test(value) ? "'" + value : value;
                // 改行はセル内に残し、引用符を二重化
                return '"' + String(safe ?? '').replace(/"/g, '""') + '"';
            })
            .join(',') + '\n'
    );
}

/**
 * CSV ファイル名
 */
export function csvFilename(period, month, date) {
    // 全期間出力では対象月を含めない。
    const scope =
        period === 'all' ? 'All' : (period === 'results' ? 'SearchResults' : 'Monthly') + month.replace('-', '');
    // 実行ユーザーの日時にミリ秒を加える。
    const stamp = localTime(date).replace(/\D/g, '') + String(date.getMilliseconds()).padStart(3, '0');
    // 出力範囲と時刻をファイル名に反映
    return 'LoginHistory' + scope + '_' + stamp + '.csv';
}

/**
 * エクスポートの中断通知
 */
export function loginHistoryExportSignal() {
    // 取消前の状態から出力を開始
    let aborted = false;
    // 出力確認を閉じる通知先を保持
    let closeModal;
    // 画面離脱を出力処理に通知する手段を提供
    return {
        /**
         * 処理が中断されたかを返す
         */
        get aborted() {
            // 取消済みかを呼び出し元に通知
            return aborted;
        },
        /**
         * 中断通知のリスナーを登録する
         */
        addEventListener(type, listener) {
            // 取消時の通知先を登録
            if (type === 'abort')
                // 中断時に閉じるモーダルの通知先を登録
                closeModal = listener;
        },
        /**
         * 中断通知のリスナーを解除する
         */
        removeEventListener(type, listener) {
            // 登録した通知先だけを解除
            if (type === 'abort' && closeModal === listener)
                // 終了済みのモーダルへの通知を解除
                closeModal = undefined;
        },
        /**
         * 処理を中断してリスナーに通知する
         */
        cancel() {
            // 同じ出力の二重取消を防止
            if (aborted)
                // 中断した出力から後続処理へ進まない
                return;
            // 進行中の取得からの保存を禁止
            aborted = true;
            // 開いている確認画面を終了
            closeModal?.();
            // 二重通知を防ぐため終了先を解除
            closeModal = undefined;
        }
    };
}

/**
 * レコード単位の照合要否
 */
export function needsRecordMatch(request) {
    // 取得後の列照合が必要か判定
    return Boolean(request.status || Object.keys(request.historyFilter || {}).length);
}

/**
 * 絞り込み項目の表示名
 */
export function filterCaptions(labels) {
    // 検索項目と表示用の見出しを対応付け
    return Object.fromEntries(
        Object.entries(FILTER_COLUMNS).map(([key, column]) => [
            key,
            { userId: 'ユーザー', sourceIp: 'IPアドレス' }[key] || labels[column]
        ])
    );
}

/**
 * 絞り込み条件の表示名
 */
export function filterLabel(key, value, username) {
    // ユーザーは識別子と表示名を区別
    if (key === 'userId')
        // ユーザー名が未取得なら検索値をそのまま表示
        return username || value;
    // 通常の候補は元の値で表示
    return value;
}

/**
 * 絞り込み候補グループの初期化
 */
export function emptyFilterGroups() {
    // 項目ごとに重複を除く候補一覧を初期化
    return Object.fromEntries(Object.keys(FILTER_COLUMNS).map((key) => [key, new Map()]));
}

/**
 * 履歴から絞り込み候補を収集
 */
export function collectFilterValues(groups, page) {
    // 候補を収集する履歴列を条件ごとに選択
    for (const [key, column] of Object.entries(FILTER_COLUMNS)) {
        // 今回のページから選択可能な値を抽出
        for (const record of page.records) {
            // 検索対象の列値を取得
            const raw = record[column];
            // 空の列を空文字に統一
            const value = raw == null ? '' : String(raw);
            // 未登録の有効な値だけを候補に追加
            if (value && !groups[key].has(value)) {
                // 表示名がある場合は候補に反映
                const label = filterLabel(key, value, page.displayNames?.[value] || page.usernames[value]);
                // ユーザーだけログイン名を補足
                const code = key === 'userId' ? page.usernames[value] : undefined;
                // 同じ検索値の名称とコードを一組だけ登録
                groups[key].set(value, { value, label, code });
            }
        }
    }
}

/**
 * 絞り込み候補の並べ替え
 */
export function sortedFilterValues(groups) {
    // 項目別の候補を表示順に変換
    return Object.fromEntries(
        Object.entries(groups).map(([key, group]) => [
            key,
            [...group.values()].sort((a, b) => a.label.localeCompare(b.label, 'ja'))
        ])
    );
}

/**
 * 絞り込み操作に使う表示情報
 */
export function filterControls(labels, values, choices, active, term, matches, index, start, username) {
    // 条件欄の見出しを取得
    const captions = filterCaptions(labels);
    // 利用可能な列だけ検索欄を生成
    return Object.entries(captions)
        .filter(([key]) => labels?.[FILTER_COLUMNS[key]])
        .map(([key, label]) => {
            // 編集中の選択値を取得
            const selected = values[key];
            // 未選択で操作中の項目だけ候補を表示
            const open = key === active && !selected;
            // 入力欄と候補リストを識別子で関連付け
            const listId = key + '-choices';
            // 選択状態と候補を表示用にまとめる
            return {
                key,
                label,
                open,
                total: matches.length,
                selected: Boolean(selected),
                listId,
                controlledList: open ? listId : undefined,
                clearLabel: label + 'の選択を解除',
                text: selected
                    ? choices?.[key]?.find((item) => item.value === selected)?.label ||
                      filterLabel(key, selected, username)
                    : open
                      ? term
                      : '',
                activeId: open && index >= 0 ? listId + '-' + index : undefined,
                objectApiName: key === 'userId' ? 'User' : undefined,
                containerClass: 'slds-combobox_container' + (selected ? ' slds-has-selection' : ''),
                controlClass:
                    'slds-combobox__form-element slds-input-has-icon ' +
                    (selected ? 'slds-input-has-icon_left-right' : 'slds-input-has-icon_right'),
                comboClass:
                    'slds-combobox slds-dropdown-trigger slds-dropdown-trigger_click' + (open ? ' slds-is-open' : ''),
                options: open
                    ? matches.slice(start, start + 30).map((item, offset) => ({
                          ...item,
                          id: listId + '-' + (start + offset),
                          active: index === start + offset,
                          position: start + offset + 1,
                          optionClass:
                              'slds-listbox__option slds-listbox__option_entity slds-media slds-media_small' +
                              (index === start + offset ? ' slds-has-focus' : '')
                      }))
                    : []
            };
        });
}
