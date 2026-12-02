/**
 * Sandbox作成・更新後の初期化
 */
public with sharing class PrepareMySandbox implements SandboxPostCopy {

    /**
     * コピー完了後の定期ジョブ登録
     * @param context Salesforceから渡されるSandboxのコピー情報
     */
    public void runApexClass(SandboxContext context) {
        // 登録対象と重複判定は一括登録クラスで管理
        SandboxApexScheduler.scheduleAll();
    }
}
