// 週の指定は Salesforce の曜日名に合わせる。
const WEEKDAYS = { SUN: '日', MON: '月', TUE: '火', WED: '水', THU: '木', FRI: '金', SAT: '土' };

// タブ名はCSVのファイル名にも使用する。
export const TABS = [
    { value: 'schedule', label: 'ジョブ予定' },
    { value: 'history', label: 'ジョブ履歴' },
    { value: 'scheduler', label: 'スケジューラクラス' },
    { value: 'batch', label: 'バッチクラス' }
];

/** 検索欄と絞り込み処理で共通の対象列。 */
export function classFieldFor(tab) {
    // ジョブ予定は登録名ではなく紐づいたクラスを使う
    return tab === 'schedule' ? 'scheduler' : 'className';
}

/** 予約は紐づいたスケジューラ、その他は一覧のクラス名で絞り込む。 */
export function filterByClass(rows, tab, search, exactMatch) {
    // 前後の空白と英字の大小を無視
    const keyword = search.trim().toLowerCase();
    // 入力を消したときは未関連の予約も含めて全件に戻す
    if (!keyword) return rows;
    // ジョブ登録名はクラス名と区別する
    const field = classFieldFor(tab);
    // 一覧とCSVの並び順を維持
    return rows.filter((row) => {
        // クラス名がない予約は検索時に除外
        const name = row[field]?.toLowerCase();
        // チェックを外したときだけ部分一致を許可
        return exactMatch ? name === keyword : name?.includes(keyword);
    });
}

/** 定期予約の日本語表記。解釈できない式は原文を残す。 */
export function scheduleTiming(expression, type) {
    // 単発の予約には繰り返しがない。
    if (type === '9' && !expression) return '単発';
    // 間隔を誤って日次と解釈しないように、全フィールドを照合する。
    const fields = String(expression || '')
        .trim()
        .toUpperCase()
        .split(/\s+/);
    // 年・月を限定する予約や秒・分・時の間隔指定は原文を表示する。
    const [sec, min, hour, day, month, weekday, year] = fields;
    // 通常の時刻で、年と月に制約がないものだけを変換する。
    if (
        fields.length < 6 ||
        fields.length > 7 ||
        (year && year !== '*') ||
        month !== '*' ||
        sec !== '0' ||
        !/^\d{1,2}$/.test(min) ||
        Number(min) > 59 ||
        !/^\d{1,2}$/.test(hour) ||
        Number(hour) > 23
    )
        return expression || '';
    // 時刻は予約タイムゾーンで読む。
    const time = hour.padStart(2, '0') + ':' + min.padStart(2, '0');
    // 日の指定がない定期実行。
    if ((day === '*' && weekday === '?') || (day === '?' && weekday === '*')) return '毎日 ' + time;
    // 月の日付指定。
    if (weekday === '?' && /^([1-9]|[12]\d|3[01])$/.test(day)) return '毎月' + day + '日 ' + time;
    // 平日または特定曜日の予約を区別する。
    if (day === '?' && weekday === 'MON-FRI') return '月〜金 ' + time;
    // 特定曜日に週次で起動する。
    if (day === '?' && WEEKDAYS[weekday]) return '毎週' + WEEKDAYS[weekday] + '曜 ' + time;
    // 特殊な指定の意味を変えず提出する。
    return expression;
}

