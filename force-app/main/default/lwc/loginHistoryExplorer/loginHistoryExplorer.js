import { LightningElement } from 'lwc';
import initialize from '@salesforce/apex/LoginHistoryExplorerController.initialize';
import load from '@salesforce/apex/LoginHistoryExplorerController.load';
import searchLoginEvents from '@salesforce/apex/LoginHistoryExplorerController.searchEvents';
import countMatches from '@salesforce/apex/LoginHistoryExplorerController.countMatches';
import ExportModal from 'c/setupAuditTrailExportModal';
import { errorNoticePreview, getApexMessage, ScreenInputError, scrollToScreenStart } from 'c/salesforceApiUtils';
import { EVENT_COLUMNS, addToGroups, chartGroups, columnsFor, collectFilterValues, emptyFilterGroups, filterControls, filterCaptions, filterLabel, historyFields, needsRecordMatch, sortedFilterValues, loginHistoryExportSignal, csvFilename, csvLine, displayRows, localTime, searchRequest, shiftMonth } from './loginHistoryExplorerLogic';

// 月・検索・ページ・画面離脱をまたぐ古い応答は画面へ反映しない。
export default class LoginHistoryExplorer extends LightningElement {
    // 起動時は Salesforce 利用者の現地月を選ぶ。
    month = localTime(new Date()).slice(0, 7);
    // 履歴から調査を始める。
    tab = 'list';
    // 入力中の条件は検索するまで一覧へ反映しない。
    draft = {};
    // 出力とページ移動に使う確定条件を保持する。
    applied = {};
    // 現在の表示ページだけを保持する。
    rows = [];
    // アクセス確認後に項目ラベルを反映する。
    columns = [];
    // 項目ラベル取得の成功を利用可能状態として扱う。
    labels;
    // 月全体の分析と内訳表示に使う時刻。
    cutoff;
    // 一覧の手動更新後も CSV に同じ時刻を渡す。
    searchCutoff;
    // 完了した月の集計だけを再利用する。
    charts;
    // 履歴操作のエラーを表示する。
    error;
    // 履歴へアクセスできない場合の案内。
    accessError;
    // 分析だけの失敗は再取得できるようにする。
    chartError;
    // ページ移動の重複を抑止する。
    busy = false;
    // 分析タブへの復帰で同じ集計を二重に開始しない。
    analyzing = false;
    // 利用者に表示するページ番号。
    pageNumber = 1;
    // 前ページに戻るため、明細に代えて開始位置を保存する。
    boundaries = [null];
    // 続きが取得できるときだけ次ページへの移動を許可する。
    next;
    // 月と画面接続の世代をすべての取得で共有する。
    generation = 0;
    // 同じ月の再検索でも古い応答を破棄する。
    listVersion = 0;
    // 分析再試行の応答を区別する。
    analysisVersion = 0;
    // 出力を一つに制限し、離脱時にモーダルへ中断を伝える。
    activeExport;
    // 生成済み URL を次回保存時または離脱時に解放する。
    downloadUrl;

    // 閲覧中のタブに関係する理由をヘッダー直下にまとめる。
    get visibleError() {
        if (this.tab === 'investigation') return this.accessError || this.eventError || this.eventInputError;
        return this.accessError || this.downloadError || (this.tab === 'analysis' ? this.chartError : this.error || this.countError || this.optionsError);
    }

    get errorPreview() {
        // 重複を除いた先頭5件と総数を共通の規則で表示する。
        return errorNoticePreview(this.visibleError);
    }

    renderedCallback() {
        if (this.lookupField) {
            const height = this.template.querySelector('[role="option"]')?.getBoundingClientRect().height;
            if (height && height !== this.optionHeight) this.optionHeight = height;
        }
        if (this.revealOption) {
            this.revealOption = false;
            this.template.querySelector('[role="option"].slds-has-focus')?.scrollIntoView?.({ block: 'nearest' });
        }
        if (this.focusFilter) {
            const key = this.focusFilter;
            this.focusFilter = undefined;
            this.template.querySelector('input[data-field="' + key + '"]')?.focus();
        }
        const start = this.refs?.start;
        if (start) start.style.setProperty('--c-history-page-inset', Math.max(0, Math.ceil(start.getBoundingClientRect().top + window.scrollY)) + 'px');
        // 操作失敗で新しく表示された通知だけにフォーカスする。
        if (this.focusNotice && this.refs?.notice) {
            // 再描画時に入力中のフォーカスを奪わない。
            this.focusNotice = false;
            // ブラウザーの自動スクロールと画面側の移動を重複させない。
            this.refs.notice.focus({ preventScroll: true });
            // 操作した画面の先頭と通知を表示する。
            scrollToScreenStart(this.refs.start);
        }
    }

