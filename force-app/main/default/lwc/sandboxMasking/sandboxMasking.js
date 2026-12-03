import { getApexMessage, errorNoticePreview, scrollToScreenStart } from 'c/salesforceApiUtils';
import { LightningElement } from 'lwc';
import getFields from '@salesforce/apex/SandboxMaskingController.getFields';
import preview from '@salesforce/apex/SandboxMaskingController.preview';
import startRun from '@salesforce/apex/SandboxMaskingController.startRun';

import { createSectionGroups } from './sandboxMaskingLogic';

/**
 * Sandbox マスキング
 */
export default class SandboxMasking extends LightningElement {
    /**
     * マスキングエラーの要約
     */
    get errorPreview() {
        return errorNoticePreview(this.error);
    }

    targets = [];
    total = 0;
    busy = false;
    error = '';
    message = '';
    version = 0;
    submitting = false;

    /**
     * 接続時の初期化
     */
    connectedCallback() {
        this.initialize();
    }

    /**
     * 切断時の後処理
     */
    disconnectedCallback() {
        this.version++;
    }

    /**
     * マスキング画面の初期化
     */
    async initialize() {
        this.targets = [];
        this.total = 0;
        await this.request(() => Promise.all([
            getFields({ objectName: 'Account' }), getFields({ objectName: 'Contact' }), getFields({ objectName: 'Lead' }), preview()
        ]), ([accounts, contacts, leads, counts]) => {
            this.targets = [
                { name: 'Account', label: '取引先', groups: createSectionGroups(accounts, '取引先'), count: counts.Account },
                { name: 'Contact', label: '取引先責任者', groups: createSectionGroups(contacts, '取引先責任者'), count: counts.Contact },
                { name: 'Lead', label: 'リード', groups: createSectionGroups(leads, 'リード'), count: counts.Lead }
            ];
            this.total = counts.Account + counts.Contact + counts.Lead;
        });
    }

    /**
     * マスキング操作の実行と結果反映
     */
    async request(operation, apply) {
        const version = ++this.version;
        this.busy = true;
        this.error = '';
        this.message = '';
        try {
            const result = await operation();
            if (version === this.version)
                apply(result);
        } catch (error) {
            if (version === this.version) {
                this.error = getApexMessage(error, '処理に失敗しました。実行状況と権限を確認してください。');
            }
        } finally {
            if (version === this.version)
                this.busy = false;
        }
    }

    /**
     * マスキング実行を無効にする条件
     */
    get runDisabled() {
        return this.busy || this.submitting || !this.total || Boolean(this.message);
    }

    /**
     * マスキングの実行
     */
    async handleRun() {
        if (this.runDisabled)
            return;
        scrollToScreenStart(this.template.querySelector('main'));
        this.submitting = true;
        try {
            await this.request(() => startRun(), () => {
                this.message = '実行を受け付けました。全対象の処理後に結果をメールでお知らせします。';
            });
        } finally {
            this.submitting = false;
        }
    }
}