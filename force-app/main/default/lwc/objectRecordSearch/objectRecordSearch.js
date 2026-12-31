import { shouldUpdateDiagnostic } from 'c/lwcDiagnosticUtils';
import {
    DatatablePreferences,
    getApexMessage,
    reduceErrors,
    errorNoticePreview,
    errorNoticeText,
    scrollToScreenStart
} from 'c/salesforceApiUtils';
import { getAccountTypeOptions, getPersonAccountFormSections } from './objectRecordSearchForm';
import { clientErrorDetails } from './objectRecordSearchLogic';
import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { getObjectInfo } from 'lightning/uiObjectInfoApi';
import { getLayout } from 'lightning/uiLayoutApi';
import ObjectRecordFormModal from 'c/objectRecordFormModal';
import searchRecords from '@salesforce/apex/ObjectRecordSearchController.searchRecords';
import deleteRecords from '@salesforce/apex/ObjectRecordSearchController.deleteRecords';
import { createNextPageState, createPreviousPageState } from './objectRecordSearchState';
import {
    MASTER_RECORD_TYPE_ID,
    createFormViewState,
    createFormWireState,
    createInitialSearchState,
    createSearchCriteriaState,
    createSearchFailureState,
    createSearchRequest,
    createSearchSuccessState,
    createSortSearchState,
    createTableColumns,
    createToastMessage,
    hasFormWireInputChanged
} from './objectRecordSearchLogic';

// コンポーネント生成時に使う検索画面の初期値を共有
const INITIAL_SEARCH_STATE = createInitialSearchState();

/**
 * 汎用レコード検索
 */
export default class ObjectRecordSearch extends DatatablePreferences(LightningElement) {
    /** 列設定の適用対象 */
    get tableScope() {
        return this.config?.objectApiName;
    }

    /**
     * 削除結果の通知要約
     */
    get deleteNoticeMessagePreview() {
        // 削除結果を通知欄に収まる長さで返す
        return errorNoticePreview(this.deleteNotice?.message);
    }

    /**
     * 検索エラーの要約
     */
    get errorMessagePreview() {
        // 利用者向けのエラーを通知欄に収まる長さで返す
        return errorNoticePreview(this.errorMessage);
    }

    // 直近の画面エラー
    clientError;

    /**
     * 画面エラーの記録
     */
    reportClientError(error, operation, phase) {
        // 例外から処理箇所とエラー種別を取得
        const details = clientErrorDetails(error, operation, phase);
        // 直前と同じ診断なら表示を維持
        if (!shouldUpdateDiagnostic(this.clientError, details))
            // 同一診断の再描画を省略
            return;
        // 今回のエラーを画面に反映
        this.clientError = { ...details, operation };
    }

    /**
     * 一覧の取得に成功したときの検索・再読み込みの診断解除
     */
    clearSearchDiagnostic() {
        // フォームや削除など、別の処理で発生した診断は保持
        if (this.clientError?.operation === 'wiredRecords' || this.clientError?.operation === 'refreshRecords') {
            // 復旧後は0件の案内も通常どおり表示
            this.clientError = undefined;
        }
    }

    /**
     * 子コンポーネントのエラー通知
     */
    errorCallback(error) {
        // 子コンポーネントの例外を画面に記録
        this.reportClientError(error, 'errorCallback', 'child-component');
    }

    // 親データボードから検索対象のカタログキーを受け取る
    @api metricKey;

    // 入力中で未確定の検索語を保持
    draftSearchTerm = '';
    // Apex検索へ送る確定済み検索語を保持
    searchTerm = '';
    // datatableへ表示する変換済みレコードを保持
    rows = [];
    // 一括削除対象として選択されたレコードIDを保持
    selectedRowIds = [];
    // Apexが返すオブジェクト、項目、権限設定を保持
    config;
    // 現在表示中のページ番号を保持
    pageNumber = INITIAL_SEARCH_STATE.pageNumber;
    // Apexが返した現在の取得件数を保持
    pageSize = INITIAL_SEARCH_STATE.pageSize;
    // 現在ページの標準カーソルと取得位置を保持
    currentPagePosition = INITIAL_SEARCH_STATE.currentPagePosition;
    // 次ページの標準カーソルと取得位置を保持
    nextPagePosition = INITIAL_SEARCH_STATE.nextPagePosition;
    // 前ページへ戻るための使用済み取得位置の履歴を保持
    pagePositionHistory = INITIAL_SEARCH_STATE.pagePositionHistory;
    // datatableで選択中の列キーを保持
    sortedBy = INITIAL_SEARCH_STATE.sortedBy;
    // Apex検索へ送るソート方向を保持
    sortedDirection = INITIAL_SEARCH_STATE.sortedDirection;
    // 次ページを取得できる状態を保持
    hasNextPage = INITIAL_SEARCH_STATE.hasNextPage;
    // 検索失敗時のエラー見出しを保持
    errorTitle;
    // 検索失敗時の利用者向けメッセージを保持
    errorMessage;
    // 一覧の再描画後も削除結果の注意事項を保持
    deleteNotice;
    // 一括削除中の操作抑止状態を保持
    isDeleting = false;
    // 離脱中に完了した削除要求は再接続時に一覧と親の件数を同期する
    pendingDeleteRefresh = false;
    // 再取得中の検索・保存・削除操作を抑止
    isRefreshing = false;
    // 検索条件変更後の応答待ちを初回wireとは別に管理
    isSearchPending = false;
    // 編集フォームで開くレコードIDを保持
    formRecordId;
    // 編集レイアウトの確定を待つ呼び出し
    pendingEditLayout;
    // 作成、編集、アップロード画面の表示状態を保持
    showRecordForm = false;
    // refreshApexへ渡す検索wireレスポンスを保持
    wiredSearchResult;
    // 再読み込みで新しい結果集合を作るため先頭ページのwireを保持
    firstPageWireResult;
    // 結果が表示上限に達した場合は検索の絞り込みを案内
    isResultLimitReached = false;
    // フォーム項目権限に使うgetObjectInfo応答を保持
    objectInfoResult;
    // 作成用フォームの項目と操作可否を判定する応答を保持
    createLayoutResult;
    // 選択した取引先タイプの応答は既定レイアウトと分けて保持
    selectedCreateTypeId;
    pendingCreateLayout;
    // 編集用フォームの項目と操作可否を判定する応答を保持
    editLayoutResult;
    // 保持中の編集レイアウトが対応する取得条件を記録
    editLayoutContext;
    // UI API wireへ渡す軽量なフォーム条件を保持
    formWireState = createFormWireState({});
    // UI API応答変更時に生成したフォーム表示状態を保持
    formViewState = createFormViewState({
        formWireState: this.formWireState
    });

