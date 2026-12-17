import { getApexMessage } from 'c/salesforceApiUtils';
import { createLogDetails } from 'c/lwcLoggerUtils';
/**
 * レコード操作の完了結果
 */
export function createCompletionResult({ recordId, objectLabel, files }) {
    // アップロードは登録されたファイル件数を通知
    if (files) {
        // 登録されたファイル件数を完了通知に反映
        return { title: 'アップロードしました', message: `${files.length}件のファイルを登録しました。` };
    }
    // レコードIDの有無から新規作成と既存更新を区別
    return {
        title: recordId ? '更新しました' : '作成しました',
        message: `${objectLabel}を保存しました。`
    };
}

/**
 * 保存エラーの表示データ
 */
export function createSaveError(detail, objectLabel) {
    // 保存先の案内が得られない場合は対象名付きで通知
    return getApexMessage({ body: detail }, `${objectLabel}を保存できませんでした。`);
}
/**
 * 画面エラーの診断情報
 */
export function clientErrorDetails(error, operation, phase) {
    // 例外名がなければ Salesforce の応答形式から種類を判定
    const errorType = typeof error?.name === 'string' && /^(?:Error|[A-Za-z]+Error)$/.test(error.name)
        ? error.name : (error?.body ? 'SalesforceError' : 'Error');
    // 処理名・発生箇所・エラー種別から診断情報を作成
    return createLogDetails({ source: 'objectRecordFormModal.js', operation, phase, errorType, stack: error?.stack });
}