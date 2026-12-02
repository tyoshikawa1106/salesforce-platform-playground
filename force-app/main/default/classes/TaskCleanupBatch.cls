/**
 * 保管期限を過ぎた未完了ToDoの一括削除
 */
public with sharing class TaskCleanupBatch implements Database.Batchable<SObject>, Database.Stateful {

    private TaskCleanupBatchService service = new TaskCleanupBatchService();
    private TaskCleanupBatchSelector selector = new TaskCleanupBatchSelector();

    private Datetime cutoff;

    /**
     * 作成日時の上限の確定と削除候補の抽出
     * @param context 実行中のバッチ
     * @return 削除候補のカーソル
     */
    public Database.QueryLocator start(Database.BatchableContext context) {
        // 組織区分は各トランザクションで取得し、外部入力に委ねない
        Boolean sandbox = OrgEnvironment.isSandbox();
        return getCandidates(sandbox);
    }

    /**
     * 実行環境に応じた削除候補の取得
     * 開発組織のテストでもSandbox経路を検証できるよう、組織区分を引数で受け取る。
     * @param sandbox 実行組織のSandbox区分
     * @return 削除候補
     */
    @TestVisible
    private Database.QueryLocator getCandidates(Boolean sandbox) {
        // 全処理単位で共有する基準として開始日時を取得
        Datetime startedAt = System.now();
        // 開始日時から3暦年前の作成日時を算出
        this.cutoff = this.service.getCutoff(startedAt);
        Boolean systemCleanup = canCleanEntireSandbox(sandbox);
        if (systemCleanup) {
            SandboxCleanup cleanup = new SandboxCleanup();
            return cleanup.getCandidates(this.cutoff);
        }
        // 通常の候補取得には実行者の参照権限を適用
        Database.QueryLocator candidates = this.selector.getCandidates(this.cutoff);
        // 候補を処理単位に分割するためのカーソルを返す
        return candidates;
    }

    /**
     * 現在も対象条件を満たすToDoの通常削除
     * @param context 実行中のバッチ
     * @param scope 開始時に抽出した候補の一部
     */
    public void execute(Database.BatchableContext context, List<Task> scope) {
        Boolean sandbox = OrgEnvironment.isSandbox();
        deleteExpiredTasks(sandbox, scope);
    }

    /**
     * 実行時の権限による対象の再確認と削除
     * テストでは開始後に状態が変わったレコードも同じ削除経路で確認する。
     * @param sandbox 実行組織のSandbox区分
     * @param scope 今回の候補
     */
    @TestVisible
    private void deleteExpiredTasks(Boolean sandbox, List<Task> scope) {
        // 各処理単位で再判定し、開始後に失効した権限を引き継がない
        Boolean systemCleanup = canCleanEntireSandbox(sandbox);
        if (systemCleanup) {
            SandboxCleanup cleanup = new SandboxCleanup();
            cleanup.deleteExpiredTasks(this.cutoff, scope);
            return;
        }
        // 現在も対象のToDoを削除までロック
        List<Task> tasks = this.selector.getDeletableTasks(scope, this.cutoff);
        // 実行者の削除権限を適用し、失敗時はこの処理単位をロールバック
        delete as user tasks;
    }

    /**
     * Sandboxの自動プロセスまたは全データ編集権限を持つ実行者だけに組織全体の整理を許可
     * テストで組織区分ごとの権限境界を直接確認する。
     * @param sandbox 実行組織のSandbox区分
     * @return 実行者の共有範囲を超えた削除を許可する場合true
     */
    @TestVisible
    private Boolean canCleanEntireSandbox(Boolean sandbox) {
        if (!sandbox) {
            return false;
        }
        // コピー後に登録したジョブではプラットフォームの実行ユーザー種別を確認
        if (UserInfo.getUserType() == 'AutomatedProcess') {
            return true;
        }
        List<UserPermissionAccess> permissions = this.selector.getCleanupPermissions();
        return hasAdministrativeAccess(permissions);
    }

    /**
     * 手動実行者には全データ編集の実効権限を要求
     * テストでは取得済みの権限値を渡し、設定やユーザーを変更せずに拒否条件を検証する。
     * @param permissions 実行者の権限照会結果
     * @return 全データ編集の権限が明示的にある場合true
     */
    @TestVisible
    private static Boolean hasAdministrativeAccess(List<UserPermissionAccess> permissions) {
        return !permissions.isEmpty() && permissions[0].PermissionsModifyAllData == true;
    }

    /**
     * 標準Apexジョブへの完了記録
     * @param context 実行中のバッチ
     */
    public void finish(Database.BatchableContext context) {
        // 実行結果の記録はSalesforceの標準ジョブ管理に委ねる
        return;
    }

    /**
     * Sandboxの保管期限を所有者にかかわらず適用するための共有を超えた照会・削除
     * 呼び出しは組織区分と実行者を検証したバッチ内に限定する。
     */
    private without sharing class SandboxCleanup {

        private Database.QueryLocator getCandidates(Datetime cutoff) {
            return Database.getQueryLocator([
                SELECT
                     Id
                FROM
                    Task
                WHERE
                    CreatedDate <=: cutoff
                AND
                    IsClosed = false
                AND
                    IsRecurrence = false
                WITH SYSTEM_MODE
            ]);
        }

        private void deleteExpiredTasks(Datetime cutoff, List<Task> scope) {
            if (scope == null || scope.isEmpty()) {
                return;
            }
            // 完了への変更やシリーズ親への連動削除を防ぐため、同じ条件で再取得してロック
            List<Task> expired = [
                SELECT
                     Id
                FROM
                    Task
                WHERE
                    Id IN: scope
                AND
                    CreatedDate <=: cutoff
                AND
                    IsClosed = false
                AND
                    IsRecurrence = false
                WITH SYSTEM_MODE
                FOR UPDATE
            ];
            delete as system expired;
        }
    }
}
