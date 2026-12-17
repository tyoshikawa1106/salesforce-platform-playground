/**
 * 未完了ToDo削除バッチ
 */
public with sharing class TaskCleanupBatchScheduler implements Schedulable {

    // 予約時の判定を持ち越さず、発火時の組織区分で起動を制限
    // 組織の設定変更なしで許可と拒否の両方を検証するために公開
    @TestVisible
    private static Boolean isSandbox = OrgEnvironment.isSandbox();

    /**
     * スケジュールからの削除バッチ起動
     * @param context 登録済みのスケジュール
     */
    public void execute(SchedulableContext context) {
        // 手動で予約された場合も対象外の組織では削除ジョブを登録しない
        if (isSandbox != true) {
            return;
        }
        // 今回のスケジュール実行用に削除バッチを生成
        TaskCleanupBatch batch = new TaskCleanupBatch();
        // 削除候補を処理単位に分けて非同期実行
        Database.executeBatch(batch, 200);
    }
}