/**
 * 取引先情報PDF画面
 */
public with sharing class AccountPdfController {
    // 予期しない取得失敗時に PDF へ表示する案内
    private static final String LOAD_ERROR_MESSAGE =
        '取引先情報を表示できませんでした。時間をおいてもう一度お試しください。';

    private AccountPdfService service = new AccountPdfService();
    private AccountPdfSelector selector = new AccountPdfSelector();

    public AccountPdfViewModel accountData { get; private set; }
    public Boolean hasError { get; private set; }
    public String errorMessage { get; private set; }

    /**
     * 取引先 ID の検証と PDF の初期表示
     */
    public AccountPdfController() {
        this.accountData = new AccountPdfViewModel();
        this.hasError = false;
        this.errorMessage = '';

        try {
            String accountIdParameter = ApexPages.currentPage().getParameters().get('accountId');
            String sanitizedAccountIdParameter = accountIdParameter?.escapeHtml4();
            AccountPdfService.AccountIdValidationResult validationResult = this.service.validateAccountId(
                sanitizedAccountIdParameter
            );
            if (!validationResult.isValid) {
                setError(validationResult.errorMessage);
                return;
            }
            // 指定 ID の取引先を実行ユーザーの権限で取得
            List<Account> accounts = this.selector.getById(validationResult.accountId);
            // 取得した取引先を PDF の表示項目に変換
            AccountPdfService.ViewModelResult viewModelResult = this.service.createViewModel(accounts);
            if (!viewModelResult.isValid) {
                setError(viewModelResult.errorMessage);
                return;
            }
            this.accountData = viewModelResult.viewModel;
        } catch (Exception e) {
            setError(LOAD_ERROR_MESSAGE);
        }
    }

    /**
     * PDF表示エラーの設定
     * @param message 利用者に伝えるメッセージ
     */
    private void setError(String message) {
        this.hasError = true;
        this.errorMessage = message;
    }
}