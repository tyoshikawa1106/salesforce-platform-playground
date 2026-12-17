/**
 * 未完了ToDo削除バッチ
 */
@IsTest
private with sharing class TaskCleanupBatchSchedulerTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 日次スケジュールはSandboxだけで削除バッチを一件登録
     */
    @IsTest
    static void testExecute1() {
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
            Assert.areEqual(OrgEnvironment.isSandbox() ? 1 : 0, jobCount);
        }
    }

    /**
     * 予約経路を問わず対象組織でだけ起動し、登録結果の確認後に処理を中止
     */
    @IsTest
    static void testExecute2() {
        System.runAs(testAdminUser) {
            TaskCleanupBatchScheduler scheduler = new TaskCleanupBatchScheduler();
            Test.startTest();
            TaskCleanupBatchScheduler.isSandbox = false;
            scheduler.execute(null);
            Assert.areEqual(0, [
                SELECT COUNT()
                FROM AsyncApexJob
                WHERE ApexClass.Name = 'TaskCleanupBatch' AND JobType = 'BatchApex'
            ]);
            TaskCleanupBatchScheduler.isSandbox = true;
            scheduler.execute(null);
            List<AsyncApexJob> jobs = [
                SELECT Id
                FROM AsyncApexJob
                WHERE ApexClass.Name = 'TaskCleanupBatch' AND JobType = 'BatchApex'
            ];
            Assert.areEqual(1, jobs.size());
            System.abortJob(jobs[0].Id);
            Test.stopTest();
        }
    }
}