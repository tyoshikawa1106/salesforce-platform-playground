import { LightningElement } from 'lwc';
import initialize from '@salesforce/apex/LoginHistoryExplorerController.initialize';
import load from '@salesforce/apex/LoginHistoryExplorerController.load';
import countMatches from '@salesforce/apex/LoginHistoryExplorerController.countMatches';
import ExportModal from 'c/csvExportModal';
import { errorNoticePreview, getApexMessage, ScreenInputError, scrollToScreenStart } from 'c/salesforceApiUtils';
import { addToGroups, chartGroups, columnsFor, collectFilterValues, emptyFilterGroups, filterControls, filterCaptions, filterLabel, historyLabels, historyFields, needsRecordMatch, sortedFilterValues, loginHistoryExportSignal, csvFilename, csvLine, displayRow, localTime, searchRequest, shiftMonth } from './loginHistoryExplorerLogic';

/**
 * ログイン履歴エクスプローラー
 */
export default class LoginHistoryExplorer extends LightningElement {
    // 起動時は Salesforce 利用者の現地月を選ぶ。
    month = localTime(new Date()).slice(0, 7);
    // 履歴から調査を始める。
    tab = 'list';
    // 入力中の条件は検索するまで一覧へ反映しない。
    draft = {};
    // 出力とページ移動に使う確定条件を保持
    applied = {};
    // 現在の表示ページだけを保持
    rows = [];
    // アクセス確認後に項目ラベルを反映
    columns = [];
    // 項目ラベル取得の成功を利用可能状態として扱う。
    labels;
    // 月移動時に検索欄の見出しだけを維持する。
    filterLabels;

    /**
     * ログイン履歴の参照権限を確認中か判定
     */
    get checkingAccess() {
        return !this.labels;
    }
    // 月全体の分析と内訳表示に使う時刻。
    cutoff;
    // 一覧の手動更新後も CSV に同じ時刻を渡す。
    searchCutoff;
    // 完了した月の集計だけを再利用
    charts;
    // 履歴操作のエラーを表示
    error;
    // 履歴へアクセスできない場合の案内。
    accessError;
    // 分析だけの失敗は再取得できるようにする。
    chartError;
    // ページ移動の重複を抑止
    busy = false;
    // 分析タブへの復帰で同じ集計を二重に開始しない。
    analyzing = false;
    // 利用者に表示するページ番号。
    pageNumber = 1;
    // 前ページに戻るため、明細に代えて開始位置を保存
    boundaries = [null];
    // 続きが取得できるときだけ次ページへの移動を許可
    next;
    // 月と画面接続の世代をすべての取得で共有
    generation = 0;
    // 同じ月の再検索でも古い応答を破棄
    listVersion = 0;
    // 分析再試行の応答を区別
    analysisVersion = 0;
    // 出力を一つに制限し、離脱時にモーダルへ中断を伝える。
    activeExport;
    // 生成済み URL を次回保存時または離脱時に解放
    downloadUrl;

    /** 選択済みルックアップの表示 */
    get selectedLookupClass() {
        // 操作できない間はSLDSの非活性表示を適用する。
        return 'slds-input_faux slds-combobox__input slds-combobox__input-value' + (this.optionsUnavailable ? ' slds-is-disabled' : '');
    }

    /** 選択済みルックアップのフォーカス可否 */
    get selectedLookupTabIndex() {
        // 非活性時はクリックとTabのどちらでもフォーカスを受け取らない。
        return this.optionsUnavailable ? null : 0;
    }

    /**
     * 表示中のタブのエラー
     */
    get visibleError() {
        return this.accessError || this.downloadError || (this.tab === 'analysis' ? this.chartError : this.error || this.countError || this.optionsError);
    }

    /**
     * 一覧取得の再試行ボタンの表示判定
     */
    get showListRetry() {
        return !this.downloadError && this.tab === 'list' && this.error && !this.busy;
    }

    /**
     * 分析再取得ボタンの表示判定
     */
    get showAnalysisRetry() {
        return !this.downloadError && this.tab === 'analysis' && this.chartError && !this.analyzing;
    }

    /**
     * エラーメッセージの要約
     */
    get errorPreview() {
        // 重複を除いた先頭5件と総数を共通の規則で表示
        return errorNoticePreview(this.visibleError);
    }

