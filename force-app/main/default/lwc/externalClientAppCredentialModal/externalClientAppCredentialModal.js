import { api } from 'lwc';
import LightningModal from 'lightning/modal';
import { matchesApplicationId } from './externalClientAppCredentialModalLogic';

/**
 * 外部クライアントアプリのコンシューマ鍵と秘密確認
 */
export default class ExternalClientAppCredentialModal extends LightningModal {
    // 親で正規化した18桁の対象IDを照合に使用
    @api expectedId;
    // 利用者が適用対象を識別できる名称を受け取る
    @api applicationLabel;
    // 確認IDは毎回空欄から入力する
    confirmationId = '';

    /**
     * 入力した認証情報の反映
     */
    handleChange(event) {
        // 入力値を秘密情報と混同せず確認用途だけに保持
        this.confirmationId = event.target.value;
        // 修正中の古いエラーを解除
        event.target.setCustomValidity('');
        // 入力欄の表示を最新にする
        event.target.reportValidity();
    }

    /**
     * 入力した認証情報の確定
     */
    handleSubmit() {
        // 標準入力欄のエラー表示を利用する
        const input = this.template.querySelector('lightning-input');
        // 不一致の理由をモーダル内の入力欄へ関連付ける
        const valid = matchesApplicationId(this.confirmationId, this.expectedId);
        // 不一致のままモーダルを閉じない
        input.setCustomValidity(valid ? '' : '選択したアプリのIDと一致する15桁または18桁のIDを入力してください。');
        // エラーを入力欄の直下に表示
        input.reportValidity();
        // 検証済みの入力だけを更新処理へ渡す
        if (valid)
            // 前後の空白を除いた確認用IDを呼び出し元へ返却
            this.close(this.confirmationId.trim());
    }

    /**
     * 編集内容の取り消し
     */
    handleCancel() {
        // キャンセルでは生成・適用へ進めない
        this.close();
    }
}
