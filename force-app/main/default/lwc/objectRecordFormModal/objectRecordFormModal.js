import { errorNoticePreview, scrollToScreenStart } from 'c/salesforceApiUtils';
import { shouldUpdateDiagnostic } from 'c/lwcDiagnosticUtils';
import { clientErrorDetails } from './objectRecordFormModalLogic';
import { api } from 'lwc';
import LightningModal from 'lightning/modal';
import { createCompletionResult, createSaveError } from './objectRecordFormModalLogic';

/**
 * レコード入力フォーム
 */
export default class ObjectRecordFormModal extends LightningModal {
    /**
     * フォームエラーの要約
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

    // 親で権限確認した対象オブジェクトを標準フォームへ渡す
    @api objectApiName;
    // 操作結果の利用者向け名称を受け取る
    @api objectLabel;
    // 編集時だけ対象レコードを指定
    @api recordId;
    // 親が権限を確認した対象レコードタイプ
    @api recordTypeId;
    // 取引先の作成前に利用可能なレコードタイプを選択
    @api recordTypeOptions;
    chosenTypeId;

    /**
     * 選択前は利用者の既定タイプを表示
     */
    get selectedTypeId() {
        return this.chosenTypeId ?? this.recordTypeId;
    }

    /**
     * ラジオボタンで選択されたタイプを保持
     */
    handleTypeChange(event) {
        this.chosenTypeId = event.detail.value;
    }

    /**
     * 作成フォームへ進むレコードタイプを返却
     */
    handleTypeNext() {
        this.close(this.selectedTypeId);
    }

    // 親がレイアウトと項目権限から構築した項目を受け取る
    @api formSections = [];
    // ContentDocumentでは標準アップロードへ切り替える
    @api isFileUpload = false;
    // 同じフォームからの保存要求の重複送信を防ぐ
    isSaving = false;
    // フォーム内で保存エラーを読み上げ可能にする
    errorMessage;

    /**
     * 入力内容の検証と送信
     */
    handleSubmit(event) {
        // 入力内容の検証と送信中の例外を捕捉
        try {
            // 進行中の保存へ追加送信しない
            if (this.isSaving) {
                // 送信中のフォームに対する二重送信を取り消す
                event.preventDefault();
                // 先行する保存の進捗表示を維持
                return;
            }
            // 不正な項目をすべて表示し、最初のエラーで検証を止めない
            const isValid = [...this.template.querySelectorAll('lightning-input-field')].reduce(
                (valid, field) => field.reportValidity() && valid,
                true
            );
            // 標準フォームが不正な値を送信しないよう中止
            if (!isValid) {
                // 入力エラーがあるフォームの標準送信を取り消す
                event.preventDefault();
                // 保存中に切り替えず入力欄の修正を待つ
                return;
            }
            // 再試行で以前のエラーを残さない
            this.errorMessage = undefined;
            // 前回の処理の診断を解除
            this.clientError = undefined;
            // 保存完了まで送信ボタンを無効化
            this.revealSaveProgress = true;
            // 送信後の再操作を抑止
            this.isSaving = true;
        } catch (boundaryError) {
            // 入力エラーがあれば送信を中止
            // 入力検証で失敗した場合は標準フォームの送信を必ず止める
            event.preventDefault();
            // 入力検証で失敗したら修正後の再送信を許可
            this.isSaving = false;
            // 送信処理の失敗箇所を記録
            this.reportClientError(boundaryError, 'handleSubmit', 'ui-event');
        }
    }

    /**
     * 処理開始時のモーダル先頭へのスクロール
     */
    renderedCallback() {
        // 保存開始後の最初の描画か確認
        if (this.revealSaveProgress) {
            // 再描画ごとのスクロールを防止
            this.revealSaveProgress = false;
            // 保存の進捗が見える位置まで移動
            scrollToScreenStart(this.refs?.bodyStart);
        }
    }

    /**
     * 保存完了の通知
     */
    handleSuccess() {
        // 保存完了の通知中の例外を捕捉
        try {
            // 作成と更新を区別した通知内容を返す
            this.close(createCompletionResult({ recordId: this.recordId, objectLabel: this.objectLabel }));
        } catch (boundaryError) {
            // 保存完了の通知で発生したエラーを記録
            this.reportClientError(boundaryError, 'handleSuccess', 'ui-event');
        }
    }

    /**
     * アップロード完了の通知
     */
    handleUploadFinished(event) {
        // アップロード完了の通知中の例外を捕捉
        try {
            // ファイル情報そのものは親へ持ち出さず登録件数を通知
            this.close(createCompletionResult({ files: event.detail?.files ?? [] }));
        } catch (boundaryError) {
            // アップロード完了の通知で発生したエラーを記録
            this.reportClientError(boundaryError, 'handleUploadFinished', 'ui-event');
        }
    }

    /**
     * 保存エラーの表示
     */
    handleError(event) {
        // 保存エラーの表示中の例外を捕捉
        try {
            // 再入力後の保存を可能にする
            this.isSaving = false;
            // UI APIのメッセージがなければ対象名を含む案内へフォールバック
            this.errorMessage = createSaveError(event.detail, this.objectLabel);
            // 項目やレコードの拒否理由はモーダル内の通知に集約
            if (!event.detail?.output)
                // 保存先から届いた失敗を診断欄に記録
                this.reportClientError(event.detail, 'handleError', 'record-save');
        } catch (boundaryError) {
            // 保存エラーの表示で発生したエラーを記録
            this.reportClientError(boundaryError, 'handleError', 'ui-event');
        }
    }

    /**
     * 閉じるボタンの表示名
     */
    get dismissLabel() {
        // 送信済みの場合は取り消しと誤認しない表示に変更
        return this.isSaving ? '閉じる' : 'キャンセル';
    }

    /**
     * 入力の取り消し
     */
    handleCancel() {
        // 入力の取り消し中の例外を捕捉
        try {
            // 保存成功の通知は標準フォームから成功応答を受けたときだけ返す。
            this.close();
        } catch (boundaryError) {
            // 入力の取り消しで発生したエラーを記録
            this.reportClientError(boundaryError, 'handleCancel', 'ui-event');
        }
    }
}
