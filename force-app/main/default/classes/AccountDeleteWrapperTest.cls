/**
 * 取引先削除の未受付応答テスト
 */
@IsTest
private with sharing class AccountDeleteWrapperTest {

    private static User testUser = new User(Id = UserInfo.getUserId());

    /**
     * 未受付時の応答
     */
    @IsTest
    static void testAccountDeleteWrapper() {
        System.runAs(testUser) {
            Test.startTest();
            AccountDeleteWrapper result = new AccountDeleteWrapper();
            Test.stopTest();
            Assert.areEqual('', result.jobId, '未受付');
            Assert.areEqual('', result.blockMessage, '未判定');
            Assert.isNull(result.latestJob.Id, 'ジョブなし');
        }
    }
}