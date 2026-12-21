/**
 * 設定変更履歴エクスプローラー画面
 */
@IsTest
private with sharing class SetupAuditTrailExplorerServiceTest {
    private static SetupAuditTrailExplorerService service = new SetupAuditTrailExplorerService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 専用権限の不足・取得失敗時の参照拒否
     */
    @IsTest
    static void testRequireAccess() {
        System.runAs(testAdminUser) {
            UserPermissionAccess denied = (UserPermissionAccess) JSON.deserialize(
                '{"PermissionsViewSetup":true,"PermissionsViewSetupAuditTrail":false}',
                UserPermissionAccess.class
            );
            UserPermissionAccess allowed = (UserPermissionAccess) JSON.deserialize(
                '{"PermissionsViewSetup":false,"PermissionsViewSetupAuditTrail":true}',
                UserPermissionAccess.class
            );
            Test.startTest();
            Assert.areEqual(
                '利用権限の確認：「設定変更履歴の参照」権限が必要です。システム管理者にお問い合わせください。',
                accessError(new List<UserPermissionAccess>{ denied })
            );
            Assert.areEqual(
                '利用権限の確認：権限を確認できませんでした。もう一度お試しください。',
                accessError(new List<UserPermissionAccess>())
            );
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
            SetupAuditTrail row = (SetupAuditTrail) JSON.deserialize(
                '{"Section":"Apex クラス"}',
                SetupAuditTrail.class
            );

            SetupAuditTrailExplorerWrapper result = service.summarizeOptions(
                new List<SetupAuditTrail>{ row, row, new SetupAuditTrail() },
                3
            );

            Assert.areEqual(new List<String>{ 'Apex クラス' }, result.options.get('section'));

            // ログイン名がない作成者の氏名・ID による候補表示
            String userId = String.valueOf(UserInfo.getUserId());
            row = (SetupAuditTrail) JSON.deserialize(
                '{"Action":"suOrgAdminLogin","CreatedById":"' +
                    userId +
                    '","CreatedBy":{"attributes":{"type":"User"},"Name":"監査担当"}}',
                SetupAuditTrail.class
            );

            result = service.summarizeOptions(new List<SetupAuditTrail>{ row }, 1);

            Assert.areEqual('監査担当', result.userNames.get(userId));
            Assert.isFalse(result.userOptions.containsKey(userId));

            // 変更者を参照できないときはログイン名も表示名も補完しない
            SetupAuditTrail hidden = (SetupAuditTrail) JSON.deserialize(
                '{"CreatedById":"' + userId + '"}',
                SetupAuditTrail.class
            );
            result = service.summarizeOptions(new List<SetupAuditTrail>{ hidden }, 1);
            Assert.isTrue(result.userNames.isEmpty());
            Assert.isTrue(result.userOptions.isEmpty());

            // 先読み行の作成者は候補へ混ぜず、参照できたログイン名で区別
            SetupAuditTrail visible = (SetupAuditTrail) JSON.deserialize(
                '{"CreatedById":"' +
                    userId +
                    '","CreatedBy":{"attributes":{"type":"User"},"Username":"audit@example.test"}}',
                SetupAuditTrail.class
            );
            result = service.summarizeOptions(new List<SetupAuditTrail>{ visible, row }, 1);
            Assert.areEqual('audit@example.test', result.userOptions.get(userId));
            Assert.isTrue(result.userNames.isEmpty());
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
                service.checkPeriod(Date.newInstance(2026, 11, 1), Date.newInstance(2026, 12, 1));
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('対象月と日付'));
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
                service.checkCursor(null, System.now());
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('ページの取得条件'));
            }
            Test.stopTest();
        }
    }

    /**
     * 監査履歴の検索日から当日午前0時を算出
     */
    @IsTest
    static void testGetMidnight() {
        System.runAs(testAdminUser) {
            service.checkCursor(null, null);
            Test.startTest();
            Datetime midnight = service.getMidnight(Date.newInstance(2026, 11, 1));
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
                '{"CreatedDate":"2026-11-01T00:00:00.000Z","Action":"suOrgAdminLogin","CreatedById":"005000000000001"}',
                SetupAuditTrail.class
            );
            List<SetupAuditTrail> rows = new List<SetupAuditTrail>{ row, row, row };
            service.checkCursor(null, null);
            Test.startTest();
            SetupAuditTrailExplorerWrapper result = service.summarizeChart(rows, 2);
            Test.stopTest();
            Assert.areEqual(row.CreatedDate, result.nextTime);
            Assert.areEqual(1, result.buckets.size());
            Assert.areEqual(2, result.buckets[0].count);
            // 先読み分を含む入力一覧は集計後も保持
            Assert.areEqual(3, rows.size());
        }
    }

    /**
     * 監査履歴の明細ページに対象の2件を格納
     */
    @IsTest
    static void testSummarizeDetails() {
        System.runAs(testAdminUser) {
            SetupAuditTrail row = (SetupAuditTrail) JSON.deserialize(
                '{"CreatedDate":"2026-11-01T00:00:00.000Z","Action":"suOrgAdminLogin","CreatedById":"005000000000001"}',
                SetupAuditTrail.class
            );
            List<SetupAuditTrail> rows = new List<SetupAuditTrail>{ row, row };
            Test.startTest();
            SetupAuditTrailExplorerWrapper detail = service.summarizeDetails(rows, 3);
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
                '{"Id":"0Ym000000000001","CreatedDate":"2026-11-01T00:00:00.000Z","Section":"Apps"}',
                SetupAuditTrail.class
            );
            SetupAuditTrail match = (SetupAuditTrail) JSON.deserialize(
                '{"Id":"0Ym000000000002","Section":"Apex"}',
                SetupAuditTrail.class
            );
            Test.startTest();
            SetupAuditTrailExplorerWrapper first = service.summarizeMatches(
                new List<SetupAuditTrail>{ other, match },
                1,
                'Apex'
            );
            SetupAuditTrailExplorerWrapper last = service.summarizeMatches(
                new List<SetupAuditTrail>{ match },
                1,
                'Apex'
            );
            Test.stopTest();
            Assert.isTrue(first.records.isEmpty());
            Assert.areEqual(other.Id, first.nextId);
            Assert.areEqual(other.CreatedDate, first.nextTime);
            Assert.areEqual(new List<SetupAuditTrail>{ match }, last.records);
            Assert.isNull(last.nextId);
        }
    }

    /**
     * CSVページの文字数上限に応じて行追加と継続位置を確認
     */
    @IsTest
    static void testAppendRows() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 文字数上限に達した行の日時・ID の引き継ぎ
            List<SetupAuditTrail> limitedRows = (List<SetupAuditTrail>) JSON.deserialize(
                '[{"Id":"0Ym000000000003","CreatedDate":"2026-11-01T00:02:00.000Z","Action":"A","Display":"更"},' +
                    '{"Id":"0Ym000000000002","CreatedDate":"2026-11-01T00:01:00.000Z","Section":"設定"},' +
                    '{"Id":"0Ym000000000001","CreatedDate":"2026-11-01T00:00:00.000Z","Display":"次"}]',
                List<SetupAuditTrail>.class
            );
            SetupAuditTrail boundary = limitedRows[1];
            SetupAuditTrailExplorerService.CsvPage textPage = new SetupAuditTrailExplorerService.CsvPage(3);
            textPage.textBudget = 4;
            SetupAuditTrailExplorerService.CsvPage smallPage = new SetupAuditTrailExplorerService.CsvPage(3);
            smallPage.textBudget = 1;
            SetupAuditTrailExplorerService.CsvPage countPage = new SetupAuditTrailExplorerService.CsvPage(2);

            textPage.appendRows(new List<SetupAuditTrail>{ limitedRows[0] });
            Assert.isNull(textPage.wrapper.nextId);
            textPage.appendRows(new List<SetupAuditTrail>{ limitedRows[1], limitedRows[2] });
            Assert.isNotNull(textPage.wrapper.nextId);
            smallPage.appendRows(limitedRows);
            Assert.isNotNull(smallPage.wrapper.nextId);
            countPage.appendRows(limitedRows);
            Assert.isNotNull(countPage.wrapper.nextId);

            SetupAuditTrailExplorerWrapper result = textPage.wrapper;
            SetupAuditTrailExplorerWrapper oversized = smallPage.wrapper;
            SetupAuditTrailExplorerWrapper counted = countPage.wrapper;
            Assert.areEqual(1, oversized.records.size());
            Assert.areEqual(limitedRows[0].Id, oversized.nextId);
            Assert.areEqual(2, counted.records.size());
            Assert.areEqual(boundary.Id, counted.nextId);
            Assert.areEqual(2, result.records.size());
            Assert.areEqual(boundary.Id, result.nextId);
            Assert.areEqual(boundary.CreatedDate, result.nextTime);

            // 上限内のCSVページの取得
            List<SetupAuditTrail> acceptedRows = new List<SetupAuditTrail>{
                new SetupAuditTrail(),
                new SetupAuditTrail()
            };
            SetupAuditTrailExplorerService.CsvPage complete = new SetupAuditTrailExplorerService.CsvPage(2);
            complete.appendRows(acceptedRows);
            Assert.isNull(complete.wrapper.nextId);
            SetupAuditTrailExplorerWrapper page = complete.wrapper;
            Assert.areEqual(2, page.records.size());
            Assert.isNull(page.nextTime);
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
            service.requireAccess(permissions);
            return null;
        } catch (AuraHandledException e) {
            return e.getMessage();
        }
    }

    /**
     * ログイン名の大文字小文字を揃えた代理ユーザー名の取得
     */
    @IsTest
    static void testGetDelegateNames() {
        System.runAs(testAdminUser) {
            User viewer = (User) JSON.deserialize('{"Username":"Delegate@Example.com","Name":"代理担当"}', User.class);
            Test.startTest();
            Map<String, String> names = service.getDelegateNames(new List<User>{ viewer });
            Map<String, String> empty = service.getDelegateNames(new List<User>());
            Test.stopTest();
            Assert.areEqual(new Map<String, String>{ 'delegate@example.com' => '代理担当' }, names);
            Assert.isTrue(empty.isEmpty());
        }
    }

    /** CSVと画面の列見出しに現在の言語のラベルを使う */
    @IsTest
    static void testGetColumnLabels() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Map<String, String> labels = service.getColumnLabels();
            Test.stopTest();
            Assert.areEqual(12, labels.size());
            Assert.areEqual(SetupAuditTrail.Display.getDescribe().getLabel(), labels.get('Display'));
            Assert.areEqual(User.Username.getDescribe().getLabel(), labels.get('Username'));
        }
    }

    /** 本人の操作を除外し、同一の代理実行者を一度だけ照会 */
    @IsTest
    static void testCollectDelegateNames() {
        System.runAs(testAdminUser) {
            SetupAuditTrail delegated = (SetupAuditTrail) JSON.deserialize(
                '{"DelegateUser":"delegate@example.invalid"}',
                SetupAuditTrail.class
            );
            Test.startTest();
            Set<String> names = service.collectDelegateNames(new List<SetupAuditTrail>{
                delegated,
                new SetupAuditTrail(),
                delegated
            });
            Test.stopTest();
            Assert.areEqual(new Set<String>{ 'delegate@example.invalid' }, names);
        }
    }

    /** 閏日の翌日と翌月初日を同じ境界にし、検索基準時刻を越えない */
    @IsTest
    static void testGetPeriodEnd() {
        System.runAs(testAdminUser) {
            Date month = Date.newInstance(2024, 2, 1);
            Date leapDay = Date.newInstance(2024, 2, 29);
            Datetime march = Datetime.newInstance(2024, 3, 1, 0, 0, 0);
            Datetime cutoff = march.addSeconds(-1);
            Test.startTest();
            Assert.areEqual(march, service.getPeriodEnd(month, null, null));
            Assert.areEqual(march, service.getPeriodEnd(month, leapDay, march.addDays(1)));
            Assert.areEqual(cutoff, service.getPeriodEnd(month, leapDay, cutoff));
            Assert.areEqual(Datetime.newInstance(2024, 2, 2, 0, 0, 0), service.getPeriodEnd(month, month, cutoff));
            Test.stopTest();
        }
    }
}