    // DOMプロパティの公開状態に依存せず、モーダル起動時の接続を判定
    componentConnected = false;
    // 離脱前のレイアウト待機で復帰後にモーダルを開かない
    connectionVersion = 0;

    /**
     * 検索画面の初期化
     */
    async connectedCallback() {
        // 接続時の状態初期化も画面の例外境界内で扱う
        try {
            // 接続状態はLWC標準のコールバックで確定
            this.componentConnected = true;
            // 切断中に完了した要求だけを一度同期する
            if (this.pendingDeleteRefresh) {
                // 再接続で消費した同期要求を解除
                this.pendingDeleteRefresh = false;
                // 離脱中の変更を親の件数と一覧に反映
                await this.refreshRecordsAndNotifyChange();
            }
        } catch (boundaryError) {
            // 初期化失敗を画面内に表示して未処理の例外にしない
            this.reportClientError(boundaryError, 'connectedCallback', 'lifecycle');
        }
    }

    /**
     * 画面離脱時の後始末
     */
    disconnectedCallback() {
        // 以前の削除結果を新しい表示に残さない
        this.deleteNotice = undefined;
        // 画面離脱時の後始末中の例外を捕捉
        try {
            // 待機解除より先に離脱を記録し、モーダル起動を防ぐ
            this.componentConnected = false;
            // 再接続で接続フラグが戻っても古い操作を無効にする
            this.connectionVersion += 1;
            // 古いフォームの終了を待たず、再接続先で別のフォームを開けるようにする。
            this.showRecordForm = false;
            // 前の編集対象を次の画面に持ち越さない。
            this.formRecordId = undefined;
            // 次回の作成・編集ボタンへ現在の設定を反映
            this.updateFormState();
            // 待機後の接続確認でモーダル表示を中止
            this.pendingCreateLayout?.();
            this.pendingCreateLayout = undefined;
            this.selectedCreateTypeId = undefined;
            this.pendingEditLayout?.();
            // 待機の参照を解放
            this.pendingEditLayout = undefined;
        } catch (boundaryError) {
            // 画面離脱時の後始末で発生したエラーを記録
            this.reportClientError(boundaryError, 'disconnectedCallback', 'lifecycle');
        }
    }

    /**
     * レコード取得結果の反映
     */
    @wire(searchRecords, {
        request: '$searchRequest'
    })
    wiredRecords(result) {
        // 操作中の例外を画面で通知
        try {
            // 手動再読み込みに使えるwireレスポンスを保存
            this.wiredSearchResult = result;
            // 成功データとエラーを排他的に参照
            const { data, error } = result;

            // 失敗応答も保持し、再試行で以前の検索条件を更新しない
            if (!this.currentPagePosition && (data || error)) {
                // 現在の先頭ページ要求を再読み込みの対象にする
                this.firstPageWireResult = result;
            }

            // 取得成功時は設定、行、ページング状態をまとめて更新
            if (data) {
                // 取得上限に達した応答を全件表示と区別
                this.isResultLimitReached = Boolean(data.isResultLimitReached);
                // 検索成功応答でページ操作の抑止を解除
                this.isSearchPending = false;
                // 検索応答からLogicが生成した画面状態をまとめて反映
                Object.assign(this, createSearchSuccessState(data, this.pageSize));
                // 再検索前の一覧取得エラーを解除
                this.clearSearchDiagnostic();
                // 対象オブジェクト変更をフォーム状態へ反映
                this.updateFormState();
                // 取得失敗時は古い一覧を残さずエラー状態へ移行
            } else if (error) {
                // Salesforceから返った失敗の取得元を診断表示
                this.reportClientError(error, 'wiredRecords', 'wire');
                // 取得失敗時に前回の上限案内を残さない
                this.isResultLimitReached = false;
                // 検索失敗後も再検索を許可
                this.isSearchPending = false;
                // 検索エラーからLogicが生成した画面状態をまとめて反映
                Object.assign(this, createSearchFailureState(error));
            }
        } catch (boundaryError) {
            // 処理名とエラー種別を記録
            this.reportClientError(boundaryError, 'wiredRecords', 'wire');
        }
    }

