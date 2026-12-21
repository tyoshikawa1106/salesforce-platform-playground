import { DatatablePreferences, getApexMessage, ScreenInputError, multipleErrorLines } from 'c/salesforceApiUtils';
import { LightningElement } from 'lwc';
import CsvExportModal from 'c/csvExportModal';
import TIME_ZONE from '@salesforce/i18n/timeZone';
import getColumnLabels from '@salesforce/apex/SetupAuditTrailExplorerController.getColumnLabels';
import countMatches from '@salesforce/apex/SetupAuditTrailExplorerController.countMatches';
import startSearch from '@salesforce/apex/SetupAuditTrailExplorerController.startSearch';
import loadFilterOptions from '@salesforce/apex/SetupAuditTrailExplorerController.loadOptionsAt';
import exportAllHistory from '@salesforce/apex/SetupAuditTrailExplorerController.exportAllHistory';
import load from '@salesforce/apex/SetupAuditTrailExplorerController.load';
import {
    auditExportSignal,
    historyColumnDefinitions,
    PAGE_SIZE,
    LOOKUP_WINDOW,
    matchingLookupValues,
    FILTER_OPTION_FIELDS,
    buildDateOptions,
    buildFilterFields,
    collectFilterOptions,
    currentMonth,
    appliedFilterLabels,
    auditCsvFileName,
    historyRow,
    filterOptionGroups,
    formatCsvPage,
    mergeChartPage,
    offsetMonth,
    pageCursor,
    matchPageBoundary,
    remainingMatchRecords,
    sameRecordIds,
    sortFilterOptions
} from './setupAuditTrailExplorerLogic';

// 取得済みの明細をスクロールに合わせて表へ追加する単位。
const RENDER_BATCH_SIZE = 50;
// 見出しの件数に桁区切りを付ける。
const COUNT_FORMAT = new Intl.NumberFormat('ja-JP');

/**
 * 設定変更履歴エクスプローラー
 */
export default class SetupAuditTrailExplorer extends DatatablePreferences(LightningElement) {
    /**
     * 参照権限エラーの一覧
     */
    get accessErrorLines() {
        // 権限エラーを理由別に分割
        return multipleErrorLines(this.accessError);
    }

    /**
     * CSV 出力エラーの一覧
     */
    get downloadErrorLines() {
        // 出力エラーを理由別に分割
        return multipleErrorLines(this.downloadError);
    }

    /**
     * 履歴取得エラーの一覧
     */
    get errorLines() {
        // 一覧エラーを理由別に分割
        return multipleErrorLines(this.error);
    }

    /**
     * 履歴タブのエラー
     */
    get visibleListError() {
        // 履歴タブを表示している場合だけ取得エラーを返す
        return this.tab === 'list' && this.error;
    }

    /**
     * 分析結果の表示エラー
     */
    get visibleAnalysisError() {
        // 分析タブのエラーだけを表示
        return this.tab === 'chart' && this.analysisError;
    }

    /**
     * 分析エラーの表示行
     */
    get analysisErrorLines() {
        // 分析エラーを理由別に分割
        return multipleErrorLines(this.analysisError);
    }

    // 履歴一覧の列構成を表に渡す。
    columns;
    // 同じ項目定義からCSV用の7列の見出しを保持
    exportHeader;
    // 一覧とCSVが同時に開かれた場合も項目定義の取得を共有
    columnsRequest;

    /**
     * 履歴一覧の表示列の取得
     */
    loadColumns() {
        // 列定義の初回取得だけを開始
        if (!this.columnsRequest) {
            // 成功した列定義をページ移動や後続の出力でも使う。
            this.columnsRequest = this.observeAccess(getColumnLabels())
                .then((labels) => {
                    // 組織の見出しから一覧列とCSVヘッダーを生成
                    const { columns, csvHeader } = historyColumnDefinitions(labels);
                    // 一覧に表示列を適用
                    this.columns = columns;
                    // 出力用の見出しを保持
                    this.exportHeader = csvHeader;
                })
                .catch((error) => {
                    // 次の一覧取得またはCSV出力で項目定義を再取得できるようにする。
                    this.columnsRequest = undefined;
                    // 列の取得失敗を画面に通知
                    throw error;
                });
        }
        // 進行中の列取得を共有
        return this.columnsRequest;
    }
    // 分析の基準時刻を履歴と同じタイムゾーンで表示
    timeZone = TIME_ZONE;
    // 初期表示をユーザーの現在月に合わせる。
    month = currentMonth();
    // 入力中の実行ユーザー条件を保持
    userId = null;
    // 入力中の操作種別を保持
    action = null;
    // 入力中の名前空間条件を保持
    namespacePrefix = null;
    // 入力中の代理ユーザー条件を保持
    delegateUser = null;
    // 画面の表示値で照合する条件と、その確定済み検索に属する結果を保持
    section = null;
    // 直近の5ページは表示用の行を再利用する。ページ境界は別に保持する。
    pageCache = new Map();
    // 同じ時点の履歴、検索候補、分析で基準時刻を共有
    historyContext = {};
    // 取得済みの月に戻ったとき、同じ基準時刻の分析を再表示
    monthlyAnalyses = new Map();
    // 表示月の完了済み分析と、進行中の要求を区別
    analysis;
    // 分析結果と取得時点を対応付ける条件
    analysisContext;
    // 分析の重複要求を防止
    analysisLoading = false;
    // 分析だけが失敗した場合の案内
    analysisError = '';
    // 現在の分析で集計が終わった履歴件数だけを表示
    analysisRows = 0;

    /**
     * 分析の進行状況の表示
     */
    get analysisProgressLabel() {
        // 件数照会の完了を待たずにページごとの実績を伝える。
        return '分析中（' + COUNT_FORMAT.format(this.analysisRows) + '件集計済み）';
    }
    // 一致がちょうど1ページ分の場合は、先に表示して次の一致を探す。
    probeCursor;
    // 同じ履歴検索のページ移動で直近の照合結果を再利用
    matchBatch;
    // 取得前と候補なしを区別
    filterOptions = null;
    // ログイン名による候補検索を可能にする。
    userOptions = {};
    // ユーザー候補の表示名を保持
    userNames = {};
    // 月内の代理ユーザーのログイン名を氏名に対応付ける。
    delegateNames = {};
    // 検索ボタンで確定した条件を履歴一覧に適用
    appliedFilters = {};
    // 開いている候補欄を識別
    lookupField = '';
    // 候補の絞り込みに使う入力を保持
    lookupTerm = '';
    // キーボードでの候補未選択を表す。
    lookupIndex = -1;
    // 一致値は入力と月別候補が変わるまでキーボード操作とスクロールで共有
    lookupMatches = [];
    // 表示する候補を先頭から開始
    lookupStart = 0;
    // 実測するまで候補行の高さを未確定に維持
    lookupRowHeight = 0;
    // キー操作後に選択行を表示範囲へ移動する予約
    revealLookupOption = false;
    // 候補取得の世代を識別
    optionsRequest = 0;
    // 候補を取得できなかった状態を表示に使う。
    optionsError = false;
    // 読み込み中の候補の重複取得を防ぐ。
    optionsLoading = false;
    // 対象月内の任意の日を指定できるようにする。
    day = null;
    // 初期表示に明細タブを使う。
    tab = 'list';
    // 表示中の明細ページを保持
    records = [];
    // 表の末尾へ到達するまでは現在のページの先頭だけを描画する。
    visibleRecords = [];
    // 先頭ページは境界を指定せず取得
    pageStarts = [{}];
    // 条件に一致する件数の未取得状態を表す。
    matchCount = null;
    // 条件変更前の件数応答を識別
    matchRequest = 0;
    // 同じ件数の同時取得を防ぐ。
    matchLoading = false;
    // 明細を維持したまま件数だけを再取得できるようにする。
    matchCountError = false;
    // 一覧のページ番号を先頭から始める。
    page = 1;
    // 明細取得前と取得済みの空一覧を区別
    listReady = false;
    // 履歴の読み込み表示を管理する。
    loading = false;
    // 履歴取得時のエラー
    error = '';
    // 履歴の最新の要求を識別
    request = 0;
    // 画面離脱時に開いている確認画面と取得中の要求を一緒に終了
    exportSignal;
    // 確認画面を開けない場合や保存を開始できない場合は呼び出し元に表示
    downloadError;
    // 解放待ちのダウンロード URL
    downloadUrl;
    // 対象月の総件数が未確定の状態を区別
    monthTotal = null;
    // 月別件数の取得中に状態を表示
    monthTotalLoading = false;
    // 月別件数の失敗を一覧の失敗と区別
    monthTotalError = false;
    // 月の切り替え前の件数応答を識別
    countRequest = 0;

    // 接続をまたいだ権限確認の応答を識別する番号
    accessVersion = 0;
    // 確認が済むまで履歴へのアクセスを保留
    accessGranted = false;
    // 参照権限の取得失敗を履歴の失敗と分離
    accessError = '';

    /**
     * 履歴画面の初期化
     */
    async connectedCallback() {
        // 画面サイズ変更に一覧の高さを追従させる。
        window.addEventListener('resize', this.fitTableViewport);
        // 接続時にだけ確認し、許可された検索基準時刻を一覧と件数にも使う。
        const version = ++this.accessVersion;
        // 前回の権限エラーを解除
        this.accessError = '';
        // 初期の権限確認と基準時刻の取得失敗を処理
        try {
            // 権限確認時の検索基準時刻を取得
            const cutoff = await startSearch();
            // 古い権限確認の応答を除外
            if (version !== this.accessVersion)
                // 古いアクセス判定で実行可否を上書きしない
                return;
            // 一覧と集計で同じ基準時刻を共有
            this.historyContext = { cutoffRequest: Promise.resolve(cutoff) };
            // 権限確認後に履歴取得を許可
            this.accessGranted = true;
        } catch (error) {
            // 現在の確認結果だけを採用
            if (version === this.accessVersion) {
                // 権限を取得できない理由を通知
                this.accessError = getApexMessage(error, '利用権限を確認できませんでした。もう一度お試しください。');
            }
            // 確認失敗時は履歴取得を中止
            return;
        }
        // 権限確認時の基準時刻を維持して履歴を表示
        this.refresh({ keepCutoff: true });
    }

