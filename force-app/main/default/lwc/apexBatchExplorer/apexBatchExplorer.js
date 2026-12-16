import { LightningElement } from 'lwc';
import TIME_ZONE from '@salesforce/i18n/timeZone';
import loadPage from '@salesforce/apex/ApexBatchExplorerController.loadPage';
import { TABS, columnsFor, localDateTime, displayRow, buildCsv } from './apexBatchExplorerLogic';

/** Apexバッチエクスプローラーの予約、クラス定義、実行履歴。 */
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
        // 解放したCSVの参照を破棄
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
        // 選択されたタブに検索対象を変更
        this.tab = event.target.value;
        this.refresh();
    }

    /** 基準時刻を固定して取得し、全件を一つの表に渡す。 */
    async refresh() {
        // タブや条件の変更後に古い応答が画面を上書きするのを防ぐ。
        const version = ++this.requestVersion;
        // 前のタブの明細を消去
        this.records = [];
        // 新しい列定義の到着まで見出しを消去
        this.columns = [];
        // 前回の取得エラーを解除
        this.error = '';
        // 新しい基準日時が届くまで取得時刻を消去
        this.loadedAt = '';
        // 一覧取得中の操作を制限
        this.loading = true;
        // 全ページの明細を取得順に格納
        const rows = [];
        // 最初のページから取得
        let cursor = '';
        // 初回の応答で検索基準時刻を確定
        let cutoff = null;
        try {
            do {
                // 次ページはサーバーが返した境界から取得する。
                // eslint-disable-next-line no-await-in-loop -- 前ページの境界が次の要求に必要。
                const result = await loadPage({ request: JSON.stringify({ tab: this.tab, cursor, cutoff }) });
                // タブ切り替え前の応答を破棄
                if (version !== this.requestVersion) return;
                // 同一境界を繰り返す応答で取得を続けない。
                if (result.nextCursor && result.nextCursor === cursor) throw new Error();
                // 先頭ページの列定義を一覧全体に適用
                if (!cursor) this.columns = columnsFor(result.columns);
                cutoff = result.cutoff;
                cursor = result.nextCursor || '';
                rows.push(...result.rows.map(row => displayRow(this.tab, row, this.zone)));
            } while (cursor);
            // 全ページの取得後に一覧を更新
            this.records = rows;
            // 基準時刻を利用者のタイムゾーンで表示
            this.loadedAt = localDateTime(cutoff, this.zone);
        } catch (error) {
            // 別条件の正常表示を古い取得失敗で消さない。
            if (version === this.requestVersion) this.error = error?.body?.message || '一覧を取得できませんでした。もう一度お試しください。';
        } finally {
            // 最新の要求だけが操作制限を解除
            if (version === this.requestVersion) this.loading = false;
        }
    }

    /** 選択中の一覧の全件を CSV に保存する。 */
    exportCsv() {
        // 出力可能な一覧がない場合は終了
        if (this.exportDisabled) return;
        // LWS が許可するバイナリ形式で UTF-8 BOM 付きファイルを作成する。
        const blob = new Blob([buildCsv(this.columns, this.records)], {type: 'application/octet-stream'});
        // 前回のファイル参照を解放
        if (this.downloadUrl) URL.revokeObjectURL(this.downloadUrl);
        // 作成したCSVをダウンロード用URLに変換
        this.downloadUrl = URL.createObjectURL(blob);
        // ダウンロードを開始する画面内のリンクを取得
        const link = this.template.querySelector('a[data-export]');
        link.href = this.downloadUrl;
        link.download = TABS.find(tab => tab.value === this.tab).label + '_' + this.loadedAt.slice(0, 10) + '.csv';
        link.click();
    }
}