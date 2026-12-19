import { errorNoticePreview, scrollToScreenStart } from 'c/salesforceApiUtils';
import { shouldUpdateDiagnostic } from 'c/lwcDiagnosticUtils';
import { clientErrorDetails } from './testDataDeleteLogic';
import { LightningElement } from 'lwc';
import LightningConfirm from 'lightning/confirm';
import getView from '@salesforce/apex/TestDataDeleteController.getView';
import getRemaining from '@salesforce/apex/TestDataDeleteController.getRemaining';
import startRun from '@salesforce/apex/TestDataDeleteController.startRun';
import { createView, getAvailableObjectNames } from './testDataDeleteLogic';

/**
 * テストデータの一括削除
 */
export default class TestDataDelete extends LightningElement {
    // 残件数には未確認・対象外の説明も含まれるため文字列として表示する。
    columns = [['順序', 'order', 96], ['オブジェクト', 'label'], ['API名', 'name'], ['残件数', 'remaining']]
        .map(([label, fieldName, initialWidth]) => ({
            label, fieldName, initialWidth, type: 'text', wrapText: false, cellAttributes: { class: 'slds-text-body_small' }
        }));

    /**
     * 削除を開始できない理由
     */
    get viewBlockmessagePreview() {
        // 削除の実行を制限している条件を通知欄向けに要約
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

    // 最新の実行条件と受付ジョブを保持
    response;
    // 取得した残件数をオブジェクト別に保持
    counts = {};
    // 初回取得を含めて通信中の開始を抑止
    isBusy = true;
    // 利用者向けの通信エラー
    errorMessage = '';
    // この画面で受付したジョブを固定して追跡
    acceptedJobId = '';
    // 応答欠落を失敗確定や未受付として扱わない
    acceptanceUnknown = false;

    // 確認と照会を開始した画面の世代を識別
    connectionVersion = 0;
    // 受付要求の送信後は再接続しても結果が戻るまで開始をロックする。
    startPending = false;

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
            // 初期状態では全件削除を開始しない
            if (!this.startPending)
                // 接続時に削除の実行可否と最新状態を取得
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
        // 権限と件数が未確認なら開始を拒否
        return createView(this.response, this.counts, this.isBusy, this.acceptedJobId, this.acceptanceUnknown);
    }

    /**
     * 削除ボタンの無効判定
     */
    get isExecuteDisabled() {
        // 判定の正本はLogicの表示モデル
        return !this.view.canStart;
    }

    /**
     * 削除条件と残件数の取得
     */
    async loadView() {
        // 再接続後に新しい照会結果だけを反映
        const version = this.connectionVersion;
        // 古い残件数を今回の確認結果へ混ぜない
        this.isBusy = true;
        // 新しい問い合わせのエラーだけを表示
        this.errorMessage = '';
        // 前回の処理の診断を解除
        this.clientError = undefined;
        // 再取得が途中で失敗しても以前のゼロ件を使わない
        this.counts = {};
        // 実効権限を確認した後で各オブジェクトを照会
        try {
            // 受付したIDがある場合だけ指定して取得
            const response = await getView({ jobId: this.acceptedJobId || null });
            // 離脱後の応答で新しい画面を上書きしない。
            if (version !== this.connectionVersion)
                // 離脱前の結果を現在の画面に反映しない
                return;
            // 最新の応答から権限とジョブ状態を更新
            this.response = response;
            // 権限がない場合はデータ照会を行わない
            if (this.response.errorMessage) {
                // 拒否理由は表示モデルから描画
                return;
            }
            // 処理中に取得した残件数で終了後の状態を判定しない
            await this.readCountsAndStatus(response, version);
        } catch (caughtError) {
            // 以前の照会の失敗を現在の画面へ表示しない。
            if (version !== this.connectionVersion)
                // 離脱前の結果を現在の画面に反映しない
                return;
            // 削除条件と残件数の取得で発生したエラーを記録
            this.reportClientError(caughtError, 'loadView', 'processing');
            // 組織の例外やレコード内容を表示しない
            this.errorMessage = '状態を取得できませんでした。「実行状況・残件数を確認」で再確認してください。';
            // 通信失敗後は開始不可にする
            this.response = undefined;
        } finally {
            // 読み取りの再実行を許可
            if (version === this.connectionVersion)
                // 操作の完了を画面に反映して再試行を許可
                this.isBusy = false;
        }
    }

