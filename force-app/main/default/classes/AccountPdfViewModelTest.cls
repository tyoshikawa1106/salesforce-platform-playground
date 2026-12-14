/**
 * 取引先情報PDF画面
 */
@IsTest
private with sharing class AccountPdfViewModelTest {
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 全項目を共通の空値表示で初期化
     */
    @IsTest
    static void testAccountPdfViewModel() {
        AccountPdfViewModel result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = new AccountPdfViewModel();

            Test.stopTest();
        }

        Assert.areEqual('―', result.accountName);
        Assert.areEqual('―', result.accountNumber);
        Assert.areEqual('―', result.accountType);
        Assert.areEqual('―', result.industry);
        Assert.areEqual('―', result.phone);
        Assert.areEqual('―', result.website);
        Assert.areEqual('―', result.billingAddress);
        Assert.areEqual('―', result.shippingAddress);
        Assert.areEqual('―', result.description);
    }
}