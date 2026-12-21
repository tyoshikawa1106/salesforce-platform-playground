import { shouldUpdateDiagnostic } from 'c/lwcDiagnosticUtils';
import { reduceErrors, errorNoticePreview } from 'c/salesforceApiUtils';
import { clientErrorDetails } from './caseEmailMessageListLogic';
import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import getEmailMessageCount from '@salesforce/apex/CaseEmailMessageController.getEmailMessageCount';
import getEmailMessages from '@salesforce/apex/CaseEmailMessageController.getEmailMessages';
import {
    LOAD_ERROR_MESSAGE,
    createCardTitle,
    createEmptyPaginationState,
    createInitialPageState,
    createNextPageState
} from './caseEmailMessageListLogic';

/**
 * ケースのメール履歴
 */
export default class CaseEmailMessageList extends LightningElement {
    /**
     * メール取得エラーの要約
     */
    get errorMessagePreview() {
        // 利用者向けのエラーを通知欄に収まる長さで返す
        return errorNoticePreview(this.errorMessage);
    }

    /**
     * 追加読み込みエラーの要約
     */
    get loadMoreErrorMessagePreview() {
        // 追加読み込みの失敗理由を通知欄に収まる長さで返す
        return errorNoticePreview(this.loadMoreErrorMessage);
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
     * 子コンポーネントのエラー通知
     */
    errorCallback(error) {
        // 子コンポーネントの例外を画面に記録
        this.reportClientError(error, 'errorCallback', 'child-component');
    }

    // レコードページから表示中CaseのIDを受け取る
    _recordId;
    // ケース切り替えと初期ページ再取得を識別する世代
    paginationGeneration = 0;
    // 同じケースへ戻った場合も以前の取得処理から操作状態を分離
    caseVersion = 0;

    /**
     * 表示中のケース ID
     */
    @api
    get recordId() {
        // 親から設定されたケースIDを返却
        return this._recordId;
    }

    /**
     * 表示対象ケースの切り替え
     */
    set recordId(value) {
        // 表示対象ケースの切り替え中の例外を捕捉
        try {
            // 同じケースの再設定では取得状態を維持
            if (value === this._recordId) {
                // 不要な世代更新を省略
                return;
            }
            // 以前のケース向け応答を無効化
            this.paginationGeneration++;
            // 以前のケースの通信完了を待たず、次の件数応答から一覧取得を許可
            this.caseVersion++;
            this.isLoadingInitialPage = false;
            this.isRefreshing = false;
            // 新しいケースをwireへ渡す
            this._recordId = value;
            // 切り替え先の件数を受け取る前に以前のwireを更新しない
            this.wiredEmailMessageCountResult = undefined;
            // 切り替え前の件数を新しいケースの見出しから除外
            this.totalEmailMessageCount = 0;
            // 新しいケースで以前の一覧とカーソルを使用しない
            Object.assign(this, createEmptyPaginationState());
            // 同じケースへ戻った場合も初期ページを取り直す
            this.loadedRecordId = undefined;
            // 新しいケースの初期ページが届くまで操作を待つ
            this.hasLoadedInitialPage = false;
            // 診断情報もケース単位で破棄し、次の正常な一覧に残さない
            this.clientError = undefined;
            // 前の失敗表示を解除して次の結果に備える
            this.errorMessage = undefined;
            // 前のケースの追加取得エラーを破棄
            this.loadMoreErrorMessage = undefined;
            // 古い追加取得の完了を待たず新しいケースを操作可能にする
            this.isLoadingMore = false;
        } catch (boundaryError) {
            // 表示対象ケースの切り替えで発生したエラーを記録
            this.reportClientError(boundaryError, 'recordId', 'ui-event');
        }
    }

    // 取得済みメールを表示順に保持
    emailMessages = [];
    // 初期取得または再取得失敗時の全体エラーを保持
    errorMessage;
    // 追加取得失敗時の一覧内エラーを保持
    loadMoreErrorMessage;
    // Caseに紐づくメールの総件数を保持
    totalEmailMessageCount = 0;
    // 次ページを取得できる状態を保持
    hasNextPage = false;
    // 追加取得へ引き継ぐSalesforce標準PaginationCursorを保持
    paginationCursor;
    // 次ページ取得を開始する0始まりの位置を保持
    nextIndex;
    // 初期ページの取得完了状態を保持
    hasLoadedInitialPage = false;
    // 初期ページ取得中の重複呼び出しを抑止
    isLoadingInitialPage = false;
    // 初期ページを反映済みのCase IDを保持
    loadedRecordId;
    // 手動再読み込み中の操作抑止状態を保持
    isRefreshing = false;
    // 追加ページ取得中の操作抑止状態を保持
    isLoadingMore = false;
    // 総件数のrefreshApexに使うwireレスポンスを保持
    wiredEmailMessageCountResult;

    /**
     * メール総件数の取得
     */
    @wire(getEmailMessageCount, { caseId: '$recordId' })
    wiredEmailMessageCount(result) {
        // メール総件数の取得中の例外を捕捉
        try {
            // 手動再読み込みに使えるwireレスポンスを保存
            this.wiredEmailMessageCountResult = result;
            // 成功データとエラーを排他的に参照
            const { data, error } = result;

            // 0件を含む取得成功時は初期ページを命令的に取得
            if (data !== undefined) {
                // 他の処理の診断は残し、この取得処理の復旧時だけ解除
                if (this.clientError?.operation === 'wiredEmailMessageCount') {
                    this.clientError = undefined;
                }
                // Apexの整数値をJavaScript数値へ統一
                this.totalEmailMessageCount = Number(data);
                // 手動再読み込み以外で未取得のCaseだけ初期ページを読み込む
                if (!this.isRefreshing && this.loadedRecordId !== this.recordId) {
                    // 件数取得から復旧した場合だけエラーを解除し、一覧の失敗は再試行まで保持
                    this.errorMessage = undefined;
                    // 別Caseの一覧とページング状態を表示前に破棄
                    Object.assign(this, createEmptyPaginationState());
                    // 新しいCaseの初期ページを待つ状態へ戻す
                    this.hasLoadedInitialPage = false;
                    // AuraEnabled応答としてPaginationCursorを受け取る
                    this.loadInitialPage();
                }
                // 件数取得失敗時は一覧を表示せず全体エラーへ移行
            } else if (error) {
                // Salesforceから返った失敗の取得元を診断表示
                this.reportClientError(error, 'wiredEmailMessageCount', 'wire');
                // 件数取得失敗前に開始したページ応答を無効化
                this.paginationGeneration++;
                // 無効化した追加取得の完了を待たず操作状態を解除
                this.isLoadingMore = false;
                // 件数取得エラー時の初期値
                this.totalEmailMessageCount = 0;
                // 以前の一覧とページング状態を共通処理で破棄
                Object.assign(this, createEmptyPaginationState());
                // 件数取得が復旧した場合は同じCaseの初期ページも再取得
                this.loadedRecordId = undefined;
                // エラー応答を初期取得の完了として記録
                this.hasLoadedInitialPage = true;
                // Salesforceエラーを利用者向け文言へ変換
                this.errorMessage = reduceErrors(error, LOAD_ERROR_MESSAGE);
            }
        } catch (boundaryError) {
            // メール総件数の取得で発生したエラーを記録
            this.reportClientError(boundaryError, 'wiredEmailMessageCount', 'wire');
        }
    }

    /**
     * 先頭ページの取得
     */
    async loadInitialPage() {
        // 現在の件数が確定した場合だけ初期取得へ進む
        if (!this.recordId || this.isLoadingInitialPage || this.wiredEmailMessageCountResult?.data === undefined) {
            // 件数取得の復旧または現在の初期取得完了を待つ
            return;
        }

        // ケース変更と同じケースでの件数取得失敗を区別
        const version = this.caseVersion;
        // 新しい初期一覧へ以前の追加ページを混在させない
        const generation = ++this.paginationGeneration;
        // 初期一覧の取得が追加取得に代わって操作を管理
        this.isLoadingMore = false;
        // 初期ページ取得中の重複操作を抑止
        this.isLoadingInitialPage = true;

        // 先頭ページの取得と表示変換の失敗を一括処理
        try {
            // 初回カーソル作成と先頭ページ取得を同じ要求で実行
            const page = await getEmailMessages({
                caseId: this.recordId,
                paginationCursor: null,
                startIndex: 0
            });
            // 表示対象が変わった場合は古いCaseの応答を反映しない
            if (generation !== this.paginationGeneration) {
                // 無効になった応答を破棄
                return;
            }
            // 行変換と次ページ状態更新をまとめて実行
            this.applyInitialPage(page, page.paginationCursor);
            // 初期ページを反映したCase IDを記録
            this.loadedRecordId = this.recordId;
            // 再取得成功時は以前の全体エラーを解除
            this.errorMessage = undefined;
            // 取得失敗時は古い一覧を残さず全体エラーへ移行
        } catch (error) {
            // 表示対象が変わった場合は古いCaseのエラーを反映しない
            if (generation !== this.paginationGeneration) {
                // 無効になった応答を破棄
                return;
            }
            // 先頭ページの取得で発生したエラーを記録
            this.reportClientError(error, 'loadInitialPage', 'processing');
            // 以前の一覧とページング状態を共通処理で破棄
            Object.assign(this, createEmptyPaginationState());
            // 同じCaseで自動再試行し続けないよう取得済み対象を記録
            this.loadedRecordId = this.recordId;
            // Salesforceエラーを利用者向け文言へ変換
            this.errorMessage = reduceErrors(error, LOAD_ERROR_MESSAGE);
            // 成否にかかわらず初期取得状態を確定
        } finally {
            // 別ケースで開始済みの初期取得ロックは解除しない
            if (version === this.caseVersion) {
                this.isLoadingInitialPage = false;
                if (generation === this.paginationGeneration) {
                    this.hasLoadedInitialPage = true;
                } else if (!this.isRefreshing && this.loadedRecordId !== this.recordId) {
                    // 同じケースで件数が復旧した場合だけ取得し直す
                    this.loadInitialPage();
                }
            }
        }
    }

    /**
     * メールの有無
     */
    get hasEmailMessages() {
        // 一覧の要素数をテンプレート用真偽値へ変換
        return this.emailMessages.length > 0;
    }

    /**
     * 件数不一致の表示条件
     */
    get showCountMismatch() {
        // 最終ページまで取得したときだけ、標準カーソルの表示上限内で件数を照合
        return (
            this.hasLoadedInitialPage &&
            !this.isBusy &&
            !this.hasNextPage &&
            this.emailMessages.length !== Math.min(this.totalEmailMessageCount, 100000)
        );
    }

    /**
     * メール履歴が空の場合の案内
     */
    get emptyListMessage() {
        // 件数と一覧の再取得が完了してから結果を表示
        if (!this.hasLoadedInitialPage || this.isBusy)
            // 取得中は該当なしの案内を保留
            return '';
        // 別々に取得した件数と一覧に食い違いがあれば手動更新を案内
        return this.totalEmailMessageCount > 0
            ? '件数と一覧が一致していません。「再読み込み」で最新のメールを確認してください。'
            : 'このケースに紐づくメールメッセージはありません。';
    }

    /**
     * メール一覧の見出し
     */
    get cardTitle() {
        // 取得状態と総件数に応じたタイトル生成をLogicへ委譲
        return createCardTitle({
            // 初期ページ取得済みかどうかを渡す
            hasLoaded: this.hasLoadedInitialPage,
            // 全体エラーの有無を渡す
            errorMessage: this.errorMessage,
            // COUNTで取得した総件数を渡す
            totalCount: this.totalEmailMessageCount
        });
    }

    /**
     * メール一覧の処理状態
     */
    get isBusy() {
        // いずれかの非同期処理中は重複操作を抑止
        return this.isLoading || this.isRefreshing || this.isLoadingMore;
    }

    /**
     * 初回読み込み状態
     */
    get isLoading() {
        // 成功または失敗が確定していない間だけ読込中とする
        return !this.errorMessage && !this.hasLoadedInitialPage;
    }

    /**
     * メール一覧の再読み込み
     */
    async handleRefresh() {
        // メール一覧の再読み込み中の例外を捕捉
        try {
            // 件数wireの初期化前は整合した再取得を開始しない
            if (!this.wiredEmailMessageCountResult || this.isBusy) {
                // wire応答が届くまで再読み込みを終了
                return;
            }

            // 件数再取得の応答先を表示ケースと世代で固定
            const version = this.caseVersion;
            // ケース変更後に件数取得のエラーを反映しないため世代を保持
            const generation = this.paginationGeneration;
            // 再取得完了まで操作を抑止
            this.isRefreshing = true;
            // 新しい再取得開始時に追加取得エラーを解除
            this.loadMoreErrorMessage = undefined;
            // 前回の処理の診断を解除
            this.clientError = undefined;
            this.errorMessage = undefined;
            // 総件数と初期ページを順番に再取得
            try {
                // 先に総件数を最新化
                await refreshApex(this.wiredEmailMessageCountResult);
                // 旧ケースの件数更新を契機に切替先を再取得しない
                if (version !== this.caseVersion || generation !== this.paginationGeneration) {
                    return;
                }
                // 続けて初期ページと新しいPaginationCursorを取得
                await this.loadInitialPage();
                // 再取得失敗時はカード全体をエラー状態へ移行
            } catch (error) {
                // ケース変更後は以前の件数取得エラーを破棄
                if (version !== this.caseVersion || generation !== this.paginationGeneration) {
                    // 現在ケースの取得状態を維持
                    return;
                }
                // メール一覧の再読み込みで発生したエラーを記録
                this.reportClientError(error, 'handleRefresh', 'processing');
                // どちらかの失敗をカード全体のエラーへ反映
                this.errorMessage = reduceErrors(error, LOAD_ERROR_MESSAGE);
                // 成否にかかわらず操作抑止を解除
            } finally {
                // 切り替え先の再読み込みは、そのケースの処理だけが解除する
                if (version === this.caseVersion) {
                    this.isRefreshing = false;
                    if (this.loadedRecordId !== this.recordId && !this.isLoadingInitialPage) {
                        // 件数取得が同じケースで復旧した場合に未取得の一覧を要求
                        this.loadInitialPage();
                    }
                }
            }
        } catch (boundaryError) {
            // メール一覧の再読み込みで発生したエラーを記録
            this.reportClientError(boundaryError, 'handleRefresh', 'ui-event');
        }
    }

    /**
     * メールの追加読み込み
     */
    async handleLoadMore() {
        // メールの追加読み込み中の例外を捕捉
        try {
            // 次ページなしまたは処理中の場合は重複取得しない
            if (!this.hasNextPage || this.isBusy) {
                // 現在一覧を維持して追加取得を終了
                return;
            }

            // 応答先となるケースと一覧の世代を固定
            const generation = this.paginationGeneration;
            // 取得開始時のケースを保持
            const targetRecordId = this.recordId;
            // 取得開始時のカーソルを保持
            const paginationCursor = this.paginationCursor;
            // 追加取得完了まで操作を抑止
            this.isLoadingMore = true;
            // 再試行開始時は以前の追加取得エラーを解除
            this.loadMoreErrorMessage = undefined;
            // 前回の処理の診断を解除
            this.clientError = undefined;
            // 次ページ取得と一覧追加を1つの処理単位で実行
            try {
                // 現在のPaginationCursorと次indexでApexを命令的に呼び出す
                const page = await getEmailMessages({
                    // 表示中Caseだけを検索対象に指定
                    caseId: targetRecordId,
                    // 前回応答のPaginationCursorを引き継ぐ
                    paginationCursor,
                    // 前回応答の次indexから取得を再開
                    startIndex: this.nextIndex
                });
                // 別ケースまたは再取得後の一覧には古い応答を反映しない
                if (generation !== this.paginationGeneration || targetRecordId !== this.recordId) {
                    // 現在の一覧とページ位置を維持
                    return;
                }
                // 追加ページを既存一覧へ連結した次状態をまとめて反映
                Object.assign(
                    this,
                    createNextPageState({
                        // Apexが返した追加ページを渡す
                        page,
                        // 現在表示中の一覧を渡す
                        emailMessages: this.emailMessages,
                        // 初回に直接取得したPaginationCursorを維持
                        paginationCursor
                    })
                );
                // 追加取得失敗時は現在一覧を維持してエラーだけを表示
            } catch (error) {
                // 古い取得の失敗で現在の一覧へエラーを出さない
                if (generation !== this.paginationGeneration || targetRecordId !== this.recordId) {
                    // 新しい取得の状態を維持
                    return;
                }
                // メールの追加読み込みで発生したエラーを記録
                this.reportClientError(error, 'handleLoadMore', 'processing');
                // 初期一覧を残したまま追加取得エラーだけを表示
                this.loadMoreErrorMessage = reduceErrors(error, LOAD_ERROR_MESSAGE);
                // 成否にかかわらず追加取得の操作抑止を解除
            } finally {
                // 成否にかかわらず追加取得状態を解除
                if (generation === this.paginationGeneration) {
                    // 現在世代の追加取得だけ操作抑止を解除
                    this.isLoadingMore = false;
                }
            }
        } catch (boundaryError) {
            // メールの追加読み込みで発生したエラーを記録
            this.reportClientError(boundaryError, 'handleLoadMore', 'ui-event');
        }
    }

    /**
     * 先頭ページの表示
     */
    applyInitialPage(page, paginationCursor) {
        // 初期ページから生成した一覧とページング状態をまとめて反映
        Object.assign(this, createInitialPageState(page, paginationCursor));
    }
}
