import { createLogDetails } from 'c/lwcLoggerUtils';
// 取引先レコードだけを帳票の出力対象に制限
const ACCOUNT_ID_PATTERN = /^001[a-zA-Z0-9]{12}(?:[a-zA-Z0-9]{3})?$/;

/**
 * 取引先 ID の形式判定
 */
export const isAccountRecordId = (recordId) =>
    ACCOUNT_ID_PATTERN.test(recordId || '');

/**
 * 取引先 PDF のページ参照
 */
export const createPdfPageReference = (recordId) => ({
    type: 'standard__webPage',
    attributes: {
        url: `/apex/AccountPdf?accountId=${encodeURIComponent(recordId)}`
    }
});
/**
 * 画面エラーの診断情報
 */
export function clientErrorDetails(error, operation, phase) {
    // 例外名がなければ Salesforce の応答形式から種類を判定
    const errorType = typeof error?.name === 'string' && /^(?:Error|[A-Za-z]+Error)$/.test(error.name)
        ? error.name : (error?.body ? 'SalesforceError' : 'Error');
    // 処理名・発生箇所・エラー種別から診断情報を作成
    return createLogDetails({ source: 'accountPdfExport.js', operation, phase, errorType, stack: error?.stack });
}