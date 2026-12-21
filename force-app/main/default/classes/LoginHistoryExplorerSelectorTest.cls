/**
 * ログイン履歴エクスプローラー画面
 */
@IsTest
private with sharing class LoginHistoryExplorerSelectorTest {
    private static LoginHistoryExplorerSelector selector = new LoginHistoryExplorerSelector();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 保持期間を過ぎた月のログイン履歴は空の一覧を返す
     */
    @IsTest
    static void testGetRecords() {
        System.runAs(testAdminUser) {
            Test.startTest();
            LoginHistoryExplorerService.Criteria criteria = new LoginHistoryExplorerService.Criteria();
            criteria.endAt = Datetime.newInstanceGMT(2000, 2, 1, 0, 0, 0);
            criteria.startAt = criteria.endAt.addMonths(-1);
            criteria.userId = UserInfo.getUserId();
            criteria.loginType = 'Application';
            criteria.sourceIp = '192.0.2.1';
            criteria.status = 'Success';
            Integer before = Limits.getQueries();
            Assert.isTrue(selector.getRecords(criteria, 2, null).isEmpty());
            Assert.isTrue(selector.getRecords(criteria, 2, new Set<String>()).isEmpty());
            Assert.areEqual(before, Limits.getQueries());
            List<LoginHistory> records = selector.getRecords(criteria, 2, new Set<String>{ 'Id', 'LoginTime' });
            Assert.isTrue(records.isEmpty());
            // 履歴IDとページ境界を併用しても保持期間外の明細を返さない
            criteria.recordId = Id.valueOf(
                LoginHistory.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'
            );
            criteria.nextId = criteria.recordId;
            criteria.nextTime = criteria.startAt;
            Assert.isTrue(selector.getRecords(criteria, 2, new Set<String>{ 'Id', 'LoginTime' }).isEmpty());
            Test.stopTest();
        }
    }

    /**
     * 保持期間を過ぎた月のログイン履歴は0件と集計
     */
    @IsTest
    static void testCountRecords() {
        System.runAs(testAdminUser) {
            Test.startTest();
            LoginHistoryExplorerService.Criteria criteria = new LoginHistoryExplorerService.Criteria();
            criteria.endAt = Datetime.newInstanceGMT(2000, 2, 1, 0, 0, 0);
            criteria.startAt = criteria.endAt.addMonths(-1);
            criteria.userId = UserInfo.getUserId();
            criteria.loginType = 'Application';
            criteria.sourceIp = '192.0.2.1';
            criteria.status = 'Success';
            Integer count = selector.countRecords(criteria);
            Assert.areEqual(0, count);
            Test.stopTest();
        }
    }

    /**
     * ユーザーIDが空の場合はログインユーザー情報を取得しない
     */
    @IsTest
    static void testGetUsers() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.isTrue(selector.getUsers(new Set<Id>()).isEmpty());
            List<User> users = selector.getUsers(new Set<Id>{ testAdminUser.Id });
            Test.stopTest();
            Assert.areEqual(1, users.size());
            Assert.areEqual(testAdminUser.Id, users[0].Id);
            Assert.areEqual(UserInfo.getUserName(), users[0].Username);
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
            Assert.isTrue(permissions[0].PermissionsMonitorLoginHistory || permissions[0].PermissionsManageUsers);
        }
    }
}