    /**
     * 操作中の参照権限確認
     */
    async observeAccess(request) {
        // 操作開始時の権限確認の世代を記録
        const version = this.accessVersion;
        // 権限変更時に進行中の要求を無効化できるよう監視
        try {
            // 権限の変化を監視しながら結果を取得
            return await request;
        } catch (error) {
            // 応答から公開可能な失敗理由を取得
            const message = getApexMessage(error, '');
            // 現在の画面で権限の失効を判定
            if (version === this.accessVersion && message.startsWith('利用権限の確認：')) {
                // 利用できなくなった接続の表示情報を破棄
                this.endSession();
                // アクセスを再確認する理由を通知
                this.accessError = message;
            }
            // 取得失敗を要求元へ伝達
            throw error;
        }
    }

    /**
     * 画面離脱時の後始末
     */
    disconnectedCallback() {
        // 表示を終えた画面のサイズ監視を解除
        window.removeEventListener('resize', this.fitTableViewport);
        // 切断前の表示内容と要求を破棄
        this.endSession();
    }

    /**
     * 参照セッションの終了
     */
    endSession() {
        // 以前のアクセス判定を失効させる
        this.accessVersion += 1;
        // 再確認まで履歴の参照を停止
        this.accessGranted = false;
        // 古い権限エラーを解除
        this.accessError = '';
        // 離脱前の検索基準時刻を破棄
        this.historyContext = {};
        // 再接続後に前の月次分析や遅れて届いた応答を反映しない。
        this.analysisContext = undefined;
        // 以前の分析結果を破棄
        this.analysis = undefined;
        // 集計中の表示を解除
        this.analysisLoading = false;
        // 前回の分析エラーを消去
        this.analysisError = '';
        // 接続をまたいで過去の分析を表示しないよう破棄
        this.monthlyAnalyses.clear();
        // 離脱前の履歴応答を無効にする。
        this.request += 1;
        // 離脱前の月別件数を無効にする。
        this.countRequest += 1;
        // 月別件数の再取得を可能にする。
        this.monthTotalLoading = false;
        // 再接続時にフォーカスのない候補欄や古い入力文字を復元しない。
        this.lookupToFocus = null;
        // 候補を閉じて入力欄の選択状態を解除
        this.closeLookup();
        // 離脱前の候補取得を無効にする。
        this.optionsRequest += 1;
        // 候補の再取得を可能にする。
        this.optionsLoading = false;
        // 離脱前の絞り込み件数を無効にする。
        this.matchRequest += 1;
        // 絞り込み件数の再取得を可能にする。
        this.matchLoading = false;
        // 開いている標準モーダルを閉じ、遅れて完了したCSVを破棄
        this.exportSignal?.cancel();
        // 再接続後は新しい出力を開始できるようにする。
        this.exportSignal = undefined;
        // 表示中に作成したダウンロードURLを解放
        this.releaseDownload();
    }

    /**
     * ダウンロード URL の解放
     */
    releaseDownload() {
        // ダウンロードURLが発行された場合だけ解放
        if (this.downloadUrl) {
            // 対応するBlobをブラウザーが解放できるようにする。
            URL.revokeObjectURL(this.downloadUrl);
            // 解放済みのURLを再利用しないようにする。
            this.downloadUrl = undefined;
        }
    }

    /**
     * 表示対象月
     */
    get monthDate() {
        // 月の初日を日付形式で返す。
        return this.month + '-01';
    }

    /**
     * 検索条件の指定有無
     */
    get hasFilters() {
        // 未指定の条件を除いて検索条件の有無を調べる。
        return Object.values(this.appliedFilters).some(Boolean);
    }

    /**
     * 検索結果の件数
     */
    get resultCount() {
        // 検索中は一致件数、月全体なら月別件数を使う。
        return this.hasFilters ? this.matchCount : this.monthTotal;
    }

    /**
     * 総ページ数
     */
    get totalPages() {
        // 件数が確定した場合だけ端数を含むページ数を返す。
        return this.resultCount === null ? null : Math.ceil(this.resultCount / PAGE_SIZE);
    }

    /**
     * 検索結果のページ表示
     */
    get pageSummary() {
        // 読み込んだ最終ページは、別の時点で取得した月別件数より優先する。
        if (this.listReady && this.records.length && !this.probeCursor && !this.hasNextPage) {
            // 最終ページの位置から総ページ数を確定
            return this.page + ' / ' + this.page + 'ページ';
        }
        // カーソルで到達できる範囲より小さい総ページ数は表示しない。
        const minimumPages = this.page + (this.hasNextPage ? 1 : 0);
        // 件数が未確定または明細と矛盾する間は現在位置のみ表示
        return this.totalPages >= minimumPages ? this.page + ' / ' + this.totalPages + 'ページ' : this.page + 'ページ';
    }

    /**
     * 現在ページの表示行更新
     */
    setPageRecords(records) {
        // 取得ページの全履歴を保持
        this.records = records;
        // 先頭の表示範囲だけを描画対象に設定
        this.visibleRecords = records.length > RENDER_BATCH_SIZE ? records.slice(0, RENDER_BATCH_SIZE) : records;
    }

    /**
     * 未表示行の有無
     */
    get hasMoreRows() {
        // 未描画の履歴が残っているか判定
        return this.visibleRecords.length < this.records.length;
    }

    /**
     * 現在ページの追加表示
     */
    showMoreRows() {
        // 端数のページでも取得済み件数を上限にする。
        const limit = this.visibleRecords.length + RENDER_BATCH_SIZE;
        // 追加表示分を含む範囲まで描画
        this.visibleRecords = limit < this.records.length ? this.records.slice(0, limit) : this.records;
    }

    /**
     * ページ先頭の行番号
     */
    get rowNumberOffset() {
        // 現在ページより前にある行数を求める。
        return (this.page - 1) * PAGE_SIZE;
    }

    /**
     * 次ページの有無
     */
    get hasNextPage() {
        // 取得済みの境界が次ページにあるか確認
        return this.canOpenPage(this.page + 1);
    }

    /**
     * 次ページの確認状態
     */
    get probingNextPage() {
        // 続きの有無を追加確認できる状態を判定
        return this.listReady && Boolean(this.probeCursor) && !this.error;
    }

    /**
     * 前ページの有無
     */
    get hasPreviousPage() {
        // 先頭より前への移動を防ぐ。
        return this.canOpenPage(this.page - 1);
    }

    /**
     * ページ移動の可否
     */
    canOpenPage(page) {
        // 取得済みのページ境界内に移動先を限定する。
        return page >= 1 && page <= this.pageStarts.length;
    }

    /**
     * 選択中のタブで取得が完了した場合の0件案内
     */
    get emptyMessage() {
        // 権限や取得エラーによる表示制限を確認
        if (
            !this.accessGranted ||
            this.accessError ||
            this.downloadError ||
            this.visibleListError ||
            this.visibleAnalysisError
        )
            // 初期化中や失敗時は空の案内を保留
            return '';
        // 分析タブの表示内容を選択
        if (this.tab === 'chart')
            // 月内に分析対象がなければ月変更を案内
            return !this.analysisLoading && this.analysis && !this.showChart
                ? 'この月の設定変更履歴はありません。対象月を変更してください。'
                : '';
        // 正常取得後の空結果だけを案内
        return !this.loading && this.listReady && !this.records.length
            ? '条件に一致する設定変更履歴はありません。対象月または検索条件を変更してください。'
            : '';
    }

    /**
     * 履歴一覧の表示判定
     */
    get showRecords() {
        // 明細の表示準備が整ったか確認
        return this.listReady && this.records.length > 0;
    }

    /**
     * 分析グラフの表示判定
     */
    get showChart() {
        // 集計区分の有無を確認
        return this.analysis && this.analysis.buckets.length > 0;
    }

    /**
     * 対象月の見出し
     */
    get monthHeading() {
        // 月選択値から年と月を取り出す。
        const [year, month] = this.month.split('-');
        // 月を日本語表記に整える。
        const heading = year + '年' + Number(month) + '月';
        // 確定した件数だけを見出しに添える。
        const total = this.tab === 'chart' && this.analysis ? this.analysis.count : this.monthTotal;
        // タブの基準時刻で確定した件数を表示
        return total === null ? heading : heading + '（' + COUNT_FORMAT.format(total) + '件）';
    }

    /**
     * 月間件数の表示条件
     */
    get showMonthCountStatus() {
        // 一覧選択中と分析準備前を区別
        return this.tab === 'list' || !this.analysis;
    }

    /**
     * 前月への移動可否
     */
    get previousMonthDisabled() {
        // 現在月から六か月前まで移動を許可
        return this.month <= offsetMonth(currentMonth(), -6);
    }

    /**
     * 翌月への移動可否
     */
    get nextMonthDisabled() {
        // 現在月より先への移動を無効にする。
        return this.month >= currentMonth();
    }

