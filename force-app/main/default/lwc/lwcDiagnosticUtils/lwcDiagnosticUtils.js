/**
 * クライアントエラーの診断情報
 */
export function createDiagnosticDetails(source, error, operation, phase) {
    // 例外名を優先し、判別できない場合は Salesforce の応答形式から種類を判定
    const name = error?.name;
    const errorType =
        typeof name === 'string' && /^(?:Error|[A-Za-z]+Error)$/.test(name)
            ? name
            : error?.body
              ? 'SalesforceError'
              : 'Error';
    const stack = error?.stack;
    // スタックから重複を除き、JS ファイル名と行・列だけを取得
    const frames =
        typeof stack === 'string'
            ? [
                  ...new Set(
                      stack
                          .split('\n')
                          .slice(1)
                          .flatMap((line) => line.match(/[A-Za-z0-9_$.-]+\.m?js:\d+:\d+/g) || [])
                  )
              ].slice(0, 8)
            : [];
    // 例外本文やスタックの原文を保持せず表示と重複判定に使う値だけ返す
    return { location: `${source} / ${operation} / ${phase}`, errorType, frames };
}

/**
 * 直前の診断との重複判定
 */
export function shouldUpdateDiagnostic(previous, details) {
    // 同じ処理で発生したエラーでも、画面の案内または発生位置が変われば更新する
    return (
        !previous ||
        previous.location !== details.location ||
        previous.errorType !== details.errorType ||
        previous.code !== details.code ||
        previous.message !== details.message ||
        previous.frames.join('|') !== details.frames.join('|')
    );
}
