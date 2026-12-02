/**
 * Sandboxの日次ジョブ登録と再実行のテスト
 */
@IsTest
private with sharing class SandboxApexClassSchedulerTest {

    private static User testUser = new User(Id = UserInfo.getUserId());

    /**
     * Sandboxで繰り返し実行しても未完了ToDo削除を一件だけ登録
     */
    @IsTest
    static void registersOneDailyTaskCleanup() {
        System.runAs(testUser) {
            Test.startTest();
            SandboxApexClassScheduler.scheduleForSandbox(true, 'Sandbox daily cleanup test');
            SandboxApexClassScheduler.scheduleForSandbox(true, 'Sandbox daily cleanup test');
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
            Assert.areEqual(1, jobs.size(), '再実行しても登録は一件');
            Assert.areEqual('0 0 3 * * ?', jobs[0].CronExpression, '毎日午前3時に実行');
            Assert.areEqual(UserInfo.getTimeZone().getID(), jobs[0].TimeZoneSidKey, '登録ユーザーのタイムゾーンを適用');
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
            Assert.areEqual(1, batchCount, '発火時に未完了ToDo削除バッチを一件起動');
        }
    }

    /**
     * 日本時間の既存ジョブを同じIDで維持
     */
    @IsTest
    static void preservesExistingTaskCleanup() {
        System.runAs(testUser) {
            Id existingId = System.schedule('Sandbox existing cleanup test JST', '0 0 3 * * ?', new TaskCleanupBatchScheduler());
            Test.startTest();
            SandboxApexClassScheduler.scheduleForSandbox(true, 'Sandbox existing cleanup test');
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

            Assert.areEqual(1, jobs.size(), '管理対象ジョブを追加しない');
            Assert.areEqual(existingId, jobs[0].Id, '元のジョブを維持');
        }
    }

    /**
     * 公開入口では実行組織のSandbox区分を使用
     */
    @IsTest
    static void appliesSandboxCondition() {
        System.runAs(testUser) {
            Boolean sandbox = OrgEnvironment.isSandbox();
            Set<String> jobNames = new Set<String>{ 'TaskCleanupBatch - Daily 03', 'TaskCleanupBatch - Daily 03 JST' };
            Integer existing = countActiveJobs(jobNames);
            Test.startTest();
            SandboxApexClassScheduler.scheduleForSandbox(false, 'Sandbox excluded cleanup test');
            Integer excluded = countActiveJobs(new Set<String>{ 'Sandbox excluded cleanup test' });
            SandboxApexClassScheduler.scheduleAll();
            Integer registered = countActiveJobs(jobNames);
            Test.stopTest();

            Assert.areEqual(0, excluded, 'Sandbox以外では登録しない');
            Assert.areEqual(sandbox && existing == 0 ? 1 : existing, registered, '実際の組織区分と登録状況を適用');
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
