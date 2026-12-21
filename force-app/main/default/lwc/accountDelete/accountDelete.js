import { errorNoticePreview, scrollToScreenStart } from 'c/salesforceApiUtils';
import { shouldUpdateDiagnostic } from 'c/lwcDiagnosticUtils';
import { clientErrorDetails } from './accountDeleteLogic';
import { LightningElement } from 'lwc';
import getView from '@salesforce/apex/AccountDeleteController.getView';
import startRun from '@salesforce/apex/AccountDeleteController.startRun';
import AccountDeleteConfirm from 'c/accountDeleteConfirm';
import { createDeleteView } from './accountDeleteLogic';

/**
 * 取引先の一括削除
 */
export default class AccountDelete extends LightningElement {
    /**
     * 削除を開始できない理由
     */
    get viewBlockmessagePreview() {
        // 組織や権限による実行不可の理由を通知欄向けに要約
        return errorNoticePreview(this.view?.blockMessage);
    }

    /**
     * 削除エラーの要約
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
        this.clientError = details;
    }

    /**
     * 子コンポーネントのエラー通知
     */
    errorCallback(error) {
        // 子コンポーネントの例外を画面に記録
        this.reportClientError(error, 'errorCallback', 'child-component');
    }

    // 最新のサーバー応答を保持
    response;
    // 初回読み込みを含む通信中の操作を抑止
    isBusy = true;
    // 画面表示用の通信エラー
    errorMessage = '';
    // この画面で受け付けた、または実行中に確認したジョブを保持
    acceptedJobId = '';

    // 確認と照会を開始した画面の世代を識別
    connectionVersion = 0;
    // 受付要求の送信後は再接続しても結果が戻るまで開始をロックする。
    startPending = false;
    // 応答が途切れた受付は過去の完了履歴と結び付けない
    acceptanceUnknown = false;

    /**
     * 画面離脱時の要求の無効化
     */
    disconnectedCallback() {
        // 同じインスタンスが再接続しても古い確認は再利用しない。
        this.connectionVersion += 1;
    }

    /**
     * 削除状況の初回取得
     */
    connectedCallback() {
        // 削除状況の初回取得中の例外を捕捉
        try {
            // 初期画面を取得結果から構成
            if (!this.startPending)
                // 接続先での実行可否とジョブを表示
                this.loadView();
        } catch (boundaryError) {
            // 削除状況の初回取得で発生したエラーを記録
            this.reportClientError(boundaryError, 'connectedCallback', 'lifecycle');
        }
    }

    /**
     * 削除状況の表示データ
     */
    get view() {
        // 未確認時と受付直後の二重起動もLogicで抑止
        return createDeleteView(this.response, this.isBusy, this.acceptedJobId, this.acceptanceUnknown);
    }

    /**
     * 削除ボタンの無効判定
     */
    get isExecuteDisabled() {
        // 読み込み・確認・受付済みの状態をまとめて反映
        return !this.view.canStart;
    }

    /**
     * 削除権限とジョブの取得
     */
    async loadView() {
        // 再接続後に新しい照会結果だけを反映
        const version = this.connectionVersion;
        // 読み込み中は開始操作を抑止
        this.isBusy = true;
        // 前回の通信エラーを解除
        this.errorMessage = '';
        // 前回の処理の診断を解除
        this.clientError = undefined;
        // 受付済み状態を残したまま再取得
        try {
            // サーバーから現在の応答を取得
            const response = await getView({ jobId: this.acceptedJobId || null });
            // 離脱後の応答で新しい画面を上書きしない。
            if (version !== this.connectionVersion)
                // 離脱前の結果を現在の画面に反映しない
                return;
            // 最新の応答から権限とジョブ状態を更新
            this.response = response;
            // この画面で確認した実行中ジョブを、完了後も追跡する
            if (!this.acceptedJobId && this.view.hasRun) {
                // 受付結果を確認できたジョブを追跡対象に設定
                this.acceptedJobId = this.view.jobId;
                // 受付状態が確定したため再確認の案内を解除
                this.acceptanceUnknown = false;
            } else if (this.acceptanceUnknown) {
                // 終了履歴だけでは直前の要求が受理されたか特定できない
                this.errorMessage = '受付結果が不明です。設定のApexジョブを確認してから画面を開き直してください。';
            }
        } catch (caughtError) {
            // 以前の照会の失敗を現在の画面へ表示しない。
            if (version !== this.connectionVersion)
                // 離脱前の結果を現在の画面に反映しない
                return;
            // 削除権限とジョブの取得で発生したエラーを記録
            this.reportClientError(caughtError, 'loadView', 'processing');
            // 内部の例外内容を画面へ転記しない
            this.errorMessage = '実行状態を取得できませんでした。権限を確認し、「実行状況を確認」を押してください。';
            // 不明な権限状態で開始を許可しない
            this.response = undefined;
        } finally {
            // 再取得操作を可能にする
            if (version === this.connectionVersion)
                // 操作の完了を画面に反映して再試行を許可
                this.isBusy = false;
        }
    }