    /**
     * 描画後の画面状態の反映
     */
    renderedCallback() {
        if (this.lookupField) {
            const height = this.template.querySelector('[role="option"]')?.getBoundingClientRect().height;
            if (height && height !== this.optionHeight)
                this.optionHeight = height;
        }
        if (this.revealOption) {
            this.revealOption = false;
            this.template.querySelector('[role="option"].slds-has-focus')?.scrollIntoView?.({ block: 'nearest' });
        }
        if (this.focusFilter) {
            const key = this.focusFilter;
            this.focusFilter = undefined;
            this.template.querySelector('[role="combobox"][data-field="' + key + '"]')?.focus();
        }
        this.fitTableViewport();
        // 操作失敗で新しく表示された通知だけにフォーカスする。
        if (this.focusNotice && this.refs?.notice) {
            // 再描画時に入力中のフォーカスを奪わない。
            this.focusNotice = false;
            // ブラウザーの自動スクロールと画面側の移動を重複させない。
            this.refs.notice.focus({ preventScroll: true });
            // 操作した画面の先頭と通知を表示
            scrollToScreenStart(this.refs.start);
        }
    }

    /** 履歴一覧の上部余白の計測 */
    fitTableViewport = () => {
        const main = this.refs?.start;
        if (!main?.getClientRects().length)
            return;
        // ページのスクロール量を除いて本文の開始位置を求める。
        const inset = Math.max(0, Math.ceil(main.getBoundingClientRect().top + window.scrollY));
        main.style.setProperty('--c-table-page-inset', inset + 'px');
    };

    /**
     * 接続時の初期化
     */
    connectedCallback() {
        window.addEventListener('resize', this.fitTableViewport);
        // 再接続時も権限と基準時刻を取り直す。
        this.startMonth();
    }

    /**
     * 切断時の後処理
     */
    disconnectedCallback() {
        window.removeEventListener('resize', this.fitTableViewport);
        // 未完了の取得・出力をすべて無効にする。
        this.invalidate();
    }

    /**
     * 実行中の取得結果の無効化
     */
    invalidate() {
        // 以前の月・接続からの応答を識別
        this.generation++;
        this.counting = false;
        this.resetOptions();
        this.countError = undefined;
        // 開いている確認画面とページ取得を中断
        this.activeExport?.cancel();
        // 終了したモーダルへの参照を外す。
        this.activeExport = undefined;
        // 作成済みダウンロード URL を解放
        if (this.downloadUrl)
            URL.revokeObjectURL(this.downloadUrl);
        // 解放済み URL を再利用しない。
        this.downloadUrl = undefined;
    }

    /**
     * 取得失敗時のエラーの反映
     */
    fail(error, fallback, field) {
        // 未処理の Apex 例外は操作別の案内へ変換
        const message = getApexMessage(error, fallback);
        // 権限が失われた場合は、取得済みの画面や CSV を閉じる。
        if (message.includes('ログイン履歴の監視権限')) {
            // 以前の対象で開始した通信を無効にする。
            this.invalidate();
            // アクセス確認が済むまで履歴と出力操作を閉じる。
            this.labels = undefined;
            this.filterLabels = undefined;
            // 再確認できる状態で理由を表示
            this.accessError = message;
        } else {
            // 失敗した操作の領域にだけ案内を表示
            this[field] = message;
        }
        // 非表示のタブで失敗しても閲覧中の画面を移動しない。
        this.focusNotice = this.visibleError === message;
    }

    /**
     * 対象月の履歴の読み込み
     */
    async startMonth() {
        // 表示対象の切替前に前回の要求を終了
        this.invalidate();
        // 対象月や接続が変わった後の応答を識別
        const generation = this.generation;
        // アクセス確認が済むまで履歴と出力操作を閉じる。
        this.labels = undefined;
        // 再確認中は前月の一覧を読み込み表示に切り替える。
        this.busy = true;
        // 前月の集計を再利用しない。
        this.charts = undefined;
        this.monthTotal = undefined;
        this.searchCutoff = undefined;
        this.selectedUsername = undefined;
        // 新しい月の集計を開始できるようにする。
        this.analyzing = false;
        // 再確認中は以前の権限エラーを取り下げる。
        this.accessError = undefined;
        // 前の月の通知は新しい検索に持ち越さない。
        this.error = undefined;
        this.downloadError = undefined;
        this.focusNotice = false;
        // 前回の分析結果に関するエラーを取り下げる。
        this.chartError = undefined;
        // 日付を含む入力条件は月を越えて引き継がない。
        this.draft = {};
        // 初期表示では対象月の全履歴を対象にする。
        this.applied = {};
        // 別の検索条件で得た行を表示しない。
        this.rows = [];
        this.visibleRows = [];
        try {
            // 履歴の取得前に権限と列ラベルを取得
            const result = await initialize();
            // 切替済みの月には権限や項目名を反映しない。
            if (generation !== this.generation)
                return;
            // 項目の表示言語を実行ユーザーに合わせる。
            this.labels = historyLabels(result.labels);
            this.filterLabels = this.labels;
            // 一覧の列と CSV の項目順を対応付ける。
            this.columns = columnsFor(this.labels);
            // 月全体の検索の起点をサーバー時刻で固定
            this.cutoff = result.cutoff;
            // 選択中のタブに応じて分析も再取得
            if (this.tab === 'analysis')
                this.readAnalysis();
            // 初回一覧と分析の対象時刻を揃える。
            await this.applyFilters(this.cutoff);
        } catch (error) {
            // 対象月を開けなかった場合にのみ再読み込みを案内する。
            if (generation === this.generation)
                this.fail(error, 'ログイン履歴を開けませんでした。', 'accessError');
        }
    }

