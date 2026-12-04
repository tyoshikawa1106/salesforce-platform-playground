/**
 * 設定変更履歴の検索条件と表示データのテスト
 */
@IsTest
private class SetupAuditTrailExplorerServiceTest {
    private static User testUser = new User(Id = UserInfo.getUserId());

    /**
     * 専用権限の不足・取得失敗時の参照拒否
     */
    @IsTest
    static void testRequireAccess() {
        System.runAs(testUser) {
            UserPermissionAccess denied = (UserPermissionAccess) JSON.deserialize(
                '{"PermissionsViewSetup":true,"PermissionsViewSetupAuditTrail":false}', UserPermissionAccess.class);
            UserPermissionAccess allowed = (UserPermissionAccess) JSON.deserialize(
                '{"PermissionsViewSetup":false,"PermissionsViewSetupAuditTrail":true}', UserPermissionAccess.class);
            Test.startTest();
            Assert.areEqual('利用権限の確認：「設定変更履歴の参照」権限が必要です。システム管理者にお問い合わせください。',
                accessError(new List<UserPermissionAccess>{ denied }), '専用権限の不足を通知');
            Assert.areEqual('利用権限の確認：権限を確認できませんでした。もう一度お試しください。',
                accessError(new List<UserPermissionAccess>()), '確認不能時は利用を停止');
            Assert.isNull(accessError(new List<UserPermissionAccess>{ allowed }), '専用権限があれば利用可能');
            Test.stopTest();
        }
    }

    /**
     * 監査履歴へのアクセス拒否理由
     * @param permissions 実行ユーザーの権限情報
     * @return 監査履歴へのアクセス拒否理由
     */
    private static String accessError(List<UserPermissionAccess> permissions) {
        try {
            SetupAuditTrailExplorerService.requireAccess(permissions);
            return null;
        } catch (AuraHandledException error) {
            return error.getMessage();
        }
    }

    @IsTest
    static void testSummarizeOptions() {
        System.runAs(testUser) {
            Test.startTest();
            // 重複を除いたセクション候補の生成
            SetupAuditTrail row = (SetupAuditTrail) JSON.deserialize('{"Section":"Apex クラス"}', SetupAuditTrail.class);

            SetupAuditTrailExplorerWrapper result = SetupAuditTrailExplorerService.summarizeOptions(
                new List<SetupAuditTrail>{row, row, new SetupAuditTrail()}, 3
            );

            Assert.areEqual(new List<String>{'Apex クラス'}, result.options.get('section'), '空欄と重複を候補から除きます。');

            // ログイン名がない作成者の氏名・ID による候補表示
            String userId = String.valueOf(UserInfo.getUserId());
            row = (SetupAuditTrail) JSON.deserialize(
                '{"Action":"suOrgAdminLogin","CreatedById":"' + userId + '","CreatedBy":{"attributes":{"type":"User"},"Name":"監査担当"}}',
                SetupAuditTrail.class
            );

            result = SetupAuditTrailExplorerService.summarizeOptions(new List<SetupAuditTrail>{ row }, 1);

            Assert.areEqual('監査担当', result.userNames.get(userId), 'ログイン名が空でも氏名を返します。');
            Assert.isFalse(result.userOptions.containsKey(userId), '取得できないログイン名は返しません。');
            Test.stopTest();
        }
    }

    /**
     * 不正な検索日の拒否
     */
    @IsTest
    static void testCheckPeriod() {
        System.runAs(testUser) {
            try {
                SetupAuditTrailExplorerService.checkPeriod(Date.newInstance(2026, 11, 1), Date.newInstance(2026, 12, 1));
                Assert.fail('対象月と一致しない日付を拒否する必要があります。');
            } catch (AuraHandledException error) {
                Assert.isNotNull(error, '入力エラーを返します。');
            }
        }
    }

    /**
     * 不完全なページカーソルの拒否
     */
    @IsTest
    static void testCheckCursor() {
        System.runAs(testUser) {
            try {
                SetupAuditTrailExplorerService.checkCursor(null, System.now());
                Assert.fail('日時だけのページ条件を拒否する必要があります。');
            } catch (AuraHandledException error) {
                Assert.isNotNull(error, '取得条件のエラーを返します。');
            }
        }
    }

    /**
     * 監査履歴ページの集計と次カーソル
     */
    @IsTest
    static void testMidnight() {
        System.runAs(testUser) {
            SetupAuditTrailExplorerService.checkCursor(null, null);
            Test.startTest();
            Datetime midnight = SetupAuditTrailExplorerService.midnight(Date.newInstance(2026, 11, 1));
            Test.stopTest();
            Assert.isNotNull(midnight, '日付を検索境界に変換します。');
        }
    }

    /**
     * 監査履歴ページの集計と次カーソル
     */
    @IsTest
    static void testSummarizeChart() {
        System.runAs(testUser) {
            SetupAuditTrail row = (SetupAuditTrail) JSON.deserialize(
                '{"CreatedDate":"2026-11-01T00:00:00.000Z","Action":"suOrgAdminLogin","CreatedById":"005000000000001"}', SetupAuditTrail.class
            );
            List<SetupAuditTrail> rows = new List<SetupAuditTrail>{row, row, row};
            SetupAuditTrailExplorerService.checkCursor(null, null);
            Test.startTest();
            SetupAuditTrailExplorerWrapper result = SetupAuditTrailExplorerService.summarizeChart(rows, 2);
            Test.stopTest();
            Assert.areEqual(row.CreatedDate, result.nextTime, '次のページの境界を返します。');
            Assert.areEqual(1, result.buckets.size(), '同じ操作を一つに集計します。');
            Assert.areEqual(2, result.buckets[0].count, '次ページの行を集計から除きます。');
        }
    }

