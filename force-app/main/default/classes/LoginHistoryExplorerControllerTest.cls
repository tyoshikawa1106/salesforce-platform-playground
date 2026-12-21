/**
 * ログイン履歴エクスプローラー画面
 */
@IsTest
private with sharing class LoginHistoryExplorerControllerTest {
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 再検索時の基準時刻の維持と無効な検索条件の拒否
     */
    @IsTest
    static void testLoad() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // ログイン履歴の再検索時に初期表示の基準時刻を引き継ぐ
            LoginHistoryExplorerWrapper initial = LoginHistoryExplorerController.initialize();
            String request = JSON.serialize(new Map<String, Object>{
                'monthStart' => '2000-01-01',
                'cutoff' => initial.cutoff
            });
            LoginHistoryExplorerWrapper page = LoginHistoryExplorerController.load(request);
            Assert.areEqual(initial.cutoff, page.cutoff);

            // 無効な検索条件の拒否
            Integer queriesBeforeInvalidRequest = Limits.getQueries();
            try {
                LoginHistoryExplorerController.load('{');
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.areEqual(queriesBeforeInvalidRequest + 1, Limits.getQueries());
            }
            Test.stopTest();
        }
    }

    /**
     * 初期表示にログイン履歴の項目ラベルを設定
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
     * ログイン履歴の一致件数と取得した明細数を照合
     */
    @IsTest
    static void testCountMatches() {
        System.runAs(testAdminUser) {
            Test.startTest();
            LoginHistoryExplorerWrapper initial = LoginHistoryExplorerController.initialize();
            String request = JSON.serialize(new Map<String, Object>{
                'monthStart' => '2000-01-01',
                'cutoff' => initial.cutoff
            });
            LoginHistoryExplorerWrapper page = LoginHistoryExplorerController.load(request);
            Integer count = LoginHistoryExplorerController.countMatches(request);
            Assert.areEqual(count, page.records.size());
            Test.stopTest();
        }
    }
}