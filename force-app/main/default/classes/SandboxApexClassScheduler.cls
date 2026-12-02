/**
 * Sandbox作成後のバッチスケジュール一括登録
 */
public with sharing class SandboxApexClassScheduler {

    private static final String TASK_CLEANUP_JOB = 'TaskCleanupBatch - Daily 03';

    /**
     * Sandboxの作成後処理から日次ジョブを登録
     * 同じジョブを再登録しても、既存のスケジュールを維持する。
     */
    public static void scheduleAll() {
        // 呼び出し元に依存せず組織のSandbox区分を適用
        Boolean sandbox = OrgEnvironment.isSandbox();
        scheduleForSandbox(sandbox, TASK_CLEANUP_JOB);
    }

    /**
     * 組織区分と管理ジョブ名に基づく日次登録
     * 既存組織のスケジュールに依存せず、同じ登録処理をテストできるようにする。
     * @param sandbox Sandbox区分
     * @param jobName 日次ジョブの名前
     */
    @TestVisible
    private static void scheduleForSandbox(Boolean sandbox, String jobName) {
        if (!sandbox) {
            return;
        }
        // 開発組織で手動登録に使っていた日本時間のジョブ名も引き継ぐ
        Set<String> jobNames = new Set<String>{ jobName, jobName + ' JST' };
        // 他のユーザーが登録した管理対象ジョブも重複確認の対象
        List<CronTrigger> existingJobs = [
            SELECT
                 Id
            FROM
                CronTrigger
            WHERE
                CronJobDetail.Name IN :jobNames
            AND
                CronJobDetail.JobType = '7'
            AND
                State NOT IN ('DELETED', 'COMPLETE')
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        if (existingJobs.isEmpty()) {
            // 登録ユーザーのタイムゾーンで毎日午前3時に起動
            System.schedule(jobName, '0 0 3 * * ?', new TaskCleanupBatchScheduler());
        }
    }
}