    /**
     * 監査履歴ページの集計と次カーソル
     */
    @IsTest
    static void testSummarizeDetails() {
        System.runAs(testUser) {
            SetupAuditTrail row = (SetupAuditTrail) JSON.deserialize(
                '{"CreatedDate":"2026-11-01T00:00:00.000Z","Action":"suOrgAdminLogin","CreatedById":"005000000000001"}', SetupAuditTrail.class
            );
            List<SetupAuditTrail> rows = new List<SetupAuditTrail>{row, row};
            Test.startTest();
            SetupAuditTrailExplorerWrapper detail = SetupAuditTrailExplorerService.summarizeDetails(rows, 3);
            Test.stopTest();
            Assert.areEqual(2, detail.records.size(), '一覧用の明細を返します。');
        }
    }

    /**
     * 一致するセクションのないページでのカーソル維持
     */
    @IsTest
    static void testSummarizeMatches() {
        System.runAs(testUser) {
            SetupAuditTrail other = (SetupAuditTrail) JSON.deserialize(
                '{"Id":"0Ym000000000001","CreatedDate":"2026-11-01T00:00:00.000Z","Section":"Apps"}', SetupAuditTrail.class
            );
            SetupAuditTrail match = (SetupAuditTrail) JSON.deserialize('{"Id":"0Ym000000000002","Section":"Apex"}', SetupAuditTrail.class);
            Test.startTest();
            SetupAuditTrailExplorerWrapper first = SetupAuditTrailExplorerService.summarizeMatches(new List<SetupAuditTrail>{other, match}, 1, 'Apex');
            SetupAuditTrailExplorerWrapper last = SetupAuditTrailExplorerService.summarizeMatches(new List<SetupAuditTrail>{match}, 1, 'Apex');
            Test.stopTest();
            Assert.isTrue(first.records.isEmpty(), '一致しない行と先読み行を送信しません。');
            Assert.areEqual(other.Id, first.nextId, '取得元のページ境界から再開します。');
            Assert.areEqual(other.CreatedDate, first.nextTime, '境界日時を保持します。');
            Assert.areEqual(new List<SetupAuditTrail>{match}, last.records, '次のページで一致行を取得します。');
            Assert.isNull(last.nextId, '最終ページに続きはありません。');
        }
    }

    /**
     * 文字数上限に達した行の日時・ID の引き継ぎ
     */
    @IsTest
    static void testAppend1() {
        System.runAs(testUser) {
            List<SetupAuditTrail> rows = (List<SetupAuditTrail>) JSON.deserialize(
                '[{"Id":"0Ym000000000003","CreatedDate":"2026-11-01T00:02:00.000Z","Action":"A","Display":"更"},' +
                '{"Id":"0Ym000000000002","CreatedDate":"2026-11-01T00:01:00.000Z","Section":"設定"},' +
                '{"Id":"0Ym000000000001","CreatedDate":"2026-11-01T00:00:00.000Z","Display":"次"}]',
                List<SetupAuditTrail>.class
            );
            SetupAuditTrail boundary = rows[1];
            SetupAuditTrailExplorerService.CsvPage textPage = new SetupAuditTrailExplorerService.CsvPage(3);
            textPage.textBudget = 4;
            SetupAuditTrailExplorerService.CsvPage smallPage = new SetupAuditTrailExplorerService.CsvPage(3);
            smallPage.textBudget = 1;
            SetupAuditTrailExplorerService.CsvPage countPage = new SetupAuditTrailExplorerService.CsvPage(2);

            Test.startTest();
            Assert.isTrue(textPage.append(new List<SetupAuditTrail>{rows[0]}));
            Assert.isFalse(textPage.append(new List<SetupAuditTrail>{rows[1], rows[2]}));
            Assert.isFalse(smallPage.append(rows));
            Assert.isFalse(countPage.append(rows));
            Test.stopTest();

            SetupAuditTrailExplorerWrapper result = textPage.result;
            SetupAuditTrailExplorerWrapper oversized = smallPage.result;
            SetupAuditTrailExplorerWrapper counted = countPage.result;
            Assert.areEqual(1, oversized.records.size(), '先頭行だけで文字数を超えた場合も出力を進めます。');
            Assert.areEqual(rows[0].Id, oversized.nextId, '超過した先頭行の次から再開します。');
            Assert.areEqual(2, counted.records.size(), '文字数に余裕があっても件数上限で区切ります。');
            Assert.areEqual(boundary.Id, counted.nextId, '件数で区切った場合も次の行を失いません。');
            Assert.areEqual(2, result.records.size(), '4文字に収まる2行までを返します。');
            Assert.areEqual(boundary.Id, result.nextId, '最後に出力した行のIDから再開します。');
            Assert.areEqual(boundary.CreatedDate, result.nextTime, '最後に出力した行の日時から再開します。');
        }
    }

    /**
     * 上限内のCSVページの取得
     */
    @IsTest
    static void testAppend2() {
        System.runAs(testUser) {
            List<SetupAuditTrail> rows = new List<SetupAuditTrail>{new SetupAuditTrail(), new SetupAuditTrail()};
            SetupAuditTrailExplorerService.CsvPage complete = new SetupAuditTrailExplorerService.CsvPage(2);
            Assert.isTrue(complete.append(rows));
            SetupAuditTrailExplorerWrapper page = complete.result;
            Assert.areEqual(2, page.records.size(), '件数上限ちょうどの全行を出力します。');
            Assert.isNull(page.nextTime, '続きがなければカーソルを返しません。');
        }
    }
}