    /**
     * 表示対象月の移動
     */
    moveMonth(event) {
        // 月が変わったら絞り込みとページ境界をリセットする。
        this.month = shiftMonth(this.month, Number(event.currentTarget.dataset.step));
        // 対象月の閲覧権限から確認
        this.startMonth();
    }

    /**
     * 最新月への移動
     */
    get latestMonth() {
        // 未来の月への移動を止める。
        return this.month >= localTime(new Date()).slice(0, 7);
    }

    /**
     * 選択中のタブで取得が完了した場合の0件案内
     */
    get emptyMessage() {
        if (!this.filterLabels || this.checkingAccess || this.visibleError)
            return '';
        if (this.tab === 'analysis')
            return !this.analyzing && this.charts && !this.analysisCount ? 'この月のログイン履歴はありません。対象月を変更してください。' : '';
        return !this.busy && this.noRows ? '該当するログイン履歴はありません。対象月または検索条件を変更してください。' : '';
    }

    /**
     * 表示対象行の有無の判定
     */
    get noRows() {
        // 成功した空結果に専用の案内を出す。
        return !this.rows.length;
    }

    /**
     * エクスポートを無効にする条件
     */
    get exportDisabled() {
        return this.busy || this.noRows || Boolean(this.error);
    }

    /**
     * 対象月の見出し
     */
    get monthHeading() {
        const [year, month] = this.month.split('-');
        const heading = year + '年' + Number(month) + '月';
        const total = this.tab === 'analysis' && this.charts ? this.analysisCount : this.monthTotal;
        return total == null ? heading : heading + '（' + total.toLocaleString('ja-JP') + '件）';
    }

    /**
     * 選択中の日付
     */
    get selectedDay() {
        return this.draft.day || '';
    }

    /**
     * 日付の選択肢
     */
    get dateOptions() {
        const end = new Date(shiftMonth(this.month, 1) + '-01T00:00:00Z');
        end.setUTCDate(0);
        const days = end.getUTCDate();
        return [{ label: 'すべて', value: '' }, ...Array.from({ length: days }, (_, index) => {
            const value = this.month + '-' + String(days - index).padStart(2, '0');
            return { label: value, value };
        })];
    }

    /**
     * 前ページの有無
     */
    get hasPreviousPage() {
        return this.pageNumber > 1;
    }

    /**
     * 現在のページの行番号の開始位置
     */
    get rowNumberOffset() {
        return (this.pageNumber - 1) * 1000;
    }

    /**
     * 現在のページの表示範囲
     */
    get pageSummary() {
        if (this.resultTotal == null)
            return this.pageNumber + ' ページ';
        const pages = Math.ceil(this.resultTotal / 1000);
        return pages < this.pageNumber + (this.next ? 1 : 0) ? this.pageNumber + ' ページ' : this.pageNumber + ' / ' + pages + 'ページ';
    }

    /**
     * 未表示の行の有無
     */
    get hasHiddenRows() {
        return this.visibleRows.length < this.rows.length;
    }

    visibleRows = [];
    /**
     * 続きの行の表示
     */
    showMoreRows() {
        this.visibleRows = this.rows.slice(0, this.visibleRows.length + 50);
    }

    /**
     * 検索条件に一致する履歴件数の取得
     */
    async readResultCount() {
        // 一覧表示後も同じ検索の件数取得が終わるまで表示を継続する。
        this.counting = true;
        const generation = this.generation;
        const version = this.listVersion;
        /**
         * 処理開始時の状態が現在も有効かを判定する
         */
        const current = () => this.generation === generation && this.listVersion === version;
        this.countError = undefined;
        try {
            const request = searchRequest(this.month, this.applied, this.searchCutoff);
            const count = await countMatches({ request: JSON.stringify(request) });
            if (current()) {
                this.resultTotal = count;
                if (!Object.values(this.applied).some(Boolean))
                    this.monthTotal = count;
            }
        } catch (error) {
            if (current())
                this.fail(error, '履歴の件数を取得できませんでした。もう一度お試しください。', 'countError');
        } finally {
            // 以前の検索の応答で新しい検索の表示を解除しない。
            if (current())
                this.counting = false;
        }
    }

