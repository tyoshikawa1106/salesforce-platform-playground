import { getApexMessage, errorNoticePreview, scrollToScreenStart } from 'c/salesforceApiUtils';
import { LightningElement } from 'lwc';
import LightningConfirm from 'lightning/confirm';
import getAdditionalObjects from '@salesforce/apex/SandboxMaskingController.getAdditionalObjects';
import getAdditionalCount from '@salesforce/apex/SandboxMaskingController.getAdditionalCount';
import getPreview from '@salesforce/apex/SandboxMaskingController.getPreview';
import startRunWithFields from '@salesforce/apex/SandboxMaskingController.startRunWithFields';

import { createInitialTargets, additionalOptions, VISIBLE_FIELD_ROWS } from './sandboxMaskingLogic';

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
    choices = [];
    search = '';
    pickerOpen = false;
    busy = false;
    error = '';
    message = '';
    version = 0;
    confirming = false;
    submitting = false;
    tableObserver;
    observeTablesAfterPreview = false;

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
        if (!this.observeTablesAfterPreview) return;
        this.observeTablesAfterPreview = false;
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
        this.choices = [];
        this.search = '';
        this.pickerOpen = false;
        await this.request(getPreview, (result) => {
            this.observeTablesAfterPreview = true;
            this.targets = createInitialTargets(result);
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

    /** 表示中の全オブジェクトの件数 */
    get total() {
        return this.targets.reduce((sum, target) => sum + target.count, 0);
    }

    /** 実行中または初期表示前の編集ロック */
    get editingDisabled() {
        return !this.targets.length || this.busy || this.confirming || this.submitting || Boolean(this.message);
    }

    /** 検索条件と現在の選択に合う追加候補 */
    get options() {
        return additionalOptions(this.choices, this.targets, this.search);
    }

    /** 手動設定欄の編集を今回の実行内容に反映する */
    handleFieldChange(event) {
        const input = event.target;
        input.setCustomValidity('');
        this.targets = this.targets.map((target) => {
            if (target.name === input.dataset.object) {
                return { ...target, manualInput: input.value };
            }
            return target;
        });
    }

    /** 選択できるオブジェクト一覧を開く */
    async openPicker() {
        if (this.editingDisabled) return;
        await this.request(getAdditionalObjects, (choices) => {
            this.choices = choices;
            this.search = '';
            this.pickerOpen = true;
        });
    }

    /** 追加候補の検索 */
    searchObjects(event) {
        this.search = event.target.value;
    }

    /** 候補一覧を閉じる */
    closePicker() {
        this.pickerOpen = false;
    }

    /** 選択したオブジェクトの件数取得と手動設定欄の追加 */
    async addObject(event) {
        if (this.editingDisabled) return;
        const name = event.currentTarget.dataset.name;
        const option = this.choices.find((item) => item.value === name);
        if (!option || this.targets.some((target) => target.name === name)) return;
        await this.request(() => getAdditionalCount({ objectName: name }), (count) => {
            this.targets = [...this.targets, { name, label: option.label, count, groups: [], additional: true, manualInput: '' }];
            this.closePicker();
        });
    }

    /** 今回の実行から追加対象と入力値を取り除く */
    removeObject(event) {
        if (this.editingDisabled) return;
        this.targets = this.targets.filter((target) => !target.additional || target.name !== event.currentTarget.dataset.name);
        this.error = '';
    }

    /**
     * マスキング実行を無効にする条件
     */
    get runDisabled() {
        return this.editingDisabled || !this.total;
    }

    /**
     * 現在画面にある対象から実行用の手動設定を読み取る
     * @returns {Object|null} オブジェクト別の入力、必須欄が空なら null
     */
    readManualFields() {
        const fieldsByObject = {};
        for (const target of this.targets) {
            const value = target.manualInput.trim();
            if (target.additional && !value.split(/[,\r\n]/).some((name) => name.trim())) {
                const input = this.template.querySelector(`lightning-textarea[data-object="${target.name}"]`);
                input.setCustomValidity('項目を指定するか、オブジェクトを取り除いてください。');
                input.reportValidity();
                input.focus();
                return null;
            }
            if (value) {
                fieldsByObject[target.name] = value;
            }
        }
        return fieldsByObject;
    }

    /**
     * 確認ダイアログで承認されたマスキングの実行
     */
    async handleRun() {
        if (this.runDisabled)
            return;
        const fieldsByObject = this.readManualFields();
        if (!fieldsByObject) return;
        const version = this.version;
        this.confirming = true;
        try {
            const confirmed = await LightningConfirm.open({
                label: 'マスキングの実行確認',
                message: `一覧の${this.targets.length}オブジェクトの対象項目を置き換えます（現在 ${this.total} 件）。元の値には戻せません。マスキングを実行しますか？`,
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
            await this.request(() => startRunWithFields({ fieldsByObject }), () => {
                this.targets = this.targets.map((target) => ({ ...target, manualInput: '' }));
                this.message = '実行を受け付けました。全対象の処理後に結果をメールでお知らせします。';
            });
        } finally {
            this.submitting = false;
        }
    }
}