    connectedCallback() {
        // 再接続時も権限と基準時刻を取り直す。
        this.startMonth();
    }

    disconnectedCallback() {
        // 未完了の取得・出力をすべて無効にする。
        this.invalidate();
    }

    invalidate() {
        // 以前の月・接続からの応答を識別する。
        this.generation++;
        this.resetOptions();
        this.countError = undefined;
        // 月変更・切断・権限失効時は調査対象と表示済みデータを破棄する。
        this.eventDraft = {};
        this.selectedLogin = undefined;
        this.clearEventSearch();
        // 開いている確認画面とページ取得を中断する。
        this.activeExport?.cancel();
        // 終了したモーダルへの参照を外す。
        this.activeExport = undefined;
        // 作成済みダウンロード URL を解放する。
        if (this.downloadUrl) URL.revokeObjectURL(this.downloadUrl);
        // 解放済み URL を再利用しない。
        this.downloadUrl = undefined;
    }

    fail(error, fallback, field) {
        // 未処理の Apex 例外は操作別の案内へ変換する。
        const message = getApexMessage(error, fallback);
        // 権限が失われた場合は、取得済みの画面や CSV を閉じる。
        if (message.includes('ログイン履歴の監視権限')) {
            // 以前の対象で開始した通信を無効にする。
            this.invalidate();
            // アクセス確認が済むまで履歴と出力操作を閉じる。
            this.labels = undefined;
            // 再確認できる状態で理由を表示する。
            this.accessError = message;
        } else {
            // 失敗した操作の領域にだけ案内を表示する。
            this[field] = message;
        }
        // 非表示のタブで失敗しても閲覧中の画面を移動しない。
        this.focusNotice = this.visibleError === message;
    }