/** Excel 用 CSV のセル。外部のジョブ名を数式として評価させない。 */
function csvCell(value) {
    // 数値は型を保ち、文字列に含まれる数式開始文字を保護する。
    const raw = String(value ?? '');
    // タブや改行、先頭の空白に続く数式にも対応する。
    const safe = typeof value === 'string' && /^(?:[\t\r\n]|\s*[=+@＝＋－＠-])/u.test(raw) ? "'" + raw : raw;
    // コンマ、改行、引用符を含む項目を一つのセルに収める。
    return '"' + safe.replace(/"/g, '""') + '"';
}

/** Apexの列定義に従って検索結果をCSVに出力する。 */
export function buildCsv(columns, rows, includeHeader = true) {
    // 画面で非表示のジョブIDとジョブ種別も含めて見出しを構成
    const lines = includeHeader ? [columns.map((column) => csvCell(column.label)).join(',')] : [];
    // 現在の表示順で各行を出力対象に選択
    for (const row of rows) {
        // 列定義の順に値を保護して一行分のCSVへ変換
        lines.push(columns.map((column) => csvCell(row[column.fieldName])).join(','));
    }
    // 日本語版 Excel の文字コードとレコード区切りを明示する。
    return (includeHeader ? '\uFEFF' : '') + lines.join('\r\n') + '\r\n';
}

// Salesforce の状態値を日本語表示に変換する。
const STATES = {
    WAITING: '待機中',
    ACQUIRED: '開始準備中',
    EXECUTING: '実行中',
    PAUSED: '一時停止',
    BLOCKED: 'ブロック中',
    PAUSED_BLOCKED: '一時停止・ブロック中',
    COMPLETE: '終了',
    DELETED: '削除済み',
    ERROR: 'エラー',
    Aborted: '中止',
    Completed: '完了',
    Failed: '失敗',
    Holding: '保留',
    Preparing: '準備中',
    Processing: '処理中',
    Queued: '待機中'
};

/** タブ別の列見出しと行を結び付ける。 */
export function columnsFor(columns, tab) {
    // 予定と履歴で画面だけから除く列。CSV と日時変換には元の値を渡す。
    const hidden = { schedule: ['zone', 'kind'], history: ['id', 'kind'] };
    const visible = columns.filter(({ fieldName }) => !hidden[tab]?.includes(fieldName));
    // 初期表示は1行に収め、列メニューで折り返せるようにする。
    return visible.map(({ label, fieldName }) => ({
        label,
        fieldName,
        type: 'text',
        wrapText: false,
        cellAttributes: { class: 'slds-text-body_small' }
    }));
}

// 同じタイムゾーンの日時書式を一覧の各行で再利用する。
const dateFormats = new Map();

/** 対象タイムゾーンでの日時表記。 */
export function localDateTime(value, zone) {
    // 未完了や次回予定なしを空欄で示す。
    if (!value) return '';
    // 監査用日時は年月日を省略しない。
    if (!dateFormats.has(zone)) {
        // 同じ時間帯の日時変換で書式を再利用
        dateFormats.set(
            zone,
            new Intl.DateTimeFormat('sv-SE', {
                timeZone: zone,
                year: 'numeric',
                month: '2-digit',
                day: '2-digit',
                hour: '2-digit',
                minute: '2-digit',
                second: '2-digit',
                hourCycle: 'h23'
            })
        );
    }
    // 指定タイムゾーンで取得時刻を整形
    return dateFormats.get(zone).format(new Date(value));
}

/** 行の表示値を CSV と共有する。 */
export function displayRow(tab, record, zone) {
    // 予約に設定されたゾーンは CRON と次回日時の両方に適用する。
    if (tab === 'schedule')
        return {
            ...record,
            timing: scheduleTiming(record.cron, record.kind),
            created: localDateTime(record.created, zone),
            previousFire: localDateTime(record.previousFire, record.zone || zone),
            startTime: localDateTime(record.startTime, record.zone || zone),
            endTime: localDateTime(record.endTime, record.zone || zone),
            nextFire: localDateTime(record.nextFire, record.zone || zone),
            kind: record.kind === '9' ? '単発バッチ予約' : 'スケジュール済み Apex',
            state: STATES[record.state] || record.state
        };
    // 実行履歴は利用者タイムゾーンで統一する。
    if (tab === 'history')
        return {
            ...record,
            state: STATES[record.state] || record.state,
            submitted: localDateTime(record.submitted, zone),
            completed: localDateTime(record.completed, zone)
        };
    // バージョンがあるクラスだけ表示用に整形
    if (record.apiVersion != null) {
        // APIバージョンの小数部を揃えて表示
        record = { ...record, apiVersion: Number(record.apiVersion).toFixed(1) };
    }
    // クラスの作成日と最終更新日を利用者タイムゾーンで示す。
    return { ...record, created: localDateTime(record.created, zone), modified: localDateTime(record.modified, zone) };
}