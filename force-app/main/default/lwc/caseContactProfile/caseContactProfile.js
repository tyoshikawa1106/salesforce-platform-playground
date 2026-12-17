import { errorNoticePreview } from 'c/salesforceApiUtils';
import { shouldUpdateDiagnostic } from 'c/lwcDiagnosticUtils';
import { clientErrorDetails } from './caseContactProfileLogic';
import { LightningElement, api, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { getFieldValue, getRecord } from 'lightning/uiRecordApi';
import { getRelatedListCount } from 'lightning/uiRelatedListApi';
import CASE_ACCOUNT_ID_FIELD from '@salesforce/schema/Case.AccountId';
import CASE_ACCOUNT_NAME_FIELD from '@salesforce/schema/Case.Account.Name';
import CASE_ACCOUNT_WEBSITE_FIELD from '@salesforce/schema/Case.Account.Website';
import CASE_CONTACT_ID_FIELD from '@salesforce/schema/Case.ContactId';
import CASE_CONTACT_ACCOUNT_ID_FIELD from '@salesforce/schema/Case.Contact.AccountId';
import CASE_CONTACT_NAME_FIELD from '@salesforce/schema/Case.Contact.Name';
import CASE_CONTACT_EMAIL_FIELD from '@salesforce/schema/Case.Contact.Email';
import CASE_CONTACT_PHONE_FIELD from '@salesforce/schema/Case.Contact.Phone';
import CASE_CONTACT_MOBILE_PHONE_FIELD from '@salesforce/schema/Case.Contact.MobilePhone';
import CASE_CONTACT_FAX_FIELD from '@salesforce/schema/Case.Contact.Fax';
import CASE_CONTACT_DEPARTMENT_FIELD from '@salesforce/schema/Case.Contact.Department';
import CASE_CONTACT_TITLE_FIELD from '@salesforce/schema/Case.Contact.Title';
import CASE_CONTACT_ACCOUNT_NAME_FIELD from '@salesforce/schema/Case.Contact.Account.Name';
import CASE_CONTACT_ACCOUNT_WEBSITE_FIELD from '@salesforce/schema/Case.Contact.Account.Website';
import CASE_SUPPLIED_NAME_FIELD from '@salesforce/schema/Case.SuppliedName';
import CASE_SUPPLIED_EMAIL_FIELD from '@salesforce/schema/Case.SuppliedEmail';
import CASE_SUPPLIED_PHONE_FIELD from '@salesforce/schema/Case.SuppliedPhone';
import CASE_SUPPLIED_COMPANY_FIELD from '@salesforce/schema/Case.SuppliedCompany';
import {
    createProfile,
    formatCaseCount
} from './caseContactProfileLogic';

// Case取得に必須なContact参照だけを指定
const REQUIRED_FIELDS = [CASE_CONTACT_ID_FIELD];
// 権限に応じて取得するプロフィール表示項目を指定
const OPTIONAL_FIELDS = [
    CASE_ACCOUNT_ID_FIELD,
    CASE_ACCOUNT_NAME_FIELD,
    CASE_ACCOUNT_WEBSITE_FIELD,
    CASE_CONTACT_ACCOUNT_ID_FIELD,
    CASE_CONTACT_NAME_FIELD,
    CASE_CONTACT_EMAIL_FIELD,
    CASE_CONTACT_PHONE_FIELD,
    CASE_CONTACT_MOBILE_PHONE_FIELD,
    CASE_CONTACT_FAX_FIELD,
    CASE_CONTACT_DEPARTMENT_FIELD,
    CASE_CONTACT_TITLE_FIELD,
    CASE_CONTACT_ACCOUNT_NAME_FIELD,
    CASE_CONTACT_ACCOUNT_WEBSITE_FIELD,
    CASE_SUPPLIED_NAME_FIELD,
    CASE_SUPPLIED_EMAIL_FIELD,
    CASE_SUPPLIED_PHONE_FIELD,
    CASE_SUPPLIED_COMPANY_FIELD
];
// ContactレコードURL生成時のオブジェクトAPI名
const CONTACT_OBJECT_API_NAME = 'Contact';
// AccountレコードURL生成時のオブジェクトAPI名
const ACCOUNT_OBJECT_API_NAME = 'Account';
// ContactとAccountの問い合わせ件数に使う関連リストID
const CASES_RELATED_LIST_ID = 'Cases';
// UI APIが正確な件数として返す取得上限
const RELATED_LIST_MAX_COUNT = 1999;

/**
 * ケースの取引先責任者プロフィール
 */
export default class CaseContactProfile extends NavigationMixin(
    LightningElement
) {
    /**
     * プロフィール取得エラーの要約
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
        this.clientError = details;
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
    /**
     * 対象レコードIDの取得
     */
    @api
    get recordId() {
        // 親ページで選択されたケースを取得先に指定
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
        // 切り替え先のプロフィール取得を待つ
        this.hasLoaded = false;
        // 前のケースの診断を破棄
        this.clientError = undefined;
    }

    // UI API項目から生成したプロフィール表示状態を保持
    profile = createProfile();
    // Case取得失敗時の利用者向けメッセージを保持
    errorMessage;
    // Caseの初回レスポンス受信状態を保持
    hasLoaded = false;
    // Contact詳細ページへの遷移URLを保持
    contactRecordUrl;
    // Account詳細ページへの遷移URLを保持
    accountRecordUrl;
    // Contactに関連する問い合わせ件数を保持
    contactCaseCount;
    // Contactの問い合わせ件数が取得上限を超えた状態を保持
    contactCaseCountHasMore = false;
    // Accountに関連する問い合わせ件数を保持
    accountCaseCount;
    // Accountの問い合わせ件数が取得上限を超えた状態を保持
    accountCaseCountHasMore = false;

    /**
     * ケース情報の取得
     */
    @wire(getRecord, {
        recordId: '$recordId',
        fields: REQUIRED_FIELDS,
        optionalFields: OPTIONAL_FIELDS
    })
    wiredCase({ data, error }) {
        // 操作中の例外を画面で通知
        try {
            // 取得成功時は関連先の変更を判定して表示を更新
            if (data) {
                // 15桁と18桁のIDを照合し、移動前のケースの応答を破棄
                if (!this.recordId || data.id?.slice(0, 15) !== this.recordId.slice(0, 15))
                    // 別レコードの応答による上書きを防止
                    return;
                // 更新前のContact IDを件数リセット判定用に保持
                const previousContactId = this.contactId;
                // 更新前のAccount IDを件数リセット判定用に保持
                const previousAccountId = this.accountId;

                // 初回ローディングを終了
                this.hasLoaded = true;
                // 最新CaseのUI API項目をプロフィール表示状態へ変換
                this.profile = this.createProfileFromRecord(data);
                // 再取得成功時は以前のエラー表示を解除
                this.errorMessage = undefined;
                // 親レコードが変わった件数とリンクを未取得状態へ戻す
                this.resetRelatedStateWhenParentChanges(
                    previousContactId,
                    previousAccountId
                );
                // 最新のContactとAccountに対応するURLを非同期生成
                this.updateRecordUrls();
            // 取得失敗時はプロフィール全体をエラー状態へ移行
            } else if (error) {
                // Salesforceから返った失敗の取得元を診断表示
                this.reportClientError(error, 'wiredCase', 'wire');
                // エラー表示へ切り替えるため初回取得を完了扱いにする
                this.hasLoaded = true;
                // 以前取得したプロフィール値を空状態へ戻す
                this.profile = createProfile();
                // 古いContactへのリンクを破棄
                this.contactRecordUrl = undefined;
                // 古いAccountへのリンクを破棄
                this.accountRecordUrl = undefined;
                // 親を特定できないため両方の件数状態を初期化
                this.resetCaseCounts();
                // 詳細を露出しない利用者向け文言へ統一
                this.errorMessage =
                    '取引先責任者のプロフィールを読み込めませんでした。時間をおいてもう一度お試しください。';
            }
        } catch (boundaryError) {
            // 処理名とエラー種別を記録
            this.reportClientError(boundaryError, 'wiredCase', 'wire');
        }
    }

    /**
     * 取引先責任者のケース件数取得
     */
    @wire(getRelatedListCount, {
        parentRecordId: '$contactId',
        relatedListId: CASES_RELATED_LIST_ID,
        maxCount: RELATED_LIST_MAX_COUNT
    })
    wiredContactCaseCount({ data, error }) {
        // 操作中の例外を画面で通知
        try {
            // 取得成功時は件数と上限超過状態を反映
            if (data) {
                // Contactタブに表示する正確な件数を保存
                this.contactCaseCount = data.count;
                // 上限より多い場合のプラス表示を制御
                this.contactCaseCountHasMore = data.hasMore === true;
            // 取得失敗時はプロフィールを残し件数だけ未取得へ戻す
            } else if (error) {
                // Salesforceから返った失敗の取得元を診断表示
                this.reportClientError(error, 'wiredContactCaseCount', 'wire');
                // Contact件数の表示状態を共通処理で初期化
                this.resetContactCaseCount();
            }
        } catch (boundaryError) {
            // 処理名とエラー種別を記録
            this.reportClientError(boundaryError, 'wiredContactCaseCount', 'wire');
        }
    }

    /**
     * 取引先のケース件数取得
     */
    @wire(getRelatedListCount, {
        parentRecordId: '$accountId',
        relatedListId: CASES_RELATED_LIST_ID,
        maxCount: RELATED_LIST_MAX_COUNT
    })
    wiredAccountCaseCount({ data, error }) {
        // 操作中の例外を画面で通知
        try {
            // 取得成功時は件数と上限超過状態を反映
            if (data) {
                // Accountタブに表示する正確な件数を保存
                this.accountCaseCount = data.count;
                // 上限より多い場合のプラス表示を制御
                this.accountCaseCountHasMore = data.hasMore === true;
            // 取得失敗時はプロフィールを残し件数だけ未取得へ戻す
            } else if (error) {
                // Salesforceから返った失敗の取得元を診断表示
                this.reportClientError(error, 'wiredAccountCaseCount', 'wire');
                // Account件数の表示状態を共通処理で初期化
                this.resetAccountCaseCount();
            }
        } catch (boundaryError) {
            // 処理名とエラー種別を記録
            this.reportClientError(boundaryError, 'wiredAccountCaseCount', 'wire');
        }
    }

    /**
     * プロフィールの読み込み状態
     */
    get isLoading() {
        // 取得完了状態をテンプレート用の判定へ反転
        return !this.hasLoaded;
    }

    /**
     * 取引先責任者 ID
     */
    get contactId() {
        // Logicが解決したContact IDをwireとURL生成へ使用
        return this.profile.contactId;
    }

    /**
     * ケースの取引先 ID
     */
    get caseAccountId() {
        // Logicが保持するCase直接設定のAccount IDを返却
        return this.profile.caseAccountId;
    }

    /**
     * 取引先責任者の所属先 ID
     */
    get contactAccountId() {
        // Logicが保持するContact所属先のAccount IDを返却
        return this.profile.contactAccountId;
    }

    /**
     * 表示対象の取引先 ID
     */
    get accountId() {
        // Logicが優先順位に従って解決したAccount IDを返却
        return this.profile.accountId;
    }

    /**
     * 問い合わせ元の氏名
     */
    get contactName() {
        // LogicがContactまたはWeb入力から解決した顧客名を返却
        return this.profile.contactName;
    }

    /**
     * メールアドレス
     */
    get contactEmail() {
        // LogicがContactまたはWeb入力から解決したメールを返却
        return this.profile.contactEmail;
    }

    /**
     * メールアドレスの表示値
     */
    get contactEmailText() {
        // Logicが空欄なしに整形したメール表示値を返却
        return this.profile.contactEmailText;
    }

    /**
     * 電話番号
     */
    get contactPhone() {
        // LogicがContactまたはWeb入力から解決した電話番号を返却
        return this.profile.contactPhone;
    }

    /**
     * 電話番号の表示値
     */
    get contactPhoneText() {
        // Logicが空欄なしに整形した電話表示値を返却
        return this.profile.contactPhoneText;
    }

    /**
     * 携帯電話番号
     */
    get contactMobilePhone() {
        // LogicがContact設定時だけ採用した携帯電話番号を返却
        return this.profile.contactMobilePhone;
    }

    /**
     * 携帯電話番号の表示値
     */
    get contactMobilePhoneText() {
        // Logicが空欄なしに整形した携帯電話表示値を返却
        return this.profile.contactMobilePhoneText;
    }

    /**
     * FAX 番号
     */
    get contactFax() {
        // LogicがContact設定時だけ採用したFAX番号を返却
        return this.profile.contactFax;
    }

    /**
     * FAX 番号の表示値
     */
    get contactFaxText() {
        // Logicが空欄なしに整形したFAX表示値を返却
        return this.profile.contactFaxText;
    }

    /**
     * 会社名
     */
    get companyName() {
        // Logicが会社優先順位に従って解決した表示名を返却
        return this.profile.companyName;
    }

    /**
     * Web サイト URL
     */
    get website() {
        // Logicが会社優先順位に従って解決したWebサイトを返却
        return this.profile.website;
    }

    /**
     * Web サイトの表示値
     */
    get websiteText() {
        // Logicが空欄なしに整形したWebサイト表示値を返却
        return this.profile.websiteText;
    }

    /**
     * 部署
     */
    get department() {
        // LogicがContact設定有無を反映した部署表示値を返却
        return this.profile.department;
    }

    /**
     * 役職
     */
    get title() {
        // LogicがContact設定有無を反映した役職表示値を返却
        return this.profile.title;
    }

    /**
     * 取引先責任者のケース件数の取得状態
     */
    get hasContactCaseCount() {
        // 0件を有効値として扱える整数判定を使用
        return Number.isInteger(this.contactCaseCount);
    }

    /**
     * 取引先責任者のケース件数表示
     */
    get contactCaseCountText() {
        // Contact件数の表示値生成をLogicへ委譲
        return formatCaseCount(this.contactCaseCount);
    }

    /**
     * 取引先のケース件数の取得状態
     */
    get hasAccountCaseCount() {
        // 0件を有効値として扱える整数判定を使用
        return Number.isInteger(this.accountCaseCount);
    }

    /**
     * 取引先のケース件数表示
     */
    get accountCaseCountText() {
        // Account件数の表示値生成をLogicへ委譲
        return formatCaseCount(this.accountCaseCount);
    }

    /**
     * レコードからのプロフィール作成
     */
    createProfileFromRecord(record) {
        // Schema参照を実値へ変換してLogicへまとめて渡す
        return createProfile({
            // Contact設定有無と関連リスト取得に使うIDを取得
            contactId: getFieldValue(record, CASE_CONTACT_ID_FIELD),
            // Caseへ直接設定されたAccount IDを取得
            caseAccountId: getFieldValue(record, CASE_ACCOUNT_ID_FIELD),
            // Contact所属先のAccount IDを取得
            contactAccountId: getFieldValue(
                record,
                CASE_CONTACT_ACCOUNT_ID_FIELD
            ),
            // Contactの氏名を取得
            contactName: getFieldValue(record, CASE_CONTACT_NAME_FIELD),
            // Web入力の氏名を取得
            suppliedName: getFieldValue(record, CASE_SUPPLIED_NAME_FIELD),
            // Contactのメールアドレスを取得
            contactEmail: getFieldValue(record, CASE_CONTACT_EMAIL_FIELD),
            // Web入力のメールアドレスを取得
            suppliedEmail: getFieldValue(record, CASE_SUPPLIED_EMAIL_FIELD),
            // Contactの電話番号を取得
            contactPhone: getFieldValue(record, CASE_CONTACT_PHONE_FIELD),
            // Web入力の電話番号を取得
            suppliedPhone: getFieldValue(record, CASE_SUPPLIED_PHONE_FIELD),
            // Contactの携帯電話番号を取得
            contactMobilePhone: getFieldValue(
                record,
                CASE_CONTACT_MOBILE_PHONE_FIELD
            ),
            // ContactのFAX番号を取得
            contactFax: getFieldValue(record, CASE_CONTACT_FAX_FIELD),
            // Case経由のAccount名を取得
            caseAccountName: getFieldValue(record, CASE_ACCOUNT_NAME_FIELD),
            // Contact経由のAccount名を取得
            contactAccountName: getFieldValue(
                record,
                CASE_CONTACT_ACCOUNT_NAME_FIELD
            ),
            // Web入力の会社名を取得
            suppliedCompany: getFieldValue(
                record,
                CASE_SUPPLIED_COMPANY_FIELD
            ),
            // Case経由のAccount Webサイトを取得
            caseAccountWebsite: getFieldValue(
                record,
                CASE_ACCOUNT_WEBSITE_FIELD
            ),
            // Contact経由のAccount Webサイトを取得
            contactAccountWebsite: getFieldValue(
                record,
                CASE_CONTACT_ACCOUNT_WEBSITE_FIELD
            ),
            // Contactの部署を取得
            contactDepartment: getFieldValue(
                record,
                CASE_CONTACT_DEPARTMENT_FIELD
            ),
            // Contactの役職を取得
            contactTitle: getFieldValue(record, CASE_CONTACT_TITLE_FIELD)
        });
    }

    /**
     * 参照先変更時の関連情報の初期化
     */
    resetRelatedStateWhenParentChanges(
        previousContactId,
        previousAccountId
    ) {
        // Contactが変わった場合は以前の問い合わせ件数を破棄
        if (previousContactId !== this.contactId) {
            // URL生成中に旧顧客へ遷移しないよう解除
            this.contactRecordUrl = undefined;
            // Contact件数を新しいwire応答待ちへ戻す
            this.resetContactCaseCount();
        }
        // Accountが変わった場合は以前の問い合わせ件数を破棄
        if (previousAccountId !== this.accountId) {
            // URL生成中に旧会社へ遷移しないよう解除
            this.accountRecordUrl = undefined;
            // Account件数を新しいwire応答待ちへ戻す
            this.resetAccountCaseCount();
        }
    }

    /**
     * 関連ケース件数の初期化
     */
    resetCaseCounts() {
        // Contact側の件数と上限状態を初期化
        this.resetContactCaseCount();
        // Account側の件数と上限状態を初期化
        this.resetAccountCaseCount();
    }

    /**
     * 取引先責任者のケース件数の初期化
     */
    resetContactCaseCount() {
        // 未取得状態として件数を破棄
        this.contactCaseCount = undefined;
        // 上限超過表示を解除
        this.contactCaseCountHasMore = false;
    }

    /**
     * 取引先のケース件数の初期化
     */
    resetAccountCaseCount() {
        // 未取得状態として件数を破棄
        this.accountCaseCount = undefined;
        // 上限超過表示を解除
        this.accountCaseCountHasMore = false;
    }

    /**
     * レコードリンクの更新
     */
    async updateRecordUrls() {
        // 呼び出し元が待機しない非同期処理もこの画面で捕捉
        try {
            // 非同期処理開始時点のContact IDを保持
            const contactId = this.contactId;
            // 非同期処理開始時点のAccount IDを保持
            const accountId = this.accountId;
            // 両方のURLを並行して生成
            const [contactRecordUrl, accountRecordUrl] = await Promise.all([
                this.generateRecordUrl(contactId, CONTACT_OBJECT_API_NAME),
                this.generateRecordUrl(accountId, ACCOUNT_OBJECT_API_NAME)
            ]);

            // URL生成中に親レコードが変わっていない場合だけ反映
            if (contactId === this.contactId && accountId === this.accountId) {
                // 最新Contactの詳細ページURLを保存
                this.contactRecordUrl = contactRecordUrl;
                // 最新Accountの詳細ページURLを保存
                this.accountRecordUrl = accountRecordUrl;
            }
        } catch (error) {
            // 未処理のPromise拒否を画面外へ伝播させない
            this.reportClientError(error, 'updateRecordUrls', 'async-operation');
        }
    }

    /**
     * レコード URL の生成
     */
    generateRecordUrl(recordId, objectApiName) {
        // 対象IDがない場合はリンクなしとして即時解決
        if (!recordId) {
            // 呼び出し側の並行処理へundefinedをPromiseで返却
            return Promise.resolve(undefined);
        }
        // NavigationMixinへ標準レコードページ遷移を要求
        return this[NavigationMixin.GenerateUrl]({
            // Salesforceレコードページへの遷移種別を指定
            type: 'standard__recordPage',
            // 対象レコードと表示アクションを設定
            attributes: {
                // 呼び出し元が解決したレコードIDを指定
                recordId,
                // ID解決に使うオブジェクトAPI名を指定
                objectApiName,
                // 対象レコードの参照画面を開く
                actionName: 'view'
            }
        // URL生成失敗時もプロフィール表示を継続
        }).catch((error) => {
            // URLを作れない場合はリンクを表示せず、失敗箇所を通知
            // 表示対象が変わった後の古いURL生成失敗は表示しない
            if (recordId === this.contactId || recordId === this.accountId) {
                // レコードへのリンク生成失敗を記録
                this.reportClientError(error, 'generateRecordUrl', 'navigation');
            }
            // 遷移先が確定できない場合はリンクを省略
            return undefined;
        });
    }
}