    counting = false;
    monthTotal;
    resultTotal;
    countError;
    monthChoices;
    lookupField;
    optionsCutoff;
    optionsError;
    optionsLoading = false;
    optionHeight = 0;
    selectedUsername;
    analysisCount = 0;
    analysisCutoff;
    downloadError;
    optionsVersion = 0;
    lookupTerm = '';
    matches = [];
    optionIndex = -1;
    optionStart = 0;

    /**
     * 候補一覧の初期化
     */
    resetOptions() {
        this.optionsVersion++;
        this.focusFilter = undefined;
        this.revealOption = false;
        this.optionsCutoff = undefined;
        this.optionSeed = undefined;
        this.optionsLoading = false;
        this.optionsError = undefined;
        this.monthChoices = undefined;
        this.closeLookup();
    }

    /**
     * 対象月の絞り込み候補の取得
     */
    async readOptions() {
        if (this.monthChoices || this.optionsLoading || !this.optionsCutoff)
            return;
        const version = this.optionsVersion;
        /**
         * 処理開始時の状態が現在も有効かを判定する
         */
        const current = () => this.optionsVersion === version;
        this.optionsLoading = true;
        this.optionsError = undefined;
        try {
            const groups = this.optionSeed?.groups || emptyFilterGroups();
            const request = { ...searchRequest(this.month, {}, this.optionsCutoff), ...this.optionSeed?.cursor };
            await this.visitPages(request, current, page => collectFilterValues(groups, page));
            if (current()) {
                this.monthChoices = sortedFilterValues(groups);
                this.optionSeed = undefined;
                this.matchOptions();
            }
        } catch (error) {
            if (current())
                this.fail(error, '対象月の検索候補を取得できませんでした。もう一度お試しください。', 'optionsError');
        } finally {
            if (current())
                this.optionsLoading = false;
        }
    }

    /**
     * 絞り込み項目の表示定義
     */
    get filterFields() {
        return filterControls(this.filterLabels, this.draft, this.monthChoices, this.lookupField, this.lookupTerm, this.matches, this.optionIndex, this.optionStart, this.selectedUsername);
    }

    /**
     * 検索語に一致する絞り込み候補
     */
    matchOptions() {
        const term = this.lookupTerm.trim().toLocaleLowerCase();
        this.matches = (this.monthChoices?.[this.lookupField] || []).filter(item => item.label.toLocaleLowerCase().includes(term) || item.code?.toLocaleLowerCase().includes(term) || item.value.toLocaleLowerCase().includes(term));
        this.optionIndex = -1;
        this.optionStart = 0;
        this.template.querySelector('[role="listbox"]')?.scrollTo?.(0, 0);
    }

    /**
     * 絞り込み候補の表示
     */
    openLookup(event) {
        const key = event.currentTarget.dataset.field;
        if (this.draft[key] || this.lookupField === key)
            return;
        this.lookupField = key;
        this.lookupTerm = '';
        this.matchOptions();
        this.readOptions();
    }

    /**
     * 入力した検索語による候補の絞り込み
     */
    narrowOptions(event) {
        this.lookupTerm = event.target.value;
        this.matchOptions();
    }

    /**
     * 絞り込み候補を閉じる
     */
    closeLookup() {
        this.lookupField = undefined;
        this.lookupTerm = '';
        this.matches = [];
        this.optionIndex = -1;
        this.optionStart = 0;
    }

    /**
     * フォーカス移動時に候補欄を閉じる
     */
    leaveLookup(event) {
        if (!event.currentTarget.contains(event.relatedTarget))
            this.closeLookup();
    }

    /**
     * 候補選択時に入力欄のフォーカスを保持
     */
    keepLookupFocus(event) {
        event.preventDefault();
    }

    /**
     * クリックした候補の確定
     */
    chooseOption(event) {
        this.applyChoice(event.currentTarget.dataset.value);
    }

    /**
     * 選択値を検索条件に反映
     */
    applyChoice(value) {
        const selected = this.matches.find(item => item.value === value);
        if (!selected)
            return;
        if (this.lookupField === 'userId')
            this.selectedUsername = selected.label;
        // 入力欄から確定値に切り替わった後もキーボード操作を続ける。
        this.focusFilter = this.lookupField;
        this.draft = { ...this.draft, [this.lookupField]: value };
        this.closeLookup();
    }

