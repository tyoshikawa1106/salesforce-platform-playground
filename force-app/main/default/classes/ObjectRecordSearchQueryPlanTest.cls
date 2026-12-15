/**
 * 汎用レコード検索画面
 */
@IsTest
private with sharing class ObjectRecordSearchQueryPlanTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 検索条件・識別子・取得件数と不正な入力を検証
     */
    @IsTest
    static void testRequireValidSearchQueryRequest() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 必須値と許可済み識別子を持つ問い合わせ条件を返却
            ObjectRecordSearchContext validContext = createAccountContext();
            ObjectRecordSearchQueryPlan.SearchQueryRequest validRequest = createSearchQueryRequest(
                validContext
            );
            ObjectRecordSearchQueryPlan.SearchQueryRequest result;

            result = ObjectRecordSearchQueryPlan.requireValidSearchQueryRequest(
                validRequest
            );

            Assert.isNotNull(result);
            Assert.areEqual(50, result.fetchSize);

            // 小さい取得件数を受け入れ、ゼロ以下と未指定を拒否
            ObjectRecordSearchQueryPlan.SearchQueryRequest smallRequest = createSearchQueryRequest(createAccountContext());
            smallRequest.fetchSize = 2;
            Assert.areEqual(2, ObjectRecordSearchQueryPlan.requireValidSearchQueryRequest(smallRequest).fetchSize);
            for (Integer invalidSize : new List<Integer>{ null, 0, -1 }) {
                smallRequest.fetchSize = invalidSize;
                try {
                    ObjectRecordSearchQueryPlan.requireValidSearchQueryRequest(smallRequest);
                    Assert.fail();
                } catch (IllegalArgumentException e) {
                    Assert.isTrue(e.getMessage().contains('必須値'));
                }
            }

            // 未指定の検索条件、不正なソート指定、取得上限の超過を拒否
            ObjectRecordSearchContext invalidContext = createAccountContext();
            ObjectRecordSearchQueryPlan.SearchQueryRequest invalidField = createSearchQueryRequest(invalidContext);
            invalidField.sortSpec.fieldApiName = 'Description';
            ObjectRecordSearchQueryPlan.SearchQueryRequest invalidDirection = createSearchQueryRequest(invalidContext);
            invalidDirection.sortSpec.direction = 'invalid';
            ObjectRecordSearchQueryPlan.SearchQueryRequest invalidSize = createSearchQueryRequest(invalidContext);
            invalidSize.fetchSize = 51;
            for (ObjectRecordSearchQueryPlan.SearchQueryRequest invalid : new List<ObjectRecordSearchQueryPlan.SearchQueryRequest>{
                null, invalidField, invalidDirection, invalidSize
            }) {
                try {
                    ObjectRecordSearchQueryPlan.requireValidSearchQueryRequest(invalid);
                    Assert.fail();
                } catch (IllegalArgumentException error) {
                    Assert.isTrue(error.getMessage().contains('検索条件'));
                }
            }
            Test.stopTest();
        }
    }

    /**
     * 検索クエリ要求の準備
     * @param context 対象項目と操作条件
     * @return 検索クエリ要求
     */
    private static ObjectRecordSearchQueryPlan.SearchQueryRequest createSearchQueryRequest(ObjectRecordSearchContext context) {
        ObjectRecordSearchQueryPlan.SearchQueryRequest request = new ObjectRecordSearchQueryPlan.SearchQueryRequest();
        request.context = context;
        request.searchRequest = new ObjectRecordSearchRequestWrapper();
        request.sortSpec = ObjectRecordSearchSortSupport.createSortSpec(
            context,
            request.searchRequest
        );
        request.fetchSize = ObjectRecordSearchQueryPlan.SEARCH_FETCH_SIZE;
        return request;
    }

    /**
     * 取引先を対象とする検索条件の準備
     * @return 取引先を対象とする検索条件
     */
    private static ObjectRecordSearchContext createAccountContext() {
        ObjectRecordSearchService service = new ObjectRecordSearchService();
        ObjectMetricCatalog.MetricDefinition definition = ObjectMetricCatalog.getDefinition(
            'accounts'
        );
        Schema.DescribeSObjectResult objectDescribe = Account.SObjectType.getDescribe(
            SObjectDescribeOptions.DEFERRED
        );
        Schema.DescribeFieldResult nameFieldDescribe = Account.Name.getDescribe();
        ObjectRecordSearchConfigWrapper config = service.createObjectConfig(
            definition,
            nameFieldDescribe,
            objectDescribe
        )
            .withDisplayFields(new List<ObjectRecordSearchFieldWrapper>{
                new ObjectRecordSearchFieldWrapper(
                    'Industry',
                    'Industry',
                    'text'
                )
            });
        return service.createSearchContext(
            config,
            nameFieldDescribe,
            objectDescribe
        );
    }
}