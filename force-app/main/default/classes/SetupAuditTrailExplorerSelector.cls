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
        } catch (QueryException e) {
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
     * 代理ユーザーの氏名の照会
     * @param usernames 履歴に含まれるログイン名
     * @return 参照できる代理ユーザー、未指定の場合は空の一覧
     */
    public static List<User> selectDelegates(Set<String> usernames) {
        // 代理操作のないページでは照会を省略
        if (usernames == null || usernames.isEmpty()) {
            // 候補を全ユーザーに拡大しない
            return new List<User>();
        }
        // 履歴のログイン名に一致するユーザーの表示項目だけを取得
        return [SELECT Username, Name FROM User WHERE Username IN :usernames WITH USER_MODE];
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
        Map<String, Object> binds = buildFilterBinds(criteria);
        // 選択された絞り込み条件とバインド値を対応付ける
        String whereClause = buildFilters(criteria);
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
        Map<String, Object> binds = buildFilterBinds(criteria);
        // 画面ごとの取得上限を照会に適用
        binds.put('sizeLimit', sizeLimit);
        // 日時とIDがそろった場合だけ続きから取得
        if (criteria.nextId != null && criteria.nextTime != null) {
            // 同じ日時の履歴をIDで区別
            binds.put('nextId', criteria.nextId);
            // 直前ページの最終日時を境界に指定
            binds.put('nextTime', criteria.nextTime);
        }
        // 画面で必要なページを一括取得
        return Database.queryWithBinds(buildPageQuery(criteria, fieldSet), binds, AccessLevel.USER_MODE);
    }

    /**
     * 監査履歴のページ取得用クエリ
     * @param criteria 確定済みの検索条件
     * @param fieldSet 取得対象の項目一覧
     * @return 監査履歴のページ取得用クエリ
     */
    private static String buildPageQuery(Criteria criteria, Projection fieldSet) {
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
            ' SetupAuditTrail' + buildFilters(criteria);
        if (criteria.nextId != null && criteria.nextTime != null) {
            query += ' AND' +
                ' (CreatedDate < :nextTime ' +
                'OR' +
                ' (CreatedDate = :nextTime ' +
                'AND' +
                ' Id < :nextId))';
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
     * @return 監査履歴の検索条件
     */
    private static String buildFilters(Criteria criteria) {
        String query = ' WHERE' +
            ' CreatedDate < :endAt';
        if (criteria.startAt != null) {
            query += ' AND' +
                ' CreatedDate >= :startAt';
        }
        if (criteria.recordIds != null) {
            query += ' AND' +
                ' Id IN :recordIds';
        } else if (criteria.userId != null) {
            query += ' AND' +
                ' CreatedById = :userId';
        }
        if (String.isNotBlank(criteria.action)) {
            query += ' AND' +
                ' Action = :action';
        }
        if (String.isNotBlank(criteria.namespacePrefix)) {
            query += ' AND' +
                ' ResponsibleNamespacePrefix = :namespacePrefix';
        }
        if (String.isNotBlank(criteria.delegateUser)) {
            query += ' AND' +
                ' DelegateUser = :delegateUser';
        }
        return query;
    }

    /**
     * 件数と明細に共通の検索値
     * @param criteria 検証済みの検索条件
     * @return SOQLの変数名別の検索値
     */
    private static Map<String, Object> buildFilterBinds(Criteria criteria) {
        // 照会に使う条件名と値を対応付け
        return new Map<String, Object>{
            'endAt' => criteria.endAt, 'startAt' => criteria.startAt,
            'recordIds' => criteria.recordIds, 'userId' => criteria.userId,
            'action' => criteria.action, 'namespacePrefix' => criteria.namespacePrefix,
            'delegateUser' => criteria.delegateUser
        };
    }
}