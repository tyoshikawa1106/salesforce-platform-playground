/**
 * 取引先一括削除バッチ
 */
@IsTest
private with sharing class AccountDeleteBatchSelectorTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 削除対象の取引先をバッチの候補に含める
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
     * 取引先が存在しても受付拒否時のカーソルは空にする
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
     * 指定ジョブを取得し、自分自身を他の実行中ジョブから除外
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