/**
 * 汎用レコード検索画面
 */
public with sharing class ObjectRecordSearchSelector {
    /**
     * 初回と継続ページの検索カーソル
     *
     * @param searchQueryRequest 検索対象、検索語、ソート、ページングを持つ問い合わせ条件
     * @return 既存または利用者権限で新規作成したソート済み標準カーソル
     * @throws IllegalArgumentException 内部で組み立てた問い合わせ条件が契約を満たさない場合
     */
    public Database.PaginationCursor createPaginationCursor(
        ObjectRecordSearchQueryPlan.SearchQueryRequest searchQueryRequest
    ) {
        // 許可された検索条件だけで結果集合を作成
        ObjectRecordSearchQueryPlan.SearchQueryRequest request =
            ObjectRecordSearchQueryPlan.requireValidSearchQueryRequest(searchQueryRequest);
        // 継続取得では入力を書き換えず既存の結果集合を返却
        if (request.paginationCursor != null) {
            return request.paginationCursor;
        }
        // 検索語をバインドし、ページ位置はカーソルで指定
        Map<String, Object> bindValues = createSearchBindValues(request);
        // ソート済み結果集合の管理をSalesforceに委譲
        return Database.getPaginationCursorWithBinds(
            buildSearchSoql(request, bindValues),
            bindValues,
            AccessLevel.USER_MODE
        );
    }

    /**
     * 指定位置からのページ取得
     * @param request 検証済み検索条件と標準カーソル
     * @return 標準の取得結果、残件数がない場合はnull
     * @throws IllegalArgumentException 検証済み条件または取得用カーソルがない場合
     */
    public Database.CursorFetchResult searchRecords(ObjectRecordSearchQueryPlan.SearchQueryRequest request) {
        // 不正な識別子を含む内部要求を拒否
        ObjectRecordSearchQueryPlan.requireValidSearchQueryRequest(request);
        // カーソルの作成は入口で完了し、渡された条件を変更しない
        if (request.paginationCursor == null) {
            throw new IllegalArgumentException('ページ取得用のカーソルが必要です。');
        }
        // 0件と最終ページの範囲外をfetchPageへ渡さない
        Integer remaining = request.paginationCursor.getNumRecords() - request.startIndex;
        if (remaining <= 0) {
            return null;
        }
        // 削除済み行のスキップと次の取得位置は標準APIへ委譲
        return request.paginationCursor.fetchPage(request.startIndex, Math.min(request.fetchSize, remaining));
    }

    /**
     * ID による削除対象の取得
     *
     * @param objectApiName 対象オブジェクト API 参照名
     * @param recordIds 取得するレコード ID
     * @return 削除対象 SObject
     * @throws IllegalArgumentException 許可されていないオブジェクトが指定された場合
     */
    public List<SObject> getRecordsById(String objectApiName, Set<Id> recordIds) {
        // FROM 句に使うオブジェクトを固定カタログに限定
        Boolean isSupportedObject = ObjectMetricCatalog.hasObjectApiName(objectApiName);
        // 許可リスト外の識別子は ID の有無に関わらず拒否
        if (!isSupportedObject) {
            throw new IllegalArgumentException('削除対象に許可されていないオブジェクトが指定されています。');
        }
        // 削除対象 ID がない場合は SOQL を実行せず空結果へ短絡
        Boolean hasRecordIds = recordIds != null && !recordIds.isEmpty();
        // 検索条件未指定を 0 件取得として扱う
        if (!hasRecordIds) {
            return new List<SObject>();
        }
        // ID 条件と取得上限を SOQL 文字列から分離
        Map<String, Object> bindValues = new Map<String, Object>();
        // 削除要求された ID を取得条件として設定
        bindValues.put('recordIds', recordIds);
        // ID 件数より広い行を取得しないよう上限を設定
        bindValues.put('recordLimit', recordIds.size());
        // 個人取引先に連動する取引先責任者は直接削除できない
        String contactFilter =
            objectApiName == 'Contact' && hasPersonAccountField(objectApiName) ? ' AND IsPersonAccount = false' : '';
        // 許可済みオブジェクトと bind 名で削除対象取得 SOQL を組み立て
        String soql =
            'SELECT' +
            ' Id ' +
            'FROM ' +
            objectApiName +
            ' WHERE' +
            ' Id IN :recordIds' +
            contactFilter +
            ' LIMIT :recordLimit';
        // 画面利用者の権限で削除対象レコードだけを取得
        List<SObject> records = Database.queryWithBinds(soql, bindValues, AccessLevel.USER_MODE);
        // 取得した未加工レコードを Controller へ返却
        return records;
    }

    /**
     * 個人取引先の判定項目の有無
     * @param objectApiName 検索対象のオブジェクト
     * @return 個人取引先を判別できる取引先または取引先責任者の場合にtrue
     */
    private Boolean hasPersonAccountField(String objectApiName) {
        if (objectApiName != 'Account' && objectApiName != 'Contact') {
            return false;
        }
        // 未有効の組織では標準項目を参照しない
        Schema.SObjectType objectType = objectApiName == 'Account' ? Account.SObjectType : Contact.SObjectType;
        return objectType.getDescribe(SObjectDescribeOptions.DEFERRED).fields.getMap().containsKey('IsPersonAccount');
    }

    /**
     * 検索条件のバインド値の組み立て
     * @param request 操作要求と対象条件
     * @return 検索条件のバインド値
     */
    private Map<String, Object> createSearchBindValues(ObjectRecordSearchQueryPlan.SearchQueryRequest request) {
        // 検索条件に応じて値を追加できる空の bind Map を作成
        Map<String, Object> bindValues = new Map<String, Object>();
        // Service が正規化した任意フィルターと項目権限がそろっているかを判定
        Boolean shouldUseNameSearch =
            String.isNotBlank(request.normalizedSearchTerm) && request.context.config.searchable;
        // 検索語が有効な場合だけ部分一致用の bind 値を設定
        if (shouldUseNameSearch) {
            // 利用者の検索語を SOQL 文字列へ埋め込まない
            bindValues.put(
                'nameSearchTerm',
                '%' + request.normalizedSearchTerm.replace('\\', '\\\\').replace('%', '\\%').replace('_', '\\_') + '%'
            );
        }
        return bindValues;
    }

    /**
     * レコード検索用SOQLの組み立て
     * @param request 操作要求と対象条件
     * @param bindValues クエリに渡すバインド値
     * @return レコード検索用SOQL
     */
    private String buildSearchSoql(
        ObjectRecordSearchQueryPlan.SearchQueryRequest request,
        Map<String, Object> bindValues
    ) {
        // Name 相当項目と固定表示項目を SELECT 対象として取得
        List<String> queryFields = request.context.getQueryFieldApiNames();
        // 表示列やソート候補に含めず、行ごとの編集・削除制御に使用
        if (hasPersonAccountField(request.context.config.objectApiName)) {
            queryFields.add('IsPersonAccount');
        }
        // 検証済み項目を SELECT 句のカンマ区切り文字列へ変換
        String selectedFields = String.join(queryFields, ', ');
        // 固定カタログで許可されたオブジェクトの基本 SOQL を作成
        String query = 'SELECT' + ' Id' + ', ' + selectedFields + ' FROM ' + request.context.config.objectApiName;
        // 検索語とカーソルの複数条件を保持
        List<String> whereClauses = new List<String>();
        // ユーザーカードの集計と同じ有効範囲でページを確定
        if (request.context.config.objectApiName == 'User') {
            whereClauses.add('IsActive = true');
        }
        // 名称検索 bind がある場合だけ LIKE 条件を追加
        Boolean hasNameSearch = bindValues.containsKey('nameSearchTerm');
        // 利用者の検索語を Name 相当項目の部分一致条件に限定
        if (hasNameSearch) {
            whereClauses.add(request.context.config.nameFieldApiName + ' LIKE :nameSearchTerm');
        }
        // 条件がある場合だけ WHERE 句を付与
        Boolean hasWhereClauses = !whereClauses.isEmpty();
        // 複数条件を AND で結合して基本 SOQL へ追加
        if (hasWhereClauses) {
            // 各条件を単一の WHERE 句へまとめる
            String joinedWhereClauses = String.join(whereClauses, ' AND ');
            // 検索条件を基本 SOQL へ追加
            query += ' WHERE ' + joinedWhereClauses;
        }
        // 検証済みの asc、desc を SOQL の表記へ変換
        String sortDirection = request.sortSpec.direction.toUpperCase();
        // Id を第 2 ソートキーにしてページング境界を安定化
        String soql =
            query +
            ' ORDER BY ' +
            request.sortSpec.fieldApiName +
            ' ' +
            sortDirection +
            ' NULLS LAST, Id ASC LIMIT 100000';
        // 利用者値を含まない動的 SOQL を実行処理へ返却
        return soql;
    }
}