import { createDiagnosticDetails } from 'c/lwcDiagnosticUtils';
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
 * 画面のファイル名を固定した診断情報の生成
 */
export const clientErrorDetails = createDiagnosticDetails.bind(null, 'accountPdfExport.js');