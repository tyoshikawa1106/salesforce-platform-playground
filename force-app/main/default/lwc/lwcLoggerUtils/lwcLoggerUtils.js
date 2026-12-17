/**
 * クライアントエラーの診断情報
 */
export function createLogDetails({ source, operation, phase, errorType, stack }) {
    // スタックから重複を除き、JS ファイル名と行・列だけを取得
    const frames = typeof stack === 'string'
        ? [...new Set(stack.split('\n').slice(1).flatMap((line) => line.match(/[A-Za-z0-9_$.-]+\.m?js:\d+:\d+/g) || []))].slice(0, 8)
        : [];
    // 画面の状態やErrorオブジェクトを保持せず記録用の値だけ返す
    return { location: `${source} / ${operation} / ${phase}`, errorType, frames, frame: frames[0] || '' };
}

/**
 * 直前の診断との重複判定
 */
export function recordLog(previous, details) {
    // 処理箇所・エラー種別・スタック位置・コード・メッセージで直前の診断と照合
    const duplicate = previous?.location === details.location
        && previous.errorType === details.errorType
        && previous.frames.join('|') === details.frames.join('|')
        && previous.code === details.code
        && previous.message === details.message;
    // 表示中の状態は呼び出し元に残し、重複では更新を省略
    if (duplicate)
        // 既に通知済みの診断は表示更新の対象外
        return false;
    // コンソールへ出力せず、画面側の診断状態を更新可能とする
    return true;
}