/**
 * 未完了ToDoの保管期限
 */
public with sharing class TaskCleanupBatchService {

    /**
     * 削除対象に含める作成日時の上限
     * @param startedAt バッチ開始日時
     * @return 開始日時の3年前の同時刻
     */
    public Datetime getCutoff(Datetime startedAt) {
        // 暦年単位で作成日時の上限を算出
        return startedAt.addYears(-3);
    }
}