    /**
     * オブジェクト定義の取得
     */
    @wire(getObjectInfo, { objectApiName: '$layoutObjectApiName' })
    wiredObjectInfo(result) {
        // オブジェクト定義の取得中の例外を捕捉
        try {
            // フォーム構築と権限判定に応答全体を保存
            this.objectInfoResult = result;
            // 権限・レイアウト取得の失敗を処理場所付きで通知
            if (result.error) {
                // オブジェクト情報の取得失敗を記録
                this.reportClientError(result.error, 'wiredObjectInfo', 'wire');
            } else if (result.data && this.clientError?.operation === 'wiredObjectInfo') {
                // この取得処理の復旧時だけ診断を解除
                this.clientError = undefined;
            }
            // 既定レコードタイプと項目権限をフォーム状態へ反映
            this.updateFormState();
        } catch (boundaryError) {
            // オブジェクト定義の取得で発生したエラーを記録
            this.reportClientError(boundaryError, 'wiredObjectInfo', 'wire');
        }
    }

    /**
     * 新規レコード用レイアウトの取得
     */
    @wire(getLayout, {
        objectApiName: '$layoutObjectApiName',
        layoutType: 'Full',
        mode: 'Create',
        recordTypeId: '$defaultRecordTypeId'
    })
    wiredCreateLayout(result) {
        // 操作中の例外を画面で通知
        try {
            // 作成用応答だけを保存して編集用応答と混在させない
            this.createLayoutResult = result;
            // 作成レイアウトの取得失敗を編集レイアウトと区別
            if (result.error) {
                // 新規作成レイアウトの取得失敗を記録
                this.reportClientError(result.error, 'wiredCreateLayout', 'wire');
            } else if (result.data && this.clientError?.operation === 'wiredCreateLayout') {
                // この取得処理の復旧時だけ診断を解除
                this.clientError = undefined;
            }
            // 作成項目と新規ボタンの可否を更新
            this.updateFormState();
        } catch (boundaryError) {
            // 処理名とエラー種別を記録
            this.reportClientError(boundaryError, 'wiredCreateLayout', 'wire');
        }
    }

    /**
     * 既定以外の取引先タイプを選んだ場合だけ作成用レイアウトを取得
     */
    @wire(getLayout, {
        objectApiName: 'Account',
        layoutType: 'Full',
        mode: 'Create',
        recordTypeId: '$selectedCreateTypeId'
    })
    wiredAccountCreateLayout(result) {
        if (result.data || result.error) {
            this.pendingCreateLayout?.(result);
            this.pendingCreateLayout = undefined;
        }
    }

    /**
     * 編集用レイアウトの取得
     */
    @wire(getLayout, {
        objectApiName: '$layoutObjectApiName',
        layoutType: 'Full',
        mode: 'Edit',
        recordTypeId: '$editRecordTypeId'
    })
    wiredEditLayout(result) {
        // 操作中の例外を画面で通知
        try {
            // 編集用応答だけを保存して作成用応答と混在させない
            this.editLayoutResult = result;
            // 要求中のIDと取得済み応答のIDを混同しない
            this.editLayoutContext =
                result.data || result.error
                    ? { objectApiName: this.layoutObjectApiName, recordTypeId: this.editRecordTypeId }
                    : undefined;
            // 編集レイアウトの取得失敗を作成レイアウトと区別
            if (result.error) {
                // 編集レイアウトの取得失敗を記録
                this.reportClientError(result.error, 'wiredEditLayout', 'wire');
            } else if (result.data && this.clientError?.operation === 'wiredEditLayout') {
                // この取得処理の復旧時だけ診断を解除
                this.clientError = undefined;
            }
            // 編集対象に対応するレイアウトが確定してからフォームを開く
            if ((result.data || result.error) && this.pendingEditLayout) {
                // 呼び出し側へ取得完了を通知
                this.pendingEditLayout();
                // 終了した待機を解放
                this.pendingEditLayout = undefined;
            }
            // 編集項目と行アクションの可否を更新
            this.updateFormState();
        } catch (boundaryError) {
            // 処理名とエラー種別を記録
            this.reportClientError(boundaryError, 'wiredEditLayout', 'wire');
        }
    }

    /**
     * 検索画面のタイトル
     */
    get title() {
        // 設定取得前は汎用タイトルへフォールバック
        return this.config?.objectLabel ? `${this.config.objectLabel} 一覧` : 'レコード一覧';
    }

    /**
     * レコード検索条件
     */
    get searchRequest() {
        // 現在の画面状態からApex検索要求をLogicで生成
        return createSearchRequest({
            // 許可リスト解決に使うカタログキーを渡す
            metricKey: this.metricKey,
            // 確定済み検索語を渡す
            searchTerm: this.searchTerm,
            // 現在ページのカーソル境界を渡す
            currentPagePosition: this.currentPagePosition,
            // 現在選択中のdatatable列キーを渡す
            sortedBy: this.sortedBy,
            // Apexへ送るソート方向を渡す
            sortedDirection: this.sortedDirection,
            // 画面上の現在ページ番号を渡す
            pageNumber: this.pageNumber,
            // Name相当項目を含む検索設定を渡す
            config: this.config
        });
    }

    /**
     * 検索欄の表示名
     */
    get searchLabel() {
        // Salesforce項目ラベル未取得時はNameを使用
        const nameFieldLabel = this.config?.nameFieldLabel ?? 'Name';
        // 入力目的が分かる日本語ラベルへ整形
        return `${nameFieldLabel} を検索`;
    }

    /**
     * 検索結果の列定義
     */
    get columns() {
        // 検索設定と編集可否から画面用の列をLogicで生成
        return createTableColumns({
            // Apexが返した表示設定を渡す
            config: this.config,
            // 現在のフォーム状態を反映した編集可否を渡す
            editDisabled: this.editDisabled
        });
    }

    /**
     * 検索結果の有無
     */
    get hasRows() {
        // 表示行数をテンプレート用真偽値へ変換
        return this.rows.length > 0;
    }