    /**
     * 選択した検索条件の解除
     */
    clearChoice(event) {
        const key = event.currentTarget.dataset.field;
        this.draft = { ...this.draft, [key]: null };
        this.focusFilter = key;
        this.closeLookup();
    }

    /**
     * 候補欄のキーボード操作
     */
    keyLookup(event) {
        if (event.isComposing)
            return;
        if (this.draft[event.currentTarget.dataset.field]) {
            if (['Backspace', 'Delete'].includes(event.key))
                this.clearChoice(event);
            return;
        }
        if (event.key === 'Escape')
            this.closeLookup();
        if (event.key === 'Enter' && this.optionIndex >= 0) {
            event.preventDefault();
            this.applyChoice(this.matches[this.optionIndex].value);
        }
        if (!['ArrowUp', 'ArrowDown'].includes(event.key))
            return;
        event.preventDefault();
        this.openLookup(event);
        if (!this.matches.length)
            return;
        const next = event.key === 'ArrowDown' ? this.optionIndex + 1 : (this.optionIndex < 0 ? this.matches.length - 1 : this.optionIndex - 1);
        this.optionIndex = Math.max(0, Math.min(this.matches.length - 1, next));
        if (this.optionIndex < this.optionStart || this.optionIndex >= this.optionStart + 30) {
            this.optionStart = Math.min(this.optionIndex, Math.max(0, this.matches.length - 30));
        }
        this.revealOption = true;
    }

    /**
     * 候補が利用可能かの判定
     */
    get optionsUnavailable() {
        return !this.optionsCutoff;
    }
    /**
     * 絞り込み候補が空の場合の表示判定
     */
    get lookupEmpty() {
        return Boolean(this.monthChoices) && !this.matches.length;
    }
    /**
     * 表示中の候補より前に確保する高さ
     */
    get beforeOptions() {
        return 'height:' + this.optionStart * (this.optionHeight || 0) + 'px';
    }
    /**
     * 表示中の候補より後に確保する高さ
     */
    get afterOptions() {
        return 'height:' + Math.max(0, this.matches.length - this.optionStart - 30) * (this.optionHeight || 0) + 'px';
    }

    /**
     * スクロール位置に応じた表示候補の切り替え
     */
    scrollOptions(event) {
        if (!this.optionHeight)
            return;
        this.optionStart = Math.min(Math.max(0, this.matches.length - 30),
            Math.max(0, Math.floor(event.currentTarget.scrollTop / this.optionHeight) - 3));
    }

    /**
     * 検索対象日の変更
     */
    changeFilter(event) {
        this.draft = { ...this.draft, day: event.detail.value };
    }

    /**
     * 履歴の再検索
     */
    search() {
        // 権限の再確認中は履歴を取得しない。
        if (this.checkingAccess)
            return;
        // 手動での再検索は最初のページ取得時の組織時刻を使う。
        this.applyFilters(null);
    }

    /**
     * 入力した絞り込み条件の確定と検索
     */
    async applyFilters(cutoff) {
        // 分析からの移動は集計と同じ時刻を使う。
        this.searchCutoff = cutoff;
        // 編集後の値で進行中の検索条件が変わらないようにする。
        this.applied = { ...this.draft };
        const captions = { day: '日付', ...filterCaptions(this.labels) };
        this.appliedLabels = Object.entries(this.applied).filter(([, value]) => value).map(([key, value]) =>
            captions[key] + '：' + filterLabel(key, value, this.selectedUsername)).join(' / ');
        // 別条件の開始位置を破棄
        this.boundaries = [null];
        // 応答が返るまで続きを無効にする。
        this.next = undefined;
        // 別の検索条件で得た行を表示しない。
        this.rows = [];
        this.visibleRows = [];
        // 新しい検索は先頭から開く。
        this.pageNumber = 1;
        this.resultTotal = undefined;
        this.countError = undefined;
        // 確定した条件で最初の履歴を取得
        await this.readPage(1);
    }

    /**
     * 履歴ページの移動
     */
    movePage(event) {
        // 表示に成功するまで現在のページ番号を維持
        this.readPage(this.pageNumber + Number(event.currentTarget.dataset.step));
    }

    /**
     * 履歴ページ取得の再試行
     */
    retryPage() {
        // 失敗した境界から同じページを読み直す。
        this.readPage(this.failedPage);
    }

