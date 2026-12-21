import {
    MULTILINE_CELL_STYLE,
    TableColumnsMixin,
    createExportCancellation,
    getApexMessage,
    reduceErrors,
    multipleErrorLines,
    scrollToScreenStart
} from 'c/salesforceApiUtils';
import { shouldUpdateDiagnostic } from 'c/lwcDiagnosticUtils';
import { LightningElement } from 'lwc';
import getApiAuthentication from '@salesforce/apex/ObjectExplorerController.getApiAuthentication';
import getApiAuthenticationUrl from '@salesforce/apex/ObjectExplorerController.getApiAuthenticationUrl';
import revokeApiAuthentication from '@salesforce/apex/ObjectExplorerController.revokeApiAuthentication';
import { fieldTableColumns, safeClientDiagnostic } from './objectExplorerLogic';
import locale from '@salesforce/i18n/locale';
import timeZone from '@salesforce/i18n/timeZone';
import hasViewSetup from '@salesforce/userPermission/ViewSetup';
import hasModifyDataClassification from '@salesforce/userPermission/ModifyDataClassification';
import hasCustomizeApplication from '@salesforce/userPermission/CustomizeApplication';
import LightningConfirm from 'lightning/confirm';
import CsvExportModal from 'c/csvExportModal';
import getClassifyData from '@salesforce/apex/ObjectExplorerController.getClassifyData';
import saveClassifyData from '@salesforce/apex/ObjectExplorerController.saveClassifyData';
import searchClassifyOwners from '@salesforce/apex/ObjectExplorerController.searchClassifyOwners';
import resolveClassifyOwners from '@salesforce/apex/ObjectExplorerController.resolveClassifyOwners';
import searchObjects from '@salesforce/apex/ObjectExplorerController.searchObjects';
import getObjectInfo from '@salesforce/apex/ObjectExplorerController.getObjectInfo';
import getFieldAudit from '@salesforce/apex/ObjectExplorerController.getFieldAudit';
import { classifyInput, createOwnerOptions } from './objectExplorerClassifyLogic';
import { structureFieldView } from './objectExplorerFieldLogic';
import {
    CsvInputError,
    CLASSIFY_CSV_LIMITS,
    classifyOwnerBatches,
    mergeClassifyOwners,
    csvParts,
    csvFileName,
    readClassifyCsv,
    applyClassifyCsv
} from './objectExplorerCsv';
import {
    apiDiagnosticCode,
    classificationErrorGroups,
    clientErrorDetails,
    fieldListView,
    classifySummary,
    visibleRelations,
    buildRelationBoard,
    classifyBatches,
    applyClassifyBatch,
    classifyFieldView,
    createClassifyEdits,
    classifyChanges,
    objectOptionWindow,
    objectOptionScrollTop,
    objectOptionStart
} from './objectExplorerLogic';

// 構造と分類編集で共通のページ件数
const FIELD_PAGE_SIZE = 1000;
// 表の初期描画と追加描画の行数
const FIELD_BATCH_SIZE = 50;

/**
 * CSV ファイルの組み立て
 */
function buildCsvBlob(groups, current, progress) {
    // 完了したグループのテキストだけを保持
    const parts = [];
    /**
     * CSV データの追加
     */
    function appendNext() {
        // キャンセル後は次のグループもファイルも作成しない。
        if (!current())
            // 中断済みの出力ではファイルを生成しない
            return undefined;
        // 次のグループを必要になった時点で整形する。
        const { value, done } = groups.next();
        // 全件を処理した場合だけブラウザへ渡せるファイルにする。
        if (done)
            // 完成した断片を一つの保存ファイルへ結合
            return new Blob(parts, { type: 'text/plain' });
        // 見出しを含むCSVテキストを順番に保持
        parts.push(value.text);
        // 見出しを除いた累積明細数を通知
        progress(value.count);
        // 次の描画で出力の継続可否を再確認
        return new Promise(requestAnimationFrame).then(appendNext);
    }
    // 先頭の見出しから作成を開始
    return appendNext();
}

/**
 * オブジェクトエクスプローラー
 */
export default class ObjectExplorer extends TableColumnsMixin(LightningElement) {
    // ページ移動や絞り込み後も利用者の列設定を維持する。
    columnWidths = {};
    // 説明とヘルプは値に関係なく初期表示から改行を維持する。
    multilineCellStyle = MULTILINE_CELL_STYLE;
    wrappedColumns = { description: true, help: true };

    /** 表示列と列ごとの設定 */
    get table() {
        return this.tableView(fieldTableColumns(this.isReference));
    }

    /** 選択済みルックアップの表示 */
    get selectedLookupClass() {
        // 操作できない間はSLDSの非活性表示を適用する。
        return (
            'slds-input_faux slds-combobox__input slds-combobox__input-value' + (this.busy ? ' slds-is-disabled' : '')
        );
    }

    /** 選択済みルックアップのフォーカス可否 */
    get selectedLookupTabIndex() {
        // 非活性時はクリックとTabのどちらでもフォーカスを受け取らない。
        return this.busy ? null : 0;
    }

    /**
     * 画面エラーの一覧
     */
    get screenErrorMessages() {
        // 画面に表示する通知をまとめる
        const messages = [
            { key: 'candidates', text: this.candidateError },
            { key: 'object', text: this.error },
            {
                key: 'classification',
                text: this.detail && this.isClassify && this.classifyNoticeIsError && this.classifyNotice
            },
            { key: 'structureClassification', text: this.detail?.classificationNotice },
            { key: 'audit', text: this.detail && this.auditNotice }
        ];
        // 本文がある通知だけを表示用に整形
        return messages
            .filter((message) => message.text)
            .map((message) => ({ ...message, lines: multipleErrorLines(message.text) }));
    }

    /**
     * 画面エラーの有無
     */
    get hasScreenErrors() {
        // 認証後に表示可能なエラーがあるか判定
        return (
            this.apiAuthenticationReady &&
            Boolean(this.clientError || this.screenErrorMessages.length || this.hasCsvErrors || this.hasSaveErrors)
        );
    }

    /**
     * 分類設定エラーのグループ化
     */
    get classificationErrorGroups() {
        // 分類画面のエラーを原因別に整理
        return this.detail && this.isClassify ? classificationErrorGroups(this.csvErrors, this.saveErrors) : [];
    }

    /**
     * 分類設定の通知表示判定
     */
    get showClassifyNotice() {
        // 保存中やエラー時は通常の案内を抑止
        return (
            this.showDetail &&
            this.isClassify &&
            !this.classifyNoticeIsError &&
            !this.saveInProgress &&
            Boolean(this.classifyNotice)
        );
    }

    // 認証を画面全体で共有し、秘密やトークンは保持しない
    apiAuthenticationStatus = 'CHECKING';
    // 確認失敗と未認証の公開案内を分けて表示
    apiAuthenticationMessage = '';
    // 標準APIから返された認証開始URLだけをリンクへ渡す
    apiAuthenticationUrl = '';
    // 認証要求の重複送信と古い応答の採用を防ぐ
    apiAuthenticationChecking = false;
    // 画面終了後や再確認前の応答を破棄する世代
    apiAuthenticationSequence = 0;
    // 初期状態の確認完了前に認証が必要な通信を始めない
    apiAuthenticationPromise;
    /**
     * オブジェクト探索画面の表示判定
     */
    get showExplorer() {
        // 設定参照を許可されているか確認
        if (this.setupAccessDenied) {
            // 設定を参照できない場合は探索画面を非表示
            return false;
        }
        // 初回確認中と未認証時は空の枠を表示し、確認不能時は案内のみにする
        return (
            this.apiAuthenticationReady ||
            this.apiAuthenticationStatus === 'REQUIRED' ||
            (this.apiAuthenticationSequence === 1 && this.apiAuthenticationPending)
        );
    }
    /**
     * 認証前の初期表示を含む表示モード
     */
    get displayMode() {
        // 認証前の表示を構造参照に限定
        return this.apiAuthenticationReady ? this.mode : 'reference';
    }
    /**
     * オブジェクト構造の表示判定
     */
    get showReference() {
        // 構造参照の表示を判定
        return this.displayMode === 'reference';
    }
    /** 関連図をまだ表示できない起点取得中の判定 */
    get loadingRelations() {
        // 関連図の取得後は項目一覧だけを待機表示にする
        return this.isReference && this.rootLoading && !this.root;
    }
    /** 先に表示した関連図に対応する項目情報の取得状態 */
    get loadingRootFields() {
        // 監査情報と分類を揃えるまで不完全な一覧を表示しない
        return this.isReference && this.rootLoading && Boolean(this.root) && !this.detail;
    }
    /**
     * 認証済みの起点オブジェクトの表示判定
     */
    get showRoot() {
        // 認証済みで起点がある場合に関連を表示
        return this.apiAuthenticationReady && this.root;
    }
    /**
     * 認証済みのオブジェクト詳細の表示判定
     */
    get showDetail() {
        // 認証済みで選択対象がある場合に詳細を表示
        return this.apiAuthenticationReady && this.detail;
    }
    /**
     * 表示モードと検索条件の無効判定
     */
    get searchControlsDisabled() {
        // 認証前と取得中は検索を制限
        return !this.apiAuthenticationReady || this.busy;
    }
    /**
     * API 認証の要否
     */
    get apiAuthenticationRequired() {
        // 認証待ちと未認証を区別
        return !this.apiAuthenticationReady && !this.apiAuthenticationPending;
    }
    /**
     * API の利用可否
     */
    get apiAuthenticationReady() {
        // 認証済みの状態だけを許可
        return this.apiAuthenticationStatus === 'AUTHENTICATED';
    }
    /**
     * API 認証の待機状態
     */
    get apiAuthenticationPending() {
        // 設定参照の拒否を認証待ちと区別
        if (this.setupAccessDenied) {
            // 権限不足時は確認中の表示を抑止
            return false;
        }
        // 確認処理と接続準備の進行を判定
        return (
            this.apiAuthenticationStatus === 'CHECKING' ||
            (this.apiAuthenticationChecking && !this.apiAuthenticationReady)
        );
    }
    /**
     * API認証の進捗
     */
    get apiAuthenticationProgress() {
        // 認証の段階に応じた進捗を表示
        return this.apiAuthenticationStatus === 'CHECKING'
            ? '認証状態を確認しています…'
            : '認証開始URLを取得しています…';
    }
    /**
     * API 認証操作の無効判定
     */
    get apiAuthenticationDisabled() {
        // 認証確認中と更新中の操作を制限
        return this.apiAuthenticationChecking || this.busy || this.saving;
    }

    /**
     * API 認証状態の再取得
     */
    async refreshApiAuthentication() {
        // 終了した画面から認証確認を開始しない
        if (!this.componentConnected)
            // 未接続の画面から認証確認を開始しない
            return false;
        // 後続の要求から古いURLや案内が戻らないよう固定
        const sequence = ++this.apiAuthenticationSequence;
        // 再確認が並行して走らないよう操作を固定
        this.apiAuthenticationChecking = true;
        // 前の認証フロー用URLを再利用しない
        this.apiAuthenticationUrl = '';
        // 状態確認と開始URL取得の待機を合わせて30秒に制限
        let deadline;
        // 認証状態と開始先を取得できない場合の案内を用意
        try {
            // 利用可能な環境では応答待ちの期限を設定
            deadline = typeof AbortSignal === 'undefined' ? undefined : AbortSignal.timeout?.(30000);
            // 期限超過を認証応答と並行して監視
            const timeout =
                deadline &&
                new Promise((resolve, reject) => {
                    // 待機期限に達したら認証確認を失敗として終了
                    deadline.onabort = () => reject(new Error('認証確認のタイムアウト'));
                });
            // 実行ユーザーの標準認証状態と同一組織への接続を確認
            let state;
            // 状態取得の失敗と開始先取得の失敗を分離
            try {
                // 実行ユーザーの接続状態を照会
                const request = getApiAuthentication();
                // 期限を利用できない環境では認証応答だけを待つ
                state = await (timeout ? Promise.race([request, timeout]) : request);
            } catch (error) {
                // 期限切れの応答を判定
                if (deadline?.aborted)
                    // 呼び出し側で案内するため元の失敗を伝達
                    throw error;
                // 接続確認の失敗だけでは標準認証URLの取得を妨げない
                state = {
                    status: 'UNAVAILABLE',
                    message:
                        'Salesforce APIの認証状態を確認できませんでした。認証をやり直すか、接続設定と権限を確認してください。'
                };
            }
            // 接続終了や別要求より古い結果を画面へ出さない
            if (!this.componentConnected || sequence !== this.apiAuthenticationSequence)
                // 旧画面の認証結果は採用しない
                return false;
            // サーバーが公開した状態と案内だけを保持
            this.apiAuthenticationStatus = state?.status || 'UNAVAILABLE';
            // 内部例外や認証情報ではなく公開メッセージを表示
            this.apiAuthenticationMessage =
                state?.message ||
                'Salesforce APIの認証状態を確認できませんでした。認証をやり直すか、接続設定と権限を確認してください。';
            // 接続確認と独立して認証をやり直すURLを取得
            if (!this.apiAuthenticationReady) {
                // 同じタブで標準OAuthへ移動するリンクを準備する
                const request = getApiAuthenticationUrl();
                // 制限時間内に届いた認証開始先を取得
                const url = await (timeout ? Promise.race([request, timeout]) : request);
                // 空のURLをクリック可能な認証操作とみなさない
                if (!url)
                    // 未確認の開始先で認証を進めない
                    throw new Error('認証開始URLを確認できません。');
                // 途中で別要求へ変わった場合はURLを破棄
                if (this.componentConnected && sequence === this.apiAuthenticationSequence)
                    // 検証済みの開始先だけをリンクに反映
                    this.apiAuthenticationUrl = url;
            }
            // 保存開始にも使うため、この要求で確認した結果を返す
            return this.apiAuthenticationReady;
        } catch (error) {
            // 古い要求の失敗で現在の認証を上書きしない
            if (this.componentConnected && sequence === this.apiAuthenticationSequence) {
                // 状態確認やURL取得の失敗を認証済み・未認証と推定しない
                // API応答本文やURLをエラーへ含めない
                const reason = this.apiAuthenticationStatus === 'UNAVAILABLE' ? this.apiAuthenticationMessage : '';
                // 期限超過による中断を識別
                if (deadline?.aborted) {
                    // URL取得の時間切れでも先に判明した接続エラーを残す
                    this.apiAuthenticationMessage = [
                        reason,
                        this.apiAuthenticationProgress +
                            ' 30秒以内に応答がありませんでした。ページを再読み込みしてください。'
                    ]
                        .filter(Boolean)
                        .join(' ');
                    // 時間切れの接続を利用不可に変更
                    this.apiAuthenticationStatus = 'UNAVAILABLE';
                    // 未確認の接続で操作を開始しない
                    return false;
                }
                // 公開可能な認証URLのエラーだけを選択
                const urlMessage = error?.body?.message?.startsWith('[OE-AUTH-URL]')
                    ? '認証開始 URL をこの組織の My Domain と照合できませんでした。'
                    : 'API認証を開始できませんでした。外部ログイン情報 SalesforceApi と、そのプリンシパル SalesforceApiUserPrincipal の利用権限を確認してページを再読み込みしてください。';
                // 認証開始先を取得できない状態に変更
                this.apiAuthenticationStatus = 'UNAVAILABLE';
                // 認証が必要な理由と取得エラーを併記
                this.apiAuthenticationMessage = [reason, urlMessage].filter(Boolean).join(' ');
            }
            // 古い表示状態を確認成功として使わない
            return false;
        } finally {
            // 期限監視の終了処理が必要か確認
            if (deadline)
                // 応答後にタイムアウト処理を解除
                deadline.onabort = null;
            // 別要求の確認中表示を古い要求から解除しない
            if (sequence === this.apiAuthenticationSequence)
                // 状態確認後に操作可否を更新
                this.apiAuthenticationChecking = false;
        }
    }
    /**
     * API 認証の開始
     */
    handleApiAuthenticationStart(event) {
        // 保存中や未準備のURLから認証を開始しない
        if (this.apiAuthenticationDisabled || !this.apiAuthenticationUrl)
            // 認証開始先が使えないときはリンクへの遷移を中止
            event.preventDefault();
    }
    /**
     * API 認証の解除
     */
    async handleApiAuthenticationRevoke() {
        // 確認中・保存中・未認証の重複操作を受け付けない
        if (!this.apiAuthenticationReady || this.apiAuthenticationDisabled || this.saving)
            // 認証状態と保存処理が確定するまで操作を保留
            return;
        // 確認を表示している間も画面操作と二重実行を止める
        const version = this.connectionVersion;
        // 離脱時に確認待ちだけを解除可能にする。
        this.pendingInput = 'revoke';
        // 確認待ちの二重操作を止める。
        this.busy = true;
        // 確認画面の失敗と解除要求後の結果不明を区別
        let submitted = false;
        // 削除APIの成否を内部情報を含めず公開する
        try {
            // 未保存入力がある場合は破棄されることを確認に含める
            const message =
                this.changeCount || this.hasInputErrors
                    ? 'API認証を解除しますか？未保存のデータ分類の変更は失われます。'
                    : 'この機能のAPI認証を解除しますか？';
            // 再確認では前回の確認表示失敗を解除
            this.clearOperationDiagnostic('handleApiAuthenticationRevoke');
            // 標準の確認ダイアログで本人の意思を確認
            const confirmed = await LightningConfirm.open({ label: '認証解除', message, theme: 'warning' });
            // キャンセルや画面終了後は認証情報を変更しない
            if (!confirmed || version !== this.connectionVersion || !this.componentConnected)
                // 未確認または離脱済みの要求を送信しない
                return;
            // 処理後の案内が見えるよう画面先頭へ移動
            scrollToScreenStart(this.template.querySelector('main'));
            // ここから先の通信失敗では解除済みかどうかを断定しない
            submitted = true;
            // 実行ユーザー本人の固定した認証情報だけを解除
            this.pendingInput = undefined;
            // 送信済みの解除と再接続後の状態取得の順序を固定
            this.revokePending = true;
            // 本人の認証情報だけを解除
            await revokeApiAuthentication();
            // 旧対象へ返る非同期応答を無効化
            this.detailSequence += 1;
            // 分類の古い読取結果も破棄
            this.classifySequence += 1;
            // 解除後は対象と未保存入力を残さず、認証前の画面へ戻す
            this.closeCandidates();
            // 以前のオブジェクト検索語を消去
            this.objectTerm = '';
            // 構造参照を初期表示に設定
            this.mode = 'reference';
            // 標準の参照元を初期選択
            this.incomingKind = 'standard';
            // 以前の起点を解除
            this.root = undefined;
            // 表示中の詳細を破棄
            this.detail = undefined;
            // 分類の編集内容を初期化
            this.classifyEdits = {};
            // 取得済みの分類を破棄
            this.classifyData = {};
            // 分類の再取得まで編集を制限
            this.classifyDataReady = false;
            // 変更件数と入力エラーを同じ時点でクリアする
            this.refreshClassifySummary();
            // 解除前の表示内容を操作できないよう先に非表示にする
            this.apiAuthenticationStatus = 'CHECKING';
            // 前回の認証案内を消去
            this.apiAuthenticationMessage = '';
            // 以前の認証リンクを無効化
            this.apiAuthenticationUrl = '';
        } catch (error) {
            // 通信失敗を解除成功とも解除失敗とも断定しない
            if (submitted) {
                // 状態が不明な間は操作領域を表示しない
                this.apiAuthenticationStatus = 'UNAVAILABLE';
                // 古い認証開始先を破棄
                this.apiAuthenticationUrl = '';
                // 元の例外や認証情報を表示しない固定案内を使用
                this.apiAuthenticationMessage =
                    'API認証の解除結果を確認できませんでした。画面を再読み込みして確認してください。';
            } else if (version === this.connectionVersion && this.componentConnected) {
                // 確認の失敗では認証状態や未保存入力を変更しない
                this.reportClientError(error, 'handleApiAuthenticationRevoke', 'confirmation');
            }
            // 結果不明や確認失敗では自動で認証確認を再送しない。
            return;
        } finally {
            // キャンセルや例外でも操作中状態を解除
            if (submitted || version === this.connectionVersion) {
                // 現在の確認または送信済みの要求だけがロックを解放
                this.pendingInput = undefined;
                // ロック解除後は接続時の認証確認を許可
                this.revokePending = false;
                // 新しい操作を受け付ける。
                this.busy = false;
            }
        }
        // 解除が完了してから現在の接続で認証状態を再確認
        if (this.componentConnected)
            // 進行中の認証確認を後続の処理と共有
            this.apiAuthenticationPromise = this.refreshApiAuthentication();
    }
    // エラー時だけ処理場所を表示し、通常の操作では診断表示を出さない
    clientError;
    /**
     * 画面エラーの記録
     */
    reportClientError(error, operation, phase, message = '', code = '') {
        // 処理位置と種類に、呼出元で指定した公開可能な理由を添付
        const apiCode = apiDiagnosticCode(message);
        // JSは固定理由を使用し、APIの公開理由と混同しない
        const diagnostic = safeClientDiagnostic(code || 'OE-JS-UNEXPECTED');
        // API応答から診断用のコードを抽出
        const details = {
            ...clientErrorDetails(error, operation, phase),
            code: apiCode || (error?.body ? 'OE-API-UNCLASSIFIED' : diagnostic.code),
            message: message || diagnostic.reason
        };
        // 直前と同じ診断なら表示を維持
        if (!shouldUpdateDiagnostic(this.clientError, details))
            // 同じ診断の再描画を省略
            return;
        // 今回のエラーを画面に反映
        this.clientError = { ...details, operation, phase };
    }

