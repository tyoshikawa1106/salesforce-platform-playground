/**
 * 取引先情報PDF画面
 */
@IsTest
private with sharing class AccountPdfServiceTest {

    private static final AccountPdfService SERVICE = new AccountPdfService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 取引先 ID を検証して返却
     */
    @IsTest
    static void testValidateAccountId1() {
        Account accountRecord = new Account(Id = Id.valueOf(Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'));
        AccountPdfService.AccountIdValidationResult result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = SERVICE.validateAccountId(String.valueOf(accountRecord.Id));

            Test.stopTest();
        }

        Assert.isTrue(result.isValid);
        Assert.areEqual(accountRecord.Id, result.accountId);
        Assert.areEqual('', result.errorMessage);
    }

    /**
     * 未指定の取引先 ID を拒否
     */
    @IsTest
    static void testValidateAccountId2() {
        AccountPdfService.AccountIdValidationResult result;

        System.runAs(testAdminUser) {
            Test.startTest();
            result = SERVICE.validateAccountId('  ');
            Test.stopTest();
        }

        Assert.isFalse(result.isValid);
        Assert.isTrue(result.errorMessage.contains('取引先を確認できませんでした'));
    }

    /**
     * ID 形式ではないパラメーターを拒否
     */
    @IsTest
    static void testValidateAccountId3() {
        AccountPdfService.AccountIdValidationResult result;

        System.runAs(testAdminUser) {
            Test.startTest();
            result = SERVICE.validateAccountId('not-an-id');
            Test.stopTest();
        }

        Assert.isFalse(result.isValid);
        Assert.isTrue(result.errorMessage.contains('取引先を確認できませんでした'));
    }

    /**
     * 取引先以外の ID を拒否
     */
    @IsTest
    static void testValidateAccountId4() {
        Contact contactRecord = new Contact(Id = Id.valueOf(Contact.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'));

        AccountPdfService.AccountIdValidationResult result;

        System.runAs(testAdminUser) {
            Test.startTest();
            result = SERVICE.validateAccountId(String.valueOf(contactRecord.Id));
            Test.stopTest();
        }

        Assert.isFalse(result.isValid);
        Assert.isTrue(result.errorMessage.contains('取引先を確認できませんでした'));
    }

    /**
     * 取引先項目を PDF 表示値へ変換
     */
    @IsTest
    static void testCreateViewModel1() {
        Account accountRecord = new Account(
            Name = '株式会社サンプル',
            AccountNumber = 'A-001',
            Type = 'Customer - Direct',
            Industry = 'Technology',
            Phone = '03-0000-0000',
            Website = 'https://example.com',
            BillingPostalCode = '100-0001',
            BillingState = '東京都',
            BillingCity = '千代田区',
            BillingStreet = '千代田1-1',
            BillingCountry = '日本',
            ShippingPostalCode = '530-0001',
            ShippingState = '大阪府',
            ShippingCity = '大阪市',
            ShippingStreet = '梅田1-1',
            ShippingCountry = '日本',
            Description = '1行目\n\n2行目 <script>'
        );
        AccountPdfService.ViewModelResult result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = SERVICE.createViewModel(new List<Account>{ accountRecord });

            Test.stopTest();
        }

        Assert.isTrue(result.isValid);
        Assert.areEqual('', result.errorMessage);
        Assert.areEqual('株式会社サンプル', result.viewModel.accountName);
        Assert.areEqual('A-001', result.viewModel.accountNumber);
        Assert.areEqual('Customer - Direct', result.viewModel.accountType);
        Assert.areEqual('Technology', result.viewModel.industry);
        Assert.areEqual('03-0000-0000', result.viewModel.phone);
        Assert.areEqual('https://example.com', result.viewModel.website);
        Assert.areEqual('100-0001\n東京都千代田区\n千代田1-1\n日本', result.viewModel.billingAddress);
        Assert.areEqual('530-0001\n大阪府大阪市\n梅田1-1\n日本', result.viewModel.shippingAddress);
        Assert.areEqual('1行目\n\n2行目 <script>', result.viewModel.description);
    }

    /**
     * 空項目を共通の代替表示へ変換
     */
    @IsTest
    static void testCreateViewModel2() {
        Account accountRecord = new Account(Name = '空項目テスト');
        AccountPdfViewModel result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = SERVICE.createViewModel(new List<Account>{ accountRecord }).viewModel;

            Test.stopTest();
        }

        Assert.areEqual('―', result.accountNumber);
        Assert.areEqual('―', result.billingAddress);
        Assert.areEqual('―', result.shippingAddress);
        Assert.areEqual('―', result.description);
    }

    /**
     * 取得できない取引先を安全なエラーへ変換
     */
    @IsTest
    static void testCreateViewModel3() {
        AccountPdfService.ViewModelResult result;

        System.runAs(testAdminUser) {
            Test.startTest();
            result = SERVICE.createViewModel(new List<Account>());
            Test.stopTest();
        }

        Assert.isFalse(result.isValid);
        Assert.isNull(result.viewModel);
        Assert.isTrue(result.errorMessage.contains('参照権限'));
    }

    /**
     * null の取得結果を安全なエラーへ変換
     */
    @IsTest
    static void testCreateViewModel4() {
        AccountPdfService.ViewModelResult result;

        System.runAs(testAdminUser) {
            Test.startTest();
            result = SERVICE.createViewModel(null);
            Test.stopTest();
        }

        Assert.isFalse(result.isValid);
        Assert.isNull(result.viewModel);
        Assert.isTrue(result.errorMessage.contains('参照権限'));
    }
}