    /**
     * 履歴ページの取得
     */
    async readPage(number) {
        // 対象月や接続が変わった後の応答を識別
        const generation = this.generation;
        // 同じ月で重なった検索を区別
        const version = ++this.listVersion;
        this.counting = false;
        /**
         * 一覧要求の有効判定
         */
        const current = () => generation === this.generation && version === this.listVersion;
        // 完了までページ移動を無効にする。
        this.downloadError = undefined;
        this.busy = true;
        // 前回の失敗を読み込み表示へ切り替える。
        this.error = undefined;
        try {
            // 日時と ID の組で同一時刻のレコードも順序を維持
            const request = { ...searchRequest(this.month, this.applied, this.searchCutoff), ...this.boundaries[number - 1] };
            // 表示列の照合時は一致行が表示件数に達するまで照合
            const page = needsRecordMatch(request) ? await this.readMatchingPage(request, current) : await this.loadHistoryPage(request, current);
            // 無効になった要求を後続処理へ引き継がない。
            if (!current())
                return;
            // 次ページと出力も初回と同じ上限に固定
            this.searchCutoff = page.cutoff;
            // 参照先の名前と現地時刻を一覧に表示
            this.rows = page.records.map(row => displayRow(row, page.displayNames ?? {}));
            this.visibleRows = this.rows.slice(0, 50);
            if (number === 1) {
                const unfiltered = !Object.values(this.applied).some(Boolean);
                if (this.optionsCutoff !== page.cutoff)
                    this.resetOptions();
                this.optionsCutoff = page.cutoff;
                if (unfiltered && !this.monthChoices) {
                    const groups = emptyFilterGroups();
                    collectFilterValues(groups, page);
                    if (page.nextId) {
                        this.optionSeed = { groups, cursor: { nextId: page.nextId, nextTime: page.nextTime } };
                    } else {
                        this.monthChoices = sortedFilterValues(groups);
                    }
                }
            }
            // 取得できたページへ表示を切り替える。
            this.pageNumber = number;
            // 続きがある場合にだけ境界を保存
            this.next = page.nextId ? { nextId: page.nextId, nextTime: page.nextTime } : undefined;
            // 戻った後も同じ順序でページ移動できるようにする。
            this.boundaries[number] = this.next;
            if (!this.next) {
                this.resultTotal = this.rowNumberOffset + this.rows.length;
                // 最終ページで総件数が確定したら件数照会の再試行は不要
                this.countError = undefined;
            } else if (this.resultTotal == null && !needsRecordMatch(request)) {
                this.readResultCount();
            }
            if (this.resultTotal != null && !Object.values(this.applied).some(Boolean))
                this.monthTotal = this.resultTotal;
        } catch (error) {
            // 古い検索のエラーで現在の一覧を隠さない。
            if (current()) {
                // 次ページの取得失敗時も同じ境界で再開する。
                this.failedPage = number;
                this.fail(error, '履歴を取得できませんでした。もう一度お試しください。', 'error');
            }
        } finally {
            // 新しい検索のロックを解除しない。
            if (current())
                this.busy = false;
        }
    }

    /**
     * 検索条件に一致する履歴のページ取得
     */
    async readMatchingPage(request, current) {
        // 表示に必要な件数だけを組み立てる。
        const result = { records: [], displayNames: {}, cutoff: request.cutoff };
        // 空の照合ページも越えて続きを調べる。
        await this.visitPages(request, current, page => {
            // 初回の明細取得で決まった時刻を維持
            result.cutoff = page.cutoff;
            // 表示上限を超えた一致行を先読みとして扱う。
            const remaining = 1000 - result.records.length;
            // 現在の表示ページに収まる行だけを保持
            for (const row of page.records.slice(0, remaining)) {
                // 元の日時・ID 順に一致行を追加
                result.records.push(row);
                // 表示行に関係する参照先だけを残す。
                result.displayNames[row.UserId] = page.displayNames?.[row.UserId];
            }
            // 次の一致行が実在する場合に次ページを許可
            if (page.records.length > remaining) {
                // 表示末尾の直後から照合を再開する。
                const last = result.records[result.records.length - 1];
                // 同一時刻の後続レコードを区別
                result.nextId = last.Id;
                // 日時をページ境界に含める。
                result.nextTime = last.LoginTime;
                // 続きの存在を確認できたら先読みを終了
                return false;
            }
            // 次の一致行または元データの終端まで探索する。
            return true;
        });
        // 該当件数と境界を確定した表示ページを返す。
        return result;
    }

    /**
     * 一覧と分析タブの切り替え
     */
    activateTab(event) {
        // 月移動後も利用中のタブを維持
        this.tab = event.target.value;
        this.closeLookup();
        // 月全体の分析は利用されたときだけ取得
        if (this.tab === 'analysis' && !this.charts && !this.analyzing && this.labels)
            this.readAnalysis();
    }

