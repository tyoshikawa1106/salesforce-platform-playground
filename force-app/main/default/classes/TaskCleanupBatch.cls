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
        // 全処理単位で共有する基準として開始日時を取得
        Datetime startedAt = System.now();
        // 開始日時から3暦年前の作成日時を算出
        this.cutoff = this.service.getCutoff(startedAt);
        // 実行者から参照できる未完了ToDoを取得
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
        // 現在も対象のToDoを削除までロック
        List<Task> tasks = this.selector.getDeletableTasks(scope, this.cutoff);
        // 実行者の削除権限を適用し、失敗時はこの処理単位をロールバック
        delete as user tasks;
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
