/**
 * 未完了ToDo削除バッチ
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

    /**
     * 未完了ToDoの削除で拒否された行の集計
     * @param e 処理対象の DML 例外
     * @return 標準ジョブに記録する重複のない理由
     */
    public static String describeFailure(DmlException e) {
        // Salesforce が返した行別の本文とステータスを重複なく記録する。
        Set<String> reasons = new Set<String>();
        for (Integer row = 0; row < e.getNumDml(); row++) {
            reasons.add((e.getDmlMessage(row) ?? '') + '（' + e.getDmlType(row) + '）');
        }
        return reasons.isEmpty() ? e.getMessage() : String.join(reasons, '\n');
    }
}