    /**
     * 再試行した操作の診断だけを解除する
     */
    clearOperationDiagnostic(operation) {
        // 待機中に別の操作が失敗していればその診断を維持
        if (this.clientError?.operation === operation) {
            // 復旧済みの失敗を非表示にする
            this.clientError = undefined;
        }
    }

    /**
     * 選択対象の取得に関する診断だけを解除する
     */
    clearDetailDiagnostic() {
        // CSVや認証など、選択操作と無関係な診断は残す
        const { operation, phase } = this.clientError || {};
        if (
            operation === 'loadRoot' ||
            operation === 'loadClassifyData' ||
            operation === 'readStructureClassification' ||
            operation === 'readObjectInfo' ||
            (operation === 'handleCard' && phase === 'object-info')
        ) {
            // 前の対象の診断を次の表示に持ち越さない
            this.clientError = undefined;
        }
    }
    /**
     * 子コンポーネントのエラー通知
     */
    errorCallback(error) {
        // 自分自身のイベント処理は各入口のtry/catchで別途捕捉
        this.reportClientError(error, 'errorCallback', 'child-component');
    }
    // DOMプロパティの公開範囲に依存せず画面の接続状態を管理
    componentConnected = false;
    // 確認・取込中の離脱では、その操作が保持するロックだけを解放
    pendingInput;
    // 解除を送信した後は結果の確定まで再接続時の認証確認を待つ。
    revokePending = false;
    // 未送信の後続処理と区別して、送信した一回分だけを追跡
    pendingSave;
    // 確認と分割保存を開始した画面接続を識別
    connectionVersion = 0;
    /**
     * 一覧の高さから差し引く本文上部の領域を計測
     */
    fitTableViewport = () => {
        // 案内の表示位置を取得
        const main = this.template.querySelector('main');
        // 非表示の画面へのスクロールを防止
        if (!main?.getClientRects().length)
            // 非表示の表では余白を再計算しない
            return;
        // スクロールによる移動量を除き、組織図や検索条件の高さには依存させない。
        const inset = Math.max(0, Math.ceil(main.getBoundingClientRect().top + window.scrollY));
        // ページ上部の占有分を表の高さ計算に反映
        main.style.setProperty('--c-table-page-inset', inset + 'px');
    };

    /**
     * 探索画面の初期化
     */
    connectedCallback() {
        // 設定参照の権限不足を確認
        if (this.setupAccessDenied) {
            // 権限不足時は後続処理を中止
            return;
        }
        // 画面が有効な間だけ保存確認や非同期応答を受け付ける
        this.componentConnected = true;
        // ブラウザのサイズ変更に合わせて表の高さを調整
        window.addEventListener('resize', this.fitTableViewport);
        // 初回は認証状態を確認し、未選択のオブジェクトを自動選択しない
        if (!this.revokePending)
            // 再確認の結果を待つため最新の要求を保持
            this.apiAuthenticationPromise = this.refreshApiAuthentication();
    }
    // 初期状態は参照専用
    mode = 'reference';
    // オブジェクト選択を共用する二つの作業モード
    get modeOptions() {
        // 構造参照を共通の表示候補に設定
        const options = [{ label: 'オブジェクト構造', value: 'reference' }];
        // 分類の編集権限に応じて選択肢を追加
        if (this.canEditClassifyData) {
            // 利用可能な表示に分類設定を追加
            options.push({ label: 'データ分類設定', value: 'classify' });
        }
        // 使用可能な表示モードを返却
        return options;
    }
    // 設定参照権限がない場合は認証前に画面の利用を停止
    get setupAccessDenied() {
        // 設定参照が許可されていない状態を判定
        return hasViewSetup !== true;
    }
    // 編集変更時だけ算出する件数を保持
    changeCount = 0;
    // 確定できない入力がある間は保存を許可しない
    inputErrorCount = 0;
    // 候補の開閉や再描画のたびに全行を走査しない
    saveErrors = [];
    // 項目定義と検索条件に対応する整列済み一覧を保持
    fieldView;
    // 構造の日時・ユーザー名は条件変更時だけ整形して保持
    structureView;
    // 分類の元データを項目API名で保持
    classifyData = {};
    // ページや検索条件を変えても編集値を保持
    classifyState = {};
    // 分類の表示モデルは現在のページに限定して保持
    classifyView;
    // 分類候補は組織の定義から取得
    classifyOptions = { ComplianceGroup: [], SecurityClassification: [], BusinessStatus: [] };
    // 未取得や失敗時は分類を編集できないようにする
    classifyDataReady = false;
    // 保存処理中は編集と画面遷移を固定
    saving = false;
    // 保存確認後から完了まで進捗通知を表示
    saveInProgress = false;
    // 保存要求ごとの確認済み成功数
    saveSuccessCount = 0;
    // 保存要求ごとの確認済み失敗数
    saveFailureCount = 0;
    // 処理結果と進捗の案内
    classifyNotice = '';
    // 初期状態では分類の案内を通常表示
    classifyNoticeIsError = false;

    /**
     * 分類設定の通知更新
     */
    setClassifyNotice(message, isError = false) {
        // 分類操作の結果を画面に通知
        this.classifyNotice = message;
        // エラーと通常の案内を区別
        this.classifyNoticeIsError = isError;
    }
    // CSVの検証エラーは既存の編集値と分けて保持
    csvErrors = [];
    // 古い分類読取の反映を抑止
    classifySequence = 0;
    // 古い所有者検索の反映を抑止
    ownerSequence = 0;
    // 必須の起点と詳細を別々に保持
    root;
    // 下部で表示する選択先の詳細
    detail;
    // 同じ相手でも参照方向ごとに選択を区別
    selectedKey = 'root';
    // 起点が変わるまで整列済みの関連を共有
    relations = [];
    // 関連の再生成が必要な起点の参照を保持
    relationSource;
    // 参照元は初期表示で単一参照先の通常項目だけにする
    incomingKind = 'standard';
    // 参照先の決まり方で関連項目を絞り込む選択肢
    incomingKindOptions = [
        { label: '通常の参照', value: 'standard' },
        { label: '多態参照', value: 'polymorphic' }
    ];
    // 対象が同じでも参照の種類が変わった場合は関連を再生成
    incomingKindSource;
    // 方向別の全カードを保持
    board = { incoming: [], outgoing: [] };
    // このオブジェクトを参照する項目の検索語
    incomingTerm = '';
    // このオブジェクトから参照する項目の検索語
    outgoingTerm = '';
    // 検索結果を標準候補UIへ渡す
    objectOptions = [];
    // オブジェクト検索語を保持
    objectTerm = '';
    // 入力欄の候補を開閉
    candidatesOpen = false;
    // 候補の強調位置を入力フォーカスと分離
    activeCandidateIndex = -1;
    // 候補全体のスクロール位置から描画する範囲を決定
    candidateScrollTop = 0;
    // 候補の自然な行高を仮想表示とキー移動で共有
    candidateRowHeight = 0;
    // 候補の余白と行のモデルを入力変更時だけ生成
    candidateView = objectOptionWindow([], -1, 0);
    // 候補取得中と該当なしを区別
    candidatesBusy = false;
    // 候補取得のエラーを構造取得のエラーから独立して管理
    candidateError;
    // 項目ラベルとAPI名に共通の検索語を保持
    fieldSearch = '';
    // 新しい選択の一覧を描画後に案内
    revealFields = false;
    // データ型の初期値はすべて
    fieldType = '';
    // 構造表示では初期状態で全項目を表示する。
    fieldChecks = {};

    /** 項目名の右に配置するチェックボックス */
    get structureFilters() {
        return [
            { name: 'standard', label: '標準' },
            { name: 'custom', label: 'カスタム' },
            { name: 'trackedOnly', label: '項目変更履歴' }
        ].map((filter) => ({ ...filter, checked: Boolean(this.fieldChecks[filter.name]) }));
    }

