/**
 * 設定変更履歴エクスプローラー画面
 */
@IsTest
private class SetupAuditTrailExplorerControllerTest {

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
            Assert.areEqual(new Set<String>{
                'CreatedDate', 'Username', 'ResponsibleNamespacePrefix', 'Action', 'Display', 'Section', 'DelegateUser',
                'Id', 'CreatedById', 'SystemModstamp', 'CreatedByContext', 'CreatedByIssuer'
            }, labels.keySet());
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
            Assert.areEqual(SetupAuditTrailExplorerService.midnight(month),
                SetupAuditTrailExplorerController.readCriteria(JSON.serialize(query)).endAt);
            Test.stopTest();
        }
    }

    /**
     * 履歴のない月のCSV出力
     */
    @IsTest
    static void testLoad1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Datetime beforeRequest = System.now();
            SetupAuditTrailExplorerWrapper result = SetupAuditTrailExplorerController.load(
                JSON.serialize(new Map<String, Object>{ 'monthStart' => Date.newInstance(2000, 1, 1), 'csv' => true })
            );
            Test.stopTest();
            Assert.isTrue(result.cutoff >= beforeRequest && result.cutoff <= System.now());
            Assert.areEqual(0, result.records.size());
            Assert.isNull(result.nextId);
        }
    }

    /**
     * 月単位のエクスポート基準日時の維持
     */
    @IsTest
    static void testLoad2() {
        Datetime cutoff = Datetime.newInstanceGMT(2000, 1, 12, 0, 0, 0);
        System.runAs(testAdminUser) {
            Test.startTest();
            SetupAuditTrailExplorerWrapper page = SetupAuditTrailExplorerController.load(JSON.serialize(
                new Map<String, Object>{ 'monthStart' => Date.newInstance(2000, 1, 1), 'csv' => true, 'cutoff' => cutoff,
                    'nextTime' => cutoff, 'nextId' => UserInfo.getUserId() }
            ));
            Test.stopTest();
            Assert.areEqual(cutoff, page.cutoff);
        }
    }

    /**
     * 不正な検索条件の拒否
     */
    @IsTest
    static void testLoad3() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                SetupAuditTrailExplorerController.load('{');
                Assert.fail();
            } catch (AuraHandledException expected) {
                Assert.areEqual(1, Limits.getQueries());
            }
            Test.stopTest();
        }
    }

    /**
     * 初回照会時の取得上限
     */
    @IsTest
    static void testExportAllHistory1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Datetime beforeRequest = System.now();
            SetupAuditTrailExplorerWrapper result = SetupAuditTrailExplorerController.exportAllHistory(null, null, null);
            Datetime afterRequest = System.now();
            Test.stopTest();
            Assert.isTrue(result.cutoff >= beforeRequest && result.cutoff <= afterRequest);
        }
    }

    /**
     * 継続ページへの取得上限の引き継ぎ
     */
    @IsTest
    static void testExportAllHistory2() {
        System.runAs(testAdminUser) {
            Datetime cutoff = Datetime.newInstanceGMT(2000, 1, 1, 0, 0, 0);
            Test.startTest();
            SetupAuditTrailExplorerWrapper result = SetupAuditTrailExplorerController.exportAllHistory(
                cutoff, UserInfo.getUserId(), System.now()
            );
            Test.stopTest();
            Assert.areEqual(cutoff, result.cutoff);
            Assert.isTrue(result.records.isEmpty());
            Assert.isNull(result.nextId);
        }
    }

    /**
     * 対象月に含まれる重複のない検索候補
     */
    @IsTest
    static void testLoadDistinctFilterOptions() {
        System.runAs(testAdminUser) {
            Test.startTest();
            SetupAuditTrailExplorerWrapper result = SetupAuditTrailExplorerController.loadDistinctFilterOptions(
                Date.newInstance(2000, 1, 1), null, null
            );
            Test.stopTest();
            Assert.isTrue(result.options.get('action').isEmpty());
            Assert.isTrue(result.buckets.isEmpty());
            Assert.isNull(result.nextId);
        }
    }

    /**
     * 不完全な候補カーソルの拒否
     */
    @IsTest
    static void testLoadOptionsAt1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                SetupAuditTrailExplorerController.loadOptionsAt('{"monthStart":"2000-01-01","nextTime":"2000-01-02T00:00:00Z"}');
                Assert.fail();
            } catch (AuraHandledException expected) {
                Assert.areEqual(1, Limits.getQueries());
            }
            Test.stopTest();
        }
    }

    /**
     * 続きの取得位置がない要求の拒否
     */
    @IsTest
    static void testLoadOptionsAt2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.isTrue(rejectsAfterSourceQuery('chart'));
            Assert.isTrue(rejectsAfterSourceQuery('options'));
            Assert.isTrue(rejectsAfterSourceQuery('matchIndex'));
            Test.stopTest();
        }
    }

    /**
     * 一致する履歴がない検索索引
     */
    @IsTest
    static void testLoad4() {
        System.runAs(testAdminUser) {
            Test.startTest();
            SetupAuditTrailExplorerWrapper result = SetupAuditTrailExplorerController.load(
                '{"monthStart":"2000-01-01","matchIndex":true}'
            );
            Test.stopTest();
            Assert.isTrue(result.records.isEmpty());
            Assert.isNull(result.nextId);
        }
    }

    /**
     * 履歴のない月の件数
     */
    @IsTest
    static void testCountMonth() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Integer total = SetupAuditTrailExplorerController.countMonth(Date.newInstance(2000, 1, 1));
            Test.stopTest();
            Assert.areEqual(0, total);
        }
    }

    /**
     * 対象月に履歴がない場合の一覧取得
     */
    @IsTest
    static void testLoad5() {
        System.runAs(testAdminUser) {
            Test.startTest();
            SetupAuditTrailExplorerWrapper result = SetupAuditTrailExplorerController.load(
                JSON.serialize(new Map<String, Object>{ 'monthStart' => Date.newInstance(2000, 1, 1) })
            );
            Test.stopTest();
            Assert.areEqual(0, result.records.size());
        }
    }

    /**
     * 対象日に履歴がない場合のグラフ取得
     */
    @IsTest
    static void testLoad6() {
        System.runAs(testAdminUser) {
            Test.startTest();
            SetupAuditTrailExplorerWrapper result = SetupAuditTrailExplorerController.load(
                JSON.serialize(new Map<String, Object>{
                    'monthStart' => Date.newInstance(2000, 1, 1), 'day' => Date.newInstance(2000, 1, 2), 'chart' => true
                })
            );
            Test.stopTest();
            Assert.areEqual(0, result.buckets.size());
        }
    }

    /**
     * 一致する履歴がない検索の件数
     */
    @IsTest
    static void testCountMatches() {
        System.runAs(testAdminUser) {
            Date month = Date.newInstance(2000, 1, 1);
            Id userId = UserInfo.getUserId();
            Test.startTest();
            Integer total = SetupAuditTrailExplorerController.countMatches(
                JSON.serialize(new Map<String, Object>{ 'monthStart' => month, 'day' => month, 'userId' => userId, 'action' => 'PermSetCreate' })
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
            'monthStart' => Date.newInstance(2000, 1, 1), 'nextTime' => boundary, 'nextId' => UserInfo.getUserId()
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
        } catch (AuraHandledException expected) {
            return Limits.getQueries() == queries + 2;
        }
    }
}