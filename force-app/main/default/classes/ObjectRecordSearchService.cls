/**
 * 汎用レコード検索画面の判定と Wrapper 組み立て提供
 */
public with sharing class ObjectRecordSearchService {

    private static final Integer PAGE_FETCH_SIZE = ObjectRecordSearchQueryPlan.SEARCH_FETCH_SIZE;
    private static final String DELETE_ROW_ERROR_MESSAGE = '削除できないレコードがありました。権限や関連データを確認してください。';

    /**
     * 検索画面の準備または検索条件の判定結果
     */
    public enum ErrorCode {
        NONE,
        UNSUPPORTED_METRIC_KEY,
        OBJECT_UNAVAILABLE,
        OBJECT_ACCESS_DENIED,
        NAME_FIELD_UNAVAILABLE,
        NAME_FIELD_ACCESS_DENIED,
        INVALID_PAGE_POSITION
    }

    /**
     * 検索画面の内部状態解決結果
     */
    public class SearchContextResult {

        // 正常時に後続処理へ渡す検索状態
        public ObjectRecordSearchContext context;
        // 画面側で案内を選ぶための失敗理由
        public ErrorCode errorCode;

        /**
         * 検索画面の内部状態を利用できるかを返す
         *
         * @return 正常な検索状態を保持する場合 true
         */
        public Boolean isSuccess() {
            return this.errorCode == ObjectRecordSearchService.ErrorCode.NONE &&
                this.context != null;
        }
    }

    /**
     * 検索問い合わせ条件の準備結果
     */
    public class SearchQueryRequestResult {

        // 正常時に Selector と結果変換で共有する検索条件
        public ObjectRecordSearchQueryPlan.SearchQueryRequest searchQueryRequest;
        // 画面側で案内を選ぶための失敗理由
        public ErrorCode errorCode;

        /**
         * 検索問い合わせ条件を利用できるかを返す
         *
         * @return 正常な検索条件を保持する場合 true
         */
        public Boolean isSuccess() {
            return this.errorCode == ObjectRecordSearchService.ErrorCode.NONE &&
                this.searchQueryRequest != null;
        }
    }

    /**
     * 表示キーから検索画面の内部状態を解決
     *
     * @param metricKey データボードカードの表示キー
     * @return 検索状態または利用できない理由
     */
    public SearchContextResult resolveSearchContext(String metricKey) {
        // 検索対象は固定カタログから決定
        ObjectMetricCatalog.MetricDefinition definition = ObjectMetricCatalog.getDefinition(metricKey);
        // 外部入力から任意オブジェクトを検索しない
        Schema.SObjectType objectType = Schema.getGlobalDescribe().get(definition?.objectApiName);
        // 取得時点のメタデータと権限を同じ状態として保持
        ContextMetadata metadata = new ContextMetadata();
        // 定義が存在する場合だけDescribeする
        metadata.objectDescribe = objectType?.getDescribe(SObjectDescribeOptions.DEFERRED);
        // 許可リストとメタデータの両方で対象を確認
        metadata.objectAvailable = definition != null && ObjectMetricCatalog.hasObjectApiName(definition.objectApiName) && objectType != null;
        // 実行ユーザーの参照・検索権限を取得
        metadata.objectAccessible = metadata.objectDescribe?.isAccessible() == true && metadata.objectDescribe.isQueryable();
        // 未有効のオブジェクトには空の項目一覧を使用
        Map<String, Schema.SObjectField> fields = metadata.objectDescribe?.fields.getMap() ?? new Map<String, Schema.SObjectField>();
        // Name相当の項目がなければ従来どおりNameを候補にする
        metadata.nameField = findNameFieldDescribe(fields.values()) ?? fields.get('Name')?.getDescribe();
        // 項目の可視性も実際のDescribeから取得
        metadata.nameAccessible = metadata.nameField?.isAccessible() == true;
        // 取得済みの状態から同じ順序で許可・拒否を決定
        return resolveContextFromMetadata(definition, metadata);
    }

    /** 取得時点の検索用メタデータと権限判定 */
    public class ContextMetadata {
        public Schema.DescribeSObjectResult objectDescribe;
        public Schema.DescribeFieldResult nameField;
        public Boolean objectAvailable = false;
        public Boolean objectAccessible = false;
        public Boolean nameAccessible = false;
    }

    /** 組織の設定を変えずメタデータ差異と拒否条件を検証する共通判定
     * @param definition 固定カタログの定義
     * @param metadata 取得済みのメタデータと実効権限
     * @return 検索状態または利用できない理由
     */
    @TestVisible
    private SearchContextResult resolveContextFromMetadata(ObjectMetricCatalog.MetricDefinition definition, ContextMetadata metadata) {
        // 呼び出し元の状態を変更せず判定結果を生成
        SearchContextResult result = new SearchContextResult();
        // カタログにない要求を最初に拒否
        if (definition == null) {
            result.errorCode = ErrorCode.UNSUPPORTED_METRIC_KEY;
            return result;
        }
        // 機能未有効を権限不足と区別
        if (!metadata.objectAvailable) {
            result.errorCode = ErrorCode.OBJECT_UNAVAILABLE;
            return result;
        }
        // オブジェクトを検索できない場合は項目を公開しない
        if (!metadata.objectAccessible) {
            result.errorCode = ErrorCode.OBJECT_ACCESS_DENIED;
            return result;
        }
        // 表示に必要な項目の欠落を通知
        if (metadata.nameField == null) {
            result.errorCode = ErrorCode.NAME_FIELD_UNAVAILABLE;
            return result;
        }
        // Name相当項目の参照権限を確認
        if (!metadata.nameAccessible) {
            result.errorCode = ErrorCode.NAME_FIELD_ACCESS_DENIED;
            return result;
        }

        // 画面へ返す固定表示項目を参照権限で絞り込み
        List<ObjectRecordSearchFieldWrapper> displayFields = ObjectRecordSearchFieldCatalog.getDisplayFields(
            definition.objectApiName,
            metadata.objectDescribe
        );
        // 同じ describe 情報から画面設定と内部検索状態を構築
        ObjectRecordSearchConfigWrapper config = createObjectConfig(
            definition,
            metadata.nameField,
            metadata.objectDescribe
        );
        config = config.withDisplayFields(displayFields);
        result.context = createSearchContext(
            config,
            metadata.nameField,
            metadata.objectDescribe
        );
        result.errorCode = ErrorCode.NONE;
        return result;
    }

    /**
     * 検索画面設定を作成
     *
     * @param definition データボードカードと対象オブジェクトの定義
     * @param nameFieldDescribe Name 相当項目の describe 結果
     * @param objectDescribe 対象オブジェクトの describe 結果
     * @return 検索画面設定
     */
    public ObjectRecordSearchConfigWrapper createObjectConfig(ObjectMetricCatalog.MetricDefinition definition, Schema.DescribeFieldResult nameFieldDescribe, Schema.DescribeSObjectResult objectDescribe) {
        return new ObjectRecordSearchConfigWrapper(
            definition,
            nameFieldDescribe,
            objectDescribe
        );
    }

    /**
     * 検索画面の内部処理状態を作成
     *
     * @param config LWC に返す検索画面設定
     * @param nameFieldDescribe Name 相当項目の describe 結果
     * @param objectDescribe 対象オブジェクトの describe 結果
     * @return 検索画面の内部処理状態
     */
    public ObjectRecordSearchContext createSearchContext(ObjectRecordSearchConfigWrapper config, Schema.DescribeFieldResult nameFieldDescribe, Schema.DescribeSObjectResult objectDescribe) {
        return new ObjectRecordSearchContext(
            config,
            nameFieldDescribe,
            objectDescribe
        );
    }

    /**
     * 検索リクエストから安全なソート条件を作成
     * @param context 検索画面の内部処理状態
     * @param request 検索条件とページ指定
     * @return 許可済み項目と方向だけを持つソート条件
     */
    public ObjectRecordSearchSortSupport.SortSpec createSortSpec(ObjectRecordSearchContext context, ObjectRecordSearchRequestWrapper request) {
        return ObjectRecordSearchSortSupport.createSortSpec(context, request);
    }

    /**
     * 検索条件、ソート条件、ページング条件まとめ
     *
     * @param context 検索画面の内部処理状態
     * @param request 検索条件とページ指定
     * @param sortSpec 正規化済みソート条件
     * @return 検索クエリと結果整形で共有する検索条件
     */
    public SearchQueryRequestResult createSearchQueryRequest(ObjectRecordSearchContext context, ObjectRecordSearchRequestWrapper request, ObjectRecordSearchSortSupport.SortSpec sortSpec) {
        SearchQueryRequestResult result = new SearchQueryRequestResult();
        // 標準カーソルがない場合は先頭からのみ取得可能
        Integer startIndex = request?.startIndex ?? 0;
        if (startIndex < 0 || (request?.paginationCursor == null && startIndex != 0)) {
            result.errorCode = ErrorCode.INVALID_PAGE_POSITION;
            return result;
        }

        // Selector と結果整形で共有する検索条件を作成
        ObjectRecordSearchQueryPlan.SearchQueryRequest searchQueryRequest = new ObjectRecordSearchQueryPlan.SearchQueryRequest();
        searchQueryRequest.context = context;
        searchQueryRequest.searchRequest = request;
        // 任意の名称フィルターを問い合わせ処理で共有する値へ正規化
        searchQueryRequest.normalizedSearchTerm = request?.searchTerm?.trim() ?? '';
        searchQueryRequest.sortSpec = sortSpec;
        searchQueryRequest.paginationCursor = request?.paginationCursor;
        // 標準APIが返した位置を次の取得開始点に使用
        searchQueryRequest.startIndex = startIndex;
        searchQueryRequest.fetchSize = PAGE_FETCH_SIZE;
        result.searchQueryRequest = searchQueryRequest;
        result.errorCode = ErrorCode.NONE;
        return result;
    }

    /**
     * 検索結果レコードを LWC 返却用 Wrapper に変換
     *
     * @param request 検索クエリと結果整形で共有する検索条件
     * @param fetched 標準カーソルの取得結果
     * @return 1 ページ最大 50 件の検索結果
     */
    public ObjectRecordSearchResultWrapper createSearchResult(ObjectRecordSearchQueryPlan.SearchQueryRequest request, Database.CursorFetchResult fetched) {
        // SOQL 結果を LWC が扱う行 Wrapper へ変換
        List<ObjectRecordSearchRowWrapper> rows = new List<ObjectRecordSearchRowWrapper>();
        // 0件時も非nullの一覧へ正規化
        List<SObject> records = fetched == null ? new List<SObject>() : fetched.getRecords();
        for (SObject record : records) {
            ObjectRecordSearchRowWrapper row = new ObjectRecordSearchRowWrapper(
                record,
                request.context.config.nameFieldApiName,
                request.context.config.displayFields
            );
            rows.add(row);
        }
        // 表示設定、行、ページ状態を 1 つの返却 Wrapper に集約
        ObjectRecordSearchResultWrapper result = new ObjectRecordSearchResultWrapper(
            request.context.config,
            rows
        );
        // 不正なページ番号は最初のページとして扱う
        Integer pageNumber = normalizePageNumber(
            request.searchRequest?.pageNumber
        );
        result = result.withPageState(
            pageNumber,
            request.paginationCursor,
            fetched == null ? 0 : fetched.getNextIndex()
        );
        return result;
    }

    /**
     * 選択レコードを削除してよいかを返す
     * @param config 検索画面設定
     * @param recordIds 削除するレコード ID
     * @return 削除対象 ID があり、対象オブジェクトを削除可能な場合 true
     */
    public Boolean canDeleteRecords(ObjectRecordSearchConfigWrapper config, List<Id> recordIds) {
        // 設定と削除 ID がそろった場合だけ DML を許可
        Boolean isDeletable = config?.deletable == true;
        // null の削除 ID を空の List として扱えるよう正規化
        List<Id> safeRecordIds = recordIds ?? new List<Id>();
        Boolean hasRecordIds = !safeRecordIds.isEmpty();
        return isDeletable && hasRecordIds;
    }

    /**
     * DML 削除結果を LWC 返却用 Wrapper に変換
     *
     * @param recordIds LWC から削除要求された ID
     * @param deleteResults DML 削除結果
     * @return 削除結果
     */
    public ObjectRecordSearchDeleteWrapper createDeleteResult(List<Id> recordIds, List<Database.DeleteResult> deleteResults) {
        // リクエスト件数は DML 実行有無に関係なく画面へ返す
        List<Id> safeRecordIds = recordIds ?? new List<Id>();
        Integer requestedCount = safeRecordIds.size();
        Integer deletedCount = 0;
        List<String> errors = new List<String>();

        // DML 未実行時の null を空の結果として扱えるよう正規化
        List<Database.DeleteResult> safeDeleteResults = deleteResults ?? new List<Database.DeleteResult>();
        // 重複、対象外、取得不能により DML へ到達しなかった要求件数を算出
        Integer unprocessedCount = Math.max(
            requestedCount - safeDeleteResults.size(),
            0
        );
        // 未処理の要求も削除失敗として利用者へ通知
        for (Integer index = 0; index < unprocessedCount; index++) {
            // DML結果がない要求ごとに画面表示用エラーを追加
            errors.add(DELETE_ROW_ERROR_MESSAGE);
        }
        UserCreateAssistantSaveErrors.RecordErrors issues = new UserCreateAssistantSaveErrors.RecordErrors(null, DELETE_ROW_ERROR_MESSAGE);
        for (Database.DeleteResult deleteResult : safeDeleteResults) {
            // 成功件数とユーザー向けエラーを DML 結果から集計
            Boolean isDeleteSuccessful = deleteResult.isSuccess();
            if (isDeleteSuccessful) {
                deletedCount++;
                continue;
            }
            errors.add(issues.describe(deleteResult.getErrors()));
        }

        return new ObjectRecordSearchDeleteWrapper(
            requestedCount,
            deletedCount,
            errors
        );
    }

    private Integer normalizePageNumber(Integer pageNumber) {
        return Math.max(pageNumber ?? 1, 1);
    }

    /**
     * 項目 token から Name 相当項目を検索
     *
     * @param fieldTokens 対象オブジェクトの項目 token
     * @return 最初の Name 相当項目、存在しない場合は null
     */
    private Schema.DescribeFieldResult findNameFieldDescribe(List<Schema.SObjectField> fieldTokens) {
        for (Schema.SObjectField fieldToken : fieldTokens) {
            // 項目種別と権限を判定できる describe 結果を取得
            Schema.DescribeFieldResult fieldDescribe = fieldToken.getDescribe();
            // Salesforce が Name 相当として定義した項目かを判定
            Boolean isNameField = fieldDescribe.isNameField();
            if (isNameField) {
                // 最初に見つかった Name 相当項目を検索画面へ採用
                return fieldDescribe;
            }
        }
        // Name 相当項目が存在しないことを呼び出し元へ通知
        return null;
    }
}