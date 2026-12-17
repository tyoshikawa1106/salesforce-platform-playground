/**
 * 未完了ToDo削除バッチ
 */
public with sharing class TaskCleanupBatch implements Database.Batchable<SObject>, Database.Stateful {

    private TaskCleanupBatchService service = new TaskCleanupBatchService();
    private TaskCleanupBatchSelector selector = new TaskCleanupBatchSelector();

    // 開始・削除で同じ組織判定を使い、処理単位ごとの再照会を避ける
    // 組織の設定変更なしで許可と拒否の両方を検証するために公開
    @TestVisible
    private Boolean isSandbox = OrgEnvironment.isSandbox();
    private Datetime cutoffExclusive;

    /**
     * 作成日の境界の確定と削除候補の抽出
     * @param context 実行中のバッチ
     * @return 削除候補のカーソル
     */
    public Database.QueryLocator start(Database.BatchableContext context) {
        // 直接起動でも対象外の組織では候補を取得しない
        if (this.isSandbox != true) {
            throw new AsyncException('未完了ToDoの削除はSandboxでのみ実行できます。');
        }
        // 実行ユーザーのタイムゾーンで開始日を取得
        Date startDate = Date.today();
        // 全処理単位で共有する対象最終日の翌日0時を算出
        this.cutoffExclusive = this.service.getCutoffExclusive(startDate);
        // 実行者から参照できる未完了ToDoを取得
        Database.QueryLocator candidates = this.selector.getCandidates(this.cutoffExclusive);
        // 候補を処理単位に分割するためのカーソルを返す
        return candidates;
    }

    /**
     * 現在も対象条件を満たすToDoの通常削除
     * @param context 実行中のバッチ
     * @param scope 開始時に抽出した候補の一部
     */
    public void execute(Database.BatchableContext context, List<Task> scope) {
        // 開始判定を通過していない処理単位では削除しない
        if (this.isSandbox != true || this.cutoffExclusive == null) {
            throw new AsyncException('未完了ToDoの削除開始条件を満たしていません。');
        }
        // 現在も対象のToDoを削除までロック
        List<Task> tasks = this.selector.getDeletableTasks(scope, this.cutoffExclusive);
        // 実行者の削除権限を適用し、失敗時はこの処理単位をロールバック
        try {
            delete as user tasks;
        } catch (DmlException e) {
            String reasons = TaskCleanupBatchService.describeFailure(e);
            throw new AsyncException('未完了ToDoの削除：' + reasons, e);
        }
    }

    /**
     * 標準Apexジョブへの完了記録
     * @param context 実行中のバッチ
     */
    public void finish(Database.BatchableContext context) {
        // 実行結果の記録はSalesforceの標準ジョブ管理に委ねる
        return;
    }
}