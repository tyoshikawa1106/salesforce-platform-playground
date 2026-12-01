import { errorNoticePreview, scrollToScreenStart } from 'c/salesforceApiUtils';
import { recordLog } from 'c/lwcLoggerUtils';
import { clientErrorDetails } from './objectRecordFormModalLogic';
import { api } from 'lwc';
import LightningModal from 'lightning/modal';
import { createCompletionResult, createSaveError } from './objectRecordFormModalLogic';

// 標準モーダルのフォーカス管理下でレコード保存とアップロードを処理
export default class ObjectRecordFormModal extends LightningModal {
    // 複数の修正理由を通知の表示順で返す
    get errorMessagePreview() {
        return errorNoticePreview(this.errorMessage);
    }

    // 診断表示は失敗時だけ生成し、成功ログは保持しない
    clientError;

    // 明示的に捕捉した例外を本文なしの診断へ変換
    reportClientError(error, operation, phase) {
        // この画面専用のLogicで固定の処理位置を生成
        const details = clientErrorDetails(error, operation, phase);
        // 記録の重複だけ共通処理で抑止し、表示状態は画面側で更新
        if (!recordLog(this.clientError, details)) return;
        // 同じ画面の診断表示へ新しい記録を反映
        this.clientError = details;
    }

    // 子の描画と宣言的イベントの失敗を親画面内で受け止める
    errorCallback(error) {
        // Salesforce全体の例外ではなく、この境界内の子だけを扱う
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
    // 親がレイアウトと項目権限から構築した項目を受け取る
    @api formSections = [];
    // ContentDocumentでは標準アップロードへ切り替える
    @api isFileUpload = false;
    // 同じフォームからの保存要求の重複送信を防ぐ
    isSaving = false;
    // フォーム内で保存エラーを読み上げ可能にする
    errorMessage;

    // 入力検証を通過した場合だけ標準フォームの送信を許可
    handleSubmit(event) {
        // 操作・取得・描画の入口で自画面の例外を捕捉
        try {
            // 進行中の保存へ追加送信しない
            if (this.isSaving) {
                event.preventDefault();
                return;
            }
            // 不正な項目をすべて表示し、最初のエラーで検証を止めない
            const isValid = [...this.template.querySelectorAll('lightning-input-field')].reduce(
                (valid, field) => field.reportValidity() && valid,
                true
            );
            // 標準フォームが不正な値を送信しないよう中止
            if (!isValid) {
                event.preventDefault();
                return;
            }
            // 再試行で以前のエラーを残さない
            this.errorMessage = undefined;
            // 保存完了まで送信ボタンを無効化
            this.revealSaveProgress = true;
            this.isSaving = true;
        } catch (boundaryError) {
            // 利用者の入力や応答本文を含めず処理場所を表示
            // 入力検証で失敗した場合は標準フォームの送信を必ず止める
            event.preventDefault();
            // 入力検証で失敗したら修正後の再送信を許可する
            this.isSaving = false;
            this.reportClientError(boundaryError, 'handleSubmit', 'ui-event');
        }
    }

    // 長い入力フォームでもモーダル先頭の進捗を開始時に一度だけ表示
    renderedCallback() {
        if (this.revealSaveProgress) {
            this.revealSaveProgress = false;
            scrollToScreenStart(this.refs?.bodyStart);
        }
    }

    // 保存が確定した結果をモーダルの呼び出し元へ返す
    handleSuccess() {
        // 操作・取得・描画の入口で自画面の例外を捕捉
        try {
            // 作成と更新を区別した通知内容を返す
            this.close(createCompletionResult({ recordId: this.recordId, objectLabel: this.objectLabel }));
        } catch (boundaryError) {
            // 利用者の入力や応答本文を含めず処理場所を表示
            this.reportClientError(boundaryError, 'handleSuccess', 'ui-event');
        }
    }

    // 標準アップロードが完了した件数を呼び出し元へ返す
    handleUploadFinished(event) {
        // 操作・取得・描画の入口で自画面の例外を捕捉
        try {
            // ファイル情報そのものは親へ持ち出さず登録件数を通知
            this.close(createCompletionResult({ files: event.detail?.files ?? [] }));
        } catch (boundaryError) {
            // 利用者の入力や応答本文を含めず処理場所を表示
            this.reportClientError(boundaryError, 'handleUploadFinished', 'ui-event');
        }
    }

    // 保存エラーをモーダル内で表示して再試行と閉じる操作を許可
    handleError(event) {
        // 操作・取得・描画の入口で自画面の例外を捕捉
        try {
            // 再入力後の保存を可能にする
            this.isSaving = false;
            // UI APIのメッセージがなければ対象名を含む案内へフォールバック
            this.errorMessage = createSaveError(event.detail, this.objectLabel);
            // 項目やレコードの拒否理由はモーダル内の通知に集約する
            if (!event.detail?.output) this.reportClientError(event.detail, 'handleError', 'record-save');
        } catch (boundaryError) {
            // 利用者の入力や応答本文を含めず処理場所を表示
            this.reportClientError(boundaryError, 'handleError', 'ui-event');
        }
    }

    // 送信済みの要求と、入力中の取り消しを区別する。
    get dismissLabel() {
        return this.isSaving ? '閉じる' : 'キャンセル';
    }

    // 送信済みの要求はそのままにしてフォームを閉じる。
    handleCancel() {
        // 操作・取得・描画の入口で自画面の例外を捕捉
        try {
            // 保存成功の通知は標準フォームから成功応答を受けたときだけ返す。
            this.close();
        } catch (boundaryError) {
            // 利用者の入力や応答本文を含めず処理場所を表示
            this.reportClientError(boundaryError, 'handleCancel', 'ui-event');
        }
    }
}