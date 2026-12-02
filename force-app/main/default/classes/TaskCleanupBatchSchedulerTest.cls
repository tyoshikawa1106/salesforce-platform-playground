/**
 * 未完了ToDo削除の日次起動テスト
 */
@IsTest
private with sharing class TaskCleanupBatchSchedulerTest {

    private static User testUser = new User(Id = UserInfo.getUserId());

    /**
     * 日次スケジュールの発火で削除バッチを一件登録
     */
    @IsTest
    static void enqueuesOneBatchOnDailySchedule() {
        System.runAs(testUser) {
            Test.startTest();
            System.schedule('未完了ToDo削除テスト', '0 0 3 * * ?', new TaskCleanupBatchScheduler());
            Test.stopTest();

            Assert.areEqual(1, [
                SELECT COUNT() FROM AsyncApexJob WHERE ApexClass.Name = 'TaskCleanupBatch' AND JobType = 'BatchApex'
            ], '日次起動で削除バッチを1件登録');
        }
    }
}
