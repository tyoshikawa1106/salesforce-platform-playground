/**
 * 汎用レコード検索画面
 */
@IsTest
private with sharing class ObjectRecordSearchSortSupportTest {
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * ソート指定なしの場合は既定ソート条件を作成
     */
    @IsTest
    static void testCreateSortSpec1() {
        ObjectRecordSearchContext context = createAccountContext();
        ObjectRecordSearchSortSupport.SortSpec sortSpec;

        System.runAs(testAdminUser) {
            Test.startTest();

            sortSpec = ObjectRecordSearchSortSupport.createSortSpec(
                context,
                new ObjectRecordSearchRequestWrapper()
            );

            Test.stopTest();
        }

        Assert.areEqual('Name', sortSpec.fieldApiName);
        Assert.areEqual('asc', sortSpec.direction);
    }

    /**
     * 許可項目のソート指定からソート条件を作成
     */
    @IsTest
    static void testCreateSortSpec2() {
        ObjectRecordSearchContext context = createAccountContext();
        ObjectRecordSearchRequestWrapper request = new ObjectRecordSearchRequestWrapper();
        request.sortBy = 'Industry';
        request.sortDirection = 'desc';
        ObjectRecordSearchSortSupport.SortSpec sortSpec;

        System.runAs(testAdminUser) {
            Test.startTest();

            sortSpec = ObjectRecordSearchSortSupport.createSortSpec(
                context,
                request
            );

            Test.stopTest();
        }

        Assert.areEqual('Industry', sortSpec.fieldApiName);
        Assert.areEqual('desc', sortSpec.direction);
    }

    /**
     * ソート不可項目は Name ソートへ切り替え
     */
    @IsTest
    static void testCreateSortSpec3() {
        ObjectRecordSearchContext context = createAccountContextWithDescription();
        ObjectRecordSearchRequestWrapper request = new ObjectRecordSearchRequestWrapper();
        request.sortBy = 'Description';
        ObjectRecordSearchSortSupport.SortSpec sortSpec;

        System.runAs(testAdminUser) {
            Test.startTest();

            sortSpec = ObjectRecordSearchSortSupport.createSortSpec(
                context,
                request
            );

            Test.stopTest();
        }

        Assert.areEqual('Name', sortSpec.fieldApiName);
    }

    /**
     * 内部状態のないソート要求は検索前に拒否
     */
    @IsTest
    static void testCreateSortSpec4() {
        System.runAs(testAdminUser) {
            Test.startTest();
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
        ObjectRecordSearchService service = new ObjectRecordSearchService();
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
        ObjectRecordSearchService service = new ObjectRecordSearchService();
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