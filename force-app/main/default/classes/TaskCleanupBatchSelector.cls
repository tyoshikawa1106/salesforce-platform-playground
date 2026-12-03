/**
 * 保管期限を過ぎた未完了ToDoの照会
 */
public with sharing class TaskCleanupBatchSelector {

    /**
     * バッチ開始時の候補
     * @param cutoffExclusive 対象最終日の翌日0時
     * @return 実行者が参照できる候補のカーソル
     */
    public Database.QueryLocator getCandidates(Datetime cutoffExclusive) {
        // シリーズ親を除き、完了済みの回への連動削除を防止
        return Database.getQueryLocator([
            SELECT
                 Id
            FROM
                Task
            WHERE
                CreatedDate <: cutoffExclusive
            AND
                IsClosed = false
            AND
                IsRecurrence = false
            WITH USER_MODE
        ]);
    }

    /**
     * 削除直前の対象確認とロック
     * @param scope 今回の処理単位の候補
     * @param cutoffExclusive 開始時に確定した対象最終日の翌日0時
     * @return 対象条件を満たすロック済みのToDo
     */
    public List<Task> getDeletableTasks(List<Task> scope, Datetime cutoffExclusive) {
        // 候補がない場合は照会を省略
        if (scope == null || scope.isEmpty()) {
            // 削除対象がないことをバッチへ返す
            return new List<Task>();
        }
        // 完了への変更を反映し、削除まで同時更新を防止
        return [
            SELECT
                 Id
            FROM
                Task
            WHERE
                Id IN: scope
            AND
                CreatedDate <: cutoffExclusive
            AND
                IsClosed = false
            AND
                IsRecurrence = false
            WITH USER_MODE
            FOR UPDATE
        ];
    }
}