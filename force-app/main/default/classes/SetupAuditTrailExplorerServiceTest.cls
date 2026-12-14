/**
 * 設定変更履歴エクスプローラー画面
 */
@IsTest
private class SetupAuditTrailExplorerServiceTest {
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 専用権限の不足・取得失敗時の参照拒否
     */
    @IsTest
    static void testRequireAccess() {
        System.runAs(testAdminUser) {
            UserPermissionAccess denied = (UserPermissionAccess) JSON.deserialize(
                '{"PermissionsViewSetup":true,"PermissionsViewSetupAuditTrail":false}', UserPermissionAccess.class);
            UserPermissionAccess allowed = (UserPermissionAccess) JSON.deserialize(
                '{"PermissionsViewSetup":false,"PermissionsViewSetupAuditTrail":true}', UserPermissionAccess.class);
            Test.startTest();
            Assert.areEqual('利用権限の確認：「設定変更履歴の参照」権限が必要です。システム管理者にお問い合わせください。',
                accessError(new List<UserPermissionAccess>{ denied }));
            Assert.areEqual('利用権限の確認：権限を確認できませんでした。もう一度お試しください。', accessError(new List<UserPermissionAccess>()));
            Assert.isNull(accessError(new List<UserPermissionAccess>{ allowed }));
            Test.stopTest();
        }
    }

    /**
     * 設定変更履歴の選択肢から空欄と重複を除く
     */
    @IsTest
    static void testSummarizeOptions() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 重複を除いたセクション候補の生成
            SetupAuditTrail row = (SetupAuditTrail) JSON.deserialize('{"Section":"Apex クラス"}', SetupAuditTrail.class);

            SetupAuditTrailExplorerWrapper result = SetupAuditTrailExplorerService.summarizeOptions(
                new List<SetupAuditTrail>{row, row, new SetupAuditTrail()}, 3
            );

            Assert.areEqual(new List<String>{'Apex クラス'}, result.options.get('section'));

            // ログイン名がない作成者の氏名・ID による候補表示
            String userId = String.valueOf(UserInfo.getUserId());
            row = (SetupAuditTrail) JSON.deserialize(
                '{"Action":"suOrgAdminLogin","CreatedById":"' + userId + '","CreatedBy":{"attributes":{"type":"User"},"Name":"監査担当"}}',
                SetupAuditTrail.class
            );

            result = SetupAuditTrailExplorerService.summarizeOptions(new List<SetupAuditTrail>{ row }, 1);

