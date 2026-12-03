/**
 * 未完了ToDoの保管期限
 */
public with sharing class TaskCleanupBatchService {

    /**
     * 削除対象となる最終日の翌日0時
     * @param startDate 実行ユーザーのタイムゾーンでのバッチ開始日
     * @return 開始日の3暦年前の翌日0時（実行ユーザーのタイムゾーン）
     */
    public Datetime getCutoffExclusive(Date startDate) {
        // 対象最終日の翌日を暦日単位で算出
        Date firstRetainedDate = startDate.addYears(-3).addDays(1);
        // 実行ユーザーのタイムゾーンで翌日の開始時刻を返す
        return Datetime.newInstance(firstRetainedDate, Time.newInstance(0, 0, 0, 0));
    }
}