    /**
     * 削除の確認と受付
     */
    async handleExecute() {
        // 削除の確認と受付中の例外を捕捉
        try {
            // 無効な状態のイベントや連打を無視
            if (!this.view.canStart) {
                // 現在の画面を保持
                return;
            }
            // 確認開始時の画面だけが受付要求を送れる。
            const version = this.connectionVersion;
            // モーダルを重複して開かない
            this.isBusy = true;
            // 送信済みの受付結果は離脱後も追跡する。
            let requested = false;
            // 確認と開始要求を順に実行
            try {
                // 標準モーダルのフォーカス・Escape処理を利用
                const confirmed = await AccountDeleteConfirm.open({ size: 'small', label: '取引先の削除確認' });
                // キャンセルや閉じる操作ではApexを呼び出さない
                if (confirmed !== true || version !== this.connectionVersion) {
                    // 状態変更なしで元の画面へ戻る
                    return;
                }
                // 新しい操作のエラーだけを表示
                this.errorMessage = '';
                // 前回の処理の診断を解除
                this.clientError = undefined;
                // 処理後の案内が見えるよう画面先頭へ移動
                scrollToScreenStart(this.template.querySelector('main'));
                // この操作が送信した受付だけを完了時に解放
                this.acceptedJobId = '';
                // 送信後の失敗を未送信と区別
                requested = true;
                // 最終的な環境・権限・重複判定をApexへ委譲
                this.startPending = true;
                // 受付応答を同じインスタンスで追跡する。
                this.response = await startRun();
                // ジョブIDがある場合だけ受付済みとして扱う
                this.acceptedJobId = this.response?.jobId || '';
            } catch (caughtError) {
                // 前の画面の確認失敗を新しい操作へ混ぜない。
                if (!requested && version !== this.connectionVersion)
                    // 未送信の処理を旧画面から開始しない
                    return;
                // 削除の確認と受付で発生したエラーを記録
                this.reportClientError(caughtError, 'handleExecute', 'processing');
                // 受付の成否を断定せず再確認を案内
                this.acceptanceUnknown = requested;
                // 送信済みの場合は再実行前の状態確認を案内
                this.errorMessage = requested
                    ? '受付結果を確認できませんでした。「実行状況を確認」を押し、Apexジョブを確認してください。'
                    : '削除確認を表示できませんでした。実行状況を確認してください。';
                // 応答欠落時に無条件で再実行を許可しない
                this.response = undefined;
            } finally {
                // 通信終了後の状態更新を許可
                if (requested)
                    // 実行要求の完了後に状態の再取得を許可
                    this.startPending = false;
                // 古い確認の終了で再接続後の確認や照会を解放しない。
                if (requested || version === this.connectionVersion)
                    // 操作の完了を画面に反映して再試行を許可
                    this.isBusy = false;
            }
        } catch (boundaryError) {
            // 削除の確認と受付で発生したエラーを記録
            this.reportClientError(boundaryError, 'handleExecute', 'ui-event');
        }
    }

    /**
     * 削除状況の再読み込み
     */
    handleRefresh() {
        // 削除状況の再読み込み中の例外を捕捉
        try {
            // 進行中の要求を重ねない
            if (!this.isBusy) {
                // 画面の権限とジョブをまとめて更新
                this.loadView();
            }
        } catch (boundaryError) {
            // 削除状況の再読み込みで発生したエラーを記録
            this.reportClientError(boundaryError, 'handleRefresh', 'ui-event');
        }
    }
}
