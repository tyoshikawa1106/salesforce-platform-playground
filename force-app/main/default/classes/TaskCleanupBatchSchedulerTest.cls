/**
 * 未完了ToDo削除バッチ
 */
@IsTest
private with sharing class TaskCleanupBatchSchedulerTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 日次スケジュールの発火で削除バッチを一件登録
     */
    @IsTest
    static void testExecute() {
        System.runAs(testAdminUser) {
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
            Assert.areEqual(1, jobCount);
        }
    }
}