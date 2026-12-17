/**
 * テストデータ削除バッチ
 */
public with sharing class TestDataDeleteBatchSelector {
    /**
     * 削除の環境判定に必要な組織情報
     * @return 組織種別とScratchの有効期限
     */
    public List<Organization> getOrganizations() {
        // 利用者の設定参照権限に依存せず組織種別を取得
        return [
            SELECT
                 IsSandbox
                ,OrganizationType
                ,TrialExpirationDate
            FROM
                Organization
            WITH SYSTEM_MODE
            LIMIT 1
        ];
    }

    /**
     * 実行ユーザーの実効権限
     * @return 合成済み実効権限
     */
    public List<UserPermissionAccess> getPermissions() {
        // プロファイル・権限セット・グループの合成結果を使用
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
     * 任意オブジェクトが存在しないステージを終了処理へ進める空カーソル
     * @return 対象レコードを含まないQueryLocator
     */
    public Database.QueryLocator getEmptyRecords() {
        // 常に存在する標準オブジェクトを使用し、既存レコードは一切取得しない
        return Database.getQueryLocator([
            SELECT
                 Id
            FROM
                Account
            WHERE
                Id = null
            WITH USER_MODE
        ]);
    }

    /**
     * 検証済みオブジェクトの全件取得
     * @param objectName Serviceで検証済みのAPI名
     * @param recordFilter Serviceで検証済みのレコード抽出条件
     * @return 削除対象のカーソル
     */
    public Database.QueryLocator getRecords(String objectName, String recordFilter) {
        // Contactの個人取引先分はAccount削除に連動させ、アーカイブ済み活動も含める
        String query = 'SELECT' +
            ' Id ' +
            'FROM ' +
            objectName +
            ' WHERE ' +
            recordFilter +
            ' ALL ROWS';
        return Database.getQueryLocatorWithBinds(query, new Map<String, Object>(), AccessLevel.USER_MODE);
    }

    /**
     * 現在の削除ジョブ
     * @param jobId バッチコンテキストのID
     * @return 対象ジョブ
     */
    public List<AsyncApexJob> getJob(Id jobId) {
        // 標準ジョブの未処理例外をfinishで確認
        return [
            SELECT
                 Id
                ,NumberOfErrors
            FROM
                AsyncApexJob
            WHERE
                Id =: jobId
            AND
                ApexClass.Name = 'TestDataDeleteBatch'
            WITH SYSTEM_MODE
        ];
    }

    /**
     * 競合する削除ジョブ
     * @param jobId 現在のジョブID
     * @return 他の実行中ジョブ
     */
    public List<AsyncApexJob> getOtherActiveJobs(Id jobId) {
        // startでの再判定により受付直後の同時起動も削除前に拒否
        return [
            SELECT
                 Id
            FROM
                AsyncApexJob
            WHERE
                ApexClass.Name = 'TestDataDeleteBatch'
            AND
                JobType = 'BatchApex'
            AND
                Id !=: jobId
            AND
                Status IN ('Holding', 'Queued', 'Preparing', 'Processing')
            WITH SYSTEM_MODE
            LIMIT 1
        ];
    }

    /**
     * 削除後の残件数
     * @param objectName Serviceで検証済みのAPI名
     * @param recordFilter Serviceで検証済みのレコード抽出条件
     * @return 未削除件数
     */
    public Integer getRemaining(String objectName, String recordFilter) {
        // 個人取引先のContactは親削除前の停止条件から除く
        String query = 'SELECT' +
            ' COUNT() ' +
            'FROM ' +
            objectName +
            ' WHERE ' +
            recordFilter +
            ' ALL ROWS';
        return Database.countQueryWithBinds(query, new Map<String, Object>(), AccessLevel.USER_MODE);
    }
}