    /**
     * 対象月の移動
     */
    moveMonth(event) {
        // 操作されたボタンから移動方向を読み取る。
        const offset = Number(event.currentTarget.dataset.step);
        // 保持期間を探すための月選択範囲に収める。
        if ((offset === -1 && !this.previousMonthDisabled) || (offset === 1 && !this.nextMonthDisabled)) {
            // 移動先を起点に画面を更新
            this.setMonth(offsetMonth(this.month, offset));
        }
    }

    /**
     * 対象月の切り替え
     */
    setMonth(month) {
        // すでに表示中の月かを確認
        if (month === this.month) {
            // 同じ月の再取得を避ける。
            return;
        }
        // 新しい月を以後の検索に使う。
        this.month = month;
        // 前の月の未完了応答を破棄し、訪問済みの月は確定済みの分析を使う。
        this.analysisContext = undefined;
        // 再利用時の読込表示を解除
        this.analysisLoading = false;
        // 前回の分析エラーを消去
        this.analysisError = '';
        // 対象月に対応する集計結果を再利用
        this.analysis = this.monthlyAnalyses.get(month);
        // 編集中の旧条件を取り除く。
        this.resetFilterValues();
        // 検索済み条件を月の切り替えで解除
        this.appliedFilters = {};
        // 新しい月には以前の氏名を引き継がない。
        this.userNames = {};
        // 代理ユーザーの表示名も新しい月から取得
        this.delegateNames = {};
        // 新しい月の先頭から履歴を表示
        this.refresh();
    }

    /**
     * 検索の基準時刻
     */
    getCutoff(context = this.historyContext) {
        // 基準時刻が未取得か確認
        if (!context.cutoffRequest) {
            // 権限を確認しながら基準時刻を照会
            const pending = this.observeAccess(startSearch()).catch((error) => {
                // 失敗した要求だけを再取得可能に変更
                if (context.cutoffRequest === pending) {
                    // 完了済みの時刻照会を待機対象から解除
                    context.cutoffRequest = undefined;
                }
                // 基準時刻の取得失敗を要求元に伝達
                throw error;
            });
            // 同時に開始した取得で基準時刻を共有
            context.cutoffRequest = pending;
        }
        // 同じ検索の基準時刻を共有
        return context.cutoffRequest;
    }

    // 月別・絞り込みの件数照会を、検索結果CSVの確認画面でも共有
    pendingCounts;

    // 同じ検索条件の件数照会をまとめる処理
    fetchCount = (criteria) => {
        // 月、適用済み条件、検索基準時刻が一致する要求だけをまとめる。
        const criteriaJson = JSON.stringify(criteria);
        // 再検索後に旧照会が完了しても、新しい検索の要求には触れない。
        const pendingCounts = this.pendingCounts;
        // 同条件の件数照会を一本化
        if (!pendingCounts.has(criteriaJson)) {
            // 成功・失敗とも完了後に外し、後続の再取得を妨げない。
            const pending = this.observeAccess(countMatches({ criteriaJson })).finally(() =>
                pendingCounts.delete(criteriaJson)
            );
            // 条件ごとに進行中の件数要求を保持
            pendingCounts.set(criteriaJson, pending);
        }
        // 該当条件の件数取得結果を共有
        return pendingCounts.get(criteriaJson);
    };

    /**
     * 対象月の履歴件数取得
     */
    async readMonthTotal() {
        // 今回の月別件数要求を識別
        const request = ++this.countRequest;
        // 件数が確定するまで取得中とする。
        this.monthTotalLoading = true;
        // 前の月の件数が表示されないようにする。
        this.monthTotal = null;
        // 前回の件数取得エラーを取り下げる。
        this.monthTotalError = false;
        // 月全体の件数に限って失敗を処理
        try {
            // 表示月の全件数を問い合わせる。
            const monthStart = this.monthDate;
            // 月間件数の照会基準を取得
            const cutoff = await this.getCutoff();
            // 月の切り替えによる要求の失効を確認
            if (request !== this.countRequest) {
                // 古い月の件数照会を中止
                return;
            }
            // 対象月の全件数を照会
            const total = await this.fetchCount({ monthStart, cutoff });
            // 表示月が変わっていない場合に採用する。
            if (request === this.countRequest) {
                // 見出しに取得済み件数を渡す。
                this.monthTotal = total;
            }
        } catch {
            // 旧月の失敗で新しい月をエラーにしない。
            if (request === this.countRequest) {
                // 件数取得の失敗を表示
                this.monthTotalError = true;
            }
        } finally {
            // 現在の要求だけが取得中表示を終了できるようにする。
            if (request === this.countRequest) {
                // 月別件数の取得中表示を外す。
                this.monthTotalLoading = false;
            }
        }
    }

    /**
     * 絞り込み候補の取得
     */
    async readFilterOptions() {
        // 同時取得と取得済み候補の再読み込みを避ける。
        if (this.optionsLoading || this.filterOptions) {
            // 利用できる候補または取得中の要求を使う。
            return;
        }
        // 今回の候補要求を識別
        const request = ++this.optionsRequest;
        // 前回の候補エラーを取り下げる。
        this.optionsError = false;
        // 候補の重複読み込みを防ぐ。
        this.optionsLoading = true;
        // 項目別に重複のない候補を集める。
        const groups = filterOptionGroups();
        // ユーザーIDとログイン名の対応を集める。
        const users = {};
        // ユーザーIDと表示名の対応を集める。
        const names = {};
        // 代理ユーザーの表示名を格納
        const delegateNames = {};
        // 全ページで同じ月を使う。
        const monthStart = this.monthDate;
        // 最初の候補ページから始める。
        let cursor = {};
        // 候補取得の失敗時に不完全な候補を採用しない
        try {
            // 候補と明細の基準時刻を統一
            const cutoff = await this.getCutoff();
            // 候補の再取得による要求の失効を確認
            if (request !== this.optionsRequest) {
                // 古い候補照会を中止
                return;
            }
            // 候補の続きがある間は順番に読み込む。
            do {
                // 次の候補ページには直前のカーソルが必要。
                // eslint-disable-next-line no-await-in-loop
                const result = await this.readPageWithRetry(
                    loadFilterOptions,
                    { criteriaJson: JSON.stringify({ monthStart, cutoff, ...cursor }) },
                    () => request === this.optionsRequest
                );
                // 月切り替えや離脱後の応答を識別
                if (request !== this.optionsRequest) {
                    // 無効になった候補の反映を止める。
                    return;
                }
                // 項目別に候補をまとめる。
                for (const field of FILTER_OPTION_FIELDS) {
                    // このページが返した各値を取り込む。
                    for (const value of result.options[field] ?? []) {
                        // 複数ページに現れる候補を一つにまとめる。
                        groups[field].add(value);
                    }
                }
                // ログイン名をページ間で統合する。
                Object.assign(users, result.userOptions);
                // 表示名をページ間で統合する。
                Object.assign(names, result.userNames);
                // 代理ユーザー名をページ間で統合
                Object.assign(delegateNames, result.delegateNames);
                // 次ページの開始境界を引き継ぐ。
                cursor = pageCursor(result);
            } while (cursor.nextId);
            // 全ページの作成者を検索候補に反映
            this.setUserLookup(users, names);
            // 照合用の代理ユーザー名を反映
            this.delegateNames = delegateNames;
            // 並べ替えた候補をまとめて公開する。
            this.filterOptions = sortFilterOptions(groups);
            // 現在の入力条件で候補一覧を再構成
            this.updateLookupMatches();
        } catch {
            // 現在の候補要求の失敗だけを反映
            if (request === this.optionsRequest) {
                // 候補取得の再試行が必要な状態を示す。
                this.optionsError = true;
            }
        } finally {
            // 新たな要求の取得中表示を保護する。
            if (request === this.optionsRequest) {
                // 候補取得の待機状態を終了
                this.optionsLoading = false;
            }
        }
    }

    /**
     * 選択された日付
     */
    get selectedDay() {
        // 未指定時は「すべて」に対応する値を返す。
        return this.day || '';
    }

    /**
     * 日付の選択候補
     */
    get dateOptions() {
        // 月境界を日付候補と共通の基準にする。
        return buildDateOptions(this.monthDate);
    }

    /**
     * ユーザー ID とログイン名の対応付け
     */
    setUserLookup(logins, names) {
        // ログイン名から候補一覧を初期化
        const options = { ...logins };
        // 取得した名前に対応するユーザーを確認
        for (const id of Object.keys(names)) {
            // 候補表示名がなければIDで識別可能にする
            options[id] ??= id;
        }
        // 確定したユーザー候補を反映
        this.userOptions = options;
        // 検索済みのユーザーが候補から外れても、選択欄には元の氏名を表示
        this.userNames = { ...this.userNames, ...logins, ...names };
    }

    /**
     * ルックアップ候補の参照元
     */
    get lookupSources() {
        // 候補の検索用に識別子と名称をまとめる
        return {
            userOptions: this.userOptions,
            userNames: this.userNames,
            delegateNames: this.delegateNames,
            filterOptions: this.filterOptions
        };
    }

    /**
     * 検索候補の絞り込み
     */
    updateLookupMatches() {
        // 入力語と項目に一致する候補を抽出
        this.lookupMatches = matchingLookupValues(this.lookupField, this.lookupTerm, this.lookupSources);
        // 候補の選択位置を解除
        this.lookupIndex = -1;
        // 先頭候補から表示
        this.lookupStart = 0;
        // 表示中の候補一覧を取得
        const list = this.template.querySelector('ul[role="listbox"]');
        // 描画済みの候補だけ位置を調整
        if (list) {
            // 絞り込み直後の候補を先頭から表示
            list.scrollTop = 0;
        }
    }

