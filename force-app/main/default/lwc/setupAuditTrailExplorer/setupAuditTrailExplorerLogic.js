import TIME_ZONE from '@salesforce/i18n/timeZone';

// 一覧の取得件数、照合の区切り、表示行番号に共通のページサイズを使う。
export const PAGE_SIZE = 1000;

// 履歴の日時を一覧で統一する列書式
const DATE_COLUMN = {
    type: 'date',
    initialWidth: 185,
    typeAttributes: {
        year: 'numeric',
        month: '2-digit',
        day: '2-digit',
        hour: '2-digit',
        minute: '2-digit',
        second: '2-digit',
        timeZone: TIME_ZONE
    }
};

// 一覧とCSVの列順。
const HISTORY_FIELDS = [
    ['CreatedDate', DATE_COLUMN],
    ['Username', { fieldName: 'displayedUser', initialWidth: 300 }],
    ['ResponsibleNamespacePrefix', { initialWidth: 165 }],
    ['Action', { initialWidth: 240 }],
    ['Display', { initialWidth: 500 }],
    ['Section', { initialWidth: 240 }],
    ['DelegateUser', { initialWidth: 175 }],
    ['Id', { initialWidth: 180 }],
    ['CreatedById', { initialWidth: 180 }],
    ['SystemModstamp', DATE_COLUMN],
    ['CreatedByContext', { initialWidth: 195 }],
    ['CreatedByIssuer', { initialWidth: 195 }]
];

// 見出しとデータの両方で表計算ソフトの数式開始を検出
const CSV_FORMULA = /^(?:[\t\r\n]|\s*[=+@＝＋－＠-])/u;

/**
 * 履歴一覧の列定義
 */
