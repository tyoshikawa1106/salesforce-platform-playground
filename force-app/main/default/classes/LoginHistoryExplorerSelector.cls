/** ログイン履歴と表示用ユーザー情報を実行ユーザーの権限で照会する。 */
public with sharing class LoginHistoryExplorerSelector {
    /** 付与元を問わず実効権限を取得する。
     * @return 現在のユーザーに適用される権限。
     */
    public List<UserPermissionAccess> getPermissions() {
        return [SELECT PermissionsMonitorLoginHistory, PermissionsManageUsers FROM UserPermissionAccess WITH USER_MODE LIMIT 1];
    }

    /** 履歴の対象ユーザーを一括取得する。
     * @param ids ページに含まれるユーザー ID。
     * @return 参照できるユーザーのログイン名。
     */
    public List<User> getUsers(Set<Id> ids) {
        if (ids == null || ids.isEmpty()) {
            return new List<User>();
        }
        return [SELECT Id, Username FROM User WHERE Id IN :ids WITH USER_MODE];
    }

    /** 件数と明細で同一の絞り込みを適用する。 */
    private class QueryFilter {
        public String clause;
        public Map<String, Object> binds;
        /** 検証済みの期間と検索値から bind 条件を作る。
         * @param criteria サービスで検証した検索条件。
         */
        public QueryFilter(LoginHistoryExplorerService.Criteria criteria) {
            this.binds = new Map<String, Object>{ 'endAt' => criteria.endAt };
            List<String> terms = new List<String>{ 'LoginTime < :endAt' };
            if (criteria.startAt != null) {
                terms.add('LoginTime >= :startAt');
                this.binds.put('startAt', criteria.startAt);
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
                this.binds.put('sourceIp', criteria.sourceIp.trim());
            }
            if (criteria.nextId != null) {
                terms.add('(LoginTime < :nextTime OR (LoginTime = :nextTime AND Id < :nextId))');
                this.binds.put('nextId', criteria.nextId);
                this.binds.put('nextTime', criteria.nextTime);
            }
            this.clause = ' FROM LoginHistory WHERE ' + String.join(terms, ' AND ');
        }
    }

    /** イベント索引の日時降順・識別子昇順で続きから照合対象を読む
     * @param criteria 月または日と前ページの境界
     * @param fetchSize 先読みを含む取得件数
     * @return キー照合に必要な項目だけを含むイベント
     */
    public List<SObject> getEvents(LoginHistoryExplorerService.Criteria criteria, Integer fetchSize) {
        // LoginEvent が利用可能な組織だけで、利用者の権限で照会する
        String fields = 'SELECT UserId, LoginHistoryId, LoginKey, SessionKey, EventDate, EventIdentifier, SourceIp, Username, Status, Application, Browser, Platform, Country FROM LoginEvent WHERE ';
        String order = ' ORDER BY EventDate DESC, EventIdentifier ASC LIMIT :remaining';
        Map<String, Object> binds = new Map<String, Object>{'startAt'=>criteria.startAt, 'endAt'=>criteria.endAt, 'remaining'=>fetchSize};
        List<SObject> rows = new List<SObject>();
        // 日時範囲と識別子の範囲を混ぜず、同時刻の残りを先に取得する
        if (criteria.startAt >= criteria.endAt) {
            return rows;
        }
        if (criteria.eventFilter.eventTime != null) {
            binds.put('endAt', criteria.eventFilter.eventTime);
            binds.put('identifier', criteria.eventFilter.eventIdentifier);
            rows = Database.queryWithBinds(fields + 'EventDate = :endAt AND EventIdentifier > :identifier' + order, binds, AccessLevel.USER_MODE);
        }
        // 残りの枠には、境界より古いイベントだけを取得する
        if (rows.size() < fetchSize) {
            binds.put('remaining', fetchSize - rows.size());
            rows.addAll(Database.queryWithBinds(fields + 'EventDate >= :startAt AND EventDate < :endAt' + order, binds, AccessLevel.USER_MODE));
        }
        return rows;
    }

    /** 履歴本体から参照できる列を、明細の照会・一覧・CSV のすべてに使う。
     * @return 項目API名と実行ユーザーの言語のラベル。
     */
    public Map<String, String> getFieldLabels() {
        Map<String, String> labels = new Map<String, String>();
        for (Schema.SObjectField field : LoginHistory.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).fields.getMap().values()) {
            Schema.DescribeFieldResult definition = field.getDescribe();
            if (definition.isAccessible()) {
                labels.put(definition.getName(), definition.getLabel());
            }
        }
        return labels;
    }

    /** 月内または全期間の履歴を日時・ID降順で取得する。
     * @param criteria 確定した検索条件。
     * @param fetchSize 先読みを含む最大取得数。
     * @return 分析時は集計対象項目だけの履歴。
     */
    public List<LoginHistory> getRecords(LoginHistoryExplorerService.Criteria criteria, Integer fetchSize) {
        QueryFilter filter = new QueryFilter(criteria);
        String fields = 'Id, LoginTime, UserId, LoginType, Status';
        if (criteria.analysis != true) {
            fields = String.join(new List<String>(getFieldLabels().keySet()), ', ');
        } else if (!criteria.historyTerms().isEmpty()) {
            fields += ', Application, Browser, Platform';
        }
        filter.binds.put('fetchSize', fetchSize);
        return Database.queryWithBinds('SELECT ' + fields + filter.clause + ' ORDER BY LoginTime DESC, Id DESC LIMIT :fetchSize', filter.binds, AccessLevel.USER_MODE);
    }

    /** 検索結果 CSV の確認件数を取得する。
     * @param criteria 検索時点の条件。
     * @return 一致した履歴数。
     */
    public Integer countRecords(LoginHistoryExplorerService.Criteria criteria) {
        QueryFilter filter = new QueryFilter(criteria);
        return Database.countQueryWithBinds('SELECT COUNT()' + filter.clause, filter.binds, AccessLevel.USER_MODE);
    }
}
