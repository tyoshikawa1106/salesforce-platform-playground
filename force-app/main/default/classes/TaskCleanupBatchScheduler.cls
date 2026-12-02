/**
 * 未完了ToDo削除の日次起動
 */
public with sharing class TaskCleanupBatchScheduler implements Schedulable {

    /**
     * スケジュールからの削除バッチ起動
     * @param context 登録済みのスケジュール
     */
    public void execute(SchedulableContext context) {
        // 今回のスケジュール実行用に削除バッチを生成
        TaskCleanupBatch batch = new TaskCleanupBatch();
        // 削除候補を処理単位に分けて非同期実行
        Database.executeBatch(batch, 200);
    }
}
