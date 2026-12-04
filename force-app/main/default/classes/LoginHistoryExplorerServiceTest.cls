/**
 * ログイン履歴の期間・ページ境界テスト
 */
@IsTest
private class LoginHistoryExplorerServiceTest {
    private static LoginHistoryExplorerService service = new LoginHistoryExplorerService();
    private static User testUser = new User(Id = UserInfo.getUserId());

    @IsTest
    static void testReadCriteria() {
        System.runAs(testUser) {
            Test.startTest();
            // 検索期間とページ境界の検証
            LoginHistoryExplorerService.Criteria invalid = service.readCriteria('{"monthStart":"2024-02-01","day":"2024-03-01"}');
            Assert.isNull(invalid, '月外の日付は拒否する。');
            Assert.isNull(service.readCriteria('{"nextTime":"2024-02-01T00:00:00Z"}'), '片側だけの境界を拒否する。');
            LoginHistoryExplorerService.Criteria valid = service.readCriteria('{"monthStart":"2024-02-01","day":"2024-02-29"}');
            Assert.areEqual(Date.newInstance(2024, 3, 1), valid.endAt.date(), 'うるう日の翌日を上限にする。');
            Assert.areEqual(Date.newInstance(2024, 2, 29), valid.startAt.date(), '開始は実行ユーザーの現地日付。');

            // 指定日・複数項目の行単位の照合
            String request = '{"monthStart":"2024-02-01","day":"2024-02-10","historyFilter":{'
                + '"application":"Browser","browser":"Chrome","platform":"Linux","loginUrl":"example.test","loginSubType":"Other","tlsProtocol":"TLS 1.3","countryIso":"JP","optionsIsPost":"false"}}';
            LoginHistoryExplorerService.Criteria criteria = service.readCriteria(request);
            Assert.areEqual(Datetime.newInstance(2024, 2, 10, 0, 0, 0), criteria.startAt, '利用者の現地日付の開始');
            Assert.areEqual(Datetime.newInstance(2024, 2, 11, 0, 0, 0), criteria.endAt, '翌日開始を含めない');
            Test.stopTest();
        }
    }

    @IsTest
    static void testBuildPage() {
        System.runAs(testUser) {
            Test.startTest();
            // 次ページの先読みと参照権限の判定
            List<LoginHistory> records = (List<LoginHistory>) JSON.deserialize('[{"LoginTime":"2024-01-02T00:00:00Z"},{"LoginTime":"2024-01-01T00:00:00Z"}]', List<LoginHistory>.class);
            LoginHistoryExplorerWrapper page = service.buildPage(records, 1, new Map<String, String>());
            Assert.areEqual(1, page.records.size(), '先読みは表示しない。');
            Assert.areEqual(records[0].LoginTime, page.nextTime, '表示末尾を次ページの境界にする。');
            LoginHistoryExplorerWrapper excluded = service.buildPage(records, 1, new Map<String, String>{'Status' => 'Success'});
            Assert.isTrue(excluded.records.isEmpty(), '該当行がないページも空で返す。');
            Assert.areEqual(records[0].LoginTime, excluded.nextTime, '状況が一致しなくても次の範囲へ進める。');

            // 指定日・複数項目の行単位の照合
            String request = '{"monthStart":"2024-02-01","day":"2024-02-10","historyFilter":{'
                + '"application":"Browser","browser":"Chrome","platform":"Linux","loginUrl":"example.test","loginSubType":"Other","tlsProtocol":"TLS 1.3","countryIso":"JP","optionsIsPost":"false"}}';
            LoginHistoryExplorerService.Criteria criteria = service.readCriteria(request);
            String row = '{"Application":"Browser","Browser":"Chrome","Platform":"Linux","LoginUrl":"example.test","LoginSubType":"Other","TlsProtocol":"TLS 1.3","CountryIso":"JP","OptionsIsPost":false}';
            List<LoginHistory> rows = (List<LoginHistory>)JSON.deserialize('[' + row + ',' + row.replace('false','true') + ']', List<LoginHistory>.class);
            Assert.areEqual(1, service.buildPage(rows, 2, criteria.historyTerms()).records.size(), '全列が一致する履歴のみ');
            Test.stopTest();
        }
    }

    /**
     * 次ページの先読みと参照権限の判定
     */
    @IsTest
    static void testCanMonitor() {
        System.runAs(testUser) {
            Test.startTest();
            Assert.isFalse(service.canMonitor(new List<UserPermissionAccess>()), '権限を確認できないときは拒否する。');
            Test.stopTest();
        }
    }

}