    async startMonth() {
        // 表示対象の切替前に前回の要求を終了する。
        this.invalidate();
        // 対象月や接続が変わった後の応答を識別する。
        const generation = this.generation;
        // アクセス確認が済むまで履歴と出力操作を閉じる。
        this.labels = undefined;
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
            // 履歴の取得前に権限と列ラベルを取得する。
            const result = await initialize();
            // 切替済みの月には権限や項目名を反映しない。
            if (generation !== this.generation) return;
            // 項目の表示言語を実行ユーザーに合わせる。
            this.labels = result.labels;
            // 一覧の列と CSV の項目順を対応付ける。
            this.columns = [...columnsFor(result.labels), { type: 'action', typeAttributes: {
                rowActions: [{ label: 'このログインを調査', name: 'investigate' }]
            } }];
            // 月全体の検索の起点をサーバー時刻で固定する。
            this.cutoff = result.cutoff;
            // 選択中のタブに応じて分析も再取得する。
            if (this.tab === 'analysis') this.readAnalysis();
            this.openMonthlyEvents();
            // 初回一覧と分析の対象時刻を揃える。
            await this.applyFilters(this.cutoff);
        } catch (error) {
            // 対象月を開けなかった場合にのみ再読み込みを案内する。
            if (generation === this.generation) this.fail(error, 'ログイン履歴を開けませんでした。', 'accessError');
        }
    }

    moveMonth(event) {
        // 月が変わったら絞り込みとページ境界をリセットする。
        this.month = shiftMonth(this.month, Number(event.currentTarget.dataset.step));
        // 対象月の閲覧権限から確認する。
        this.startMonth();
    }

    get latestMonth() {
        // 未来の月への移動を止める。
        return this.month >= localTime(new Date()).slice(0, 7);
    }

    get previousDisabled() {
        return this.busy || this.pageNumber <= 1;
    }

    get nextDisabled() {
        return this.busy || !this.next;
    }

    get noRows() {
        // 成功した空結果に専用の案内を出す。
        return !this.rows.length;
    }

    get exportDisabled() {
        return this.busy || this.noRows || Boolean(this.error);
    }

    get monthHeading() {
        const [year, month] = this.month.split('-');
        const heading = year + '年' + Number(month) + '月';
        if (this.tab === 'investigation') {
            // 全ページが揃った月別イベントだけに確定件数を表示する。
            if (this.eventOverview && !this.eventBusy && !this.eventError && !this.eventCursor) {
                return heading + '（' + this.eventRows.length.toLocaleString('ja-JP') + '件）';
            }
            return heading;
        }
        const total = this.tab === 'analysis' && this.charts ? this.analysisCount : this.monthTotal;
        return total == null ? heading : heading + '（' + total.toLocaleString('ja-JP') + '件）';
    }

    get selectedDay() {
        return this.draft.day || '';
    }

    get selectedEventDay() {
        return this.eventDraft.day || '';
    }

    get dateOptions() {
        const end = new Date(shiftMonth(this.month, 1) + '-01T00:00:00Z');
        end.setUTCDate(0);
        const days = end.getUTCDate();
        return [{ label: 'すべて', value: '' }, ...Array.from({ length: days }, (_, index) => {
            const value = this.month + '-' + String(days - index).padStart(2, '0');
            return { label: value, value };
        })];
    }

    get hasPreviousPage() {
        return this.pageNumber > 1;
    }

    get rowNumberOffset() {
        return (this.pageNumber - 1) * 1000;
    }

    get pageSummary() {
        if (this.resultTotal == null) return this.pageNumber + ' ページ';
        const pages = Math.ceil(this.resultTotal / 1000);
        return pages < this.pageNumber + (this.next ? 1 : 0) ? this.pageNumber + ' ページ' : this.pageNumber + ' / ' + pages + 'ページ';
    }

    get hasHiddenRows() {
        return this.visibleRows.length < this.rows.length;
    }

    visibleRows = [];
    showMoreRows() {
        this.visibleRows = this.rows.slice(0, this.visibleRows.length + 50);
    }

    async readResultCount() {
        const generation = this.generation;
        const version = this.listVersion;
        const current = () => this.generation === generation && this.listVersion === version;
        this.countError = undefined;
        try {
            const request = searchRequest(this.month, this.applied, this.searchCutoff);
            const count = await countMatches({ request: JSON.stringify(request) });
            if (current()) {
                this.resultTotal = count;
                if (!Object.values(this.applied).some(Boolean)) this.monthTotal = count;
            }
        } catch (error) {
            if (current()) this.fail(error, '履歴の件数を取得できませんでした。', 'countError');
        }
    }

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

    async readOptions() {
        if (this.monthChoices || this.optionsLoading || !this.optionsCutoff) return;
        const version = this.optionsVersion;
        const current = () => this.optionsVersion === version;
        this.optionsLoading = true;
        this.optionsError = undefined;
        try {
            const groups = this.optionSeed?.groups || emptyFilterGroups();
            const request = { ...searchRequest(this.month, {}, this.optionsCutoff), ...this.optionSeed?.cursor };
            await this.visitPages(request, current, page => collectFilterValues(groups, page));
            if (current()) {
                this.monthChoices = sortedFilterValues(groups);
                this.matchOptions();
            }
        } catch (error) {
            if (current()) this.fail(error, '対象月の検索候補を取得できませんでした。', 'optionsError');
        } finally {
            if (current()) this.optionsLoading = false;
        }
    }

    get filterFields() {
        return filterControls(this.labels, this.draft, this.monthChoices, this.lookupField, this.lookupTerm, this.matches, this.optionIndex, this.optionStart, this.selectedUsername);
    }

    matchOptions() {
        const term = this.lookupTerm.trim().toLocaleLowerCase();
        this.matches = (this.monthChoices?.[this.lookupField] || []).filter(item => item.label.toLocaleLowerCase().includes(term) || item.value.toLocaleLowerCase().includes(term));
        this.optionIndex = -1;
        this.optionStart = 0;
        this.template.querySelector('[role="listbox"]')?.scrollTo?.(0, 0);
    }

    openLookup(event) {
        const key = event.currentTarget.dataset.field;
        if (this.draft[key] || this.lookupField === key) return;
        this.lookupField = key;
        this.lookupTerm = '';
        this.matchOptions();
        this.readOptions();
    }

    narrowOptions(event) {
        this.lookupTerm = event.target.value;
        this.matchOptions();
    }

    closeLookup() {
        this.lookupField = undefined;
        this.lookupTerm = '';
        this.matches = [];
        this.optionIndex = -1;
        this.optionStart = 0;
    }

    leaveLookup(event) {
        if (!event.currentTarget.contains(event.relatedTarget)) this.closeLookup();
    }

    keepLookupFocus(event) {
        event.preventDefault();
    }

    chooseOption(event) {
        this.applyChoice(event.currentTarget.dataset.value);
    }

    applyChoice(value) {
        if (!this.matches.some(item => item.value === value)) return;
        if (this.lookupField === 'userId') this.selectedUsername = this.matches.find(item => item.value === value).label;
        this.draft = { ...this.draft, [this.lookupField]: value };
        this.closeLookup();
    }

    clearChoice(event) {
        const key = event.currentTarget.dataset.field;
        this.draft = { ...this.draft, [key]: null };
        this.focusFilter = key;
        this.closeLookup();
    }

    keyLookup(event) {
        if (event.isComposing) return;
        if (event.currentTarget.readOnly) {
            if (['Backspace', 'Delete'].includes(event.key)) this.clearChoice(event);
            return;
        }
        if (event.key === 'Escape') this.closeLookup();
        if (event.key === 'Enter' && this.optionIndex >= 0) {
            event.preventDefault();
            this.applyChoice(this.matches[this.optionIndex].value);
        }
        if (!['ArrowUp', 'ArrowDown'].includes(event.key)) return;
        event.preventDefault();
        this.openLookup(event);
        if (!this.matches.length) return;
        const next = event.key === 'ArrowDown' ? this.optionIndex + 1 : (this.optionIndex < 0 ? this.matches.length - 1 : this.optionIndex - 1);
        this.optionIndex = Math.max(0, Math.min(this.matches.length - 1, next));
        if (this.optionIndex < this.optionStart || this.optionIndex >= this.optionStart + 30) {
            this.optionStart = Math.min(this.optionIndex, Math.max(0, this.matches.length - 30));
        }
        this.revealOption = true;
    }

    get optionsUnavailable() { return !this.optionsCutoff; }
    get lookupEmpty() { return Boolean(this.monthChoices) && !this.matches.length; }
    get beforeOptions() { return 'height:' + this.optionStart * (this.optionHeight || 0) + 'px'; }
    get afterOptions() { return 'height:' + Math.max(0, this.matches.length - this.optionStart - 30) * (this.optionHeight || 0) + 'px'; }

    scrollOptions(event) {
        if (!this.optionHeight) return;
        this.optionStart = Math.min(Math.max(0, this.matches.length - 30),
            Math.max(0, Math.floor(event.currentTarget.scrollTop / this.optionHeight) - 3));
    }

    changeFilter(event) {
        this.draft = { ...this.draft, day: event.detail.value };
    }

    search() {
        // 手動での再検索は最初のページ取得時の組織時刻を使う。
        this.applyFilters(null);
    }

    async applyFilters(cutoff) {
        // 分析からの移動は集計と同じ時刻を使う。
        this.searchCutoff = cutoff;
        // 編集後の値で進行中の検索条件が変わらないようにする。
        this.applied = { ...this.draft };
        const captions = { day: '日付', ...filterCaptions(this.labels) };
        this.appliedLabels = Object.entries(this.applied).filter(([, value]) => value).map(([key, value]) =>
            captions[key] + '：' + filterLabel(key, value, this.selectedUsername)).join(' / ');
        // 別条件の開始位置を破棄する。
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
        // 確定した条件で最初の履歴を取得する。
        await this.readPage(1);
    }

    movePage(event) {
        // 表示に成功するまで現在のページ番号を維持する。
        this.readPage(this.pageNumber + Number(event.currentTarget.dataset.step));
    }

    retryPage() {
        // 失敗した境界から同じページを読み直す。
        this.readPage(this.failedPage);
    }

    // 対象月の LoginEvent に限定して検索する。
    eventDraft = {};
    eventRows = [];
    eventVersion = 0;
    eventBusy = false;
    eventColumns = EVENT_COLUMNS;
    eventRequest;
    eventCursor;
    eventError;
    eventInputError;
    eventOverview = false;

    get showHistoryExport() {
        return this.labels && this.tab !== 'investigation';
    }

    get eventTextFields() {
        return EVENT_COLUMNS.slice(1).map(({ fieldName, label }) => {
            const key = fieldName[0].toLowerCase() + fieldName.slice(1);
            return { key, label, value: this.eventDraft[key] || '' };
        });
    }

    get relatedHistory() {
        return this.eventRequest?.eventFilter.loginHistoryId;
    }

    get noEvents() {
        return this.eventRequest && !this.eventBusy && !this.eventError && !this.eventRows.length;
    }

    get eventActionLabel() {
        return this.eventError ? '再試行' : '続きを表示';
    }

    get moreEvents() {
        return !this.eventBusy && (this.eventCursor || (this.eventError && this.eventRequest));
    }

    changeEventFilter(event) {
        // 入力中の変更で進行中の照合条件を書き換えない。
        this.eventInputError = undefined;
        this.eventDraft = { ...this.eventDraft, [event.currentTarget.dataset.eventField]: event.detail?.value ?? event.target.value };
    }

    searchEvents() {
        // キーの内部は変更せず入力時の前後空白だけを除く。
        const filters = Object.fromEntries(Object.entries(this.eventDraft)
            .filter(([, value]) => value?.trim())
            .map(([key, value]) => [key, value.trim()]));
        if (!Object.keys(filters).length) {
            this.fail(null, '検索条件を1つ以上指定してください。', 'eventInputError');
            return;
        }
        this.selectedLogin = undefined;
        this.beginInvestigation(filters);
    }

    investigateRow(event) {
        // 一覧で選んだ履歴に紐づくイベントに限定する。
        this.eventDraft = {};
        this.tab = 'investigation';
        this.selectedLogin = event.detail.row;
        this.beginInvestigation({ loginHistoryId: this.selectedLogin.Id });
    }

    get canSearchNearby() {
        return this.relatedHistory && this.selectedLogin?.SourceIp && this.selectedLogin?.loginInstant;
    }

    get nearbySearch() {
        return this.eventRequest?.eventFilter.nearTime;
    }

    get eventEmptyTitle() {
        if (this.eventOverview) return 'この月に記録されたログインイベントはありません。';
        if (this.relatedHistory) return '選択した履歴IDに紐づくログインイベントはありません。';
        if (this.nearbySearch) return '同じユーザー・IPの前後1分に候補はありません。';
        return '該当するログインイベントはありません。';
    }

    get showEventFilterHint() {
        return !this.eventOverview && !this.relatedHistory && !this.nearbySearch;
    }

    searchNearby() {
        const { SourceIp, UserId, loginInstant } = this.selectedLogin;
        this.beginInvestigation({ sourceIp: SourceIp, userId: UserId, nearTime: loginInstant });
    }

    clearEventSearch() {
        // 遅れて届く前回の応答と、その検索の再試行・ページ境界を無効にする。
        this.eventVersion++;
        this.eventRequest = undefined;
        this.eventOverview = false;
        this.eventInputError = undefined;
        this.eventRows = [];
        this.eventCursor = undefined;
        this.eventError = undefined;
        this.eventBusy = false;
    }

    openMonthlyEvents() {
        if (this.tab === 'investigation' && this.labels && !this.eventRequest) this.beginInvestigation();
    }

    beginInvestigation(filters) {
        this.clearEventSearch();
        this.eventOverview = !filters;
        const { day, sourceIp, userId, ...eventFilter } = filters || {};
        this.eventRequest = searchRequest(this.month, { day, sourceIp, userId, eventFilter }, null);
        this.readEvents();
    }

    async readEvents() {
        if (this.eventBusy || !this.eventRequest) return;
        const version = this.eventVersion;
        this.eventBusy = true;
        this.eventError = undefined;
        try {
            await this.readNextEventBatch(version);
        } catch (error) {
            if (version === this.eventVersion) {
                // 権限・照会エラーを0件として扱わない。
                this.fail(error, 'ログインイベントを取得できませんでした。再試行してください。', 'eventError');
            }
        } finally {
            if (version === this.eventVersion) this.eventBusy = false;
        }
    }

    // 空の照合ページは通過し、次の一致行または終端まで取得する。
    async readNextEventBatch(version) {
        const eventFilter = { ...this.eventRequest.eventFilter, ...this.eventCursor };
        const page = await searchLoginEvents({ request: JSON.stringify({ ...this.eventRequest, eventFilter }) });
        // 対象月の変更や再検索より遅く届いた応答は破棄する。
        if (version !== this.eventVersion) return;
        // 以降のページでも初回照会の上限時刻を維持する。
        this.eventRequest = { ...this.eventRequest, cutoff: page.cutoff };
        // 再試行では未処理の境界から再開する。
        this.eventCursor = page.eventIdentifier ? { eventIdentifier: page.eventIdentifier, eventTime: page.nextTime } : undefined;
        if (page.events.length) {
            this.eventRows = [...this.eventRows, ...page.events];
        } else if (this.eventCursor) {
            await this.readNextEventBatch(version);
        }
    }

    async readPage(number) {
        // 対象月や接続が変わった後の応答を識別する。
        const generation = this.generation;
        // 同じ月で重なった検索を区別する。
        const version = ++this.listVersion;
        // 最新の一覧要求だけを反映対象にする。
        const current = () => generation === this.generation && version === this.listVersion;
        // 完了までページ移動を無効にする。
        this.downloadError = undefined;
        this.busy = true;
        // 前回の失敗を読み込み表示へ切り替える。
        this.error = undefined;
        try {
            // 日時と ID の組で同一時刻のレコードも順序を維持する。
            const request = { ...searchRequest(this.month, this.applied, this.searchCutoff), ...this.boundaries[number - 1] };
            // 表示列の照合時は一致行が表示件数に達するまで照合する。
            const page = needsRecordMatch(request) ? await this.readMatchingPage(request, current) : await this.loadHistoryPage(request, current);
            // 無効になった要求を後続処理へ引き継がない。
            if (!current()) return;
            // 次ページと出力も初回と同じ上限に固定する。
            this.searchCutoff = page.cutoff;
            // 参照先の名前と現地時刻を一覧に表示する。
            this.rows = displayRows(page);
            this.visibleRows = this.rows.slice(0, 50);
            if (number === 1) {
                const unfiltered = !Object.values(this.applied).some(Boolean);
                if (this.optionsCutoff !== page.cutoff) this.resetOptions();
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
            // 続きがある場合にだけ境界を保存する。
            this.next = page.nextId ? { nextId: page.nextId, nextTime: page.nextTime } : undefined;
            // 戻った後も同じ順序でページ移動できるようにする。
            this.boundaries[number] = this.next;
            if (!this.next) {
                this.resultTotal = this.rowNumberOffset + this.rows.length;
            } else if (this.resultTotal == null && !needsRecordMatch(request)) {
                this.readResultCount();
            }
            if (this.resultTotal != null && !Object.values(this.applied).some(Boolean)) this.monthTotal = this.resultTotal;
        } catch (error) {
            // 古い検索のエラーで現在の一覧を隠さない。
            if (current()) {
                // 次ページの取得失敗時も同じ境界で再開する。
                this.failedPage = number;
                this.fail(error, '履歴を取得できませんでした。再試行してください。', 'error');
            }
        } finally {
            // 新しい検索のロックを解除しない。
            if (current()) this.busy = false;
        }
    }

    // 一致行が少なくても表示ページを一致行で満たし、次の一致行がある場合だけ次へ進める。
    async readMatchingPage(request, current) {
        // 表示に必要な件数だけを組み立てる。
        const result = { records: [], usernames: {}, cutoff: request.cutoff };
        // 空の照合ページも越えて続きを調べる。
        await this.visitPages(request, current, page => {
            // 初回の明細取得で決まった時刻を維持する。
            result.cutoff = page.cutoff;
            // 表示上限を超えた一致行を先読みとして扱う。
            const remaining = 1000 - result.records.length;
            // 現在の表示ページに収まる行だけを保持する。
            for (const row of page.records.slice(0, remaining)) {
                // 元の日時・ID 順に一致行を追加する。
                result.records.push(row);
                // 表示行に関係する参照先だけを残す。
                result.usernames[row.UserId] = page.usernames[row.UserId];
            }
            // 次の一致行が実在する場合に次ページを許可する。
            if (page.records.length > remaining) {
                // 表示末尾の直後から照合を再開する。
                const last = result.records[result.records.length - 1];
                // 同一時刻の後続レコードを区別する。
                result.nextId = last.Id;
                // 日時をページ境界に含める。
                result.nextTime = last.LoginTime;
                // 続きの存在を確認できたら先読みを終了する。
                return false;
            }
            // 次の一致行または元データの終端まで探索する。
            return true;
        });
        // 該当件数と境界を確定した表示ページを返す。
        return result;
    }

    activateTab(event) {
        // 月移動後も利用中のタブを維持する。
        this.tab = event.target.value;
        this.closeLookup();
        this.openMonthlyEvents();
        // 月全体の分析は利用されたときだけ取得する。
        if (this.tab === 'analysis' && !this.charts && !this.analyzing && this.labels) this.readAnalysis();
    }

    get analysisTimestamp() {
        return this.analysisCutoff ? localTime(new Date(this.analysisCutoff)).replace(/-/g, '/') : '';
    }

    async readAnalysis() {
        // 対象月や接続が変わった後の応答を識別する。
        const generation = this.generation;
        // 再試行前の分析結果と区別する。
        const version = ++this.analysisVersion;
        // 現在の月で開始した最新の分析だけを表示する。
        const current = () => generation === this.generation && version === this.analysisVersion;
        // 完了まで重複した集計を防ぐ。
        this.downloadError = undefined;
        this.analyzing = true;
        // 前回の分析結果に関するエラーを取り下げる。
        this.chartError = undefined;
        try {
            // 応答の逆転や離脱後に未完成の集計を表示しない。
            const totals = { day: new Map(), userId: new Map(), loginType: new Map(), status: new Map() };
            // 集計には検索欄の絞り込みを適用しない。
            this.analysisCutoff = this.searchCutoff || this.cutoff;
            this.analysisCount = 0;
            const request = { ...searchRequest(this.month, {}, this.analysisCutoff), analysis: true };
            // ページを消費するたびに分類別件数へ加算する。
            await this.visitPages(request, current, page => {
                addToGroups(totals, page);
                this.analysisCount += page.records.length;
            });
            // 無効になった要求を後続処理へ引き継がない。
            if (!current()) return;
            // 対象月の全ページを取得できてからグラフを表示する。
            this.charts = chartGroups(totals, this.labels);
        } catch (error) {
            // 分析が失敗した場合に再試行操作を表示する。
            if (current()) this.fail(error, '分析を取得できませんでした。', 'chartError');
        } finally {
            // 以前の取得完了で再試行中の表示を消さない。
            if (current()) this.analyzing = false;
        }
    }

    // 月全体をメモリに保持せず、現在のページを消費してから次の境界を取得する。
    async loadHistoryPage(request, current) {
        const args = { request: JSON.stringify(request) };
        try {
            return await load(args);
        } catch (error) {
            if (!current() || ![0, 502, 503, 504].includes(error?.status)) throw error;
            return load(args);
        }
    }

    async visitPages(request, current, consume) {
        // 無効になった要求を後続処理へ引き継がない。
        if (!current()) return;
        // 現在の境界に対応する履歴を取得する。
        const page = await this.loadHistoryPage(request, current);
        // 無効になった要求を後続処理へ引き継がない。
        if (!current()) return;
        // 一覧・分析・出力ごとの完了条件を確認する。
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

    selectFilter(event) {
        // 集計に含まれる履歴だけを同じ月・基準時刻で開く。
        this.draft = { ...event.detail };
        if (this.draft.userId) this.selectedUsername = this.charts.find(group => group.key === 'userId')?.rows.find(row => row.filter?.userId === this.draft.userId)?.label;
        // 棒で選んだ条件の履歴を開く。
        this.tab = 'list';
        // 集計に使った基準時刻で明細を取得する。
        this.applyFilters(this.analysisCutoff);
    }

    async openExport(event) {
        // すでに開いている出力確認を二重に開始しない。
        if (this.activeExport) return;
        // 選んだ操作から対象月・検索結果・全期間を判別する。
        const period = event.currentTarget.dataset.period || event.detail.value;
        // 新しい出力では前回の通知を取り下げる。
        this.downloadError = undefined;
        // モーダルに離脱と権限失効を伝える。
        const ownerSignal = loginHistoryExportSignal();
        // 出力の終了まで新しい要求を抑止する。
        this.activeExport = ownerSignal;
        // 再試行でも同じ範囲と基準時刻で出力する。
        const request = period === 'all' ? { allHistory: true } :
            searchRequest(this.month, period === 'results' ? this.applied : {}, period === 'results' ? this.searchCutoff : null);
        // 再試行でも元の対象月と出力日時を保つ。
        const fileName = csvFilename(period, this.month, new Date());
        // モーダルが正常終了した場合だけ保存する。
        let blob;
        try {
            // 権限が失われた場合は確認画面からも履歴表示を閉じる。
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
                    if (!needsRecordMatch(request)) return { count: await countMatches({ request: JSON.stringify(request) }) };
                    // 再試行時は先頭から件数を計算する。
                    let count = 0;
                    // 表示列の照合時は軽量な列だけを取得して照合する。
                    await this.visitPages({ ...request, analysis: true }, current, page => {
                        // このページで一致した件数を加算する。
                        count += page.records.length;
                    });
                    // 出力前の確定件数をモーダルへ返す。
                    return { count };
                }),
                buildFile: (selection, current, progress) => guarded(async () => {
                    // 再試行では先頭ページから BOM 付きの CSV を組み直す。
                    request.cutoff ??= (await initialize()).cutoff;
                    if (!current()) return;
                    const fields = historyFields(this.labels);
                    const parts = ['\uFEFF', csvLine(this.labels, fields)];
                    // 再試行時は先頭から件数を計算する。
                    let count = 0;
                    // 空の照合ページも越えて続きを調べる。
                    await this.visitPages(request, current, page => {
                        // ページを CSV に変換して元の明細を解放する。
                        parts.push(displayRows(page).map(row => csvLine(row, fields)).join(''));
                        // このページで一致した件数を加算する。
                        count += page.records.length;
                        // 完了した行数をモーダルに通知する。
                        progress(count);
                    });
                    // 無効になった要求を後続処理へ引き継がない。
                    if (!current()) return;
                    // 確認時点と一致しない結果はファイルとして保存しない。
                    if (selection && selection.count !== count) throw new ScreenInputError('件数が変わりました。再検索してください。');
                    // 全ページの取得完了後にダウンロード用のファイルを作る。
                    blob = new Blob(parts, { type: 'application/octet-stream' });
                })
            });
            // 出力確認が正常に完了し、画面が有効な場合だけ保存する。
            if (confirmed && blob && !ownerSignal.aborted) {
                if (this.downloadUrl) URL.revokeObjectURL(this.downloadUrl);
                // 完了した CSV をブラウザーの保存先にする。
                this.downloadUrl = URL.createObjectURL(blob);
                // 現在の画面に属する保存リンクを利用する。
                const link = this.template.querySelector('a[data-download]');
                // 生成済みのファイルを保存対象にする。
                link.href = this.downloadUrl;
                // 対象範囲とミリ秒を含む名前で保存する。
                link.download = fileName;
                // 利用者のブラウザーでダウンロードを開始する。
                link.click();
            }
        } catch (error) {
            // 中断された操作は失敗として表示しない。
            if (!ownerSignal.aborted) this.fail(error, 'CSVを出力できませんでした。もう一度お試しください。', 'downloadError');
        } finally {
            // 現在の出力が終わったときだけ次の操作を許可する。
            if (this.activeExport === ownerSignal) this.activeExport = undefined;
        }
    }
}
