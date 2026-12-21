import { shouldUpdateDiagnostic } from 'c/lwcDiagnosticUtils';
import { clientErrorDetails } from './accountDeleteConfirmLogic';
import LightningModal from 'lightning/modal';

/**
 * 取引先の一括削除確認
 */
export default class AccountDeleteConfirm extends LightningModal {
    // 直近の画面エラー
    clientError;

    /**
     * 画面エラーの記録
     */
    reportClientError(error, operation, phase) {
        // 例外から処理箇所とエラー種別を取得
        const details = clientErrorDetails(error, operation, phase);
        // 直前と同じ診断なら表示を維持
        if (!shouldUpdateDiagnostic(this.clientError, details))
            // 同一診断の再描画を省略
            return;
        // 今回のエラーを画面に反映
        this.clientError = details;
    }

    /**
     * 子コンポーネントのエラー通知
     */
    errorCallback(error) {
        // 子コンポーネントの例外を画面に記録
        this.reportClientError(error, 'errorCallback', 'child-component');
    }

    /**
     * 削除の取り消し
     */
    handleCancel() {
        // 削除の取り消し中の例外を捕捉
        try {
            // 親画面へ明示的なキャンセルを通知
            this.close(false);
        } catch (boundaryError) {
            // 削除の取り消しで発生したエラーを記録
            this.reportClientError(boundaryError, 'handleCancel', 'ui-event');
        }
    }

    /**
     * 削除の確定
     */
    handleConfirm() {
        // 削除の確定中の例外を捕捉
        try {
            // Apexの起動は親画面へ委譲
            this.close(true);
        } catch (boundaryError) {
            // 削除の確定で発生したエラーを記録
            this.reportClientError(boundaryError, 'handleConfirm', 'ui-event');
        }
    }
}
