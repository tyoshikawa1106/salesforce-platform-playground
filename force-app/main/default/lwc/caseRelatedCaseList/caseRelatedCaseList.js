import { errorNoticePreview } from 'c/salesforceApiUtils';
import { shouldUpdateDiagnostic } from 'c/lwcDiagnosticUtils';
import { clientErrorDetails } from './caseRelatedCaseListLogic';
import { LightningElement, api, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { getFieldValue, getRecord } from 'lightning/uiRecordApi';
import { getObjectInfo } from 'lightning/uiObjectInfoApi';
import { getLayout } from 'lightning/uiLayoutApi';
import CASE_OBJECT from '@salesforce/schema/Case';
import { getRelatedListRecords } from 'lightning/uiRelatedListApi';
import CASE_ID_FIELD from '@salesforce/schema/Case.Id';
import CASE_ACCOUNT_ID_FIELD from '@salesforce/schema/Case.AccountId';
import CASE_CONTACT_ID_FIELD from '@salesforce/schema/Case.ContactId';
import CASE_NUMBER_FIELD from '@salesforce/schema/Case.CaseNumber';
import CASE_CREATED_DATE_FIELD from '@salesforce/schema/Case.CreatedDate';
import CASE_CLOSED_DATE_FIELD from '@salesforce/schema/Case.ClosedDate';
import CASE_STATUS_FIELD from '@salesforce/schema/Case.Status';
import CASE_TYPE_FIELD from '@salesforce/schema/Case.Type';
import CASE_SUBJECT_FIELD from '@salesforce/schema/Case.Subject';
import CASE_ACCOUNT_NAME_FIELD from '@salesforce/schema/Case.Account.Name';
import CASE_CONTACT_NAME_FIELD from '@salesforce/schema/Case.Contact.Name';
import {
    createCaseCard,
    getCaseLayoutFields,
    selectRelatedCaseRecords
} from './caseRelatedCaseListLogic';

// Case本体と現在Caseカードの識別に必要な項目を指定
const CASE_FIELDS = [CASE_ID_FIELD, CASE_NUMBER_FIELD, CASE_CREATED_DATE_FIELD];
// 顧客、会社、カード補助項目は参照権限がない場合も全体を表示可能にする
const CASE_OPTIONAL_FIELDS = [
    CASE_CONTACT_ID_FIELD,
    CASE_ACCOUNT_ID_FIELD,
    CASE_SUBJECT_FIELD,
    CASE_STATUS_FIELD,
    CASE_TYPE_FIELD,
    CASE_CLOSED_DATE_FIELD,
    CASE_ACCOUNT_NAME_FIELD,
    CASE_CONTACT_NAME_FIELD
];
// 一覧の識別と並び順に必要なケース番号、作成日時を取得
const RELATED_CASE_FIELDS = ['Case.CaseNumber', 'Case.CreatedDate'];
// 詳細表示項目は参照可能な場合だけカードへ反映
const RELATED_CASE_OPTIONAL_FIELDS = [
    'Case.Subject',
    'Case.Status',
    'Case.Type',
    'Case.ClosedDate',
    'Case.AccountId',
    'Case.Account.Name',
    'Case.ContactId',
    'Case.Contact.Name'
];
// ContactとAccountで共通するケース関連リストを指定
const CASES_RELATED_LIST_ID = 'Cases';
// 表示中Caseと組み合わせる作成日の新しいケースを最大表示件数まで取得
const RELATED_CASE_PAGE_SIZE = 20;
// 問い合わせの表示順を作成日時の降順で統一
const RELATED_CASE_SORT = ['-Case.CreatedDate'];

/**
 * 関連ケース一覧
 */
export default class CaseRelatedCaseList extends NavigationMixin(
    LightningElement
) {
    // 最初に表示する顧客タブを見出しのエラーと同期
    activeTab = 'contact';

    /**
     * 関連先タブの切り替え
     */
    handleActiveTab(event) {
        // 選択された問い合わせ区分を表示に反映
        this.activeTab = event.target.value;
    }

    /**
     * 選択中のタブに対応するエラー
     */
    get activeTabError() {
        // 会社単位の一覧で発生した失敗を判定
        if (this.activeTab === 'account') {
            // 会社の問い合わせに限定した再取得の案内
            return this.accountCasesHaveError && '会社の問い合わせを読み込めませんでした。';
        }
        // 顧客の問い合わせに限定した再取得の案内
        return this.contactCasesHaveError && '顧客の問い合わせを読み込めませんでした。';
    }

    /**
     * 取引先責任者の関連ケースが空の場合の表示判定
     */
    get showContactEmpty() {
        // 顧客側の取得失敗時に通常表示を抑止
        return !this.contactCasesHaveError;
    }

    /**
     * 取引先の関連ケースが空の場合の表示判定
     */
    get showAccountEmpty() {
        // 会社側の取得失敗時に通常表示を抑止
        return !this.accountCasesHaveError;
    }

    /**
     * ケース取得エラーの要約
     */
    get caseErrorMessagePreview() {
        // 利用者向けのエラーを通知欄に収まる長さで返す
        return errorNoticePreview(this.caseErrorMessage);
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

    // レコードタイプを持たないCaseでは実行ユーザーの既定レイアウトを参照
    @wire(getObjectInfo, { objectApiName: CASE_OBJECT })
    caseObjectInfo;

    /**
     * レイアウト取得に使うレコードタイプID
     */
    get layoutRecordTypeId() {
        // ケースに指定がなければ既定のレコードタイプでレイアウトを取得
        return this.caseRecord?.recordTypeId ?? this.caseObjectInfo.data?.defaultRecordTypeId;
    }

    // 表示中のCase詳細と同じ参照レイアウトの項目ラベルを両タブで共有
    caseFields = {};
    // レイアウト取得と一覧取得の失敗を個別に保持
    layoutError;

    /**
     * ケースレイアウトの取得結果を反映
     */
    @wire(getLayout, {
        objectApiName: CASE_OBJECT,
        recordTypeId: '$layoutRecordTypeId',
        layoutType: 'Full',
        mode: 'View'
    })
    wiredCaseLayout({ data, error }) {
        // 配置された項目の表示ラベルを一覧へ反映
        this.caseFields = getCaseLayoutFields(data);
        // 最新の応答でレイアウトの失敗状態を更新
        this.layoutError = error;
    }

    /**
     * レイアウト取得失敗の判定
     */
    get hasLayoutError() {
        // タイプ未確定時はオブジェクト定義の失敗も通知
        return this.layoutError || (!this.layoutRecordTypeId && this.caseObjectInfo.error);
    }

    // 表示中CaseのUI APIレスポンスを保持
    caseRecord;
    // Case取得前だけ全体ローディングを表示
    caseHasLoaded = false;
    // Case取得失敗時の利用者向けメッセージを保持
    caseErrorMessage;
    // 顧客タブへ表示するケースカードを保持
    // 再生成用に顧客の未加工関連ケースを保持
    contactCaseRecords;
    // 再生成用に会社の未加工関連ケースを保持
    accountCaseRecords;
    // 顧客単位の問い合わせを取得するまで空で表示
    contactCases = [];
    // 会社タブへ表示するケースカードを保持
    accountCases = [];
    // 顧客側の初回取得完了状態を管理
    contactCasesHaveLoaded = false;
    // 会社側の初回取得完了状態を管理
    accountCasesHaveLoaded = false;
    // 顧客側の取得エラー表示を制御
    contactCasesHaveError = false;
    // 会社側の取得エラー表示を制御
    accountCasesHaveError = false;
    // 顧客側の最新カード変換を識別
    contactCasesRequestId = 0;
    // 会社側の最新カード変換を識別
    accountCasesRequestId = 0;

    // レコードページから表示中CaseのIDを受け取る
    _recordId;
    /**
     * 対象レコードIDの取得
     */
    @api
    get recordId() {
        // 親ページが指定したケースを照会先に使用
        return this._recordId;
    }

    /**
     * 対象レコードIDの設定
     */
    set recordId(value) {
        // 同じケースへの再設定では表示を維持
        if (value === this._recordId)
            // 同じレコードの取得状態を維持
            return;
        // 次のCase応答まで前のケースを表示しない
        this._recordId = value;
        // 新しいケースの応答を待って一覧を構成
        this.caseHasLoaded = false;
        // 旧ケースの診断を持ち越さない
        this.clientError = undefined;
        // 旧ケースを基に整形したカードを除き、同じ関連先の元データは再利用
        this.contactCasesRequestId++;
        // 進行中の会社別検索を無効化
        this.accountCasesRequestId++;
        // 切り替え元の顧客別一覧を破棄
        this.contactCases = [];
        // 切り替え元の会社別一覧を破棄
        this.accountCases = [];
        // 関連先が同じ場合も新しいケースのカード生成が終わるまで待つ
        if (this.contactCaseRecords)
            // 顧客別一覧の再取得を待つ
            this.contactCasesHaveLoaded = false;
        // 会社の問い合わせを取得する条件があるか確認
        if (this.accountCaseRecords)
            // 会社別一覧の再取得を待つ
            this.accountCasesHaveLoaded = false;
    }

    /**
     * 現在のケースの取得
     */
    @wire(getRecord, {
        recordId: '$recordId',
        fields: CASE_FIELDS,
        optionalFields: CASE_OPTIONAL_FIELDS
    })
    wiredCase({ data, error }) {
        // 操作中の例外を画面で通知
        try {
            // 取得成功時は関連先の変更を判定して表示状態を更新
            if (data) {
                // 15桁と18桁のIDを照合し、移動前のケースの応答を破棄
                if (!this.recordId || data.id?.slice(0, 15) !== this.recordId.slice(0, 15))
                    // 別レコードの応答による上書きを防止
                    return;
                // 他の処理の診断は残し、この取得処理の復旧時だけ解除
                if (this.clientError?.operation === 'wiredCase') {
                    this.clientError = undefined;
                }
                // 更新前のContactを保持して関連リストの切り替えを判定
                const previousContactId = this.contactId;
                // 更新前のAccountを保持して関連リストの切り替えを判定
                const previousAccountId = this.accountId;

                // 最新のCaseレスポンスを参照元として保存
                this.caseRecord = data;
                // Case取得完了後に全体ローディングを終了
                this.caseHasLoaded = true;
                // 再取得成功時は以前のエラー表示を解除
                this.caseErrorMessage = undefined;
                // 関連先が変わったタブだけ古い取得状態を破棄
                this.resetRelatedCasesWhenParentChanges(
                    previousContactId,
                    previousAccountId
                );
                // 関連先が同じでも現在ケースの表示値とバッジを更新
                this.updateContactCases();
                // 会社タブも現在ケースの変更を反映
                this.updateAccountCases();
            // 取得失敗時は関連一覧を残さずコンポーネント全体をエラー表示
            } else if (error) {
                // Salesforceから返った失敗の取得元を診断表示
                this.reportClientError(error, 'wiredCase', 'wire');
                // 取得失敗したCaseレスポンスを参照しないよう破棄
                this.caseRecord = undefined;
                // エラー状態を描画するためCase取得を完了扱いに変更
                this.caseHasLoaded = true;
                // 詳細エラーを露出せず利用者向けメッセージへ統一
                this.caseErrorMessage =
                    '関連する問い合わせを読み込めませんでした。時間をおいてもう一度お試しください。';
                // 親Caseを特定できないため両タブの関連一覧を初期化
                this.resetRelatedCases();
            }
        } catch (boundaryError) {
            // 処理名とエラー種別を記録
            this.reportClientError(boundaryError, 'wiredCase', 'wire');
        }
    }

    /**
     * 取引先責任者の関連ケース取得
     */
    @wire(getRelatedListRecords, {
        parentRecordId: '$contactId',
        relatedListId: CASES_RELATED_LIST_ID,
        fields: RELATED_CASE_FIELDS,
        optionalFields: RELATED_CASE_OPTIONAL_FIELDS,
        pageSize: RELATED_CASE_PAGE_SIZE,
        sortBy: RELATED_CASE_SORT
    })
    async wiredContactCases({ data, error }) {
        // 操作中の例外を画面で通知
        try {
            // 関連リスト取得成功時は再生成に使う元データを保持
            if (data) {
                // 他の処理の診断は残し、この取得処理の復旧時だけ解除
                if (this.clientError?.operation === 'wiredContactCases') {
                    this.clientError = undefined;
                }
                // 現在ケースの変更時にも使えるよう未加工レコードを保存
                this.contactCaseRecords = data.records;
                // 現在ケースと最新関連リストからカードを作成
                await this.updateContactCases();
            } else if (error) {
                // Salesforceから返った失敗の取得元を診断表示
                this.reportClientError(error, 'wiredContactCases', 'wire');
                // 対象変更前のカード変換結果は破棄
                this.contactCasesRequestId++;
                // 取得失敗した元データを再利用しない
                this.contactCaseRecords = undefined;
                // 古いカードを表示から除去
                this.contactCases = [];
                // エラーを表示できる取得済み状態にする
                this.contactCasesHaveLoaded = true;
                // この関連リストだけにエラーを表示
                this.contactCasesHaveError = true;
            }
        } catch (boundaryError) {
            // 処理名とエラー種別を記録
            this.reportClientError(boundaryError, 'wiredContactCases', 'wire');
        }
    }

    /**
     * 取引先責任者のケース一覧更新
     */
    async updateContactCases() {
        // 呼び出し元が待機しない非同期処理もこの画面で捕捉
        try {
            // 対象関連先の初回応答がまだなければ再生成しない
            if (!this.caseHasLoaded || !this.contactCaseRecords) {
                // 未取得または取得失敗の状態を維持
                return;
            }
            // 同じ関連先の再生成でも以前の変換結果を無効化
            const requestId = ++this.contactCasesRequestId;
            // 非同期変換の対象ケースを固定
            const recordId = this.recordId;
            // URL生成を含めたカード表示を作成
            const { cases, failedLink } = await this.createCaseCards(this.contactCaseRecords);
            // 後続の応答またはケース変更があれば古い結果を破棄
            if (requestId !== this.contactCasesRequestId || recordId !== this.recordId) {
                // 最新の表示状態を維持
                return;
            }
            // 現在ケースを反映したカードを表示
            // 最新の一覧に対応するリンクの診断だけを反映
            if (failedLink) {
                this.reportClientError(failedLink.reason, 'updateContactCases', 'navigation');
            } else if (this.clientError?.operation === 'updateContactCases') {
                this.clientError = undefined;
            }
            this.contactCases = cases;
            // 初回表示のローディングを終了
            this.contactCasesHaveLoaded = true;
            // 正常取得後のエラー表示を解除
            this.contactCasesHaveError = false;
        } catch (error) {
            // 未処理のPromise拒否を画面外へ伝播させない
            this.reportClientError(error, 'updateContactCases', 'async-operation');
        }
    }

    /**
     * 取引先の関連ケース取得
     */
    @wire(getRelatedListRecords, {
        parentRecordId: '$accountId',
        relatedListId: CASES_RELATED_LIST_ID,
        fields: RELATED_CASE_FIELDS,
        optionalFields: RELATED_CASE_OPTIONAL_FIELDS,
        pageSize: RELATED_CASE_PAGE_SIZE,
        sortBy: RELATED_CASE_SORT
    })
    async wiredAccountCases({ data, error }) {
        // 操作中の例外を画面で通知
        try {
            // 関連リスト取得成功時は再生成に使う元データを保持
            if (data) {
                // 他の処理の診断は残し、この取得処理の復旧時だけ解除
                if (this.clientError?.operation === 'wiredAccountCases') {
                    this.clientError = undefined;
                }
                // 現在ケースの変更時にも使えるよう未加工レコードを保存
                this.accountCaseRecords = data.records;
                // 現在ケースと最新関連リストからカードを作成
                await this.updateAccountCases();
            } else if (error) {
                // Salesforceから返った失敗の取得元を診断表示
                this.reportClientError(error, 'wiredAccountCases', 'wire');
                // 対象変更前のカード変換結果は破棄
                this.accountCasesRequestId++;
                // 取得失敗した元データを再利用しない
                this.accountCaseRecords = undefined;
                // 古いカードを表示から除去
                this.accountCases = [];
                // エラーを表示できる取得済み状態にする
                this.accountCasesHaveLoaded = true;
                // この関連リストだけにエラーを表示
                this.accountCasesHaveError = true;
            }
        } catch (boundaryError) {
            // 処理名とエラー種別を記録
            this.reportClientError(boundaryError, 'wiredAccountCases', 'wire');
        }
    }

    /**
     * 取引先のケース一覧更新
     */
    async updateAccountCases() {
        // 呼び出し元が待機しない非同期処理もこの画面で捕捉
        try {
            // 対象関連先の初回応答がまだなければ再生成しない
            if (!this.caseHasLoaded || !this.accountCaseRecords) {
                // 未取得または取得失敗の状態を維持
                return;
            }
            // 同じ関連先の再生成でも以前の変換結果を無効化
            const requestId = ++this.accountCasesRequestId;
            // 非同期変換の対象ケースを固定
            const recordId = this.recordId;
            // URL生成を含めたカード表示を作成
            const { cases, failedLink } = await this.createCaseCards(this.accountCaseRecords);
            // 後続の応答またはケース変更があれば古い結果を破棄
            if (requestId !== this.accountCasesRequestId || recordId !== this.recordId) {
                // 最新の表示状態を維持
                return;
            }
            // 現在ケースを反映したカードを表示
            // 最新の一覧に対応するリンクの診断だけを反映
            if (failedLink) {
                this.reportClientError(failedLink.reason, 'updateAccountCases', 'navigation');
            } else if (this.clientError?.operation === 'updateAccountCases') {
                this.clientError = undefined;
            }
            this.accountCases = cases;
            // 初回表示のローディングを終了
            this.accountCasesHaveLoaded = true;
            // 正常取得後のエラー表示を解除
            this.accountCasesHaveError = false;
        } catch (error) {
            // 未処理のPromise拒否を画面外へ伝播させない
            this.reportClientError(error, 'updateAccountCases', 'async-operation');
        }
    }

    /**
     * ケースの読み込み状態
     */
    get isLoadingCase() {
        // 取得完了状態をテンプレート用のローディング判定へ反転
        return !this.caseHasLoaded;
    }

    /**
     * 取引先責任者 ID
     */
    get contactId() {
        // 参照可能な場合だけCaseからContact IDを取得
        return this.getCaseValue(CASE_CONTACT_ID_FIELD);
    }

    /**
     * 取引先 ID
     */
    get accountId() {
        // 参照可能な場合だけCaseからAccount IDを取得
        return this.getCaseValue(CASE_ACCOUNT_ID_FIELD);
    }

    /**
     * 取引先責任者の関連ケース読み込み状態
     */
    get isLoadingContactCases() {
        // Contact未設定時はローディングせず空状態を表示
        return Boolean(this.contactId) && !this.contactCasesHaveLoaded;
    }

    /**
     * 取引先の関連ケース読み込み状態
     */
    get isLoadingAccountCases() {
        // Account未設定時はローディングせず空状態を表示
        return Boolean(this.accountId) && !this.accountCasesHaveLoaded;
    }

    /**
     * 取引先責任者の関連ケースの有無
     */
    get hasContactCases() {
        // 1件以上ある場合だけ一覧領域を表示
        return this.contactCases.length > 0;
    }

    /**
     * 取引先の関連ケースの有無
     */
    get hasAccountCases() {
        // 1件以上ある場合だけ一覧領域を表示
        return this.accountCases.length > 0;
    }

    /**
     * 取引先責任者の関連ケースがない場合の案内
     */
    get contactEmptyMessage() {
        // Contact設定済みの場合は参照可能な問い合わせ0件として案内
        return this.contactId
            ? 'この顧客の問い合わせはありません。'
            : 'このケースには取引先責任者が設定されていません。';
    }

    /**
     * 取引先の関連ケースがない場合の案内
     */
    get accountEmptyMessage() {
        // Account設定済みの場合は参照可能な問い合わせ0件として案内
        return this.accountId
            ? 'この会社の問い合わせはありません。'
            : 'このケースには取引先が設定されていません。';
    }

    /**
     * ケース項目値の取得
     */
    getCaseValue(field) {
        // Caseレスポンスが存在する場合だけ指定項目を参照
        return this.caseRecord ? getFieldValue(this.caseRecord, field) : undefined;
    }

    /**
     * ケースカードの作成
     */
    async createCaseCards(records = []) {
        // 表示中Caseを含め、作成日時の降順で表示件数を制限
        const relatedCases = selectRelatedCaseRecords(
            records,
            this.caseRecord
        );

        // 全ケースのURL生成完了後に同じ表示順でカード一覧を返却
        let failedLink;
        const cases = await Promise.all(
            // 各UI APIレコードを表示専用の値へ正規化
            relatedCases.map(async (record) => {
                // 現在Caseは同じ画面への不要なリンクを表示しない
                // ケース取得時と同じく15桁と18桁の表記差を吸収
                const isCurrentCase = record.id.slice(0, 15) === this.recordId.slice(0, 15);
                // 取引先リンク生成に使うAccount IDを取得
                const accountId = getFieldValue(
                    record,
                    CASE_ACCOUNT_ID_FIELD
                );
                // 取引先責任者リンク生成に使うContact IDを取得
                const contactId = getFieldValue(
                    record,
                    CASE_CONTACT_ID_FIELD
                );
                // Case、Account、ContactのURLを並行生成
                const links = await Promise.allSettled([
                    isCurrentCase
                        ? Promise.resolve(undefined)
                        : this.generateRecordUrl(record.id, 'Case'),
                    this.generateRecordUrl(accountId, 'Account'),
                    this.generateRecordUrl(contactId, 'Contact')
                ]);

                // リンク単位の失敗で他の項目を失わず、診断は要求の有効性を確認後に表示
                failedLink ??= links.find((link) => link.status === 'rejected');
                const [url, accountUrl, contactUrl] = links.map((link) => link.value);
                // UI API の項目値とレコード URL からケースカードを作成
                return createCaseCard({
                    // 繰り返し描画へ使うCase IDを渡す
                    id: record.id,
                    // UI APIから参照可能なケース番号を渡す
                    caseNumber: getFieldValue(record, CASE_NUMBER_FIELD),
                    // UI APIから参照可能な件名を渡す
                    subject: getFieldValue(record, CASE_SUBJECT_FIELD),
                    // UI APIから参照可能な状況を渡す
                    status: getFieldValue(record, CASE_STATUS_FIELD),
                    // UI APIから参照可能な種別を渡す
                    caseType: getFieldValue(record, CASE_TYPE_FIELD),
                    // UI APIから取得したクローズ日時を渡す
                    closedDate: getFieldValue(record, CASE_CLOSED_DATE_FIELD),
                    // UI APIから取得した作成日時を渡す
                    createdDate: getFieldValue(
                        record,
                        CASE_CREATED_DATE_FIELD
                    ),
                    // UI APIから参照可能な取引先名を渡す
                    accountName: getFieldValue(
                        record,
                        CASE_ACCOUNT_NAME_FIELD
                    ),
                    // UI APIから参照可能な取引先責任者名を渡す
                    contactName: getFieldValue(
                        record,
                        CASE_CONTACT_NAME_FIELD
                    ),
                    // 現在Caseの識別表示へ使う状態を渡す
                    isCurrentCase,
                    // 現在Case以外だけ生成したCase URLを渡す
                    url,
                    // 取引先レコードURLを渡す
                    accountUrl,
                    // 取引先責任者レコードURLを渡す
                    contactUrl
                });
            })
        );
        return { cases, failedLink };
    }

    /**
     * レコード URL の生成
     */
    async generateRecordUrl(recordId, objectApiName) {
        // 参照先がない場合はリンクを生成しない
        if (!recordId) {
            // 遷移先がなければリンクなしで非同期処理を完了
            return undefined;
        }

        // URL生成に失敗しても項目情報はリンクなしで表示を継続
        return this[NavigationMixin.GenerateUrl]({
            // Salesforceレコードページへの遷移種別を指定
            type: 'standard__recordPage',
            // 対象Caseと表示アクションを遷移属性へ設定
            attributes: {
                // 参照先レコードIDを遷移先へ指定
                recordId,
                // ID解決に使うオブジェクトAPI名を指定
                objectApiName,
                // 対象レコードの参照画面を開く
                actionName: 'view'
            }
        });
    }

    /**
     * 参照先変更時の関連ケースの初期化
     */
    resetRelatedCasesWhenParentChanges(
        previousContactId,
        previousAccountId
    ) {
        // レコードページ内の画面遷移で古い関連ケースを残さないよう取得状態を初期化
        if (previousContactId !== this.contactId) {
            // 変更された関連先の診断だけを破棄
            if (['wiredContactCases', 'updateContactCases'].includes(this.clientError?.operation)) {
                this.clientError = undefined;
            }
            // 前の顧客向けに進行中のカード変換を無効化
            this.contactCasesRequestId++;
            // 変更前の関連先レコードを再生成へ使わない
            this.contactCaseRecords = undefined;
            // 以前のContactに紐づくカードを即時に破棄
            this.contactCases = [];
            // Contact未設定ならwire待ちをせず取得完了扱いに変更
            this.contactCasesHaveLoaded = !this.contactId;
            // 新しいContactの取得開始時に以前のエラーを解除
            this.contactCasesHaveError = false;
        }

        // Accountが変わった場合だけ会社タブの状態を更新
        if (previousAccountId !== this.accountId) {
            // 変更された関連先の診断だけを破棄
            if (['wiredAccountCases', 'updateAccountCases'].includes(this.clientError?.operation)) {
                this.clientError = undefined;
            }
            // 前の会社向けに進行中のカード変換を無効化
            this.accountCasesRequestId++;
            // 変更前の関連先レコードを再生成へ使わない
            this.accountCaseRecords = undefined;
            // 以前のAccountに紐づくカードを即時に破棄
            this.accountCases = [];
            // Account未設定ならwire待ちをせず取得完了扱いに変更
            this.accountCasesHaveLoaded = !this.accountId;
            // 新しいAccountの取得開始時に以前のエラーを解除
            this.accountCasesHaveError = false;
        }
    }

    /**
     * 関連ケースの初期化
     */
    resetRelatedCases() {
        // 親ケース取得失敗後に古い関連レコードを使わない
        this.contactCaseRecords = undefined;
        // 会社側も未加工レコードを破棄
        this.accountCaseRecords = undefined;
        // 親ケースの失敗後に古い顧客カードを復元しない
        this.contactCasesRequestId++;
        // 親ケースの失敗後に古い会社カードを復元しない
        this.accountCasesRequestId++;
        // 顧客側のカードをすべて破棄
        this.contactCases = [];
        // 会社側のカードをすべて破棄
        this.accountCases = [];
        // 顧客側をwire待ちにせずエラーのない空状態へ移行
        this.contactCasesHaveLoaded = true;
        // 会社側をwire待ちにせずエラーのない空状態へ移行
        this.accountCasesHaveLoaded = true;
        // 親Caseエラーを優先するため顧客側の個別エラーを解除
        this.contactCasesHaveError = false;
        // 親Caseエラーを優先するため会社側の個別エラーを解除
        this.accountCasesHaveError = false;
    }

    /** 画面内の処理中表示 */
    get showSpinner() {
        // 同時に動いている処理がすべて終了したら非表示にする。
        return this.isLoadingCase || this.isLoadingContactCases || this.isLoadingAccountCases;
    }
}