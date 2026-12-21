/**
 * 取引先情報PDF画面
 */
@IsTest
private with sharing class AccountPdfServiceTest {
    private static final AccountPdfService SERVICE = new AccountPdfService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 取引先IDの検証と未指定・不正形式・他オブジェクトのIDの拒否
     */
    @IsTest
    static void testValidateAccountId() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 取引先 ID を検証して返却
            Account accountRecord = new Account(
                Id = Id.valueOf(
                    Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'
                )
            );
            AccountPdfService.AccountIdValidationResult validResult;

            validResult = SERVICE.validateAccountId(String.valueOf(accountRecord.Id));

            Assert.isTrue(validResult.isValid);
            Assert.areEqual(accountRecord.Id, validResult.accountId);
            Assert.areEqual('', validResult.errorMessage);

            // 未指定の取引先 ID を拒否
            AccountPdfService.AccountIdValidationResult blankResult;
            blankResult = SERVICE.validateAccountId('  ');
            Assert.isFalse(blankResult.isValid);
            Assert.isTrue(blankResult.errorMessage.contains('取引先を確認できませんでした'));

            // ID 形式ではないパラメーターを拒否
            AccountPdfService.AccountIdValidationResult malformedResult;
            malformedResult = SERVICE.validateAccountId('not-an-id');
            Assert.isFalse(malformedResult.isValid);
            Assert.isTrue(malformedResult.errorMessage.contains('取引先を確認できませんでした'));

            // 取引先以外の ID を拒否
            Contact contactRecord = new Contact(
                Id = Id.valueOf(
                    Contact.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'
                )
            );

            AccountPdfService.AccountIdValidationResult contactResult;
            contactResult = SERVICE.validateAccountId(String.valueOf(contactRecord.Id));
            Assert.isFalse(contactResult.isValid);
            Assert.isTrue(contactResult.errorMessage.contains('取引先を確認できませんでした'));
            Test.stopTest();
        }
    }

    /**
     * 取引先の表示値・空項目の代替表示と取得できない場合のエラーを検証
     */
    @IsTest
    static void testCreateViewModel() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 取引先項目を PDF 表示値へ変換
            Account fullAccountRecord = new Account(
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
            AccountPdfService.ViewModelResult fullResult;

            fullResult = SERVICE.createViewModel(new List<Account>{ fullAccountRecord });

            Assert.isTrue(fullResult.isValid);
            Assert.areEqual('', fullResult.errorMessage);
            Assert.areEqual('株式会社サンプル', fullResult.viewModel.accountName);
            Assert.areEqual('A-001', fullResult.viewModel.accountNumber);
            Assert.areEqual('Customer - Direct', fullResult.viewModel.accountType);
            Assert.areEqual('Technology', fullResult.viewModel.industry);
            Assert.areEqual('03-0000-0000', fullResult.viewModel.phone);
            Assert.areEqual('https://example.com', fullResult.viewModel.website);
            Assert.areEqual('100-0001\n東京都千代田区\n千代田1-1\n日本', fullResult.viewModel.billingAddress);
            Assert.areEqual('530-0001\n大阪府大阪市\n梅田1-1\n日本', fullResult.viewModel.shippingAddress);
            Assert.areEqual('1行目\n\n2行目 <script>', fullResult.viewModel.description);

            // 空項目を共通の代替表示へ変換
            Account blankAccountRecord = new Account(Name = '空項目テスト');
            AccountPdfViewModel blankResult;

            blankResult = SERVICE.createViewModel(new List<Account>{ blankAccountRecord }).viewModel;

            Assert.areEqual('―', blankResult.accountNumber);
            Assert.areEqual('―', blankResult.billingAddress);
            Assert.areEqual('―', blankResult.shippingAddress);
            Assert.areEqual('―', blankResult.description);

            // 取得できない取引先を安全なエラーへ変換
            AccountPdfService.ViewModelResult emptyResult;
            emptyResult = SERVICE.createViewModel(new List<Account>());
            Assert.isFalse(emptyResult.isValid);
            Assert.isNull(emptyResult.viewModel);
            Assert.isTrue(emptyResult.errorMessage.contains('参照権限'));

            // null の取得結果を安全なエラーへ変換
            AccountPdfService.ViewModelResult missingResult;
            missingResult = SERVICE.createViewModel(null);
            Assert.isFalse(missingResult.isValid);
            Assert.isNull(missingResult.viewModel);
            Assert.isTrue(missingResult.errorMessage.contains('参照権限'));
            Test.stopTest();
        }
    }
}