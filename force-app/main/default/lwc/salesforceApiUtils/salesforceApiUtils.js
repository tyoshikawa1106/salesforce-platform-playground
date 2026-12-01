// 操作側で利用者向けに用意した文言だけを、クライアントで発生した例外から取り出す
export class ScreenInputError extends Error {}

// 未処理の Apex 例外には型またはサーバー側のスタックが含まれる
function isInternal(entry) {
    return entry?.stackTrace || (entry?.exceptionType &&
        !['AuraHandledException', 'System.AuraHandledException'].includes(entry.exceptionType));
}

function publicMessage(entry) {
    const text = entry?.message;
    if (isInternal(entry) || typeof text !== 'string') return undefined;
    // 基盤が付加するシステムエラーの定型文は操作固有の案内に置き換える
    if (/^(?:Script-thrown exception|An internal server error has occurred|内部サーバーエラーが発生しました)/i.test(text)) return undefined;
    return entry.fieldLabel && text ? entry.fieldLabel + '：' + text : text;
}

function fieldErrors(fields) {
    return Object.values(fields || {}).flat();
}

// UI API ではレコードと項目の両方に修正理由が入る
function responseMessages(body) {
    if (isInternal(body)) return [];
    const entries = Array.isArray(body) ? body : [
        body?.output?.errors, body?.pageErrors,
        fieldErrors(body?.output?.fieldErrors), fieldErrors(body?.fieldErrors)
    ].flat();
    const details = entries.map(publicMessage).filter(Boolean);
    return details.length ? details : [publicMessage(body)].filter(message => message !== undefined);
}

// 画面の通知枠で同じ修正案内を一度だけ読み上げる
export function multipleErrorLines(message) {
    if (typeof message !== 'string') return undefined;
    const lines = message.split(/\r?\n/).map(line => line.trim()).filter(Boolean);
    return lines.length > 1 ? [...new Set(lines)] : undefined;
}

// 同じ理由をまとめた後で、通知に描画する明細と総件数を決める。
export function errorNoticePreview(message, limit = 5) {
    const reasons = multipleErrorLines(message);
    if (!reasons) return undefined;
    return {
        reasons: reasons.slice(0, limit),
        summary: reasons.length > limit ? `全${reasons.length.toLocaleString('ja-JP')}件のうち先頭${limit}件を表示しています。` : ''
    };
}

// テキストのみのトーストにも、画面と同じ上限を適用する。
export function errorNoticeText(message) {
    const preview = errorNoticePreview(message);
    return preview ? [preview.summary, ...preview.reasons].filter(Boolean).join('\n') : message;
}

// 複数の応答、項目、行で重複した案内を初出順にまとめる
export function getErrorMessages(errors, fallbackMessage) {
    const messages = new Set();
    for (const error of (Array.isArray(errors) ? errors : [errors])) {
        if (!error) continue;
        if (error instanceof ScreenInputError) {
            messages.add(error.message);
            continue;
        }
        // ゲートウェイの障害時は操作側の回復手順を表示する
        const offline = [0, 408, 502, 503, 504].includes(error.status);
        const details = offline ? [] : responseMessages(error.body);
        for (const message of details.length ? details : [fallbackMessage]) {
            if (typeof message === 'string') messages.add(message);
        }
    }
    return [...messages];
}

// 既存の文字列契約を保ち、表示時に個々の理由を読み分ける
export function reduceErrors(errors, fallbackMessage) {
    return getErrorMessages(errors, fallbackMessage).join('\n');
}

export function getApexMessage(error, fallbackMessage) {
    return reduceErrors(error, fallbackMessage) || fallbackMessage;
}
// CSVモーダルと呼び出し元で取り消し状態を共有する。
export function createExportCancellation() {
    let cancelled = false;
    const listeners = new Set();
    return {
        signal: {
            get aborted() { return cancelled; },
            addEventListener(type, listener) {
                if (type === 'abort') listeners.add(listener);
            },
            removeEventListener(type, listener) {
                if (type === 'abort') listeners.delete(listener);
            }
        },
        abort() {
            if (cancelled) return;
            cancelled = true;
            listeners.forEach(listener => listener());
            listeners.clear();
        }
    };
}

// Lightning のスクロール領域内で操作した画面の先頭を表示する。
export function scrollToScreenStart(start) {
    if (!start?.scrollIntoView) return;
    // スクロール先には Lightning のページまたはモーダル本文の上余白も含める。
    start.style.scrollMarginBlockStart = 'var(--slds-g-spacing-4, 1rem)';
    const reducedMotion = window.matchMedia?.('(prefers-reduced-motion: reduce)')?.matches;
    start.scrollIntoView({ block: 'start', inline: 'nearest', behavior: reducedMotion ? 'instant' : 'smooth' });
}
