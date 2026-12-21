/**
 * 設定変更履歴エクスプローラー画面
 */
@IsTest
private with sharing class SetupAuditTrailExplorerControllerTest {
    private static SetupAuditTrailExplorerService service = new SetupAuditTrailExplorerService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 出力項目の表示ラベルの取得
     */
    @IsTest
    static void testGetColumnLabels() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Map<String, String> labels = SetupAuditTrailExplorerController.getColumnLabels();
            Test.stopTest();
            Assert.areEqual(
                new Set<String>{
                    'CreatedDate',
                    'Username',
                    'ResponsibleNamespacePrefix',
                    'Action',
                    'Display',
                    'Section',
                    'DelegateUser',
                    'Id',
                    'CreatedById',
                    'SystemModstamp',
                    'CreatedByContext',
                    'CreatedByIssuer'
                },
                labels.keySet()
            );
            Assert.areEqual(User.Username.getDescribe().getLabel(), labels.get('Username'));
            Assert.areEqual(SetupAuditTrail.Action.getDescribe().getLabel(), labels.get('Action'));
            Assert.areEqual(SetupAuditTrail.Display.getDescribe().getLabel(), labels.get('Display'));
        }
    }

    /**
     * 基準日時と期間末の早い方を検索上限に使用
     */
    @IsTest
    static void testReadCriteria() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Date month = Date.today().toStartOfMonth();
            Datetime cutoff = SetupAuditTrailExplorerController.startSearch();
            Map<String, Object> query = new Map<String, Object>{ 'monthStart' => month, 'cutoff' => cutoff };
            Assert.areEqual(cutoff, SetupAuditTrailExplorerController.readCriteria(JSON.serialize(query)).endAt);
            query.put('monthStart', month.addMonths(-1));
            Assert.areEqual(
                service.getMidnight(month),
                SetupAuditTrailExplorerController.readCriteria(JSON.serialize(query)).endAt
            );
            Test.stopTest();
        }
    }

    /**
     * 月・日・検索結果の取得とCSV出力時の上限日時を確認
     */
    @IsTest
    static void testLoad() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 履歴のない月のCSV出力
            Datetime beforeRequest = System.now();
            SetupAuditTrailExplorerWrapper csvResult = SetupAuditTrailExplorerController.load(
                JSON.serialize(new Map<String, Object>{ 'monthStart' => Date.newInstance(2000, 1, 1), 'csv' => true })
            );
            Assert.isTrue(csvResult.cutoff >= beforeRequest && csvResult.cutoff <= System.now());
            Assert.areEqual(0, csvResult.records.size());
            Assert.isNull(csvResult.nextId);

            // 月単位のエクスポート基準日時の維持
            Datetime cutoff = Datetime.newInstanceGMT(2000, 1, 12, 0, 0, 0);
            SetupAuditTrailExplorerWrapper page = SetupAuditTrailExplorerController.load(
                JSON.serialize(new Map<String, Object>{
                    'monthStart' => Date.newInstance(2000, 1, 1),
                    'csv' => true,
                    'cutoff' => cutoff,
                    'nextTime' => cutoff,
                    'nextId' => UserInfo.getUserId()
                })
            );
            Assert.areEqual(cutoff, page.cutoff);

            // 不正な検索条件の拒否
            Integer queriesBeforeInvalidRequest = Limits.getQueries();
            try {
                SetupAuditTrailExplorerController.load('{');
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.areEqual(queriesBeforeInvalidRequest + 1, Limits.getQueries());
            }

            // 一致する履歴がない検索索引
            SetupAuditTrailExplorerWrapper filteredResult = SetupAuditTrailExplorerController.load(
                '{"monthStart":"2000-01-01","matchIndex":true}'
            );
            Assert.isTrue(filteredResult.records.isEmpty());
            Assert.isNull(filteredResult.nextId);

            // 対象月に履歴がない場合の一覧取得
            SetupAuditTrailExplorerWrapper monthResult = SetupAuditTrailExplorerController.load(
                JSON.serialize(new Map<String, Object>{ 'monthStart' => Date.newInstance(2000, 1, 1) })
            );
            Assert.areEqual(0, monthResult.records.size());

            // 対象日に履歴がない場合のグラフ取得
            SetupAuditTrailExplorerWrapper dayResult = SetupAuditTrailExplorerController.load(
                JSON.serialize(new Map<String, Object>{
                    'monthStart' => Date.newInstance(2000, 1, 1),
                    'day' => Date.newInstance(2000, 1, 2),
                    'chart' => true
                })
            );
            Assert.areEqual(0, dayResult.buckets.size());
            Test.stopTest();
        }
    }

    /**
     * 履歴出力の初回と継続時の取得上限を確認
     */
    @IsTest
    static void testExportAllHistory() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 収録件数にかかわらず、権限確認とCSV明細は各一度だけ照会
            Integer beforeQueries = Limits.getQueries();
            Datetime beforeRequest = System.now();
            SetupAuditTrailExplorerWrapper initialResult = SetupAuditTrailExplorerController.exportAllHistory(
                null,
                null,
                null
            );
            Datetime afterRequest = System.now();
            Assert.areEqual(beforeQueries + 2, Limits.getQueries());
            Assert.isTrue(initialResult.cutoff >= beforeRequest && initialResult.cutoff <= afterRequest);

            // 継続ページへの取得上限の引き継ぎ
            Datetime cutoff = Datetime.newInstanceGMT(2000, 1, 1, 0, 0, 0);
            SetupAuditTrailExplorerWrapper continuedResult = SetupAuditTrailExplorerController.exportAllHistory(
                cutoff,
                UserInfo.getUserId(),
                System.now()
            );
            Assert.areEqual(cutoff, continuedResult.cutoff);
            Assert.isTrue(continuedResult.records.isEmpty());
            Assert.isNull(continuedResult.nextId);
            Test.stopTest();
        }
    }

    /**
     * 対象月に含まれる重複のない検索候補
     */
    @IsTest
    static void testLoadOptionsAt1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            SetupAuditTrailExplorerWrapper result =
                SetupAuditTrailExplorerController.loadOptionsAt('{"monthStart":"2000-01-01"}');
            Test.stopTest();
            Assert.isTrue(result.options.get('action').isEmpty());
            Assert.isTrue(result.buckets.isEmpty());
            Assert.isNull(result.nextId);
        }
    }

    /**
     * 不完全なカーソルと続きの取得位置がない要求の拒否
     */
    @IsTest
    static void testLoadOptionsAt2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 不完全な候補カーソルの拒否
            try {
                SetupAuditTrailExplorerController.loadOptionsAt(
                    '{"monthStart":"2000-01-01","nextTime":"2000-01-02T00:00:00Z"}'
                );
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.areEqual(1, Limits.getQueries());
            }

            // 続きの取得位置がない要求の拒否
            Assert.isTrue(rejectsAfterSourceQuery('chart'));
            Assert.isTrue(rejectsAfterSourceQuery('options'));
            Assert.isTrue(rejectsAfterSourceQuery('matchIndex'));
            Test.stopTest();
        }
    }

    /**
     * 履歴のない月の件数
     */
    @IsTest
    static void testCountMatches1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Integer total = SetupAuditTrailExplorerController.countMatches('{"monthStart":"2000-01-01"}');
            Test.stopTest();
            Assert.areEqual(0, total);
        }
    }

    /**
     * 一致する履歴がない検索の件数
     */
    @IsTest
    static void testCountMatches2() {
        System.runAs(testAdminUser) {
            Date month = Date.newInstance(2000, 1, 1);
            Id userId = UserInfo.getUserId();
            Test.startTest();
            Integer total = SetupAuditTrailExplorerController.countMatches(
                JSON.serialize(new Map<String, Object>{
                    'monthStart' => month,
                    'day' => month,
                    'userId' => userId,
                    'action' => 'PermSetCreate'
                })
            );
            Test.stopTest();
            Assert.areEqual(0, total);
        }
    }

    /**
     * 保持期間外の境界による履歴取得の中断
     * @param route 検証対象の取得経路
     * @return 保持期間外の境界による履歴取得の中断
     */
    private static Boolean rejectsAfterSourceQuery(String route) {
        Datetime boundary = Datetime.newInstanceGMT(2000, 1, 2, 0, 0, 0);
        Map<String, Object> criteria = new Map<String, Object>{
            'monthStart' => Date.newInstance(2000, 1, 1),
            'nextTime' => boundary,
            'nextId' => UserInfo.getUserId()
        };
        Integer queries = Limits.getQueries();
        try {
            if (route == 'options') {
                SetupAuditTrailExplorerController.loadOptionsAt(JSON.serialize(criteria));
            } else {
                criteria.put(route, true);
                SetupAuditTrailExplorerController.load(JSON.serialize(criteria));
            }
            return false;
        } catch (AuraHandledException e) {
            return Limits.getQueries() == queries + 2;
        }
    }
}