    /**
     * 残件数とジョブ状態の照合
     */
    async readCountsAndStatus(response, version) {
        // 同期SOQLの上限を避けるため対象別に問い合わせる
        const names = getAvailableObjectNames(response);
        // 全対象の結果がそろうまで実行可否を確定しない
        const results = await Promise.all(names.map((objectName) => getRemaining({ objectName })));
        // 離脱前の応答を破棄
        if (version !== this.connectionVersion) return;
        // 一部の権限拒否も未確認として扱う
        const denied = results.find((result) => result.errorMessage);
        if (denied) {
            // 再照会失敗時も処理中の件数を流用しない
            this.errorMessage = denied.errorMessage;
            return;
        }
        // 件数確認中の開始・終了を検出
        const latest = await getView({ jobId: this.acceptedJobId || null });
        // 再接続後の結果を上書きしない
        if (version !== this.connectionVersion) return;
        // 最後に確認できた状態を表示
        this.response = latest;
        // 権限を失った場合は件数を表示しない
        if (latest.errorMessage) return;
        // 終了をまたいだ件数を破棄し、終了後の対象一覧で再取得
        if (response.executionState === 'RUNNING' && latest.executionState === 'IDLE') {
            await this.readCountsAndStatus(latest, version);
            // 終了前の残件数で再取得結果を上書きしない
            return;
        }
        // 再照会中に別の処理が始まった場合も最新の状態で実行を抑止
        this.counts = Object.fromEntries(results.map((result) => [result.objectName, result.remaining]));
    }

    /**
     * 削除の確認と受付
     */
    async handleExecute() {
        // 削除の確認と受付中の例外を捕捉
        try {
            // 連打や無効な状態でのイベントを無視
            if (!this.view.canStart) {
                // サーバーへ要求しない
                return;
            }
            // 確認開始時の画面だけが受付要求を送れる。
            const version = this.connectionVersion;
            // 確認ダイアログの重複も抑止
            this.isBusy = true;
            // 確認のキャンセルと受付応答の欠落を区別
            let requested = false;
            // 標準の確認ダイアログでキーボードとフォーカスを扱う
            try {
                // 手動作成データと照会可能なファイルの削除範囲を明示
                const confirmed = await LightningConfirm.open({
                    label: 'テストデータの全件削除',
                    message:
                        '一覧のオブジェクトの全レコードを削除します。手動作成データ、実行ユーザーが照会できるファイルとその全バージョンも対象です。画面を閉じても処理は続きます。実行しますか？',
                    theme: 'error'
                });
                // キャンセル時は以前の追跡状態を維持
                if (confirmed !== true || version !== this.connectionVersion) {
                    // 削除要求を送らない
                    return;
                }
                // 前の通信エラーを解除
                this.errorMessage = '';
                // 前回の処理の診断を解除
                this.clientError = undefined;
                // 処理後の案内が見えるよう画面先頭へ移動
                scrollToScreenStart(this.template.querySelector('main'));
                // 新しい受付を過去のジョブで完了扱いしない
                this.acceptedJobId = '';
                // 要求送信後の通信失敗は受付不明にする
                requested = true;
                // サーバーで実効権限・環境・重複を再確認
                this.startPending = true;
                // 受付応答を同じインスタンスで追跡する。
                this.response = await startRun({ confirmation: 'DELETE_ALL' });
                // 正常な拒否応答は受付不明にしない
                this.acceptedJobId = this.response.jobId || '';
                // 削除中の件数は再取得するまで表示しない
                this.counts = {};
            } catch (caughtError) {
                // 前の画面の確認失敗を新しい操作へ混ぜない。
                if (!requested && version !== this.connectionVersion)
                    // 未送信の処理を旧画面から開始しない
                    return;
                // 削除の確認と受付で発生したエラーを記録
                this.reportClientError(caughtError, 'handleExecute', 'processing');
                // ダイアログだけの失敗で受付不明にしない
                this.acceptanceUnknown = requested;
                // 不明な受付は自動で再送しない
                this.response = undefined;
                // ジョブ確認後に画面を開き直して明示的に再確認
                this.errorMessage = requested
                    ? '受付結果が不明です。設定のApexジョブで実行状況を確認してください。自動再実行は行いません。'
                    : '削除確認を表示できませんでした。再確認してください。';
            } finally {
                // 結果照会を可能にする
                if (requested)
                    // 受付処理が終了したら実行状態を確認可能にする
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
     * 残件数の再読み込み
     */
    handleRefresh() {
        // 残件数の再読み込み中の例外を捕捉
        try {
            // 進行中のリクエストを重ねない
            if (!this.isBusy) {
                // 新規削除を開始せず状態だけを照会
                this.loadView();
            }
        } catch (boundaryError) {
            // 残件数の再読み込みで発生したエラーを記録
            this.reportClientError(boundaryError, 'handleRefresh', 'ui-event');
        }
    }
}