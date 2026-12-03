/**
 * 画面入力エラー
 */
export class ScreenInputError extends Error {}

/**
 * 内部エラーの判定
 */
function isInternal(entry) {
    // 型が確定した DML エラーは本文だけを取り出す
    if (['System.DmlException', 'DmlException'].includes(entry?.exceptionType))
        return false;
    return entry?.stackTrace || (entry?.exceptionType &&
        !['AuraHandledException', 'System.AuraHandledException'].includes(entry.exceptionType));
}

/**
 * 利用者に表示するエラー文言
 */
function publicMessage(entry) {
    const text = entry?.message;
    if (isInternal(entry) || typeof text !== 'string')
        return undefined;
    // 基盤が付加するシステムエラーの定型文は操作固有の案内に置き換える
    if (/^(?:Script-thrown exception|An internal server error has occurred|内部サーバーエラーが発生しました)/i.test(text))
        return undefined;
    return entry.fieldLabel && text ? entry.fieldLabel + '：' + text : text;
}

/**
 * 項目別エラーの取り出し
 */
function fieldErrors(fields) {
    return Object.values(fields || {}).flat();
}

/**
 * 応答メッセージの抽出
 */
function responseMessages(body) {
    if (isInternal(body))
        return [];
    const entries = Array.isArray(body) ? body : [
        body?.output?.errors, body?.pageErrors,
        fieldErrors(body?.output?.fieldErrors), fieldErrors(body?.fieldErrors)
    ].flat();
    const details = entries.map(publicMessage).filter(Boolean);
    return details.length ? details : [publicMessage(body)].filter(message => message !== undefined);
}

/**
 * 複数エラーの行分割
 */
export function multipleErrorLines(message) {
    if (typeof message !== 'string')
        return undefined;
    const lines = message.split(/\r?\n/).map(line => line.trim()).filter(Boolean);
    return lines.length > 1 ? [...new Set(lines)] : undefined;
}

/**
 * エラー通知の要約
 */
export function errorNoticePreview(message, limit = 5) {
    const reasons = multipleErrorLines(message);
    if (!reasons)
        return undefined;
    return {
        reasons: reasons.slice(0, limit),
        summary: reasons.length > limit ? `全${reasons.length.toLocaleString('ja-JP')}件のうち先頭${limit}件を表示しています。` : ''
    };
}

/**
 * トースト用のエラー要約
 */
export function errorNoticeText(message) {
    const preview = errorNoticePreview(message);
    return preview ? [preview.summary, ...preview.reasons].filter(Boolean).join('\n') : message;
}

/**
 * エラーメッセージの抽出
 */
export function getErrorMessages(errors, fallbackMessage) {
    const messages = new Set();
    for (const error of (Array.isArray(errors) ? errors : [errors])) {
        if (!error)
            continue;
        if (error instanceof ScreenInputError) {
            messages.add(error.message);
            continue;
        }
        // ゲートウェイの障害時は操作側の回復手順を表示
        const offline = [0, 408, 502, 503, 504].includes(error.status);
        const details = offline ? [] : responseMessages(error.body);
        for (const message of details.length ? details : [fallbackMessage]) {
            if (typeof message === 'string')
                messages.add(message);
        }
    }
    return [...messages];
}

/**
 * エラーメッセージの集約
 */
export function reduceErrors(errors, fallbackMessage) {
    return getErrorMessages(errors, fallbackMessage).join('\n');
}

/**
 * Apex応答からのエラーメッセージ取得
 */
export function getApexMessage(error, fallbackMessage) {
    return reduceErrors(error, fallbackMessage) || fallbackMessage;
}
/**
 * CSV 出力の中断制御
 */
export function createExportCancellation() {
    let cancelled = false;
    const listeners = new Set();
    return {
        signal: {
            /**
             * 処理が中断されたかを返す
             */
            get aborted() {
                return cancelled;
            },
            /**
             * 中断通知のリスナーを登録する
             */
            addEventListener(type, listener) {
                if (type === 'abort')
                    listeners.add(listener);
            },
            /**
             * 中断通知のリスナーを解除する
             */
            removeEventListener(type, listener) {
                if (type === 'abort')
                    listeners.delete(listener);
            }
        },
        /**
         * 処理を中断してリスナーに通知する
         */
        abort() {
            if (cancelled)
                return;
            cancelled = true;
            listeners.forEach(listener => listener());
            listeners.clear();
        }
    };
}

/**
 * 画面先頭へのスクロール
 */
export function scrollToScreenStart(start) {
    if (!start?.scrollIntoView)
        return;
    // スクロール先には Lightning のページまたはモーダル本文の上余白も含める。
    start.style.scrollMarginBlockStart = 'var(--slds-g-spacing-4, 1rem)';
    const reducedMotion = window.matchMedia?.('(prefers-reduced-motion: reduce)')?.matches;
    start.scrollIntoView({ block: 'start', inline: 'nearest', behavior: reducedMotion ? 'instant' : 'smooth' });
}