    /**
     * 検索結果のページ表示
     */
    get pageLabel() {
        // 画面上のページ番号を明示
        return `現在のページ: ${this.pageNumber}`;
    }

    /**
     * 前ページの無効判定
     */
    get previousDisabled() {
        // 処理中または1ページ目では前へ戻れない
        return this.isBusy || this.pageNumber <= 1;
    }

    /**
     * 次ページの無効判定
     */
    get nextDisabled() {
        // 処理中または次ページなしでは先へ進めない
        return this.isBusy || !this.hasNextPage;
    }

    /**
     * 個人取引先に連動する取引先責任者の選択を無効化
     */
    get disabledRowIds() {
        return this.config?.objectApiName === 'Contact'
            ? this.rows.filter((row) => row.isPersonAccount).map((row) => row.id)
            : [];
    }

    /**
     * 選択件数
     */
    get selectedCount() {
        // 選択済みレコードIDの要素数を使用
        return this.selectedRowIds.length;
    }

    /**
     * 検索画面の処理状態
     */
    get isBusy() {
        // いずれかの非同期処理中は重複操作を抑止
        return this.isLoading || this.isDeleting || this.isRefreshing;
    }

    /**
     * 検索結果の読み込み状態
     */
    get isLoading() {
        // 明示的な検索待ちと初回wire未取得を読込中とする
        return (
            // 前のwire結果が残っていても新しい検索の完了を待つ
            this.isSearchPending ||
            // 初回wire応答前の取得状態を判定
            (!this.errorMessage && !this.wiredSearchResult?.data && !this.wiredSearchResult?.error)
        );
    }

    /**
     * 削除の無効判定
     */
    get deleteDisabled() {
        // 処理中、権限なし、未選択のいずれかで無効化
        return this.isBusy || !this.config?.deletable || this.selectedCount === 0;
    }

    /**
     * 新規作成の無効判定
     */
    get createDisabled() {
        // 処理中またはフォーム構造上の作成不可状態で無効化
        return this.isBusy || this.formViewState.createUnavailable;
    }

    /**
     * 編集の無効判定
     */
    get editDisabled() {
        // 処理中またはフォーム構造上の編集不可状態で無効化
        return this.isBusy || this.formViewState.editUnavailable;
    }

    /**
     * レイアウト対象のオブジェクト API 名
     */
    get layoutObjectApiName() {
        // レイアウト解析を伴わない軽量状態からwire条件を返却
        return this.formWireState.layoutObjectApiName;
    }

    /**
     * 既定のレコードタイプ ID
     */
    get defaultRecordTypeId() {
        // レイアウト解析を伴わない軽量状態からwire条件を返却
        return this.formWireState.defaultRecordTypeId;
    }

    /**
     * 編集対象のレコードタイプ ID
     */
    get editRecordTypeId() {
        // 編集対象がない間は既定タイプの編集レイアウトを先行取得
        if (!this.formRecordId) {
            // レコード固有の指定がないときは既定タイプを使用
            return this.defaultRecordTypeId;
        }
        // 既存行の未指定値は利用者の既定タイプへ置き換えずMasterとして扱う
        return this.rows.find((row) => row.id === this.formRecordId)?.recordTypeId || MASTER_RECORD_TYPE_ID;
    }

    /**
     * 検索結果が空のときの案内表示
     */
    get showEmptyResult() {
        // 通信失敗や画面エラーを検索結果の0件と混同しない
        return !this.isBusy && !this.hasRows && !this.errorMessage && !this.clientError;
    }

    /**
     * 検索結果がない場合の案内
     */
    get emptyMessage() {
        // カーソル作成後の削除で途中ページだけが空になる場合を区別
        if (this.pageNumber > 1)
            // 空ページから前ページへの移動を案内
            return 'このページに表示できるレコードはありません。前のページへ戻れます。';
        // 検索実行後は条件不一致であることを明示
        if (this.searchTerm) {
            // 検索条件に一致しない空状態文言を返却
            return '検索条件に一致するレコードが見つかりません。';
        }
        // 条件なしの場合は対象レコードがないことを案内
        return 'レコードが見つかりません。';
    }

    /**
     * 検索画面からの復帰
     */
    handleBack() {
        // 検索画面からの復帰中の例外を捕捉
        try {
            // 削除結果を通知するまで画面を保持し、再描画前の連続操作も抑止
            if (this.isDeleting) {
                // 削除結果が確定するまで再操作を抑止
                return;
            }
            // 親コンポーネントへ画面切り替えイベントを送信
            this.dispatchEvent(new CustomEvent('back'));
        } catch (boundaryError) {
            // 検索画面からの復帰で発生したエラーを記録
            this.reportClientError(boundaryError, 'handleBack', 'ui-event');
        }
    }

    /**
     * 利用者が新しい操作を始めたときだけ前回の通知を解除する。
     * 削除後の自動再取得では今回の削除結果を維持する。
     */
    clearActionMessages() {
        this.deleteNotice = undefined;
        this.errorTitle = undefined;
        this.errorMessage = undefined;
        this.clientError = undefined;
    }

    /**
     * 検索結果の再読み込み
     */
    async handleRefresh() {
        // 検索結果の再読み込み中の例外を捕捉
        try {
            // wire未取得または別操作中の重複更新を拒否
            if (!this.wiredSearchResult || this.isBusy) {
                // 現在の処理が完了するまで状態を維持
                return;
            }
            this.clearActionMessages();
            // 再取得固有のエラー処理と操作抑止を適用
            await this.refreshRecords();
        } catch (boundaryError) {
            // 検索結果の再読み込みで発生したエラーを記録
            this.reportClientError(boundaryError, 'handleRefresh', 'ui-event');
        }
    }

