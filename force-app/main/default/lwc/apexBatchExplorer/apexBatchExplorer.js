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
    // 再検索用に全ページ分を保持
    allRows = [];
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
        return this.loading || Boolean(this.error) || !this.hasRows;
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
        // 絞り込み中は取得総数と該当件数を併記
        return this.classSearch.trim()
            ? `全${this.allRows.length}件中 ${this.records.length}件`
            : `${this.records.length}件`;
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
        // 再照会せず取得済みの全行に適用
        this.applyFilter();
    }

    /** 更新と検索で同じ条件を使用する。 */
    applyFilter() {
        // 両方の出力で共有する表示行を作成
        this.records = filterByClass(this.allRows, this.tab, this.classSearch, this.exactMatch);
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

    /** 基準時刻を固定して取得し、全件を一つの表に渡す。 */
    async refresh() {
        // タブや条件の変更後に古い応答が画面を上書きするのを防ぐ。
        const version = ++this.requestVersion;
        // 前のタブの明細を消去
        this.allRows = [];
        // 再取得中に古い行を出力させない
        this.records = [];
        // 新しい列定義の到着まで見出しを消去
        this.columns = [];
        // 前回の出力列も破棄
        this.csvColumns = [];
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
        // 途中ページの取得失敗も一覧全体のエラーとして処理
        try {
            // 後続ページがなくなるまで同じ基準時点で取得
            do {
                // 次ページはサーバーが返した境界から取得する。
                // eslint-disable-next-line no-await-in-loop -- 前ページの境界が次の要求に必要。
                const result = await loadPage({ request: JSON.stringify({ tab: this.tab, cursor, cutoff }) });
                // タブ切り替え前の応答を破棄
                if (version !== this.requestVersion) return;
                // 同一境界を繰り返す応答で取得を続けない。
                if (result.nextCursor && result.nextCursor === cursor) throw new Error();
                // 先頭ページの列定義を一覧全体に適用
                if (!cursor) {
                    // ジョブIDとジョブ種別を含む元の列順でCSVを出力
                    this.csvColumns = result.columns;
                    // 画面にはタブ別の表示列を設定
                    this.columns = columnsFor(result.columns, this.tab);
                }
                // 最初の応答が確定した基準時刻を引き継ぐ
                cutoff = result.cutoff;
                // 次の取得位置がなければ巡回を終了
                cursor = result.nextCursor || '';
                // 取得順を保って日時などを画面表示用に変換
                rows.push(...result.rows.map((row) => displayRow(this.tab, row, this.zone)));
            } while (cursor);
            // 全ページの取得後に一覧を更新
            this.allRows = rows;
            // 更新時は現在の検索条件を新しい一覧に適用
            this.applyFilter();
            // 基準時刻を利用者のタイムゾーンで表示
            this.loadedAt = localDateTime(cutoff, this.zone);
        } catch (error) {
            // 別条件の正常表示を古い取得失敗で消さない。
            if (version === this.requestVersion)
                this.error = error?.body?.message || '一覧を取得できませんでした。もう一度お試しください。';
        } finally {
            // 最新の要求だけが操作制限を解除
            if (version === this.requestVersion) this.loading = false;
        }
    }

    /** 検索結果の全件を CSV に保存する。 */
    exportCsv() {
        // 出力可能な一覧がない場合は終了
        if (this.exportDisabled) return;
        // LWS が許可するバイナリ形式で UTF-8 BOM 付きファイルを作成する。
        const blob = new Blob([buildCsv(this.csvColumns, this.records)], { type: 'application/octet-stream' });
        // 前回のファイル参照を解放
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