    // 項目のページ位置を保持
    fieldPage = 1;
    // 初期描画する項目を一回分に制限
    visibleFieldCount = FIELD_BATCH_SIZE;
    /**
     * 項目一覧の先頭表示
     */
    resetFieldWindow() {
        // 先頭の項目だけを初期描画
        this.visibleFieldCount = FIELD_BATCH_SIZE;
        // 項目表のスクロール領域を取得
        const table = this.template.querySelector('.c-table-scroll');
        // 描画済みの表だけ位置を調整
        if (table)
            // 表示条件の変更後は表の先頭を表示
            table.scrollTop = 0;
    }
    /**
     * 項目一覧の追加表示
     */
    showMoreFields(event) {
        // スクロールが発生した表を取得
        const table = event.currentTarget;
        // 現在のページで表示可能な行数を算出
        const limit = Math.min(FIELD_PAGE_SIZE, this.filtered.length - (this.fieldPage - 1) * FIELD_PAGE_SIZE);
        // 末尾に近づいた場合だけ項目を追加表示
        if (this.visibleFieldCount < limit && table.scrollHeight - table.scrollTop - table.clientHeight <= 800) {
            // スクロール位置に応じて次の項目群を表示対象に追加
            this.visibleFieldCount += FIELD_BATCH_SIZE;
            // 拡張した表示範囲へ分類の編集状態を反映
            this.refreshClassifyRows();
        }
    }
    /**
     * 前後のページの有無
     */
    get hasPreviousPage() {
        // 前の項目ページがあるか確認
        return this.fieldPage > 1;
    }
    /** 次ページの有無 */
    get hasNextPage() {
        // 次の項目ページがあるか確認
        return this.fieldPage * FIELD_PAGE_SIZE < this.filtered.length;
    }
    // 通信中は起点変更の二重実行を抑止
    busy = false;
    // 起点の取得中だけ古い関連図を非表示にする
    rootLoading = false;
    // 読み取り失敗を画面へ通知
    error = '';
    // 古い検索応答の上書きを防止
    searchSequence = 0;
    // 古い詳細応答の上書きを防止
    detailSequence = 0;
    // 絞り込み結果を保持し、ページ移動時の全件再計算を避ける
    filtered = [];
    // データ型の候補を項目取得時に生成
    typeOptions = [{ label: 'すべてのデータ型', value: '' }];
    // 画面幅の変化を監視し、配置だけを更新
    resizeObserver;
    // 標準APIを利用できない環境だけウィンドウの幅変更を監視
    resizeFallbackAttached = false;
    // 表示領域のリサイズ
    handleViewportResize = () => {
        // 画面外の要素を参照せず、現在の表示領域だけを測定
        try {
            // 表示領域の実測幅から列配置を更新
            this.syncViewportLayout(this.template.querySelector('.c-viewport')?.clientWidth);
        } catch (error) {
            // リサイズ通知内の例外を画面で処理
            // 幅変更時の障害を診断欄に記録
            this.reportClientError(error, 'handleViewportResize', 'layout');
        }
    };
    // 実際の表示領域に合わせて左右の列数を切り替える
    narrowRelations = false;
    // カード内容と検索条件が同じ場合は全カードの再測定を省く
    cardHeightSource;
    // 最後に測定した表示幅を保持
    cardHeightWidth;
    /**
     * 描画後のレイアウト調整
     */
    renderedCallback() {
        // 描画後のレイアウト調整中の例外を捕捉
        try {
            // 画面内の残り高さに合わせて表の表示領域を調整
            this.fitTableViewport();
            // 保存ボタンから離れたヘッダー直下の通知を開始時に一度だけ表示
            if (this.revealSaveProgress) {
                // 保存進捗への移動を一度で終了
                this.revealSaveProgress = false;
                // 処理後の案内が見えるよう画面先頭へ移動
                scrollToScreenStart(this.template.querySelector('main'));
            }
            // 選択先の一覧がDOMへ反映された後に移動
            if (this.revealFields && this.detail) {
                // 再描画のたびに画面を移動しない
                this.revealFields = false;
                // キーボード操作の続きも一覧から行えるようにする
                const heading = this.template.querySelector('.c-detail-title');
                // 非同期取得後の最新オブジェクト見出しへ案内
                heading?.focus({ preventScroll: true });
                // 図の下にある項目一覧を確実に見える位置へ置く
                heading?.scrollIntoView({ behavior: 'smooth', block: 'start' });
            }
            // 分類モードや起点取得中は表示幅の監視を解除
            if (!this.isReference || this.loadingRelations) {
                // 不要になった表示領域の監視を解除
                this.stopViewportObservation();
                // 監視対象のない状態で再登録を防止
                return;
            }
            // 描画されていない表示領域へ監視を登録しない
            const viewport = this.template.querySelector('.c-viewport');
            // 対象解除でDOMが消えた場合も以前の監視を残さない
            if (!viewport) {
                // 新しい監視対象に切り替える前に旧監視を解除
                this.stopViewportObservation();
                // 不要になった表示領域の監視を終了
                return;
            }
            // 再描画でも現在の表示幅とカード内容を反映
            this.syncViewportLayout(viewport.clientWidth);
            // 同じ表示領域へ監視を重複登録しない
            if (this.resizeObserver || this.resizeFallbackAttached) {
                // サイズ監視の二重登録を防止
                return;
            }
            // 対応環境では要素単位のサイズ変更を監視
            if (typeof ResizeObserver === 'function') {
                // 生成できてもDOMの監視を拒否される場合があるため登録まで確認
                let observer;
                // 表示領域を監視できない環境でも画面を維持
                try {
                    // 初回通知と幅変更を再描画と同じレイアウト処理へ渡す
                    observer = new ResizeObserver((entries) => {
                        // 解除済みの監視から届く通知で新しい画面を更新しない
                        if (this.resizeObserver !== observer) {
                            // 解除済みの監視からの通知を無視
                            return;
                        }
                        // 通知に含まれる現在の表示幅を反映
                        try {
                            // 監視対象の幅を最新のレイアウトに反映
                            this.syncViewportLayout(entries[0]?.contentRect.width);
                        } catch (error) {
                            // サイズ通知中のレイアウト失敗を捕捉
                            // 監視コールバックの障害を記録
                            this.reportClientError(error, 'renderedCallback', 'resize-observer');
                        }
                    });
                    // 現在のDOMへ登録できた監視だけを保持
                    observer.observe(viewport);
                    // 生成だけ成功した状態を登録済みとして扱わない
                    this.resizeObserver = observer;
                    // ウィンドウ監視との重複登録を避ける
                    return;
                } catch (error) {
                    // 登録に失敗した監視を解放してから代替処理へ進む
                    try {
                        // 登録途中の監視が残らないよう解除
                        observer?.disconnect();
                    } catch (cleanupError) {
                        // 監視解除の障害を登録失敗と区別
                        // 解放時の障害を診断欄に記録
                        this.reportClientError(cleanupError, 'renderedCallback', 'resize-observer-cleanup');
                    }
                    // 利用不可の既知例外は代替処理で回復し、その他は位置を通知
                    if (!['TypeError', 'NotSupportedError', 'SecurityError'].includes(error?.name)) {
                        // 監視開始に失敗した処理位置を記録
                        this.reportClientError(error, 'renderedCallback', 'resize-observer');
                    }
                }
            }
            // 標準APIを利用できない環境ではウィンドウの幅変更を検知
            window.addEventListener('resize', this.handleViewportResize);
            // 再描画によるイベントの重複登録を防止
            this.resizeFallbackAttached = true;
        } catch (error) {
            // 描画後のレイアウト調整で発生したエラーを記録
            this.reportClientError(error, 'renderedCallback', 'layout');
        }
    }
    /**
     * 表示領域に合わせた再配置
     */
    syncViewportLayout(width) {
        // 非表示や未測定の幅でレイアウトを切り替えない
        const narrow = width > 0 ? width < 1152 : this.narrowRelations;
        // 列数を変える場合は再描画後のDOMで高さを測定
        if (this.narrowRelations !== narrow) {
            // 列幅の異なる測定結果を再利用しない
            this.cardHeightSource = undefined;
            // 列数変更を描画へ反映
            this.narrowRelations = narrow;
            // 次の描画完了後にカード高さを測定
            return;
        }
        // 列数が変わらない幅変更と内容変更も高さへ反映
        this.syncCardHeights();
    }
    /**
     * 表示領域の監視終了
     */
    stopViewportObservation() {
        // 対応環境の要素監視を解除
        this.resizeObserver?.disconnect();
        // 次の表示では新しいDOMへ登録し直す
        this.resizeObserver = undefined;
        // 非対応環境のウィンドウ監視を解除
        if (this.resizeFallbackAttached) {
            // 離脱した画面へのサイズ変更通知を停止
            window.removeEventListener('resize', this.handleViewportResize);
        }
        // 同じコンポーネントの再表示時に監視を再登録できる状態へ戻す
        this.resizeFallbackAttached = false;
    }
    /**
     * カードの高さ合わせ
     */
    syncCardHeights() {
        // 項目一覧の入力やページ変更ではカードの高さを再計算しない
        const width = this.template.querySelector('.c-viewport')?.clientWidth;
        // 選択のハイライトは自然な高さを変えないため再測定しない
        const source = this.cardHeightSource;
        // 内容・表示条件・幅が変わった場合だけ共通高さを更新
        if (
            source?.root === this.root &&
            source?.relations === this.relations &&
            source?.incomingTerm === this.incomingTerm &&
            source?.outgoingTerm === this.outgoingTerm &&
            this.cardHeightWidth === width
        ) {
            // 関連図の入力に変化があるか確認
            return;
        }
        // 検索結果に含まれる左右のカードと起点を同じ基準で測る
        const cards = [...this.template.querySelectorAll('.c-node')];
        // 前回の固定値を外し、画面幅や検索結果に応じた自然な高さへ戻す
        cards.forEach((card) => {
            // 固定不要な表示ではカードの高さを自動に戻す
            card.style.height = '';
        });
        // 全件の読み取りをまとめ、測定中の書き込みを避ける
        const height = Math.ceil(Math.max(0, ...cards.map((card) => card.getBoundingClientRect().height)));
        // 全行と一行分の余白を収める最大の高さに揃える
        cards.forEach((card) => {
            // 表示可能な高さにカードを収める
            card.style.height = `${height}px`;
        });
        // ハイライトを除いた表示内容の依存元を保持
        this.cardHeightSource = {
            root: this.root,
            relations: this.relations,
            incomingTerm: this.incomingTerm,
            outgoingTerm: this.outgoingTerm
        };
        // 同じカードでも幅が変われば再測定
        this.cardHeightWidth = width;
    }
    /**
     * 画面離脱時の後始末
     */
    disconnectedCallback() {
        // 画面離脱時の後始末中の例外を捕捉
        try {
            // 確認待ちや非同期応答が残っていても終了済み画面では保存しない
            this.componentConnected = false;
            // 離脱後に表の高さを再計算しないよう監視を解除
            window.removeEventListener('resize', this.fitTableViewport);
            // 画面を離れたドラッグの監視を終了する。
            this.cancelColumnDrag();
            // 前の画面で開始した出力は再接続しても保存しない。
            this.exportController?.abort();
            // 再接続後の新しい出力を許可
            this.exportController = undefined;
            // 保存に使用した一時URLを解放
            this.releaseDownload();
            // 復帰後も離脱前の確認・認証待ち・保存応答を無効にする
            this.connectionVersion += 1;
            // 復帰時に古い候補・詳細・分類の応答を採用しない
            this.closeCandidates();
            // 離脱前の詳細取得を無効化
            this.detailSequence += 1;
            // 離脱前の分類応答を無効化
            this.classifySequence += 1;
            // 途中まで取得した起点を再接続先で再利用しない
            this.clearPendingRoot();
            // 再接続時に起点の取得を再開可能にする
            this.rootLoading = false;
            // 送信済みの変更がない照会のロックだけを解放
            if (!this.revokePending && !this.saving)
                // 処理終了後の再操作を許可
                this.busy = false;
            // 未保存の選択値は残し、離脱前の所有者検索だけを無効化
            const edits = Object.entries(this.classifyEdits);
            // 編集中の所有者検索が残っているか確認
            if (edits.some(([, state]) => state.ownerLoading || state.ownerOpen)) {
                // 入力値を残して中断した所有者検索の状態だけを解除
                this.classifyEdits = Object.fromEntries(
                    edits.map(([name, state]) => [
                        name,
                        {
                            ...state,
                            ownerLoading: false,
                            ownerOpen: false,
                            ownerQuery: undefined,
                            ownerRequest: undefined
                        }
                    ])
                );
            }
            // 確認待ち・CSV読取中の画面ロックを次の接続へ持ち越さない。
            if (this.pendingInput) {
                // 前の取込進捗を終了し、未保存入力は維持
                if (this.pendingInput === 'import')
                    // 離脱前の分類メッセージを消去
                    this.setClassifyNotice('');
                // 新しい確認・取込を開始できる状態へ戻す。
                this.pendingInput = undefined;
                // 保存など他の操作が所有するロックには触れない。
                this.busy = false;
            }
            // 送信済みの解除に先行して認証済み画面を再表示しない。
            if (this.revokePending)
                // 再接続後の認証確認まで操作を保留
                this.apiAuthenticationStatus = 'CHECKING';
            // 古い保存が復帰後の操作をロックし続けないよう終了
            if (this.saving) {
                // 送信済み要求は完了し得るため、古い分類を保存基準にしない
                if (this.saveInProgress) {
                    // 最新状態を取得するまで再保存を拒否
                    this.classifyDataReady = false;
                    // 停止した後続処理と送信済み処理の結果を区別
                    this.setClassifyNotice(
                        '画面を離れたため後続の保存を中断しました。送信済みの保存は完了する場合があります。対象を選択し直して最新状態を確認してください。'
                    );
                } else {
                    // 離脱前の確認を再利用せず、本人の新しい操作を待つ
                    this.setClassifyNotice('保存確認を中断しました。保存は実行していません。');
                }
                // 復帰後の新しい確認を受け付ける
                this.saving = false;
                // 終了した処理の進捗通知を閉じる
                this.saveInProgress = false;
                // 対象の再選択を可能にする
                this.busy = false;
            }
            // 破棄済み画面へ認証状態を反映しない
            this.apiAuthenticationSequence += 1;
            // DOMが破棄された後へサイズ変更の通知を残さない
            this.stopViewportObservation();
        } catch (error) {
            // 画面離脱時の後始末で発生したエラーを記録
            this.reportClientError(error, 'disconnectedCallback', 'ui-event');
        }
    }
    /**
     * リレーションカードの配置
     */
    layoutBoard() {
        // 起点と選択状態に合う関連図を構成
        this.board = this.root
            ? buildRelationBoard(this.root, this.relations, this.selectedKey, this.incomingTerm, this.outgoingTerm)
            : { incoming: [], outgoing: [] };
    }
    /**
     * リレーションの絞り込み
     */
    handleRelationFilter(event) {
        // リレーションの絞り込み中の例外を捕捉
        try {
            // 参照元と参照先の入力欄を区別
            if (event.target.name === 'incoming') {
                // 参照元の絞り込み語を更新
                this.incomingTerm = event.target.value;
            } else {
                // 参照先の絞り込み語を更新
                this.outgoingTerm = event.target.value;
            }
            // 最新の表示内容に合わせてカードを配置
            this.layoutBoard();
        } catch (error) {
            // リレーションの絞り込みで発生したエラーを記録
            this.reportClientError(error, 'handleRelationFilter', 'ui-event');
        }
    }
    /** 項目の取得が中断された関連図の破棄 */
    clearPendingRoot() {
        // 表示済みの詳細や分類の編集状態は維持
        if (this.loadingRootFields) {
            this.root = undefined;
            this.board = { incoming: [], outgoing: [] };
            this.refreshRelations();
        }
    }
    /**
     * 起点オブジェクトの取得
     */
    async loadRoot(name, revealDetail = true) {
        // 対象を取得し直すときは以前のエラー位置を消す
        this.clientError = undefined;
        // 未指定の起点や通信中の重複変更を拒否
        if (!name || this.busy) {
            // 対象未指定や取得中の切り替えを防止
            return;
        }
        // 確認後も同じ画面で開始した探索だけを継続
        const version = this.connectionVersion;
        // 変更破棄の同意後も接続状態と処理中の操作を再確認
        if (
            !(await this.confirmDiscard()) ||
            version !== this.connectionVersion ||
            !this.componentConnected ||
            this.busy
        ) {
            // 破棄しない編集内容を維持
            return;
        }
        // 初期表示以外では取得完了後に項目一覧へ案内
        const revealFields = Boolean(this.root) && revealDetail;
        // 図と詳細の更新中を表示
        this.busy = true;
        // 古い図を外して起点の取得を案内
        this.rootLoading = true;
        // 古いエラーを解除
        this.error = '';
        // 遅延した詳細取得を無効化
        this.detailSequence += 1;
        // 前の対象の分類読取も破棄
        this.classifySequence += 1;
        // 古い検索応答と候補リストを閉じる
        this.closeCandidates();
        // 変更前の対象と項目一覧を読み込み開始時にクリア
        this.root = undefined;
        // 古い項目や関連情報を残さない
        this.detail = undefined;
        // 古いカードを表示データからも除去
        this.board = { incoming: [], outgoing: [] };
        // 参照元の検索条件を解除
        this.incomingTerm = '';
        // 参照先の検索条件を解除
        this.outgoingTerm = '';
        // 適用前の対象名を入力に残さない
        this.objectTerm = '';
        // 旧対象の候補を選択できない状態にする
        this.options = [];
        // 次の取得成功まで分類を未取得として扱う
        this.classifyData = {};
        // 新しい対象の分類を取得するまで編集させない
        this.classifyDataReady = false;
        // 前の対象の処理結果を持ち越さない
        this.setClassifyNotice('');
        // 前の対象のCSVエラーを持ち越さない
        this.csvErrors = [];
        // 古い関連と派生一覧・件数・型候補をクリア
        this.rebuild();
        // 読み取り結果で画面全体を更新
        try {
            // 離脱前に送信した分類保存よりも先に古い値を読み込まない
            if (this.pendingSave) {
                // 前の保存の成否が確定してから最新状態を取得
                await Promise.allSettled([this.pendingSave]);
                // 保存待ちの間に接続が切り替わったか確認
                if (version !== this.connectionVersion)
                    // 離脱前の結果を現在の画面に反映しない
                    return;
            }
            // 起点に必要な構造を取得
            const data = await this.readObjectInfo(name);
            // 再接続先で新しい対象を上書きしない
            if (version !== this.connectionVersion)
                // 離脱前の結果を現在の画面に反映しない
                return;
            // 初期読み込み以外では選択先の項目一覧を表示
            this.revealFields = revealFields;
            // 先に表示した図の参照を維持し、カードの再計測を避ける
            const preview = this.root;
            this.root = preview ? Object.assign(preview, data) : data;
            // 完成した項目情報を一覧に渡す
            this.detail = this.root;
            // 起点の選択状態を新しい図へ合わせる
            this.selectedKey = 'root';
            // 起点変更前の検索応答を無効化
            this.searchSequence += 1;
            // 選択後は候補を閉じる
            this.candidatesOpen = false;
            // 破棄した候補要求の読み込み表示も解除
            this.candidatesBusy = false;
            // 起点変更で検索とページ位置をリセット
            this.fieldSearch = '';

            // 新しいオブジェクトのすべての型を表示
            this.fieldType = '';
            // 項目区分と履歴の条件を解除
            this.fieldChecks = {};
            // 項目一覧を先頭へ戻す
            this.fieldPage = 1;
            // 表示対象の変更に合わせて項目一覧を先頭へ戻す
            this.resetFieldWindow();
            // 先行表示中の検索結果はそのまま使い、項目一覧だけを生成
            if (preview) {
                this.refreshFields();
            } else {
                this.rebuild();
            }
            // 分類モードでは選択先の分類も取得
            if (!this.isReference) {
                // 選択中の対象について分類の編集情報を取得
                await this.loadClassifyData();
            }
        } catch (error) {
            // 前の接続の取得失敗で新しい画面を変更しない
            if (version !== this.connectionVersion)
                // 離脱前の結果を現在の画面に反映しない
                return;
            // 中断した起点を選択可能にしない
            this.clearPendingRoot();
            // 取得失敗の処理場所をこの画面内へ表示
            this.reportClientError(error, 'loadRoot', 'object-info');
            // Apexの公開メッセージだけを表示
            this.error = getApexMessage(error, 'オブジェクト構造を取得できませんでした。もう一度お試しください。');
        } finally {
            // 再接続後に開始した探索のロックを維持
            if (version === this.connectionVersion) {
                // 起点の取得完了後に画面操作を再開
                this.rootLoading = false;
                // 処理終了後の再操作を許可
                this.busy = false;
            }
        }
    }
    /**
     * オブジェクト情報の取得
     */
    async readObjectInfo(name, scope = this.mode) {
        // 構造と参照可否を従来の取得元で確定
        const sequence = this.detailSequence;
        // 詳細の切り替え後に監査情報や分類を追加取得しない
        const info = await getObjectInfo({ objectName: name, mode: scope });
        // 後続の詳細要求に切り替わったか確認
        if (sequence !== this.detailSequence)
            // 旧要求では監査情報を追加取得せず終了
            return info;
        // 監査情報を補う必要があるか確認
        if (!this.isReference || !info.fields.length) {
            // 監査照会が不要な場合は取得内容を維持
            return info;
        }
        // 起点の関連図は項目の監査情報や分類を使わないため先に描画
        if (scope === 'reference') {
            // Apex応答は直接変更せず、図に必要な情報だけを保持
            this.root = { apiName: info.apiName, label: info.label, relations: info.relations };
            this.selectedKey = 'root';
            this.refreshRelations();
            this.layoutBoard();
        }
        // 監査情報と保存済み分類を並行取得し、同じ選択先の項目だけに対応付ける
        const [data, classification] = await Promise.all([
            this.readFieldAudit(info),
            this.readStructureClassification(info.apiName)
        ]);
        // 項目一覧に追加情報を反映
        return {
            ...data,
            classificationNotice: classification.notice,
            fields: data.fields.map((field) => ({ ...field, classification: classification.rows[field.apiName] || {} }))
        };
    }

