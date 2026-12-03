import { getApexMessage, errorNoticePreview, scrollToScreenStart } from 'c/salesforceApiUtils';
import { LightningElement } from 'lwc';
import LightningConfirm from 'lightning/confirm';
import getPreview from '@salesforce/apex/SandboxMaskingController.getPreview';
import startRun from '@salesforce/apex/SandboxMaskingController.startRun';

import { createSectionGroups, VISIBLE_FIELD_ROWS } from './sandboxMaskingLogic';

const targets = [
    { name: 'Account', label: '取引先' },
    { name: 'Contact', label: '取引先責任者' },
    { name: 'Lead', label: 'リード' },
    { name: 'Task', label: 'ToDo' },
    { name: 'Event', label: '行動' }
];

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
    confirming = false;
    submitting = false;
    tableObserver;

    /**
     * 接続時の初期化
     */
    connectedCallback() {
        this.initialize();
    }

    /**
     * 折り返しを含む先頭5行の高さにスクロール領域を合わせる
     */
    renderedCallback() {
        this.tableObserver?.disconnect();
        const tables = this.template.querySelectorAll('.c-table-scroll table');
        if (!tables.length) return;
        this.tableObserver = new ResizeObserver((entries) => {
            for (const { target: table } of entries) {
                const lastRow = table.tBodies[0].rows[VISIBLE_FIELD_ROWS - 1];
                const height = lastRow.getBoundingClientRect().bottom - table.getBoundingClientRect().top;
                table.parentElement.style.maxHeight = `${height}px`;
            }
        });
        tables.forEach((table) => this.tableObserver.observe(table));
    }

    /**
     * 切断時の後処理
     */
    disconnectedCallback() {
        this.tableObserver?.disconnect();
        this.version++;
        this.confirming = false;
    }

    /**
     * マスキング画面の初期化
     */
    async initialize() {
        this.targets = [];
        this.total = 0;
        await this.request(getPreview, (result) => {
            this.targets = targets.map(({ name, label }) => ({
                name, label,
                groups: createSectionGroups(result[name].fields, label),
                count: result[name].recordCount
            }));
            this.total = this.targets.reduce((sum, target) => sum + target.count, 0);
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
        return this.busy || this.confirming || this.submitting || !this.total || Boolean(this.message);
    }

    /**
     * 確認ダイアログで承認されたマスキングの実行
     */
    async handleRun() {
        if (this.runDisabled)
            return;
        const version = this.version;
        this.confirming = true;
        try {
            const confirmed = await LightningConfirm.open({
                label: 'マスキングの実行確認',
                message: `一覧の5オブジェクトの対象項目を置き換えます（現在 ${this.total} 件）。元の値には戻せません。マスキングを実行しますか？`,
                theme: 'warning'
            });
            if (confirmed !== true || version !== this.version)
                return;
        } catch {
            if (version === this.version)
                this.error = '確認画面を開けませんでした。もう一度お試しください。';
            return;
        } finally {
            if (version === this.version)
                this.confirming = false;
        }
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