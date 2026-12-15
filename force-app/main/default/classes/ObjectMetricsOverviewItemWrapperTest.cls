/**
 * データボード画面
 */
@IsTest
private with sharing class ObjectMetricsOverviewItemWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 定義と件数の有無に応じた表示情報を確認
     */
    @IsTest
    static void testObjectMetricsOverviewItemWrapper() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 定義と件数から表示用メトリクス行を作成
            ObjectMetricCatalog.MetricDefinition countedDefinition = ObjectMetricCatalog.getDefinition(
                'accounts'
            );
            ObjectMetricsOverviewItemWrapper countedWrapper;

            countedWrapper = new ObjectMetricsOverviewItemWrapper(
                countedDefinition,
                new ObjectMetricsOverviewService.ObjectMetricCount(50000)
            );

            Assert.areEqual('accounts', countedWrapper.key);
            Assert.areEqual('Account', countedWrapper.objectApiName);
            Assert.areEqual('取引先', countedWrapper.label);
            Assert.areEqual('standard:account', countedWrapper.iconName);
            Assert.areEqual(50000, countedWrapper.value);
            Assert.isTrue(countedWrapper.capped);

            // 件数が未取得のメトリクスは 0 件として表示
            ObjectMetricCatalog.MetricDefinition missingDefinition = ObjectMetricCatalog.getDefinition(
                'contacts'
            );
            ObjectMetricsOverviewItemWrapper missingWrapper;

            missingWrapper = new ObjectMetricsOverviewItemWrapper(missingDefinition, null);

            Assert.areEqual(0, missingWrapper.value);
            Assert.isFalse(missingWrapper.capped);
            Test.stopTest();
        }
    }
}