/**
 * 保管期限を過ぎた未完了ToDoの照会
 */
public with sharing class TaskCleanupBatchSelector {

    /**
     * Sandboxで組織全体を整理できる実行者の判定に使う実効権限
     * @return 実行ユーザーの権限情報
     */
    public List<UserPermissionAccess> getCleanupPermissions() {
        return [
            SELECT
                 PermissionsModifyAllData
            FROM
                UserPermissionAccess
            WITH SYSTEM_MODE
            LIMIT 1
        ];
    }

    /**
     * バッチ開始時の候補
     * @param cutoff 削除対象に含める作成日時の上限
     * @return 実行者が参照できる候補のカーソル
     */
    public Database.QueryLocator getCandidates(Datetime cutoff) {
        // シリーズ親を除き、完了済みの回への連動削除を防止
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
            WITH USER_MODE
        ]);
    }

    /**
     * 削除直前の対象確認とロック
     * @param scope 今回の処理単位の候補
     * @param cutoff 開始時に確定した作成日時の上限
     * @return 対象条件を満たすロック済みのToDo
     */
    public List<Task> getDeletableTasks(List<Task> scope, Datetime cutoff) {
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
                CreatedDate <=: cutoff
            AND
                IsClosed = false
            AND
                IsRecurrence = false
            WITH USER_MODE
            FOR UPDATE
        ];
    }
}
