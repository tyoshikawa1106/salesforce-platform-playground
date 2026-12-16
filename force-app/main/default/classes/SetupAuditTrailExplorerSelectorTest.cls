/**
 * 設定変更履歴エクスプローラー画面
 */
@IsTest
private class SetupAuditTrailExplorerSelectorTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * ユーザーモードでの管理者の専用権限取得
     */
    @IsTest
    static void testGetPermissions() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<UserPermissionAccess> permissions = SetupAuditTrailExplorerSelector.getPermissions();
            Test.stopTest();
            Assert.areEqual(1, permissions.size());
            Assert.isTrue(permissions[0].PermissionsViewSetupAuditTrail);
        }
    }

    /**
     * ユーザー名に対応する代理実行者名
     */
    @IsTest
    static void testSelectDelegates() {
        System.runAs(testAdminUser) {
            List<User> viewerRows = [
                SELECT
                     Name
                    ,Username
                FROM
                    User
                WHERE
                    Id =: UserInfo.getUserId()
                WITH USER_MODE
            ];
            Assert.areEqual(1, viewerRows.size());
            User viewer = viewerRows[0];
            Test.startTest();
            List<User> delegates = SetupAuditTrailExplorerSelector.selectDelegates(
                new Set<String>{viewer.Username.toUpperCase(), 'unknown@example.com'}
            );
            Integer queries = Limits.getQueries();
            Assert.isTrue(SetupAuditTrailExplorerSelector.selectDelegates(null).isEmpty());
            List<User> empty = SetupAuditTrailExplorerSelector.selectDelegates(new Set<String>());
            Assert.areEqual(queries, Limits.getQueries());
            Test.stopTest();
            Assert.areEqual(1, delegates.size());
            Assert.areEqual(viewer.Username, delegates[0].Username);
            Assert.areEqual(viewer.Name, delegates[0].Name);
            Assert.isTrue(empty.isEmpty());
        }
    }

    /**
     * 空の選択条件と保持期間外の検索結果を確認
     */
    @IsTest
    static void testSelectPage() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 選択条件が空の場合の取得件数
            SetupAuditTrailExplorerSelector.Criteria criteria = new SetupAuditTrailExplorerSelector.Criteria();
            criteria.endAt = System.now();
            criteria.recordIds = new List<Id>();

            List<SetupAuditTrail> rows = SetupAuditTrailExplorerSelector.selectPage(
                criteria, SetupAuditTrailExplorerSelector.Projection.DETAIL, 200
            );

            Assert.isTrue(rows.isEmpty());

            // 絞り込み条件を適用したページ取得
            Datetime startAt = Datetime.newInstanceGMT(2000, 1, 1, 0, 0, 0);
            criteria = new SetupAuditTrailExplorerSelector.Criteria();
            criteria.startAt = startAt;
            criteria.endAt = startAt.addDays(1);
            criteria.userId = UserInfo.getUserId();
            criteria.action = 'PermSetCreate';
            criteria.nextId = UserInfo.getUserId();
            criteria.nextTime = startAt;

            rows = SetupAuditTrailExplorerSelector.selectPage(
                criteria, SetupAuditTrailExplorerSelector.Projection.CHART, 51
            );

            Assert.areEqual(0, rows.size());
            Test.stopTest();
        }
    }

    /**
     * 対象月に含まれる履歴の件数
     */
    @IsTest
    static void testCountMatches() {
        System.runAs(testAdminUser) {
            Datetime startAt = Datetime.newInstanceGMT(2000, 1, 1, 0, 0, 0);
            SetupAuditTrailExplorerSelector.Criteria criteria = new SetupAuditTrailExplorerSelector.Criteria();
            criteria.startAt = startAt;
            criteria.endAt = startAt.addMonths(1);
            Test.startTest();
            Integer total = SetupAuditTrailExplorerSelector.countMatches(criteria);
            Test.stopTest();
            Assert.areEqual(0, total);
        }
    }

}