/**
 * 汎用レコード検索画面
 */
@IsTest
private with sharing class ObjectRecordSearchServiceTest {

    private static ObjectRecordSearchService service = new ObjectRecordSearchService();
    private static ObjectRecordSearchSelector selector = new ObjectRecordSearchSelector();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 取得レコードから検索結果を作成
     */
    @IsTest
    static void testCreateSearchResult1() {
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
        System.runAs(testAdminUser) {
            Test.startTest();

            searchQueryRequest.paginationCursor = selector.createPaginationCursor(searchQueryRequest);
            result = service.createSearchResult(searchQueryRequest, selector.searchRecords(searchQueryRequest));

            Test.stopTest();
        }
        Assert.areEqual(2, result.records.size());
        Assert.areEqual('Service Alpha', result.records[0].name);
        Assert.areEqual('Technology', result.records[0].fieldValues.get('Industry'));
    }

    /**
     * 検索語とソート条件の設定、不正なページ位置の拒否を確認
     */
    @IsTest
    static void testCreateSearchQueryRequest() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 検索語を問い合わせ条件へ設定する前に正規化
            ObjectRecordSearchRequestWrapper validRequest = createSearchRequest(
                'accounts',
                '  Service Alpha  '
            );
            ObjectRecordSearchContext validContext = createAccountContext(service);
            ObjectRecordSearchSortSupport.SortSpec validSortSpec = ObjectRecordSearchSortSupport.createSortSpec(
                validContext,
                validRequest
            );
            ObjectRecordSearchService.SearchQueryRequestResult requestResult;

            requestResult = service.createSearchQueryRequest(
                validContext,
                validRequest,
                validSortSpec
            );

            Assert.areEqual('Service Alpha', requestResult.searchQueryRequest.normalizedSearchTerm);
            Assert.areEqual('  Service Alpha  ', requestResult.searchQueryRequest.searchRequest.searchTerm);
            Assert.isTrue(requestResult.isSuccess());

            // 不正なページ取得位置は原因コードで通知
            ObjectRecordSearchRequestWrapper invalidRequest = createSearchRequest(
                'accounts',
                null
            );
            invalidRequest.startIndex = -1;
            ObjectRecordSearchContext invalidContext = createAccountContext(service);
            ObjectRecordSearchSortSupport.SortSpec invalidSortSpec = ObjectRecordSearchSortSupport.createSortSpec(
                invalidContext,
                invalidRequest
            );
            ObjectRecordSearchService.SearchQueryRequestResult result;

            result = service.createSearchQueryRequest(
                invalidContext,
                invalidRequest,
                invalidSortSpec
            );

            Assert.isFalse(result.isSuccess());
            Assert.areEqual(ObjectRecordSearchService.ErrorCode.INVALID_PAGE_POSITION, result.errorCode);
            Assert.isNull(result.searchQueryRequest);
            Test.stopTest();
        }
    }

    /**
     * カーソルに残件がある場合の次ページ情報を作成
     */
    @IsTest
    static void testCreateSearchResult2() {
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
        System.runAs(testAdminUser) {
            Test.startTest();

            searchQueryRequest.paginationCursor = selector.createPaginationCursor(searchQueryRequest);
            result = service.createSearchResult(searchQueryRequest, searchQueryRequest.paginationCursor.fetchPage(0, 1));

            Test.stopTest();
        }
        Assert.areEqual(1, result.records.size());
        Assert.isTrue(result.hasNextPage);
        Assert.isNotNull(result.paginationCursor);
        Assert.areEqual(1, result.nextIndex);
        Assert.areEqual(1, result.pageNumber);
    }

    /**
     * DML 結果から削除結果を作成
     */
    @IsTest
    static void testCreateDeleteResult1() {
        Account target = new Account(Name = 'Service Beta');
        insert target;
        List<Id> recordIds = new List<Id>{ target.Id };
        List<Database.DeleteResult> deleteResults = Database.delete(
            new List<Account>{ target },
            false,
            AccessLevel.USER_MODE
        );
        ObjectRecordSearchDeleteWrapper result;
        System.runAs(testAdminUser) {
            Test.startTest();

            result = service.createDeleteResult(recordIds, deleteResults);

            Test.stopTest();
        }
        Assert.areEqual(1, result.requestedCount);
        Assert.areEqual(1, result.deletedCount);
        Assert.areEqual(0, result.errors.size());
    }

    /**
     * DMLへ到達しなかった削除要求を失敗結果へ変換
     */
    @IsTest
    static void testCreateDeleteResult2() {
        Account target = new Account(Id = Id.valueOf(Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'));
        ObjectRecordSearchDeleteWrapper result;
        System.runAs(testAdminUser) {
            Test.startTest();

            result = service.createDeleteResult(
                new List<Id>{ target.Id },
                new List<Database.DeleteResult>()
            );

            Test.stopTest();
        }
        Assert.areEqual(1, result.requestedCount);
        Assert.areEqual(0, result.deletedCount);
        Assert.areEqual(1, result.errors.size());
    }

    /**
     * 参照可能な検索対象の解決と未対応キーの拒否を確認
     */
    @IsTest
    static void testResolveSearchContext() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 未対応メトリクスキーは判定結果で通知
            ObjectRecordSearchService.SearchContextResult unsupportedResult;

            unsupportedResult = service.resolveSearchContext('unknown');

            Assert.isFalse(unsupportedResult.isSuccess());
            Assert.areEqual(ObjectRecordSearchService.ErrorCode.UNSUPPORTED_METRIC_KEY, unsupportedResult.errorCode);

            // 参照可能なオブジェクトと Name 項目から検索状態を返却
            ObjectRecordSearchService.SearchContextResult validResult;

            validResult = service.resolveSearchContext('accounts');

            Assert.isTrue(validResult.isSuccess());
            Assert.areEqual('Account', validResult.context.config.objectApiName);
            Assert.areEqual('Name', validResult.context.config.nameFieldApiName);
            Test.stopTest();
        }
    }

    /**
     * 削除要求の欠落と削除設定のない対象を拒否
     */
    @IsTest
    static void testCanDeleteRecords() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 削除リクエストが空の場合は削除不可を返却
            ObjectRecordSearchConfigWrapper config = createAccountContext(
                    service
                )
                .config;
            Boolean emptyCanDelete;

            emptyCanDelete = service.canDeleteRecords(config, new List<Id>());

            Assert.isFalse(emptyCanDelete);

            // 削除設定がない場合は削除不可を返却
            Boolean disabledCanDelete;

            disabledCanDelete = service.canDeleteRecords(
                null,
                new List<Id>{ UserInfo.getUserId() }
            );

            Assert.isFalse(disabledCanDelete);
            Test.stopTest();
        }
    }

    /**
     * DML 失敗結果を利用者向けエラーへ変換
     */
    @IsTest
    static void testCreateDeleteResult3() {
        Account target = new Account(Name = 'Service 削除失敗テスト');
        insert target;
        delete target;
        ObjectRecordSearchDeleteWrapper result;
        System.runAs(testAdminUser) {
            Test.startTest();

            List<Database.DeleteResult> deleteResults = Database.delete(new List<SObject>{ target }, false, AccessLevel.USER_MODE);
            result = service.createDeleteResult(
                new List<Id>{ target.Id },
                deleteResults
            );

            Assert.isTrue(result.errors[0].contains(deleteResults[0].getErrors()[0].getMessage()));
            Test.stopTest();
        }
        Assert.areEqual(0, result.deletedCount);
        Assert.areEqual(1, result.errors.size());
    }

    /**
     * 取得済みメタデータの欠落と権限不足を区別
     */
    @IsTest
    static void testResolveContextFromMetadata() {
        System.runAs(testAdminUser) {
            ObjectMetricCatalog.MetricDefinition definition = ObjectMetricCatalog.getDefinition('accounts');
            ObjectRecordSearchService.ContextMetadata metadata = new ObjectRecordSearchService.ContextMetadata();
            Test.startTest();
            Assert.areEqual(ObjectRecordSearchService.ErrorCode.OBJECT_UNAVAILABLE, service.resolveContextFromMetadata(definition, metadata).errorCode);
            metadata.objectAvailable = true;
            Assert.areEqual(ObjectRecordSearchService.ErrorCode.OBJECT_ACCESS_DENIED, service.resolveContextFromMetadata(definition, metadata).errorCode);
            metadata.objectAccessible = true;
            Assert.areEqual(ObjectRecordSearchService.ErrorCode.NAME_FIELD_UNAVAILABLE, service.resolveContextFromMetadata(definition, metadata).errorCode);
            metadata.nameField = Account.Name.getDescribe();
            Assert.areEqual(ObjectRecordSearchService.ErrorCode.NAME_FIELD_ACCESS_DENIED, service.resolveContextFromMetadata(definition, metadata).errorCode);
            Test.stopTest();
        }
    }

    /**
     * 照会要求のテスト入力
     * @param request 操作要求と対象条件
     * @return 照会要求のテスト入力
     */
    private static ObjectRecordSearchQueryPlan.SearchQueryRequest createQueryRequest(ObjectRecordSearchRequestWrapper request) {
        ObjectRecordSearchContext context = createAccountContext(service);
        ObjectRecordSearchSortSupport.SortSpec sortSpec = ObjectRecordSearchSortSupport.createSortSpec(context, request);
        ObjectRecordSearchService.SearchQueryRequestResult result = service.createSearchQueryRequest(context, request, sortSpec);
        Assert.isTrue(result.isSuccess());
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
}