export function historyColumnDefinitions(labels) {
    // 画面に表示する列を順番に格納
    const columns = [];
    // CSVの見出しを出力順に格納
    const header = [];
    // 履歴定義の順序で出力列と画面列を組み立て
    for (const [field, settings] of HISTORY_FIELDS) {
        // 利用者の言語で項目名を取得
        const label = labels[field];
        // 見出しを取得できない列を除外
        if (!label)
            // 見出しが不足したままの出力を防止
            throw new Error('設定変更履歴の項目ラベルを取得できませんでした。もう一度お試しください。');
        // 区切り文字や数式として扱われる見出しを保護
        header.push(/[,"\r\n]/.test(label) || CSV_FORMULA.test(label) ? csvCell(label) : label);
        // 一覧にも実行ユーザーの項目ラベルを反映
        columns.push({
            fieldName: field,
            label,
            ...settings,
            wrapText: false,
            hideDefaultActions: false,
            cellAttributes: { class: 'slds-text-body_small' }
        });
    }
    // 一覧の列とCSVの先頭行を返却
    return { columns, csvHeader: header.join(',') + '\n' };
}

// 初期表示の対象月には実行ユーザーのタイムゾーンを使う。
const DAY_FORMAT = new Intl.DateTimeFormat('en', {
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    timeZone: TIME_ZONE
});

/**
 * 現地日付への変換
 */
function localDay(date) {
    // 表示用の並び順や区切り文字に依存せず、Apex の Date と同じキーにする。
    const parts = DAY_FORMAT.formatToParts(date);
    // 現地の日付を年月日順に組み立てる
    return ['year', 'month', 'day'].map((type) => parts.find((part) => part.type === type).value).join('-');
}

/**
 * 現在の年月
 */
export function currentMonth() {
    // 現在の現地時刻から対象月を選択
    return localDay(new Date()).slice(0, 7);
}

/**
 * 対象月の移動
 */
export function offsetMonth(month, offset) {
    // 月初を基準にして月末の日数差を避ける。
    const date = new Date(month + '-01T00:00:00Z');
    // 年境界も含めて指定月数だけ移動
    date.setUTCMonth(date.getUTCMonth() + offset);
    // 月選択に使う部分を取り出す。
    return date.toISOString().slice(0, 7);
}

// CSVの時刻を実行ユーザーのタイムゾーンで表し、時の先頭をゼロで埋めない。
const CSV_DATE_FORMAT = new Intl.DateTimeFormat('ja-JP', {
    calendar: 'gregory',
    timeZone: TIME_ZONE,
    timeZoneName: 'short',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hour: 'numeric',
    minute: '2-digit',
    second: '2-digit',
    hourCycle: 'h23'
});

/**
 * 設定変更履歴の CSV ファイル名
 */
export function auditCsvFileName(base, date) {
    // 一覧と同じ利用者タイムゾーンで時刻の各部分を取り出す。
    const values = Object.fromEntries(CSV_DATE_FORMAT.formatToParts(date).map((part) => [part.type, part.value]));
    // 明細表示では1桁になる時も、ファイル名では2桁にそろえる。
    return `${base}_${values.year}${values.month}${values.day}${values.hour.padStart(2, '0')}${values.minute}${values.second}${String(date.getMilliseconds()).padStart(3, '0')}.csv`;
}

/**
 * 次ページのカーソル
 */
export function pageCursor({ nextId, nextTime }) {
    // 同一日時の履歴を区別できるようIDと日時を組にする。
    return { nextId, nextTime };
}

/**
 * 一致行のページ境界
 */
export function matchPageBoundary(records, placesLeft, sourceCursor) {
    // このバッチ内に次の一致行があれば、最後に表示する行の直後から再開できる。
    if (records.length > placesLeft) {
        // 作成日時が同じ履歴をID順に区別
        const last = records[placesLeft - 1];
        // 最終履歴を次ページの開始境界に指定
        return { next: { nextId: last.Id, nextTime: last.CreatedDate }, probe: null };
    }
    // 元データの終端なら、表示件数にかかわらず次ページはない。
    if (!sourceCursor.nextId)
        // 元の履歴の末尾なら次ページ確認を省略
        return { next: {}, probe: null };
    // ちょうど満杯なら表示を先に行い、その先に一致行があるかを調べる。
    if (records.length === placesLeft)
        // 表示枠が埋まった境界から続きの有無を確認
        return { next: {}, probe: sourceCursor };
    // 一致行が不足しているので、次の元ページからもこの表示ページに取り込む。
    return null;
}

/**
 * レコード ID の一致判定
 */
export function sameRecordIds(ids, records) {
    // 検索時のIDと取得行の件数と並びを照合
    return ids.length === records.length && ids.every((id, index) => id === records[index].Id);
}

/**
 * 未表示の一致行
 */
export function remainingMatchRecords(batch, start) {
    // 直前の照会結果があるか確認
    if (!batch) {
        // 再利用できる明細がないことを通知
        return undefined;
    }
    // 照会開始位置が一致するか判定
    if (start.nextId === batch.start.nextId && start.nextTime === batch.start.nextTime) {
        // 同じ境界から取得した全行を再利用
        return batch.records;
    }
    // 途中から再開する履歴IDを確認
    if (start.nextId) {
        // 前回の取得行から再開位置を検索
        const index = batch.records.findIndex((row) => row.Id === start.nextId && row.CreatedDate === start.nextTime);
        // 指定した境界が明細に含まれるか判定
        if (index >= 0) {
            // 境界の次の履歴から返却
            return batch.records.slice(index + 1);
        }
    }
    // 照会のやり直しが必要な場合は未取得を通知
    return undefined;
}

// ユーザー以外の検索候補を履歴から収集する。
export const FILTER_OPTION_FIELDS = ['action', 'namespacePrefix', 'section', 'delegateUser'];

/**
 * 絞り込み候補の分類
 */
export function filterOptionGroups() {
    // ページ間で共有する集合を項目別に用意する。
    return Object.fromEntries(FILTER_OPTION_FIELDS.map((field) => [field, new Set()]));
}

/**
 * 履歴からの絞り込み候補の収集
 */
export function collectFilterOptions(buckets) {
    // 項目候補とユーザーの検索情報を同じ走査で集める。
    const groups = filterOptionGroups();
    // 変更者IDとログイン名を対応付ける一覧を初期化
    const userOptions = {};
    // 表示用の氏名をID別に保持
    const userNames = {};
    // 各集計行から候補値を取り出す。
    for (const bucket of buckets) {
        // ログイン名と表示名は取得できたものを個別に保持
        if (bucket.userId && bucket.loginName) {
            // ログイン名をユーザー選択肢に登録
            userOptions[bucket.userId] = bucket.loginName;
        }
        // 変更者のIDと氏名がそろった場合だけ採用
        if (bucket.userId && bucket.userName) {
            // 利用者の表示名をIDで参照可能にする
            userNames[bucket.userId] = bucket.userName;
        }
        // 検索可能な項目だけを調べる。
        for (const field of FILTER_OPTION_FIELDS) {
            // 未設定値は選択候補から外す。
            if (bucket[field]) {
                // 別の集計行にある同じ候補を一つにまとめる。
                groups[field].add(bucket[field]);
            }
        }
    }
    // 全集計行を読み終えてから候補を表示順に揃える。
    return { userOptions, userNames, filterOptions: sortFilterOptions(groups) };
}

/**
 * 絞り込み候補の並べ替え
 */
export function sortFilterOptions(groups) {
    // 項目ごとの集合を日本語の照合順に並べた配列へ変換
    return Object.fromEntries(
        FILTER_OPTION_FIELDS.map((field) => [
            field,
            [...groups[field]].sort((left, right) => left.localeCompare(right, 'ja'))
        ])
    );
}

/**
 * 履歴の表示行
 */
export function historyRow(row) {
    // 履歴の各項目を保持し、参照先のユーザー名を一覧用に追加
    return { ...row, displayedUser: row.CreatedBy?.Username };
}

/**
 * CSV セルのエスケープ
 */
function csvCell(value) {
    // セル内の改行を保持し、引用符を二重にして囲む。
    const text = typeof value === 'string' && CSV_FORMULA.test(value) ? "'" + value : String(value ?? '');
    // セル全体を引用し、区切り文字をデータとして維持
    return '"' + (text.includes('"') ? text.replaceAll('"', '""') : text) + '"';
}

/**
 * エクスポートの中断通知
 */
export function auditExportSignal() {
    // 出力を取り消していない状態で開始
    let aborted = false;
    // 取消通知の送信先を重複なく保持
    const listeners = new Set();
    // 出力処理に取消状態と通知先を公開
    return {
        /**
         * 処理が中断されたかを返す
         */
        get aborted() {
            // 出力の取消状態を通知
            return aborted;
        },
        /**
         * 中断通知のリスナーを登録する
         */
        addEventListener(type, listener) {
            // 取消通知の受信先を追加
            if (type === 'abort')
                // 出力中断の通知先を登録
                listeners.add(listener);
        },
        /**
         * 中断通知のリスナーを解除する
         */
        removeEventListener(type, listener) {
            // 解除した受信先への通知を停止
            if (type === 'abort')
                // 完了した処理を中断通知から解除
                listeners.delete(listener);
        },
        /**
         * 処理を中断してリスナーに通知する
         */
        cancel() {
            // 取消通知の重複を防止
            if (aborted)
                // 中断した出力から後続処理へ進まない
                return;
            // 進行中の取得からの保存を禁止
            aborted = true;
            // 待機している操作に中断を伝達
            listeners.forEach((listener) => listener());
            // 通知後は終了したモーダルへの参照を破棄
            listeners.clear();
        }
    };
}

/**
 * 履歴ページの CSV 変換
 */
export function formatCsvPage(records) {
    // 同じ秒に続く履歴で日時の書式変換を共有
    let lastDate;
    // 直前の履歴に対応する日時文字列を保持
    let formattedDate;
    // 取得順を維持して各履歴を一行にする。
    return records
        .map((row) => {
            // 日時が変わったときだけ変換し直す。
            if (row.CreatedDate !== lastDate) {
                // 次の履歴との比較に使う元の日時を保持
                lastDate = row.CreatedDate;
                // 秒とタイムゾーンを含む日時に整える。
                formattedDate = CSV_DATE_FORMAT.format(new Date(lastDate));
            }
            // タイムスタンプがない行は空欄を使用
            let stamp = '';
            // 更新日時がある場合だけ整形
            if (row.SystemModstamp) {
                // 作成日時と同じなら整形済みの日時を再利用
                stamp =
                    row.SystemModstamp === row.CreatedDate
                        ? formattedDate
                        : CSV_DATE_FORMAT.format(new Date(row.SystemModstamp));
            }
            // 既存の7列に続けて監査レコード自身のID・更新日時・認証情報を書く。
            return (
                [
                    formattedDate,
                    row.CreatedBy?.Username,
                    row.ResponsibleNamespacePrefix,
                    row.Action,
                    row.Display,
                    row.Section,
                    row.DelegateUser,
                    row.Id,
                    row.CreatedById,
                    stamp,
                    row.CreatedByContext,
                    row.CreatedByIssuer
                ]
                    .map(csvCell)
                    .join(',') + '\n'
            );
        })
        .join('');
}

/**
 * 日付の選択候補
 */
export function buildDateOptions(monthDate) {
    // 月末を算出するため月初をUTCで扱う。
    const firstDay = new Date(monthDate + 'T00:00:00Z');
    // 翌月の直前の日から月の日数を求める。
    const days = new Date(Date.UTC(firstDay.getUTCFullYear(), firstDay.getUTCMonth() + 1, 0)).getUTCDate();
    // 直近の日から選べる順に日付を並べる。
    const dates = Array.from(
        { length: days },
        (_, index) => monthDate.slice(0, 8) + String(days - index).padStart(2, '0')
    );
    // 日付を限定しない選択肢を先頭に加える。
    return [{ label: 'すべて', value: '' }, ...dates.map((value) => ({ label: value, value }))];
}

// 5行ほどの可視範囲と、その前後のスクロール用の行だけを描画する。
export const LOOKUP_WINDOW = 16;

/**
 * 検索候補の表示名
 */
function lookupLabel(field, value, { userNames, userOptions, delegateNames }) {
    // 変更者の氏名を表示する項目か判定
    if (field === 'userId') {
        // 氏名がない場合はログイン名を使用
        return userNames[value] || userOptions[value] || '';
    }
    // 代理ユーザーの表記を候補に合わせて統一
    return field === 'delegateUser' ? delegateNames?.[value.toLowerCase()] || value : value;
}

/**
 * 検索語に一致する候補
 */
export function matchingLookupValues(field, input, sources) {
    // 検索項目に対応する候補を抽出
    const candidates = field === 'userId' ? Object.keys(sources.userOptions) : (sources.filterOptions?.[field] ?? []);
    // 前後空白と大文字小文字の差を吸収
    const term = input.trim().toLocaleLowerCase();
    // 検索語が未指定か確認
    if (!term) {
        // 未入力なら全候補を表示
        return candidates;
    }
    // 入力語に一致する候補だけを表示
    return candidates.filter(
        (value) =>
            value.toLocaleLowerCase().includes(term) ||
            lookupLabel(field, value, sources).toLocaleLowerCase().includes(term) ||
            (field === 'userId' && sources.userOptions[value]?.toLocaleLowerCase().includes(term))
    );
}

// 名前検索できる条件と表示ラベルの組み合わせ
const LOOKUP_FIELDS = [
    { key: 'userId', label: 'ユーザー' },
    { key: 'namespacePrefix', label: '名前空間プレフィックス' },
    { key: 'action', label: 'アクション' },
    { key: 'section', label: 'セクション' },
    { key: 'delegateUser', label: '代理ユーザー' }
];

/**
 * 適用中の絞り込み条件名
 */
export function appliedFilterLabels(filters, sources) {
    // 日付を指定した場合は条件の先頭に表示
    const labels = filters.day ? ['日付：' + filters.day] : [];
    // 指定済みの絞り込みを表示順に確認
    for (const { key, label } of LOOKUP_FIELDS) {
        // 指定された検索条件だけを採用
        if (filters[key]) {
            // 表示名がなければ条件値を直接案内
            labels.push(label + '：' + (lookupLabel(key, filters[key], sources) || filters[key]));
        }
    }
    // 適用中の条件を表示順に返却
    return labels;
}

/**
 * 絞り込み欄の表示データ
 */
export function buildFilterFields({
    sources,
    selectedValues,
    lookupField,
    lookupTerm,
    lookupIndex,
    matches,
    start,
    rowHeight
}) {
    // 候補を検索できる項目ごとに入力欄を構成
    return LOOKUP_FIELDS.map(({ key, label }) => {
        // 利用者の氏名を表示する欄かを判定
        const isUserLookup = key === 'userId' || key === 'delegateUser';
        // 項目別の選択値を取り出す。
        const selected = selectedValues[key];
        // 閉じている欄は選択状態だけを表示
        const open = lookupField === key && !selected;
        // 入力欄の表示状態と識別子をまとめる
        const field = {
            key,
            label,
            open,
            selected: Boolean(selected),
            objectApiName: isUserLookup ? 'User' : undefined,
            containerClass: 'slds-combobox_container' + (selected ? ' slds-has-selection' : ''),
            comboboxClass:
                'slds-combobox slds-dropdown-trigger slds-dropdown-trigger_click' + (open ? ' slds-is-open' : ''),
            controlClass:
                'slds-combobox__form-element slds-input-has-icon ' +
                (selected ? 'slds-input-has-icon_left-right' : 'slds-input-has-icon_right')
        };
        // 候補を展開していない欄を判定
        if (!open) {
            // 選択した値と解除操作のラベルを組み立てる。
            return {
                ...field,
                clearLabel: label + 'の選択を解除',
                inputValue: selected ? lookupLabel(key, selected, sources) : ''
            };
        }

        // 入力欄と候補一覧を関連付ける。
        const listId = key + '-options';
        // 開いた欄の表示とキーボードの選択状態を組み立てる。
        return {
            ...field,
            listId,
            isUserLookup,
            total: matches.length,
            topStyle: 'height:' + start * rowHeight + 'px',
            bottomStyle: 'height:' + Math.max(0, matches.length - start - LOOKUP_WINDOW) * rowHeight + 'px',
            inputValue: lookupTerm,
            activeId: lookupIndex >= 0 ? listId + '-' + lookupIndex : undefined,
            noMatches: Boolean(sources.filterOptions) && matches.length === 0,
            options: matches.slice(start, start + LOOKUP_WINDOW).map((value, index) => ({
                position: start + index + 1,
                label: lookupLabel(key, value, sources),
                code:
                    key === 'delegateUser' && sources.delegateNames?.[value.toLowerCase()]
                        ? value
                        : key === 'userId'
                          ? sources.userOptions[value]
                          : '',
                value,
                id: listId + '-' + (start + index),
                active: start + index === lookupIndex,
                className:
                    'slds-listbox__option slds-listbox__option_entity slds-media slds-media_small' +
                    (start + index === lookupIndex ? ' slds-has-focus' : '')
            }))
        };
    });
}

/**
 * ページ単位のグラフ集計
 */
export function mergeChartPage(totals, buckets) {
    // 同じ走査で元の履歴件数を数え、一覧のページ数にも利用する。
    let count = 0;
    // 今回の集計ページをこれまでの結果に統合する。
    for (const bucket of buckets) {
        // グループ内の履歴件数を総数へ加算
        count += bucket.count;
        // 日・ユーザー・操作・セクション・名前空間・代理ユーザーで集計を区別
        const key = JSON.stringify([
            bucket.day,
            bucket.userId,
            bucket.action,
            bucket.section,
            bucket.namespacePrefix,
            bucket.delegateUser
        ]);
        // 同じ集計軸の取得済み結果を探す。
        const previous = totals.get(key);
        // 前のページにも同じ集計があるか確認
        if (previous) {
            // ページをまたぐ同じ集計に件数を加算する。
            previous.count += bucket.count;
        } else {
            // 初出の集計行を応答から複製して保持
            totals.set(key, { ...bucket });
        }
    }
    // 照合済みの件数を返却
    return count;
}