    /**
     * 構造一覧の保存済み分類
     */
    async readStructureClassification(objectName) {
        // 再接続や選択変更後に前の要求の診断を表示しない
        const sequence = this.detailSequence;
        // 構造表示を維持したまま分類取得の失敗を処理
        try {
            // 選択した対象の分類行を取得
            const { rows } = await getClassifyData({ objectName });
            // 項目名をキーとする形式かを確認
            if (rows && typeof rows === 'object' && !Array.isArray(rows)) {
                // 形式を確認した分類行だけを採用
                return { rows };
            }
            // 不正な分類応答を空の結果と区別
            throw new TypeError('分類情報の形式が正しくありません。');
        } catch (error) {
            // 構造表示に使う分類の取得失敗を記録
            if (sequence === this.detailSequence) {
                // 選択中の対象の失敗だけを記録
                this.reportClientError(error, 'readStructureClassification', 'classification');
            }
            // 分類の取得に失敗しても項目定義の閲覧を維持する
            return { rows: {}, notice: 'データ分類を取得できませんでした。対象を選択し直してください。' };
        }
    }

    /**
     * 構造一覧の作成・更新情報
     */
    async readFieldAudit(data) {
        // 可視カスタム項目がない場合は日時取得のApex要求を省略
        if (!data.fields.some((field) => field.custom)) {
            // 取得済みの項目情報を画面に渡す
            return data;
        }
        // 初期状態の確認結果を待ち、未認証で既知のAPI失敗を起こさない
        const sequence = this.detailSequence;
        // 認証待ちの間に前の対象が破棄された場合は照会しない
        await this.apiAuthenticationPromise;
        // 詳細の切り替えにより監査照会が不要か判定
        if (sequence !== this.detailSequence)
            // 古い対象には追加の問合せを行わない
            return data;
        // 権限不足・確認不能も共通案内へまとめ、構造の閲覧は維持
        if (this.apiAuthenticationStatus !== 'AUTHENTICATED')
            // 監査情報なしで利用できる項目情報を返却
            return data;
        // API取得とJSでの表示データ加工の失敗を混同しない
        let audit;
        // 監査情報の取得失敗が構造表示を妨げないよう分離
        try {
            // 日時とユーザー名は項目API名に対応する同じ応答から取得
            audit = await getFieldAudit({ objectName: data.apiName });
        } catch (error) {
            // 切り替え前の監査結果は診断にも反映しない
            if (sequence !== this.detailSequence) {
                // 旧要求の処理を終了
                return data;
            }
            // 認証・監査情報の取得箇所を識別
            const message = getApexMessage(
                error,
                '項目の作成・更新情報を取得できませんでした。API連携設定と権限を確認してください。'
            );
            // 項目一覧を開いていなくても安全な失敗理由を表示
            this.reportClientError(error, 'readObjectInfo', 'field-audit', message);
            // 構造の閲覧は継続し、情報未取得を成功と見せない
            return { ...data, auditNotice: message };
        }
        // 切り替え前の監査結果は診断にも反映しない
        if (sequence !== this.detailSequence) {
            // 旧要求の処理を終了
            return data;
        }
        // 監査情報を表示用に変換できない場合を処理
        try {
            // 失敗理由を推測せず、必要なAPI応答の型を使用直前に検証
            if (audit === null || typeof audit !== 'object' || Array.isArray(audit)) {
                // 監査応答の形式異常をデータ内容を含めず記録
                this.reportClientError(
                    new TypeError(),
                    'readObjectInfo',
                    'field-audit-view',
                    safeClientDiagnostic('OE-JS-AUDIT-DATA').reason,
                    'OE-JS-AUDIT-DATA'
                );
                // 監査情報の失敗を通知しながら基本項目を維持
                return { ...data, auditNotice: safeClientDiagnostic('OE-JS-AUDIT-DATA').reason };
            }
            // 表示対象の項目へだけ取得値を合成するJS処理
            return {
                ...data,
                fields: data.fields.map((field) => ({
                    ...field,
                    ...(Object.prototype.hasOwnProperty.call(audit, field.apiName) ? audit[field.apiName] : {})
                }))
            };
        } catch (error) {
            // API認証が失敗したと誤認させず表示データ加工の失敗として通知
            const message = '項目の作成・更新情報を表示用に組み立てられませんでした。';
            // JS側の例外種別と処理位置を表示し、構造の閲覧は継続
            this.reportClientError(error, 'readObjectInfo', 'field-audit-view', message, 'OE-JS-AUDIT-VIEW');
            // 不完全な日時情報を正常な取得結果として扱わない
            return { ...data, auditNotice: message };
        }
    }
    /**
     * 監査情報の案内
     */
    get auditNotice() {
        // 構造参照中だけ監査の案内を表示
        return this.isReference ? this.detail?.auditNotice : '';
    }
    /**
     * 探索画面の再構成
     */
    rebuild() {
        // 起点が変わった場合だけ関連を生成
        this.refreshRelations();
        // 詳細の取得・選択変更に合わせて一覧を一度だけ更新
        this.refreshFields();
        // 起点取得後だけ描画モデルを生成
        this.layoutBoard();
    }
    /**
     * リレーションの再読み込み
     */
    refreshRelations() {
        // ページやカードの選択だけでは関連を変換し直さない
        if (this.relationSource === this.root && this.incomingKindSource === this.incomingKind) {
            // 起点と参照元区分が変わらなければ結果を再利用
            return;
        }
        // 図と一覧の関係候補を同じ配列へ確定
        this.relations = visibleRelations(this.root, this.incomingKind);
        // 対象やモード切り替えを同じ起点参照で判定
        this.relationSource = this.root;
        // 関連の抽出に使った参照元区分を記録
        this.incomingKindSource = this.incomingKind;
    }
    /**
     * オブジェクト検索入力
     */
    async handleSearch(event) {
        // オブジェクト検索入力中の例外を捕捉
        try {
            // 入力語を保持し、起点の選択は候補の確定まで変えない
            if (this.root || this.searchControlsDisabled) {
                // 起点選択後や操作制限中の入力を無視
                return;
            }
            // 検索語は未選択時の入力だけから受け取る
            this.objectTerm = event.detail.value;
            // 検索条件に合う候補を開く
            await this.searchCandidates();
        } catch (error) {
            // オブジェクト検索入力で発生したエラーを記録
            this.reportClientError(error, 'handleSearch', 'ui-event');
        }
    }
    /**
     * 検索候補の展開
     */
    async handleSearchClick() {
        // 検索候補の展開中の例外を捕捉
        try {
            // 現在の起点を変更せず候補を探せるようにする
            if (this.root || this.searchControlsDisabled || this.candidatesOpen) {
                // 候補の二重展開を防止
                return;
            }
            // クリックは全候補の表示を明示した操作として扱う
            await this.searchCandidates(true);
        } catch (error) {
            // 検索候補の展開で発生したエラーを記録
            this.reportClientError(error, 'handleSearchClick', 'ui-event');
        }
    }
    /**
     * 検索候補のキー操作
     */
    async handleSearchKey(event) {
        // 検索候補のキー操作中の例外を捕捉
        try {
            // IME変換中や読み込み中の操作で選択を確定しない
            if (this.root || event.detail.isComposing || this.searchControlsDisabled) {
                // 変換中や検索できない状態の入力を無視
                return;
            }
            // Escapeは候補だけを閉じる
            if (event.detail.key === 'Escape') {
                // 候補一覧を閉じて選択操作を終了
                this.closeCandidates();
                // 候補を閉じた後は選択を行わない
                return;
            }
            // 閉じた候補は矢印操作で取得
            if (!this.candidatesOpen && ['ArrowDown', 'ArrowUp'].includes(event.detail.key)) {
                // 入力語に一致するオブジェクト候補を取得
                await this.searchCandidates();
                // 検索開始と候補確定を分離
                return;
            }
            // 未取得の候補へ位置を対応づけない
            if (!this.candidatesOpen || !this.options.length) {
                // 選択できる候補がない場合は終了
                return;
            }
            // Enterでは強調した候補、または唯一の候補だけを選択
            if (event.detail.key === 'Enter') {
                // 選択対象を現在の候補配列から特定
                const option =
                    this.options[this.activeCandidateIndex] ||
                    (this.options.length === 1 ? this.options[0] : undefined);
                // 未選択の複数候補は推測せず入力を維持
                if (!option) {
                    // 候補が見つからない場合は選択を保留
                    return;
                }
                // 入力の送信より候補確定を優先

                // 候補のAPI名で起点を変更
                await this.loadRoot(option.value);
                // 他のキー処理を続けない
                return;
            }
            // 矢印以外は通常の入力操作へ委ねる
            if (!['ArrowDown', 'ArrowUp'].includes(event.detail.key)) {
                // 上下移動以外の操作を維持
                return;
            }
            // スクロールの代わりに候補を強調

            // 上方向の初回操作は末尾、下方向は先頭へ移動
            const step = event.detail.key === 'ArrowDown' ? 1 : -1;
            // 候補配列の範囲内で循環
            this.activeCandidateIndex =
                this.activeCandidateIndex < 0
                    ? step > 0
                        ? 0
                        : this.options.length - 1
                    : (this.activeCandidateIndex + step + this.options.length) % this.options.length;
            // 現在の表示枠に合わせ、末尾への移動でも全件を描画しない
            // DOMの座標計算を候補の純粋な変換処理から分離
            this.candidateScrollTop = objectOptionScrollTop(
                this.activeCandidateIndex,
                event.detail.scrollTop ?? this.candidateScrollTop,
                event.detail.height || 280,
                this.candidateRowHeight
            );
            // 行と上下余白を一つのモデルへ確定
            this.refreshCandidateWindow();
        } catch (error) {
            // 検索候補のキー操作で発生したエラーを記録
            this.reportClientError(error, 'handleSearchKey', 'ui-event');
        }
    }
    /**
     * 検索候補のスクロール
     */
    handleCandidateScroll(event) {
        // 検索候補のスクロール中の例外を捕捉
        try {
            // 通常スクロールでもキーボード移動でも同じ座標を保持
            const top = event.detail.top;
            // 初回の行高計測も同じ表示モデルへ反映
            const rowHeight = event.detail.rowHeight ?? this.candidateRowHeight;
            // 行高が変わった時は同じスクロール位置でも余白を再計算
            const heightChanged = rowHeight !== this.candidateRowHeight;
            // 同じ位置と行高の通知では再描画しない
            if (top === this.candidateScrollTop && !heightChanged) {
                // 位置も高さも同じなら再計算を省略
                return;
            }
            // 描画範囲内でも表示枠から外れた候補は確定対象から外す
            const active = this.activeCandidateIndex;
            // ブラウザのスクロール丸めによる1px未満の差で強調を解除しない
            const selectedVisible =
                active >= 0 &&
                Math.abs(objectOptionScrollTop(active, top, event.detail.height || 280, rowHeight) - top) < 1;
            // 実際に表示枠を離れた候補だけを解除
            const nextActive = selectedVisible ? active : -1;
            // 更新不要な描画でも現在の座標と実測高は保持
            this.candidateScrollTop = top;
            // 表示行と上下余白で同じ行高を使用
            this.candidateRowHeight = rowHeight;
            // 候補行を作り直す前に範囲の変更を確認
            const start = objectOptionStart(this.options.length, top, rowHeight);
            // 同じ候補範囲と強調状態なら変換も再描画もしない
            if (!heightChanged && start === this.candidateView.start && nextActive === active) {
                // 表示範囲と選択位置が同じ場合は再描画を省略
                return;
            }
            // スクロールで見えなくなった候補をEnterで確定しない
            this.activeCandidateIndex = nextActive;
            // 実測高による表示行と余白を同時に反映
            this.refreshCandidateWindow();
        } catch (error) {
            // 検索候補のスクロールで発生したエラーを記録
            this.reportClientError(error, 'handleCandidateScroll', 'ui-event');
        }
    }
    /**
     * 対象オブジェクトの選択解除
     */
    async handleClearObject(event) {
        // 操作中の例外を画面で通知
        try {
            // モード切替による初期化と、ルックアップ自身からの解除を区別
            const lookup = event?.currentTarget;
            // 取得や保存の途中では適用対象を変更しない
            if (this.busy) {
                // 取得中は起点解除を拒否
                return false;
            }
            // 確認中に別の対象へ切り替わった場合は解除しない
            const root = this.root;
            // 未保存の分類があれば明示的な破棄を確認
            if (!(await this.confirmDiscard()) || this.busy || this.root !== root) {
                // 確認中に対象が変わった場合も解除を中止
                return false;
            }
            // 遅延した詳細・分類の応答を未選択状態へ反映しない
            this.detailSequence += 1;
            // 選択解除が確定した対象の診断を消す
            this.clearDetailDiagnostic();
            // 分類取得の対象世代も切り替える
            this.classifySequence += 1;
            // 検索候補の応答と開閉状態を破棄
            this.closeCandidates();
            // 対象必須のため全オブジェクト表示には切り替えない
            this.root = undefined;
            // 前の対象の項目一覧を残さない
            this.detail = undefined;
            // 解除前の図を描画しない
            this.board = { incoming: [], outgoing: [] };
            // 参照元の入力語を消去
            this.incomingTerm = '';
            // 参照先の入力語を消去
            this.outgoingTerm = '';
            // 選択状態を未選択へ揃える
            this.selectedKey = 'root';
            // 検索入力を空へ戻す
            this.objectTerm = '';
            // 前の候補を新しい入力へ持ち越さない
            this.options = [];
            // 前の対象の分類データを破棄
            this.classifyData = {};
            // 再選択・取得が終わるまで分類編集を拒否
            this.classifyDataReady = false;
            // 前の処理案内を残さない
            this.setClassifyNotice('');
            // 前の対象のCSVエラーを持ち越さない
            this.csvErrors = [];
            // 検索・ページ条件も対象と同時に解除
            this.fieldSearch = '';

            // 型の条件を解除
            this.fieldType = '';
            // 項目区分と履歴の条件を解除
            this.fieldChecks = {};
            // 表示ページを先頭へ戻す
            this.fieldPage = 1;
            // 表示対象の変更に合わせて項目一覧を先頭へ戻す
            this.resetFieldWindow();
            // 前の対象のエラーを残さない
            this.error = '';
            // 関連・項目・変更件数を空の対象に同期
            this.rebuild();
            // 解除前の読み取り専用欄が検索欄に置き換わってからフォーカスを戻す。
            if (lookup) {
                // 候補入力欄が描画されるまで待機
                await Promise.resolve();
                // キーボード操作を検索欄に戻す
                lookup.focusSearchInput();
            }
            // 呼び出し元は対象の解除が確定した場合だけ種別を変更
            return true;
        } catch (error) {
            // 処理名とエラー種別を記録
            this.reportClientError(error, 'handleClearObject', 'ui-event');
            // 解除失敗を呼び出し元に通知
            return false;
        }
    }
    /**
     * 検索候補の非表示
     */
    closeCandidates() {
        // 検索候補の非表示中の例外を捕捉
        try {
            // 次のフォーカス時に新しい候補を表示
            this.candidatesOpen = false;
            // 閉じた候補を強調対象として残さない
            this.activeCandidateIndex = -1;
            // 閉じた候補に強調状態を残さない
            this.refreshCandidateWindow();
            // 古い応答で候補を再表示しない
            this.searchSequence += 1;
            // 取り消した読み込み表示を残さない
            this.candidatesBusy = false;
        } catch (error) {
            // 検索候補の非表示で発生したエラーを記録
            this.reportClientError(error, 'closeCandidates', 'ui-event');
        }
    }
    /**
     * 候補オブジェクトの検索
     */
    async searchCandidates(allowEmpty = false) {
        // 前回の候補検索の失敗だけを解除
        this.candidateError = undefined;
        // 新しい検索要求では以前のエラー位置を消す
        this.clientError = undefined;
        // 対象未指定の空欄や空白だけの入力で候補を自動表示しない
        if (!allowEmpty && !this.objectTerm.trim()) {
            // 候補一覧を閉じて選択操作を終了
            this.closeCandidates();
            // 前回の検索候補を消去
            this.options = [];
            // 候補検索中の表示を解除
            this.candidatesBusy = false;
            // 候補が不要な状態での照会を省略
            return;
        }
        // 新しい条件の結果が来るまで古い候補を選べないようにする
        this.options = [];
        // 以前の検索の位置を新しい候補へ対応づけない
        this.activeCandidateIndex = -1;
        // 新しい検索は先頭から描画
        this.candidateScrollTop = 0;
        // 入力欄の下へ結果を表示
        this.candidatesOpen = true;
        // 要求ごとに応答の世代を固定
        const sequence = ++this.searchSequence;
        // 空候補の案内を取得完了まで待つ
        this.candidatesBusy = true;
        // 候補取得の失敗を画面へ通知
        try {
            // ラベル・API名と検索範囲で候補を取得
            const rows = await searchObjects({ term: this.objectTerm });
            // 別の検索や起点変更後に届いた結果を破棄
            if (sequence !== this.searchSequence) {
                // 後続の検索がある場合は結果を破棄
                return;
            }
            // キーボードでも選択できる候補ボタンへ変換
            this.options = rows.map((row) => ({ label: row.label, value: row.apiName }));
        } catch (error) {
            // 古い失敗で現在の検索状態を上書きしない
            if (sequence !== this.searchSequence) {
                // 以前の検索のエラーを無視
                return;
            }
            // 検索先の失敗を空候補として扱わない
            this.reportClientError(error, 'searchCandidates', 'searchObjects');
            // 空の検索結果と取得失敗を区別
            this.candidateError = 'オブジェクト候補を取得できませんでした。もう一度お試しください。';
            // 取得失敗を候補0件として表示せず、クリックで再試行可能にする
            this.closeCandidates();
        } finally {
            // 最新検索の取得中表示だけを解除
            if (sequence === this.searchSequence) {
                // 最新の候補検索の完了を反映
                this.candidatesBusy = false;
            }
        }
    }
    /**
     * 候補オブジェクトの選択
     */
    async handleCandidate(event) {
        // 候補オブジェクトの選択中の例外を捕捉
        try {
            // 候補ボタンから起点を切り替える
            const name = event.detail.apiName;
            // 現在の可視候補以外は選択として受け付けない
            if (!this.busy && this.options.some((option) => option.value === name)) {
                // 選択したオブジェクトを新しい起点に設定
                await this.loadRoot(name);
            }
        } catch (error) {
            // 候補オブジェクトの選択で発生したエラーを記録
            this.reportClientError(error, 'handleCandidate', 'ui-event');
        }
    }
    /**
     * 選択オブジェクト名
     */
    get selectedObjectLabel() {
        // 起点未選択時は表示名を空に設定
        return this.root?.label || '';
    }
    /**
     * 選択中の候補 ID
     */
    get activeObjectOptionId() {
        // 展開中の選択候補を入力欄に関連付け
        return this.candidatesOpen && this.options[this.activeCandidateIndex]
            ? `object-option-${this.options[this.activeCandidateIndex].value}`
            : null;
    }
    /**
     * 検索候補の更新
     */
    set options(value) {
        // 取得済みの候補を一つの参照で保持
        this.objectOptions = value;
        // 候補が変わったときだけ表示モデルを更新
        this.refreshCandidateWindow();
    }
    /**
     * 検索候補の取得
     */
    get options() {
        // 描画範囲内の候補を表示
        return this.objectOptions;
    }
    /**
     * 候補の表示範囲の更新
     */
    refreshCandidateWindow() {
        // ゲッターごとの同じ行変換を避ける
        this.candidateView = objectOptionWindow(
            this.options,
            this.activeCandidateIndex,
            this.candidateScrollTop,
            this.candidateRowHeight
        );
    }
    /**
     * カード押下時のフォーカス制御
     */
    handleCardPointerDown(event) {
        // カード押下時のフォーカス制御中の例外を捕捉
        try {
            // 主ボタン以外の操作を識別
            if (event.button !== 0 || event.isPrimary === false) {
                // 補助操作での候補確定を防止
                return;
            }
            // 押下時の自動フォーカス移動によるスクロールを防止
            event.preventDefault();
            // スクロール位置を変えずに操作元へフォーカスを移動
            event.currentTarget.focus({ preventScroll: true });
        } catch (error) {
            // カード押下時のフォーカス制御で発生したエラーを記録
            this.reportClientError(error, 'handleCardPointerDown', 'ui-event');
        }
    }
    /**
     * リレーションカードの選択
     */
    async handleCard(event) {
        // リレーションカードの選択中の例外を捕捉
        try {
            // 非同期の確認後にcurrentTargetが失われないよう識別子を先に固定
            const name = event.currentTarget.dataset.name;
            // 同じ相手でも方向を区別
            const key = event.currentTarget.dataset.key || 'root';
            // 起点の読み込み中は以前の図から詳細を変更させない
            if (this.busy || this.saving) {
                // 読込中や保存中の対象変更を防止
                return;
            }
            // 確認待ちと通信待ちの両方で同じ起点か照合
            const root = this.root;
            // 関連からの対象変更でも未保存値を確認
            if (!(await this.confirmDiscard())) {
                // 破棄の取消時は選択を維持
                return;
            }
            // 確認中に始まった起点変更を追い越さない
            if (this.busy || this.root !== root) {
                // 確認前の起点からの切り替えを防止
                return;
            }
            // 遅延応答の採用可否を固定
            const sequence = ++this.detailSequence;
            // 新しい要求で発生した診断を残すため取得前に解除
            this.clearDetailDiagnostic();
            // 表示中の詳細を優先し、起点へ戻る場合も取得済みの情報を使用
            const current = name === this.detail?.apiName ? this.detail : name === root.apiName ? root : undefined;
            // 日時・分類の取得に失敗した情報は再クリックで取得し直せるようにする
            const reusable = current && !current.auditNotice && !current.classificationNotice;
            // 新しい操作では前の取得エラーを解除
            this.error = '';
            // 再取得が必要な場合だけ待機表示と操作ロックを開始
            this.busy = !reusable;
            // 別オブジェクトの詳細を読み取る
            try {
                // 図の起点は変えず、選択先の項目と日時だけを取得
                const data = reusable ? current : await this.readObjectInfo(name, 'fields');
                // 起点変更や別の選択後に旧応答を使わない
                if (sequence !== this.detailSequence || this.root !== root) {
                    // 以前の詳細要求を無視
                    return;
                }
                // 起点の日時再取得が成功した場合も関連図の情報を維持
                if (name === root.apiName && data !== root) {
                    // 起点の項目と監査の案内を同時に更新
                    this.root = {
                        ...root,
                        fields: data.fields,
                        auditNotice: data.auditNotice,
                        classificationNotice: data.classificationNotice
                    };
                }
                // 下部の詳細だけを切り替える
                this.detail = name === root.apiName ? this.root : data;
                // 詳細に表示する参照方向を確定
                this.selectedKey = key;
                // オブジェクト変更時は検索条件を解除
                this.fieldSearch = '';

                // データ型を初期状態へ戻す
                this.fieldType = '';
                // 新しい対象では全項目を表示
                this.fieldChecks = {};
                // 先頭ページから表示
                this.fieldPage = 1;
                // 表示対象の変更に合わせて項目一覧を先頭へ戻す
                this.resetFieldWindow();
                // 読み込み完了後に一覧へ案内
                this.revealFields = true;
                // 図上の選択枠を更新
                this.rebuild();
            } catch (error) {
                // 起点変更・別カード選択より前の失敗は表示しない
                if (sequence !== this.detailSequence || this.root !== root) {
                    // 以前の対象の失敗を無視
                    return;
                }
                // 有効な要求の失敗だけを診断表示
                this.reportClientError(error, 'handleCard', 'object-info');
                // 表示できない理由を通知
                this.error = getApexMessage(error, '詳細を取得できませんでした。もう一度お試しください。');
            } finally {
                // 現在の要求の終了時だけ読み込み表示を解除
                if (sequence === this.detailSequence) {
                    // 詳細取得後に操作を再開
                    this.busy = false;
                }
            }
        } catch (error) {
            // リレーションカードの選択で発生したエラーを記録
            this.reportClientError(error, 'handleCard', 'ui-event');
        }
    }
    /**
     * 起点オブジェクトの切り替え
     */
    async handleCenter() {
        // 起点オブジェクトの切り替え中の例外を捕捉
        try {
            // 起点変更の確認中も操作対象を固定
            const name = this.detail.apiName;
            // 中心変更では項目一覧へ自動移動しない
            await this.loadRoot(name, false);
            // 成功した起点変更だけ画面上部へ戻す
            if (this.root?.apiName === name && !this.error) {
                // 新しい起点と参照元・参照先を上部から確認できるようにする
                this.template.querySelector('main')?.scrollIntoView({ block: 'start', behavior: 'auto' });
            }
        } catch (error) {
            // 起点オブジェクトの切り替えで発生したエラーを記録
            this.reportClientError(error, 'handleCenter', 'ui-event');
        }
    }
    /**
     * 参照元の種類選択
     */
    handleIncomingKind(event) {
        // 参照元の種類選択中の例外を捕捉
        try {
            // 参照元区分の変更可否と差分を確認
            if (this.searchControlsDisabled || event.detail.value === this.incomingKind) {
                // 重複した区分の切り替えを省略
                return;
            }
            // 変更前の詳細応答を破棄
            this.detailSequence += 1;
            // 選択した区分で参照元を再抽出
            // 起点の取得状態を維持し、関連カードの失敗だけを解除
            if (this.detail !== this.root || this.clientError?.operation === 'handleCard') {
                this.clearDetailDiagnostic();
            }
            if (this.root) {
                this.error = '';
            }
            this.incomingKind = event.detail.value;
            // 関連図の選択位置を起点に戻す
            this.selectedKey = 'root';
            // 起点の詳細を再表示
            this.detail = this.root;
            // 以前の区分の絞り込みを解除
            this.incomingTerm = '';
            // 項目検索語を消去
            this.fieldSearch = '';

            // 前のオブジェクトの型条件を解除
            this.fieldType = '';
            // 項目区分と履歴の条件を解除
            this.fieldChecks = {};
            // 先頭の項目ページに戻す
            this.fieldPage = 1;
            // 表示対象の変更に合わせて項目一覧を先頭へ戻す
            this.resetFieldWindow();

            // 現在の選択から表示用の構造を再構成
            this.rebuild();
        } catch (error) {
            // 参照元の種類選択で発生したエラーを記録
            this.reportClientError(error, 'handleIncomingKind', 'ui-event');
        }
    }
    /**
     * 項目の絞り込み
     */
    handleFilter(event) {
        // 項目の絞り込み中の例外を捕捉
        try {
            // 保存確認中も検索条件を固定
            if (this.busy) {
                // 取得中の検索条件変更を防止
                return;
            }
            // ラベル・API名の検索とデータ型を区別
            if (event.target.name === 'fieldSearch') {
                // 項目名の検索語を更新
                this.fieldSearch = event.target.value;
            }
            // 構造一覧のチェックボックスは他の条件を維持して変更する。
            else if (this.structureFilters.some((filter) => filter.name === event.target.name)) {
                this.fieldChecks = { ...this.fieldChecks, [event.target.name]: event.target.checked };
            }
            // データ型は選択した型だけへ絞り込む
            else {
                // 選択したデータ型で絞り込み
                this.fieldType = event.detail.value;
            }
            // 絞り込み後は先頭ページへ移動
            this.fieldPage = 1;
            // 表示対象の変更に合わせて項目一覧を先頭へ戻す
            this.resetFieldWindow();
            // 利用者が条件を変えたときだけ全件を絞り込む
            this.refreshFields();
        } catch (error) {
            // 項目の絞り込みで発生したエラーを記録
            this.reportClientError(error, 'handleFilter', 'ui-event');
        }
    }
    /**
     * 項目一覧のページ移動
     */
    handlePage(event) {
        // 項目一覧のページ移動中の例外を捕捉
        try {
            // 保存確認中に編集行の表示ページを切り替えない
            if (this.busy) {
                // 処理中の表示変更を保留
                return;
            }
            // 押された方向へ移動
            this.fieldPage += Number(event.currentTarget.dataset.step);
            // 表示対象の変更に合わせて項目一覧を先頭へ戻す
            this.resetFieldWindow();
            // ページ内の分類行だけを生成し、以前のページのキャッシュを解放
            this.refreshClassifyRows();
        } catch (error) {
            // 項目一覧のページ移動で発生したエラーを記録
            this.reportClientError(error, 'handlePage', 'ui-event');
        }
    }
    /**
     * 項目一覧の更新
     */
    refreshFields() {
        // 現在の選択オブジェクトの項目だけを処理
        const fields = this.detail?.fields || [];
        // 両方選択または両方未選択なら区分を限定しない。
        const { standard = false, custom = false, trackedOnly = false } = this.isReference ? this.fieldChecks : {};
        const customOnly = standard === custom ? undefined : custom;
        this.fieldView = fieldListView(
            fields,
            this.fieldSearch,
            this.fieldType,
            this.fieldView,
            this.isClassify ? this.classifyData : undefined,
            trackedOnly,
            customOnly
        );
        // 検索条件だけで項目一覧を絞り込み、変更有無では除外しない
        this.filtered = this.fieldView.rows;
        // 構造表示の行は再描画やページ移動のたびに整形・整列しない
        this.structureView = this.isReference
            ? structureFieldView(this.filtered, locale, timeZone, this.structureView)
            : undefined;
        // 保存後や変更行の解除で存在しないページを表示しない
        this.fieldPage = Math.min(this.fieldPage, Math.max(1, Math.ceil(this.filtered.length / FIELD_PAGE_SIZE)));
        // 検索条件だけの変更では型候補を再生成しない
        this.typeOptions = this.fieldView.typeOptions;
        // 検索・項目定義・保存結果の変更を表示中の分類行へ同期
        this.refreshClassifyRows();
    }
    /**
     * 分類編集値の反映
     */
    set classifyEdits(value) {
        // 表示用の状態は集計要否によらず更新
        this.classifyState = value;
        // 入力した行だけのモデル更新を候補の開閉にも適用
        this.refreshClassifyRows();
    }
    /**
     * 分類編集値の取得
     */
    get classifyEdits() {
        // 編集中の分類の集計を返却
        return this.classifyState;
    }
    /**
     * 分類編集サマリーの更新
     */
    refreshClassifySummary() {
        // 候補操作や検索条件の変更では呼び出さない
        const summary = classifySummary(this.classifyEdits, this.detail?.fields);
        // 件数と同じ時点のエラーだけを表示
        this.saveErrors = summary.saveErrors;
        // 保存と未保存確認に必要な変更件数を確定
        this.changeCount = summary.changeCount;
        // 未確定入力が残る間は保存を許可しない
        this.inputErrorCount = summary.inputErrorCount;
    }
    /**
     * 分類設定行の更新
     */
    refreshClassifyRows() {
        // 構造モードでは分類の表示モデルを保持しない
        this.classifyView = this.isReference
            ? undefined
            : classifyFieldView(
                  {
                      fields: this.filtered.slice(
                          (this.fieldPage - 1) * FIELD_PAGE_SIZE,
                          (this.fieldPage - 1) * FIELD_PAGE_SIZE + this.visibleFieldCount
                      ),
                      classifyData: this.classifyData,
                      edits: this.classifyEdits,
                      options: this.classifyOptions,
                      canEdit: this.canEditClassifyData
                  },
                  this.classifyView
              );
    }
    /**
     * 表示項目の空判定
     */
    get noFields() {
        // 表示条件に該当する項目の有無を判定
        return !this.filtered.length;
    }
    /**
     * 項目一覧の表示行
     */
    get fieldRows() {
        // 分類の入力・開閉では変更された行だけを事前に再生成済み
        if (!this.isReference) {
            // 分類の準備前は空の行一覧を使用
            return this.classifyView?.rows || [];
        }
        // 構造のページ移動では整形済みの必要な行を切り出すだけにする
        return (this.structureView?.rows || []).slice(
            (this.fieldPage - 1) * FIELD_PAGE_SIZE,
            (this.fieldPage - 1) * FIELD_PAGE_SIZE + this.visibleFieldCount
        );
    }
    /**
     * 選択中のリレーション
     */
    get selectedRelation() {
        // 図と同じ監査項目の表示条件で選択を解決
        const relation = this.relations.find((row) => row.key === this.selectedKey);
        // 起点カードには関連項目の一覧を付けない
        return relation
            ? {
                  title:
                      relation.direction === 'IN'
                          ? `${relation.label} → ${this.root.label}`
                          : `${this.root.label} → ${relation.label}`,
                  links: relation.links.map((link) => ({
                      ...link,
                      text: `${link.label} (${link.field})：${link.kind}`
                  }))
              }
            : undefined;
    }
    /**
     * カード一覧の CSS クラス
     */
    get cardGridClass() {
        // 表示幅に合わせて関連カードを配置
        return `c-card-grid${this.narrowRelations ? ' c-card-grid-narrow' : ''}`;
    }
    /**
     * 参照元の件数
     */
    get incomingCount() {
        // 参照元の表示件数と総数を併記
        return `${this.board.incoming.length} / ${this.board.incomingTotal || 0}件`;
    }
    /**
     * 選択したオブジェクトからの参照件数
     */
    get outgoingCount() {
        // 参照先の表示件数と総数を併記
        return `${this.board.outgoing.length} / ${this.board.outgoingTotal || 0}件`;
    }
    /**
     * 参照元の有無の判定
     */
    get noIncoming() {
        // 参照元の該当なしを判定
        return !this.board.incoming.length;
    }
    /**
     * 参照先の有無の判定
     */
    get noOutgoing() {
        // 参照先の該当なしを判定
        return !this.board.outgoing.length;
    }
    /**
     * 項目一覧のページ表示
     */
    get pageLabel() {
        // 絞り込み後のページ番号と総数を表示
        return `${this.fieldPage} / ${Math.max(1, Math.ceil(this.filtered.length / FIELD_PAGE_SIZE))}ページ`;
    }
    /**
     * 起点切り替えの無効判定
     */
    get centerDisabled() {
        // 起点表示中と取得中は戻る操作を制限
        return this.busy || this.root?.apiName === this.detail?.apiName;
    }
    /**
     * 前ページの無効判定
     */
    get previousDisabled() {
        // 取得中と先頭ページは前への移動を制限
        return this.busy || !this.hasPreviousPage;
    }
    /**
     * 次ページの無効判定
     */
    get nextDisabled() {
        // 取得中と最終ページは次への移動を制限
        return this.busy || !this.hasNextPage;
    }
    /**
     * 未保存の変更の破棄確認
     */
    async confirmDiscard() {
        // 保存処理中は変更件数が減っても移動させない
        if (this.saving) {
            // 保存中の編集破棄を拒否
            return false;
        }
        // 変更がなければ確認せず遷移
        if (!this.changeCount && !this.inputErrorCount) {
            // 保持する必要のない編集状態を消去
            this.classifyEdits = {};
            // 新しい処理に前回の項目別失敗を持ち越さない
            this.saveErrors = [];
            // 編集内容の確認なしで移動を許可
            return true;
        }
        // 破棄確認の表示失敗でも遷移や未保存入力の破棄を行わない
        const version = this.connectionVersion;
        // 確認結果が戻った時に同じ画面か照合
        try {
            // 前回の破棄確認の表示失敗を再試行時に解除
            this.clearOperationDiagnostic('confirmDiscard');
            // 破棄を明示的に選んだ場合だけ移動
            const confirmed = await LightningConfirm.open({
                message: '未保存のデータ分類があります。変更を破棄して移動しますか？',
                label: '未保存の変更',
                theme: 'warning'
            });
            // キャンセル時は入力を維持
            if (version !== this.connectionVersion)
                // 以前の接続で得た同意を無効化
                return false;
            // 現在の画面の同意だけを編集状態へ反映
            if (confirmed) {
                // 破棄を確認した編集内容を消去
                this.classifyEdits = {};
                // 破棄後の変更件数と入力エラー数を再集計
                this.refreshClassifySummary();
            }
            // 呼び出し元で遷移を判断
            return confirmed;
        } catch (error) {
            // 確認画面の失敗箇所を表示し、既存の画面を維持
            if (version !== this.connectionVersion)
                // 離脱した画面の確認結果を反映しない
                return false;
            // 現在の確認で発生した失敗を表示
            this.reportClientError(error, 'confirmDiscard', 'confirmation');
            // 表示失敗を破棄への同意として扱わない
            return false;
        }
    }
    /**
     * 表示モードの切り替え
     */
    async handleMode(event) {
        // 表示モードの切り替え中の例外を捕捉
        try {
            // 確認中は現在のモードを操作元にも維持
            const control = event.target;
            // 選択された次のモードだけを確定後に反映
            const next = event.detail.value;
            // キャンセルした場合に選択表示だけ先行させない
            control.value = this.mode;
            // 同じモードの再選択や処理中は状態を変えない
            if (
                !this.modeOptions.some((option) => option.value === next) ||
                next === this.mode ||
                this.searchControlsDisabled
            ) {
                // 利用できないモードや現在のモードを除外
                return;
            }
            // 対象の解除と同じ確認・検索状態の破棄を使用
            if (!(await this.handleClearObject())) {
                // 起点を解除できなければモードを維持
                return;
            }
            // 参照元の絞り込みも初期値へ戻す
            this.incomingKind = 'standard';
            // 前の対象の分類候補を持ち越さない
            this.classifyOptions = { ComplianceGroup: [], SecurityClassification: [], BusinessStatus: [] };
            // 前の保存結果を初期状態へ戻す
            this.saveSuccessCount = 0;
            // 前の失敗件数を持ち越さない
            this.saveFailureCount = 0;
            // 未選択状態で項目一覧へスクロールさせない
            this.revealFields = false;
            // 対象は未選択のまま新しいモードへ切り替え
            this.mode = next;
        } catch (error) {
            // 表示モードの切り替えで発生したエラーを記録
            this.reportClientError(error, 'handleMode', 'ui-event');
        }
    }
    /**
     * 分類設定の取得
     */
    async loadClassifyData() {
        // 未選択や読み取りモードでは通信しない
        if (this.isReference || !this.detail) {
            // 構造参照中や対象未選択時の分類取得を省略
            return;
        }
        // 新しい要求の世代を固定
        const sequence = ++this.classifySequence;
        // 分類読取の失敗を画面へ通知
        try {
            // 組織の分類値と選択肢を一括で取得
            const result = await getClassifyData({ objectName: this.detail.apiName });
            // 別の対象へ切り替わった応答を採用しない
            if (sequence !== this.classifySequence) {
                // 以前の分類応答を無視
                return;
            }
            // 項目API名の索引を保持
            this.classifyData = result.rows;
            // API名と表示ラベルを分けた選択肢を保持
            this.classifyOptions = result.options;
            // 権限がある場合だけ編集用の初期値を作成
            // 行の生成は取得した項目一覧を反映するrefreshFieldsで一度だけ行う
            this.classifyState = this.canEditClassifyData ? createClassifyEdits(result.rows) : {};
            // 値または入力エラーの変更を保存可否へ反映
            this.refreshClassifySummary();
            // 読み取り完了後だけ編集開始を許可
            this.classifyDataReady = true;
            // 取得済みの編集可否を件数・型候補・ページへ反映
            this.refreshFields();
            // 正常に取得したら前回の通知を消す
            this.setClassifyNotice('');
        } catch (error) {
            // 切り替え前の失敗で新しい対象の案内を消さない
            if (sequence !== this.classifySequence)
                // 新しい分類結果の上書きを防止
                return;
            // 分類取得と画面モデルの生成失敗を識別
            this.reportClientError(error, 'loadClassifyData', 'classify-data');
            // 取得できなかった情報を未設定値として扱わない
            this.setClassifyNotice(
                getApexMessage(error, 'データ分類を取得できませんでした。もう一度お試しください。'),
                true
            );
        }
    }
    /**
     * コンプライアンス分類候補の開閉
     */
    handleComplianceToggle(event) {
        // コンプライアンス分類候補の開閉中の例外を捕捉
        try {
            // 項目API名で選択状態と表示状態を同じ行へ結び付ける
            const apiName = event.currentTarget.dataset.field;
            // 保存中や参照専用の入力は開かない
            const state = this.classifyEdits[apiName];
            // 取得済みで権限のある行だけ操作
            if (!this.canEditClassifyData || this.busy || !state) {
                // 編集できない項目の入力を無視
                return;
            }
            // 一覧の下端で候補が切れないよう開く方向を決める
            const rect = event.currentTarget.getBoundingClientRect();
            // 固定ヘッダーを含むスクロール領域を基準にする
            const area = event.currentTarget.closest('.c-table-scroll').getBoundingClientRect();
            // 固定ヘッダーへ重ならない範囲だけを上側の余白として扱う
            const headerHeight = event.currentTarget
                .closest('table')
                .querySelector('thead')
                .getBoundingClientRect().height;
            // 既存の非アクティブ値も含めた候補数から必要な高さを見積もる
            const optionCount = new Set([
                ...this.classifyOptions.ComplianceGroup.map((option) => option.value),
                ...(state.original.complianceGroup || '').split(';').filter(Boolean)
            ]).size;
            // 下端の行では十分な余白のある上側だけに開く
            const popupHeight = Math.min(240, optionCount * 24 + 48);
            // 狭い一覧の先頭行で固定ヘッダーの裏へ候補を出さない
            const above = area.bottom - rect.bottom < popupHeight && rect.top - area.top - headerHeight >= popupHeight;
            // 分類値は変更せず候補の開閉だけ反映
            this.classifyEdits = {
                ...this.classifyEdits,
                [apiName]: { ...state, complianceOpen: !state.complianceOpen, complianceAbove: above }
            };
        } catch (error) {
            // コンプライアンス分類候補の開閉で発生したエラーを記録
            this.reportClientError(error, 'handleComplianceToggle', 'ui-event');
        }
    }
    /**
     * 分類候補押下時のフォーカス制御
     */
    handleCompliancePointerDown(event) {
        // 画面イベントの例外をコンポーネント外へ伝播させない
        try {
            // 分類候補を確定するまで入力欄のフォーカスを保持
            event.preventDefault();
        } catch (error) {
            // 分類候補押下時のフォーカス制御で発生したエラーを記録
            this.reportClientError(error, 'handleCompliancePointerDown', 'ui-event');
        }
    }
    /**
     * フォーカス移動時の分類候補の終了
     */
    handleComplianceBlur(event) {
        // フォーカス移動時の分類候補の終了中の例外を捕捉
        try {
            // チェックボックス間の移動では開いたままにする
            if (event.currentTarget.contains(event.relatedTarget)) {
                // 同じ欄の中の移動では候補を維持
                return;
            }
            // 表示中の行だけ更新
            const apiName = event.currentTarget.dataset.field;
            // ページ切り替え後の遅延イベントを無視
            const state = this.classifyEdits[apiName];
            // 選んだ分類は閉じても保持
            if (state) {
                // 対象項目の分類候補の開閉状態を反映
                this.classifyEdits = { ...this.classifyEdits, [apiName]: { ...state, complianceOpen: false } };
            }
        } catch (error) {
            // フォーカス移動時の分類候補の終了で発生したエラーを記録
            this.reportClientError(error, 'handleComplianceBlur', 'ui-event');
        }
    }
    /**
     * 分類候補のキー操作
     */
    handleComplianceKeydown(event) {
        // 分類候補のキー操作中の例外を捕捉
        try {
            // 標準チェックボックスのキー操作を維持
            if (event.key !== 'Escape') {
                // 取消キー以外は通常の入力を維持
                return;
            }
            // 他の領域のEscape処理と競合させない
            event.preventDefault();
            // 開閉処理と同じ行を使用
            const apiName = event.currentTarget.dataset.field;
            // 現在の入力値を保持
            const state = this.classifyEdits[apiName];
            // 編集状態が残る場合だけ閉じる
            if (state) {
                // 対象項目の分類候補を閉じる
                this.classifyEdits = { ...this.classifyEdits, [apiName]: { ...state, complianceOpen: false } };
            }
            // 閉じた候補にフォーカスを残さない
            event.currentTarget.querySelector('button').focus();
        } catch (error) {
            // 分類候補のキー操作で発生したエラーを記録
            this.reportClientError(error, 'handleComplianceKeydown', 'ui-event');
        }
    }
    /**
     * 分類編集値の変更
     */
    handleClassifyChange(event) {
        // 分類編集値の変更中の例外を捕捉
        try {
            // 項目API名からページ外でも同じ編集行を特定
            const apiName = event.target.dataset.field;
            // 変更する分類属性を限定
            const key = event.target.dataset.property;
            // 未取得の行は編集させない
            const state = this.classifyEdits[apiName];
            // 保存中の値変更を拒否
            if (!this.canEditClassifyData || !state || this.saving) {
                // 保存中や編集対象外の更新を防止
                return;
            }
            // 候補に対応することを確認した値だけを反映
            const input = classifyInput(key, event.detail.value, this.classifyOptions, state.original);
            // 不明な入力を空値や以前の選択として保存させない
            if (!input.valid) {
                // 修正されるまで該当行と保存を入力エラーとして扱う
                this.classifyEdits = {
                    ...this.classifyEdits,
                    [apiName]: { ...state, inputErrors: { ...state.inputErrors, [key]: input.message } }
                };
                // 値または入力エラーの変更を保存可否へ反映
                this.refreshClassifySummary();
                // 確認できない値は変更しない
                return;
            }
            // 他の行の入力は保持して、確定した値とエラー解除を反映
            this.classifyEdits = {
                ...this.classifyEdits,
                [apiName]: {
                    ...state,
                    draft: { ...state.draft, [key]: input.value },
                    inputErrors: { ...state.inputErrors, [key]: '' },
                    error: ''
                }
            };
            // 値または入力エラーの変更を保存可否へ反映
            this.refreshClassifySummary();
        } catch (error) {
            // 分類編集値の変更で発生したエラーを記録
            this.reportClientError(error, 'handleClassifyChange', 'ui-event');
        }
    }
    /**
     * データ所有者の検索入力
     */
    handleOwnerSearch(event) {
        // データ所有者の検索入力中の例外を捕捉
        try {
            // 入力した行と確定した検索語を固定
            const apiName = event.target.dataset.field;
            // 後続の応答でも同じ検索語を使用
            const term = event.target.value;
            // 編集中の行だけを検索対象にする
            const state = this.classifyEdits[apiName];
            // 保存中や参照専用の操作では通信しない
            if (!this.canEditClassifyData || this.busy || !state || state.owner.value) {
                // 所有者確定済みの項目での検索を抑止
                return;
            }
            // 空欄のクリックや空白だけの入力では検索せず候補を閉じる
            const open = Boolean(term.trim());
            // 同じ候補を開いている間のクリックによる二重検索を防ぐ
            if (open && state.ownerOpen && state.ownerQuery === term) {
                // 同じ検索語での候補の再取得を省略
                return;
            }
            // 行ごとの最新要求だけを採用
            const sequence = ++this.ownerSequence;
            // 所有者IDを維持して古い検索候補だけを外す
            this.classifyEdits = {
                ...this.classifyEdits,
                [apiName]: {
                    ...state,
                    ownerSearch: term,
                    ownerQuery: open ? term : undefined,
                    ownerLoading: open,
                    ownerRequest: sequence,
                    ownerOpen: open,
                    ownerActive: -1,
                    ownerOptions: createOwnerOptions([], state.owner)
                }
            };
            // フォーカス移動を待たず入力時に通信を開始
            if (open) {
                // 編集中の項目と検索世代を指定して所有者候補を取得
                this.searchOwnerCandidates(apiName, term, sequence);
            }
        } catch (error) {
            // データ所有者の検索入力で発生したエラーを記録
            this.reportClientError(error, 'handleOwnerSearch', 'ui-event');
        }
    }
    // 所有者候補の検索に失敗した項目
    ownerErrorField;
    /**
     * データ所有者候補の検索
     */
    async searchOwnerCandidates(apiName, term, sequence) {
        // 破棄済み・選択済みの行や画面終了後には通信しない
        if (!this.componentConnected || sequence !== this.classifyEdits[apiName]?.ownerRequest || this.saving) {
            // 離脱前や再検索前の候補を無視
            return;
        }
        // 最新結果だけを行へ設定
        try {
            // 所有者候補の取得は表示名で検索
            const options = await searchClassifyOwners({ term });
            // 削除済み行や古い応答へ反映しない
            if (!this.componentConnected || this.saving || sequence !== this.classifyEdits[apiName]?.ownerRequest) {
                // 保存中や古い要求の応答を破棄
                return;
            }
            // 応答待ちに変更された選択も検索結果から消さない
            const state = this.classifyEdits[apiName];
            // 同じIDの最新候補があればIDと表示名の組として差し替える
            const owner = options.find((option) => option.value === state.owner.value) || state.owner;
            // 現在の選択値を検索結果と一緒に保持
            this.classifyEdits = {
                ...this.classifyEdits,
                [apiName]: {
                    ...state,
                    owner,
                    ownerLoading: false,
                    ownerSearch: term,
                    ownerOptions: createOwnerOptions(options, owner)
                }
            };
            // 別の項目の候補取得で失敗した診断は消さない
            if (this.ownerErrorField === apiName) {
                // 同じ項目の候補検索が復旧
                this.clearOperationDiagnostic('searchOwnerCandidates');
            }
            // 検索が完了したことと該当件数を明示
            this.setClassifyNotice(`所有者候補を${options.length}件取得しました。`);
        } catch (error) {
            // 終了済みの編集から失敗通知を戻さない
            if (!this.componentConnected || this.saving || sequence !== this.classifyEdits[apiName]?.ownerRequest) {
                // 現在の編集と無関係な失敗を無視
                return;
            }
            // 再試行の成功を同じ項目で判定
            this.ownerErrorField = apiName;
            // 保存処理以外の所有者検索エラーも処理名を表示
            this.reportClientError(error, 'searchOwnerCandidates', 'owner-search');
            // 同じ検索語のクリックを重複要求として拒否しない
            const state = this.classifyEdits[apiName];
            // 入力と選択値は維持し、失敗した候補の状態だけを解除
            this.classifyEdits = {
                ...this.classifyEdits,
                [apiName]: { ...state, ownerQuery: undefined, ownerLoading: false, ownerOpen: false, ownerActive: -1 }
            };
            // 検索に失敗した理由を通知
            this.setClassifyNotice(
                getApexMessage(error, '所有者候補を取得できませんでした。もう一度お試しください。'),
                true
            );
        }
    }
    /**
     * 所有者候補押下時のフォーカス制御
     */
    handleOwnerPointerDown(event) {
        // 画面イベントの例外をコンポーネント外へ伝播させない
        try {
            // 所有者候補を確定する前に入力欄が閉じるのを防止
            event.preventDefault();
        } catch (error) {
            // 所有者候補押下時のフォーカス制御で発生したエラーを記録
            this.reportClientError(error, 'handleOwnerPointerDown', 'ui-event');
        }
    }
    /**
     * フォーカス移動時の所有者候補の終了
     */
    handleOwnerBlur(event) {
        // フォーカス移動時の所有者候補の終了中の例外を捕捉
        try {
            // 同じルックアップ内の操作は継続
            if (event.currentTarget.contains(event.relatedTarget)) {
                // 候補内の移動で所有者検索を閉じない
                return;
            }
            // 他の行の入力状態は変えない
            const apiName = event.currentTarget.dataset.field;
            // ページ切り替えで消えた行への通知を無視
            const state = this.classifyEdits[apiName];
            // 未確定の検索結果を再表示しない
            if (state) {
                // 移動元の所有者候補を閉じる
                this.classifyEdits = {
                    ...this.classifyEdits,
                    [apiName]: { ...state, ownerOpen: false, ownerRequest: ++this.ownerSequence }
                };
            }
        } catch (error) {
            // フォーカス移動時の所有者候補の終了で発生したエラーを記録
            this.reportClientError(error, 'handleOwnerBlur', 'ui-event');
        }
    }
    /**
     * データ所有者の解除
     */
    async handleOwnerClear(event) {
        // データ所有者の解除中の例外を捕捉
        try {
            // 操作した行だけを特定
            const apiName = event.currentTarget.dataset.field;
            // 保存中と権限不足の操作は受け付けない
            if (!this.canEditClassifyData || this.busy || !this.classifyEdits[apiName]) {
                // 編集できない所有者欄の操作を無視
                return;
            }
            // 再描画で解除ボタンが消える前に、同じ行の所有者欄を保持
            const lookup = event.currentTarget.closest('.c-owner-lookup');
            // IDと表示名を一緒に解除して古い検索応答を無効化
            this.classifyEdits = {
                ...this.classifyEdits,
                [apiName]: {
                    ...this.classifyEdits[apiName],
                    owner: { value: '', label: '' },
                    ownerSearch: '',
                    ownerOpen: false,
                    ownerActive: -1,
                    ownerRequest: ++this.ownerSequence,
                    inputErrors: { ...this.classifyEdits[apiName].inputErrors, owner: '' },
                    error: ''
                }
            };
            // 値または入力エラーの変更を保存可否へ反映
            this.refreshClassifySummary();
            // 読み取り専用欄が空の検索欄に切り替わった後、次の入力を受け付ける。
            await Promise.resolve();
            // 所有者の入力欄でキー操作を再開
            lookup.querySelector('input')?.focus();
        } catch (error) {
            // データ所有者の解除で発生したエラーを記録
            this.reportClientError(error, 'handleOwnerClear', 'ui-event');
        }
    }
    /**
     * 所有者候補のキー操作
     */
    handleOwnerKeydown(event) {
        // 所有者候補のキー操作中の例外を捕捉
        try {
            // IME変換中のEnterでは検索・選択しない
            if (event.isComposing) {
                // 日本語の変換確定を待つ
                return;
            }
            // 別の行の候補へ選択を流用しない
            const apiName = event.currentTarget.dataset.field;
            // 保存中はキーボード操作も拒否
            const state = this.classifyEdits[apiName];
            // 保存中と存在しない行は変更しない
            if (!state || this.busy) {
                // 編集中の対象がない場合は終了
                return;
            }
            // 選択済みのpillをDeleteで解除し、既存の保存可否判定を使う
            if (state.owner.value) {
                // 解除ボタンと同じ権限・要求世代の検証を通す
                if (event.key === 'Delete') {
                    // 削除キーを所有者の選択解除だけに使用
                    event.preventDefault();
                    // キー入力から所有者選択を解除
                    this.handleOwnerClear(event);
                }
                // 選択済み名称は候補検索へ流用しない
                return;
            }
            // 空値を含まない表示候補と同じ順番を使用
            const options = state.ownerOptions.filter((option) => option.value);
            // Escapeは値を変えず候補だけ閉じる
            if (event.key === 'Escape') {
                // 所有者候補の取消時に入力欄の既定動作を抑止
                event.preventDefault();
                // 候補を閉じて進行中の所有者検索を無効化
                this.classifyEdits = {
                    ...this.classifyEdits,
                    [apiName]: { ...state, ownerOpen: false, ownerRequest: ++this.ownerSequence }
                };
                // 取消キーでの所有者の確定を防止
                return;
            }
            // 対象オブジェクトと同じく、検索語がある場合だけ上下キーで候補を開く
            if (!state.ownerOpen && ['ArrowDown', 'ArrowUp'].includes(event.key)) {
                // 上下キーを候補の展開に使い入力位置を維持
                event.preventDefault();
                // 入力された語で所有者候補を再検索
                this.handleOwnerSearch(event);
                // 所有者検索の開始後はキー操作を終了
                return;
            }
            // 閉じた候補をEnterで確定しない
            if (!state.ownerOpen) {
                // 閉じた候補の選択を防止
                return;
            }
            // Enterは強調した候補、または唯一の候補を選択
            if (event.key === 'Enter') {
                // 表示中の同じ候補配列から選択対象を固定
                const option = options[state.ownerActive] || (options.length === 1 ? options[0] : undefined);
                // 候補が一意に決まらなければ変更しない
                if (option) {
                    // 候補確定とフォームの送信が同時に起きるのを防止
                    event.preventDefault();
                    // 選択値と対象項目を指定して所有者を確定
                    this.handleOwnerSelect({ currentTarget: { dataset: { field: apiName, value: option.value } } });
                }
                // Enterを他の入力操作へ伝播させない
                return;
            }
            // 上下キーは候補の範囲内を循環
            if (['ArrowDown', 'ArrowUp'].includes(event.key) && options.length) {
                // ページ全体がスクロールしないようにする
                event.preventDefault();
                // 未選択から上キーなら末尾へ移動
                const active = state.ownerActive ?? -1;
                // 表示行にだけ選択位置を保持
                this.classifyEdits = {
                    ...this.classifyEdits,
                    [apiName]: {
                        ...state,
                        ownerOpen: true,
                        ownerActive:
                            event.key === 'ArrowDown'
                                ? (active + 1) % options.length
                                : (active <= 0 ? options.length : active) - 1
                    }
                };
            }
        } catch (error) {
            // 所有者候補のキー操作で発生したエラーを記録
            this.reportClientError(error, 'handleOwnerKeydown', 'ui-event');
        }
    }
    /**
     * データ所有者の選択
     */
    handleOwnerSelect(event) {
        // データ所有者の選択中の例外を捕捉
        try {
            // 入力対象の行を固定
            const apiName = event.currentTarget.dataset.field;
            // 保存中は値を固定
            if (!this.canEditClassifyData || this.saving) {
                // 権限不足や保存中の入力確定を防止
                return;
            }
            // 保存用のIDは選択肢に存在する候補からだけ採用
            const state = this.classifyEdits[apiName];
            // 取り消した行へ遅延したイベントを反映しない
            if (!state) {
                // 存在しない分類行の変更を無視
                return;
            }
            // IDと表示名が結び付いた候補をそのまま選択
            const owner = state.ownerOptions.find((option) => option.value === event.currentTarget.dataset.value);
            // 対応がない値を未設定や別の候補へ置き換えない
            if (!owner) {
                // 入力を確定できない理由を対象項目に記録
                this.classifyEdits = {
                    ...this.classifyEdits,
                    [apiName]: {
                        ...state,
                        inputErrors: {
                            ...state.inputErrors,
                            owner: '有効な所有者候補から選択してください。入力が確定するまで保存できません。'
                        }
                    }
                };
                // 所有者の変更を編集件数に反映
                this.refreshClassifySummary();
                // 無効な値を編集データへ取り込まない
                return;
            }
            // Metadata APIの識別名はクライアントでは生成しない
            this.classifyEdits = {
                ...this.classifyEdits,
                [apiName]: {
                    ...state,
                    owner,
                    ownerOpen: false,
                    ownerActive: -1,
                    ownerSearch: '',
                    ownerRequest: ++this.ownerSequence,
                    inputErrors: { ...state.inputErrors, owner: '' },
                    error: ''
                }
            };
            // 値または入力エラーの変更を保存可否へ反映
            this.refreshClassifySummary();
        } catch (error) {
            // データ所有者の選択で発生したエラーを記録
            this.reportClientError(error, 'handleOwnerSelect', 'ui-event');
        }
    }
    // 確認から保存まで同時に一つの出力だけを所有する。
    exportController;
    // ブラウザの保存開始後も次の出力または離脱までURLを維持
    downloadUrl;

