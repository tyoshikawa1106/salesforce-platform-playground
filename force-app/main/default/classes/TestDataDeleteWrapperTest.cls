/**
 * テストデータ一括削除画面
 */
@IsTest
private with sharing class TestDataDeleteWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 未受付の画面応答を初期化
     */
    @IsTest
    static void testTestDataDeleteWrapper() {
        System.runAs(testAdminUser) {
            Test.startTest();
            TestDataDeleteWrapper response = new TestDataDeleteWrapper();
            Assert.areEqual('', response.jobId);
            Assert.areEqual('IDLE', response.executionState);
            Assert.isTrue(response.objectNames.isEmpty());
            Assert.isTrue(response.jobs.isEmpty());
            Test.stopTest();
        }
    }
}