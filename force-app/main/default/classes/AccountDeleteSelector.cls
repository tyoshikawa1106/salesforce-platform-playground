/**
 * 取引先一括削除画面
 */
public with sharing class AccountDeleteSelector {

    /**
     * 追跡中または最新の削除ジョブの取得
     * @param jobId 追跡対象のジョブID、未指定時は最新ジョブ
     * @return 条件に一致する自身のジョブ、最大一件
     */
    public List<AsyncApexJob> getJobs(Id jobId) {
        return getJobsForUser(jobId, UserInfo.getUserId());
    }

    /**
     * 実行者と追跡対象を指定した取引先削除ジョブの検索
     * @param jobId 追跡対象のジョブID。未指定時は最新ジョブ
     * @param requestedBy ジョブの実行者ID
     * @return 指定した実行者のジョブ、最大一件
     */
    @TestVisible
    private List<AsyncApexJob> getJobsForUser(Id jobId, Id requestedBy) {
        // 指定IDの有無にかかわらず実行者とバッチ種別を限定
        Map<String, Object> binds = new Map<String, Object>{ 'requestedBy' => requestedBy };
        String query = 'SELECT' +
            ' Id' +
            ', Status' +
            ', NumberOfErrors ' +
            'FROM' +
            ' AsyncApexJob' +
            ' WHERE' +
            ' CreatedById = :requestedBy ' +
            'AND' +
            ' ApexClass.Name = \'AccountDeleteBatch\' ' +
            'AND' +
            ' JobType = \'BatchApex\'';
        // 追跡中は新しいジョブが作成されても検索対象を変えない
        if (jobId != null) {
            query += ' AND' +
                ' Id = :jobId';
            binds.put('jobId', jobId);
        }
        // ID未指定の初回表示では最新一件を選ぶ
        query += ' ORDER BY CreatedDate DESC' +
            ', Id DESC ' +
            'LIMIT 1';
        return Database.queryWithBinds(query, binds, AccessLevel.SYSTEM_MODE);
    }

    /**
     * 共有範囲が異なる利用者の受付を同じ取引先で直列化するためのロック専用検索。
     * 実行権限の確認後に呼び出し、取引先の情報は返さない。
     */
    public without sharing class AcceptanceLock {
        /**
         * 受付処理中の取引先のロック
         * @return 先頭行が存在しないか、取得した行をロックできた場合はtrue
         */
        public Boolean acquire() {
            // FOR UPDATEと並び替えは併用できないため先に対象を特定
            List<Account> candidates = [
                SELECT Id
                FROM Account
                WITH SYSTEM_MODE
                ORDER BY Id
                LIMIT 1
            ];
            // 組織に取引先がないときも従来のジョブ確認と0件通知を維持
            if (candidates.isEmpty()) {
                return true;
            }
            // 先頭行が削除された場合にも別の行で受付を続行しない
            List<Account> locks = [
                SELECT Id
                FROM Account
                WHERE Id IN: candidates
                WITH SYSTEM_MODE
                FOR UPDATE
            ];
            return !locks.isEmpty();
        }
    }

    /**
     * 受付済みジョブの重複確認
     * @return 実行中の同機能ジョブ、最大一件
     */
    public List<AsyncApexJob> getActiveJobs() {
        // 他ユーザーのジョブ情報は画面へ公開せず重複判定のみに使用
        return [
            SELECT
                 Id
            FROM
                AsyncApexJob
            WHERE
                ApexClass.Name = 'AccountDeleteBatch'
            AND
                JobType = 'BatchApex'
            AND
                Status IN ('Holding', 'Queued', 'Preparing', 'Processing')
            WITH SYSTEM_MODE
            LIMIT 1
        ];
    }

    /**
     * 「すべてのデータの編集」の確認
     * @return 実行者が実効権限を持つ場合のみtrue
     */
    public static Boolean canModifyAllData() {
        List<UserPermissionAccess> permissions = [
            SELECT PermissionsModifyAllData
            FROM UserPermissionAccess
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return permissions.size() == 1 && permissions[0].PermissionsModifyAllData == true;
    }
}