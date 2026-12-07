/**
 * Sandboxマスキングバッチ
 */
public with sharing class SandboxMaskingBatchSelector {
    /**
     * 参照可能な対象レコードのカーソル
     * @param objectName 対象オブジェクト API 名
     * @param recordFilter 固定ルールの抽出条件
     * @param columns 確定済みの識別項目
     * @return 対象レコードのカーソル
     */
    public Database.QueryLocator records(String objectName, String recordFilter, String columns) {
        return Database.getQueryLocatorWithBinds('SELECT ' + columns + ' FROM ' + objectName + recordFilter, new Map<String, Object>(), AccessLevel.SYSTEM_MODE);
    }

    /**
     * 標準ジョブによるロールバックの確認
     * @param jobId 実行中のジョブ ID
     * @return 終了処理中の標準ジョブ
     */
    public AsyncApexJob getJob(Id jobId) {
        return [
            SELECT
                 NumberOfErrors
                ,CreatedById
            FROM
                AsyncApexJob
            WHERE
                Id =: jobId
            WITH USER_MODE
            LIMIT 1
        ];
    }
}