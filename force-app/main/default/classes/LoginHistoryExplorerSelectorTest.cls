/**
 * ログイン履歴エクスプローラー画面
 */
@IsTest
private class LoginHistoryExplorerSelectorTest {
    private static LoginHistoryExplorerSelector selector = new LoginHistoryExplorerSelector();
    private static User testUser = new User(Id = UserInfo.getUserId());

    /**
     * 保持期間を過ぎた月の検索
     */
    @IsTest
    static void testGetRecords() {
        System.runAs(testUser) {
            Test.startTest();
            LoginHistoryExplorerService.Criteria criteria = new LoginHistoryExplorerService.Criteria();
            criteria.endAt = Datetime.newInstanceGMT(2000, 2, 1, 0, 0, 0);
            criteria.startAt = criteria.endAt.addMonths(-1);
            criteria.userId = UserInfo.getUserId();
            criteria.loginType = 'Application';
            criteria.sourceIp = '192.0.2.1';
            criteria.status = 'Success';
            List<LoginHistory> records = selector.getRecords(criteria, 2);
            Assert.isTrue(records.isEmpty(), '保持期間外の履歴はない。');
            Test.stopTest();
        }
    }

    /**
     * 保持期間を過ぎた月の検索
     */
    @IsTest
    static void testCountRecords() {
        System.runAs(testUser) {
            Test.startTest();
            LoginHistoryExplorerService.Criteria criteria = new LoginHistoryExplorerService.Criteria();
            criteria.endAt = Datetime.newInstanceGMT(2000, 2, 1, 0, 0, 0);
            criteria.startAt = criteria.endAt.addMonths(-1);
            criteria.userId = UserInfo.getUserId();
            criteria.loginType = 'Application';
            criteria.sourceIp = '192.0.2.1';
            criteria.status = 'Success';
            Integer count = selector.countRecords(criteria);
            Assert.areEqual(0, count, '同じ条件の件数も空になる。');
            Test.stopTest();
        }
    }

    /**
     * 保持期間を過ぎた月の検索
     */
    @IsTest
    static void testGetUsers() {
        System.runAs(testUser) {
            Test.startTest();
            Assert.isTrue(selector.getUsers(new Set<Id>()).isEmpty(), '参照先がない場合も空で返す。');
            Test.stopTest();
        }
    }
}