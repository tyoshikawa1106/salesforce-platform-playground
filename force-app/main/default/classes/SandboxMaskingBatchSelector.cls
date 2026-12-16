/**
 * Sandboxマスキングバッチ
 */
public with sharing class SandboxMaskingBatchSelector {

    /**
     * マスキング対象レコードのカーソル
     * @param objectName 対象オブジェクト API 名
     * @param recordFilter 固定ルールの抽出条件
     * @param columns 確定済みの識別項目
     * @return 対象レコードのカーソル
     */
    public Database.QueryLocator selectRecords(String objectName, String recordFilter, String columns) {
        // 検証済みの対象と固定の抽出条件でバッチの処理範囲を確定
        return Database.getQueryLocatorWithBinds('SELECT ' + columns + ' FROM ' + objectName + recordFilter, new Map<String, Object>(), AccessLevel.SYSTEM_MODE);
    }

    /**
     * マスキング終了時の実行者とスコープエラー件数の照会
     * @param jobId 実行中のジョブ ID
     * @return 終了処理中のジョブ、参照できない場合は空のリスト
     */
    public List<AsyncApexJob> selectJobs(Id jobId) {
        // ジョブを特定できない場合は照会を省略
        if (jobId == null) {
            // 未取得の場合の扱いは終了処理側で判定
            return new List<AsyncApexJob>();
        }
        // 終了通知に必要な実行者とエラー件数を取得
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