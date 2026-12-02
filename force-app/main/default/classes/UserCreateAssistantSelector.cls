/**
 * ユーザー作成と保存対象の照会
 */
public with sharing class UserCreateAssistantSelector {
    // 表示・保存の同じトランザクション内ではプロファイルを再照会しない
    private Set<Id> sourceProfileIds;

    /**
     * 設定参照・ユーザー管理の実効権限
     * @return 設定の参照権限とユーザー管理権限。照会に失敗した場合は空リスト
     */
    public List<UserPermissionAccess> getPermissions() {
        try {
            return [
                SELECT
                     PermissionsViewSetup
                    ,PermissionsManageUsers
                FROM
                    UserPermissionAccess
                WITH USER_MODE
                LIMIT 1
            ];
        } catch (QueryException e) {
            // 照会できない場合も、取得結果がない場合と同じ権限取得エラーを表示
            return new List<UserPermissionAccess>();
        }
    }

    /**
     * 社内ユーザーのプロファイル
     * @return 標準ユーザーと社内 Chatter Free のプロファイル ID
     */
    public Set<Id> getSourceProfileIds() {
        // CsnOnly には社外向けの Chatter External も含まれるためライセンスを照合
        if (sourceProfileIds == null) {
            List<Profile> profiles = [
                SELECT
                     Id
                FROM
                    Profile
                WHERE
                    UserType = 'Standard'
                OR
                    (UserType = 'CsnOnly'
                AND
                    UserLicense.LicenseDefinitionKey = 'CSN_User')
                WITH USER_MODE
            ];
            sourceProfileIds = new Map<Id, Profile>(profiles).keySet();
        }
        return sourceProfileIds;
    }

    /**
     * 表示対象のユーザー
     * @param sourceId コピー元に選択したユーザーの ID
     * @param queryFields Service が Describe で確認した表示項目・参照先項目
     * @return 指定した表示項目を持つコピー元ユーザー 1 件。候補に該当しなければ空リスト
     */
    public List<User> getUsers(Id sourceId, List<String> queryFields) {
        // 検索対象が定まらない場合は照会を行わない
        if (sourceId == null || queryFields == null || queryFields.isEmpty()) {
            return new List<User>();
        }
        // 項目はサーバーで決定し、レコードIDをバインド
        String query = 'SELECT ' +
            String.join(queryFields, ',') +
            ' FROM' +
            ' User ' +
            'WHERE' +
            ' Id = :sourceId ' +
            'AND' +
            ' ContactId = null ' +
            'AND' +
            ' ProfileId IN :profiles ' +
            'LIMIT 1';
        // 利用者の参照可能範囲に絞って取得
        return Database.queryWithBinds(query, new Map<String, Object>{ 'sourceId' => sourceId, 'profiles' => getSourceProfileIds() }, AccessLevel.USER_MODE);
    }

    /**
     * コピー元の固定項目の再取得
     * @param sourceId コピー元に選択したユーザーの ID
     * @return 保存前に確認するコピー元の ID・プロファイル・ロール・取引先責任者 ID。該当しなければ空リスト
     */
    public List<User> getSourceForSave(Id sourceId) {
        // 表示時と同じ社内ユーザー条件で最新の固定値を取得
        return getUsers(sourceId, new List<String>{ 'Id', 'ProfileId', 'UserRoleId', 'ContactId' });
    }

    /**
     * ライセンス不足時のユーザー名照合
     * @param username 作成しようとしたユーザー名
     * @return 実行者から参照できる使用中のユーザー名なら true
     */
    public Boolean isUsernameInUse(String username) {
        // 無効なユーザーの名前も再利用できないため、有効状態では絞らない
        List<User> matches = [
            SELECT
                 Id
            FROM
                User
            WHERE
                Username =: username
            WITH USER_MODE
            LIMIT 1
        ];
        return !matches.isEmpty();
    }

    /**
     * 有効な権限セット・グループの直接割り当て
     * @param userId 割り当てを引き継ぐコピー元のユーザー ID
     * @return プロファイルに由来する権限を除いた割り当て
     */
    public List<PermissionSetAssignment> getAssignments(Id userId) {
        // 対象が未指定なら照会しない
        if (userId == null) {
            return new List<PermissionSetAssignment>();
        }
        // 失効済みの権限とプロファイル割り当ては引き継がない
        return [
            SELECT
                 PermissionSetId
                ,PermissionSetGroupId
                ,ExpirationDate
            FROM
                PermissionSetAssignment
            WHERE
                AssigneeId =: userId
            AND
                IsActive = TRUE
            AND
                IsRevoked = FALSE
            AND
                (PermissionSetGroupId != NULL
            OR
                PermissionSet.IsOwnedByProfile = FALSE)
            WITH USER_MODE
        ];
    }
}