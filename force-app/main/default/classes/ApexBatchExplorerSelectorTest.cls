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