    /**
     * 検索語の入力
     */
    handleSearchInput(event) {
        // 検索語の入力中の例外を捕捉
        try {
            // 入力のたびにApexを呼ばずローカル状態だけを更新
            this.draftSearchTerm = event.target.value;
        } catch (boundaryError) {
            // 検索語の入力で発生したエラーを記録
            this.reportClientError(boundaryError, 'handleSearchInput', 'ui-event');
        }
    }

    /**
     * 検索欄のキー操作
     */
    handleSearchKeyUp(event) {
        // 検索欄のキー操作中の例外を捕捉
        try {
            // Enter以外のキー操作では検索を開始しない
            if (event.key === 'Enter') {
                // 検索ボタンと同じ確定処理を呼び出す
                this.handleSearch();
            }
        } catch (boundaryError) {
            // 検索欄のキー操作で発生したエラーを記録
            this.reportClientError(boundaryError, 'handleSearchKeyUp', 'ui-event');
        }
    }

    /**
     * レコードの検索
     */
    async handleSearch() {
        // レコードの検索中の例外を捕捉
        try {
            // 進行中の検索や保存に重なる検索要求を拒否
            if (this.isBusy) {
                // 現在の要求が完了するまで条件を維持
                return;
            }
            // 失敗した条件で再検索した場合はwireの自動取得が起きないため明示的に再取得
            const retry = Boolean(this.errorTitle);
            this.clearActionMessages();
            const changed = this.applySearchState(createSearchCriteriaState(this.draftSearchTerm));
            if (!changed && retry) {
                await this.refreshRecords();
            }
        } catch (boundaryError) {
            // レコードの検索で発生したエラーを記録
            this.reportClientError(boundaryError, 'handleSearch', 'ui-event');
        }
    }

    /**
     * 前ページの表示
     */
    handlePreviousPage() {
        // 前ページの表示中の例外を捕捉
        try {
            // 処理中または1ページ目では状態を変更しない
            if (this.previousDisabled) {
                // 現在ページを維持して操作を終了
                return;
            }

            // 現在状態からLogicが生成した前ページ検索状態を反映
            this.clearActionMessages();
            this.applySearchState(
                createPreviousPageState({
                    // 現在ページ番号から1つ戻す基準を渡す
                    pageNumber: this.pageNumber,
                    // 前ページ境界を解決する履歴を渡す
                    pagePositionHistory: this.pagePositionHistory
                })
            );
        } catch (boundaryError) {
            // 前ページの表示で発生したエラーを記録
            this.reportClientError(boundaryError, 'handlePreviousPage', 'ui-event');
        }
    }

    /**
     * 次ページの表示
     */
    handleNextPage() {
        // 次ページの表示中の例外を捕捉
        try {
            // 処理中または次ページなしでは状態を変更しない
            if (this.nextDisabled) {
                // 現在ページを維持して操作を終了
                return;
            }

            // 現在状態からLogicが生成した次ページ検索状態を反映
            this.clearActionMessages();
            this.applySearchState(
                createNextPageState({
                    // 現在ページ番号から1つ進める基準を渡す
                    pageNumber: this.pageNumber,
                    // 現在境界を履歴へ追加するため既存履歴を渡す
                    pagePositionHistory: this.pagePositionHistory,
                    // Apex応答の次ページ境界を渡す
                    nextPagePosition: this.nextPagePosition
                })
            );
        } catch (boundaryError) {
            // 次ページの表示で発生したエラーを記録
            this.reportClientError(boundaryError, 'handleNextPage', 'ui-event');
        }
    }

    /**
     * 検索結果の並べ替え
     */
    handleSort(event) {
        // 検索結果の並べ替え中の例外を捕捉
        try {
            // 応答待ちや保存中のソート変更を拒否
            if (this.isBusy) {
                // 現在のソート条件を維持
                return;
            }
            // 選択列とソート方向をイベントから取得
            const { fieldName, sortDirection } = event.detail;
            // ソート条件とページング初期化を1つの画面状態として反映
            this.clearActionMessages();
            this.applySearchState(createSortSearchState({ fieldName, sortDirection }));
        } catch (boundaryError) {
            // 検索結果の並べ替えで発生したエラーを記録
            this.reportClientError(boundaryError, 'handleSort', 'ui-event');
        }
    }

    /**
     * 検索状態の反映
     */
    applySearchState(nextState) {
        // wireが再実行されるかを現在の問い合わせ値で判定
        const previousRequest = JSON.stringify(this.searchRequest);
        // 状態を変更する前に次の問い合わせを組み立てる
        const nextRequest = createSearchRequest({
            metricKey: this.metricKey,
            config: this.config,
            searchTerm: this.searchTerm,
            currentPagePosition: this.currentPagePosition,
            sortedBy: this.sortedBy,
            sortedDirection: this.sortedDirection,
            pageNumber: this.pageNumber,
            ...nextState
        });
        // 同じ問い合わせでは取得済みの次ページ情報を保持
        if (previousRequest === JSON.stringify(nextRequest)) {
            // 同じ条件の再送信を省略
            return false;
        }
        // ページと検索条件を同じ状態遷移で更新
        Object.assign(this, nextState);
        // 変更後の問い合わせへの応答を待つ
        this.isSearchPending = true;
        return true;
    }

