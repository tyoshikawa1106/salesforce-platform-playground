/**
 * ログイン履歴エクスプローラー画面
 */
public with sharing class LoginHistoryExplorerSelector {

    /**
     * 実行ユーザーの実効権限
     * @return 現在のユーザーに適用される権限。
     */
    public List<UserPermissionAccess> getPermissions() {
        return [
            SELECT
                 PermissionsMonitorLoginHistory
                ,PermissionsManageUsers
            FROM
                UserPermissionAccess
            WITH USER_MODE
            LIMIT 1
        ];
    }

    /**
     * 履歴に含まれるユーザーの一括取得
     * @param ids ページに含まれるユーザー ID。
     * @return 参照可能なユーザーの ID・氏名・ログイン名。対象 ID がなければ空リスト
     */
    public List<User> getUsers(Set<Id> ids) {
        if (ids == null || ids.isEmpty()) {
            return new List<User>();
        }
        return [
            SELECT
                 Id
                ,Name
                ,Username
            FROM
                User
            WHERE
                Id IN: ids
            WITH USER_MODE
        ];
    }

    /**
     * ログイン履歴エクスプローラー画面
     */
    private class QueryFilter {

        public String clause;
        public Map<String, Object> binds;
        /**
         * 検証済み条件の SOQL バインド値
         * @param criteria サービスで検証した検索条件。
         */
        public QueryFilter(LoginHistoryExplorerService.Criteria criteria) {
            this.binds = new Map<String, Object>{ 'endAt' => criteria.endAt };
            List<String> terms = new List<String>{ 'LoginTime < :endAt' };
            if (criteria.startAt != null) {
                terms.add('LoginTime >= :startAt');
                this.binds.put('startAt', criteria.startAt);
            }
            if (criteria.recordId != null) {
                terms.add('Id = :recordId');
                this.binds.put('recordId', criteria.recordId);
            }
            if (criteria.userId != null) {
                terms.add('UserId = :userId');
                this.binds.put('userId', criteria.userId);
            }
            if (String.isNotBlank(criteria.loginType)) {
                terms.add('LoginType = :loginType');
                this.binds.put('loginType', criteria.loginType);
            }
            if (String.isNotBlank(criteria.sourceIp)) {
                // IPは一覧・件数・検索結果CSVの共通条件
                terms.add('SourceIp = :sourceIp');
                // 入力された接続元IPを検索値としてバインド
                this.binds.put('sourceIp', criteria.sourceIp);
            }
            if (criteria.nextId != null) {
                terms.add('(LoginTime < :nextTime OR (LoginTime = :nextTime AND Id < :nextId))');
                this.binds.put('nextId', criteria.nextId);
                this.binds.put('nextTime', criteria.nextTime);
            }
            this.clause = ' FROM' +
                ' LoginHistory ' +
                'WHERE ' +
                String.join(terms, ' AND ');
        }
    }

    /**
     * 日時・ID 降順のログイン履歴
     * @param criteria 確定した検索条件。
     * @param fetchSize 先読みを含む最大取得数
     * @param fieldNames Serviceで参照権限を確認した履歴項目のAPI名
     * @return 参照可能な各項目を含む履歴。
     */
    public List<LoginHistory> getRecords(LoginHistoryExplorerService.Criteria criteria, Integer fetchSize, Set<String> fieldNames) {
        // 参照可能な項目がない場合は照会を省略
        if (fieldNames == null || fieldNames.isEmpty()) {
            // 非公開の項目を補わず空の履歴を返却
            return new List<LoginHistory>();
        }
        // 確定済みの期間と検索条件をバインド
        QueryFilter filter = new QueryFilter(criteria);
        // 画面とCSVが使用できる項目に照会を限定
        String fields = String.join(new List<String>(fieldNames), ', ');
        filter.binds.put('fetchSize', fetchSize);
        return Database.queryWithBinds('SELECT ' + fields + filter.clause + ' ORDER BY LoginTime DESC' +
            ', Id DESC ' +
            'LIMIT :fetchSize', filter.binds, AccessLevel.USER_MODE);
    }

    /**
     * 検索結果 CSV の対象件数
     * @param criteria 検索時点の条件。
     * @return 一致した履歴数。
     */
    public Integer countRecords(LoginHistoryExplorerService.Criteria criteria) {
        QueryFilter filter = new QueryFilter(criteria);
        return Database.countQueryWithBinds('SELECT' +
            ' COUNT()' + filter.clause, filter.binds, AccessLevel.USER_MODE);
    }
}