    /**
     * 分析対象の基準日時
     */
    get analysisTimestamp() {
        return this.analysisCutoff ? localTime(new Date(this.analysisCutoff)).replace(/-/g, '/') : '';
    }

    /**
     * 選択した条件の分析結果の取得
     */
    async readAnalysis() {
        // 対象月や接続が変わった後の応答を識別
        const generation = this.generation;
        // 再試行前の分析結果と区別
        const version = ++this.analysisVersion;
        /**
         * 分析要求の有効判定
         */
        const current = () => generation === this.generation && version === this.analysisVersion;
        // 完了まで重複した集計を防ぐ。
        this.downloadError = undefined;
        this.analyzing = true;
        // 前回の分析結果に関するエラーを取り下げる。
        this.chartError = undefined;
        try {
            // 応答の逆転や離脱後に未完成の集計を表示しない。
            const totals = { day: new Map(), ...emptyFilterGroups() };
            // 集計には検索欄の絞り込みを適用しない。
            this.analysisCutoff = this.searchCutoff || this.cutoff;
            this.analysisCount = 0;
            const request = searchRequest(this.month, {}, this.analysisCutoff);
            // ページを消費するたびに分類別件数へ加算する。
            await this.visitPages(request, current, page => {
                addToGroups(totals, page);
                this.analysisCount += page.records.length;
            });
            // 無効になった要求を後続処理へ引き継がない。
            if (!current())
                return;
            // 対象月の全ページを取得できてからグラフを表示
            this.charts = chartGroups(totals, this.labels);
        } catch (error) {
            // 分析が失敗した場合に再試行操作を表示
            if (current())
                this.fail(error, '分析を取得できませんでした。もう一度お試しください。', 'chartError');
        } finally {
            // 以前の取得完了で再試行中の表示を消さない。
            if (current())
                this.analyzing = false;
        }
    }

    /**
     * ログイン履歴のページ取得
     */
    async loadHistoryPage(request, current) {
        const args = { request: JSON.stringify(request) };
        try {
            return await load(args);
        } catch (error) {
            if (!current() || ![0, 502, 503, 504].includes(error?.status))
                throw error;
            return load(args);
        }
    }

    /**
     * 対象ページの順次取得
     */
    async visitPages(request, current, consume) {
        // 無効になった要求を後続処理へ引き継がない。
        if (!current())
            return;
        // 現在の境界に対応する履歴を取得
        const page = await this.loadHistoryPage(request, current);
        // 無効になった要求を後続処理へ引き継がない。
        if (!current())
            return;
        // 一覧・分析・出力ごとの完了条件を確認
        if (request.nextId && !needsRecordMatch(request) && !page.records.length) {
            throw new ScreenInputError('続きのログイン履歴を取得できませんでした。もう一度お試しください。');
        }
        const keepReading = consume(page);
        // 次の元ページがあり、呼び出し元が必要とする間だけ続ける。
        if (page.nextId && keepReading !== false) {
            // 初回の基準時刻を維持して次の範囲へ進む。
            await this.visitPages({ ...request, cutoff: page.cutoff, nextId: page.nextId, nextTime: page.nextTime }, current, consume);
        }
    }

    /**
     * 分析結果から絞り込み条件を選択
     */
    selectFilter(event) {
        // 集計に含まれる履歴だけを同じ月・基準時刻で開く。
        this.draft = { ...event.detail };
        if (this.draft.userId)
            this.selectedUsername = this.charts.find(group => group.key === 'userId')?.rows.find(row => row.filter?.userId === this.draft.userId)?.label;
        // 棒で選んだ条件の履歴を開く。
        this.tab = 'list';
        // 集計に使った基準時刻で明細を取得
        this.applyFilters(this.analysisCutoff);
    }

