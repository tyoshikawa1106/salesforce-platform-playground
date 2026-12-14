/**
 * データボード画面
 */
@IsTest
private with sharing class ObjectMetricsOverviewSummaryWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 指定されたメトリクス行をサマリーに保持
     */
    @IsTest
    static void testObjectMetricsOverviewSummaryWrapper1() {
        List<ObjectMetricsOverviewItemWrapper> items = new List<ObjectMetricsOverviewItemWrapper>{
            new ObjectMetricsOverviewItemWrapper(
                ObjectMetricCatalog.getDefinition('accounts'),
                new ObjectMetricsOverviewService.ObjectMetricCount(1)
            )
        };
        ObjectMetricsOverviewSummaryWrapper wrapper;

        System.runAs(testAdminUser) {
            Test.startTest();

            wrapper = new ObjectMetricsOverviewSummaryWrapper(items);

            Test.stopTest();
        }

        Assert.areEqual(1, wrapper.metrics.size());
        Assert.areEqual('accounts', wrapper.metrics[0].key);
    }

    /**
     * null のメトリクス行は空リストに初期化
     */
    @IsTest
    static void testObjectMetricsOverviewSummaryWrapper2() {
        ObjectMetricsOverviewSummaryWrapper wrapper;

        System.runAs(testAdminUser) {
            Test.startTest();

            wrapper = new ObjectMetricsOverviewSummaryWrapper(null);

            Test.stopTest();
        }

        Assert.areEqual(0, wrapper.metrics.size());
    }
}