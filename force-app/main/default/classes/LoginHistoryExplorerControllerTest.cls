/**
 * ログイン履歴エクスプローラー画面
 */
@IsTest
private class LoginHistoryExplorerControllerTest {
    private static User testUser = new User(Id = UserInfo.getUserId());

    /**
     * 一覧と件数の基準時刻の一致
     */
    @IsTest
    static void testLoad1() {
        System.runAs(testUser) {
            Test.startTest();
            LoginHistoryExplorerWrapper initial = LoginHistoryExplorerController.initialize();
            String request = JSON.serialize(new Map<String, Object>{'monthStart' => '2000-01-01', 'cutoff' => initial.cutoff});
            LoginHistoryExplorerWrapper page = LoginHistoryExplorerController.load(request);
            Assert.areEqual(initial.cutoff, page.cutoff, '過去月も検索開始時刻を維持する。');
            Test.stopTest();
        }
    }

    /**
     * 一覧と件数の基準時刻の一致
     */
    @IsTest
    static void testInitialize() {
        System.runAs(testUser) {
            Test.startTest();
            LoginHistoryExplorerWrapper initial = LoginHistoryExplorerController.initialize();
            Assert.areEqual(LoginHistory.Status.getDescribe().getLabel(), initial.labels.get('Status'), '実行ユーザーの項目ラベルを返す。');
            Test.stopTest();
        }
    }

    /**
     * 一覧と件数の基準時刻の一致
     */
    @IsTest
    static void testCountMatches() {
        System.runAs(testUser) {
            Test.startTest();
            LoginHistoryExplorerWrapper initial = LoginHistoryExplorerController.initialize();
            String request = JSON.serialize(new Map<String, Object>{'monthStart' => '2000-01-01', 'cutoff' => initial.cutoff});
            LoginHistoryExplorerWrapper page = LoginHistoryExplorerController.load(request);
            Integer count = LoginHistoryExplorerController.countMatches(request);
            Assert.areEqual(count, page.records.size(), '保持期間外の月で件数と一覧が一致する。');
            Test.stopTest();
        }
    }

    /**
     * 無効な検索条件の拒否
     */
    @IsTest
    static void testLoad2() {
        System.runAs(testUser) {
            Test.startTest();
            try {
                LoginHistoryExplorerController.load('{');
                Assert.fail('不正な入力を拒否する。');
            } catch (AuraHandledException e) {
                Assert.areEqual(1, Limits.getQueries(), '履歴の照会前に拒否する。');
            }
            Test.stopTest();
        }
    }
}