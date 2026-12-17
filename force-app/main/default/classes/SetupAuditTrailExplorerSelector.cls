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
    public List<UserPermissionAccess> getPermissions() {
        // 権限の付与元を問わず、現在のユーザーに対する実効値を取得
        return [
            SELECT
                 PermissionsViewSetupAuditTrail
            FROM
                UserPermissionAccess
            WITH USER_MODE
            LIMIT 1
        ];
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
    public List<User> selectDelegates(Set<String> usernames) {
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
    public Integer countMatches(Criteria criteria) {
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
    public List<SetupAuditTrail> selectPage(Criteria criteria, Projection fieldSet, Integer sizeLimit) {
        // 一覧とCSVで同じ期間・絞り込み・再開位置を適用
        Map<String, Object> binds = buildPageBinds(criteria, sizeLimit);
        // 表示に必要な項目だけを一括取得
        return Database.queryWithBinds(buildPageQuery(criteria, fieldSet), binds, AccessLevel.USER_MODE);
    }

    /**
     * CSVの明細を先読み行まで一度の照会で取得
     * @param criteria 一覧と共通の検索条件と前ページ末尾の日時・ID
     * @param sizeLimit 先読みを含む最大取得件数
     * @return 大きな本文をまとめて保持せずに順次読み取れる照会結果
     */
    public Database.QueryLocator selectCsvRows(Criteria criteria, Integer sizeLimit) {
        // 出力列と履歴の並び順を一覧に合わせる
        String query = buildPageQuery(criteria, Projection.DETAIL);
        // 取得を再開する場合だけ日時とIDを指定
        Map<String, Object> binds = buildPageBinds(criteria, sizeLimit);
        // 実行ユーザーから見える履歴だけを出力対象にする
        return Database.getQueryLocatorWithBinds(query, binds, AccessLevel.USER_MODE);
    }

    /**
     * 再開位置と先読みを含めた取得範囲
     * @param criteria 一覧またはCSVの検索条件
     * @param sizeLimit 取得件数の上限
     * @return 履歴ページのSOQLに渡すバインド値
     */
    private static Map<String, Object> buildPageBinds(Criteria criteria, Integer sizeLimit) {
        // 件数照会と同じ絞り込み条件を適用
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
        // 呼び出し元の検索条件は変更しない
        return binds;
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