/**
 * レコード検索のクエリ条件
 */
public with sharing class ObjectRecordSearchQueryPlan {

    // 1 ページの最大表示件数
    public static final Integer SEARCH_FETCH_SIZE = 50;
    // 動的 ORDER BY に使用できる昇順値
    private static final String SORT_ASCENDING = 'asc';
    // 動的 ORDER BY に使用できる降順値
    private static final String SORT_DESCENDING = 'desc';

    /**
     * 問い合わせ条件の検証
     *
     * @param request 検索対象、ソート、ページングを持つ問い合わせ条件
     * @return 検証済みの問い合わせ条件
     * @throws IllegalArgumentException 内部で組み立てた問い合わせ条件が契約を満たさない場合
     */
    public static SearchQueryRequest requireValidSearchQueryRequest(SearchQueryRequest request) {
        // クエリ計画に必要な context、sort、fetchSize の欠落を検出
        Boolean hasRequiredParts = hasRequiredSearchQueryParts(request);
        // 必須条件が欠けた問い合わせは Selector へ渡さない
        if (!hasRequiredParts) {
            throw new IllegalArgumentException('検索条件の必須値が不足しています。');
        }
        // 動的 SOQL の FROM 句に使える固定カタログのオブジェクトかを判定
        Boolean isSupportedObject = isSupportedObject(
            request.context.config.objectApiName
        );
        // 許可済み項目以外で ORDER BY しないよう検証
        Boolean isAllowedSortField = isAllowedSortField(
            request.context,
            request.sortSpec
        );
        // ORDER BY に埋め込む方向を asc または desc に限定
        Boolean isAllowedSortDirection = isAllowedSortDirection(
            request.sortSpec
        );
        // 許可リスト外の識別子を含む問い合わせを拒否
        if (!isSupportedObject || !isAllowedSortField || !isAllowedSortDirection) {
            throw new IllegalArgumentException('検索条件に許可されていない値が含まれています。');
        }
        // Selector が SOQL 組み立てに使える検証済み条件を返却
        return request;
    }

    /**
     * 検索に必要な条件の有無
     * @param request 操作要求と対象条件
     * @return 検索に必要な条件の有無
     */
    private static Boolean hasRequiredSearchQueryParts(SearchQueryRequest request) {
        return request != null &&
            request.context != null &&
            request.context.config != null &&
            request.sortSpec != null &&
            request.fetchSize != null && request.fetchSize > 0 && request.fetchSize <= SEARCH_FETCH_SIZE;
    }

    /**
     * 検索対象オブジェクトの判定
     * @param objectApiName 対象オブジェクトのAPI名
     * @return 検索対象オブジェクトの判定結果
     */
    private static Boolean isSupportedObject(String objectApiName) {
        Boolean hasObjectApiName = ObjectMetricCatalog.hasObjectApiName(
            objectApiName
        );
        return hasObjectApiName;
    }

    /**
     * 並べ替え可能な項目の判定
     * @param context 対象項目と操作条件
     * @param sortSpec 並べ替え条件
     * @return 並べ替え可能な項目の判定結果
     */
    private static Boolean isAllowedSortField(ObjectRecordSearchContext context, ObjectRecordSearchSortSupport.SortSpec sortSpec) {
        Set<String> allowedFieldApiNames = context.getAllowedFieldApiNames();
        Boolean hasAllowedField = allowedFieldApiNames.contains(
            sortSpec.fieldApiName
        );
        return hasAllowedField;
    }

    /**
     * 許可された並べ替え方向の判定
     * @param sortSpec 並べ替え条件
     * @return 許可された並べ替え方向の判定結果
     */
    private static Boolean isAllowedSortDirection(ObjectRecordSearchSortSupport.SortSpec sortSpec) {
        // 正規化済みの昇順または降順だけを動的 SOQL へ許可
        Boolean hasAllowedDirection = sortSpec.direction == SORT_ASCENDING ||
            sortSpec.direction == SORT_DESCENDING;
        return hasAllowedDirection;
    }

    /**
     * 検索・結果表示の共通条件
     */
    public class SearchQueryRequest {

        // 許可済みオブジェクトと表示項目を持つ検索状態
        public ObjectRecordSearchContext context;
        // 検索語と画面表示用ページ番号を持つリクエスト
        public ObjectRecordSearchRequestWrapper searchRequest;
        // Service が前後空白を除去した任意の名称検索語
        public String normalizedSearchTerm = '';
        // 許可済み項目と方向を持つソート条件
        public ObjectRecordSearchSortSupport.SortSpec sortSpec;
        // 次ページの開始位置を持つカーソル
        public Database.PaginationCursor paginationCursor;
        // fetchPageへ渡す開始位置
        public Integer startIndex = 0;
        // 標準カーソルから一度に取得する件数
        public Integer fetchSize = 0;
    }
}