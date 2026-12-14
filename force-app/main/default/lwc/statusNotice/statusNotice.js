import { api, LightningElement } from 'lwc';

/** 操作結果と進捗の通知 */
export default class StatusNotice extends LightningElement {
    // 受付成功の通知を一般の案内と区別する。
    @api success = false;
    // 処理中の通知では画面側のスピナーと重複するアイコンを省く。
    @api loading = false;

    /** 結果と案内のアイコン表示判定 */
    get showIcon() {
        return !this.loading;
    }

    /** 通知の配色とレイアウト */
    get noticeClass() {
        // 処理中は進捗の本文だけを表示する。
        if (this.loading) {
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