    /**
     * 検索条件の入力欄
     */
    get filterFields() {
        // 入力中の条件を、確定済みの検索条件とは独立して表示
        return buildFilterFields({
            sources: this.lookupSources,
            matches: this.lookupMatches,
            start: this.lookupStart,
            rowHeight: this.lookupRowHeight,
            selectedValues: {
                userId: this.userId,
                namespacePrefix: this.namespacePrefix,
                action: this.action,
                section: this.section,
                delegateUser: this.delegateUser
            },
            lookupField: this.lookupField,
            lookupTerm: this.lookupTerm,
            lookupIndex: this.lookupIndex
        });
    }

    /**
     * 候補リストの展開
     */
    openLookup(event) {
        // 入力欄から対象項目を識別
        const field = event.currentTarget.dataset.field;
        // 選択済みの条件か確認
        if (this[field]) {
            // 確定済みの値を保持
            return;
        }
        // 別の検索欄へ移ったかを判定
        if (field !== this.lookupField) {
            // 対象の項目だけを展開
            this.lookupField = field;
            // 前の欄の検索文字を引き継がないようにする。
            this.lookupTerm = '';
            // 項目ごとに違う候補行の高さを再計測する。
            this.lookupRowHeight = 0;
            // 現在の入力条件で候補一覧を再構成
            this.updateLookupMatches();
        }
        // 失敗状態では暗黙の再取得を避ける。
        if (!this.optionsError) {
            // 初めて必要になった候補を読み込む。
            this.readFilterOptions();
        }
    }

    /**
     * 検索語による候補の絞り込み
     */
    searchFilterOptions(event) {
        // 対象欄の候補を開く。
        this.openLookup(event);
        // 現在の入力を検索条件に使う。
        this.lookupTerm = event.target.value;
        // 現在の入力条件で候補一覧を再構成
        this.updateLookupMatches();
    }

    /**
     * 候補リストの非表示
     */
    closeLookup() {
        // 開いている欄の指定を外す。
        this.lookupField = '';
        // 以前の一致候補を破棄
        this.lookupMatches = [];
        // 候補への自動移動を解除
        this.revealLookupOption = false;
        // 一時的な候補検索文字を取り除く。
        this.lookupTerm = '';
        // キーボードの選択位置を解除
        this.lookupIndex = -1;
    }

    /**
     * フォーカス移動時の候補リストの終了
     */
    leaveLookup(event) {
        // 入力欄の外に移動したかを確認
        if (!event.currentTarget.contains(event.relatedTarget)) {
            // 候補を閉じて入力欄の選択状態を解除
            this.closeLookup();
        }
    }

    /**
     * 検索候補の再取得
     */
    retryLookupOptions(event) {
        // 解除後に戻る検索欄を記録
        this.lookupToFocus = event.currentTarget.dataset.field;
        // 未取得の検索候補を問い合わせる
        this.readFilterOptions();
    }

    /**
     * 検索欄のフォーカス維持
     */
    keepLookupFocus(event) {
        // 候補のクリック前にフォーカスが外れるのを防ぐ。
        if (event.target.closest('[role="option"]')) {
            // 候補の確定前にフォーカスが外れるのを防止
            event.preventDefault();
        }
    }

