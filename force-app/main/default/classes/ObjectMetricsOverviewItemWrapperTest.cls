/**
 * データボード画面
 */
@IsTest
private with sharing class ObjectMetricsOverviewItemWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 定義と件数から表示用メトリクス行を作成
     */
    @IsTest
    static void testObjectMetricsOverviewItemWrapper1() {
        ObjectMetricCatalog.MetricDefinition definition = ObjectMetricCatalog.getDefinition(
            'accounts'
        );
        ObjectMetricsOverviewItemWrapper wrapper;

        System.runAs(testAdminUser) {
            Test.startTest();

            wrapper = new ObjectMetricsOverviewItemWrapper(
                definition,
                new ObjectMetricsOverviewService.ObjectMetricCount(50000)
            );

            Test.stopTest();
        }

        Assert.areEqual('accounts', wrapper.key);
        Assert.areEqual('Account', wrapper.objectApiName);
        Assert.areEqual('取引先', wrapper.label);
        Assert.areEqual('standard:account', wrapper.iconName);
        Assert.areEqual(50000, wrapper.value);
        Assert.isTrue(wrapper.capped);
    }

    /**
     * 件数が未取得のメトリクスは 0 件として表示
     */
    @IsTest
    static void testObjectMetricsOverviewItemWrapper2() {
        ObjectMetricCatalog.MetricDefinition definition = ObjectMetricCatalog.getDefinition(
            'contacts'
        );
        ObjectMetricsOverviewItemWrapper wrapper;

        System.runAs(testAdminUser) {
            Test.startTest();

            wrapper = new ObjectMetricsOverviewItemWrapper(definition, null);

            Test.stopTest();
        }

        Assert.areEqual(0, wrapper.value);
        Assert.isFalse(wrapper.capped);
    }
}