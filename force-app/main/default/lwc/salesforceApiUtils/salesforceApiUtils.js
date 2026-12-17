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
        // DMLの入力エラーを内部障害の扱いから除外
        return false;
    // 例外の内部情報を含む応答を識別
    return entry?.stackTrace || (entry?.exceptionType &&
        !['AuraHandledException', 'System.AuraHandledException'].includes(entry.exceptionType));
}

/**
 * 利用者に表示するエラー文言
 */
function publicMessage(entry) {
    // 画面に公開するメッセージの候補を取得
    const text = entry?.message;
    // 内部情報や文字列以外の値を除外
    if (isInternal(entry) || typeof text !== 'string')
        // 内部情報と文字列以外を画面表示から除外
        return undefined;
    // 基盤が付加するシステムエラーの定型文は操作固有の案内に置き換える
    if (/^(?:Script-thrown exception|An internal server error has occurred|内部サーバーエラーが発生しました)/i.test(text))
        // システムの定型文は呼び出し元の案内に置き換える
        return undefined;
    // 項目ラベルがあれば理由の先頭に付加
    return entry.fieldLabel && text ? entry.fieldLabel + '：' + text : text;
}

/**
 * 項目別エラーの取り出し
 */
function fieldErrors(fields) {
    // 項目別のエラーを一つの一覧に展開
    return Object.values(fields || {}).flat();
}

/**
 * 応答メッセージの抽出
 */
function responseMessages(body) {
    // 応答全体に内部情報がないか確認
    if (isInternal(body))
        // 内部例外の明細を利用者向けの一覧に含めない
        return [];
    // 応答形式ごとにエラーの明細を抽出
    const entries = Array.isArray(body) ? body : [
        body?.output?.errors, body?.pageErrors,
        fieldErrors(body?.output?.fieldErrors), fieldErrors(body?.fieldErrors)
    ].flat();
    // 画面に公開できる理由だけを抽出
    const details = entries.map(publicMessage).filter(Boolean);
    // 明細がなければ応答全体の案内を使用
    return details.length ? details : [publicMessage(body)].filter(message => message !== undefined);
}

/**
 * 複数エラーの行分割
 */
export function multipleErrorLines(message) {
    // 文字列以外の改行分割を防止
    if (typeof message !== 'string')
        // 文字列でない場合は要約を省略
        return undefined;
    // 空行と前後の空白を除いて理由を分離
    const lines = message.split(/\r?\n/).map(line => line.trim()).filter(Boolean);
    // 複数行の場合だけ重複を除いた一覧に変換
    return lines.length > 1 ? [...new Set(lines)] : undefined;
}

/**
 * エラー通知の要約
 */
export function errorNoticePreview(message, limit = 5) {
    // 個別に表示できる理由を取得
    const reasons = multipleErrorLines(message);
    // 単一の案内は分割せず表示
    if (!reasons)
        // 表示する理由がない場合は案内の作成を省略
        return undefined;
    // 要約と表示対象の理由をまとめる
    return {
        reasons: reasons.slice(0, limit),
        summary: reasons.length > limit ? `全${reasons.length.toLocaleString('ja-JP')}件のうち先頭${limit}件を表示しています。` : ''
    };
}

/**
 * トースト用のエラー要約
 */
export function errorNoticeText(message) {
    // 表示件数を調整した案内を取得
    const preview = errorNoticePreview(message);
    // 要約と理由を改行で連結
    return preview ? [preview.summary, ...preview.reasons].filter(Boolean).join('\n') : message;
}

/**
 * エラーメッセージの抽出
 */
export function getErrorMessages(errors, fallbackMessage) {
    // 同じ案内の重複表示を防止
    const messages = new Set();
    // 単一応答と複数応答を同じ順序で処理
    for (const error of (Array.isArray(errors) ? errors : [errors])) {
        // エラー情報のない要素を除外
        if (!error)
            // 欠落した応答を集計から除外
            continue;
        // 画面の入力エラーを通信失敗と区別
        if (error instanceof ScreenInputError) {
            // 画面側で検証したメッセージを重複なく採用
            messages.add(error.message);
            // 入力エラーを通信障害として再処理しない
            continue;
        }
        // ゲートウェイの障害時は操作側の回復手順を表示
        const offline = [0, 408, 502, 503, 504].includes(error.status);
        // オフライン時は応答本文の利用を回避
        const details = offline ? [] : responseMessages(error.body);
        // 公開できる明細がなければ代替文を使用
        for (const message of details.length ? details : [fallbackMessage]) {
            // 表示できる文字列だけを追加
            if (typeof message === 'string')
                // 同じ案内を繰り返さず表示順を維持
                messages.add(message);
        }
    }
    // 収集した理由を出現順に返却
    return [...messages];
}

/**
 * エラーメッセージの集約
 */
export function reduceErrors(errors, fallbackMessage) {
    // 複数の案内を改行で区切って表示
    return getErrorMessages(errors, fallbackMessage).join('\n');
}

/**
 * Apex応答からのエラーメッセージ取得
 */
export function getApexMessage(error, fallbackMessage) {
    // 取得できる案内がなければ既定文を使用
    return reduceErrors(error, fallbackMessage) || fallbackMessage;
}
/**
 * CSV 出力の中断制御
 */
export function createExportCancellation() {
    // 出力の開始時は取消前として初期化
    let cancelled = false;
    // 取消通知の重複登録を防止
    const listeners = new Set();
    // 出力処理に取消状態と通知先を公開
    return {
        signal: {
            /**
             * 処理が中断されたかを返す
             */
            get aborted() {
                // 出力の取消状態を通知
                return cancelled;
            },
            /**
             * 中断通知のリスナーを登録する
             */
            addEventListener(type, listener) {
                // 取消用の通知先を登録
                if (type === 'abort')
                    // 中断時に通知する処理を登録
                    listeners.add(listener);
            },
            /**
             * 中断通知のリスナーを解除する
             */
            removeEventListener(type, listener) {
                // 不要になった取消通知を解除
                if (type === 'abort')
                    // 終了した処理を中断通知から除外
                    listeners.delete(listener);
            }
        },
        /**
         * 処理を中断してリスナーに通知する
         */
        abort() {
            // 取消の二重通知を防止
            if (cancelled)
                // 中断済みの処理から後続操作に進まない
                return;
            // 後から登録された処理でも中断を認識可能にする
            cancelled = true;
            // 待機している処理へ中断を通知
            listeners.forEach(listener => listener());
            // 通知後の参照を解除
            listeners.clear();
        }
    };
}

/**
 * 画面先頭へのスクロール
 */
export function scrollToScreenStart(start) {
    // スクロール先がない場合は移動を省略
    if (!start?.scrollIntoView)
        // スクロールできない環境では表示位置を維持
        return;
    // スクロール先には Lightning のページまたはモーダル本文の上余白も含める。
    start.style.scrollMarginBlockStart = 'var(--slds-g-spacing-4, 1rem)';
    // 利用者の視差効果の設定を確認
    const reducedMotion = window.matchMedia?.('(prefers-reduced-motion: reduce)')?.matches;
    // 動きを減らす設定に合わせて案内の先頭へ移動
    start.scrollIntoView({ block: 'start', inline: 'nearest', behavior: reducedMotion ? 'instant' : 'smooth' });
}