    /**
     * 候補リストのキー操作
     */
    handleLookupKey(event) {
        // IMEの変換確定を候補選択に使わない。
        if (event.isComposing) {
            // 文字入力が完了するまで操作を保留する。
            return;
        }
        // 現在の欄に選択値があるか確認
        if (this[event.currentTarget.dataset.field]) {
            // 削除キーによる条件の解除を判定
            if (event.key === 'Delete' || event.key === 'Backspace') {
                // 入力内容の削除と選択解除の重複を防止
                event.preventDefault();
                // キーボード操作で現在の絞り込みを解除
                this.clearLookupSelection(event);
            }
            // 選択済みの欄では候補移動を省略
            return;
        }
        // 開いている候補をEscで閉じる。
        if (event.key === 'Escape' && this.lookupField) {
            // ブラウザー既定のEsc処理を抑える。
            event.preventDefault();
            // 入力中の候補検索を終了
            this.closeLookup();
            // 矢印の方向に候補を移動
        } else if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
            // 矢印キーによるページスクロールを抑える。
            event.preventDefault();
            // 移動対象の候補を表示
            this.openLookup(event);
            // 展開中の欄の候補を取得
            const count = this.lookupMatches.length;
            // 移動可能な候補があるかを確認
            if (!count) {
                // 空の一覧で選択位置を作らないようにする。
                return;
            }
            // 押された方向を候補位置の増減に変換
            const step = event.key === 'ArrowDown' ? 1 : -1;
            // 未選択時の上移動は末尾から始める。
            const index = this.lookupIndex < 0 && step < 0 ? count - 1 : this.lookupIndex + step;
            // 移動先を候補一覧の範囲に収める。
            this.lookupIndex = Math.max(0, Math.min(index, count - 1));
            // 末尾へ直接移動しても対象の行だけをDOMに用意する。
            if (this.lookupIndex < this.lookupStart || this.lookupIndex >= this.lookupStart + LOOKUP_WINDOW) {
                // キー選択位置に合わせて描画開始行を調整
                this.lookupStart = Math.min(Math.max(0, count - LOOKUP_WINDOW), this.lookupIndex);
            }
            // 描画後の選択位置への移動を予約
            this.revealLookupOption = true;
            // 選択位置がある場合だけEnterで確定
        } else if (event.key === 'Enter' && this.lookupField && this.lookupIndex >= 0) {
            // 候補確定にEnterを使う。
            event.preventDefault();
            // キーで選択している候補を取得
            const value = this.lookupMatches[this.lookupIndex];
            // 現在の候補だけを確定
            if (value !== undefined) {
                // 選択値を対応する絞り込み欄へ反映
                this.applyFilter(this.lookupField, value);
            }
        }
    }

    /**
     * 候補の表示範囲の更新
     */
    scrollLookup(event) {
        // スクロール中の一覧を取得
        const list = event.currentTarget;
        // 記録済みの行高か実測値を使用
        const height = this.lookupRowHeight || list.querySelector('[role="option"]')?.getBoundingClientRect().height;
        // 行の高さを取得できたか確認
        if (height) {
            // 描画位置の計算用に行高を保持
            this.lookupRowHeight = height;
            // 表示範囲を候補数の範囲内に制限
            this.lookupStart = Math.min(
                Math.max(0, this.lookupMatches.length - LOOKUP_WINDOW),
                Math.max(0, Math.floor(list.scrollTop / height) - 3)
            );
            // 描画範囲から外れた選択を判定
            if (this.lookupIndex < this.lookupStart || this.lookupIndex >= this.lookupStart + LOOKUP_WINDOW) {
                // 見えなくなった候補の選択を解除
                this.lookupIndex = -1;
            }
        }
    }

    /**
     * 描画後の候補位置調整
     */
    renderedCallback() {
        // 本文の表示位置に高さを合わせる。
        this.fitTableViewport();
        // 選択の解除後は同じ入力欄で続けて候補を選べるようにする。
        if (this.lookupToFocus) {
            // 操作した検索欄を再描画後に取得
            const input = this.template.querySelector(`[role="combobox"][data-field="${this.lookupToFocus}"]`);
            // フォーカス移動の予約を解除
            this.lookupToFocus = null;
            // 再描画後の検索入力欄にフォーカスを復元
            input?.focus();
        }
        // キーボードで候補を移動した場合に位置を調整
        if (this.lookupField) {
            // SLDSの実測行高で非表示部分の余白を確保
            const height = this.template
                .querySelector('ul[role="listbox"] [role="option"]')
                ?.getBoundingClientRect().height;
            // 表示変更後の行高を比較
            if (height && height !== this.lookupRowHeight) {
                // 最新の行高を候補の位置計算に反映
                this.lookupRowHeight = height;
            }
        }
        // 選択候補への移動が必要か確認
        if (this.revealLookupOption) {
            // 後続の描画での再移動を防止
            this.revealLookupOption = false;
            // 選択した候補が一覧内に見えるようにする。
            this.template.querySelector('.slds-has-focus[role="option"]')?.scrollIntoView?.({ block: 'nearest' });
        }
    }

    // 履歴一覧の表示領域の調整
    fitTableViewport = () => {
        // 案内の表示領域を取得
        const main = this.template.querySelector('main');
        // 非表示のコンポーネントでは本文の開始位置を計測できない。
        if (!main?.getClientRects().length) {
            // 非表示の領域に移動しない
            return;
        }
        // 文書座標で計測し、検索条件の高さやページのスクロール量で表の高さが変わるのを防ぐ。
        const inset = Math.ceil(main.getBoundingClientRect().top + window.scrollY);
        // 画面上部の占有高さを負にならない範囲で表に反映
        main.style.setProperty('--c-table-page-inset', Math.max(0, inset) + 'px');
    };

    /**
     * 検索候補の選択
     */
    selectLookupOption(event) {
        // 候補が属する検索欄に選択値を設定
        this.applyFilter(this.lookupField, event.currentTarget.dataset.value);
    }

    /**
     * 検索候補の選択解除
     */
    clearLookupSelection(event) {
        // 候補を空にし、未指定の条件へ戻す。
        this.lookupToFocus = event.currentTarget.dataset.field;
        // フォーカスを戻す項目の絞り込みを解除
        this.applyFilter(this.lookupToFocus, null);
    }

    /**
     * 検索条件の変更
     */
    changeFilter(event) {
        // 項目と選択値の組を反映
        this.applyFilter(event.currentTarget.dataset.field, event.detail.value);
    }

    /**
     * 検索条件の反映
     */
    applyFilter(field, selected) {
        // 候補一覧からの選択時は、再描画後の確定値にフォーカスを移す。
        if (this.lookupField === field) this.lookupToFocus = field;
        // 候補選択後に一覧を閉じる。
        this.closeLookup();
        // 選択解除を未指定値に揃える。
        this[field] = selected || null;
    }

    /**
     * 検索条件の初期化
     */
    resetFilterValues() {
        // 旧月の候補一覧を閉じる。
        this.closeLookup();
        // ユーザーを指定しない状態に戻す。
        this.userId = null;
        // 名前空間を指定しない状態に戻す。
        this.namespacePrefix = null;
        // 操作種別を指定しない状態に戻す。
        this.action = null;
        // 代理ユーザーを指定しない状態に戻す。
        this.delegateUser = null;
        // セクションの限定を解除
        this.section = null;
        // 日の指定を外して月全体を対象にする。
        this.day = null;
    }

    /**
     * 履歴の検索
     */
    search() {
        // 編集済みの条件で再検索
        return this.applySearch();
    }

    /**
     * 検索の実行
     */
    applySearch(keepCutoff = false) {
        // 候補一覧を閉じて検索結果の表示に移る。
        this.closeLookup();
        // 入力値を今回の検索条件として固定
        this.appliedFilters = {
            day: this.day,
            userId: this.userId,
            action: this.action,
            ...(this.section ? { section: this.section } : {}),
            ...(this.namespacePrefix ? { namespacePrefix: this.namespacePrefix } : {}),
            ...(this.delegateUser ? { delegateUser: this.delegateUser } : {})
        };
        // 基準時刻を保つ場合は月別データも再利用
        return this.refresh({ keepCutoff, keepMonthData: keepCutoff });
    }

    /**
     * 履歴・分析タブの切り替え
     */
    activateTab(event) {
        // 選択されたタブを識別
        const selected = event.target.value;
        // 同じタブの再取得を避ける。
        if (selected && selected !== this.tab) {
            // 選択された表示に切り替える。
            this.tab = selected;
            // 履歴の入力を閉じ、各タブの進行中の要求と取得済み結果を再利用
            this.closeLookup();
            // 分析への切り替えを判定
            if (selected === 'chart') {
                // 現在の対象月で分析表示を更新
                this.readAnalysis();
            } else if (!this.loading && !this.probingNextPage) {
                // 確定した条件で履歴を再取得
                this.read();
            }
        }
    }

    /**
     * グラフ集計区分の選択
     */
    selectBucket(event) {
        // 月全体の棒に含まれる履歴だけを、分析と同じ時刻で表示
        const { userId, action, day, namespacePrefix, section, delegateUser } = event.detail;
        // 新しい履歴検索を挟んだ場合だけ、候補と件数も分析時点に戻す。
        if (this.historyContext !== this.analysis.context) {
            // 分析の基準時刻を明細要求で共有
            this.historyContext = this.analysis.context;
            // 現在の候補は別時点のため、分析済みの候補に置き換える。
            this.filterOptions = null;
            // 分析の基準時点を履歴側に引き継ぐ
            this.useAnalysisForHistory();
        }
        // 候補を未取得でも、選択した棒のユーザー名を明細の検索欄に表示
        if (event.detail.userId && event.detail.userName) {
            // ユーザーIDと表示名を一緒に引き継ぐ。
            this.userNames = { ...this.userNames, [event.detail.userId]: event.detail.userName };
        }
        // 集計対象のユーザーを明細条件に渡す。
        this.userId = userId ?? null;
        // 集計対象の操作種別を引き継ぐ。
        this.action = action ?? null;
        // 集計対象の日を明細条件に渡す。
        this.day = day ?? null;
        // 名前空間で区別された集計を引き継ぐ。
        this.namespacePrefix = namespacePrefix ?? null;
        // 代理ユーザーで区別された集計を引き継ぐ。
        this.delegateUser = delegateUser ?? null;
        // セクション未選択を統一
        this.section = section ?? null;
        // 集計に対応する明細タブを開く。
        this.tab = 'list';
        // 集計行の条件を確定して明細を読み込む。
        this.applySearch(true);
    }

    /**
     * 適用中の検索条件
     */
    get searchCriteria() {
        // 未指定値を補ったうえで確定条件を適用
        return { monthStart: this.monthDate, day: null, userId: null, action: null, ...this.appliedFilters };
    }

    /**
     * 検索結果の件数反映
     */
    setResultCount(count) {
        // 前の条件に対する件数応答を無効化
        this.matchRequest += 1;
        // 一致件数の取得状態を解除
        this.matchLoading = false;
        // 検索条件に合う件数を確定
        this.matchCount = count;
        // 明細で件数が確定したら再試行の案内を閉じる。
        this.matchCountError = false;
    }

    /**
     * 条件に一致する件数の取得
     */
    async readMatchCount() {
        // 照合済みIDの件数と月全体の件数は、それぞれ既存の取得結果を使う。
        if (this.usesMatchIndex || !this.hasFilters) {
            // 別経路で件数が分かる場合は照会を省略
            return;
        }
        // 最終ページでは境界から確定した件数を使い、先に開始した件数照会を無効にする。
        if (!this.hasNextPage) {
            // 最終行の位置から一致件数を確定
            this.setResultCount(this.rowNumberOffset + this.records.length);
            // 最終ページから求めた件数を採用
            return;
        }
        // 取得済みの件数が現在の明細と矛盾する場合は再取得
        const minimum = this.rowNumberOffset + this.records.length + (this.hasNextPage ? 1 : 0);
        // 取得中または必要件数を確認済みか判定
        if (this.matchLoading || (this.matchCount !== null && this.matchCount >= minimum)) {
            // 同じ件数の追加取得を省略
            return;
        }
        // 検索条件ごとの件数要求を識別
        const request = ++this.matchRequest;
        // 同じ条件での重複要求を防ぐ。
        this.matchLoading = true;
        // 新しい取得が完了するまで再試行を重ねない。
        this.matchCountError = false;
        // 一致件数の失敗を履歴表示と分離
        try {
            // 確定した条件の一致件数を取得
            const criteria = this.searchCriteria;
            // 一覧と同じ時刻を照会基準に指定
            const cutoff = await this.getCutoff();
            // 検索条件の変更を確認
            if (request !== this.matchRequest) {
                // 古い条件の件数取得を中止
                return;
            }
            // 指定条件に一致する件数を取得
            const count = await this.fetchCount({ ...criteria, cutoff });
            // 要求後に検索条件が変わっていないか確認
            if (request === this.matchRequest) {
                // 最新の一致件数をページ表示に渡す。
                this.matchCount = count;
            }
        } catch {
            // 旧条件の失敗を現在のページへ表示しない。
            if (request === this.matchRequest) {
                // 明細は操作可能なまま、件数だけを再取得できるようにする。
                this.matchCount = null;
                // 件数取得の再試行が必要な状態を通知
                this.matchCountError = true;
            }
        } finally {
            // 新しい件数取得が続いている場合は待機表示を維持
            if (request === this.matchRequest) {
                // 最新の件数取得を終了
                this.matchLoading = false;
            }
        }
    }

    /**
     * 履歴の再読み込み
     */
    refresh({ keepCutoff = false, keepMonthData = false } = {}) {
        // 新しい検索で基準時刻を更新
        if (!keepCutoff) {
            // 初期表示・再検索・月切り替えでは、新しい基準時刻で見出しも更新
            this.historyContext = {};
        }
        // 対象月の再取得が必要か判定
        if (!keepMonthData) {
            // 再検索と期限切れからの復旧では件数も取り直す。
            this.pendingCounts = new Map();
            // 絞り込み前の月全体の件数を照会
            this.readMonthTotal();
            // 月全体の候補は同じ基準時刻のドリルダウンで再利用
            this.optionsRequest += 1;
            // 以前の条件候補を無効化
            this.filterOptions = null;
            // 月別のユーザー候補を破棄
            this.userOptions = {};
            // 現在の入力条件で候補一覧を再構成
            this.updateLookupMatches();
            // 候補の取得失敗を解除
            this.optionsError = false;
            // 候補の読込表示を解除
            this.optionsLoading = false;
            // 自動復旧時に入力中の欄があれば、同じ検索文字で新しい候補の取得を続ける。
            if (this.lookupField) {
                // 対象月の候補を取得して検索欄に反映
                this.readFilterOptions();
            }
        }
        // 条件変更前の表示ページを破棄
        this.pageCache.clear();
        // 次ページの確認位置を破棄
        this.probeCursor = null;
        // 照合済みの一時データを解除
        this.matchBatch = undefined;
        // 以前の明細を取得済みと扱わないようにする。
        this.listReady = false;
        // 以前の検索行を取り下げる。
        this.setPageRecords([]);
        // 月変更時に旧月の明細要求とその待機・エラー表示を破棄
        this.request += 1;
        // 一覧の取得エラーを消去
        this.error = '';
        // 前の一覧に対するCSV出力エラーを解除
        this.downloadError = undefined;
        // 読込状態を解除
        this.loading = false;
        // 新しい条件の先頭ページに戻す。
        this.pageStarts = [{}];
        // 以前の条件の件数応答を無効にする。
        this.matchRequest += 1;
        // 旧条件の件数エラーを取り下げる。
        this.matchCountError = false;
        // 新しい一致件数を取得可能にする。
        this.matchLoading = false;
        // 件数を未確定に戻す。
        this.matchCount = null;
        // 表示ページを先頭に戻す。
        this.page = 1;
        // 表示中のタブだけ読み込みを開始
        return this.tab === 'chart' ? this.readAnalysis() : this.read();
    }

    /**
     * 次ページの表示
     */
    nextPage() {
        // 次ページの取得を要求する。
        this.goToPage(this.page + 1);
    }

    /**
     * 前ページの表示
     */
    previousPage() {
        // 前ページの取得を要求する。
        this.goToPage(this.page - 1);
    }

    /**
     * 指定ページの表示
     */
    goToPage(page) {
        // 同時移動と取得不能なページを除く。
        if (this.loading || page === this.page || !this.canOpenPage(page)) {
            // 表示中の位置を維持
            return;
        }
        // 移動先を表示ページに設定
        this.probeCursor = null;
        // 表示するページ番号を反映
        this.page = page;
        // 移動先の明細が届くまで未取得にする。
        this.listReady = false;
        // 保持した境界から移動先を読み込む。
        this.read();
    }

    /**
     * 次ページのカーソル保存
     */
    rememberNextPage(cursor) {
        // すでに記録された次ページの境界を調べる。
        const previous = this.pageStarts[this.page];
        // 同じ境界を再取得したかを判定
        if (previous?.nextId === cursor.nextId && previous?.nextTime === cursor.nextTime) {
            // 記録済みのページ位置を維持
            return;
        }
        // 現在ページより後の古い境界を除く。
        const starts = this.pageStarts.slice(0, this.page);
        // 続きがある場合だけ移動先を追加
        if (cursor.nextId) {
            // 次ページの開始位置を保存
            starts.push(cursor);
        }
        // 有効な境界だけをページ送りに使う。
        this.pageStarts = starts;
        // 保持期限切れなどで境界が変わったら、その先の明細も再取得
        for (const page of this.pageCache.keys()) {
            // 次ページへの移動を判定
            if (page > this.page) {
                // 再取得が必要なページだけをキャッシュから除外
                this.pageCache.delete(page);
            }
        }
    }

    /**
     * 再試行付きのページ取得
     */
    async readPageWithRetry(fetchPage, query, isCurrent) {
        // 一時的な取得失敗時に同じ条件で復旧を試みる
        try {
            // 指定された境界から履歴を取得
            return await this.observeAccess(fetchPage(query));
        } catch (error) {
            // 離脱後の要求と一時的通信エラー以外を再試行から除く。
            if (!isCurrent() || ![0, 502, 503, 504].includes(error?.status)) {
                // 元のエラーを呼び出し元へ伝える。
                throw error;
            }
            // 同じ取得条件を使って失敗したページだけを再試行する。
            return this.observeAccess(fetchPage(query));
        }
    }

    /**
     * 一致行の索引の利用判定
     */
    get usesMatchIndex() {
        // セクション指定による追加照合の要否を確認
        return Boolean(this.appliedFilters.section);
    }

    /**
     * 履歴ページの順次取得
     */
    async *sourcePages(query, cursor, isCurrent) {
        // 元の履歴が続く間は境界を更新して取得
        do {
            // 次のページは直前の応答の境界に依存する。
            // eslint-disable-next-line no-await-in-loop
            const page = await this.readPageWithRetry(
                load,
                { criteriaJson: JSON.stringify({ ...query, ...cursor }) },
                isCurrent
            );
            // 照会中に条件が変わったか確認
            if (!isCurrent()) {
                // 以前の照会結果を破棄
                return;
            }
            // 今回の履歴を照合処理へ引き渡す
            yield page;
            // 次の照会を取得済みの末尾から再開
            cursor = pageCursor(page);
        } while (cursor.nextId && isCurrent());
    }

    /**
     * 条件に一致する履歴の抽出
     */
    async *matchingBatches(query, start, isCurrent) {
        // 直前に取得した一致行を参照
        const cached = this.matchBatch;
        // 開始位置以降の再利用可能な行を抽出
        const remaining = remainingMatchRecords(cached, start);
        // 取得済みの行で続きが読めるか判定
        if (remaining) {
            // 前回の境界に残った一致行を先に供給
            yield { records: remaining, cursor: cached.cursor };
            // 保持済みの範囲の直後から照合を再開
            start = cached.cursor;
            // 最終行または要求の失効を確認
            if (!start.nextId || !isCurrent()) {
                // 後続のページ照会を停止
                return;
            }
        }
        // 明細を取得する前に候補IDを順に照合
        for await (const page of this.sourcePages({ ...query, matchIndex: true }, start, isCurrent)) {
            // 取得した一致行を取り出す
            const records = page.records;
            // 次回の取得境界を確定
            const cursor = pageCursor(page);
            // 開始位置と明細を次回の照合に保持
            this.matchBatch = { start, records, cursor };
            // 一致した行と再開位置を組にして渡す
            yield { records, cursor };
            // 消費済みの行を飛ばす位置を更新
            start = cursor;
        }
    }

    /**
     * 一致行の索引によるページ取得
     */
    async readIndexedPage(query, start, isCurrent) {
        // 表示順を固定する履歴IDを格納
        const ids = [];
        // 一致した行を表示枠が埋まるまで収集
        for await (const { records, cursor } of this.matchingBatches(query, start, isCurrent)) {
            // 照合中の条件変更を確認
            if (!isCurrent()) {
                // 古い検索の集計を中止
                return;
            }
            // 取得済みの一致行を残して、表示に足りない件数だけ取り込む。
            const needed = PAGE_SIZE - ids.length;
            // 残りの表示枠に必要なIDだけを選択
            ids.push(...records.slice(0, needed).map((row) => row.Id));
            // 一覧を確定できるまで複数の元ページから一致行を集める。
            const boundary = matchPageBoundary(records, needed, cursor);
            // 次の照会境界の有無を判定
            if (!boundary)
                // 境界未確定なら次の候補からも一致行を収集
                continue;
            // 表示するIDだけを同じ基準時刻の明細として取得
            const details = ids.length
                ? await this.readPageWithRetry(
                      load,
                      { criteriaJson: JSON.stringify({ ...query, recordIds: ids }) },
                      isCurrent
                  )
                : { records: [] };
            // 明細取得中の検索変更を確認
            if (!isCurrent()) {
                // 以前の明細を画面に反映しない
                return;
            }
            // 一致IDと明細の並びを照合し、欠けたページを一覧や件数に使わない。
            if (!sameRecordIds(ids, details.records)) {
                // 再取得時には欠けたIDを使い回さず、元の履歴から読み直す。
                this.matchBatch = undefined;
                // 検索時と異なる履歴を再取得するよう案内
                this.error = '検索結果の履歴が変わりました。再試行するか、もう一度検索してください。';
                // 一致しない明細の表示を中止
                return;
            }
            // ちょうど満杯で続きが未確認のときだけ、元ページ境界を保存
            this.probeCursor = boundary.probe;
            // 次ページの位置を保持して今回の明細を表示
            await this.showDetailPage(details, boundary.next);
            // 対象ページが有効かを確認
            if (!isCurrent()) {
                // 移動前の結果を破棄
                return;
            }
            // 続きの確認が必要か判定
            if (this.probeCursor) {
                // 次の一致を確認する間も、取得済みの明細は操作できる。
                this.loading = false;
                // 次の一致行の有無を表示後に確認
                await this.probeNextPage(query, isCurrent);
            } else if (!boundary.next.nextId) {
                // 末尾までの表示件数を検索結果の総数に反映
                this.setResultCount(this.rowNumberOffset + details.records.length);
            }
            // 現在のページを維持して処理を終了
            return;
        }
    }

    /**
     * 次ページの有無の確認
     */
    async probeNextPage(query, isCurrent) {
        // 次ページの探索位置を復元
        let start = this.probeCursor;
        // 次ページに利用できる一致行を探索
        for await (const { records, cursor } of this.matchingBatches(query, start, isCurrent)) {
            // 探索中に条件が変わったか確認
            if (!isCurrent()) {
                // 古い探索を中止
                return;
            }
            // 一致行の発見または最終ページを判定
            if (records.length || !cursor.nextId) {
                // 追加照会の予約を解除
                this.probeCursor = null;
                // 続きがなければ次ページへの移動を無効化
                this.rememberNextPage(records.length ? start : {});
                // 一致する続きがない場合を判定
                if (!records.length) {
                    // 次の一致行がない場合に現在の末尾を総件数に確定
                    this.setResultCount(this.rowNumberOffset + this.records.length);
                }
                // 照合済みページを再表示用に保存
                this.cachePage();
                // 確定したページを再利用できる状態で終了
                return;
            }
            // タブ移動や通信失敗の後は確認済みの空ページを飛ばす。
            start = cursor;
            // 未確認の履歴の開始位置を記録
            this.probeCursor = cursor;
        }
    }

    /**
     * 履歴ページのキャッシュ
     */
    cachePage() {
        // 挿入順を利用して、戻って表示したページも最新の利用位置へ移す。
        this.pageCache.delete(this.page);
        // 現在のページ番号に明細を対応付け
        this.pageCache.set(this.page, this.records);
        // 保持ページ数の上限を確認
        if (this.pageCache.size > 5) {
            // 保持上限を超えた最も古いページを破棄
            this.pageCache.delete(this.pageCache.keys().next().value);
        }
    }

    /**
     * 履歴明細の表示
     */
    async showDetailPage(result, cursor) {
        // 保持期限などで移動先が空になった場合は、有効な境界を先頭から取り直す。
        if (this.page > 1 && !result.records.length) {
            // 検索時刻を保ち、期限切れの行を含む件数・候補・ページ境界を取り直す。
            await this.refresh({ keepCutoff: true });
            // 空になったページの応答を新しい一覧へ反映しない。
            return;
        }
        // 現在ページの履歴を取得した順に表示
        this.setPageRecords(result.records.map(historyRow));
        // 表示後の続きの取得位置を保存
        this.rememberNextPage(cursor);
        // 次ページの判定が完了したか確認
        if (!this.probeCursor) {
            // 表示済みの明細を戻る操作で再利用
            this.cachePage();
        }
        // 一覧を操作できる状態に変更
        this.listReady = true;
        // 明細の境界が確定してから不足する件数だけを取得
        this.readMatchCount();
    }

    /**
     * 検索結果のエクスポートを無効にする条件
     */
    get resultExportDisabled() {
        // 取得前や明細がない状態の操作を制限
        return this.loading || !this.listReady || !this.records.length;
    }

    /**
     * 検索結果の CSV 出力確認
     */
    openResultExport() {
        // 条件の表示名は検索欄の編集途中の値から独立させる。
        const labels = appliedFilterLabels(this.appliedFilters, this.lookupSources).join(' ／ ') || '絞り込みなし';
        // 検索結果だけ件数の確定を待ってから出力を許可
        this.openExportDialog('results', labels);
    }

    /**
     * 検索結果の CSV 出力準備
     */
    async prepareResultExport(isCurrent) {
        // 件数取得の途中で条件を読み直さないようにする。
        const query = this.searchCriteria;
        // 明細と同じ照合方式を使って出力対象を決める。
        const indexed = this.usesMatchIndex;
        // 未指定の絞り込みは月合計と同じ件数条件を使う。
        const filtered = this.hasFilters;
        // 確定済みの件数は問い合わせを増やさず再利用
        let count = this.resultCount;
        // 履歴と同じ基準時刻をすべてのページに引き継ぐ。
        query.cutoff = await this.getCutoff();
        // 確認画面を閉じた後に追加の件数照会を送らない。
        if (!isCurrent())
            // 失効した出力条件で件数を確定しない
            return undefined;
        // 照合が必要な検索は一致IDを確認と出力で共用する。
        if (indexed) {
            // ページをまたぐ一致IDを順番に保持
            const ids = [];
            // 一覧の照合と同じ判定を使う。
            for await (const batch of this.matchingBatches(query, {}, isCurrent)) {
                // 明細の代わりに一致IDだけを保持
                ids.push(...batch.records.map((row) => row.Id));
            }
            // 件数と出力対象を同じ集合から返す。
            return { query, ids, count: ids.length };
        }
        // 一覧で件数を確定していない場合だけ問い合わせる。
        if (count === null) {
            // 出力時に使う条件と基準時刻を渡す。
            const criteria = filtered ? query : { monthStart: query.monthStart, cutoff: query.cutoff };
            // 確定条件で出力対象の件数を照会
            count = await this.readPageWithRetry(this.fetchCount, criteria, isCurrent);
        }
        // 直接検索の明細は固定した条件を使って全ページ取得
        return { query, count };
    }

    /**
     * 対象月の CSV 出力確認
     */
    openMonthlyExport() {
        // 一覧の絞り込み条件から独立した月別出力を確認
        this.openExportDialog('month');
    }

    /**
     * CSV 出力範囲の選択
     */
    selectExportOption(event) {
        // 全期間を選んだ場合だけ対応する取得方法を使う。
        if (event.detail.value === 'all') {
            // 保持期間全体を確認画面に明示する。
            this.openExportDialog('all');
        }
    }

    /**
     * CSV 出力ダイアログの表示
     */
    async openExportDialog(period, filters) {
        // 一つの操作で複数の確認画面を開かない。
        if (this.exportSignal)
            // 出力中の二重要求を抑止
            return;
        // 再接続や別の出力と進行中の操作を区別
        const signal = auditExportSignal();
        // 呼び出し元の離脱時に確認画面へ中断を伝える。
        this.exportSignal = signal;
        // 再試行前に前回の開始エラーを取り下げる。
        this.downloadError = undefined;
        // 表示と取得で同じ月を使う。
        const month = this.month;
        // 同じダイアログでの再出力には、最初の出力で確定した条件を使う。
        const query = period === 'all' ? {} : { monthStart: month + '-01', csv: true };
        // 完成したファイルはモーダルの終了理由を確認するまで保存しない。
        let file;
        // 閉じる・Esc・キャンセルの場合は保存前に終了
        try {
            // 検索結果の確定とページ取得を、各モーダルの有効期間に限定する。
            const completed = await CsvExportModal.open({
                size: 'small',
                label: 'CSV出力',
                period,
                month,
                filters,
                ownerSignal: signal,
                prepareSelection: (isCurrent) => this.prepareResultExport(isCurrent),
                buildFile: async (selection, isCurrent, progress) => {
                    // 検索結果には一覧で適用した条件と基準時刻を使う。
                    Object.assign(query, selection?.query);
                    // 月別・全期間は最初の明細要求より先にサーバー時刻を確定
                    query.cutoff ??= await this.observeAccess(startSearch());
                    // 時刻の取得中にキャンセルされた場合は明細を要求しない。
                    if (isCurrent())
                        // 進捗を通知しながら指定範囲のファイルを生成
                        file = await this.buildCsv(period, query, selection, isCurrent, progress);
                }
            });
            // 中断または画面離脱後に完成したファイルを保存しない。
            if (completed && file && !signal.aborted) {
                // ダウンロードURLは呼び出し元で次の出力または離脱まで管理する。
                this.downloadCsv(file);
            }
        } catch (error) {
            // 現在の画面に属する開始・保存エラーだけを表示
            if (!signal.aborted)
                // 出力開始の失敗を専用の案内欄に表示
                this.downloadError = getApexMessage(error, 'CSV出力を開始できませんでした。');
        } finally {
            // 前のモーダルの終了で再接続後の操作を解除しない。
            if (this.exportSignal === signal) {
                // 次の出力を受け付ける。
                this.exportSignal = undefined;
                // メニュー項目から開いた場合も、元の起点にキーボード操作を戻す。
                const launcher = {
                    all: 'lightning-button-menu',
                    month: '[data-monthly-export]',
                    results: '[data-result-export]'
                }[period];
                // 起点が現在も表示されている場合だけフォーカスを戻す。
                this.template.querySelector(launcher)?.focus();
            }
        }
    }

    /**
     * CSV 対象ページの取得
     */
    async *csvPages(fetchPage, query, isCurrent, period, ids) {
        // 対象IDの件数から照会回数を算出
        const groups = ids ? Math.ceil(ids.length / PAGE_SIZE) : 1;
        // 一度に照会する範囲ごとに出力対象を分割
        for (let group = 0; group < groups; group++) {
            // 今回の照会対象に履歴IDを限定
            const criteria = ids
                ? { ...query, recordIds: ids.slice(group * PAGE_SIZE, (group + 1) * PAGE_SIZE) }
                : query;
            // 対象ごとにページの先頭から出力
            let cursor = {};
            // 同じ範囲に続きがある間は次のページを取得
            do {
                // 出力開始後の画面変更を確認
                if (!isCurrent()) {
                    // 取り消された出力の照会を中止
                    return;
                }
                // eslint-disable-next-line no-await-in-loop
                const result = await this.readPageWithRetry(fetchPage, { ...criteria, ...cursor }, isCurrent);
                // ページ取得後の出力状態を確認
                if (!isCurrent()) {
                    // 取り消された明細をファイルに追加しない
                    return;
                }
                // 月別・全期間で直前に存在を確認した続きが消えた場合は、部分CSVを保存しない。
                if (period !== 'results' && cursor.nextId && result.records.length === 0) {
                    // 続きが取得できない場合は部分出力を拒否
                    throw new ScreenInputError(
                        '続きの履歴を取得できなかったため、CSVを保存しませんでした。もう一度出力してください。'
                    );
                }
                // 取得済みの履歴をCSVの変換処理に渡す
                yield result;
                // 今回の末尾から次の出力分を再開
                cursor = pageCursor(result);
            } while (cursor.nextId);
        }
    }

    /**
     * CSV の生成
     */
    async buildCsv(period, query, selection, isCurrent, progress) {
        // ファイル名の対象年月は実際の取得条件から取り、全期間の出力には付けない。
        const monthPart = query.monthStart ? query.monthStart.slice(0, 7).replace('-', '') : '';
        // 出力範囲からファイル名の接頭辞を選択
        const prefix = {
            month: 'SetupAuditTrailMonthly',
            all: 'SetupAuditTrailAll',
            results: 'SetupAuditTrailSearchResults'
        }[period];
        // 全期間だけ専用のApexメソッドから取得
        const fetchPage =
            period === 'all' ? exportAllHistory : (pageQuery) => load({ criteriaJson: JSON.stringify(pageQuery) });
        // 一覧を開く前に出力した場合も、同じ項目定義を取得
        if (!this.columns)
            // 出力に必要な見出しと列順を確定
            await this.loadColumns();
        // UTF-8のBOMと列名をファイルの先頭に置く。
        const chunks = ['\uFEFF', this.exportHeader];
        // 再試行の進捗はゼロから数える。
        let rows = 0;
        // 返された境界を使って全ページを順に取得
        for await (const result of this.csvPages(fetchPage, query, isCurrent, period, selection?.ids)) {
            // ページ単位でUTF-8に符号化し、完了済みページの文字列を保持しない。
            chunks.push(new Blob([formatCsvPage(result.records)], { type: 'application/octet-stream' }));
            // 完了済みの明細だけを進捗に含める。
            rows += result.records.length;
            // 確認画面で取得済み件数を更新
            progress(rows);
        }
        // 中断したときは部分的なファイルを作らない。
        if (!isCurrent())
            // 中断した出力ではファイルを返さない
            return undefined;
        // 確認時の一致件数と出力件数が違う場合は保存前に知らせる。
        if (selection && rows !== selection.count) {
            // 検索条件を再確認できる文面をモーダル内に表示
            throw new ScreenInputError('確認時と出力時の件数が異なります。履歴を再検索してください。');
        }
        // 中断されずに確認画面が閉じるまでBlobのまま保持
        return {
            blob: new Blob(chunks, { type: 'application/octet-stream' }),
            fileName: auditCsvFileName(prefix + monthPart, new Date())
        };
    }

    /**
     * CSV のダウンロード
     */
    downloadCsv({ blob, fileName }) {
        // 以前の出力に使ったBlobを解放
        this.releaseDownload();
        // 次の出力または画面離脱までURLを保持
        this.downloadUrl = URL.createObjectURL(blob);
        // 自分のテンプレート内のリンクから保存
        const link = this.template.querySelector('a[data-download]');
        // 生成したCSVをリンク先に設定
        link.href = this.downloadUrl;
        // ページ取得を始めた時点のファイル名で保存
        link.download = fileName;
        // 完成したCSVの保存を開始
        link.click();
    }

    /**
     * 現在ページの履歴取得
     */
    async read() {
        // 旧条件の応答を区別する要求番号を発行する。
        const request = ++this.request;
        // 再取得に合わせて以前のエラーを取り下げる。
        this.error = '';
        // 前の一覧に対するCSV出力エラーを解除
        this.downloadError = undefined;
        // 選択タブの結果が取得済みか確認
        if (this.pageCache.has(this.page) && !this.listReady) {
            // 再訪したページの明細を保存済みの内容から表示
            this.setPageRecords(this.pageCache.get(this.page));
            // 取得済みのページを表示可能に設定
            this.listReady = true;
            // 再利用したページの保持順を更新
            this.cachePage();
        }
        // 続きの確認なしで一覧を表示できるか判定
        if (this.listReady && !this.probeCursor) {
            // 取得済み明細へ戻った際に前回の件数照会が失敗していれば再試行する。
            if (this.matchCount === null) {
                // 現在の絞り込みでの一致件数を取得
                this.readMatchCount();
            }
            // キャッシュ利用時は読み込み完了とする。
            this.loading = false;
            // 取得済みの結果をそのまま表示
            return;
        }
        // 最新の結果が届くまで読み込み中とする。
        this.loading = true;
        // 一覧だけにページ件数を指定
        const query = {
            ...this.searchCriteria,
            chart: false,
            pageSize: PAGE_SIZE
        };
        // 移動先の履歴ページの境界から取得
        const cursor = this.pageStarts[this.page - 1];
        /**
         * 対象のリクエストが現在も有効かを判定する
         */
        const isCurrent = () => request === this.request;
        // 項目定義から明細までの取得失敗を処理
        try {
            // 明細と列見出しが同じ画面で揃うよう、基準時刻と項目定義を取得
            [query.cutoff] = await Promise.all([this.getCutoff(), this.loadColumns()]);
            // 再取得中の画面変更を確認
            if (!isCurrent()) {
                // 前の画面の取得処理を中止
                return;
            }
            // 一覧に続きがあるか追加で確認
            if (this.listReady && this.probeCursor) {
                // 一覧の読込表示を解除
                this.loading = false;
                // 表示対象の次に一致する行の有無を確認
                await this.probeNextPage(query, isCurrent);
            } else if (this.usesMatchIndex) {
                // 照合済みの位置から該当ページの明細を取得
                await this.readIndexedPage(query, cursor, isCurrent);
            } else {
                // 一時的な障害に備えて同じページを再取得
                const result = await this.readPageWithRetry(
                    load,
                    { criteriaJson: JSON.stringify({ ...query, ...cursor }) },
                    isCurrent
                );
                // 現在の検索条件にだけ結果を反映
                if (isCurrent()) {
                    // 取得した明細と末尾位置を一覧に反映
                    await this.showDetailPage(result, pageCursor(result));
                }
            }
        } catch (error) {
            // 現在の条件での取得失敗だけを表示
            if (request === this.request) {
                // 失敗内容を履歴画面で確認できるようにする。
                this.error = getApexMessage(error, '設定変更履歴を取得できませんでした。もう一度お試しください。');
            }
        } finally {
            // 新しい要求の待機表示を保護する。
            if (request === this.request) {
                // 現在のタブの読み込み完了を表示
                this.loading = false;
            }
        }
    }

    /**
     * 分析対象ページの集計
     */
    async collectAnalysisPages(query, isCurrent) {
        // 集計中の内容は要求ごとに保持し、完了するまで画面の確定値から分離する。
        const totals = new Map();
        // 候補取得が済んでいるときはその時点の代理ユーザー名を引き継ぐ。
        const delegateNames = query.includeDelegateNames ? {} : { ...this.delegateNames };
        // 画面の進捗は別の月へ移動した時にリセットされるため、合計は要求内で数える。
        let count = 0;
        // 同じ基準時刻とカーソルを使って元ページの終端まで進める。
        for await (const page of this.sourcePages(query, {}, isCurrent)) {
            // ページの集計を加算して取得済みの件数を更新
            count += mergeChartPage(totals, page.buckets);
            // このページで判明した代理ユーザー名を候補に加える。
            Object.assign(delegateNames, page.delegateNames);
            // 集計済みの行だけを利用者へ知らせる。
            this.analysisRows = count;
        }
        // カーソルを最後まで読んだ集計を返し、呼び出し側で現在の月にだけ公開する。
        return { count, delegateNames, buckets: [...totals.values()] };
    }

    /**
     * 履歴分析の取得
     */
    async readAnalysis() {
        // 集計済みまたは集計中の月か確認
        if (this.analysis || this.analysisLoading) {
            // 同じ月の重複集計を防止
            return;
        }
        // 月変更と離脱で古い要求の結果を破棄
        const month = this.month;
        // 集計開始時の検索条件を保持
        const context = this.historyContext;
        // 進行中の分析と検索を関連付け
        this.analysisContext = context;
        /**
         * 対象のリクエストが現在も有効かを判定する
         */
        const isCurrent = () => this.analysisContext === context && this.month === month;
        // 再試行や別の月では集計済み件数を先頭から数える。
        this.analysisRows = 0;
        // 集計中の重複操作を防止
        this.analysisLoading = true;
        // 以前の分析エラーを解除
        this.analysisError = '';
        // 月別分析の失敗後も明細を利用可能にする
        try {
            // 履歴側の絞り込みを含めず、月全体に共通の取得時刻を固定
            const cutoff = await this.getCutoff(context);
            // 基準時刻の取得中に条件が変わったか確認
            if (!isCurrent()) {
                // 古い条件での集計を中止
                return;
            }
            // 後からこの時点の検索候補を復元できるよう代理ユーザー名も保存
            const includeDelegateNames = context !== this.historyContext || !this.filterOptions;
            // 対象月と基準時刻を分析要求に指定
            const query = { monthStart: month + '-01', chart: true, cutoff, includeDelegateNames };
            // 月全体の走査後、表示が切り替わっていれば結果を破棄
            const analysis = await this.collectAnalysisPages(query, isCurrent);
            // 現在の分析だけを後続処理の対象に限定
            if (!isCurrent())
                // 現在の要求に関係しない応答を破棄
                return;
            // 集計結果に取得時の条件と基準時刻を付加
            this.analysis = { context, cutoff, ...analysis };
            // 完了した分析を月ごとに再利用
            this.monthlyAnalyses.set(month, this.analysis);
            // 同じ検索期間の結果だけを再利用
            if (context === this.historyContext) {
                // 同じ基準時刻を参照中の履歴だけに月全体の結果を引き継ぐ。
                this.useAnalysisForHistory();
            }
        } catch (error) {
            // 現在の要求に対する画面更新か確認
            if (isCurrent()) {
                // 取得失敗は分析タブだけに表示し、部分集計は公開しない。
                this.analysisError = getApexMessage(
                    error,
                    '月全体の分析を取得できませんでした。もう一度お試しください。'
                );
            }
        } finally {
            // 古い要求による操作制限の解除を防止
            if (isCurrent()) {
                // 集計中の表示を解除
                this.analysisLoading = false;
            }
        }
    }

    /**
     * 分析結果からの件数・候補の補完
     */
    useAnalysisForHistory() {
        // 先に開始した月別件数の応答による上書きを防ぐ。
        this.countRequest += 1;
        // 集計件数を月別合計として再利用
        this.monthTotal = this.analysis.count;
        // 月別件数の取得状態を解除
        this.monthTotalLoading = false;
        // 集計成功時に件数エラーを解除
        this.monthTotalError = false;
        // 候補が揃っている場合は集計行を再走査しない。
        if (this.filterOptions) {
            // 取得済みの候補は上書きしない
            return;
        }
        // 日付・ユーザー・操作などの集計行から一意な候補を抽出
        const options = collectFilterOptions(this.analysis.buckets);
        // 集計結果の名前と選択肢をユーザー検索に反映
        this.setUserLookup(options.userOptions, options.userNames);
        // 集計済みの代理ユーザー名を候補に反映
        this.delegateNames = this.analysis.delegateNames;
        // 並行していた候補要求を無効にし、完成した結果を表示
        this.optionsRequest += 1;
        // 候補の収集完了を反映
        this.optionsLoading = false;
        // 候補の取得エラーを解除
        this.optionsError = false;
        // 分析結果から作成した候補を検索欄に設定
        this.filterOptions = options.filterOptions;
        // 現在の入力条件で候補一覧を再構成
        this.updateLookupMatches();
    }

    /** 画面内の処理中表示 */
    get showSpinner() {
        // 同時に動いている処理がすべて終了したら非表示にする。
        return (
            !this.accessError &&
            (!this.accessGranted ||
                this.loading ||
                this.monthTotalLoading ||
                this.matchLoading ||
                this.optionsLoading ||
                this.analysisLoading ||
                this.probingNextPage)
        );
    }
}
