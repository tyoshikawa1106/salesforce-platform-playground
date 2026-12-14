/**
 * データボード画面
 */
@IsTest
private with sharing class ObjectMetricsOverviewQueryRunnerTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 異なる SObject の件数取得計画を順番に実行
     */
    @IsTest
    static void testExecute1() {
        Account accountRecord = new Account(Name = 'Coordinator 件数取引先');
        insert accountRecord;
        insert new Contact(AccountId = accountRecord.Id, LastName = 'Coordinator 件数責任者');
        ObjectMetricsOverviewService service = new ObjectMetricsOverviewService();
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
        List<ObjectMetricsOverviewService.CountQuery> countQueries = service.createCountQueries(
            definitions
        );
        List<ObjectMetricsOverviewService.ObjectMetricCount> visibleRecordCounts;
        Integer executedQueryCount;
        ObjectMetricsOverviewQueryRunner queryCoordinator = new ObjectMetricsOverviewQueryRunner();

        System.runAs(testAdminUser) {
            Test.startTest();
            Integer queryCountBeforeExecution = Limits.getQueries();

            visibleRecordCounts = queryCoordinator.execute(countQueries);
            executedQueryCount = Limits.getQueries() - queryCountBeforeExecution;

            Test.stopTest();
        }

        // 取得計画と結果の件数対応を確認
        Integer resultCount = visibleRecordCounts.size();
        Assert.areEqual(2, resultCount);
        Assert.areEqual(1, visibleRecordCounts[0].value);
        Assert.areEqual(1, visibleRecordCounts[1].value);
        Assert.areEqual(2, executedQueryCount);
    }

    /**
     * null の取得計画は SOQL を実行せず空結果を返却
     */
    @IsTest
    static void testExecute2() {
        List<ObjectMetricsOverviewService.ObjectMetricCount> visibleRecordCounts;
        ObjectMetricsOverviewQueryRunner queryCoordinator = new ObjectMetricsOverviewQueryRunner();

        System.runAs(testAdminUser) {
            Test.startTest();

            visibleRecordCounts = queryCoordinator.execute(null);

            Test.stopTest();
        }

        // null 入力で結果が追加されていないことを確認
        Integer resultCount = visibleRecordCounts.size();
        Assert.areEqual(0, resultCount);
    }

    /**
     * null の取得計画要素は SOQL を実行せず未取得を返却
     */
    @IsTest
    static void testExecute3() {
        List<ObjectMetricsOverviewService.ObjectMetricCount> visibleRecordCounts;
        Integer executedQueryCount;
        ObjectMetricsOverviewQueryRunner queryCoordinator = new ObjectMetricsOverviewQueryRunner();

        System.runAs(testAdminUser) {
            Test.startTest();
            Integer queryCountBeforeExecution = Limits.getQueries();

            visibleRecordCounts = queryCoordinator.execute(
                new List<ObjectMetricsOverviewService.CountQuery>{ null }
            );
            executedQueryCount = Limits.getQueries() - queryCountBeforeExecution;

            Test.stopTest();
        }

        Assert.isFalse(visibleRecordCounts[0].available);
        Assert.areEqual(0, executedQueryCount);
    }

    /**
     * 一つの取得失敗を正常なゼロ件と区別して他のカードを継続
     */
    @IsTest
    static void testExecute4() {
        ObjectMetricsOverviewQueryRunner coordinator = new ObjectMetricsOverviewQueryRunner();
        // 本体の非公開コンストラクタを広げず取得失敗の入力だけを再現
        List<ObjectMetricsOverviewService.CountQuery> plans = (List<ObjectMetricsOverviewService.CountQuery>) JSON.deserialize(
            '[{"metricKey":"invalid","query":"SELECT COUNT() FROM MissingMetricObject__c WITH USER_MODE"},' +
            '{"metricKey":"accounts","query":"SELECT COUNT() FROM Account WITH USER_MODE"}]',
            List<ObjectMetricsOverviewService.CountQuery>.class
        );
        System.runAs(testAdminUser) {
            Test.startTest();
            List<ObjectMetricsOverviewService.ObjectMetricCount> counts = coordinator.execute(plans);
            Test.stopTest();
            Assert.areEqual(2, counts.size());
            Assert.isFalse(counts[0].available);
            Assert.isTrue(counts[1].available);
            Assert.areEqual(0, counts[1].value);
        }
    }

    /**
     * SOQL枠の不足を実際に制限まで消費せず検証
     */
    @IsTest
    static void testExecuteWithBudget() {
        System.runAs(testAdminUser) {
            List<ObjectMetricsOverviewService.CountQuery> plans = new List<ObjectMetricsOverviewService.CountQuery>{ null, null };
            Test.startTest();
            try {
                new ObjectMetricsOverviewQueryRunner().executeWithBudget(plans, 1);
                Assert.fail();
            } catch (IllegalArgumentException e) {
                Assert.isTrue(e.getMessage().contains('SOQL 枠が不足'));
            }
            Assert.areEqual(0, Limits.getQueries());
            Test.stopTest();
        }
    }

}