/**
 * データボード画面
 */
@IsTest
private with sharing class ObjectMetricsOverviewSummaryWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 集計項目一覧の保持と未設定時の初期値を確認
     */
    @IsTest
    static void testObjectMetricsOverviewSummaryWrapper() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 指定されたメトリクス行をサマリーに保持
            List<ObjectMetricsOverviewItemWrapper> items = new List<ObjectMetricsOverviewItemWrapper>{
                new ObjectMetricsOverviewItemWrapper(
                    ObjectMetricCatalog.getDefinition('accounts'),
                    new ObjectMetricsOverviewService.ObjectMetricCount(1)
                )
            };
            ObjectMetricsOverviewSummaryWrapper populatedWrapper;

            populatedWrapper = new ObjectMetricsOverviewSummaryWrapper(items);

            Assert.areEqual(1, populatedWrapper.metrics.size());
            Assert.areEqual('accounts', populatedWrapper.metrics[0].key);

            // null のメトリクス行は空リストに初期化
            ObjectMetricsOverviewSummaryWrapper emptyWrapper;

            emptyWrapper = new ObjectMetricsOverviewSummaryWrapper(null);

            Assert.areEqual(0, emptyWrapper.metrics.size());
            Test.stopTest();
        }
    }
}