    /**
     * ダウンロード URL の解放
     */
    releaseDownload() {
        // 初回は解放対象がない。
        if (!this.downloadUrl)
            // 未作成のファイル URL は解放不要
            return;
        // 直前のファイルだけを解放
        URL.revokeObjectURL(this.downloadUrl);
        // 同じURLを二重に解放しない。
        this.downloadUrl = undefined;
    }

    /**
     * CSV の出力
     */
    async handleExportCsv() {
        // 確認中の連打と不完全な入力からの出力を防ぐ。
        if (this.exportController || this.csvExportDisabled)
            // 出力の重複や条件未確定での保存を防止
            return;
        // 画面を離れると同じインスタンスへ戻っても無効になる。
        const controller = createExportCancellation();
        // 次の確認を開始するまでこの操作だけを追跡する。
        this.exportController = controller;
        // 出力の成否にかかわらず中断用の状態を解放
        try {
            // 確認した対象・モード・編集値を一つの出力に固定
            const detail = this.detail;
            // 項目定義と分類は列数と対象項目が異なる。
            const reference = this.isReference;
            // 分類モードでは確認時点の入力を使用
            const edits = this.classifyEdits;
            // 対象の判定と件数表示に同じ一覧を使う。
            const savedClassification = this.classifyData;
            // 確認に表示した対象を出力時にも使用
            const fields = this.filtered;
            /**
             * CSV 出力要求の有効判定
             */
            const current = () =>
                !controller.signal.aborted &&
                this.detail === detail &&
                this.isReference === reference &&
                !this.csvExportDisabled;
            // 全件の作成とモーダルの正常終了が揃った場合だけ保存
            let file;
            // 設定変更履歴と同じ確認・進捗・キャンセル・再試行を使う。
            const completed = await CsvExportModal.open({
                size: 'small',
                label: 'CSV出力',
                ownerSignal: controller.signal,
                exportSubject: `${detail.label}（${detail.apiName}）の${reference ? '項目定義' : 'データ分類'} 全${fields.length.toLocaleString('ja-JP')}件`,
                buildFile: async (_selection, isOpen, progress) => {
                    // 閉じたモーダルから読み取りを開始しない。
                    if (!current() || !isOpen())
                        // 閉じた画面に進捗を反映しない
                        return;
                    // 構造CSVの保存済み分類だけを出力時に取得
                    let classification = savedClassification;
                    // 分類情報の取得失敗を出力処理から分離
                    try {
                        // 編集権限がなくても閲覧可能な保存済み分類を利用する。
                        if (reference && fields.length)
                            // 対象オブジェクトの最新の分類行をCSV向けに取得
                            classification = (await getClassifyData({ objectName: detail.apiName })).rows;
                    } catch (error) {
                        // 失敗した処理位置を記録し、モーダルには再試行の案内を返す。
                        if (current() && isOpen())
                            // 分類取得時に発生した出力エラーを記録
                            this.reportClientError(error, 'handleExportCsv', 'ui-event');
                        // 応答本文や内部情報は利用者向けの案内へ転記しない。
                        throw new Error('データ分類を取得できませんでした。もう一度出力してください。');
                    }
                    // 進捗とファイル本体に同じ順序・同じ明細を使う。
                    const groups = csvParts({
                        fields,
                        reference,
                        locale,
                        timeZone,
                        classification,
                        edits,
                        objectName: detail.apiName,
                        objectLabel: detail.label
                    });
                    // 全件が揃った場合だけモーダル終了後の保存対象にする。
                    file = await buildCsvBlob(groups, () => current() && isOpen(), progress);
                    // 同じモーダルで再試行して作成できた場合だけ前回の出力診断を解除
                    if (file && current() && isOpen()) {
                        // 取消済みの要求では診断を更新しない
                        this.clearOperationDiagnostic('handleExportCsv');
                    }
                }
            });
            // 閉じるアニメーション中に対象を離れた場合も保存しない。
            if (!completed || !file || !current())
                // 完了した最新のファイルだけを保存対象に限定
                return;
            // 直前のダウンロード用URLと入れ替える。
            this.releaseDownload();
            // テンプレート内のリンクからローカルへ保存
            this.downloadUrl = URL.createObjectURL(file);
            // このコンポーネントに属するリンクだけを使用
            const link = this.template.querySelector('[data-download]');
            // ファイル名には対象API名と利用者のタイムゾーンを使用
            link.download = csvFileName(detail.apiName, reference, new Date(), timeZone);
            // 作成したファイルだけを保存先へ渡す。
            link.href = this.downloadUrl;
            // 完成したCSVのダウンロードを開始
            link.click();
        } catch (error) {
            // モーダル自体やダウンロードの失敗を親画面で通知
            if (!controller.signal.aborted && this.componentConnected) {
                // CSV作成と保存の失敗箇所を記録
                this.reportClientError(error, 'handleExportCsv', 'ui-event');
                // 処理後の案内が見えるよう画面先頭へ移動
                scrollToScreenStart(this.template.querySelector('main'));
            }
        } finally {
            // 古い処理で新しい出力のロックを解除しない。
            if (this.exportController === controller)
                // 出力終了後に再操作を許可
                this.exportController = undefined;
        }
    }
    /**
     * CSV の取り込み
     */
    async handleImportCsv(event) {
        // CSV の取り込み中の例外を捕捉
        try {
            // ファイル選択キャンセルでは現在の入力を変更しない
            const file = event.target.files?.[0];
            // 未取得・参照専用・通信中の取り込みを拒否
            if (!file || this.csvDisabled) {
                // ファイル未指定や取込不可の場合は終了
                return;
            }
            // 同じファイルも修正後に選び直せる状態へ戻す
            event.target.value = '';
            // 読取中に対象が変わった場合の結果反映を抑止
            const detail = this.detail;
            // 分類の取得世代と同じ境界でCSVを照合
            const sequence = this.classifySequence;
            // ファイル読取と候補確認の間は編集・対象変更を抑止
            const version = this.connectionVersion;
            /**
             * CSV 取り込み要求の有効判定
             */
            const current = () =>
                version === this.connectionVersion &&
                this.componentConnected &&
                this.detail === detail &&
                this.classifySequence === sequence;
            // 画面離脱時に読取や確認を中断できるようにする。
            this.pendingInput = 'import';
            // 取込中の入力変更を止める。
            this.busy = true;
            // 新しい取込では前回の読取や照合の例外を持ち越さない
            this.clearOperationDiagnostic('handleImportCsv');
            // 前回のCSVエラーだけを解除
            this.csvErrors = [];
            // ファイルを読む段階も処理中と通知
            this.setClassifyNotice('CSVを確認しています…');
            // 処理後の案内が見えるよう画面先頭へ移動
            scrollToScreenStart(this.template.querySelector('main'));
            // 検証完了前の失敗から既存の編集内容を保護
            try {
                // 過大なファイルをブラウザの状態へ展開しない
                if (!/\.csv$/iu.test(file.name) || file.size > CLASSIFY_CSV_LIMITS.bytes) {
                    // 読み込めるファイルの上限を案内
                    throw new CsvInputError(
                        `${CLASSIFY_CSV_LIMITS.bytes / (1024 * 1024)}MiB以下のUTF-8 CSVファイルを選択してください。`
                    );
                }
                // ファイル読取はLWCのControllerに残す
                const text = await new Promise((resolve, reject) => {
                    // 利用者が選択したローカルファイルだけを読み取る
                    const reader = new FileReader();
                    // ファイル内容はサーバーへアップロードしない
                    reader.onload = () => resolve(reader.result);
                    // 読取失敗を空のCSVとして扱わない
                    reader.onerror = () => reject(new CsvInputError('CSVファイルを読み取れませんでした。'));
                    // Excelで保存する際もUTF-8を使用
                    reader.readAsText(file, 'UTF-8');
                });
                // 別の画面・対象の分類へ読取結果を対応付けない
                if (!current()) {
                    // 以前の対象の読込結果を破棄
                    return;
                }
                // CSVの列・項目・候補値を既存の入力規則で確認
                const parsed = readClassifyCsv(
                    text,
                    detail.apiName,
                    this.classifyEdits,
                    this.classifyOptions,
                    this.classifyData,
                    detail.fields
                );
                // 行エラーがあれば所有者検索も入力反映も行わない
                if (parsed.errors.length) {
                    // CSVの検証エラーを行別に表示
                    this.csvErrors = parsed.errors;
                    // CSVの入力不備による反映中止を通知
                    this.setClassifyNotice('CSVにエラーがあります。入力内容は変更していません。', true);
                    // 不正なCSVによる編集中の値の変更を防止
                    return;
                }
                // 追加確認が必要な所有者IDだけをまとめて照合
                const batches = classifyOwnerBatches(parsed.ownerIds);
                // 分割照合の途中で入力を反映せず、すべての結果を待つ
                const owners = await batches.reduce(
                    (pending, batch) =>
                        pending.then(async (known) => {
                            // 別の画面・対象へ移った後は追加要求を送らない
                            if (!current()) {
                                // 確認済みの所有者情報を再利用
                                return known;
                            }
                            // 所有者の読取だけを小分けに実行
                            const response = await resolveClassifyOwners({ idsJson: JSON.stringify(batch) });
                            // 各バッチのID対応を検証してから集約
                            return mergeClassifyOwners(batch, response, known);
                        }),
                    Promise.resolve({})
                );
                // 所有者確認中の画面変更を採用しない
                if (!current()) {
                    // 対象変更前の照合結果を破棄
                    return;
                }
                // 対象外の手入力は維持し、CSVの同じ行だけへ合成
                const result = applyClassifyCsv(parsed.rows, owners, this.classifyEdits, ++this.ownerSequence);
                // IDの不足や無効ユーザーも全体を反映しない
                if (result.errors.length) {
                    // 所有者を確認できない行を表示
                    this.csvErrors = result.errors;
                    // 所有者の照合不成立で編集内容を維持したことを案内
                    this.setClassifyNotice('CSVの所有者を確認してください。入力内容は変更していません。', true);
                    // 所有者未確認の変更を反映しない
                    return;
                }
                // 既存の未保存変更をCSVで置き換える前だけ確認
                if (this.changeCount || this.inputErrorCount) {
                    // 保存は行わず画面の未保存入力だけを置き換える
                    const confirmed = await LightningConfirm.open({
                        label: 'CSVの反映',
                        message: 'CSVに含まれる項目の未保存変更を置き換えますか？CSVにない項目の変更は保持します。',
                        theme: 'warning'
                    });
                    // キャンセルでは入力と保存基準を維持
                    if (!current())
                        // 失効した要求からの画面更新を抑止
                        return;
                    // 現在の画面だけにキャンセルを通知
                    if (!confirmed) {
                        // キャンセル後も編集中の値が残ることを通知
                        this.setClassifyNotice('CSVの反映を中止しました。入力内容は変更していません。');
                        // 取込中止時は編集内容を維持
                        return;
                    }
                }
                // 確認ダイアログの待機中も同じ対象であることを確認
                if (!current()) {
                    // 取込開始時と異なる対象への反映を防止
                    return;
                }
                // 全件の検証後だけ既存の編集状態へ適用
                this.classifyEdits = result.edits;
                // 値または入力エラーの変更を保存可否へ反映
                this.refreshClassifySummary();
                // この段階では分類を更新していないことを通知
                this.setClassifyNotice(
                    `CSVから${parsed.rows.length}項目を入力欄へ反映しました。変更内容を確認して「保存」を押してください。`
                );
            } catch (error) {
                // ファイル本文を記録せずCSV処理の失敗箇所を表示
                if (!current())
                    // 失効した要求からの画面更新を抑止
                    return;
                // 現在の取込の失敗だけを表示
                if (error instanceof CsvInputError) {
                    // 入力不備は元のレコード番号と固定の修正理由を表示
                    this.csvErrors = [{ line: error.line, message: error.message }];
                } else {
                    // APIや予期しない例外は公開できる案内だけを表示
                    this.reportClientError(error, 'handleImportCsv', 'csv-import');
                    this.csvErrors = [{ message: reduceErrors(error, 'CSVを確認できませんでした。') }];
                }
                this.setClassifyNotice('CSVを取り込めませんでした。入力内容は変更していません。', true);
            } finally {
                // 元の要求の対象だけ操作を再開
                if (current()) {
                    // この接続の取込処理を終了
                    this.pendingInput = undefined;
                    // 他の接続のロックには触れない。
                    this.busy = false;
                }
            }
        } catch (error) {
            // CSV の取り込みで発生したエラーを記録
            this.reportClientError(error, 'handleImportCsv', 'ui-event');
        }
    }
    /**
     * CSV 操作の案内
     */
    get csvHelp() {
        // CSVの文字コードと容量の制限を表示
        return `UTF-8・${CLASSIFY_CSV_LIMITS.bytes / (1024 * 1024)}MiB・${CLASSIFY_CSV_LIMITS.rows.toLocaleString('ja-JP')}行以内のCSVを使用します。空欄は未設定、複数のコンプライアンス分類は ; 区切りです。所有者は18桁IDを指定します。読み込み後に「保存」で更新します。`;
    }
    /**
     * CSV 操作の無効判定
     */
    get csvDisabled() {
        // 分類の準備状態と権限から取込可否を判定
        return !this.canEditClassifyData || this.busy || !this.classifyDataReady || !this.detail;
    }
    /**
     * CSV 出力の無効判定
     */
    get csvExportDisabled() {
        // データ取得中や入力不備がある場合は出力を制限
        return this.busy || !this.detail || (this.isClassify && (!this.classifyDataReady || this.hasInputErrors));
    }
    /**
     * CSV エラーの有無
     */
    get hasCsvErrors() {
        // 分類画面で取込エラーの表示を判定
        return this.detail && this.isClassify && this.csvErrors.length > 0;
    }
    /**
     * 分類設定の保存
     */
    async handleSaveClassifyData() {
        // 再接続後の新しい操作とこの保存を区別
        const operationVersion = this.connectionVersion;
        // 例外が発生した処理段階を保存前と保存中で区別
        let phase = 'preparation';
        // 二重クリックの早期終了で先行処理のロックを解除しない
        let ownsSaveLock = false;
        // 保存要求の組み立てから確認画面の表示まで同じ捕捉範囲にする
        try {
            // 終了した画面から保存を開始しない
            if (!this.componentConnected) {
                // 離脱後の画面更新を防止
                return;
            }
            // 処理中は通知やロックを先行処理へ任せる
            if (this.busy || this.saving) {
                // 保存の二重開始を防止
                return;
            }
            // 保存対象がない場合や入力エラーを無反応のままにしない
            if (!this.detail || this.saveDisabled) {
                // 保存できない理由を既存の案内領域へ表示
                scrollToScreenStart(this.template.querySelector('main'));
                // 保存できない理由を入力不備と対象なしに分けて案内
                this.setClassifyNotice(
                    this.hasInputErrors
                        ? '入力エラーを修正してから保存してください。'
                        : '保存できる変更がありません。対象と分類の取得状態・編集権限を確認してください。',
                    true
                );
                // 確認なしで保存処理を開始しない
                return;
            }
            // 再試行時に以前の診断表示を消す
            this.clientError = undefined;
            // 確認開始時の対象と編集内容を一組で固定
            const detail = this.detail;
            // 対象を再取得した場合も以前の確認を採用しない
            const sequence = this.classifySequence;
            // 変更行の生成で起きるJS例外も保存前の失敗として扱う
            const changes = classifyChanges(this.classifyEdits);
            // 確認中から入力変更・対象変更・二重保存を抑止
            this.saving = true;
            // 既存のスピナーと操作要素の無効化を共用
            this.busy = true;
            // この要求が設定したロックだけを最後に解除
            ownsSaveLock = true;
            // 以前の要求の集計を混ぜない
            this.saveSuccessCount = 0;
            // 部分失敗も要求単位で集計
            this.saveFailureCount = 0;
            // 保存前の失敗と保存開始後の失敗を区別
            phase = 'confirmation';
            // 確認画面には更新する項目数だけを案内
            const confirmed = await LightningConfirm.open({
                label: '保存の確認',
                message: `${changes.length}項目のデータ分類を保存しますか？`,
                theme: 'warning'
            });
            // 確認した対象が有効な間だけ更新を開始
            if (
                !this.componentConnected ||
                operationVersion !== this.connectionVersion ||
                this.detail !== detail ||
                this.classifySequence !== sequence
            ) {
                // 確認前の画面からの保存を中止
                return;
            }
            // キャンセルと表示失敗を混同しない
            if (!confirmed) {
                // 保存中止を編集画面に反映
                this.setClassifyNotice('保存をキャンセルしました。');
                // 取消後に更新要求を送信しない
                return;
            }
            // 保存開始後は未実行と案内せず確認済みの件数を表示
            phase = 'saving';
            // 接続確認を待つ間も確定済み件数を表示
            this.setClassifyNotice(`0 / ${changes.length}項目を処理済み…`);
            // 描画後に保存の進捗を表示
            this.revealSaveProgress = true;
            // 保存中の操作を制限
            this.saveInProgress = true;
            // 固定したオブジェクトと変更内容を少数ずつ順に処理
            await this.saveClassifyRows(detail.apiName, changes, operationVersion);
            // 古い保存の完了案内で復帰後の状態を上書きしない
            if (!this.componentConnected || operationVersion !== this.connectionVersion) {
                // 離脱前の保存処理の続行を防止
                return;
            }
            // 完了時には成功・失敗を混同せず表示
            this.setClassifyNotice(
                this.saveFailureCount
                    ? `保存結果：成功${this.saveSuccessCount}件・失敗${this.saveFailureCount}件。失敗した項目の編集内容は保持しています。`
                    : `${this.saveSuccessCount}項目のデータ分類を保存しました。`,
                this.saveFailureCount > 0
            );
        } catch (error) {
            // 離脱前の失敗を復帰後の操作へ反映しない
            if (!this.componentConnected || operationVersion !== this.connectionVersion) {
                // 再接続前の処理を無効化
                return;
            }
            // 保存の準備・確認表示・API実行を識別して画面内へ表示
            if (phase === 'saving') {
                // 保存要求の公開メッセージから本人照合などの固定コードを識別する
                const message = getApexMessage(error, '最新状態を確認してから再操作してください。');
                this.reportClientError(error, 'handleSaveClassifyData', phase, message);
                // 自動再実行せず最新状態の確認を案内
                this.setClassifyNotice(`成功確認済み${this.saveSuccessCount}件。処理を中断しました。${message}`, true);
            } else {
                // 送信前の画面例外には固定の診断を使用
                this.reportClientError(error, 'handleSaveClassifyData', phase);
                // 準備失敗と確認画面の表示失敗を識別し、更新未実行を明示
                this.setClassifyNotice(
                    `${phase === 'confirmation' ? '保存確認画面の表示' : '保存内容の準備'}に失敗しました（${error?.name || 'Error'}）。保存は実行していません。`,
                    true
                );
            }
        } finally {
            // この要求が開始した場合だけ保存処理の操作ロックを解除
            if (ownsSaveLock && operationVersion === this.connectionVersion) {
                // 保存処理の操作ロックを解除
                this.saving = false;
                // 保存結果が確定したら進捗通知を閉じる
                this.saveInProgress = false;
                // 次の編集を許可
                this.busy = false;
            }
        }
    }
    /**
     * 分類設定行の一括保存
     */
    async saveClassifyRows(objectName, changes, operationVersion) {
        // 内部の保存処理を直接呼ばれた場合も標準権限を必須にする
        if (!this.canEditClassifyData) {
            // 分類の変更に必要な権限を案内
            throw new Error(
                'データ分類の変更には「データ分類の変更」または「オブジェクトのカスタマイズ」権限が必要です。システム管理者にお問い合わせください。'
            );
        }
        // 本人確認は各保存要求のApex入口に集約し、API上限に合わせて分割
        const batches = classifyBatches(changes);
        // 確認済み項目数だけを進捗として表示
        let processed = 0;
        // 前の一括保存の確認後に次へ進み、同時送信しない
        await batches.reduce(
            (pending, batch) =>
                pending.then(async () => {
                    // 画面離脱後は未送信のバッチを開始しない
                    if (!this.componentConnected || operationVersion !== this.connectionVersion) {
                        // 古い保存処理の結果を無視
                        return;
                    }
                    // 未確定の項目を処理済みに数えない
                    this.setClassifyNotice(`${processed} / ${changes.length}項目を処理済み…`);
                    // 各行の対象・基準値・編集値を同じ要求へまとめる
                    this.pendingSave = saveClassifyData({ objectName, changesJson: JSON.stringify(batch) });
                    // 応答内容は送信時の接続だけが使い、復帰時は完了だけを待つ
                    let results;
                    // 要求の成否にかかわらず待機中の保存を解除
                    try {
                        // 送信済みの変更に対する項目別結果を取得
                        results = await this.pendingSave;
                    } finally {
                        // 完了した要求を再接続時の待機対象から除外
                        this.pendingSave = undefined;
                    }
                    // 送信済み要求の応答で新しい画面状態を変更しない
                    if (!this.componentConnected || operationVersion !== this.connectionVersion) {
                        // 最新の画面の操作状態を維持
                        return;
                    }
                    // 応答順に依存せずAPI名と所有者IDを照合
                    const updated = applyClassifyBatch(batch, this.classifyEdits, this.classifyData, results);
                    // 表示行を更新する前に成功項目の保存値を揃える
                    this.classifyData = updated.classifyData;
                    // 編集値と保存値が揃った状態で件数と表示行を一度だけ更新
                    this.classifyEdits = updated.edits;
                    // 値または入力エラーの変更を保存可否へ反映
                    this.refreshClassifySummary();
                    // 失敗項目の入力は維持して成否を集計
                    this.saveSuccessCount += updated.successCount;
                    // 更新拒否と確認不能を失敗件数に含める
                    this.saveFailureCount += updated.failureCount;
                    // 次の一括要求へ進む前に件数を確定
                    processed += batch.length;
                }),
            Promise.resolve()
        );
    }
    /**
     * 保存エラーの有無
     */
    get hasSaveErrors() {
        // 詳細表示中に保存エラーの有無を確認
        return this.detail && this.isClassify && this.saveErrors.length > 0;
    }
    /** CSV取込内容の確認中判定 */
    get checkingCsv() {
        // 現在の入力操作がCSV取込の間だけ案内を進捗表示にする。
        return this.pendingInput === 'import';
    }
    /**
     * 表示モード名
     */
    get modeLabel() {
        // 選択した表示モードの名称を取得
        return this.modeOptions.find((option) => option.value === this.displayMode)?.label || '';
    }
    /**
     * 参照モードの判定
     */
    get isReference() {
        // 構造参照モードを判定
        return this.mode === 'reference';
    }
    /**
     * 分類モードの判定
     */
    get isClassify() {
        // 分類モードを判定
        return !this.isReference;
    }
    /**
     * 分類設定の編集可否
     */
    get canEditClassifyData() {
        // 分類変更またはカスタマイズの権限を確認
        return hasModifyDataClassification === true || hasCustomizeApplication === true;
    }
    /**
     * 保存ボタンの無効判定
     */
    get saveDisabled() {
        // 認証と権限から分類操作の可否を判定
        return (
            this.apiAuthenticationStatus !== 'AUTHENTICATED' ||
            !this.canEditClassifyData ||
            this.busy ||
            !this.classifyDataReady ||
            !this.changeCount ||
            this.hasInputErrors
        );
    }
    /**
     * 入力エラーの有無
     */
    get hasInputErrors() {
        // 未解決の入力エラーを判定
        return this.inputErrorCount > 0;
    }

    /** 画面内の処理中表示 */
    get showSpinner() {
        // 同時に動いている処理がすべて終了したら非表示にする。
        return (
            !this.loadingRelations &&
            (this.apiAuthenticationPending || this.busy || this.candidatesBusy || this.saving || this.checkingCsv)
        );
    }
}
