/**
 * ログイン履歴エクスプローラー画面
 */
@IsTest
private class LoginHistoryExplorerControllerTest {
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 一覧と件数の基準時刻の一致
     */
    @IsTest
    static void testLoad1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            LoginHistoryExplorerWrapper initial = LoginHistoryExplorerController.initialize();
            String request = JSON.serialize(new Map<String, Object>{'monthStart' => '2000-01-01', 'cutoff' => initial.cutoff});
            LoginHistoryExplorerWrapper page = LoginHistoryExplorerController.load(request);
            Assert.areEqual(initial.cutoff, page.cutoff);
            Test.stopTest();
        }
    }

    /**
     * 一覧と件数の基準時刻の一致
     */
    @IsTest
    static void testInitialize() {
        System.runAs(testAdminUser) {
            Test.startTest();
            LoginHistoryExplorerWrapper initial = LoginHistoryExplorerController.initialize();
            Assert.areEqual(LoginHistory.Status.getDescribe().getLabel(), initial.labels.get('Status'));
            Test.stopTest();
        }
    }

    /**
     * 一覧と件数の基準時刻の一致
     */
    @IsTest
    static void testCountMatches() {
        System.runAs(testAdminUser) {
            Test.startTest();
            LoginHistoryExplorerWrapper initial = LoginHistoryExplorerController.initialize();
            String request = JSON.serialize(new Map<String, Object>{'monthStart' => '2000-01-01', 'cutoff' => initial.cutoff});
            LoginHistoryExplorerWrapper page = LoginHistoryExplorerController.load(request);
            Integer count = LoginHistoryExplorerController.countMatches(request);
            Assert.areEqual(count, page.records.size());
            Test.stopTest();
        }
    }

    /**
     * 無効な検索条件の拒否
     */
    @IsTest
    static void testLoad2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                LoginHistoryExplorerController.load('{');
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.areEqual(1, Limits.getQueries());
            }
            Test.stopTest();
        }
    }
}