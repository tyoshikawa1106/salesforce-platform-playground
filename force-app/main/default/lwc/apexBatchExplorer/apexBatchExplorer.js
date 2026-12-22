import { DatatablePreferences } from 'c/salesforceApiUtils';
import { LightningElement } from 'lwc';
import TIME_ZONE from '@salesforce/i18n/timeZone';
import loadPage from '@salesforce/apex/ApexBatchExplorerController.loadPage';
import {
    TABS,
    classFieldFor,
    columnsFor,
    localDateTime,
    displayRow,
    filterByClass,
    buildCsv
} from './apexBatchExplorerLogic';

const PAGE_SIZE = 250;

/** Apexバッチエクスプローラーの予約、クラス定義、実行履歴。 */

export default class ApexBatchExplorer extends DatatablePreferences(LightningElement) {
    /** 列設定の適用対象 */
    get tableScope() {
        return this.tab;
    }

    // 初回はジョブ予定を表示
    tab = 'schedule';
    // 実行日時を利用者の時間帯に合わせる
    zone = TIME_ZONE;
    // クラス照合済みのジョブ予定だけを再検索用に保持
    allRows = [];
    filteredSchedules = [];
    page = 0;
    cursors = [''];
    cutoff = null;
    totalCount = 0;
    searchTimer;
    exporting = false;
    // 選択タブの検索入力
    classSearch = '';
    // 初期表示はクラス名の完全一致
    exactMatch = true;
    // 取得完了までジョブ行を空にする
    records = [];
    // CSVには先頭ページの列をすべて残す
    csvColumns = [];
    // 選択タブの画面表示用の列
    columns = [];
    // タブ変更前の応答を識別する世代
    requestVersion = 0;
    // 取得前は更新日時を表示しない
    loadedAt = '';
    // 再取得中の操作を制御
    loading = false;
    // 初回取得前はエラー表示を隠す
    error = '';
    // 保存用の一時URLを離脱時に解放するため保持
    downloadUrl = '';

    /** 選択中のタブの全件取得。 */
    connectedCallback() {
        // 画面接続時に選択中のジョブ一覧を取得
        this.refresh();
    }

    /** 離脱時に進行中の取得とダウンロード URL を無効化する。 */
    disconnectedCallback() {
        // 旧要求の成功、失敗、終了のすべてを無効にする。
        clearTimeout(this.searchTimer);
        this.requestVersion++;
        // CSV のメモリーを解放する。
        if (this.downloadUrl) URL.revokeObjectURL(this.downloadUrl);
        // 解放したCSVの参照を破棄
        this.downloadUrl = '';
    }

    // 選択中のタブだけを強調する表示定義
    get tabs() {
        return TABS.map((tab) => ({ ...tab, selected: tab.value === this.tab }));
    }
    // 取得に成功して該当行がない場合の案内
    get empty() {
        return !this.error && !this.loading && !this.hasRows;
    }
    // 一覧を表示する行の有無
    get hasRows() {
        return this.records.length > 0;
    }
    // 取得中や失敗時と空一覧での出力制限
    get exportDisabled() {
        return this.loading || this.exporting || Boolean(this.error) || !this.hasRows;
    }

    /** 一覧と同じ列定義から検索対象の表示名を取得する。 */
    get searchLabel() {
        // 絞り込みと同じキーで列を特定
        const field = classFieldFor(this.tab);
        // 列定義の取得中は仮のラベルを表示しない
        return this.columns.find((column) => column.fieldName === field)?.label ?? '';
    }

    /** 入力例にも現在の検索対象を反映する。 */
    get searchPlaceholder() {
        // 初回取得中は対象列が未確定
        return this.searchLabel ? `${this.searchLabel}で検索` : '';
    }

    /** 一覧下部に表示する件数。 */
    get countLabel() {
        if (!this.totalCount) return '0件';
        const start = this.page * PAGE_SIZE;
        return `${start + 1} ～ ${start + this.records.length} 件 / 全 ${this.totalCount} 件`;
    }

    get busy() {
        return this.loading || this.exporting;
    }

    get previousDisabled() {
        return this.loading || this.exporting || this.page === 0;
    }

    get nextDisabled() {
        return (
            this.loading ||
            this.exporting ||
            (this.tab === 'schedule' ? (this.page + 1) * PAGE_SIZE >= this.totalCount : !this.cursors[this.page + 1])
        );
    }

    handlePrevious() {
        if (!this.previousDisabled) this.showPage(this.page - 1);
    }

    handleNext() {
        if (!this.nextDisabled) this.showPage(this.page + 1);
    }

    /** クラス名と一致条件の変更を一覧とCSVに反映する。 */
    handleSearch(event) {
        // チェック状態と検索文字列をそれぞれ保持
        if (event.target.type === 'checkbox') {
            // 入力中のクラス名を変えずに一致条件を切り替える
            this.exactMatch = event.target.checked;
        } else {
            // 検索欄のクリアも反映
            this.classSearch = event.target.value;
        }
        if (this.tab === 'schedule') {
            this.filterSchedules();
            return;
        }
        // 入力中の旧応答を破棄し、連続したキー入力を一度の照会にまとめる。
        clearTimeout(this.searchTimer);
        this.requestVersion++;
        this.loading = true;
        this.records = [];
        this.loadedAt = '';
        this.error = '';
        // eslint-disable-next-line @lwc/lwc/no-async-operation -- 検索入力のデバウンス
        this.searchTimer = setTimeout(() => this.showPage(0, true), 300);
    }

