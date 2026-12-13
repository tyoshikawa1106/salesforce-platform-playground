/**
 * 取引先一括削除バッチ
 */
@IsTest
private with sharing class AccountDeleteBatchSelectorTest {

    private static User testUser = new User(Id = UserInfo.getUserId());

    /**
     * 削除対象と標準ジョブを取得
     */
    @IsTest
    static void testGetAccounts() {
        System.runAs(testUser) {
            insert new Account(Name = '対象');
            AccountDeleteBatchSelector selector = new AccountDeleteBatchSelector();
            Test.startTest();
            Assert.isTrue(selector.getAccounts().iterator().hasNext(), '参照可能な取引先');
            Test.stopTest();
        }
    }

    /**
     * 削除対象と標準ジョブを取得
     */
    @IsTest
    static void testGetNoAccounts() {
        System.runAs(testUser) {
            insert new Account(Name = '対象');
            AccountDeleteBatchSelector selector = new AccountDeleteBatchSelector();
            Test.startTest();
            Assert.isFalse(selector.getNoAccounts().iterator().hasNext(), '拒否時の空結果');
            Test.stopTest();
        }
    }

    /**
     * 削除対象と標準ジョブを取得
     */
    @IsTest
    static void testGetJobs() {
        System.runAs(testUser) {
            insert new Account(Name = '対象');
            AccountDeleteBatchSelector selector = new AccountDeleteBatchSelector();
            Test.startTest();
            Id jobId = Database.executeBatch(new AccountDeleteBatch(), 2000);
            Assert.areEqual(jobId, selector.getJobs(jobId)[0].Id, '対応ジョブ');
            Assert.isTrue(selector.getOtherActiveJobs(jobId).isEmpty(), '自身は除外');
            Assert.areEqual(jobId, selector.getOtherActiveJobs(null)[0].Id, '他のジョブを検出');
            System.abortJob(jobId);
            Test.stopTest();
        }
    }

}