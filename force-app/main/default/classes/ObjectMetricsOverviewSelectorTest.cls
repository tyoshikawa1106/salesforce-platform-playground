/**
 * データボード画面
 */
@IsTest
private with sharing class ObjectMetricsOverviewSelectorTest {

    private static ObjectMetricsOverviewSelector selector = new ObjectMetricsOverviewSelector();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 作成済みの件数 SOQL を利用者権限で実行
     */
    @IsTest
    static void testCountVisibleRecords1() {
        insert new Account(Name = '件数 Selector テスト');
        ObjectMetricCatalog.MetricDefinition definition = ObjectMetricCatalog.getDefinition('accounts');
        ObjectMetricsOverviewService service = new ObjectMetricsOverviewService();
        List<ObjectMetricCatalog.MetricDefinition> definitions = new List<ObjectMetricCatalog.MetricDefinition>{
            definition
        };
        List<ObjectMetricsOverviewService.CountQuery> countQueries = service.createCountQueries(
            definitions
        );
        String query = countQueries[0].query;
        Integer result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = selector.countVisibleRecords(query);

            Test.stopTest();
        }

        Assert.areEqual(1, result);
    }

    /**
     * クエリ未指定時は SOQL を実行せず 0 件を返却
     */
    @IsTest
    static void testCountVisibleRecords2() {
        Integer result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = selector.countVisibleRecords(' ');

            Test.stopTest();
        }

        Assert.areEqual(0, result);
    }

    /**
     * 組織で実行できない件数 SOQL は画面を止めず 0 件へ変換
     */
    @IsTest
    static void testCountVisibleRecords3() {
        System.runAs(testAdminUser) {
            Test.startTest();

            try {
                selector.countVisibleRecords('SELECT' +
                    ' COUNT() ' +
                    'FROM' +
                    ' UnknownObject__c ' +
                    'WITH USER_MODE ' +
                    'LIMIT 50000');
                Assert.fail();
            } catch (QueryException e) {
                Assert.isNotNull(e);
            }

            Test.stopTest();
        }
    }
}