    /**
     * 検索結果行の選択
     */
    handleRowSelection(event) {
        // 以前の削除結果を新しい表示に残さない
        this.deleteNotice = undefined;
        // 検索結果行の選択中の例外を捕捉
        try {
            // Wrapper行からレコードIDだけを抽出して保持
            const disabled = new Set(this.disabledRowIds);
            this.selectedRowIds = event.detail.selectedRows.map((row) => row.id).filter((id) => !disabled.has(id));
        } catch (boundaryError) {
            // 検索結果行の選択で発生したエラーを記録
            this.reportClientError(boundaryError, 'handleRowSelection', 'ui-event');
        }
    }

    /**
     * 行アクションの実行
     */
    handleRowAction(event) {
        // 行アクションの実行中の例外を捕捉
        try {
            // 編集以外の操作または編集不可状態では処理しない
            if (event.detail.action.name !== 'edit' || this.editDisabled) {
                // 現在一覧を維持して行操作を終了
                return;
            }

            // 選択行のIDを編集対象として共通フォーム表示処理へ渡す
            this.openRecordForm(event.detail.row.id);
        } catch (boundaryError) {
            // 行アクションの実行で発生したエラーを記録
            this.reportClientError(boundaryError, 'handleRowAction', 'ui-event');
        }
    }

    /**
     * レコード作成・ファイル登録フォームの表示
     */
    handleNewRecord() {
        // レコード作成・ファイル登録フォームの表示中の例外を捕捉
        try {
            // 作成不可または処理中の場合は画面を切り替えない
            if (this.createDisabled) {
                // 現在一覧を維持して新規操作を終了
                return;
            }

            // レコードIDなしで共通フォーム表示処理を呼び出す
            this.openRecordForm();
        } catch (boundaryError) {
            // レコード作成・ファイル登録フォームの表示で発生したエラーを記録
            this.reportClientError(boundaryError, 'handleNewRecord', 'ui-event');
        }
    }

    /**
     * 選択レコードの削除
     */
    async handleDeleteSelected() {
        // 選択レコードの削除中の例外を捕捉
        try {
            // 権限なし、未選択、処理中の場合は削除を開始しない
            if (this.deleteDisabled) {
                // 現在一覧を維持して削除操作を終了
                return;
            }

            // 削除の進捗と結果を確認できる位置へ移動
            scrollToScreenStart(this.template.querySelector('lightning-card'));
            // 送信後の画面離脱を完了時に識別するため現在の接続を記録
            const connectionVersion = this.connectionVersion;
            // 削除送信後は同じ選択の再送を禁止
            this.isDeleting = true;
            // 削除前のメッセージを解除
            this.clearActionMessages();
            // Apex削除、結果通知、一覧更新を1つの処理単位で実行
            try {
                // カタログキーと選択IDをApex削除処理へ渡す
                const result = await deleteRecords({
                    // 許可された対象オブジェクトを解決するキーを指定
                    metricKey: this.metricKey,
                    // 現在選択中のレコードID一覧を指定
                    recordIds: this.selectedRowIds
                });
                // 旧画面の通知は破棄し、確定後の状態だけを取り直す
                if (connectionVersion !== this.connectionVersion) {
                    // 離脱中の確定結果を新しい接続に同期
                    await this.syncAfterDisconnectedDelete();
                    // 再接続先に以前の削除結果を通知しない
                    return;
                }
                // 1件以上削除できた場合だけ成功件数を利用者へ通知
                if (result.deletedCount > 0) {
                    // 成功件数と要求件数を利用者へ通知
                    this.showToast(
                        '削除しました',
                        `${result.deletedCount} / ${result.requestedCount}件を削除しました。`,
                        'success'
                    );
                }
                // 削除失敗がある場合は成功件数に応じた見出しで警告
                if (result.errors?.length) {
                    // 全件失敗を部分失敗と誤認させない警告見出しを選択
                    const warningTitle = result.deletedCount > 0 ? '一部削除できませんでした' : '削除できませんでした';
                    // 再取得後も失敗理由を読み返せるよう画面に残す
                    const message = createToastMessage(result.errors, '一部のレコードを削除できませんでした。');
                    // 再描画後も確認できるよう注意事項を保存
                    this.deleteNotice = { title: warningTitle, message };
                    // 削除できなかった行があることを即時通知
                    this.showToast(warningTitle, message, 'warning');
                }
                // 削除後の一覧を再取得して親件数を更新
                await this.refreshRecordsAndNotifyChange();
                // Apex削除失敗時は一覧をエラー状態へ移行
            } catch (error) {
                // 通信失敗時も送信済みの要求が反映された可能性がある
                if (connectionVersion !== this.connectionVersion) {
                    // 送信結果が不明でも次の表示で最新状態を照会
                    await this.syncAfterDisconnectedDelete();
                    // 再接続先に以前の削除結果を通知しない
                    return;
                }
                // 例外本文を記録せず、失敗した処理だけを通知
                // 応答がない場合は削除の成否を断定せず、同じ選択の再送を防ぐ
                const rejection = getApexMessage(error);
                if (!rejection) {
                    this.selectedRowIds = [];
                    this.reportClientError(error, 'handleDeleteSelected', 'processing');
                }
                this.errorTitle = rejection ? '削除に失敗しました' : '削除結果が不明です';
                this.errorMessage =
                    rejection || '削除結果を確認できませんでした。一覧を再読み込みして対象レコードを確認してください。';
                this.showToast(this.errorTitle, this.errorMessage, 'error');
            } finally {
                // 成否にかかわらず削除中状態を解除
                this.isDeleting = false;
            }
        } catch (boundaryError) {
            // 選択レコードの削除で発生したエラーを記録
            this.reportClientError(boundaryError, 'handleDeleteSelected', 'ui-event');
        }
    }

