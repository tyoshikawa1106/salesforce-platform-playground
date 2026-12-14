/**
 * 汎用レコード検索画面
 */
@IsTest
private with sharing class ObjectRecordSearchResultWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 検索結果と次ページ有無を公開
     */
    @IsTest
    static void testWithPageState1() {
        ObjectRecordSearchConfigWrapper config = createConfigWrapper();
        ObjectRecordSearchResultWrapper wrapper;

        System.runAs(testAdminUser) {
            Test.startTest();

            wrapper = new ObjectRecordSearchResultWrapper(
                config,
                new List<ObjectRecordSearchRowWrapper>()
            )
                .withPageState(2, null, 50);

            Test.stopTest();
        }

        Assert.areEqual('accounts', wrapper.config.metricKey);
        Assert.areEqual(0, wrapper.records.size());
        Assert.areEqual(50, wrapper.pageSize);
        Assert.areEqual(2, wrapper.pageNumber);
        Assert.areEqual(50, wrapper.nextIndex);
        Assert.isFalse(wrapper.hasNextPage);
    }

    /**
     * null のレコード一覧と取得位置を既定値へ変換
     */
    @IsTest
    static void testWithPageState2() {
        ObjectRecordSearchResultWrapper wrapper;

        System.runAs(testAdminUser) {
            Test.startTest();

            wrapper = new ObjectRecordSearchResultWrapper(
                createConfigWrapper(),
                null
            )
                .withPageState(null, null, null);

            Test.stopTest();
        }

        Assert.isTrue(wrapper.records.isEmpty());
        Assert.areEqual(50, wrapper.pageSize);
        Assert.areEqual(1, wrapper.pageNumber);
        Assert.areEqual(0, wrapper.nextIndex);
        Assert.isFalse(wrapper.hasNextPage);
    }

    /**
     * 検索設定のテスト入力
     * @return 検索設定のテスト入力
     */
    private static ObjectRecordSearchConfigWrapper createConfigWrapper() {
        Schema.DescribeSObjectResult objectDescribe = Account.SObjectType.getDescribe(
            SObjectDescribeOptions.DEFERRED
        );
        return new ObjectRecordSearchConfigWrapper(
            ObjectMetricCatalog.getDefinition('accounts'),
            Account.Name.getDescribe(),
            objectDescribe
        )
            .withDisplayFields(new List<ObjectRecordSearchFieldWrapper>());
    }
}