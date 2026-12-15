/**
 * 取引先一括削除バッチ
 */
public with sharing class AccountDeleteBatchSelector {

    /**
     * 参照可能な取引先の削除カーソル
     * @return 個人取引先を含むQueryLocator
     */
    public Database.QueryLocator getAccounts() {
        // 種別で絞らず、共有と参照権限を適用してIDのみを取得
        return Database.getQueryLocatorWithBinds(
            'SELECT' +
            ' Id ' +
            'FROM' +
            ' Account',
            new Map<String, Object>(),
            AccessLevel.USER_MODE
        );
    }

    /**
     * 開始拒否時の空カーソル
     * @return Accountを一切含まないQueryLocator
     */
    public Database.QueryLocator getNoAccounts() {
        // 権限不足でも空の結果で終了できるよう固定の不一致条件だけをシステムモードで実行
        return Database.getQueryLocatorWithBinds(
            'SELECT' +
            ' Id ' +
            'FROM' +
            ' Account ' +
            'WHERE' +
            ' Id = null',
            new Map<String, Object>(),
            AccessLevel.SYSTEM_MODE
        );
    }

    /**
     * 通知対象ジョブの取得
     * @param jobId 実行コンテキストのジョブID
     * @return 指定 ID のバッチジョブ 1 件。該当しなければ空リスト
     */
    public List<AsyncApexJob> getJobs(Id jobId) {
        return [
            SELECT
                 Id
                ,Status
                ,NumberOfErrors
            FROM
                AsyncApexJob
            WHERE
                Id =: jobId
            AND
                ApexClass.Name = 'AccountDeleteBatch'
            AND
                JobType = 'BatchApex'
            WITH SYSTEM_MODE
            LIMIT 1
        ];
    }

    /**
     * 開始時に他の削除ジョブを取得
     * @param currentJobId 開始時に除外する自身のID
     * @return 実行中の同機能ジョブ、最大一件
     */
    public List<AsyncApexJob> getOtherActiveJobs(Id currentJobId) {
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
                Id !=: currentJobId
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