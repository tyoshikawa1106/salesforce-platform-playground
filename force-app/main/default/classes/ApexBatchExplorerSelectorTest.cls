/**
 * Apexバッチエクスプローラー画面
 */
@IsTest
private with sharing class ApexBatchExplorerSelectorTest {
    private static ApexBatchExplorerSelector selector = new ApexBatchExplorerSelector();
    private static ApexBatchExplorerService service = new ApexBatchExplorerService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 空の指定は検索せず、予約が存在しない場合は紐付けを返さない
     */
    @IsTest
    static void testGetLinks() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Integer before = Limits.getQueries();
            Assert.isTrue(selector.getLinks(null).isEmpty());
            Assert.isTrue(selector.getLinks(new Set<Id>()).isEmpty());
            Assert.areEqual(before, Limits.getQueries());
            Id missingId = Id.valueOf(
                CronTrigger.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000000'
            );
            Assert.isTrue(selector.getLinks(new Set<Id>{ missingId }).isEmpty());
            Assert.areEqual(before + 1, Limits.getQueries());
            Test.stopTest();
        }
    }

    /**
     * クラス定義の取得上限と次ページの境界を確認
     */
    @IsTest
    static void testGetDefinitions() {
        System.runAs(testAdminUser) {
            Test.startTest();
            ApexBatchExplorerService.Filters filters = new ApexBatchExplorerService.Filters();
            filters.tab = 'batch';
            ApexBatchExplorerService.Criteria criteria = service.getCriteria(filters);
            List<ApexTypeImplementor> rows = selector.getDefinitions(criteria, 1);
            Assert.isTrue(rows.size() <= 1);
            if (!rows.isEmpty()) {
                criteria.boundary = rows[0].DurableId;
                List<ApexTypeImplementor> following = selector.getDefinitions(criteria, 1);
                if (!following.isEmpty()) {
                    Assert.areNotEqual(criteria.boundary, following[0].DurableId);
                }
            }
            Test.stopTest();
        }
    }

    /** 両方のクラス一覧で英字の大小を無視し、完全一致時は入力をパターンに展開しない。 */
    @IsTest
    static void testGetDefinitionsExactMatch() {
        System.runAs(testAdminUser) {
            Test.startTest();
            for (String tab : new List<String>{ 'batch', 'scheduler' }) {
                ApexBatchExplorerService.Filters filters = new ApexBatchExplorerService.Filters();
                filters.tab = tab;
                filters.exactMatch = true;
                ApexBatchExplorerService.Criteria criteria = service.getCriteria(filters);
                // 配布先に実装クラスがない場合もあるため、存在する定義を使って照合
                List<ApexTypeImplementor> definitions = selector.getDefinitions(criteria, 1);
                if (definitions.isEmpty()) {
                    Assert.areEqual(0, selector.countMatches(criteria));
                    continue;
                }
                String name = definitions[0].ClassName;
                for (String term : new List<String>{ name.toLowerCase(), name.toUpperCase() }) {
                    criteria.search = term;
                    List<ApexTypeImplementor> matches = selector.getDefinitions(criteria, 1);
                    Assert.areEqual(1, matches.size());
                    Assert.areEqual(definitions[0].DurableId, matches[0].DurableId);
                    Assert.isTrue(selector.countMatches(criteria) > 0);
                }
                criteria.search = name + '%';
                Assert.isTrue(selector.getDefinitions(criteria, 1).isEmpty());
                Assert.areEqual(0, selector.countMatches(criteria));
            }
            Test.stopTest();
        }
    }

    /**
     * 所有者未指定時の照会省略と指定ユーザーの取得
     */
    @IsTest
    static void testSelectOwners() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Integer before = Limits.getQueries();
            Assert.isTrue(selector.selectOwners(null).isEmpty());
            Assert.isTrue(selector.selectOwners(new Set<Id>()).isEmpty());
            Assert.areEqual(before, Limits.getQueries());
            List<User> owners = selector.selectOwners(new Set<Id>{ testAdminUser.Id });
            Test.stopTest();
            Assert.areEqual(1, owners.size());
            Assert.areEqual(testAdminUser.Id, owners[0].Id);
            Assert.isNotNull(owners[0].Name);
        }
    }

    /**
     * バッチ指定が空なら照会せず、存在しない指定では実装を返さない
     */
    @IsTest
    static void testGetBatchInterfaces() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Integer before = Limits.getQueries();
            Assert.isTrue(selector.getBatchInterfaces(null).isEmpty());
            Assert.isTrue(selector.getBatchInterfaces(new List<ApexTypeImplementor>()).isEmpty());
            Assert.areEqual(before, Limits.getQueries());
            // 存在しないクラスを指定しても他クラスの実装情報を混ぜない
            ApexTypeImplementor missing = (ApexTypeImplementor) JSON.deserialize(
                '{"ClassName":"Missing.ExampleBatchForTest"}',
                ApexTypeImplementor.class
            );
            Assert.isTrue(selector.getBatchInterfaces(new List<ApexTypeImplementor>{ missing }).isEmpty());
            Test.stopTest();
        }
    }

    /** 実効権限を本人の一件に限定し、操作の判定項目を取得 */
    @IsTest
    static void testGetPermissions() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<UserPermissionAccess> permissions = selector.getPermissions();
            Test.stopTest();
            Assert.areEqual(1, permissions.size());
            Assert.isTrue(permissions[0].PermissionsViewSetup);
        }
    }

    /** 基準日時より新しい予約は取得しない */
    @IsTest
    static void testGetSchedules() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<CronTrigger> schedules = selector.getSchedules(Datetime.newInstanceGMT(1900, 1, 1, 0, 0, 0));
            Test.stopTest();
            Assert.isTrue(schedules.isEmpty());
        }
    }

    /** 名前空間とワイルドカードを含む検索で明細と総数の条件を照合する。 */
    @IsTest
    static void testCountMatches() {
        System.runAs(testAdminUser) {
            ApexBatchExplorerService service = new ApexBatchExplorerService();
            ApexBatchExplorerService.Filters filters = new ApexBatchExplorerService.Filters();
            Test.startTest();
            for (String tab : new List<String>{ 'history', 'batch', 'scheduler' }) {
                filters.tab = tab;
                filters.search = 'Missing_Test%.Sample';
                filters.exactMatch = false;
                ApexBatchExplorerService.Criteria criteria = service.getCriteria(filters);
                Assert.areEqual(0, selector.countMatches(criteria));
                if (tab == 'history') {
                    Assert.isTrue(selector.getJobs(criteria, 1).isEmpty());
                } else {
                    Assert.isTrue(selector.getDefinitions(criteria, 1).isEmpty());
                }
            }
            Test.stopTest();
        }
    }

    /** 履歴の先頭と同一時刻の継続条件で基準日時より新しいジョブを除外 */
    @IsTest
    static void testGetJobs() {
        System.runAs(testAdminUser) {
            ApexBatchExplorerService.Criteria criteria = new ApexBatchExplorerService.Criteria();
            criteria.types.add('BatchApex');
            criteria.cutoff = Datetime.newInstanceGMT(1900, 1, 1, 0, 0, 0);
            Test.startTest();
            Assert.isTrue(selector.getJobs(criteria, 1).isEmpty());
            criteria.beforeId = Id.valueOf(
                AsyncApexJob.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() +
                    '1'.leftPad(12, '0')
            );
            criteria.beforeTime = criteria.cutoff;
            Assert.isTrue(selector.getJobs(criteria, 1).isEmpty());
            Test.stopTest();
        }
    }
}