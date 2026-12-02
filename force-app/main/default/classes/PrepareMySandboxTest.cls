/**
 * Sandbox作成・更新後の初期化テスト
 */
@IsTest
private with sharing class PrepareMySandboxTest {

    private static User testUser = new User(Id = UserInfo.getUserId());

    /**
     * コピー完了時の入口を自動プロセスユーザーとして実行
     */
    @IsTest
    static void registersSchedulesAfterCopy() {
        System.runAs(testUser) {
            Boolean sandbox = OrgEnvironment.isSandbox();
            Integer beforeCopy = countCleanupSchedules();
            Id orgId = UserInfo.getOrganizationId();

            Test.startTest();
            Test.testSandboxPostCopyScript(new PrepareMySandbox(), orgId, orgId, 'postcopy', true);
            Integer afterCopy = countCleanupSchedules();
            Test.stopTest();

            Integer expected = sandbox && beforeCopy == 0 ? 1 : beforeCopy;
            Assert.areEqual(expected, afterCopy, 'Sandbox区分と既存ジョブに応じて未完了ToDo削除を登録');
        }
    }

    private static Integer countCleanupSchedules() {
        return [
            SELECT
                 COUNT()
            FROM
                CronTrigger
            WHERE
                CronJobDetail.Name IN ('TaskCleanupBatch - Daily 03', 'TaskCleanupBatch - Daily 03 JST')
            AND
                CronJobDetail.JobType = '7'
            AND
                State NOT IN ('DELETED', 'COMPLETE')
            WITH SYSTEM_MODE
        ];
    }
}
