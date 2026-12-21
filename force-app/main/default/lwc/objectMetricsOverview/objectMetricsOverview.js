import { shouldUpdateDiagnostic } from 'c/lwcDiagnosticUtils';
import { reduceErrors, errorNoticePreview } from 'c/salesforceApiUtils';
import { clientErrorDetails } from './objectMetricsOverviewLogic';
import { LightningElement, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import getObjectMetrics from '@salesforce/apex/ObjectMetricsOverviewController.getObjectMetrics';
import {
    createCountCards,
    normalizeMetricItems
} from './objectMetricsOverviewLogic';

/**
 * オブジェクト別レコード件数
 */
export default class ObjectMetricsOverview extends LightningElement {
    /**
     * 件数取得エラーの要約
     */
    get errorMessagePreview() {
        // 利用者向けのエラーを通知欄に収まる長さで返す
        return errorNoticePreview(this.errorMessage);
    }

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
        this.clientError = { ...details, operation };
    }

    /**
     * 件数取得の診断解除
     */
    clearMetricDiagnostic() {
        // 初回配信と再読み込みは同じ件数を取得するため、どちらの失敗も解除
        if (['wiredObjectMetrics', 'handleRefresh'].includes(this.clientError?.operation)) {
            // 他の操作で発生した診断は保持
            this.clientError = undefined;
        }
    }

    /**
     * 子コンポーネントのエラー通知
     */
    errorCallback(error) {
        // 子コンポーネントの例外を画面に記録
        this.reportClientError(error, 'errorCallback', 'child-component');
    }

    // Apexから取得した件数項目を表示順に保持
    metricItems = [];
    // 件数取得失敗時の利用者向けメッセージを保持
    errorMessage;
    // 手動再読み込み中の操作抑止状態を保持
    isRefreshing = false;
    // 検索画面へ渡す選択中のカードキーを保持
    selectedMetricKey;
    // refreshApexへ渡すwireレスポンス全体を保持
    wiredObjectMetricsResult;

    /**
     * オブジェクト別件数の取得
     */
    @wire(getObjectMetrics)
    wiredObjectMetrics(result) {
        // オブジェクト別件数の取得中の例外を捕捉
        try {
            // 後続の再読み込みに使えるwireレスポンスを保存
            this.wiredObjectMetricsResult = result;
            // 成功データとエラーを排他的に参照
            const { data, error } = result;

            // 取得成功時はカード項目を最新値へ置き換え
            if (data) {
                // 更新失敗後の正常な再配信でも件数の診断を解除
                this.clearMetricDiagnostic();
                // Apex応答を画面表示用の安定した構造へ変換
                this.metricItems = normalizeMetricItems(data.metrics);
                // 再取得成功時は以前のエラー表示を解除
                this.errorMessage = undefined;
            // 取得失敗時は古い件数を残さずエラー表示
            } else if (error) {
                // Salesforceから返った失敗の取得元を診断表示
                this.reportClientError(error, 'wiredObjectMetrics', 'wire');
                // 以前取得したカードをエラー時に破棄
                this.metricItems = [];
                // Salesforceエラーを利用者向け文言へ変換
                this.errorMessage = reduceErrors(
                    error,
                    'データボードを読み込めませんでした。'
                );
            }
        } catch (boundaryError) {
            // オブジェクト別件数の取得で発生したエラーを記録
            this.reportClientError(boundaryError, 'wiredObjectMetrics', 'wire');
        }
    }

    /**
     * 件数カードの一覧
     */
    get countCards() {
        // 最新の読込状態を含む表示カード生成をLogicへ委譲
        return createCountCards(this.metricItems, this.isBusy);
    }

    /**
     * カードからの移動可否
     */
    get disableCardNavigation() {
        // 件数応答でカードの対象が確定してから検索画面へ遷移可能にする
        return this.metricItems.length === 0;
    }

    /**
     * 件数取得の処理状態
     */
    get isBusy() {
        // いずれかの読込処理中は操作を抑止
        return this.isLoading || this.isRefreshing;
    }

    /**
     * 初回読み込み状態
     */
    get isLoading() {
        // データ、エラー、明示エラーのいずれもない間だけ読込中とする
        return (
            !this.errorMessage &&
            !this.wiredObjectMetricsResult?.data &&
            !this.wiredObjectMetricsResult?.error
        );
    }

    /**
     * 件数の再読み込み
     */
    async handleRefresh() {
        // 件数の再読み込み中の例外を捕捉
        try {
            // wire初期化前の再読み込み要求は処理しない
            if (!this.wiredObjectMetricsResult) {
                // 現在表示を維持して再読み込みを終了
                return;
            }

            // 再読み込み完了まで操作を抑止
            this.isRefreshing = true;
            // 子画面など別の処理の診断を残して再試行
            this.clearMetricDiagnostic();
            this.errorMessage = undefined;
            // 保存済みwireレスポンスの再取得を実行
            try {
                // 保存済みwireレスポンスをSalesforceから再取得
                await refreshApex(this.wiredObjectMetricsResult);
                // 再取得成功後は以前のエラーを解除
                this.errorMessage = undefined;
            // 再読み込み失敗時は画面上のエラーへ移行
            } catch (error) {
                // 件数の再読み込みで発生したエラーを記録
                this.reportClientError(error, 'handleRefresh', 'processing');
                // 再読み込み失敗を画面上のエラーへ反映
                this.errorMessage = reduceErrors(
                    error,
                    'データボードを読み込めませんでした。'
                );
            // 成否にかかわらず操作抑止を解除
            } finally {
                // 成否にかかわらず再読み込み状態を解除
                this.isRefreshing = false;
            }
        } catch (boundaryError) {
            // 件数の再読み込みで発生したエラーを記録
            this.reportClientError(boundaryError, 'handleRefresh', 'ui-event');
        }
    }

    /**
     * 件数カードからのレコード検索
     */
    handleCardClick(event) {
        // 件数カードからのレコード検索中の例外を捕捉
        try {
            // data属性のカードキーを検索条件として保存
            this.selectedMetricKey = event.currentTarget.dataset.key;
            // 画面切り替え後に先頭から操作できるようスクロール
            this.scrollToTop();
        } catch (boundaryError) {
            // 件数カードからのレコード検索で発生したエラーを記録
            this.reportClientError(boundaryError, 'handleCardClick', 'ui-event');
        }
    }

    /**
     * ダッシュボードへの復帰
     */
    handleBackToDashboard() {
        // ダッシュボードへの復帰中の例外を捕捉
        try {
            // 選択状態を解除してカード一覧へ切り替え
            this.selectedMetricKey = undefined;
            // 復帰後のカード一覧を先頭から表示
            this.scrollToTop();
        } catch (boundaryError) {
            // ダッシュボードへの復帰で発生したエラーを記録
            this.reportClientError(boundaryError, 'handleBackToDashboard', 'ui-event');
        }
    }

    /**
     * 画面先頭へのスクロール
     */
    scrollToTop() {
        // DOM更新後のマイクロタスクでスクロールを実行
        Promise.resolve().then(() => {
            // 水平位置も含めてページ先頭へ戻す
            window.scrollTo({ left: 0, top: 0 });
        }).catch((error) => {
            // 描画後の非同期処理も画面外へ例外を伝播させない
            this.reportClientError(error, 'scrollToTop', 'layout');
        });
    }

}