/**
 * 取引先一括削除バッチ
 */
@IsTest
private with sharing class AccountDeleteBatchSelectorTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 削除対象と標準ジョブを取得
     */
    @IsTest
    static void testGetAccounts() {
        System.runAs(testAdminUser) {
            insert new Account(Name = '対象');
            AccountDeleteBatchSelector selector = new AccountDeleteBatchSelector();
            Test.startTest();
            Assert.isTrue(selector.getAccounts().iterator().hasNext());
            Test.stopTest();
        }
    }

    /**
     * 削除対象と標準ジョブを取得
     */
    @IsTest
    static void testGetNoAccounts() {
        System.runAs(testAdminUser) {
            insert new Account(Name = '対象');
            AccountDeleteBatchSelector selector = new AccountDeleteBatchSelector();
            Test.startTest();
            Assert.isFalse(selector.getNoAccounts().iterator().hasNext());
            Test.stopTest();
        }
    }

    /**
     * 削除対象と標準ジョブを取得
     */
    @IsTest
    static void testGetJobs() {
        System.runAs(testAdminUser) {
            insert new Account(Name = '対象');
            AccountDeleteBatchSelector selector = new AccountDeleteBatchSelector();
            Test.startTest();
            Id jobId = Database.executeBatch(new AccountDeleteBatch(), 2000);
            Assert.areEqual(jobId, selector.getJobs(jobId)[0].Id);
            Assert.isTrue(selector.getOtherActiveJobs(jobId).isEmpty());
            Assert.areEqual(jobId, selector.getOtherActiveJobs(null)[0].Id);
            System.abortJob(jobId);
            Test.stopTest();
        }
    }

}