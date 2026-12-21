/**
 * 取引先一括削除画面
 */
@IsTest
private with sharing class AccountDeleteSelectorTest {
    private static AccountDeleteSelector selector = new AccountDeleteSelector();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    // 実在するユーザーを追加せず、ジョブの所有者と異なるIDを検索条件にする
    private static final Id OTHER_USER_ID =
        User.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '0'.repeat(12);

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

    /**
     * 標準管理者の実効権限を取得
     */
    @IsTest
    static void testGetPermissions() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<UserPermissionAccess> permissions = selector.getPermissions();
            Test.stopTest();
            Assert.areEqual(1, permissions.size());
            Assert.isTrue(permissions[0].PermissionsModifyAllData);
        }
    }

    /**
     * 取引先なしでも受付可能で、存在する場合は同じ取引先をロックできる
     */
    @IsTest
    static void testAcquire() {
        System.runAs(testAdminUser) {
            AccountDeleteSelector.AcceptanceLock acceptance = new AccountDeleteSelector.AcceptanceLock();
            Test.startTest();
            Assert.isTrue(acceptance.acquire());
            insert new Account(Name = '受付ロック対象');
            Assert.isTrue(acceptance.acquire());
            Test.stopTest();
        }
    }
}