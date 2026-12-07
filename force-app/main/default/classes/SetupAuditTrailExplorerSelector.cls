/**
 * 設定変更履歴エクスプローラー画面
 */
public with sharing class SetupAuditTrailExplorerSelector {
    private static final String DETAIL_FIELDS = 'Id, CreatedDate, CreatedBy.Username, ResponsibleNamespacePrefix, Action, Display, Section, DelegateUser, CreatedById, SystemModstamp, CreatedByContext, CreatedByIssuer';
    private static final String OPTION_FIELDS = 'Id, CreatedDate, Action, ResponsibleNamespacePrefix, DelegateUser';
    private static final String LOOKUP_FIELDS = OPTION_FIELDS + ', CreatedById' +
        ', CreatedBy.Name' +
        ', CreatedBy.Username';

    /**
     * 実行ユーザーの履歴参照権限
     * @return 現在のセッションに適用される権限
     */
    public static List<UserPermissionAccess> getPermissions() {
        try {
            // 権限の付与元を問わず、現在のユーザーに対する実効値を取得
            return [
                SELECT
                     PermissionsViewSetupAuditTrail
                FROM
                    UserPermissionAccess
                WITH USER_MODE
                LIMIT 1
            ];
        } catch (QueryException error) {
            // 照会できない場合は権限未確認として扱う
            return new List<UserPermissionAccess>();
        }
    }

    /**
     * 設定変更履歴エクスプローラー画面
     */
    public virtual class Criteria {
        public Id userId;
        public List<Id> recordIds;
        public String action;
        public String namespacePrefix;
        public String delegateUser;
        public Id nextId;
        public Datetime nextTime;
        public Datetime startAt;
        public Datetime endAt;
    }

    /**
     * 代理ユーザーの表示名
     * @param usernames ページに含まれる代理ユーザーのログイン名。
     * @return 小文字のログイン名をキーにした氏名。
     */
    public static Map<String, String> selectDelegateNames(Set<String> usernames) {
        Map<String, String> names = new Map<String, String>();
        if (!usernames.isEmpty()) {
            for (User delegate : [
                SELECT
                     Username
                    ,Name
                FROM
                    User
                WHERE
                    Username IN: usernames
                WITH USER_MODE
            ]) {
                names.put(delegate.Username.toLowerCase(), delegate.Name);
            }
        }
        return names;
    }

    /**
     * 監査履歴の取得項目の用途
     */
    public enum Projection { DETAIL, CHART, OPTIONS, MATCH_INDEX }

    /**
     * 検索条件に一致する件数
     * @param criteria 取得範囲と絞り込み条件。
     * @return 条件に一致する件数。
     */
    public static Integer countMatches(Criteria criteria) {
        Map<String, Object> binds = new Map<String, Object>{ 'endAt' => criteria.endAt };
        String whereClause = filters(criteria, binds);
        return Database.countQueryWithBinds('SELECT' +
            ' COUNT() ' +
            'FROM' +
            ' SetupAuditTrail' + whereClause, binds, AccessLevel.USER_MODE);
    }

    /**
     * カーソルより前の履歴ページ
     * @param criteria 取得範囲、絞り込み条件、ページ境界。
     * @param fieldSet 用途に応じて取得する項目。
     * @param sizeLimit ページに含める最大件数。
     * @return 指定条件の履歴レコード。
     */
    public static List<SetupAuditTrail> selectPage(Criteria criteria, Projection fieldSet, Integer sizeLimit) {
        // 条件値はすべてバインド変数で渡す
        Map<String, Object> binds = new Map<String, Object>{ 'endAt' => criteria.endAt, 'sizeLimit' => sizeLimit };
        // 画面で必要なページを一括取得
        return Database.queryWithBinds(pageQuery(criteria, fieldSet, binds), binds, AccessLevel.USER_MODE);
    }

    /**
     * 監査履歴のページ取得用クエリ
     * @param criteria 確定済みの検索条件
     * @param fieldSet 取得対象の項目一覧
     * @param binds 検索条件に対応するバインド値
     * @return 監査履歴のページ取得用クエリ
     */
    private static String pageQuery(Criteria criteria, Projection fieldSet, Map<String, Object> binds) {
        String fields = DETAIL_FIELDS;
        if (fieldSet == Projection.CHART || fieldSet == Projection.OPTIONS) {
            fields = LOOKUP_FIELDS + ', Section';
        }
        if (fieldSet == Projection.MATCH_INDEX) {
            fields = 'Id, CreatedDate, Section';
        }
        String query = 'SELECT ' +
            fields +
            ' FROM' +
            ' SetupAuditTrail' + filters(criteria, binds);
        if (criteria.nextId != null && criteria.nextTime != null) {
            query += ' AND' +
                ' (CreatedDate < :nextTime ' +
                'OR' +
                ' (CreatedDate = :nextTime ' +
                'AND' +
                ' Id < :nextId))';
            binds.put('nextId', criteria.nextId);
            binds.put('nextTime', criteria.nextTime);
        }
        // 同一日時の履歴も一意に並べて境界の直後から継続
        return query +
            ' ORDER BY CreatedDate DESC' +
            ', Id DESC ' +
            'LIMIT :sizeLimit';
    }

    /**
     * 監査履歴の検索条件の組み立て
     * @param criteria 確定済みの検索条件
     * @param binds 検索条件に対応するバインド値
     * @return 監査履歴の検索条件
     */
    private static String filters(Criteria criteria, Map<String, Object> binds) {
        String query = ' WHERE' +
            ' CreatedDate < :endAt';
        if (criteria.startAt != null) {
            query += ' AND' +
                ' CreatedDate >= :startAt';
            binds.put('startAt', criteria.startAt);
        }
        if (criteria.recordIds != null) {
            query += ' AND' +
                ' Id IN :recordIds';
            binds.put('recordIds', criteria.recordIds);
        } else if (criteria.userId != null) {
            query += ' AND' +
                ' CreatedById = :userId';
            binds.put('userId', criteria.userId);
        }
        if (String.isNotBlank(criteria.action)) {
            query += ' AND' +
                ' Action = :action';
            binds.put('action', criteria.action);
        }
        if (String.isNotBlank(criteria.namespacePrefix)) {
            query += ' AND' +
                ' ResponsibleNamespacePrefix = :namespacePrefix';
            binds.put('namespacePrefix', criteria.namespacePrefix);
        }
        if (String.isNotBlank(criteria.delegateUser)) {
            query += ' AND' +
                ' DelegateUser = :delegateUser';
            binds.put('delegateUser', criteria.delegateUser);
        }
        return query;
    }
}