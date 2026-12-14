/**
 * 取引先情報PDF画面
 */
@IsTest
private with sharing class AccountPdfSelectorTest {
    private static final AccountPdfSelector SELECTOR = new AccountPdfSelector();
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * PDF 出力対象項目を利用者権限で取得
     */
    @IsTest
    static void testGetById1() {
        Account accountRecord = new Account(Name = 'PDF Selector テスト');
        accountRecord.AccountNumber = 'SELECTOR-001';
        accountRecord.Phone = '03-0000-0000';
        accountRecord.Website = 'https://example.com';
        accountRecord.BillingStreet = '千代田1-1';
        accountRecord.Description = 'Selector 説明';
        insert accountRecord;
        List<Account> results;

        System.runAs(testAdminUser) {
            Test.startTest();

            results = SELECTOR.getById(accountRecord.Id);

            Test.stopTest();
        }

        Assert.areEqual(1, results.size());
        Account result = results[0];
        Assert.areEqual(accountRecord.Id, result.Id);
        Assert.areEqual('PDF Selector テスト', result.Name);
        Assert.areEqual('SELECTOR-001', result.AccountNumber);
        Assert.areEqual('03-0000-0000', result.Phone);
        Assert.areEqual('https://example.com', result.Website);
        Assert.areEqual('千代田1-1', result.BillingStreet);
        Assert.areEqual('Selector 説明', result.Description);
    }

    /**
     * 取引先 ID 未指定時の照会省略
     */
    @IsTest
    static void testGetById2() {
        List<Account> results;

        System.runAs(testAdminUser) {
            Test.startTest();

            results = SELECTOR.getById(null);

            Test.stopTest();
        }

        Assert.isTrue(results.isEmpty());
    }

    /**
     * 存在しない取引先は空の一覧を返却
     */
    @IsTest
    static void testGetById3() {
        Id missingAccountId = Id.valueOf(Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001');
        List<Account> results;

        System.runAs(testAdminUser) {
            Test.startTest();

            results = SELECTOR.getById(missingAccountId);

            Test.stopTest();
        }

        Assert.isTrue(results.isEmpty());
    }
}