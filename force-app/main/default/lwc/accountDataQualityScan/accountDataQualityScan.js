import { shouldUpdateDiagnostic } from 'c/lwcDiagnosticUtils';
import {
    getApexMessage,
    reduceErrors,
    errorNoticePreview,
    errorNoticeText,
    scrollToScreenStart
} from 'c/salesforceApiUtils';
import { clientErrorDetails } from './accountDataQualityScanLogic';
import { LightningElement, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getLatestScan from '@salesforce/apex/AccountDataQualityScanController.getLatestScan';
import startScan from '@salesforce/apex/AccountDataQualityScanController.startScan';
import { createScanViewModel } from './accountDataQualityScanLogic';

// スキャン開始成功を利用者へ通知する見出し
const START_SUCCESS_TITLE = 'スキャンを開始しました';
// スキャン開始失敗を利用者へ通知する見出し
const START_ERROR_TITLE = 'スキャンを開始できません';
// 状態取得失敗時の代替文言
const LOAD_ERROR_MESSAGE = 'スキャン状態を取得できませんでした。権限設定を確認してください。';

/**
 * 取引先データ品質スキャン
 */
export default class AccountDataQualityScan extends LightningElement {
    /**
     * スキャンエラーの要約
     */
    get errorMessagePreview() {
        // 利用者向けのエラーを通知欄に収まる長さで返す
        return errorNoticePreview(this.errorMessage);
    }

    /**
     * スキャン結果のエラー要約
     */
    get viewModelErrormessagePreview() {
        // 利用者向けのエラーを通知欄に収まる長さで返す
        return errorNoticePreview(this.viewModel?.errorMessage);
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
     * 子コンポーネントのエラー通知
     */
    errorCallback(error) {
        // 子コンポーネントの例外を画面に記録
        this.reportClientError(error, 'errorCallback', 'child-component');
    }

    // Apexから取得した直近スキャンを保持
    scan;
    // 状態取得または開始失敗時の利用者向け文言を保持
    errorMessage;
    // 通信エラーと区別して開始を抑止する権限不足の案内
    accessErrorMessage;
    // スキャン開始中の二重操作を防ぐ状態を保持
    isStarting = false;
    // 開始要求の応答が失われた場合は最新状態の確認を待つ
    acceptanceUnknown = false;
    // 手動状態更新中の二重操作を防ぐ状態を保持
    isRefreshing = false;
    // refreshApexへ渡すwireレスポンス全体を保持
    wiredLatestScanResult;

    /**
     * 最新スキャンの取得
     */
    @wire(getLatestScan)
    wiredLatestScan(result) {
        // 最新スキャンの取得中の例外を捕捉
        try {
            // 後続の手動更新に使えるwireレスポンスを保存
            this.wiredLatestScanResult = result;
            // 成功データとエラーを排他的に参照
            const { data, error } = result;

            // nullを含む取得成功時は最新状態へ置き換え
            if (data !== undefined) {
                // 他の処理の診断は残し、この取得処理の復旧時だけ解除
                if (['wiredLatestScan', 'refreshLatestScan'].includes(this.clientError?.operation)) {
                    this.clientError = undefined;
                }
                // 権限不足と通常のスキャン取得を同じ応答契約で反映
                this.applyScanResponse(data);
                // 取得失敗時は確認済みの実行状態を保持してエラーへ移行
            } else if (error) {
                // Salesforceから返った失敗の取得元を診断表示
                this.reportClientError(error, 'wiredLatestScan', 'wire');
                // 確認済みの実行状態を保持し、再取得の失敗だけを表示
                this.errorMessage = reduceErrors(error, LOAD_ERROR_MESSAGE);
            }
        } catch (boundaryError) {
            // 最新スキャンの取得で発生したエラーを記録
            this.reportClientError(boundaryError, 'wiredLatestScan', 'wire');
        }
    }

    /**
     * スキャン結果の反映
     */
    applyScanResponse(data) {
        // 専用項目で権限不足を識別し、エラー文言の一致判定を避ける
        this.accessErrorMessage = data?.accessErrorMessage || undefined;
        // 参照を許可されていない結果は画面状態にも保持しない
        this.scan = this.accessErrorMessage ? undefined : data;
        // 履歴なしや集計値と排他的に権限不足を表示
        this.errorMessage = this.accessErrorMessage;
    }

    /**
     * スキャンの表示データ
     */
    get viewModel() {
        // 状態値、進捗、操作可否をLogicで一度に組み立て
        return createScanViewModel(this.scan, this.isBusy);
    }

    /**
     * スキャン結果の有無
     */
    get hasScan() {
        // 表示モデルが生成済みの場合だけ結果領域を表示
        return Boolean(this.viewModel);
    }

    /**
     * 初回読み込み状態
     */
    get isLoading() {
        // 成功、失敗、明示エラーのいずれもない間だけ読込中とする
        return (
            !this.errorMessage && this.wiredLatestScanResult?.data === undefined && !this.wiredLatestScanResult?.error
        );
    }

    /**
     * 処理中の判定
     */
    get isBusy() {
        // いずれかのサーバー処理中は操作を抑止
        return this.isStarting || this.isRefreshing;
    }

    /**
     * 開始ボタンの無効判定
     */
    get isStartDisabled() {
        // 初回読込中またはサーバー処理中は新しい開始を許可しない
        if (this.isLoading || this.isBusy || this.accessErrorMessage || this.acceptanceUnknown) {
            // 状態が確定するまで開始操作を抑止
            return true;
        }
        // 履歴がない場合は最初の開始を許可
        return this.viewModel ? !this.viewModel.canStart : false;
    }

    /**
     * 更新ボタンの無効判定
     */
    get isRefreshDisabled() {
        // 初回読込中またはサーバー処理中は更新を許可しない
        return this.isLoading || this.isBusy;
    }

    /**
     * スキャン開始
     */
    async handleStart() {
        // スキャン開始中の例外を捕捉
        try {
            // 現在状態で開始できない要求は処理しない
            if (this.isStartDisabled) {
                // 表示状態を変えず開始処理を終了
                return;
            }

            // スキャンの受付結果を表示するカードへ移動
            scrollToScreenStart(this.template.querySelector('lightning-card'));
            // 開始完了まで操作を抑止
            this.isStarting = true;
            // 新しい操作前に以前のエラーを解除
            this.errorMessage = undefined;
            // 前回の処理の診断を解除
            this.clientError = undefined;
            // 非同期登録と最新状態の再取得を順番に実行
            try {
                // Apexへ取引先スキャン開始を要求
                this.applyScanResponse(await startScan());
                // 権限不足の応答では開始成功を通知しない
                if (this.accessErrorMessage) {
                    // 権限回復後の状態更新まで開始を抑止
                    return;
                }
                // 開始受付を成功トーストで通知
                this.dispatchEvent(
                    new ShowToastEvent({
                        // 成功内容を示す見出しを設定
                        title: START_SUCCESS_TITLE,
                        // 次の操作を案内する文言を設定
                        message: '状態を更新して進捗を確認してください。',
                        // 成功トーストとして表示
                        variant: 'success'
                    })
                );
                // 非同期登録直後の待機状態を画面へ反映
                await this.refreshLatestScan();
                // 開始失敗時は画面とトーストの両方へ理由を表示
            } catch (error) {
                // 例外本文を記録せず、失敗した処理だけを通知
                // サーバーによる拒否と通信障害を区別する
                const rejection = getApexMessage(error);
                this.acceptanceUnknown = !rejection;
                if (this.acceptanceUnknown) {
                    this.reportClientError(error, 'handleStart', 'processing');
                }
                this.errorMessage =
                    rejection || 'スキャンの受付結果が不明です。状態を更新して実行状況を確認してください。';
                this.dispatchEvent(
                    new ShowToastEvent({
                        // 失敗内容を示す見出しを設定
                        title: this.acceptanceUnknown ? 'スキャンの受付結果が不明です' : START_ERROR_TITLE,
                        // 画面と同じ安全なエラー文言を設定
                        message: errorNoticeText(this.errorMessage),
                        // エラートーストとして表示
                        variant: 'error'
                    })
                );
                // 成否にかかわらず開始操作を再び許可
            } finally {
                // 開始中状態を解除
                this.isStarting = false;
            }
        } catch (boundaryError) {
            // スキャン開始で発生したエラーを記録
            this.reportClientError(boundaryError, 'handleStart', 'ui-event');
        }
    }

    /**
     * スキャン結果の再読み込み
     */
    async handleRefresh() {
        // スキャン結果の再読み込み中の例外を捕捉
        try {
            // wire初期化前または操作中の更新要求は処理しない
            if (!this.wiredLatestScanResult || this.isBusy) {
                // 現在表示を維持して更新処理を終了
                return;
            }

            // 更新完了まで操作を抑止
            this.isRefreshing = true;
            // 前回の処理の診断を解除
            this.clientError = undefined;
            this.errorMessage = this.accessErrorMessage;
            // 取得エラーは再取得処理の中で画面へ反映
            try {
                // 保存済みの最新状態を再取得
                await this.refreshLatestScan();
            } finally {
                // 更新後の手動操作を許可
                this.isRefreshing = false;
            }
        } catch (boundaryError) {
            // スキャン結果の再読み込みで発生したエラーを記録
            this.reportClientError(boundaryError, 'handleRefresh', 'ui-event');
        }
    }

    /**
     * 最新スキャンの再取得
     */
    async refreshLatestScan() {
        // wire初期化前は再取得しない
        if (!this.wiredLatestScanResult) {
            // 再取得対象のない状態では終了
            return;
        }
        // 最後に確認した状態を保持したまま再取得
        try {
            // 最新状態のwire反映まで待機
            await refreshApex(this.wiredLatestScanResult);
            // 変更がなくwireの再通知がない場合も照会成功で受付待ちを解除
            this.acceptanceUnknown = false;
            // 通信エラーは解除し、最新応答の権限不足は表示し続ける
            this.errorMessage = this.accessErrorMessage;
        } catch (error) {
            // 最新スキャンの再取得で発生したエラーを記録
            this.reportClientError(error, 'refreshLatestScan', 'processing');
            // 開始成功を取り消さず再取得だけの失敗を表示
            this.errorMessage = reduceErrors(error, LOAD_ERROR_MESSAGE);
        }
    }
}
