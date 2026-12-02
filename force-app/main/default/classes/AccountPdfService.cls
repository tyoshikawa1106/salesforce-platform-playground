/**
 * 取引先 PDF の入力検証と表示値
 */
public with sharing class AccountPdfService {
    // 取引先 ID が無効な場合のメッセージ
    private static final String INVALID_ACCOUNT_MESSAGE =
        '取引先を確認できませんでした。取引先レコードからもう一度お試しください。';
    // 未登録と参照権限不足に共通のメッセージ
    private static final String UNAVAILABLE_ACCOUNT_MESSAGE =
        '取引先情報を表示できませんでした。参照権限を確認してください。';
    // PDF の空項目表示
    private static final String EMPTY_VALUE = '―';

    /**
     * URL に指定された取引先 ID の検証
     *
     * @param accountIdParameter PDF ページの URL パラメーターで受け取った取引先 ID の文字列
     * @return 有効な場合は取引先 ID、空欄・形式不正・他オブジェクトの ID の場合はエラーメッセージ
     */
    public AccountIdValidationResult validateAccountId(String accountIdParameter) {
        if (String.isBlank(accountIdParameter)) {
            return new AccountIdValidationResult(false, null, INVALID_ACCOUNT_MESSAGE);
        }

        try {
            Id accountId = Id.valueOf(accountIdParameter.trim());
            if (accountId.getSObjectType() != Account.SObjectType) {
                return new AccountIdValidationResult(false, null, INVALID_ACCOUNT_MESSAGE);
            }
            return new AccountIdValidationResult(true, accountId, '');
        } catch (StringException e) {
            return new AccountIdValidationResult(false, null, INVALID_ACCOUNT_MESSAGE);
        }
    }

    /**
     * 取引先の PDF 表示データ
     *
     * @param accounts PDF に表示する取引先の検索結果（先頭の 1 件を使用）
     * @return 取引先の PDF 表示項目。検索結果が null または空なら表示用のエラーメッセージ
     */
    public ViewModelResult createViewModel(List<Account> accounts) {
        // 取得結果が空なら、未登録と権限不足に共通のメッセージを返す
        if (accounts == null || accounts.isEmpty()) {
            return new ViewModelResult(false, null, UNAVAILABLE_ACCOUNT_MESSAGE);
        }

        // 検索結果の先頭の取引先を PDF に使用
        Account accountRecord = accounts[0];
        // 取引先の PDF 表示項目を初期化
        AccountPdfViewModel viewModel = new AccountPdfViewModel();
        // 取引先名が未入力なら「―」を表示
        viewModel.accountName = normalizeValue(accountRecord.Name);
        // 取引先番号が未入力なら「―」を表示
        viewModel.accountNumber = normalizeValue(accountRecord.AccountNumber);
        // 種別が未入力なら「―」を表示
        viewModel.accountType = normalizeValue(accountRecord.Type);
        // 業種が未入力なら「―」を表示
        viewModel.industry = normalizeValue(accountRecord.Industry);
        // 電話が未入力なら「―」を表示
        viewModel.phone = normalizeValue(accountRecord.Phone);
        // Web サイトが未入力なら「―」を表示
        viewModel.website = normalizeValue(accountRecord.Website);
        // 請求先の郵便番号・所在地・国を改行で区切る
        viewModel.billingAddress = formatAddress(
            new List<String>{
                accountRecord.BillingPostalCode,
                joinAddressParts(accountRecord.BillingState, accountRecord.BillingCity),
                accountRecord.BillingStreet,
                accountRecord.BillingCountry
            }
        );
        // 納入先の郵便番号・所在地・国を改行で区切る
        viewModel.shippingAddress = formatAddress(
            new List<String>{
                accountRecord.ShippingPostalCode,
                joinAddressParts(accountRecord.ShippingState, accountRecord.ShippingCity),
                accountRecord.ShippingStreet,
                accountRecord.ShippingCountry
            }
        );
        // 説明が未入力なら「―」を表示
        viewModel.description = normalizeValue(accountRecord.Description);
        // 取引先の表示項目を成功結果として返す
        return new ViewModelResult(true, viewModel, '');
    }

    /**
     * 住所の表示形式への変換
     * @param addressParts 住所を構成する項目値
     * @return 住所の表示形式への変換
     */
    private String formatAddress(List<String> addressParts) {
        List<String> addressLines = new List<String>();
        for (String addressPart : addressParts) {
            addAddressLine(addressLines, addressPart);
        }
        return addressLines.isEmpty() ? EMPTY_VALUE : String.join(addressLines, '\n');
    }

    /**
     * 空値を除いた住所要素の結合
     * @param firstPart 先頭の住所要素
     * @param secondPart 後続の住所要素
     * @return 空値を除いた住所要素の結合
     */
    private String joinAddressParts(String firstPart, String secondPart) {
        String normalizedFirstPart = String.isBlank(firstPart) ? '' : firstPart.trim();
        String normalizedSecondPart = String.isBlank(secondPart) ? '' : secondPart.trim();
        return normalizedFirstPart + normalizedSecondPart;
    }

    /**
     * 空値を除いた住所行の追加
     * @param addressLines 住所の表示行
     * @param value 判定または変換する値
     */
    private void addAddressLine(List<String> addressLines, String value) {
        if (!String.isBlank(value)) {
            addressLines.add(value.trim());
        }
    }

    /**
     * 空白を考慮した表示値の整形
     * @param value 判定または変換する値
     * @return 空白を考慮した表示値の整形
     */
    private String normalizeValue(String value) {
        return String.isBlank(value) ? EMPTY_VALUE : value;
    }

    /**
     * 取引先 ID の検証結果
     */
    public class AccountIdValidationResult {
        public Boolean isValid;
        public Id accountId;
        public String errorMessage;

        /**
         * 取引先IDの検証結果
         * @param isValid 検証を通過したか
         * @param accountId 対象の取引先ID
         * @param errorMessage 検証で得られたエラーメッセージ
         */
        private AccountIdValidationResult(Boolean isValid, Id accountId, String errorMessage) {
            this.isValid = isValid == true;
            this.accountId = accountId;
            this.errorMessage = errorMessage ?? '';
        }
    }

    /**
     * PDF 表示モデルの作成結果
     */
    public class ViewModelResult {
        public Boolean isValid;
        public AccountPdfViewModel viewModel;
        public String errorMessage;

        /**
         * PDF表示データの生成結果
         * @param isValid 検証を通過したか
         * @param viewModel PDFに表示するデータ
         * @param errorMessage 検証で得られたエラーメッセージ
         */
        private ViewModelResult(Boolean isValid, AccountPdfViewModel viewModel, String errorMessage) {
            this.isValid = isValid == true;
            this.viewModel = viewModel;
            this.errorMessage = errorMessage ?? '';
        }
    }
}