    /** 予約とクラスの照合後に名前を検索する。 */
    filterSchedules() {
        this.filteredSchedules = filterByClass(this.allRows, this.tab, this.classSearch, this.exactMatch);
        this.totalCount = this.filteredSchedules.length;
        this.showSchedulePage(0);
    }

    showSchedulePage(page) {
        this.page = page;
        this.records = this.filteredSchedules.slice(page * PAGE_SIZE, (page + 1) * PAGE_SIZE);
    }

    /** タブ変更時は新しい対象に対して検索する。 */
    handleTab(event) {
        // 再描画時に発生する同じタブの active イベントを除く。
        if (event.target.value === this.tab) return;
        // 選択されたタブに検索対象を変更
        this.tab = event.target.value;
        // 対象クラスが変わるため別タブの条件を引き継がない
        this.classSearch = '';
        // 新しいタブは初期の一致条件に戻す
        this.exactMatch = true;
        // 切り替え先の種別で一覧を取得
        this.refresh();
    }

    /** 更新またはタブ切替時は列定義も再取得する。 */
    refresh() {
        clearTimeout(this.searchTimer);
        this.columns = [];
        this.csvColumns = [];
        this.allRows = [];
        this.filteredSchedules = [];
        this.exporting = false;
        return this.showPage(0, true);
    }

    /** 一覧とCSVで同じ検索条件・基準日時を使用する。 */
    fetchPage(cursor, cutoff) {
        const request = { tab: this.tab, cursor, cutoff };
        if (this.tab !== 'schedule' && this.classSearch.trim()) {
            request.search = this.classSearch.trim();
            request.exactMatch = this.exactMatch;
        }
        return loadPage({ request: JSON.stringify(request) });
    }

    /** 予約以外はページ境界だけを保持して必要な行を取得する。 */
    async showPage(page, reset = false) {
        if (this.tab === 'schedule' && !reset) {
            this.showSchedulePage(page);
            return;
        }
        const version = ++this.requestVersion;
        this.error = '';
        this.loading = true;
        this.records = [];
        this.loadedAt = '';
        if (reset) {
            this.cursors = [''];
            this.cutoff = null;
        }
        try {
            const cursor = this.cursors[page];
            const result = await this.fetchPage(cursor, this.cutoff);
            if (version !== this.requestVersion) return;
            if (result.nextCursor && result.nextCursor === cursor) throw new Error();
            if (reset) {
                this.csvColumns = result.columns;
                this.columns = columnsFor(result.columns, this.tab);
                this.cutoff = result.cutoff;
                this.totalCount = result.totalCount ?? result.rows.length;
            }
            if (!reset && (!result.rows.length || (page === 0 && result.totalCount !== this.totalCount))) {
                throw new Error();
            }
            this.loadedAt = localDateTime(this.cutoff, this.zone);
            const rows = result.rows.map((row) => displayRow(this.tab, row, this.zone));
            if (this.tab === 'schedule') {
                this.allRows = rows;
                this.filterSchedules();
            } else {
                this.page = page;
                this.records = rows;
                this.cursors = [...this.cursors.slice(0, page + 1), result.nextCursor || ''];
            }
        } catch (error) {
            if (version === this.requestVersion)
                this.error = error?.body?.message || '一覧を取得できませんでした。もう一度お試しください。';
        } finally {
            if (version === this.requestVersion) this.loading = false;
        }
    }

    /** 複数ページのCSVは先頭から再取得し、全ページが揃った場合だけ保存する。 */
    async exportCsv() {
        if (this.exportDisabled) return;
        const version = this.requestVersion;
        this.exporting = true;
        try {
            const parts = [];
            if (this.tab === 'schedule' || (!this.page && !this.cursors[1])) {
                parts.push(buildCsv(this.csvColumns, this.tab === 'schedule' ? this.filteredSchedules : this.records));
            } else {
                let cursor = '';
                let count = 0;
                do {
                    // eslint-disable-next-line no-await-in-loop -- 前ページの境界で次を取得
                    const result = await this.fetchPage(cursor, this.cutoff);
                    if (version !== this.requestVersion) return;
                    if (result.nextCursor && result.nextCursor === cursor) throw new Error();
                    const rows = result.rows.map((row) => displayRow(this.tab, row, this.zone));
                    parts.push(new Blob([buildCsv(this.csvColumns, rows, !cursor)]));
                    count += rows.length;
                    cursor = result.nextCursor;
                } while (cursor);
                if (count !== this.totalCount) throw new Error();
            }
            this.saveCsv(parts);
        } catch {
            if (version === this.requestVersion)
                this.error = 'CSVを出力できませんでした。一覧を更新して再試行してください。';
        } finally {
            if (version === this.requestVersion) this.exporting = false;
        }
    }

    saveCsv(parts) {
        const blob = new Blob(parts, { type: 'application/octet-stream' });
        if (this.downloadUrl) URL.revokeObjectURL(this.downloadUrl);
        // 作成したCSVをダウンロード用URLに変換
        this.downloadUrl = URL.createObjectURL(blob);
        // ダウンロードを開始する画面内のリンクを取得
        const link = this.template.querySelector('a[data-export]');
        // 生成したCSVをダウンロード先に設定
        link.href = this.downloadUrl;
        // タブ名と取得日で保存先のファイル名を識別
        link.download = TABS.find((tab) => tab.value === this.tab).label + '_' + this.loadedAt.slice(0, 10) + '.csv';
        // 利用者のブラウザで保存を開始
        link.click();
    }
}