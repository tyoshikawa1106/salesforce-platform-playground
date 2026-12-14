/**
 * 取引先一括削除画面
 */
@IsTest
private with sharing class AccountDeleteSelectorTest {

    private static AccountDeleteSelector selector = new AccountDeleteSelector();

    // 実在するユーザーを追加せず、ジョブの所有者と異なるIDを検索条件にする
    private static final Id OTHER_USER_ID = User.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '0'.repeat(12);

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 実行者自身の最新ジョブだけを取得
     */
    @IsTest
    static void testGetJobs1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Id previousId = Database.executeBatch(new AccountDeleteBatch(), 2000);
            System.abortJob(previousId);
            Id jobId = Database.executeBatch(new AccountDeleteBatch(), 2000);
            List<AsyncApexJob> latest = selector.getJobs(null);
            Assert.areEqual(1, latest.size());
            Assert.areEqual(jobId, latest[0].Id);

            Assert.isTrue(selector.getJobsForUser(null, OTHER_USER_ID).isEmpty());
            System.abortJob(jobId);
            Test.stopTest();
        }
    }

    /**
     * 別ジョブが存在しても指定したジョブを追跡
     */
    @IsTest
    static void testGetJobs2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Id firstId = Database.executeBatch(new AccountDeleteBatch(), 2000);
            System.abortJob(firstId);
            Id secondId = Database.executeBatch(new AccountDeleteBatch(), 2000);
            Assert.areEqual(firstId, selector.getJobs(firstId)[0].Id);

            Assert.isTrue(selector.getJobsForUser(firstId, OTHER_USER_ID).isEmpty());
            System.abortJob(secondId);
            Assert.areEqual(firstId, selector.getJobs(firstId)[0].Id);
            Test.stopTest();
        }
    }

    /**
     * 登録済み削除ジョブの重複判定
     */
    @IsTest
    static void testGetActiveJobs() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Id jobId = Database.executeBatch(new AccountDeleteBatch(), 2000);
            List<AsyncApexJob> jobs = selector.getActiveJobs();
            Assert.areEqual(1, jobs.size());
            Assert.areEqual(jobId, jobs[0].Id);
            System.abortJob(jobId);
            Test.stopTest();
        }
    }
}