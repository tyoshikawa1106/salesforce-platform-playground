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
            LoginHistoryExplorerWrapper page = service.buildPage(records, 1, new Map<String, String>());
            Assert.areEqual(1, page.records.size(), '先読みは表示しない。');
            Assert.areEqual(records[0].LoginTime, page.nextTime, '表示末尾を次ページの境界にする。');
            LoginHistoryExplorerWrapper excluded = service.buildPage(records, 1, new Map<String, String>{'Status' => 'Success'});
            Assert.isTrue(excluded.records.isEmpty(), '該当行がないページも空で返す。');
            Assert.areEqual(records[0].LoginTime, excluded.nextTime, '状況が一致しなくても次の範囲へ進める。');
            Assert.isFalse(service.canMonitor(new List<UserPermissionAccess>()), '権限を確認できないときは拒否する。');
            Test.stopTest();
        }
    }
    /** 同一イベントの全条件を照合し、キーの大文字小文字と未記録値を区別する */
    @IsTest
    static void filtersAuditEvents() {
        System.runAs(testUser) {
            LoginHistoryExplorerService.Criteria criteria = service.readCriteria('{"monthStart":"2024-02-01","sourceIp":"192.0.2.1","eventFilter":{"loginKey":"AbC","sessionKey":"Sess"}}');
            Assert.isTrue(service.canScanEvents(criteria), 'キーを指定した月を検索できる');
            Assert.isTrue(service.canScanEvents(service.readCriteria('{"monthStart":"2024-02-01","eventFilter":{}}')), 'タブ初期表示で月内のイベントを取得できる');
            Assert.isFalse(service.canScanEvents(service.readCriteria('{"allHistory":true,"eventFilter":{}}')), '全期間のイベント取得は拒否する');
            String sample = '{"attributes":{"type":"LoginEvent"},"LoginKey":"AbC","SessionKey":"Sess","SourceIp":"192.0.2.1","EventDate":"2024-02-01T00:00:00Z","EventIdentifier":"event-a"}';
            List<SObject> events = (List<SObject>)JSON.deserialize('[' + sample + ',' + sample.replace('AbC','abc') + ']', List<SObject>.class);
            LoginHistoryExplorerWrapper first = service.matchEvents(events, criteria, 1);
            Assert.areEqual(1, first.events.size(), '全条件を満たすイベントを返す');
            Assert.areEqual('event-a', first.eventIdentifier, '同時刻の続行境界を返す');
            Assert.areEqual(1, service.matchEvents(events, criteria, 2).events.size(), '別の大文字小文字のキーを除く');
            criteria.eventFilter.sessionKey = 'other';
            Assert.isTrue(service.matchEvents(events, criteria, 2).events.isEmpty(), '異なるセッションを除く');
        }
    }

    /** 指定日の範囲を使い、複数の履歴列を同じ行で照合する。 */
    @IsTest
    static void matchesDisplayedColumns() {
        System.runAs(testUser) {
            String request = '{"monthStart":"2024-02-01","day":"2024-02-10","historyFilter":{'
                + '"application":"Browser","browser":"Chrome","platform":"Linux"}}';
            LoginHistoryExplorerService.Criteria criteria = service.readCriteria(request);
            Assert.areEqual(Datetime.newInstance(2024, 2, 10, 0, 0, 0), criteria.startAt, '利用者の現地日付の開始');
            Assert.areEqual(Datetime.newInstance(2024, 2, 11, 0, 0, 0), criteria.endAt, '翌日開始を含めない');
            String row = '{"Application":"Browser","Browser":"Chrome","Platform":"Linux"}';
            List<LoginHistory> rows = (List<LoginHistory>)JSON.deserialize('[' + row + ',' + row.replace('Linux','Mac') + ']', List<LoginHistory>.class);
            Assert.areEqual(1, service.buildPage(rows, 2, criteria.historyTerms()).records.size(), '全列が一致する履歴のみ');
            criteria.eventFilter = new LoginHistoryExplorerService.EventFilter();
            Assert.isTrue(service.canScanEvents(criteria), '日付だけでイベントを検索できる');
            criteria.day = null;
            criteria.eventFilter.browser = 'Chrome';
            Assert.isTrue(service.canScanEvents(criteria), 'ブラウザーでイベントを検索できる');
            String item = '{"attributes":{"type":"LoginEvent"},"Browser":"Chrome"}';
            List<SObject> events = (List<SObject>)JSON.deserialize('[' + item + ',' + item.replace('Chrome','Safari') + ']', List<SObject>.class);
            Assert.areEqual(1, service.matchEvents(events, criteria, 2).events.size(), '同じブラウザーのイベントのみ');
        }
    }

    /** 候補は選択した時刻、ユーザー、IPのすべてに限定する */
    @IsTest
    static void restrictsNearbyCandidates() {
        System.runAs(testUser) {
            Map<String, Object> input = new Map<String, Object>{
                'monthStart' => '2024-02-01', 'sourceIp' => '192.0.2.1',
                'eventFilter' => new Map<String, Object>{'nearTime' => '2024-02-10T12:00:00Z'}
            };
            Assert.isNull(service.readCriteria(JSON.serialize(input)), 'ユーザーのない候補検索は拒否');
            input.put('userId', testUser.Id);
            LoginHistoryExplorerService.Criteria criteria = service.readCriteria(JSON.serialize(input));
            Assert.areEqual(criteria.eventFilter.nearTime.addMinutes(-1), criteria.startAt, '下限は1分前');
            Assert.areEqual(criteria.eventFilter.nearTime.addMinutes(1), criteria.endAt, '上限は1分後');
            String sample = '{"attributes":{"type":"LoginEvent"},"SourceIp":"192.0.2.1","UserId":"' + testUser.Id + '"}';
            List<SObject> events = (List<SObject>)JSON.deserialize('[' + sample + ',' + sample.replace('"' + testUser.Id + '"', 'null') + ']', List<SObject>.class);
            Assert.areEqual(1, service.matchEvents(events, criteria, 2).events.size(), '同じIPの別ユーザーを除外');
        }
    }
}
