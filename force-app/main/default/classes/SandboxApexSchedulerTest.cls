/**
 * Sandbox定期ジョブ一括登録
 */
@IsTest
private with sharing class SandboxApexSchedulerTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * Sandboxで繰り返し実行しても未完了ToDo削除を一件だけ登録
     */
    @IsTest
    static void testScheduleForSandbox1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            SandboxApexScheduler.scheduleForSandbox(true, 'Sandbox daily cleanup test');
            SandboxApexScheduler.scheduleForSandbox(true, 'Sandbox daily cleanup test');
            List<CronTrigger> jobs = [
                SELECT
                     Id
                    ,CronExpression
                    ,TimeZoneSidKey
                FROM
                    CronTrigger
                WHERE
                    CronJobDetail.Name = 'Sandbox daily cleanup test'
            ];
            Assert.areEqual(1, jobs.size());
            Assert.areEqual('0 0 3 * * ?', jobs[0].CronExpression);
            Assert.areEqual(UserInfo.getTimeZone().getID(), jobs[0].TimeZoneSidKey);
            Test.stopTest();

            Integer batchCount = [
                SELECT
                     COUNT()
                FROM
                    AsyncApexJob
                WHERE
                    ApexClass.Name = 'TaskCleanupBatch'
                AND
                    JobType = 'BatchApex'
            ];
            // 登録条件を模擬しても発火時には実際の組織区分で制限される
            Assert.areEqual(OrgEnvironment.isSandbox() ? 1 : 0, batchCount);
        }
    }

    /**
     * 日本時間の既存ジョブを同じIDで維持
     */
    @IsTest
    static void testScheduleForSandbox2() {
        System.runAs(testAdminUser) {
            Id existingId = System.schedule('Sandbox existing cleanup test JST', '0 0 3 * * ?', new TaskCleanupBatchScheduler());
            Test.startTest();
            SandboxApexScheduler.scheduleForSandbox(true, 'Sandbox existing cleanup test');
            List<CronTrigger> jobs = [
                SELECT
                     Id
                FROM
                    CronTrigger
                WHERE
                    CronJobDetail.Name IN ('Sandbox existing cleanup test', 'Sandbox existing cleanup test JST')
                AND
                    State = 'WAITING'
            ];
            Test.stopTest();

            Assert.areEqual(1, jobs.size());
            Assert.areEqual(existingId, jobs[0].Id);
        }
    }

    /**
     * 公開入口では実行組織のSandbox区分を使用
     */
    @IsTest
    static void testScheduleAll() {
        System.runAs(testAdminUser) {
            Boolean sandbox = OrgEnvironment.isSandbox();
            Set<String> jobNames = new Set<String>{ 'TaskCleanupBatch - Daily 03', 'TaskCleanupBatch - Daily 03 JST' };
            Integer existing = countActiveJobs(jobNames);
            Test.startTest();
            SandboxApexScheduler.scheduleForSandbox(false, 'Sandbox excluded cleanup test');
            Integer excluded = countActiveJobs(new Set<String>{ 'Sandbox excluded cleanup test' });
            SandboxApexScheduler.scheduleAll();
            Integer registered = countActiveJobs(jobNames);
            Test.stopTest();

            Assert.areEqual(0, excluded);
            Assert.areEqual(sandbox && existing == 0 ? 1 : existing, registered);
        }
    }

    private static Integer countActiveJobs(Set<String> jobNames) {
        return [
            SELECT
                 COUNT()
            FROM
                CronTrigger
            WHERE
                CronJobDetail.Name IN :jobNames
            AND
                CronJobDetail.JobType = '7'
            AND
                State NOT IN ('DELETED', 'COMPLETE')
        ];
    }
}