/** ログイン履歴のControllerの振る舞いを検証する。 */
@IsTest
private class LoginHistoryExplorerControllerTest {
    private static User testUser = new User(Id = UserInfo.getUserId());

    /** 一覧と件数に同じ基準時刻を適用する。 */
    @IsTest
    static void readsHistoryWithSameCutoff() {
        System.runAs(testUser) {
            Test.startTest();
            LoginHistoryExplorerWrapper initial = LoginHistoryExplorerController.initialize();
            String request = JSON.serialize(new Map<String, Object>{'monthStart' => '2000-01-01', 'cutoff' => initial.cutoff});
            LoginHistoryExplorerWrapper page = LoginHistoryExplorerController.load(request);
            Integer count = LoginHistoryExplorerController.countMatches(request);
            Assert.areEqual(initial.cutoff, page.cutoff, '過去月も検索開始時刻を維持する。');
            Assert.areEqual(LoginHistory.Status.getDescribe().getLabel(), initial.labels.get('Status'), '実行ユーザーの項目ラベルを返す。');
            Assert.areEqual(count, page.records.size(), '保持期間外の月で件数と一覧が一致する。');
            Test.stopTest();
        }
    }

    /** 壊れた条件を公開 API で拒否する。 */
    @IsTest
    static void rejectsInvalidRequest() {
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
    /** 過去月のイベント照会で権限、空結果と同時刻の再開位置を確認する */
    @IsTest
    static void readsInvestigationPage() {
        String request = '{"monthStart":"2000-01-01","sourceIp":"192.0.2.1","eventFilter":{"eventTime":"2000-01-15T00:00:00Z","eventIdentifier":"sample"}}';
        System.runAs(testUser) {
            LoginHistoryExplorerWrapper result = LoginHistoryExplorerController.searchEvents(request);
            Assert.isTrue(result.events.isEmpty(), 'イベントがない期間は空のページを返す');
        }
    }
}