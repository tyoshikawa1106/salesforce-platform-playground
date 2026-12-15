/**
 * データボード画面
 */
@IsTest
private with sharing class ObjectMetricsOverviewServiceTest {

    private static ObjectMetricsOverviewService service = new ObjectMetricsOverviewService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 定義順の集計結果と件数未取得時の表示を確認
     */
    @IsTest
    static void testCreateObjectMetrics() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // メトリクス定義順でサマリーを作成
            Map<String, ObjectMetricsOverviewService.ObjectMetricCount> metricValues = createMetricValues();

            ObjectMetricsOverviewSummaryWrapper orderedSummary;

            // カタログ順の画面表示用サマリへ集計値を変換
            orderedSummary = service.createObjectMetrics(metricValues);

            Assert.areEqual(ObjectMetricCatalog.getDefinitions().size(), orderedSummary.metrics.size());
            Assert.areEqual('accounts', orderedSummary.metrics[0].key);
            Assert.areEqual(50000, orderedSummary.metrics[0].value);
            Assert.areEqual('standard:account', orderedSummary.metrics[0].iconName);
            Assert.isTrue(orderedSummary.metrics[0].capped);
            Assert.areEqual('contacts', orderedSummary.metrics[1].key);
            Assert.areEqual(34, orderedSummary.metrics[1].value);
            Assert.isFalse(orderedSummary.metrics[1].capped);
            Assert.areEqual('leads', orderedSummary.metrics[2].key);
            Assert.areEqual('users', orderedSummary.metrics[26].key);

            // メトリクス件数が null の場合は 0 件サマリーを作成
            ObjectMetricsOverviewSummaryWrapper missingSummary;

            // 集計値がない場合のゼロ埋めサマリを生成
            missingSummary = service.createObjectMetrics(null);

            Assert.areEqual(ObjectMetricCatalog.getDefinitions().size(), missingSummary.metrics.size());
            Assert.areEqual(0, missingSummary.metrics[0].value);
            Assert.isFalse(missingSummary.metrics[0].capped);
            Test.stopTest();
        }
    }

    /**
     * 件数取得計画から未定義の要素と参照できない対象を除外
     */
    @IsTest
    static void testCreateCountQueries1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // カタログ定義と参照権限から件数 SOQL を作成
            ObjectMetricCatalog.MetricDefinition accountDefinition = ObjectMetricCatalog.getDefinition(
                'accounts'
            );
            List<ObjectMetricCatalog.MetricDefinition> definitions = new List<ObjectMetricCatalog.MetricDefinition>{
                accountDefinition
            };
            List<ObjectMetricsOverviewService.CountQuery> validCountQueries;

            validCountQueries = service.createCountQueries(definitions);

            Integer countQueryCount = validCountQueries.size();
            String query = validCountQueries[0].query;
            Boolean targetsAccount = query.contains('FROM' +
                ' Account');
            Boolean usesUserMode = query.contains('WITH USER_MODE');
            Boolean hasDisplayLimit = query.contains('LIMIT 50000');
            Assert.areEqual(1, countQueryCount);
            Assert.isTrue(targetsAccount);
            Assert.isTrue(usesUserMode);
            Assert.isTrue(hasDisplayLimit);

            // null の定義を空の件数取得計画へ変換
            List<ObjectMetricsOverviewService.CountQuery> missingCountQueries;

            missingCountQueries = service.createCountQueries(
                new List<ObjectMetricCatalog.MetricDefinition>{ null }
            );

            Assert.areEqual('', missingCountQueries[0].metricKey);
            Assert.areEqual('', missingCountQueries[0].query);

            // null の定義一覧を空の件数取得計画へ変換
            List<ObjectMetricsOverviewService.CountQuery> emptyCountQueries;

            emptyCountQueries = service.createCountQueries(null);

            Assert.isTrue(emptyCountQueries.isEmpty());
            Test.stopTest();
        }
    }

    /**
     * 未取得の件数と表示上限前後の値を確認
     */
    @IsTest
    static void testCreateMetricValues() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // null と不足した件数結果を安全なゼロ件へ変換
            ObjectMetricCatalog.MetricDefinition missingAccountDefinition = ObjectMetricCatalog.getDefinition(
                'accounts'
            );
            List<ObjectMetricsOverviewService.CountQuery> missingCountQueries = service.createCountQueries(
                new List<ObjectMetricCatalog.MetricDefinition>{ null, missingAccountDefinition }
            );
            Map<String, ObjectMetricsOverviewService.ObjectMetricCount> emptyValues;
            Map<String, ObjectMetricsOverviewService.ObjectMetricCount> missingMetricValues;

            emptyValues = service.createMetricValues(null, null);
            missingMetricValues = service.createMetricValues(missingCountQueries, null);

            Assert.isTrue(emptyValues.isEmpty());
            Assert.areEqual(1, missingMetricValues.size());
            Assert.areEqual(0, missingMetricValues.get('accounts').value);
            Assert.isFalse(missingMetricValues.get('accounts').available);
            Assert.isFalse(missingMetricValues.get('accounts').capped);

            // 表示上限以上の件数を capped 状態へ変換
            ObjectMetricCatalog.MetricDefinition cappedAccountDefinition = ObjectMetricCatalog.getDefinition(
                'accounts'
            );
            List<ObjectMetricCatalog.MetricDefinition> definitions = new List<ObjectMetricCatalog.MetricDefinition>{
                cappedAccountDefinition
            };
            List<ObjectMetricsOverviewService.CountQuery> cappedCountQueries = service.createCountQueries(definitions);
            Map<String, ObjectMetricsOverviewService.ObjectMetricCount> cappedMetricValues;

            cappedMetricValues = service.createMetricValues(cappedCountQueries, new List<ObjectMetricsOverviewService.ObjectMetricCount>{ new ObjectMetricsOverviewService.ObjectMetricCount(50000) });

            ObjectMetricsOverviewService.ObjectMetricCount accountMetric = cappedMetricValues.get('accounts');
            Assert.areEqual(50000, accountMetric.value);
            Assert.isTrue(accountMetric.capped);
            Test.stopTest();
        }
    }

    /**
     * 件数取得計画が明示上限を超える場合は拒否
     */
    @IsTest
    static void testCreateCountQueries2() {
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