    /**
     * 切断をまたいだ削除要求の完了後に表示を同期
     */
    async syncAfterDisconnectedDelete() {
        // 親へのイベントが届かない間は再接続まで保留
        if (!this.componentConnected) {
            // 親へ通知できる次の接続まで同期を保留
            this.pendingDeleteRefresh = true;
            // 再接続時に親の件数と一覧をまとめて更新
            return;
        }
        // 接続済みの一覧と親の件数を同時に更新
        await this.refreshRecordsAndNotifyChange();
    }

    /**
     * レコード再取得と変更通知
     */
    async refreshRecordsAndNotifyChange() {
        // 更新済みレコードへの古い選択状態を解除
        this.selectedRowIds = [];
        // 一覧の再取得成否に依存させず確定した変更を親へ通知
        this.dispatchEvent(new CustomEvent('recordschanged'));
        // 保存・削除とは独立した再取得結果を表示
        await this.refreshRecords();
    }

    /**
     * レコードの再取得
     */
    async refreshRecords() {
        // 再取得完了まで一覧操作を抑止
        this.isRefreshing = true;
        // wireの最新結果を取得して表示を更新
        try {
            // キャッシュ更新が完了するまで待機
            const firstPageResult = this.firstPageWireResult ?? this.wiredSearchResult;
            // 保存・削除・期限切れ後は古い結果集合と履歴を破棄
            this.applySearchState(createSearchCriteriaState(this.searchTerm));
            // 先頭ページのカーソルなし要求を再実行
            await refreshApex(firstPageResult);
            // 同じ結果でwireが再通知されない場合も診断を解除
            this.clearSearchDiagnostic();
            // 復旧後に以前の取得エラーを残さない
            this.errorTitle = undefined;
            // 正常に再取得できたことを画面へ反映
            this.errorMessage = undefined;
        } catch (error) {
            // レコードの再取得で発生したエラーを記録
            this.reportClientError(error, 'refreshRecords', 'processing');
            // 先頭ページへの遷移中に失敗しても利用者が再試行できるようにする
            this.isSearchPending = false;
            // 古い一覧と選択を破棄して再取得の失敗を案内
            Object.assign(this, createSearchFailureState(error));
        } finally {
            // 成否にかかわらず手動の再試行を許可
            this.isRefreshing = false;
        }
    }

    /**
     * トースト通知
     */
    showToast(title, message, variant) {
        // 呼び出し元の内容をShowToastEventへ変換して送信
        this.dispatchEvent(
            new ShowToastEvent({
                // トースト見出しを設定
                title,
                // 利用者向け本文を設定
                message: errorNoticeText(message),
                // success、warning、errorの表示種別を設定
                variant
            })
        );
    }

    /**
     * 取引先の新規作成でタイプと入力項目を確定
     */
    async prepareAccountCreate(connectionVersion) {
        const options = getAccountTypeOptions(this.objectInfoResult?.data?.recordTypeInfos);
        // 既定タイプが候補にない場合も、利用可能なタイプだけで初期化
        const initial = options.find((option) => option.value === this.defaultRecordTypeId) ?? options[0];
        let recordTypeId = initial?.value ?? this.defaultRecordTypeId;
        if (options.length > 1) {
            recordTypeId = await ObjectRecordFormModal.open({
                size: 'small',
                label: '取引先のレコードタイプを選択',
                recordTypeOptions: options,
                recordTypeId
            });
            if (
                connectionVersion !== this.connectionVersion ||
                !options.some((option) => option.value === recordTypeId)
            ) {
                return undefined;
            }
        }

        // 既定の作成レイアウトは再利用し、別タイプの応答で上書きしない
        let layout = this.createLayoutResult;
        if (recordTypeId !== this.defaultRecordTypeId) {
            layout = await new Promise((resolve) => {
                this.pendingCreateLayout = resolve;
                this.selectedCreateTypeId = recordTypeId;
            });
            if (connectionVersion !== this.connectionVersion) {
                return undefined;
            }
        }
        if (layout?.error && options.length > 0) {
            throw layout.error;
        }
        const state =
            layout === this.createLayoutResult
                ? this.formViewState
                : createFormViewState({
                      config: this.config,
                      objectInfoResult: this.objectInfoResult,
                      createLayoutResult: layout,
                      editLayoutResult: this.editLayoutResult,
                      formWireState: this.formWireState
                  });
        if (state.createUnavailable) {
            this.showToast(
                '取引先を作成できません',
                '選択したレコードタイプで入力できる標準項目がありません。',
                'warning'
            );
            return undefined;
        }
        // 個人取引先のレイアウトでは姓・名と取引先名の二重送信を防止
        const label = options.find((option) => option.value === recordTypeId)?.label;
        return {
            recordTypeId,
            formSections: getPersonAccountFormSections(state.formSections),
            label: label ? `${label}を作成` : state.formTitle
        };
    }

