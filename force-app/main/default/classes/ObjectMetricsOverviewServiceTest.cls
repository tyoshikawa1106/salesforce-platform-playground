/**
 * データボード画面
 */
@IsTest
private with sharing class ObjectMetricsOverviewServiceTest {

    private static ObjectMetricsOverviewService service = new ObjectMetricsOverviewService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * メトリクス定義順でサマリーを作成
     */
    @IsTest
    static void testCreateObjectMetrics1() {
        // 準備
        Map<String, ObjectMetricsOverviewService.ObjectMetricCount> metricValues = createMetricValues();

        // 実行
        ObjectMetricsOverviewSummaryWrapper summary;

        System.runAs(testAdminUser) {
            Test.startTest();

            // カタログ順の画面表示用サマリへ集計値を変換
            summary = service.createObjectMetrics(metricValues);

            Test.stopTest();
        }

        // 検証
        Assert.areEqual(ObjectMetricCatalog.getDefinitions().size(), summary.metrics.size());
        Assert.areEqual('accounts', summary.metrics[0].key);
        Assert.areEqual(50000, summary.metrics[0].value);
        Assert.areEqual('standard:account', summary.metrics[0].iconName);
        Assert.isTrue(summary.metrics[0].capped);
        Assert.areEqual('contacts', summary.metrics[1].key);
        Assert.areEqual(34, summary.metrics[1].value);
        Assert.isFalse(summary.metrics[1].capped);
        Assert.areEqual('leads', summary.metrics[2].key);
        Assert.areEqual('users', summary.metrics[26].key);
    }

    /**
     * メトリクス件数が null の場合は 0 件サマリーを作成
     */
    @IsTest
    static void testCreateObjectMetrics2() {
        // 実行
        ObjectMetricsOverviewSummaryWrapper summary;

        System.runAs(testAdminUser) {
            Test.startTest();

            // 集計値がない場合のゼロ埋めサマリを生成
            summary = service.createObjectMetrics(null);

            Test.stopTest();
        }

        // 検証
        Assert.areEqual(ObjectMetricCatalog.getDefinitions().size(), summary.metrics.size());
        Assert.areEqual(0, summary.metrics[0].value);
        Assert.isFalse(summary.metrics[0].capped);
    }

    /**
     * カタログ定義と参照権限から件数 SOQL を作成
     */
    @IsTest
    static void testCreateCountQueries1() {
        ObjectMetricCatalog.MetricDefinition accountDefinition = ObjectMetricCatalog.getDefinition(
            'accounts'
        );
        List<ObjectMetricCatalog.MetricDefinition> definitions = new List<ObjectMetricCatalog.MetricDefinition>{
            accountDefinition
        };
        List<ObjectMetricsOverviewService.CountQuery> countQueries;

        System.runAs(testAdminUser) {
            Test.startTest();

            countQueries = service.createCountQueries(definitions);

            Test.stopTest();
        }

        Integer countQueryCount = countQueries.size();
        String query = countQueries[0].query;
        Boolean targetsAccount = query.contains('FROM' +
            ' Account');
        Boolean usesUserMode = query.contains('WITH USER_MODE');
        Boolean hasDisplayLimit = query.contains('LIMIT 50000');
        Assert.areEqual(1, countQueryCount);
        Assert.isTrue(targetsAccount);
        Assert.isTrue(usesUserMode);
        Assert.isTrue(hasDisplayLimit);
    }

    /**
     * null の定義を空の件数取得計画へ変換
     */
    @IsTest
    static void testCreateCountQueries2() {
        List<ObjectMetricsOverviewService.CountQuery> countQueries;

        System.runAs(testAdminUser) {
            Test.startTest();

            countQueries = service.createCountQueries(
                new List<ObjectMetricCatalog.MetricDefinition>{ null }
            );

            Test.stopTest();
        }

        Assert.areEqual('', countQueries[0].metricKey);
        Assert.areEqual('', countQueries[0].query);
    }

    /**
     * null の定義一覧を空の件数取得計画へ変換
     */
    @IsTest
    static void testCreateCountQueries3() {
        List<ObjectMetricsOverviewService.CountQuery> countQueries;

        System.runAs(testAdminUser) {
            Test.startTest();

            countQueries = service.createCountQueries(null);

            Test.stopTest();
        }

        Assert.isTrue(countQueries.isEmpty());
    }

    /**
     * null と不足した件数結果を安全なゼロ件へ変換
     */
    @IsTest
    static void testCreateMetricValues1() {
        ObjectMetricCatalog.MetricDefinition accountDefinition = ObjectMetricCatalog.getDefinition(
            'accounts'
        );
        List<ObjectMetricsOverviewService.CountQuery> countQueries = service.createCountQueries(
            new List<ObjectMetricCatalog.MetricDefinition>{ null, accountDefinition }
        );
        Map<String, ObjectMetricsOverviewService.ObjectMetricCount> emptyValues;
        Map<String, ObjectMetricsOverviewService.ObjectMetricCount> metricValues;

        System.runAs(testAdminUser) {
            Test.startTest();

            emptyValues = service.createMetricValues(null, null);
            metricValues = service.createMetricValues(countQueries, null);

            Test.stopTest();
        }

        Assert.isTrue(emptyValues.isEmpty());
        Assert.areEqual(1, metricValues.size());
        Assert.areEqual(0, metricValues.get('accounts').value);
        Assert.isFalse(metricValues.get('accounts').available);
        Assert.isFalse(metricValues.get('accounts').capped);
    }

    /**
     * 表示上限以上の件数を capped 状態へ変換
     */
    @IsTest
    static void testCreateMetricValues2() {
        ObjectMetricCatalog.MetricDefinition accountDefinition = ObjectMetricCatalog.getDefinition(
            'accounts'
        );
        List<ObjectMetricCatalog.MetricDefinition> definitions = new List<ObjectMetricCatalog.MetricDefinition>{
            accountDefinition
        };
        List<ObjectMetricsOverviewService.CountQuery> countQueries = service.createCountQueries(definitions);
        Map<String, ObjectMetricsOverviewService.ObjectMetricCount> metricValues;

        System.runAs(testAdminUser) {
            Test.startTest();

            metricValues = service.createMetricValues(countQueries, new List<ObjectMetricsOverviewService.ObjectMetricCount>{ new ObjectMetricsOverviewService.ObjectMetricCount(50000) });

            Test.stopTest();
        }

        ObjectMetricsOverviewService.ObjectMetricCount accountMetric = metricValues.get('accounts');
        Assert.areEqual(50000, accountMetric.value);
        Assert.isTrue(accountMetric.capped);
    }

    /**
     * 件数取得計画が明示上限を超える場合は拒否
     */
    @IsTest
    static void testCreateCountQueries4() {
        ObjectMetricsOverviewService service = new ObjectMetricsOverviewService(2);
        List<ObjectMetricCatalog.MetricDefinition> definitions = new List<ObjectMetricCatalog.MetricDefinition>();
        ObjectMetricCatalog.MetricDefinition accountDefinition = ObjectMetricCatalog.getDefinition(
            'accounts'
        );
        definitions.addAll(new List<ObjectMetricCatalog.MetricDefinition>{ accountDefinition, accountDefinition });

        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.areEqual(2, service.createCountQueries(definitions).size());
            definitions.add(accountDefinition);
            try {
                service.createCountQueries(definitions);
                Assert.fail();
            } catch (IllegalArgumentException e) {
                String errorMessage = e.getMessage();
                Assert.isNotNull(errorMessage);
            }
            Test.stopTest();
        }
    }

    /**
     * メタデータの存在と権限を別々に検証
     */
    @IsTest
    static void testCreateCountQuery() {
        System.runAs(testAdminUser) {
            ObjectMetricCatalog.MetricDefinition definition = ObjectMetricCatalog.getDefinition('accounts');
            Test.startTest();
            Assert.areEqual('', service.createCountQuery(definition, false, true));
            Assert.areEqual('', service.createCountQuery(definition, true, false));
            Assert.isTrue(service.createCountQuery(definition, true, true).contains('WITH USER_MODE'));
            Test.stopTest();
        }
    }

    /**
     * サマリ組み立て用の上限到達件数と通常件数を作成
     *
     * @return メトリクスキーごとの件数と上限到達状態
     */
    private static Map<String, ObjectMetricsOverviewService.ObjectMetricCount> createMetricValues() {
        ObjectMetricCatalog.MetricDefinition accountDefinition = ObjectMetricCatalog.getDefinition(
            'accounts'
        );
        ObjectMetricCatalog.MetricDefinition contactDefinition = ObjectMetricCatalog.getDefinition(
            'contacts'
        );
        List<ObjectMetricCatalog.MetricDefinition> definitions = new List<ObjectMetricCatalog.MetricDefinition>{
            accountDefinition,
            contactDefinition
        };
        List<ObjectMetricsOverviewService.CountQuery> countQueries = service.createCountQueries(definitions);
        Map<String, ObjectMetricsOverviewService.ObjectMetricCount> metricValues = service.createMetricValues(
            countQueries,
            new List<ObjectMetricsOverviewService.ObjectMetricCount>{ new ObjectMetricsOverviewService.ObjectMetricCount(50000), new ObjectMetricsOverviewService.ObjectMetricCount(34) }
        );
        return metricValues;
    }
}