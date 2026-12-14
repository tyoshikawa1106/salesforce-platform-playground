/**
 * 取引先一括削除画面
 */
@IsTest
private with sharing class AccountDeleteWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 未受付時の応答
     */
    @IsTest
    static void testAccountDeleteWrapper() {
        System.runAs(testAdminUser) {
            Test.startTest();
            AccountDeleteWrapper result = new AccountDeleteWrapper();
            Test.stopTest();
            Assert.areEqual('', result.jobId);
            Assert.areEqual('', result.blockMessage);
            Assert.isNull(result.latestJob.Id);
        }
    }
}