    /**
     * レコードフォームの表示
     */
    async openRecordForm(recordId) {
        // 待機中に離脱した操作を再接続後へ持ち越さない
        const connectionVersion = this.connectionVersion;
        // 呼び出し元が待機しない非同期処理もこの画面で捕捉
        try {
            // 二重起動を拒否し、標準モーダルが戻すフォーカス先のボタンは保持
            if (this.showRecordForm) {
                // 入力フォーム表示中は一覧側の操作を保留
                return;
            }
            // 編集対象を確定
            this.clearActionMessages();
            this.formRecordId = recordId;
            // 選択モードの項目と見出しを構築
            this.updateFormState();
            // モーダルの終了まで同じ画面の再起動を抑止
            this.showRecordForm = true;
            // キーボード操作とフォーカス管理をLightningModalへ委譲
            try {
                let accountCreate;
                if (!recordId && this.config.objectApiName === 'Account') {
                    accountCreate = await this.prepareAccountCreate(connectionVersion);
                    if (!accountCreate) {
                        return;
                    }
                }
                // 対象と取得済み応答が一致するまで古いレイアウトを使わない
                if (
                    recordId &&
                    (this.editLayoutContext?.objectApiName !== this.layoutObjectApiName ||
                        this.editLayoutContext?.recordTypeId !== this.editRecordTypeId)
                ) {
                    // 古いレイアウトで項目と必須条件を決めない
                    await new Promise((resolve) => {
                        // レイアウトの応答後に編集を再開する通知先を保持
                        this.pendingEditLayout = resolve;
                    });
                    // 確定した編集レイアウトを表示モデルへ反映
                    this.updateFormState();
                }
                // 画面離脱後にモーダルを開かない
                if (!this.componentConnected || connectionVersion !== this.connectionVersion) {
                    // 以前の接続から届いた結果を破棄
                    return;
                }

                // 既定タイプで編集可能でも、対象レコードのレイアウトには入力欄がない場合がある
                if (recordId && this.formViewState.editUnavailable) {
                    // 空のフォームを開かず、一覧で別の操作を選べるようにする
                    this.showToast(
                        'このレコードを編集できません',
                        '対象のレコードタイプで編集できる標準項目がありません。',
                        'warning'
                    );
                    return;
                }

                // 個人取引先の編集時だけ複合項目と氏名の二重送信を防ぐ
                const editPerson =
                    recordId &&
                    this.config.objectApiName === 'Account' &&
                    this.rows.some((row) => row.id === recordId && row.isPersonAccount);
                // フォーム表示時点の設定を独立したモーダルへ渡す
                const result = await ObjectRecordFormModal.open({
                    size: 'large',
                    label: accountCreate?.label ?? this.formViewState.formTitle,
                    objectApiName: this.config.objectApiName,
                    objectLabel: this.config.objectLabel,
                    recordId,
                    recordTypeId: recordId
                        ? this.editRecordTypeId
                        : (accountCreate?.recordTypeId ?? this.defaultRecordTypeId),
                    formSections: editPerson
                        ? getPersonAccountFormSections(this.formViewState.formSections)
                        : (accountCreate?.formSections ?? this.formViewState.formSections),
                    isFileUpload: this.formViewState.isFileUploadObject
                });
                // キャンセルや標準の閉じる操作では一覧を再取得しない
                if (result && connectionVersion === this.connectionVersion) {
                    // 保存・アップロードの確定結果を通知
                    this.showToast(result.title, result.message, 'success');
                    // 再取得の失敗と保存結果を分けて親へ変更を通知
                    await this.refreshRecordsAndNotifyChange();
                }
            } catch (error) {
                // 例外本文を記録せず、失敗した処理だけを通知
                if (connectionVersion !== this.connectionVersion)
                    // 離脱前の応答で再接続先を更新しない
                    return;
                // 現在のフォームの失敗だけを表示
                this.reportClientError(error, 'openRecordForm', 'processing');
                // モーダル起動に失敗しても利用者が再試行できるようにする
                this.showToast(
                    'フォームを開けませんでした',
                    reduceErrors(error, '時間をおいてもう一度お試しください。'),
                    'error'
                );
            } finally {
                // 前の画面の終了処理が新しいフォームを閉じないようにする。
                if (connectionVersion === this.connectionVersion) {
                    this.selectedCreateTypeId = undefined;
                    // 閉じたフォームの編集対象を次の操作へ持ち越さない
                    this.formRecordId = undefined;
                    // 派生状態の再生成が失敗しても再起動を可能にしておく
                    this.showRecordForm = false;
                    // 作成モードの派生状態へ戻す
                    this.updateFormState();
                }
            }
        } catch (error) {
            // 未処理のPromise拒否を画面外へ伝播させない
            this.reportClientError(error, 'openRecordForm', 'async-operation');
        }
    }

    /**
     * フォーム表示状態の更新
     */
    updateFormState() {
        // 最新入力からUI API wireへ渡す軽量状態を生成
        const nextFormWireState = createFormWireState({
            // Apexが返した対象オブジェクト設定を渡す
            config: this.config,
            // 既定レコードタイプを含むUI API応答を渡す
            objectInfoResult: this.objectInfoResult,
            // CreateまたはEditを判定するレコードIDを渡す
            formRecordId: this.formRecordId
        });
        // wire入力が変わった場合だけリアクティブ状態を差し替え
        if (hasFormWireInputChanged(this.formWireState, nextFormWireState)) {
            // 同値の再代入によるUI API wireの再実行循環を防止
            this.formWireState = nextFormWireState;
        }
        // 最新のwire応答から高コストなフォーム構造を1度だけ生成
        this.formViewState = createFormViewState({
            // Apexが返した対象オブジェクト設定を渡す
            config: this.config,
            // 項目属性と権限情報を含むUI API応答を渡す
            objectInfoResult: this.objectInfoResult,
            // 作成用のページレイアウト応答を渡す
            createLayoutResult: this.createLayoutResult,
            // 編集用のページレイアウト応答を渡す
            editLayoutResult: this.editLayoutResult,
            // 作成または編集モードを判定するレコードIDを渡す
            formRecordId: this.formRecordId,
            // 最新入力から生成したフォーム方式とwire条件を渡す
            formWireState: nextFormWireState
        });
    }
}