            Assert.areEqual('監査担当', result.userNames.get(userId));
            Assert.isFalse(result.userOptions.containsKey(userId));
            Test.stopTest();
        }
    }

    /**
     * 不正な検索日の拒否
     */
    @IsTest
    static void testCheckPeriod() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                SetupAuditTrailExplorerService.checkPeriod(Date.newInstance(2026, 11, 1), Date.newInstance(2026, 12, 1));
                Assert.fail();
            } catch (AuraHandledException error) {
                Assert.isNotNull(error);
            }
            Test.stopTest();
        }
    }

    /**
     * 不完全なページカーソルの拒否
     */
    @IsTest
    static void testCheckCursor() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                SetupAuditTrailExplorerService.checkCursor(null, System.now());
                Assert.fail();
            } catch (AuraHandledException error) {
                Assert.isNotNull(error);
            }
            Test.stopTest();
        }
    }

    /**
     * 監査履歴の検索日から当日午前0時を算出
     */
    @IsTest
    static void testMidnight() {
        System.runAs(testAdminUser) {
            SetupAuditTrailExplorerService.checkCursor(null, null);
            Test.startTest();
            Datetime midnight = SetupAuditTrailExplorerService.midnight(Date.newInstance(2026, 11, 1));
            Test.stopTest();
            Assert.isNotNull(midnight);
        }
    }

    /**
     * グラフ用に監査履歴を集計し、次の取得開始日時を返す
     */
    @IsTest
    static void testSummarizeChart() {
        System.runAs(testAdminUser) {
            SetupAuditTrail row = (SetupAuditTrail) JSON.deserialize(
                '{"CreatedDate":"2026-11-01T00:00:00.000Z","Action":"suOrgAdminLogin","CreatedById":"005000000000001"}', SetupAuditTrail.class
            );
            List<SetupAuditTrail> rows = new List<SetupAuditTrail>{row, row, row};
            SetupAuditTrailExplorerService.checkCursor(null, null);
            Test.startTest();
            SetupAuditTrailExplorerWrapper result = SetupAuditTrailExplorerService.summarizeChart(rows, 2);
            Test.stopTest();
            Assert.areEqual(row.CreatedDate, result.nextTime);
            Assert.areEqual(1, result.buckets.size());
            Assert.areEqual(2, result.buckets[0].count);
        }
    }

    /**
     * 監査履歴の明細ページに対象の2件を格納
     */
    @IsTest
    static void testSummarizeDetails() {
        System.runAs(testAdminUser) {
            SetupAuditTrail row = (SetupAuditTrail) JSON.deserialize(
                '{"CreatedDate":"2026-11-01T00:00:00.000Z","Action":"suOrgAdminLogin","CreatedById":"005000000000001"}', SetupAuditTrail.class
            );
            List<SetupAuditTrail> rows = new List<SetupAuditTrail>{row, row};
            Test.startTest();
            SetupAuditTrailExplorerWrapper detail = SetupAuditTrailExplorerService.summarizeDetails(rows, 3);
            Test.stopTest();
            Assert.areEqual(2, detail.records.size());
        }
    }

    /**
     * 一致するセクションのないページでのカーソル維持
     */
    @IsTest
    static void testSummarizeMatches() {
        System.runAs(testAdminUser) {
            SetupAuditTrail other = (SetupAuditTrail) JSON.deserialize(
                '{"Id":"0Ym000000000001","CreatedDate":"2026-11-01T00:00:00.000Z","Section":"Apps"}', SetupAuditTrail.class
            );
            SetupAuditTrail match = (SetupAuditTrail) JSON.deserialize('{"Id":"0Ym000000000002","Section":"Apex"}', SetupAuditTrail.class);
            Test.startTest();
            SetupAuditTrailExplorerWrapper first = SetupAuditTrailExplorerService.summarizeMatches(new List<SetupAuditTrail>{other, match}, 1, 'Apex');
            SetupAuditTrailExplorerWrapper last = SetupAuditTrailExplorerService.summarizeMatches(new List<SetupAuditTrail>{match}, 1, 'Apex');
            Test.stopTest();
            Assert.isTrue(first.records.isEmpty());
            Assert.areEqual(other.Id, first.nextId);
            Assert.areEqual(other.CreatedDate, first.nextTime);
            Assert.areEqual(new List<SetupAuditTrail>{match}, last.records);
            Assert.isNull(last.nextId);
        }
    }

    /**
     * 文字数上限に達した行の日時・ID の引き継ぎ
     */
    @IsTest
    static void testAppend1() {
        System.runAs(testAdminUser) {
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
            Assert.areEqual(1, oversized.records.size());
            Assert.areEqual(rows[0].Id, oversized.nextId);
            Assert.areEqual(2, counted.records.size());
            Assert.areEqual(boundary.Id, counted.nextId);
            Assert.areEqual(2, result.records.size());
            Assert.areEqual(boundary.Id, result.nextId);
            Assert.areEqual(boundary.CreatedDate, result.nextTime);
        }
    }

    /**
     * 上限内のCSVページの取得
     */
    @IsTest
    static void testAppend2() {
        System.runAs(testAdminUser) {
            List<SetupAuditTrail> rows = new List<SetupAuditTrail>{new SetupAuditTrail(), new SetupAuditTrail()};
            SetupAuditTrailExplorerService.CsvPage complete = new SetupAuditTrailExplorerService.CsvPage(2);
            Test.startTest();
            Assert.isTrue(complete.append(rows));
            Test.stopTest();
            SetupAuditTrailExplorerWrapper page = complete.result;
            Assert.areEqual(2, page.records.size());
            Assert.isNull(page.nextTime);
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
}