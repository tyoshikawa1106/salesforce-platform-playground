/**
 * 汎用レコード検索画面
 */
@IsTest
private with sharing class ObjectRecordSearchSortSupportTest {

    private static ObjectRecordSearchService service = new ObjectRecordSearchService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * ソート指定の有無、対象外の項目と内部状態の欠落を検証
     */
    @IsTest
    static void testCreateSortSpec() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // ソート指定なしの場合は既定ソート条件を作成
            ObjectRecordSearchContext defaultOrderContext = createAccountContext();
            ObjectRecordSearchSortSupport.SortSpec defaultOrderSortSpec;

            defaultOrderSortSpec = ObjectRecordSearchSortSupport.createSortSpec(
                defaultOrderContext,
                new ObjectRecordSearchRequestWrapper()
            );

            Assert.areEqual('Name', defaultOrderSortSpec.fieldApiName);
            Assert.areEqual('asc', defaultOrderSortSpec.direction);

            // 許可項目のソート指定からソート条件を作成
            ObjectRecordSearchContext validContext = createAccountContext();
            ObjectRecordSearchRequestWrapper validRequest = new ObjectRecordSearchRequestWrapper();
            validRequest.sortBy = 'Industry';
            validRequest.sortDirection = 'desc';
            ObjectRecordSearchSortSupport.SortSpec validSortSpec;

            validSortSpec = ObjectRecordSearchSortSupport.createSortSpec(
                validContext,
                validRequest
            );

            Assert.areEqual('Industry', validSortSpec.fieldApiName);
            Assert.areEqual('desc', validSortSpec.direction);

            // ソート不可項目は Name ソートへ切り替え
            ObjectRecordSearchContext deniedContext = createAccountContextWithDescription();
            ObjectRecordSearchRequestWrapper deniedRequest = new ObjectRecordSearchRequestWrapper();
            deniedRequest.sortBy = 'Description';
            ObjectRecordSearchSortSupport.SortSpec deniedSortSpec;

            deniedSortSpec = ObjectRecordSearchSortSupport.createSortSpec(
                deniedContext,
                deniedRequest
            );

            Assert.areEqual('Name', deniedSortSpec.fieldApiName);

            // ソート不可の項目を既定列に替えても指定方向を維持
            deniedRequest.sortDirection = 'DESC';
            ObjectRecordSearchSortSupport.SortSpec fallback = ObjectRecordSearchSortSupport.createSortSpec(deniedContext, deniedRequest);
            Assert.areEqual('Name', fallback.fieldApiName);
            Assert.areEqual('desc', fallback.direction);

            // 内部状態のないソート要求は検索前に拒否
            try {
                ObjectRecordSearchSortSupport.createSortSpec(null, null);
                Assert.fail();
            } catch (IllegalArgumentException e) {
                Assert.isTrue(e.getMessage().contains('検索状態'));
            }
            Test.stopTest();
        }
    }

    /**
     * 取引先を対象とする検索条件の準備
     * @return 取引先を対象とする検索条件
     */
    private static ObjectRecordSearchContext createAccountContext() {
        ObjectMetricCatalog.MetricDefinition definition = ObjectMetricCatalog.getDefinition(
            'accounts'
        );
        Schema.DescribeSObjectResult objectDescribe = Account.SObjectType.getDescribe(
            SObjectDescribeOptions.DEFERRED
        );
        ObjectRecordSearchConfigWrapper config = service.createObjectConfig(
            definition,
            objectDescribe.fields.getMap().get('Name').getDescribe(),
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
            objectDescribe.fields.getMap().get('Name').getDescribe(),
            objectDescribe
        );
    }

    /**
     * 説明項目を含む取引先の検索条件
     * @return 説明項目を含む取引先の検索条件
     */
    private static ObjectRecordSearchContext createAccountContextWithDescription() {
        ObjectMetricCatalog.MetricDefinition definition = ObjectMetricCatalog.getDefinition(
            'accounts'
        );
        Schema.DescribeSObjectResult objectDescribe = Account.SObjectType.getDescribe(
            SObjectDescribeOptions.DEFERRED
        );
        Schema.DescribeFieldResult nameFieldDescribe = objectDescribe.fields
            .getMap()
            .get('Name')
            .getDescribe();
        ObjectRecordSearchConfigWrapper config = service.createObjectConfig(
            definition,
            nameFieldDescribe,
            objectDescribe
        )
            .withDisplayFields(new List<ObjectRecordSearchFieldWrapper>{
                new ObjectRecordSearchFieldWrapper(
                    'Description',
                    'Description',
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