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
            TaskCleanupBatchScheduler scheduler = new TaskCleanupBatchScheduler();
            System.schedule('未完了ToDo削除テスト', '0 0 3 * * ?', scheduler);
            Test.stopTest();

            Integer jobCount = [
                SELECT
                     COUNT()
                FROM
                    AsyncApexJob
                WHERE
                    ApexClass.Name = 'TaskCleanupBatch'
                AND
                    JobType = 'BatchApex'
            ];
            Assert.areEqual(1, jobCount, '日次起動で削除バッチを1件登録');
        }
    }
}
