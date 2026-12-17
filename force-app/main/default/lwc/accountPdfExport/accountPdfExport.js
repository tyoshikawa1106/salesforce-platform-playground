import { shouldUpdateDiagnostic } from 'c/lwcDiagnosticUtils';
import { clientErrorDetails } from './accountPdfExportLogic';
import { LightningElement, api } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import {
    createPdfPageReference,
    isAccountRecordId
} from './accountPdfExportLogic';

// PDF出力の失敗を通知する見出し
const ERROR_TITLE = 'PDFを出力できません';
// 対象レコードを確認できない場合の案内
const INVALID_ACCOUNT_MESSAGE =
    '取引先レコードを確認できませんでした。ページを再読み込みしてください。';
// URL生成または別タブの起動に失敗した場合の案内
const OPEN_ERROR_MESSAGE =
    'PDFを開けませんでした。時間をおいてもう一度お試しください。';

/**
 * 取引先 PDF 出力
 */
export default class AccountPdfExport extends NavigationMixin(
    LightningElement
) {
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

    // レコードページの取引先 ID
    @api recordId;

    // PDF を開くまでの二重実行防止
    isExecuting = false;

    /**
     * 取引先 PDF の表示
     */
    @api
    async invoke() {
        // PDF 出力を開始できない場合はトーストで通知
        try {
            // 連続クリックの二重実行を拒否
            if (this.isExecuting) {
                // 実行中なら今回の呼び出しを終了
                return;
            }

            // 前回のエラーをクリア
            this.clientError = undefined;
            // PDF を開くまで再実行を抑止
            this.isExecuting = true;
            // PDF を開けなかった場合はエラーを通知
            try {
                // 取引先 ID が無効ならエラーを表示
                if (!isAccountRecordId(this.recordId)) {
                    // 取引先を特定できないことを通知
                    this.showError(INVALID_ACCOUNT_MESSAGE);
                    // URL生成を行わず終了
                    return;
                }

                // 取引先 ID から PDF ページの参照を作成
                const pageReference = createPdfPageReference(this.recordId);
                // ページ参照から遷移先 URL を取得
                const pdfUrl = await this[NavigationMixin.GenerateUrl](
                    pageReference
                );
                // PDF ページの URL を別タブで開く
                window.open(pdfUrl, '_blank', 'noopener,noreferrer');
            } catch (caughtError) {
                // PDF を開く処理のエラーを記録
                this.reportClientError(caughtError, 'invoke', 'processing');
                // PDF を開けなかったことをトーストで通知
                this.showError(OPEN_ERROR_MESSAGE);
            } finally {
                // PDF 出力の実行中フラグを解除
                this.isExecuting = false;
            }
        } catch (boundaryError) {
            // クイックアクションのエラーを記録
            this.reportClientError(boundaryError, 'invoke', 'ui-event');
            // 出力を開始できなかったことをトーストで通知
            this.showError(OPEN_ERROR_MESSAGE);
        }
    }

    /**
     * PDF 出力エラーの通知
     */
    showError(message) {
        // 診断がある場合はメッセージに処理箇所とエラー種別を追加
        this.dispatchEvent(
            new ShowToastEvent({
                title: ERROR_TITLE,
                message: this.clientError ? `${message} 処理場所：${this.clientError.location}（${this.clientError.errorType}）` : message,
                variant: 'error'
            })
        );
    }
}