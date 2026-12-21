import { LightningElement } from 'lwc';
import initialize from '@salesforce/apex/LoginHistoryExplorerController.initialize';
import load from '@salesforce/apex/LoginHistoryExplorerController.load';
import countMatches from '@salesforce/apex/LoginHistoryExplorerController.countMatches';
import ExportModal from 'c/csvExportModal';
import {
    DatatablePreferences,
    errorNoticePreview,
    getApexMessage,
    ScreenInputError,
    scrollToScreenStart
} from 'c/salesforceApiUtils';
import {
    addToGroups,
    chartGroups,
    columnsFor,
    collectFilterValues,
    emptyFilterGroups,
    filterControls,
    filterCaptions,
    filterLabel,
    historyLabels,
    historyFields,
    needsRecordMatch,
    sortedFilterValues,
    loginHistoryExportSignal,
    csvFilename,
    csvLine,
    displayRow,
    localTime,
    searchRequest,
    shiftMonth
} from './loginHistoryExplorerLogic';

/**
 * ログイン履歴エクスプローラー
 */
export default class LoginHistoryExplorer extends DatatablePreferences(LightningElement) {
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
        // 見出しの未取得を判定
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
        return (
            'slds-input_faux slds-combobox__input slds-combobox__input-value' +
            (this.optionsUnavailable ? ' slds-is-disabled' : '')
        );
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
        // 現在のタブに関係するエラーを優先表示
        return (
            this.accessError ||
            this.downloadError ||
            (this.tab === 'analysis' ? this.chartError : this.error || this.countError || this.optionsError)
        );
    }

    /**
     * 一覧取得の再試行ボタンの表示判定
     */
    get showListRetry() {
        // 一覧の取得失敗時に再試行を許可
        return !this.downloadError && this.tab === 'list' && this.error && !this.busy;
    }

    /**
     * 分析再取得ボタンの表示判定
     */
    get showAnalysisRetry() {
        // 分析の失敗時に再集計を許可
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
        // 開いている候補リストの位置を調整
        if (this.lookupField) {
            // 候補の実際の行高を測定
            const height = this.template.querySelector('[role="option"]')?.getBoundingClientRect().height;
            // 行高の変化を仮想スクロールに反映
            if (height && height !== this.optionHeight)
                // 実測した候補行の高さをスクロール位置の算出に使用
                this.optionHeight = height;
        }
        // キーで選んだ候補を表示範囲へ移動
        if (this.revealOption) {
            // 次の描画での再移動を防止
            this.revealOption = false;
            // キーボードで移動した候補が見える範囲までスクロール
            this.template.querySelector('[role="option"].slds-has-focus')?.scrollIntoView?.({ block: 'nearest' });
        }
        // 解除した条件にフォーカスを戻す
        if (this.focusFilter) {
            // 対象の入力欄を特定
            const key = this.focusFilter;
            // フォーカス要求を消費
            this.focusFilter = undefined;
            // 描画後の入力欄へフォーカスを復元
            this.template.querySelector('[role="combobox"][data-field="' + key + '"]')?.focus();
        }
        // 画面内の残り高さに合わせて表の表示領域を調整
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
        // 画面先頭の案内を取得
        const main = this.refs?.start;
        // 非表示の案内への移動を回避
        if (!main?.getClientRects().length)
            // 非表示の表では余白を再計算しない
            return;
        // ページのスクロール量を除いて本文の開始位置を求める。
        const inset = Math.max(0, Math.ceil(main.getBoundingClientRect().top + window.scrollY));
        // ページ上部の占有分を表の高さ計算に反映
        main.style.setProperty('--c-table-page-inset', inset + 'px');
    };

    /**
     * 接続時の初期化
     */
    connectedCallback() {
        // ブラウザのサイズ変更に合わせて表の高さを調整
        window.addEventListener('resize', this.fitTableViewport);
        // 再接続時も権限と基準時刻を取り直す。
        this.startMonth();
    }

    /**
     * 切断時の後処理
     */
    disconnectedCallback() {
        // 離脱後に表の高さを再計算しないよう監視を解除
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
        // 件数の取得状態を解除
        this.counting = false;
        // 離脱前の候補や検索語を破棄
        this.resetOptions();
        // 前回の件数エラーを消去
        this.countError = undefined;
        // 開いている確認画面とページ取得を中断
        this.activeExport?.cancel();
        // 終了したモーダルへの参照を外す。
        this.activeExport = undefined;
        // 作成済みダウンロード URL を解放
        if (this.downloadUrl)
            // 保存用に確保したファイルの参照を解放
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
            // 古い条件ラベルを破棄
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
        // 対象月の合計を未確定に戻す
        this.monthTotal = undefined;
        // 次の検索で基準時刻を更新
        this.searchCutoff = undefined;
        // 選択したログイン名を解除
        this.selectedUsername = undefined;
        // 新しい月の集計を開始できるようにする。
        this.analyzing = false;
        // 再確認中は以前の権限エラーを取り下げる。
        this.accessError = undefined;
        // 前の月の通知は新しい検索に持ち越さない。
        this.error = undefined;
        // 出力エラーを消去
        this.downloadError = undefined;
        // 前回の通知への移動を解除
        this.focusNotice = false;
        // 前回の分析結果に関するエラーを取り下げる。
        this.chartError = undefined;
        // 日付を含む入力条件は月を越えて引き継がない。
        this.draft = {};
        // 初期表示では対象月の全履歴を対象にする。
        this.applied = {};
        // 別の検索条件で得た行を表示しない。
        this.rows = [];
        // 前回の表示行を破棄
        this.visibleRows = [];
        // 初期取得の失敗時にアクセス確認の案内を表示
        try {
            // 履歴の取得前に権限と列ラベルを取得
            const result = await initialize();
            // 切替済みの月には権限や項目名を反映しない。
            if (generation !== this.generation)
                // 切り替え前の対象月の応答を破棄
                return;
            // 項目の表示言語を実行ユーザーに合わせる。
            this.labels = historyLabels(result.labels);
            // 取得した見出しを条件名に使用
            this.filterLabels = this.labels;
            // 一覧の列と CSV の項目順を対応付ける。
            this.columns = columnsFor(this.labels);
            // 月全体の検索の起点をサーバー時刻で固定
            this.cutoff = result.cutoff;
            // 選択中のタブに応じて分析も再取得
            if (this.tab === 'analysis')
                // 現在の対象月で分析表示を更新
                this.readAnalysis();
            // 初回一覧と分析の対象時刻を揃える。
            await this.applyFilters(this.cutoff);
        } catch (error) {
            // 対象月を開けなかった場合にのみ再読み込みを案内する。
            if (generation === this.generation)
                // 履歴を表示できない理由をアクセス欄に反映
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
     * 明細が0件で月間件数だけを再取得できる状態
     */
    get showEmptyCountRetry() {
        // 明細の取得失敗や別の通知には件数の再取得を表示しない
        return (
            this.tab === 'list' &&
            !this.busy &&
            this.noRows &&
            this.resultTotal === 0 &&
            !this.accessError &&
            !this.downloadError &&
            !this.error &&
            Boolean(this.countError)
        );
    }

    /**
     * 選択中のタブで取得が完了した場合の0件案内
     */
    get emptyMessage() {
        // 条件の表示に必要な状態を確認
        if (!this.filterLabels || this.checkingAccess || (this.visibleError && !this.showEmptyCountRetry))
            // 準備中やエラー時は該当なしの案内を保留
            return '';
        // 分析タブの表示を判定
        if (this.tab === 'analysis')
            // 分析が完了して対象月に履歴がなければ月の変更を案内
            return !this.analyzing && this.charts && !this.analysisCount
                ? 'この月のログイン履歴はありません。対象月を変更してください。'
                : '';
        // 取得完了後に該当なしを案内
        return !this.busy && this.noRows
            ? '該当するログイン履歴はありません。対象月または検索条件を変更してください。'
            : '';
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
        // 未取得や空の一覧からの操作を制限
        return this.busy || this.noRows || Boolean(this.error);
    }

    /**
     * 対象月の見出し
     */
    get monthHeading() {
        // 対象月から年と月を分離
        const [year, month] = this.month.split('-');
        // 日本語の月見出しを構成
        const heading = year + '年' + Number(month) + '月';
        // 表示中のタブに対応する合計を選択
        const total = this.tab === 'analysis' && this.charts ? this.analysisCount : this.monthTotal;
        // 確定済みの件数だけを見出しに併記
        return total == null ? heading : heading + '（' + total.toLocaleString('ja-JP') + '件）';
    }

    /**
     * 選択中の日付
     */
    get selectedDay() {
        // 日付未指定は全日を選択
        return this.draft.day || '';
    }

    /**
     * 日付の選択肢
     */
    get dateOptions() {
        // 翌月初日から月末を算出
        const end = new Date(shiftMonth(this.month, 1) + '-01T00:00:00Z');
        // 翌月の前日から対象月の末日を算出
        end.setUTCDate(0);
        // 対象月の日数を取得
        const days = end.getUTCDate();
        // 全日と日別の選択肢を降順に構成
        return [
            { label: 'すべて', value: '' },
            ...Array.from({ length: days }, (_, index) => {
                // 月末からの日付を検索形式に変換
                const value = this.month + '-' + String(days - index).padStart(2, '0');
                // 画面と検索で同じ日付を使用
                return { label: value, value };
            })
        ];
    }

    /**
     * 前ページの有無
     */
    get hasPreviousPage() {
        // 前ページの有無を判定
        return this.pageNumber > 1;
    }

    /**
     * 現在のページの行番号の開始位置
     */
    get rowNumberOffset() {
        // 現在ページの先頭までの行数を計算
        return (this.pageNumber - 1) * 1000;
    }

    /**
     * 現在のページの表示範囲
     */
    get pageSummary() {
        // 総件数が不明なら総ページ数を省略
        if (this.resultTotal == null)
            // 現在位置をページ番号として表示
            return this.pageNumber + ' ページ';
        // 端数を含めた総ページ数を計算
        const pages = Math.ceil(this.resultTotal / 1000);
        // 次ページ情報と矛盾する総数を非表示
        return pages < this.pageNumber + (this.next ? 1 : 0)
            ? this.pageNumber + ' ページ'
            : this.pageNumber + ' / ' + pages + 'ページ';
    }

    /**
     * 未表示の行の有無
     */
    get hasHiddenRows() {
        // 未表示の取得行が残っているか確認
        return this.visibleRows.length < this.rows.length;
    }

    // 取得前は表に明細を表示しない
    visibleRows = [];
    /**
     * 続きの行の表示
     */
    showMoreRows() {
        // スクロールに合わせて表示行を追加
        this.visibleRows = this.rows.slice(0, this.visibleRows.length + 50);
    }

    /**
     * 検索条件に一致する履歴件数の取得
     */
    async readResultCount() {
        // 一覧表示後も同じ検索の件数取得が終わるまで表示を継続する。
        this.counting = true;
        // 画面の再接続前の応答を識別
        const generation = this.generation;
        // 検索条件の切り替えを検知
        const version = this.listVersion;
        /**
         * 処理開始時の状態が現在も有効かを判定する
         */
        const current = () => this.generation === generation && this.listVersion === version;
        // 件数の再照会前にエラーを解除
        this.countError = undefined;
        // 一覧の取得と独立して件数の失敗を処理
        try {
            // 一覧の検索条件からページ境界を除いて件数を照会
            const request = searchRequest(this.month, this.applied, this.searchCutoff);
            // Apexで照合する列は最終ページで検索結果件数を確定
            if (this.resultTotal == null && !needsRecordMatch(request)) {
                // ページ境界を除いた検索条件で集計
                const count = await countMatches({ request: JSON.stringify(request) });
                // 後続の検索へ反映しない
                if (!current()) return;
                // 一覧の総ページ数へ反映
                this.resultTotal = count;
                // 未絞り込みの結果は月間件数にも利用
                if (!Object.values(this.applied).some(Boolean)) this.monthTotal = count;
            }
            // 基準時刻が変わった絞り込み検索では月全体を別途集計
            if (this.monthTotal == null && Object.values(this.applied).some(Boolean)) {
                // 一覧と同じ組織時刻で対象月を固定
                const monthRequest = searchRequest(this.month, {}, this.searchCutoff);
                // 遅れて届いた旧条件の件数を破棄
                const total = await countMatches({ request: JSON.stringify(monthRequest) });
                if (current()) this.monthTotal = total;
            }
        } catch (error) {
            // 古い照会による画面更新を防止
            if (current())
                // 一覧を維持し件数欄だけに再試行を案内
                this.fail(error, '履歴の件数を取得できませんでした。もう一度お試しください。', 'countError');
        } finally {
            // 以前の検索の応答で新しい検索の表示を解除しない。
            if (current())
                // 件数の取得終了を表示に反映
                this.counting = false;
        }
    }

    // 件数照会の重複を防止
    counting = false;
    // 対象月全体の件数を絞り込み結果と分離
    monthTotal;
    // 月間件数を取得した一覧の基準時刻
    monthTotalCutoff;
    // 確定した検索条件に一致する件数
    resultTotal;
    // 件数だけ取得できなかった場合の案内
    countError;
    // 月内の候補を入力欄間で再利用
    monthChoices;
    // 現在候補を表示している絞り込み項目
    lookupField;
    // 候補の取得中に増えた履歴を除く基準時刻
    optionsCutoff;
    // 候補検索に限定した再試行の案内
    optionsError;
    // 候補の読み込み中は同じ照会を抑止
    optionsLoading = false;
    // 行の実測前はスクロール位置の算出を保留
    optionHeight = 0;
    // 選択したユーザーのIDに対応する表示名
    selectedUsername;
    // 分析で読み込んだ履歴の累計
    analysisCount = 0;
    // 分析対象を固定する上限時刻
    analysisCutoff;
    // CSV保存に関する失敗を一覧と分けて表示
    downloadError;
    // 検索条件変更前の候補応答を識別
    optionsVersion = 0;
    // 選択確定前の候補検索語
    lookupTerm = '';
    // 検索語に一致する選択候補
    matches = [];
    // キー操作前は候補を未選択に設定
    optionIndex = -1;
    // 初回は先頭候補から描画
    optionStart = 0;

    /**
     * 候補一覧の初期化
     */
    resetOptions() {
        // 更新前の候補応答を無効化
        this.optionsVersion++;
        // 入力欄への移動要求を解除
        this.focusFilter = undefined;
        // 候補の再表示要求を解除
        this.revealOption = false;
        // 候補取得の基準時刻を破棄
        this.optionsCutoff = undefined;
        // 途中まで集めた候補を破棄
        this.optionSeed = undefined;
        // 候補取得中の表示を解除
        this.optionsLoading = false;
        // 前回の候補エラーを消去
        this.optionsError = undefined;
        // 月別の候補を無効化
        this.monthChoices = undefined;
        // 候補を閉じて入力欄の選択状態を解除
        this.closeLookup();
    }

    /**
     * 対象月の絞り込み候補の取得
     */
    async readOptions() {
        // 取得済みや重複した候補照会を回避
        if (this.monthChoices || this.optionsLoading || !this.optionsCutoff)
            // 候補の二重取得や基準時刻なしの照会を防止
            return;
        // 対象月変更前の要求を識別
        const version = this.optionsVersion;
        /**
         * 処理開始時の状態が現在も有効かを判定する
         */
        const current = () => this.optionsVersion === version;
        // 候補の重複取得を防止
        this.optionsLoading = true;
        // 再試行前に候補のエラーを解除
        this.optionsError = undefined;
        // ページ途中の失敗では不完全な候補を確定しない
        try {
            // 一覧で収集済みの候補を再利用
            const groups = this.optionSeed?.groups || emptyFilterGroups();
            // 未取得の履歴から候補収集を再開
            const request = { ...searchRequest(this.month, {}, this.optionsCutoff), ...this.optionSeed?.cursor };
            // 月内の各ページから絞り込み値を収集
            await this.visitPages(request, current, (page) => collectFilterValues(groups, page));
            // 現在の月の候補だけを採用
            if (current()) {
                // 候補を表示順に確定
                this.monthChoices = sortedFilterValues(groups);
                // 収集途中の候補を解放
                this.optionSeed = undefined;
                // 入力した検索語で候補を絞り込み
                this.matchOptions();
            }
        } catch (error) {
            // 現在の照会だけに結果を反映
            if (current())
                // 月内の候補を取得できなかった理由を表示
                this.fail(error, '対象月の検索候補を取得できませんでした。もう一度お試しください。', 'optionsError');
        } finally {
            // 最新の要求だけが取得状態を解除
            if (current())
                // 候補の読み込み表示を終了
                this.optionsLoading = false;
        }
    }

    /**
     * 絞り込み項目の表示定義
     */
    get filterFields() {
        // 編集中の値と候補から検索欄を構成
        return filterControls(
            this.filterLabels,
            this.draft,
            this.monthChoices,
            this.lookupField,
            this.lookupTerm,
            this.matches,
            this.optionIndex,
            this.optionStart,
            this.selectedUsername
        );
    }

    /**
     * 検索語に一致する絞り込み候補
     */
    matchOptions() {
        // 入力の前後空白と大文字小文字の差を吸収
        const term = this.lookupTerm.trim().toLocaleLowerCase();
        // 選択中の項目の候補を入力語で絞り込み
        this.matches = (this.monthChoices?.[this.lookupField] || []).filter(
            (item) =>
                item.label.toLocaleLowerCase().includes(term) ||
                item.code?.toLocaleLowerCase().includes(term) ||
                item.value.toLocaleLowerCase().includes(term)
        );
        // 候補の選択位置を解除
        this.optionIndex = -1;
        // 絞り込み結果の先頭から表示
        this.optionStart = 0;
        // 絞り込み後の候補を先頭から表示
        this.template.querySelector('[role="listbox"]')?.scrollTo?.(0, 0);
    }

    /**
     * 絞り込み候補の表示
     */
    openLookup(event) {
        // 操作した検索項目を特定
        const key = event.currentTarget.dataset.field;
        // 選択済みや表示中の候補の再展開を防止
        if (this.draft[key] || this.lookupField === key)
            // 選択済みまたは操作中の候補を維持
            return;
        // 候補を開く検索項目を設定
        this.lookupField = key;
        // 新しい項目の入力語を初期化
        this.lookupTerm = '';
        // 入力した検索語で候補を絞り込み
        this.matchOptions();
        // 対象月の未取得の候補を補完
        this.readOptions();
    }

    /**
     * 入力した検索語による候補の絞り込み
     */
    narrowOptions(event) {
        // 候補の絞り込みに現在の入力を使用
        this.lookupTerm = event.target.value;
        // 入力した検索語で候補を絞り込み
        this.matchOptions();
    }

    /**
     * 絞り込み候補を閉じる
     */
    closeLookup() {
        // 開いている候補を解除
        this.lookupField = undefined;
        // 候補の入力語を消去
        this.lookupTerm = '';
        // 絞り込み済みの一覧を破棄
        this.matches = [];
        // キー選択を解除
        this.optionIndex = -1;
        // 次回は先頭から表示
        this.optionStart = 0;
    }

    /**
     * フォーカス移動時に候補欄を閉じる
     */
    leaveLookup(event) {
        // 検索欄の外へ移動した場合だけ候補を閉じる
        if (!event.currentTarget.contains(event.relatedTarget))
            // 候補を閉じて入力欄の選択状態を解除
            this.closeLookup();
    }

    /**
     * 候補選択時に入力欄のフォーカスを保持
     */
    keepLookupFocus(event) {
        // 候補のクリック確定まで検索欄のフォーカスを維持
        event.preventDefault();
    }

    /**
     * クリックした候補の確定
     */
    chooseOption(event) {
        // 選んだ値を該当の検索条件に反映
        this.applyChoice(event.currentTarget.dataset.value);
    }

    /**
     * 選択値を検索条件に反映
     */
    applyChoice(value) {
        // 表示候補から選択値を照合
        const selected = this.matches.find((item) => item.value === value);
        // 表示対象外の値の確定を防止
        if (!selected)
            // 候補が見つからない場合は入力を維持
            return;
        // ユーザー選択時にログイン名も保持
        if (this.lookupField === 'userId')
            // ユーザーIDの代わりに選択済みの名前を表示
            this.selectedUsername = selected.label;
        // 入力欄から確定値に切り替わった後もキーボード操作を続ける。
        this.focusFilter = this.lookupField;
        // 未適用の条件に選択値を反映
        this.draft = { ...this.draft, [this.lookupField]: value };
        // 候補を閉じて入力欄の選択状態を解除
        this.closeLookup();
    }

    /**
     * 選択した検索条件の解除
     */
    clearChoice(event) {
        // 解除対象の検索欄を特定
        const key = event.currentTarget.dataset.field;
        // 指定した条件だけを未選択に戻す
        this.draft = { ...this.draft, [key]: null };
        // 再描画後の移動先に解除した欄を指定
        this.focusFilter = key;
        // 候補を閉じて入力欄の選択状態を解除
        this.closeLookup();
    }

    /**
     * 候補欄のキーボード操作
     */
    keyLookup(event) {
        // 日本語入力の変換中はキー操作を保留
        if (event.isComposing)
            // 文字変換中の確定操作を入力欄へ委ねる
            return;
        // 選択済みの条件は解除操作だけを受け付ける
        if (this.draft[event.currentTarget.dataset.field]) {
            // 削除キーによる選択解除を判定
            if (['Backspace', 'Delete'].includes(event.key))
                // 入力欄の選択をキーボードで解除
                this.clearChoice(event);
            // 解除と候補移動の同時実行を防止
            return;
        }
        // 取消キーで候補を閉じる
        if (event.key === 'Escape')
            // 候補を閉じて入力欄の選択状態を解除
            this.closeLookup();
        // 選択中の候補を確定
        if (event.key === 'Enter' && this.optionIndex >= 0) {
            // 候補確定によるフォーム送信を防止
            event.preventDefault();
            // フォーカス中の候補を検索条件に採用
            this.applyChoice(this.matches[this.optionIndex].value);
        }
        // 上下移動以外のキーは標準操作に委ねる
        if (!['ArrowUp', 'ArrowDown'].includes(event.key))
            // 上下移動以外のキーは通常の入力として扱う
            return;
        // 上下キーで入力カーソルを動かさず候補を選択
        event.preventDefault();
        // 矢印キーで候補選択を開始
        this.openLookup(event);
        // 空の候補での移動を防止
        if (!this.matches.length)
            // 候補がない状態での選択位置の変更を防止
            return;
        // 移動方向から次の候補位置を計算
        const next =
            event.key === 'ArrowDown'
                ? this.optionIndex + 1
                : this.optionIndex < 0
                  ? this.matches.length - 1
                  : this.optionIndex - 1;
        // 先頭と末尾の範囲内で選択
        this.optionIndex = Math.max(0, Math.min(this.matches.length - 1, next));
        // 選択位置が描画範囲の外か確認
        if (this.optionIndex < this.optionStart || this.optionIndex >= this.optionStart + 30) {
            // 選択した候補が入るよう表示開始位置を調整
            this.optionStart = Math.min(this.optionIndex, Math.max(0, this.matches.length - 30));
        }
        // 描画後に選択位置までスクロール
        this.revealOption = true;
    }

    /**
     * 候補が利用可能かの判定
     */
    get optionsUnavailable() {
        // 基準時刻の確定前は候補取得を制限
        return !this.optionsCutoff;
    }
    /**
     * 絞り込み候補が空の場合の表示判定
     */
    get lookupEmpty() {
        // 候補の取得後に該当なしを判定
        return Boolean(this.monthChoices) && !this.matches.length;
    }
    /**
     * 表示中の候補より前に確保する高さ
     */
    get beforeOptions() {
        // 省略した先頭行の高さを確保
        return 'height:' + this.optionStart * (this.optionHeight || 0) + 'px';
    }
    /**
     * 表示中の候補より後に確保する高さ
     */
    get afterOptions() {
        // 未描画の末尾分の高さを確保
        return 'height:' + Math.max(0, this.matches.length - this.optionStart - 30) * (this.optionHeight || 0) + 'px';
    }

    /**
     * スクロール位置に応じた表示候補の切り替え
     */
    scrollOptions(event) {
        // 行高が不明な間は表示位置を維持
        if (!this.optionHeight)
            // 候補行の高さが確定するまで表示位置を維持
            return;
        // スクロール量から描画開始行を計算
        this.optionStart = Math.min(
            Math.max(0, this.matches.length - 30),
            Math.max(0, Math.floor(event.currentTarget.scrollTop / this.optionHeight) - 3)
        );
    }

    /**
     * 検索対象日の変更
     */
    changeFilter(event) {
        // 選択した日付を編集中の条件へ反映
        this.draft = { ...this.draft, day: event.detail.value };
    }

    /**
     * 履歴の再検索
     */
    search() {
        // 権限の再確認中は履歴を取得しない。
        if (this.checkingAccess)
            // アクセス確認が終わるまで操作を保留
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
        // 日付と各検索項目の見出しを対応付け
        const captions = { day: '日付', ...filterCaptions(this.labels) };
        // 値が指定された条件だけを表示用に整形
        this.appliedLabels = Object.entries(this.applied)
            .filter(([, value]) => value)
            .map(([key, value]) => captions[key] + '：' + filterLabel(key, value, this.selectedUsername))
            .join(' / ');
        // 別条件の開始位置を破棄
        this.boundaries = [null];
        // 応答が返るまで続きを無効にする。
        this.next = undefined;
        // 別の検索条件で得た行を表示しない。
        this.rows = [];
        // 再検索前の表示行を破棄
        this.visibleRows = [];
        // 新しい検索は先頭から開く。
        this.pageNumber = 1;
        // 古い検索結果の総数を解除
        this.resultTotal = undefined;
        // 前回の件数エラーを解除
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
        // 前回の件数取得状態を解除
        this.counting = false;
        /**
         * 一覧要求の有効判定
         */
        const current = () => generation === this.generation && version === this.listVersion;
        // 完了までページ移動を無効にする。
        this.downloadError = undefined;
        // 一覧更新中の重複操作を防止
        this.busy = true;
        // 前回の失敗を読み込み表示へ切り替える。
        this.error = undefined;
        // 表示位置の復旧も含めて履歴の取得失敗を処理
        try {
            // 日時と ID の組で同一時刻のレコードも順序を維持
            const request = {
                ...searchRequest(this.month, this.applied, this.searchCutoff),
                ...this.boundaries[number - 1]
            };
            // 表示列の照合時は一致行が表示件数に達するまで照合
            const page = needsRecordMatch(request)
                ? await this.readMatchingPage(request, current)
                : await this.loadHistoryPage(request, current);
            // 無効になった要求を後続処理へ引き継がない。
            if (!current())
                // 失効した要求からの画面更新を抑止
                return;
            // 続きが消えた場合は未確定の入力を使わず、確定済みの条件で先頭から取り直す
            if (number > 1 && !page.records.length && !page.nextId) {
                // 古いページ境界と件数は新しい検索結果に使えない
                this.boundaries = [null];
                // 条件変更前の件数を破棄
                this.resultTotal = undefined;
                // 古い結果のページ境界を破棄
                this.next = undefined;
                // 最新の先頭ページから一覧を再構成
                await this.readPage(1);
                // 先頭ページの取得結果をそのまま表示
                return;
            }
            // 次ページと出力も初回と同じ上限に固定
            // 前回の検索時刻の月間件数を新しい一覧に残さない
            if (this.monthTotalCutoff !== page.cutoff) this.monthTotal = undefined;
            // ページ移動や同じ基準時刻の分析からの検索では再利用
            this.monthTotalCutoff = page.cutoff;
            this.searchCutoff = page.cutoff;
            // 参照先の名前と現地時刻を一覧に表示
            this.rows = page.records.map((row) => displayRow(row, page.displayNames ?? {}));
            // 先頭の明細だけを初期表示
            this.visibleRows = this.rows.slice(0, 50);
            // 先頭ページで検索全体の条件を確定
            if (number === 1) {
                // 月全体の履歴を取得したか判定
                const unfiltered = !Object.values(this.applied).some(Boolean);
                // 基準時刻が変わった候補を無効化
                if (this.optionsCutoff !== page.cutoff)
                    // 変更前の基準時刻で取得した候補を破棄
                    this.resetOptions();
                // 一覧と候補の検索基準を統一
                this.optionsCutoff = page.cutoff;
                // 未絞り込みの一覧を候補収集に再利用
                if (unfiltered && !this.monthChoices) {
                    // 検索項目別の候補を初期化
                    const groups = emptyFilterGroups();
                    // 読み込み済みの履歴を候補生成にも利用
                    collectFilterValues(groups, page);
                    // 次ページで候補の収集が必要か判定
                    if (page.nextId) {
                        // 収集済みの値と再開位置を保存
                        this.optionSeed = { groups, cursor: { nextId: page.nextId, nextTime: page.nextTime } };
                    } else {
                        // 全件取得済みの候補を並べ替え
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
            // 最終ページで実件数を確定
            if (!this.next) {
                // 前ページまでの件数と当ページの行数を合算
                this.resultTotal = this.rowNumberOffset + this.rows.length;
                // 最終ページで総件数が確定したら件数照会の再試行は不要
                this.countError = undefined;
            }
            // 絞り込みなしの総数を月間件数に反映
            if (this.resultTotal != null && !Object.values(this.applied).some(Boolean))
                // 絞り込みなしの取得結果を月全体の件数へ反映
                this.monthTotal = this.resultTotal;
            // 未確定の件数だけを一覧と同じ時刻で取得
            if (this.monthTotal == null || (this.resultTotal == null && !needsRecordMatch(request)))
                this.readResultCount();
        } catch (error) {
            // 古い検索のエラーで現在の一覧を隠さない。
            if (current()) {
                // 次ページの取得失敗時も同じ境界で再開する。
                this.failedPage = number;
                // 履歴取得の失敗を一覧に表示
                this.fail(error, '履歴を取得できませんでした。もう一度お試しください。', 'error');
            }
        } finally {
            // 新しい検索のロックを解除しない。
            if (current())
                // 処理終了後の再操作を許可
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
        await this.visitPages(request, current, (page) => {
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
        // 候補を閉じて入力欄の選択状態を解除
        this.closeLookup();
        // 月全体の分析は利用されたときだけ取得
        if (this.tab === 'analysis' && !this.charts && !this.analyzing && this.labels)
            // 現在の対象月で分析表示を更新
            this.readAnalysis();
    }

    /**
     * 分析対象の基準日時
     */
    get analysisTimestamp() {
        // 分析基準時刻を現地時刻で表示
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
        // 分析中の操作を制限
        this.analyzing = true;
        // 前回の分析結果に関するエラーを取り下げる。
        this.chartError = undefined;
        // 集計途中の応答を完成した分析として表示しない
        try {
            // 応答の逆転や離脱後に未完成の集計を表示しない。
            const totals = { day: new Map(), ...emptyFilterGroups() };
            // 集計には検索欄の絞り込みを適用しない。
            this.analysisCutoff = this.searchCutoff || this.cutoff;
            // 今回の分析対象件数を初期化
            this.analysisCount = 0;
            // 分析の対象月と基準時刻を指定
            const request = searchRequest(this.month, {}, this.analysisCutoff);
            // ページを消費するたびに分類別件数へ加算する。
            await this.visitPages(request, current, (page) => {
                // 読み込んだページの内訳を累積
                addToGroups(totals, page);
                // 分析済みの履歴件数に今回分を加算
                this.analysisCount += page.records.length;
            });
            // 無効になった要求を後続処理へ引き継がない。
            if (!current())
                // 失効した要求からの画面更新を抑止
                return;
            // 対象月の全ページを取得できてからグラフを表示
            this.charts = chartGroups(totals, this.labels);
        } catch (error) {
            // 分析が失敗した場合に再試行操作を表示
            if (current())
                // 分析の再試行をグラフ欄で案内
                this.fail(error, '分析を取得できませんでした。もう一度お試しください。', 'chartError');
        } finally {
            // 以前の取得完了で再試行中の表示を消さない。
            if (current())
                // 分析の読み込み表示を終了
                this.analyzing = false;
        }
    }

    /**
     * ログイン履歴のページ取得
     */
    async loadHistoryPage(request, current) {
        // 同一条件で再試行できるよう要求を固定
        const args = { request: JSON.stringify(request) };
        // ページ取得の失敗を呼び出し側へ通知
        try {
            // 指定ページの履歴を取得
            return await load(args);
        } catch (error) {
            // 古い要求や一時障害以外の失敗を再試行から除外
            if (!current() || ![0, 502, 503, 504].includes(error?.status))
                // 操作別のエラー処理へ元の失敗を引き継ぐ
                throw error;
            // 同じ条件で履歴を再取得
            return load(args);
        }
    }

    /**
     * 対象ページの順次取得
     */
    async visitPages(request, current, consume) {
        // 無効になった要求を後続処理へ引き継がない。
        if (!current())
            // 失効した要求からの画面更新を抑止
            return;
        // 現在の境界に対応する履歴を取得
        const page = await this.loadHistoryPage(request, current);
        // 無効になった要求を後続処理へ引き継がない。
        if (!current())
            // 失効した要求からの画面更新を抑止
            return;
        // 一覧・分析・出力ごとの完了条件を確認
        if (request.nextId && !needsRecordMatch(request) && !page.records.length) {
            // 継続できない場合に再試行を案内
            throw new ScreenInputError('続きのログイン履歴を取得できませんでした。もう一度お試しください。');
        }
        // 取得したページを処理して続行可否を確認
        const keepReading = consume(page);
        // 次の元ページがあり、呼び出し元が必要とする間だけ続ける。
        if (page.nextId && keepReading !== false) {
            // 初回の基準時刻を維持して次の範囲へ進む。
            await this.visitPages(
                { ...request, cutoff: page.cutoff, nextId: page.nextId, nextTime: page.nextTime },
                current,
                consume
            );
        }
    }

    /**
     * 分析結果から絞り込み条件を選択
     */
    selectFilter(event) {
        // 集計に含まれる履歴だけを同じ月・基準時刻で開く。
        this.draft = { ...event.detail };
        // 選択中のユーザー条件を確認
        if (this.draft.userId)
            // グラフの選択値に対応する利用者名を検索条件へ反映
            this.selectedUsername = this.charts
                .find((group) => group.key === 'userId')
                ?.rows.find((row) => row.filter?.userId === this.draft.userId)?.label;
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
            // 同時に複数の出力を開始しない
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
        const request =
            period === 'all'
                ? { allHistory: true }
                : searchRequest(
                      this.month,
                      period === 'results' ? this.applied : {},
                      period === 'results' ? this.searchCutoff : null
                  );
        // 出力に不要な表示名の取得を省略
        request.includeUserLabels = false;
        // 再試行でも元の対象月と出力日時を保つ。
        const fileName = csvFilename(period, this.month, new Date());
        // モーダルが正常終了した場合だけ保存
        let blob;
        // 出力の成否にかかわらず実行中の状態を解除
        try {
            /**
             * エクスポート時の参照権限確認
             */
            const guarded = async (operation) => {
                // モーダル内の処理失敗を再試行できる形で通知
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
                size: 'small',
                label: 'CSV出力',
                period,
                month: this.month,
                ownerSignal,
                exportSubject: (period === 'all' ? '取得可能な全期間' : this.month) + 'のログイン履歴',
                filters: period === 'results' ? this.appliedLabels : undefined,
                prepareSelection: (current) =>
                    guarded(async () => {
                        // SOQL だけで確定できる条件は件数照会を使う。
                        if (!needsRecordMatch(request))
                            // 確定条件での出力件数を確認画面へ返す
                            return { count: await countMatches({ request: JSON.stringify(request) }) };
                        // 再試行時は先頭から件数を計算
                        let count = 0;
                        // 照合に一致した行だけを件数に加える。
                        await this.visitPages(request, current, (page) => {
                            // このページで一致した件数を加算する。
                            count += page.records.length;
                        });
                        // 出力前の確定件数をモーダルへ返す。
                        return { count };
                    }),
                buildFile: (selection, current, progress) =>
                    guarded(async () => {
                        // 再試行では先頭ページから BOM 付きの CSV を組み直す。
                        request.cutoff ??= (await initialize()).cutoff;
                        // 対象が変わった場合は応答を無視
                        if (!current())
                            // 失効した要求からの画面更新を抑止
                            return;
                        // 一覧の表示順にCSVの列を確定
                        const fields = historyFields(this.labels);
                        // 文字コード識別子と見出しを先頭に追加
                        const parts = ['\uFEFF', csvLine(this.labels, fields)];
                        // 再試行時は先頭から件数を計算
                        let count = 0;
                        // 空の照合ページも越えて続きを調べる。
                        await this.visitPages(request, current, (page) => {
                            // 完了済みページの CSV 文字列は保持せず、UTF-8 の Blob にして蓄積する。
                            if (page.records.length) {
                                // 取得ページを画面と同じ書式でCSV化
                                const csv = page.records.map((row) => csvLine(displayRow(row), fields)).join('');
                                // ページ単位のCSVを保存用データへ追加
                                parts.push(new Blob([csv], { type: 'application/octet-stream' }));
                            }
                            // このページで一致した件数を加算する。
                            count += page.records.length;
                            // 完了した行数をモーダルに通知
                            progress(count);
                        });
                        // 無効になった要求を後続処理へ引き継がない。
                        if (!current())
                            // 失効した要求からの画面更新を抑止
                            return;
                        // 確認時点と一致しない結果はファイルとして保存しない。
                        if (selection && selection.count !== count)
                            // 確認件数との差がある場合は保存せず再検索を案内
                            throw new ScreenInputError('件数が変わりました。再検索してください。');
                        // 全ページの取得完了後にダウンロード用のファイルを作る。
                        blob = new Blob(parts, { type: 'application/octet-stream' });
                    })
            });
            // 出力確認が正常に完了し、画面が有効な場合だけ保存
            if (confirmed && blob && !ownerSignal.aborted) {
                // 前回のダウンロードURLを解放
                if (this.downloadUrl)
                    // 保存用に確保したファイルの参照を解放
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
                // 出力専用のエラー欄へ保存失敗を通知
                this.fail(error, 'CSVを出力できませんでした。もう一度お試しください。', 'downloadError');
        } finally {
            // 現在の出力が終わったときだけ次の操作を許可
            if (this.activeExport === ownerSignal)
                // 終了した出力要求を破棄して次回の保存を許可
                this.activeExport = undefined;
        }
    }

    /** 画面内の処理中表示 */
    get showSpinner() {
        // 同時に動いている処理がすべて終了したら非表示にする。
        return (
            !this.accessError &&
            (this.checkingAccess || this.busy || this.optionsLoading || this.analyzing || this.counting)
        );
    }
}
