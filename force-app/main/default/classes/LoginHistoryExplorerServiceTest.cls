/** ログイン履歴のServiceの振る舞いを検証する。 */
@IsTest
private class LoginHistoryExplorerServiceTest {
    private static LoginHistoryExplorerService service = new LoginHistoryExplorerService();
    private static User testUser = new User(Id = UserInfo.getUserId());

    /** 検索期間と境界の組み合わせを確認する。 */
    @IsTest
    static void rejectsIncompleteDates() {
        System.runAs(testUser) {
            Test.startTest();
            LoginHistoryExplorerService.Criteria invalid = service.readCriteria('{"monthStart":"2024-02-01","day":"2024-03-01"}');
            Assert.isNull(invalid, '月外の日付は拒否する。');
            Assert.isNull(service.readCriteria('{"nextTime":"2024-02-01T00:00:00Z"}'), '片側だけの境界を拒否する。');
            LoginHistoryExplorerService.Criteria valid = service.readCriteria('{"monthStart":"2024-02-01","day":"2024-02-29"}');
            Assert.areEqual(Date.newInstance(2024, 3, 1), valid.endAt.date(), 'うるう日の翌日を上限にする。');
            Assert.areEqual(Date.newInstance(2024, 2, 29), valid.startAt.date(), '開始は実行ユーザーの現地日付。');
            Test.stopTest();
        }
    }

    /** 先読みと権限なしの判定を確認する。 */
    @IsTest
    static void limitsPageAndUsesLastVisibleRecord() {
        System.runAs(testUser) {
            Test.startTest();
            List<LoginHistory> records = (List<LoginHistory>) JSON.deserialize('[{"LoginTime":"2024-01-02T00:00:00Z"},{"LoginTime":"2024-01-01T00:00:00Z"}]', List<LoginHistory>.class);
            LoginHistoryExplorerWrapper page = service.buildPage(records, 1, null);
            Assert.areEqual(1, page.records.size(), '先読みは表示しない。');
            Assert.areEqual(records[0].LoginTime, page.nextTime, '表示末尾を次ページの境界にする。');
            LoginHistoryExplorerWrapper excluded = service.buildPage(records, 1, 'Success');
            Assert.isTrue(excluded.records.isEmpty(), '該当行がないページも空で返す。');
            Assert.areEqual(records[0].LoginTime, excluded.nextTime, '状況が一致しなくても次の範囲へ進める。');
            Assert.isFalse(service.canMonitor(new List<UserPermissionAccess>()), '権限を確認できないときは拒否する。');
            Test.stopTest();
        }
    }
}
