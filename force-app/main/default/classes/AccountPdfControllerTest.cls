/**
 * 取引先情報PDF画面
 */
@IsTest
private with sharing class AccountPdfControllerTest {
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * URL の取引先情報を PDF 表示モデルへ変換
     */
    @IsTest
    static void testAccountPdfController1() {
        Account accountRecord = new Account(Name = '株式会社 PDF Controller テスト');
        accountRecord.BillingPostalCode = '100-0001';
        accountRecord.BillingState = '東京都';
        accountRecord.BillingCity = '千代田区';
        accountRecord.BillingStreet = '千代田1-1';
        accountRecord.BillingCountry = '日本';
        accountRecord.Description = '1行目\n2行目 & <確認>';
        insert accountRecord;
        setCurrentPage(String.valueOf(accountRecord.Id));
        AccountPdfController result;
        System.runAs(testAdminUser) {
            Test.startTest();

            result = new AccountPdfController();

            Test.stopTest();
        }
        Assert.isFalse(result.hasError);
        Assert.areEqual('', result.errorMessage);
        Assert.areEqual('株式会社 PDF Controller テスト', result.accountData.accountName);
        Assert.areEqual('100-0001\n東京都千代田区\n千代田1-1\n日本', result.accountData.billingAddress);
        Assert.areEqual('1行目\n2行目 & <確認>', result.accountData.description);
    }

    /**
     * 取引先 ID 未指定を安全なエラー表示へ変換
     */
    @IsTest
    static void testAccountPdfController2() {
        setCurrentPage(null);
        AccountPdfController result;
        System.runAs(testAdminUser) {
            Test.startTest();

            result = new AccountPdfController();

            Test.stopTest();
        }
        Assert.isTrue(result.hasError);
        Assert.isTrue(result.errorMessage.contains('取引先を確認できませんでした'));
    }

    /**
     * 存在しない取引先を権限外と区別せず案内
     */
    @IsTest
    static void testAccountPdfController3() {
        Id missingAccountId = Id.valueOf(
            Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'
        );
        setCurrentPage(String.valueOf(missingAccountId));
        AccountPdfController result;
        System.runAs(testAdminUser) {
            Test.startTest();

            result = new AccountPdfController();

            Test.stopTest();
        }
        Assert.isTrue(result.hasError);
        Assert.isTrue(result.errorMessage.contains('参照権限'));
    }

    /**
     * テストするPDFページの設定
     * @param accountId 対象の取引先ID
     */
    private static void setCurrentPage(String accountId) {
        Test.setCurrentPage(Page.AccountPdf);
        if (accountId != null) {
            ApexPages.currentPage().getParameters().put('accountId', accountId);
        }
    }
}