import { getApexMessage } from 'c/salesforceApiUtils';
import { createDiagnosticDetails } from 'c/lwcDiagnosticUtils';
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
 * 画面のファイル名を固定した診断情報の生成
 */
export const clientErrorDetails = createDiagnosticDetails.bind(null, 'objectRecordFormModal.js');
