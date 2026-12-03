/**
 * レコード検索条件と結果表示のテスト
 */
@IsTest
private with sharing class ObjectRecordSearchServiceTest {

    private static ObjectRecordSearchService service = new ObjectRecordSearchService();
    private static ObjectRecordSearchSelector selector = new ObjectRecordSearchSelector();

    private static User testUser = new User(Id = UserInfo.getUserId());

    /**
     * 取得レコードから検索結果を作成
     */
    @IsTest
    static void shouldCreateSearchResultFromQueriedRecords() {
        insert new List<Account>{
            new Account(Name = 'Service Alpha', Industry = 'Technology'),
            new Account(Name = 'Service Beta', Industry = 'Finance')
        };
        ObjectRecordSearchRequestWrapper request = createSearchRequest(
            'accounts',
            'Service'
        );
        ObjectRecordSearchQueryPlan.SearchQueryRequest searchQueryRequest = createQueryRequest(request);

        ObjectRecordSearchResultWrapper result;

        System.runAs(testUser) {
            Test.startTest();

            searchQueryRequest.paginationCursor = selector.createPaginationCursor(searchQueryRequest);
            result = service.createSearchResult(searchQueryRequest, selector.searchRecords(searchQueryRequest));

            Test.stopTest();
        }

        Assert.areEqual(
            2,
            result.records.size(),
            'Service は取得レコードを row wrapper に変換する必要あり'
        );
        Assert.areEqual(
            'Service Alpha',
            result.records[0].name,
            'Service は取得レコード名を保つ必要あり'
        );
        Assert.areEqual(
            'Technology',
            result.records[0].fieldValues.get('Industry'),
            'Service は設定済み表示項目値を公開する必要あり'
        );
    }

    /**
     * 検索語を問い合わせ条件へ設定する前に正規化
     */
    @IsTest
    static void shouldNormalizeSearchTermWhenCreatingSearchQueryRequest() {
        ObjectRecordSearchRequestWrapper request = createSearchRequest(
            'accounts',
            '  Service Alpha  '
        );
        ObjectRecordSearchContext context = createAccountContext(service);
        ObjectRecordSearchSortSupport.SortSpec sortSpec = service.createSortSpec(
            context,
            request
        );
        ObjectRecordSearchService.SearchQueryRequestResult requestResult;

        System.runAs(testUser) {
            Test.startTest();

            requestResult = service.createSearchQueryRequest(
                context,
                request,
                sortSpec
            );

            Test.stopTest();
        }

        Assert.areEqual(
            'Service Alpha',
            requestResult.searchQueryRequest.normalizedSearchTerm,
            'Service は検索語の前後空白を除去する必要あり'
        );
        Assert.areEqual(
            '  Service Alpha  ',
            requestResult.searchQueryRequest.searchRequest.searchTerm,
            '画面から受け取ったリクエスト値は変更しない必要あり'
        );
        Assert.isTrue(
            requestResult.isSuccess(),
            '有効な検索条件は成功結果として返す必要あり'
        );
    }

    /**
     * 不正なページ取得位置は原因コードで通知
     */
    @IsTest
    static void shouldReturnFailureWhenPageTokenIsInvalid() {
        ObjectRecordSearchRequestWrapper request = createSearchRequest(
            'accounts',
            null
        );
        request.startIndex = -1;
        ObjectRecordSearchContext context = createAccountContext(service);
        ObjectRecordSearchSortSupport.SortSpec sortSpec = service.createSortSpec(
            context,
            request
        );
        ObjectRecordSearchService.SearchQueryRequestResult result;

        System.runAs(testUser) {
            Test.startTest();

            result = service.createSearchQueryRequest(
                context,
                request,
                sortSpec
            );

            Test.stopTest();
        }

        Assert.isFalse(result.isSuccess(), '不正なページ取得位置は検索条件を返さない必要あり');
        Assert.areEqual(
            ObjectRecordSearchService.ErrorCode.INVALID_PAGE_POSITION,
            result.errorCode,
            '不正なページ取得位置を原因コードで通知する必要あり'
        );
        Assert.isNull(
            result.searchQueryRequest,
            '不正なページ取得位置から問い合わせ条件を作成しない必要あり'
        );
    }

    /**
     * カーソルに残件がある場合の次ページ情報を作成
     */
    @IsTest
    static void shouldCreateNextPageFromCursorResult() {
        List<Account> accounts = new List<Account>{
            new Account(Name = 'Paged A'), new Account(Name = 'Paged B')
        };
        insert accounts;
        ObjectRecordSearchRequestWrapper request = createSearchRequest(
            'accounts',
            'Paged'
        );
        request.pageNumber = 0;
        ObjectRecordSearchQueryPlan.SearchQueryRequest searchQueryRequest = createQueryRequest(request);

        ObjectRecordSearchResultWrapper result;

        System.runAs(testUser) {
            Test.startTest();

            searchQueryRequest.paginationCursor = selector.createPaginationCursor(searchQueryRequest);
            result = service.createSearchResult(searchQueryRequest, searchQueryRequest.paginationCursor.fetchPage(0, 1));

            Test.stopTest();
        }

        Assert.areEqual(
            1,
            result.records.size(),
            '取得済みの一行だけを返す必要あり'
        );
        Assert.isTrue(
            result.hasNextPage,
            '複数ページ分を取得した場合は次ページ状態を作成する必要あり'
        );
        Assert.isNotNull(
            result.paginationCursor,
            '次ページ状態は標準カーソルを含む必要あり'
        );
        Assert.areEqual(1, result.nextIndex, '標準APIの次ページ位置を保持する必要あり');
        Assert.areEqual(
            1,
            result.pageNumber,
            '不正なページ番号は 1 ページ目へ補正する必要あり'
        );
    }

    /**
     * DML 結果から削除結果を作成
     */
    @IsTest
    static void shouldCreateDeleteResultFromDmlResults() {
        Account target = new Account(Name = 'Service Beta');
        insert target;
        List<Id> recordIds = new List<Id>{ target.Id };
        List<Database.DeleteResult> deleteResults = Database.delete(
            new List<Account>{ target },
            false,
            AccessLevel.USER_MODE
        );
        ObjectRecordSearchDeleteWrapper result;

        System.runAs(testUser) {
            Test.startTest();

            result = service.createDeleteResult(recordIds, deleteResults);

            Test.stopTest();
        }

        Assert.areEqual(
            1,
            result.requestedCount,
            '削除結果は依頼件数を保つ必要あり'
        );
        Assert.areEqual(
            1,
            result.deletedCount,
            '削除結果は成功した DML 行数を数える必要あり'
        );
        Assert.areEqual(
            0,
            result.errors.size(),
            '成功した削除結果はエラーを公開しない必要あり'
        );
    }

    /**
     * DMLへ到達しなかった削除要求を失敗結果へ変換
     */
    @IsTest
    static void shouldCreateDeleteErrorWhenRequestedRecordWasNotProcessed() {
        Account target = new Account(Id = Id.valueOf(Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'));
        ObjectRecordSearchDeleteWrapper result;

        System.runAs(testUser) {
            Test.startTest();

            result = service.createDeleteResult(
                new List<Id>{ target.Id },
                new List<Database.DeleteResult>()
            );

            Test.stopTest();
        }

        Assert.areEqual(
            1,
            result.requestedCount,
            '未処理の削除要求も依頼件数に含める必要あり'
        );
        Assert.areEqual(
            0,
            result.deletedCount,
            'DMLへ到達しなかった要求を削除成功にしない必要あり'
        );
        Assert.areEqual(
            1,
            result.errors.size(),
            'DMLへ到達しなかった要求ごとにエラーを返す必要あり'
        );
    }

    /**
     * 未対応メトリクスキーは判定結果で通知
     */
    @IsTest
    static void shouldReturnFailureWhenMetricKeyIsUnsupported() {
        ObjectRecordSearchService.SearchContextResult result;

        System.runAs(testUser) {
            Test.startTest();

            result = service.resolveSearchContext('unknown');

            Test.stopTest();
        }

        Assert.isFalse(
            result.isSuccess(),
            '未対応のメトリクスキーは検索状態を返さない必要あり'
        );
        Assert.areEqual(
            ObjectRecordSearchService.ErrorCode.UNSUPPORTED_METRIC_KEY,
            result.errorCode,
            '未対応のメトリクスキーを原因コードで通知する必要あり'
        );
    }

    /**
     * 削除リクエストが空の場合は削除不可を返却
     */
    @IsTest
    static void shouldReturnFalseWhenDeleteRequestIsEmpty() {
        ObjectRecordSearchConfigWrapper config = createAccountContext(
                service
            )
            .config;
        Boolean canDelete;

        System.runAs(testUser) {
            Test.startTest();

            canDelete = service.canDeleteRecords(config, new List<Id>());

            Test.stopTest();
        }

        Assert.isFalse(
            canDelete,
            '空の削除リクエストは DML を不要にする必要あり'
        );
    }

    /**
     * 削除設定がない場合は削除不可を返却
     */
    @IsTest
    static void shouldReturnFalseWhenDeleteConfigIsMissing() {
        Boolean canDelete;

        System.runAs(testUser) {
            Test.startTest();

            canDelete = service.canDeleteRecords(
                null,
                new List<Id>{ UserInfo.getUserId() }
            );

            Test.stopTest();
        }

        Assert.isFalse(
            canDelete,
            'config 未指定では削除 DML を許可しない必要あり'
        );
    }

    /**
     * 参照可能なオブジェクトと Name 項目から検索状態を返却
     */
    @IsTest
    static void shouldReturnSearchContextWhenObjectAndNameFieldAreAccessible() {
        ObjectRecordSearchService.SearchContextResult result;

        System.runAs(testUser) {
            Test.startTest();

            result = service.resolveSearchContext('accounts');

            Test.stopTest();
        }

        Assert.isTrue(result.isSuccess(), '参照可能な検索状態を返す必要あり');
        Assert.areEqual(
            'Account',
            result.context.config.objectApiName,
            'Account の検索設定を内部状態に含める必要あり'
        );
        Assert.areEqual(
            'Name',
            result.context.config.nameFieldApiName,
            'Name 相当項目を検索設定に含める必要あり'
        );
    }

    /**
     * DML 失敗結果を利用者向けエラーへ変換
     */
    @IsTest
    static void shouldCreateDeleteErrorFromFailedDmlResult() {
        Account target = new Account(Name = 'Service 削除失敗テスト');
        insert target;
        delete target;
        ObjectRecordSearchDeleteWrapper result;

        System.runAs(testUser) {
            Test.startTest();

            List<Database.DeleteResult> deleteResults = Database.delete(new List<SObject>{ target }, false, AccessLevel.USER_MODE);
            result = service.createDeleteResult(
                new List<Id>{ target.Id },
                deleteResults
            );

            Assert.isTrue(result.errors[0].contains(deleteResults[0].getErrors()[0].getMessage()), '削除拒否の原文を保持');
            Test.stopTest();
        }

        Assert.areEqual(0, result.deletedCount, 'DML 失敗行を削除成功として数えない必要あり');
        Assert.areEqual(1, result.errors.size(), 'DML 失敗行ごとに利用者向けエラーを返す必要あり');
    }

    /**
     * 照会要求のテスト入力
     * @param request 操作要求と対象条件
     * @return 照会要求のテスト入力
     */
    private static ObjectRecordSearchQueryPlan.SearchQueryRequest createQueryRequest(ObjectRecordSearchRequestWrapper request) {
        ObjectRecordSearchContext context = createAccountContext(service);
        ObjectRecordSearchSortSupport.SortSpec sortSpec = service.createSortSpec(context, request);
        ObjectRecordSearchService.SearchQueryRequestResult result = service.createSearchQueryRequest(context, request, sortSpec);
        Assert.isTrue(result.isSuccess(), '結果変換のテストには有効な検索条件が必要');
        return result.searchQueryRequest;
    }

    /**
     * 取引先を対象とする検索条件の準備
     * @param service テスト対象のサービス
     * @return 取引先を対象とする検索条件
     */
    private static ObjectRecordSearchContext createAccountContext(ObjectRecordSearchService service) {
        ObjectMetricCatalog.MetricDefinition definition = ObjectMetricCatalog.getDefinition(
            'accounts'
        );
        Schema.DescribeSObjectResult objectDescribe = Account.SObjectType.getDescribe(
            SObjectDescribeOptions.DEFERRED
        );
        Schema.DescribeFieldResult nameFieldDescribe = Account.Name.getDescribe();
        List<ObjectRecordSearchFieldWrapper> displayFields = new List<ObjectRecordSearchFieldWrapper>{
            new ObjectRecordSearchFieldWrapper('Industry', 'Industry', 'text')
        };
        ObjectRecordSearchConfigWrapper config = service.createObjectConfig(
            definition,
            nameFieldDescribe,
            objectDescribe
        )
            .withDisplayFields(displayFields);
        return service.createSearchContext(
            config,
            nameFieldDescribe,
            objectDescribe
        );
    }

    /**
     * レコード検索要求の準備
     * @param metricKey 対象の指標キー
     * @param searchTerm 入力された検索語
     * @return レコード検索要求
     */
    private static ObjectRecordSearchRequestWrapper createSearchRequest(String metricKey, String searchTerm) {
        ObjectRecordSearchRequestWrapper request = new ObjectRecordSearchRequestWrapper();
        request.metricKey = metricKey;
        request.searchTerm = searchTerm;
        return request;
    }

    /**
     * 取得済みメタデータの欠落と権限不足を区別
     */
    @IsTest
    static void rejectsUnavailableSearchMetadata() {

        System.runAs(testUser) {
            ObjectMetricCatalog.MetricDefinition definition = ObjectMetricCatalog.getDefinition('accounts');
            ObjectRecordSearchService.ContextMetadata metadata = new ObjectRecordSearchService.ContextMetadata();
            Test.startTest();
            Assert.areEqual(ObjectRecordSearchService.ErrorCode.OBJECT_UNAVAILABLE, service.resolveContextFromMetadata(definition, metadata).errorCode, '対象が未有効');
            metadata.objectAvailable = true;
            Assert.areEqual(ObjectRecordSearchService.ErrorCode.OBJECT_ACCESS_DENIED, service.resolveContextFromMetadata(definition, metadata).errorCode, '対象の参照を拒否');
            metadata.objectAccessible = true;
            Assert.areEqual(ObjectRecordSearchService.ErrorCode.NAME_FIELD_UNAVAILABLE, service.resolveContextFromMetadata(definition, metadata).errorCode, 'Name相当項目がない');
            metadata.nameField = Account.Name.getDescribe();
            Assert.areEqual(ObjectRecordSearchService.ErrorCode.NAME_FIELD_ACCESS_DENIED, service.resolveContextFromMetadata(definition, metadata).errorCode, 'Name相当項目の参照を拒否');
            Test.stopTest();
        }
    }

}