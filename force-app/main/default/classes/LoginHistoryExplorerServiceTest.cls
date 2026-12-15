/**
 * ログイン履歴エクスプローラー画面
 */
@IsTest
private class LoginHistoryExplorerServiceTest {

    private static LoginHistoryExplorerService service = new LoginHistoryExplorerService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 日付の妥当性と実行ユーザーのタイムゾーンに基づく検索期間を確認
     */
    @IsTest
    static void testReadCriteria() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 検索期間とページ境界の検証
            LoginHistoryExplorerService.Criteria invalid = service.readCriteria('{"monthStart":"2024-02-01","day":"2024-03-01"}');
            Assert.isNull(invalid);
            Assert.isNull(service.readCriteria('{"nextTime":"2024-02-01T00:00:00Z"}'));
            LoginHistoryExplorerService.Criteria valid = service.readCriteria('{"monthStart":"2024-02-01","day":"2024-02-29"}');
            Assert.areEqual(Date.newInstance(2024, 3, 1), valid.endAt.date());
            Assert.areEqual(Date.newInstance(2024, 2, 29), valid.startAt.date());

            // 指定日・複数項目の行単位の照合
            String request = '{"monthStart":"2024-02-01","day":"2024-02-10","historyFilter":{'
                + '"application":"Browser","browser":"Chrome","platform":"Linux","loginUrl":"example.test","loginSubType":"Other","tlsProtocol":"TLS 1.3","countryIso":"JP","optionsIsPost":"false"}}';
            LoginHistoryExplorerService.Criteria criteria = service.readCriteria(request);
            Assert.areEqual(Datetime.newInstance(2024, 2, 10, 0, 0, 0), criteria.startAt);
            Assert.areEqual(Datetime.newInstance(2024, 2, 11, 0, 0, 0), criteria.endAt);
            Test.stopTest();
        }
    }

    /**
     * 先読み行を除外し、表示末尾からの継続位置を返す
     */
    @IsTest
    static void testBuildPage() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 次ページの先読みと参照権限の判定
            List<LoginHistory> records = (List<LoginHistory>) JSON.deserialize('[{"LoginTime":"2024-01-02T00:00:00Z"},{"LoginTime":"2024-01-01T00:00:00Z"}]', List<LoginHistory>.class);
            LoginHistoryExplorerWrapper page = service.buildPage(records, 1, new Map<String, String>());
            Assert.areEqual(1, page.records.size());
            Assert.areEqual(records[0].LoginTime, page.nextTime);
            LoginHistoryExplorerWrapper excluded = service.buildPage(records, 1, new Map<String, String>{'Status' => 'Success'});
            Assert.isTrue(excluded.records.isEmpty());
            Assert.areEqual(records[0].LoginTime, excluded.nextTime);

            // 指定日・複数項目の行単位の照合
            String request = '{"monthStart":"2024-02-01","day":"2024-02-10","historyFilter":{'
                + '"application":"Browser","browser":"Chrome","platform":"Linux","loginUrl":"example.test","loginSubType":"Other","tlsProtocol":"TLS 1.3","countryIso":"JP","optionsIsPost":"false"}}';
            LoginHistoryExplorerService.Criteria criteria = service.readCriteria(request);
            String row = '{"Application":"Browser","Browser":"Chrome","Platform":"Linux","LoginUrl":"example.test",' +
                '"LoginSubType":"Other","TlsProtocol":"TLS 1.3","CountryIso":"JP","OptionsIsPost":false}';
            List<LoginHistory> rows = (List<LoginHistory>)JSON.deserialize('[' + row + ',' + row.replace('false','true') + ']', List<LoginHistory>.class);
            Assert.areEqual(1, service.buildPage(rows, 2, criteria.historyTerms()).records.size());
            Test.stopTest();
        }
    }

    /**
     * 次ページの先読みと参照権限の判定
     */
    @IsTest
    static void testCanMonitor() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.isFalse(service.canMonitor(new List<UserPermissionAccess>()));
            Test.stopTest();
        }
    }

}