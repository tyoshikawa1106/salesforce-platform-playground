import { api, LightningElement } from 'lwc';

/** 操作結果と進捗の通知 */
export default class StatusNotice extends LightningElement {
    // 受付成功の通知を一般の案内と区別する。
    @api success = false;
    // 処理中はアイコンの位置にスピナーを表示する。
    @api loading = false;

    // 認証確認を画面の背景上に表示する。
    @api inlineLoading = false;

    /** 進捗スピナーの配色 */
    get spinnerVariant() {
        // 背景なしの進捗にはブランド色、通知帯には白を使用する。
        return this.inlineLoading ? 'brand' : 'inverse';
    }

    /** 通知の配色とレイアウト */
    get noticeClass() {
        // 認証確認の進捗は背景を付けず、通常の本文として配置する。
        if (this.loading && this.inlineLoading) {
            return 'slds-media slds-media_center slds-m-vertical_medium c-inline-progress';
        }
        // 本文・アイコン・余白は共通にし、結果に応じて標準テーマを選ぶ。
        return 'slds-scoped-notification slds-media slds-media_center slds-m-vertical_medium ' +
            (this.success ? 'slds-theme_success' : 'slds-theme_info');
    }

    /** 通知の種類を示すアイコン */
    get iconName() {
        // 受付成功にはチェック、一般の案内には情報アイコンを表示する。
        return this.success ? 'utility:success' : 'utility:info';
    }
}