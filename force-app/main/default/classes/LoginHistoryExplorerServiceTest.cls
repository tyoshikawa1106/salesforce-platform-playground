/**
 * ログイン履歴エクスプローラー画面
 */
@IsTest
private with sharing class LoginHistoryExplorerServiceTest {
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
            LoginHistoryExplorerService.Criteria invalid = service.readCriteria(
                '{"monthStart":"2024-02-01","day":"2024-03-01"}'
            );
            Assert.isNull(invalid);
            Assert.isNull(service.readCriteria('{"nextTime":"2024-02-01T00:00:00Z"}'));
            LoginHistoryExplorerService.Criteria valid = service.readCriteria(
                '{"monthStart":"2024-02-01","day":"2024-02-29","sourceIp":" 192.0.2.1 "}'
            );
            Assert.areEqual('192.0.2.1', valid.sourceIp);
            Assert.areEqual(Date.newInstance(2024, 3, 1), valid.endAt.date());
            Assert.areEqual(Date.newInstance(2024, 2, 29), valid.startAt.date());

            // 全期間検索は初回の基準時刻を保持し、状況の空白だけを除去
            LoginHistoryExplorerService.Criteria entire = service.readCriteria(
                '{"allHistory":true,"cutoff":"2024-03-01T00:00:00Z","status":" Success "}'
            );
            Assert.isNull(entire.startAt);
            Assert.areEqual(Datetime.newInstanceGmt(2024, 3, 1, 0, 0, 0), entire.endAt);
            Assert.areEqual('Success', entire.getHistoryTerms().get('Status'));

            // 指定日・複数項目の行単位の照合
            String request =
                '{"monthStart":"2024-02-01","day":"2024-02-10","historyFilter":{' +
                '"application":"Browser","browser":"Chrome","platform":"Linux","loginUrl":"example.test","loginSubType":"Other","tlsProtocol":"TLS 1.3","countryIso":"JP","optionsIsPost":"false"}}';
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
            List<LoginHistory> records = (List<LoginHistory>) JSON.deserialize(
                '[{"LoginTime":"2024-01-02T00:00:00Z"},{"LoginTime":"2024-01-01T00:00:00Z"}]',
                List<LoginHistory>.class
            );
            LoginHistoryExplorerWrapper page = service.buildPage(records, 1, new Map<String, String>());
            Assert.areEqual(1, page.records.size());
            Assert.areEqual(records[0].LoginTime, page.nextTime);
            LoginHistoryExplorerWrapper excluded = service.buildPage(records, 1, new Map<String, String>{
                'Status' => 'Success'
            });
            Assert.isTrue(excluded.records.isEmpty());
            Assert.areEqual(records[0].LoginTime, excluded.nextTime);

            // 全期間検索は初回の基準時刻を保持し、状況の空白だけを除去
            LoginHistoryExplorerService.Criteria entire = service.readCriteria(
                '{"allHistory":true,"cutoff":"2024-03-01T00:00:00Z","status":" Success "}'
            );
            Assert.isNull(entire.startAt);
            Assert.areEqual(Datetime.newInstanceGmt(2024, 3, 1, 0, 0, 0), entire.endAt);
            Assert.areEqual('Success', entire.getHistoryTerms().get('Status'));

            // 指定日・複数項目の行単位の照合
            String request =
                '{"monthStart":"2024-02-01","day":"2024-02-10","historyFilter":{' +
                '"application":"Browser","browser":"Chrome","platform":"Linux","loginUrl":"example.test","loginSubType":"Other","tlsProtocol":"TLS 1.3","countryIso":"JP","optionsIsPost":"false"}}';
            LoginHistoryExplorerService.Criteria criteria = service.readCriteria(request);
            String row =
                '{"Application":"Browser","Browser":"Chrome","Platform":"Linux","LoginUrl":"example.test",' +
                '"LoginSubType":"Other","TlsProtocol":"TLS 1.3","CountryIso":"JP","OptionsIsPost":false}';
            List<LoginHistory> rows = (List<LoginHistory>) JSON.deserialize(
                '[' + row + ',' + row.replace('false', 'true') + ']',
                List<LoginHistory>.class
            );
            Assert.areEqual(1, service.buildPage(rows, 2, criteria.getHistoryTerms()).records.size());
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

    /**
     * ログイン日時の項目名と実行ユーザーの表示ラベルの対応
     */
    @IsTest
    static void testGetFieldLabels() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Map<String, String> labels = service.getFieldLabels();
            Test.stopTest();
            Assert.areEqual(LoginHistory.LoginTime.getDescribe().getLabel(), labels.get('LoginTime'));
        }
    }

    /**
     * 履歴表示用の氏名とログイン名をユーザーID別に取得
     */
    @IsTest
    static void testBuildUserLabels() {
        System.runAs(testAdminUser) {
            List<User> users = [SELECT Id, Username, Name FROM User WHERE Id = :testAdminUser.Id WITH USER_MODE];
            Test.startTest();
            LoginHistoryExplorerService.UserLabels labels = service.buildUserLabels(users);
            Test.stopTest();
            Assert.areEqual(users[0].Username, labels.usernames.get(testAdminUser.Id));
            Assert.areEqual(users[0].Name, labels.displayNames.get(testAdminUser.Id));
        }
    }

    /** 同じ利用者の複数のログインを一つの照会対象にまとめる */
    @IsTest
    static void testCollectUserIds() {
        System.runAs(testAdminUser) {
            LoginHistory row = (LoginHistory) JSON.deserialize(
                JSON.serialize(new Map<String, Id>{ 'UserId' => testAdminUser.Id }),
                LoginHistory.class
            );
            Test.startTest();
            Set<Id> ids = service.collectUserIds(new List<LoginHistory>{ row, row });
            Test.stopTest();
            Assert.areEqual(new Set<Id>{ testAdminUser.Id }, ids);
        }
    }
}