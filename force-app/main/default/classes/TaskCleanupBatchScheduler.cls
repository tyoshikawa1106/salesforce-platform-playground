/**
 * 未完了ToDo削除の日次起動
 */
public with sharing class TaskCleanupBatchScheduler implements Schedulable {

    /**
     * スケジュールからの削除バッチ起動
     * @param context 登録済みのスケジュール
     */
    public void execute(SchedulableContext context) {
        // 登録ユーザーの権限で未完了ToDoの削除を開始
        Database.executeBatch(new TaskCleanupBatch(), 200);
    }
}
