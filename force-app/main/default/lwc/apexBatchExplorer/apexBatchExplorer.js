import { LightningElement } from 'lwc';
import TIME_ZONE from '@salesforce/i18n/timeZone';
import loadPage from '@salesforce/apex/ApexBatchExplorerController.loadPage';
import { TABS, columnsFor, localDateTime, displayRow, buildCsv } from './apexBatchExplorerLogic';

/** Apex バッチ エクスプローラーの予約、クラス定義、実行履歴。 */
export default class ApexBatchExplorer extends LightningElement {
    tab = 'schedule';
    zone = TIME_ZONE;
    records = [];
    columns = [];
    requestVersion = 0;
    loadedAt = '';
    loading = false;
    error = '';
    downloadUrl = '';

    /** 選択中のタブの全件取得。 */
    connectedCallback() {
        this.refresh();
    }

    /** 離脱時に進行中の取得とダウンロード URL を無効化する。 */
    disconnectedCallback() {
        // 旧要求の成功、失敗、終了のすべてを無効にする。
        this.requestVersion++;
        // CSV のメモリーを解放する。
        if (this.downloadUrl) URL.revokeObjectURL(this.downloadUrl);
        this.downloadUrl = '';
    }

    get tabs() { return TABS.map(tab => ({ ...tab, selected: tab.value === this.tab })); }
    get empty() { return !this.error && !this.loading && !this.hasRows; }
    get hasRows() { return this.records.length > 0; }
    get exportDisabled() { return this.loading || Boolean(this.error) || !this.hasRows; }

    /** タブ変更時は新しい対象に対して検索する。 */
    handleTab(event) {
        // 再描画時に発生する同じタブの active イベントを除く。
        if (event.target.value === this.tab) return;
        this.tab = event.target.value;
        this.refresh();
    }

    /** 基準時刻を固定して取得し、全件を一つの表に渡す。 */
    async refresh() {
        // タブや条件の変更後に古い応答が画面を上書きするのを防ぐ。
        const version = ++this.requestVersion;
        this.records = [];
        this.columns = [];
        this.error = '';
        this.loadedAt = '';
        this.loading = true;
        const rows = [];
        let cursor = '';
        let cutoff = null;
        try {
            do {
                // 次ページはサーバーが返した境界から取得する。
                // eslint-disable-next-line no-await-in-loop -- 前ページの境界が次の要求に必要。
                const result = await loadPage({ request: JSON.stringify({ tab: this.tab, cursor, cutoff }) });
                if (version !== this.requestVersion) return;
                // 同一境界を繰り返す応答で取得を続けない。
                if (result.nextCursor && result.nextCursor === cursor) throw new Error();
                if (!cursor) this.columns = columnsFor(result.columns);
                cutoff = result.cutoff;
                cursor = result.nextCursor || '';
                rows.push(...result.rows.map(row => displayRow(this.tab, row, this.zone)));
            } while (cursor);
            this.records = rows;
            this.loadedAt = localDateTime(cutoff, this.zone);
        } catch (error) {
            // 別条件の正常表示を古い取得失敗で消さない。
            if (version === this.requestVersion) this.error = error?.body?.message || '一覧を取得できませんでした。再試行してください。';
        } finally {
            if (version === this.requestVersion) this.loading = false;
        }
    }

    /** 選択中の一覧の全件を CSV に保存する。 */
    exportCsv() {
        if (this.exportDisabled) return;
        // LWS が許可するバイナリ形式で UTF-8 BOM 付きファイルを作成する。
        const blob = new Blob([buildCsv(this.columns, this.records)], {type: 'application/octet-stream'});
        if (this.downloadUrl) URL.revokeObjectURL(this.downloadUrl);
        this.downloadUrl = URL.createObjectURL(blob);
        const link = this.template.querySelector('a[data-export]');
        link.href = this.downloadUrl;
        link.download = TABS.find(tab => tab.value === this.tab).label + '_' + this.loadedAt.slice(0, 10) + '.csv';
        link.click();
    }
}