    /**
     * 履歴のエクスポート開始
     */
    async openExport(event) {
        // すでに開いている出力確認を二重に開始しない。
        if (this.activeExport)
            return;
        // 選んだ操作から対象月・検索結果・全期間を判別する。
        const period = event.currentTarget.dataset.period || event.detail.value;
        // 新しい出力では前回の通知を取り下げる。
        this.downloadError = undefined;
        // モーダルに離脱と権限失効を伝える。
        const ownerSignal = loginHistoryExportSignal();
        // 出力の終了まで新しい要求を抑止
        this.activeExport = ownerSignal;
        // 再試行でも同じ範囲と基準時刻で出力する。
        const request = period === 'all' ? { allHistory: true } :
            searchRequest(this.month, period === 'results' ? this.applied : {}, period === 'results' ? this.searchCutoff : null);
        request.includeUserLabels = false;
        // 再試行でも元の対象月と出力日時を保つ。
        const fileName = csvFilename(period, this.month, new Date());
        // モーダルが正常終了した場合だけ保存
        let blob;
        try {
            /**
             * エクスポート時の参照権限確認
             */
            const guarded = async operation => {
                try {
                    // 確認画面に失敗を返して再試行を可能にする。
                    return await operation();
                } catch (error) {
                    // 出力中に権限が失われた場合は呼び出し元も閉じる。
                    if (!ownerSignal.aborted && getApexMessage(error, '').includes('ログイン履歴の監視権限')) {
                        // 現在の出力を含む取得処理を取り消す。
                        this.fail(error, '', 'accessError');
                    }
                    // 一時的な失敗はモーダル内で案内する。
                    throw error;
                }
            };
            // 対象確認と進捗の表示には共通の標準モーダルを使う。
            const confirmed = await ExportModal.open({
                size: 'small', label: 'CSV出力', period, month: this.month, ownerSignal,
                exportSubject: (period === 'all' ? '取得可能な全期間' : this.month) + 'のログイン履歴',
                filters: period === 'results' ? this.appliedLabels : undefined,
                prepareSelection: current => guarded(async () => {
                    // SOQL だけで確定できる条件は件数照会を使う。
                    if (!needsRecordMatch(request))
                        return { count: await countMatches({ request: JSON.stringify(request) }) };
                    // 再試行時は先頭から件数を計算
                    let count = 0;
                    // 照合に一致した行だけを件数に加える。
                    await this.visitPages(request, current, page => {
                        // このページで一致した件数を加算する。
                        count += page.records.length;
                    });
                    // 出力前の確定件数をモーダルへ返す。
                    return { count };
                }),
                buildFile: (selection, current, progress) => guarded(async () => {
                    // 再試行では先頭ページから BOM 付きの CSV を組み直す。
                    request.cutoff ??= (await initialize()).cutoff;
                    if (!current())
                        return;
                    const fields = historyFields(this.labels);
                    const parts = ['\uFEFF', csvLine(this.labels, fields)];
                    // 再試行時は先頭から件数を計算
                    let count = 0;
                    // 空の照合ページも越えて続きを調べる。
                    await this.visitPages(request, current, page => {
                        // 完了済みページの CSV 文字列は保持せず、UTF-8 の Blob にして蓄積する。
                        if (page.records.length) {
                            const csv = page.records.map(row => csvLine(displayRow(row), fields)).join('');
                            parts.push(new Blob([csv], { type: 'application/octet-stream' }));
                        }
                        // このページで一致した件数を加算する。
                        count += page.records.length;
                        // 完了した行数をモーダルに通知
                        progress(count);
                    });
                    // 無効になった要求を後続処理へ引き継がない。
                    if (!current())
                        return;
                    // 確認時点と一致しない結果はファイルとして保存しない。
                    if (selection && selection.count !== count)
                        throw new ScreenInputError('件数が変わりました。再検索してください。');
                    // 全ページの取得完了後にダウンロード用のファイルを作る。
                    blob = new Blob(parts, { type: 'application/octet-stream' });
                })
            });
            // 出力確認が正常に完了し、画面が有効な場合だけ保存
            if (confirmed && blob && !ownerSignal.aborted) {
                if (this.downloadUrl)
                    URL.revokeObjectURL(this.downloadUrl);
                // 完了した CSV をブラウザーの保存先にする。
                this.downloadUrl = URL.createObjectURL(blob);
                // 現在の画面に属する保存リンクを利用する。
                const link = this.template.querySelector('a[data-download]');
                // 生成済みのファイルを保存対象にする。
                link.href = this.downloadUrl;
                // 対象範囲とミリ秒を含む名前で保存
                link.download = fileName;
                // 利用者のブラウザーでダウンロードを開始
                link.click();
            }
        } catch (error) {
            // 中断された操作は失敗として表示しない。
            if (!ownerSignal.aborted)
                this.fail(error, 'CSVを出力できませんでした。もう一度お試しください。', 'downloadError');
        } finally {
            // 現在の出力が終わったときだけ次の操作を許可
            if (this.activeExport === ownerSignal)
                this.activeExport = undefined;
        }
    }

    /** 画面内の処理中表示 */
    get showSpinner() {
        // 同時に動いている処理がすべて終了したら非表示にする。
        return !this.accessError && (this.checkingAccess || this.busy || this.optionsLoading ||
            this.analyzing || this.counting);
    }
}