/**
 * 組織探索APIのロール階層・上司階層・一覧取得
 */
@IsTest
private with sharing class OrgExplorerControllerTest {

    private static TeamData teamData = new TeamData();

    private static OrgExplorerSelector selector = new OrgExplorerSelector();
    private static User testUser = new User(Id = UserInfo.getUserId());

    /**
     * ロール名の制御文字と初期API名を区別して照合
     */
    @IsTest
    static void testSearchRoles1() {
        System.runAs(testUser) {
            List<UserRole> roles = new List<UserRole>{
                new UserRole(Name = '探索%文字', DeveloperName = 'LiteralRole'),
                new UserRole(Name = '探索別文字', DeveloperName = 'OtherRole')
            };
            insert roles;
            OrgExplorerSearchRequest request = new OrgExplorerSearchRequest();
            request.requestId = 'role-search';
            request.term = '探索%';
            Test.startTest();
            OrgExplorerPageResponse literal = OrgExplorerController.searchRoles(request);
            request.term = '';
            request.developerName = 'LiteralRole';
            OrgExplorerPageResponse initial = OrgExplorerController.searchRoles(request);
            request.term = '探索';
            Assert.areEqual('入力内容を確認してください。', getFailureMessage('ROLES', request), '固定の公開例外で要求を拒否');
            Test.stopTest();
            Assert.areEqual(1, literal.nodes.size(), 'ワイルドカードで検索範囲を拡大しない');
            Assert.areEqual(roles[0].Id, literal.nodes[0].recordId, '名称が一致した候補だけを返す');
            Assert.areEqual(roles[0].Id, initial.nodes[0].recordId, 'API名完全一致で初期候補を解決');
        }
    }

    /**
     * 未入力候補と一文字前方一致を区別し、不正API名を拒否
     */
    @IsTest
    static void testSearchRoles2() {
        System.runAs(testUser) {
            OrgExplorerSearchRequest request = new OrgExplorerSearchRequest();
            request.requestId = 'role-invalid';
            Test.startTest();
            OrgExplorerPageResponse empty = OrgExplorerController.searchRoles(request);
            request.term = '探';
            OrgExplorerPageResponse shortName = OrgExplorerController.searchRoles(request);
            request.term = '';
            request.developerName = 'Invalid%Name';
            Assert.areEqual('入力内容を確認してください。', getFailureMessage('ROLES', request), '固定の公開例外で要求を拒否');
            request.developerName = 'MissingRoleForExplorerTest';
            OrgExplorerPageResponse missing = OrgExplorerController.searchRoles(request);
            Test.stopTest();
            Assert.isNotNull(empty.nodes, '未入力も正常な候補一覧として返す');
            Assert.isNotNull(shortName.nodes, '一文字の検索も正常な候補一覧として返す');
            Assert.areEqual(0, missing.nodes.size(), '他のロールで初期値を補わない');
        }
    }

    /**
     * 空入力と名称検索でのロール候補の範囲
     */
    @IsTest
    static void testSearchRoles3() {
        System.runAs(testUser) {
            UserRole parent = new UserRole(Name = '候補親');
            insert parent;
            UserRole child = new UserRole(Name = '候補子', ParentRoleId = parent.Id);
            insert child;
            OrgExplorerSearchRequest request = new OrgExplorerSearchRequest();
            request.requestId = 'browse-roots';
            Test.startTest();
            OrgExplorerPageResponse roots = OrgExplorerController.searchRoles(request);
            request.term = '候補子';
            OrgExplorerPageResponse matches = OrgExplorerController.searchRoles(request);
            Test.stopTest();
            Set<Id> rootIds = indexNodes(roots.nodes).keySet();
            Assert.isFalse(rootIds.isEmpty(), '最上位ロールを取得');
            Integer userRoleCount = [
                SELECT
                     COUNT()
                FROM
                    UserRole
                WHERE
                    Id IN: rootIds
                AND
                    ParentRoleId != null
            ];
            Assert.areEqual(0, userRoleCount, '未入力候補はすべて最上位');
            Assert.isFalse(rootIds.contains(child.Id), '未入力では下位を含めない');
            Assert.areEqual(child.Id, matches.nodes[0].recordId, '名称が一致した下位を返す');
        }
    }

    /**
     * null・異種ID・壊れた継続値を照会前に拒否
     */
    @IsTest
    static void testGetCapabilities1() {
        System.runAs(testUser) {
            Test.startTest();
            Assert.areEqual('入力内容を確認してください。', getFailureMessage('CAPABILITIES', null), '固定の公開例外で要求を拒否');
            Assert.areEqual('入力内容を確認してください。', getFailureMessage('CAPABILITIES', ''), '固定の公開例外で要求を拒否');
            Assert.areEqual('入力内容を確認してください。', getFailureMessage('CAPABILITIES', 'invalid*key'), '固定の公開例外で要求を拒否');
            Test.stopTest();
        }
    }

    /**
     * null・異種ID・壊れた継続値を照会前に拒否
     */
    @IsTest
    static void testGetPage1() {
        System.runAs(testUser) {
            OrgExplorerPageRequest page = new OrgExplorerPageRequest();
            page.requestId = 'bad-page';
            page.mode = 'MANAGER';
            page.scope = 'ROLE_STRUCTURE';
            Test.startTest();
            Assert.areEqual('入力内容を確認してください。', getFailureMessage('PAGE', page), '固定の公開例外で要求を拒否');
            page.mode = 'ROLE';
            page.parentId = testUser.Id;
            Assert.areEqual('入力内容を確認してください。', getFailureMessage('PAGE', page), '固定の公開例外で要求を拒否');
            page.parentId = null;
            page.cursor = 'invalid-base64';
            Assert.areEqual('ページの有効期限または条件が変わりました。再読込してください。', getFailureMessage('PAGE', page), '固定の公開例外で要求を拒否');
            Assert.areEqual('入力内容を確認してください。', getFailureMessage('PAGE', null), '固定の公開例外で要求を拒否');
            Integer queries = Limits.getQueries();
            Test.stopTest();
            Assert.areEqual(0, queries, '不正要求ではSOQLを実行しない');
        }
    }

    /**
     * null・異種ID・壊れた継続値を照会前に拒否
     */
    @IsTest
    static void testSearchRoles4() {
        System.runAs(testUser) {
            Test.startTest();
            Assert.areEqual('入力内容を確認してください。', getFailureMessage('ROLES', null), '固定の公開例外で要求を拒否');
            Test.stopTest();
        }
    }

    /**
     * 多数所属ユーザーを欠落・重複なくロール単位にページ取得
     */
    @IsTest
    static void testGetPage2() {
        System.runAs(testUser) {
            UserRole role = new UserRole(Name = '所属一覧試験');
            insert role;
            List<User> members = teamData.createInactiveUsers(3, testUser.Id);
            for (Integer index = 0; index < members.size(); index++) {
                members[index].UserRoleId = role.Id;
                members[index].FirstName = '';
                members[index].LastName = 'B同名境界';
                members[index].Department = '試験部署';
                members[index].Title = '試験役職';
            }
            members[0].LastName = 'A順序先頭';
            insert members;
            OrgExplorerPageRequest request = new OrgExplorerPageRequest();
            request.requestId = 'member-pages';
            request.mode = 'ROLE';
            request.scope = 'ROLE_MEMBERS';
            request.pageSize = 2;
            request.parentId = role.Id;
            request.includeInactive = true;
            List<User> expected = [
                SELECT
                     Id
                FROM
                    User
                WHERE
                    UserRoleId =: role.Id
                ORDER BY Name, Id
            ];
            Test.startTest();
            OrgExplorerPageResponse first = OrgExplorerController.getPage(request);
            request.paginationCursor = (Database.PaginationCursor) JSON.deserialize(
                JSON.serialize(first.paginationCursor),
                Database.PaginationCursor.class
            );
            OrgExplorerPageResponse revisited = OrgExplorerController.getPage(request);
            Assert.areEqual(
                first.nodes[0].recordId,
                revisited.nodes[0].recordId,
                '標準カーソルをJSON往復して先頭へ戻れる'
            );
            Assert.areEqual(2, revisited.nodes.size(), '先頭復帰でも表示件数を維持');
            OrgExplorerPageResponse second = readNextPage(request, first);
            Test.stopTest();
            assertMemberPages(new List<OrgExplorerPageResponse>{ first, second }, expected);
        }
    }

    /**
     * 機能情報取得時のユーザー照会の省略
     */
    @IsTest
    static void testGetCapabilities2() {
        System.runAs(testUser) {
            String request = 'caps-no-user';
            Test.startTest();
            OrgExplorerCapabilitiesResponse response = OrgExplorerController.getCapabilities(request);
            Integer queries = Limits.getQueries();
            Test.stopTest();
            Assert.areEqual(new OrgExplorerAccessPolicy().getCardFieldLabels(), response.cardFieldLabels, '機能情報に参照可能な項目ラベルを含める');
            Assert.areEqual(0, queries, '自分表示用のユーザー照会を実行しない');
            Assert.isFalse(JSON.serialize(response).contains('currentUserNode'), '廃止した起点を応答しない');
        }
    }

    /**
     * 上司が参照不能・未登録の場合の応答
     */
    @IsTest
    static void testGetPage3() {
        System.runAs(testUser) {
            OrgExplorerPageRequest request = managerRequest('MANAGER_MEMBERS', fakeId(User.SObjectType));
            Test.startTest();
            Assert.areEqual('対象を表示できません。検索または再読込をお試しください。', getFailureMessage('PAGE', request), '固定の公開例外で要求を拒否');
            Test.stopTest();
        }
    }

    /**
     * 一般メンバーを構造へ含めず直属人数を対応
     */
    @IsTest
    static void testGetPage4() {
        System.runAs(testUser) {
            UserRole role = new UserRole(Name = '試験営業ロール');
            insert role;
            List<User> team = teamData.createTeam(2, role);
            OrgExplorerPageRequest rootPage = structureFrom(previousManager(team[0].Id), 'ALL');
            OrgExplorerPageRequest managerPage = structureFrom(previousManager(team[1].Id), 'ALL');
            Test.startTest();
            OrgExplorerPageResponse rootResponse = OrgExplorerController.getPage(rootPage);
            OrgExplorerPageResponse response = OrgExplorerController.getPage(managerPage);
            OrgExplorerPageResponse members = OrgExplorerController.getPage(managerRequest('MANAGER_MEMBERS', team[0].Id));
            Test.stopTest();
            Assert.areEqual(role.Name, members.nodes[0].roleName, '一覧にも可視ロール名を取得する');
            Assert.isTrue(members.memberColumns.contains('roleName'), '上司の一覧だけにロール列を提供する');
            Map<Id, OrgExplorerPageResponse.Node> nodes = indexNodes(response.nodes);
            Assert.isTrue(indexNodes(rootResponse.nodes).containsKey(team[0].Id), '部下を持つ上位管理者を表示');
            Assert.isTrue(nodes.containsKey(team[1].Id), '部下を持つ下位管理者を表示');
            Assert.isFalse(nodes.containsKey(team[2].Id), '一般メンバーは構造へ含めない');
            Assert.areEqual('USER:' + team[0].Id, nodes.get(team[1].Id).parentKey, 'ManagerIdで接続');
            Assert.areEqual(2, response.memberCounts.get(team[1].Id), '子孫でなく直属部下を集計');
            Assert.areEqual('試験営業部', nodes.get(team[1].Id).department, '部署を取得');
            Assert.areEqual('試験課長', nodes.get(team[1].Id).title, '役職を取得');
            Assert.areEqual(
                '試験営業ロール',
                response.cardRoles.get(team[1].Id).get('name'),
                '参照可能な所属ロール名を取得'
            );
            Assert.areEqual('VALUE', response.cardRoles.get(team[1].Id).get('state'), '可視ロールを明示');
            Assert.areEqual('EMPTY', rootResponse.cardRoles.get(team[0].Id).get('state'), 'ロール未設定を区別');
        }
    }

    /**
     * 未入力を拒否し、氏名前方一致で下位の上司も取得
     */
    @IsTest
    static void testSearchManagers1() {
        System.runAs(testUser) {
            List<User> team = teamData.createTeam(1, null);
            OrgExplorerSearchRequest request = new OrgExplorerSearchRequest();
            request.requestId = 'manager-search';
            List<User> targets = [
                SELECT
                     Name
                FROM
                    User
                WHERE
                    Id =: team[1].Id
            ];
            Assert.areEqual(1, targets.size(), '検索対象の氏名を取得');
            User target = targets[0];
            Test.startTest();
            Assert.areEqual('入力内容を確認してください。', getFailureMessage('MANAGERS', request), '固定の公開例外で要求を拒否');
            request.term = target.Name;
            OrgExplorerPageResponse names = OrgExplorerController.searchManagers(request);
            Test.stopTest();
            Assert.areEqual(team[1].Id, names.nodes[0].recordId, '入力で下位の上司も探せる');
        }
    }

    /**
     * 氏名順ページを上司と表示条件へ固定して継続
     */
    @IsTest
    static void testGetPage5() {
        System.runAs(testUser) {
            User manager = teamData.createUser('ページ上司');
            manager.IsActive = false;
            insert manager;
            List<User> members = teamData.createInactiveUsers(2, manager.Id);
            insert members;
            OrgExplorerPageRequest request = managerRequest('MANAGER_MEMBERS', manager.Id);
            request.pageSize = 1;
            Test.startTest();
            OrgExplorerPageResponse first = OrgExplorerController.getPage(request);
            request.paginationCursor = (Database.PaginationCursor) JSON.deserialize(
                JSON.serialize(first.paginationCursor),
                Database.PaginationCursor.class
            );
            request.startIndex = first.nextIndex;
            OrgExplorerPageResponse second = OrgExplorerController.getPage(request);
            request.includeInactive = false;
            Assert.areEqual('ページの有効期限または条件が変わりました。再読込してください。', getFailureMessage('PAGE', request), '固定の公開例外で要求を拒否');
            request.paginationCursor = null;
            request.startIndex = 0;
            OrgExplorerPageResponse active = OrgExplorerController.getPage(request);
            Test.stopTest();
            Assert.areEqual(1, first.nodes.size(), '引数で一ページ1件に制御');
            Assert.areEqual(2, first.memberTotalCount, '直属部下のカーソル件数を提供');
            Assert.areEqual(first.memberTotalCount, second.memberTotalCount, '継続時も同じ一覧の件数を提供');
            Assert.areEqual(1, second.nodes.size(), '次のページに残りを表示');
            Assert.areNotEqual(first.nodes[0].recordId, second.nodes[0].recordId, '二ページの所属ユーザーに重複なし');
            Assert.isTrue(active.nodes.isEmpty(), '無効メンバーを除外');
            Assert.isTrue(first.memberColumns.contains('isActive'), '有効状態の列を維持');
            Assert.areEqual(manager.Id, first.nodes[0].managerId, '上司プロフィールへのリンクを維持');
            Assert.isFalse(second.hasMore, '最終ページで継続を終了');
        }
    }

    /**
     * 構造の境界から続きだけを取得し、前ページの親へ接続
     */
    @IsTest
    static void testGetPage6() {
        System.runAs(testUser) {
            List<User> team = teamData.createTeam(1, null);
            OrgExplorerPageRequest request = managerRequest('MANAGER_STRUCTURE', null);
            OrgExplorerCursorCodec.Cursor cursor = new OrgExplorerService().createPageCursor(request);
            cursor.lastId = team[0].Id;
            request.cursor = new OrgExplorerCursorCodec().encode(cursor);
            Test.startTest();
            OrgExplorerPageResponse next = OrgExplorerController.getPage(request);
            Test.stopTest();
            Map<Id, OrgExplorerPageResponse.Node> nodes = indexNodes(next.nodes);
            Assert.isFalse(nodes.containsKey(team[0].Id), '取得済みの上司を再取得しない');
            Assert.isTrue(nodes.containsKey(team[1].Id), '次の上司を欠落させない');
            Assert.areEqual('USER:' + team[0].Id, nodes.get(team[1].Id).parentKey, '別ページの可視な親との接続を保持');
        }
    }

    /**
     * 有効ユーザーだけの人数・候補と無効な親の接続境界を確認
     */
    @IsTest
    static void testGetPage7() {
        System.runAs(testUser) {
            List<User> team = teamData.createActiveReports();
            Id beforeManager = previousManager(team[1].Id);
            Id beforeRoot = previousManager(team[0].Id);
            OrgExplorerPageRequest allRequest = structureFrom(beforeManager, 'ALL');
            OrgExplorerPageRequest activeRequest = structureFrom(beforeManager, 'ACTIVE');
            Test.startTest();
            OrgExplorerPageResponse allUsers = OrgExplorerController.getPage(allRequest);
            List<AggregateResult> activeGroups = selector.selectManagerGroups(activeRequest, beforeRoot);
            OrgExplorerPageResponse activeUsers = OrgExplorerController.getPage(activeRequest);
            Test.stopTest();
            Map<Id, OrgExplorerPageResponse.Node> nodes = indexNodes(activeUsers.nodes);
            Assert.areEqual(2, allUsers.memberCounts.get(team[1].Id), '全ユーザーでは無効の部下も集計');
            Assert.areEqual(1, activeUsers.memberCounts.get(team[1].Id), '有効な直属部下だけを集計');
            Assert.isFalse(nodes.containsKey(team[0].Id), '無効な上司を構造へ表示しない');
            Set<Id> groupedManagerIds = new OrgExplorerService().getManagerGroupIds(activeGroups, 1000);
            Assert.isFalse(groupedManagerIds.contains(team[0].Id), '有効な部下がいても無効な上司で集計枠を消費しない');
            Assert.isTrue(nodes.containsKey(team[1].Id), '有効な上司の集計は維持する');
            Assert.areEqual('', nodes.get(team[1].Id).parentKey, '無効な親を飛び越えて接続しない');
        }
    }

    /**
     * 有効ユーザーだけの人数・候補と無効な親の接続境界を確認
     */
    @IsTest
    static void testSearchManagers2() {
        System.runAs(testUser) {
            List<User> team = teamData.createActiveReports();
            List<User> records = [
                SELECT
                     Name
                FROM
                    User
                WHERE
                    Id =: team[1].Id
            ];
            OrgExplorerSearchRequest search = new OrgExplorerSearchRequest();
            search.requestId = 'active-search';
            search.term = '  ' + records[0].Name + '  ';
            search.activityFilter = 'ACTIVE';
            Test.startTest();
            OrgExplorerPageResponse candidates = OrgExplorerController.searchManagers(search);
            Test.stopTest();
            Assert.areEqual(team[1].Id, candidates.nodes[0].recordId, '空白を除いた名前で有効な上司を検索');
        }
    }

    /**
     * 構造取得と直接所属一覧を独立して提供
     */
    @IsTest
    static void testGetPage8() {
        System.runAs(testUser) {
            UserRole root = new UserRole(Name = '探索試験ルート');
            insert root;
            UserRole child = new UserRole(Name = '探索試験の子', ParentRoleId = root.Id);
            insert child;
            OrgExplorerPageRequest page = structureRequest(root.Id, root.Id);
            Test.startTest();
            OrgExplorerPageResponse structure = OrgExplorerController.getPage(page);
            page.cursor = '';
            page.scope = 'ROLE_MEMBERS';
            OrgExplorerPageResponse members = OrgExplorerController.getPage(page);
            Test.stopTest();
            Map<Id, OrgExplorerPageResponse.Node> nodes = indexNodes(structure.nodes);
            Assert.areEqual('ROLE', nodes.get(root.Id).kind, 'ルートを実ロールとして返却');
            Assert.areEqual('ROLE', nodes.get(child.Id).kind, '子を実ロールとして返却');
            Assert.areEqual('ROLE:' + root.Id, nodes.get(child.Id).parentKey, '可視な親へ接続');
            Assert.areEqual(0, members.nodes.size(), '所属のないロールは空一覧');
        }
    }

    /**
     * 起点なしで独立したルートと子ロールをまとめて取得
     */
    @IsTest
    static void testGetPage9() {
        System.runAs(testUser) {
            UserRole first = new UserRole(Name = '全体試験会社');
            UserRole second = new UserRole(Name = '全体試験別会社');
            insert new List<UserRole>{ first, second };
            UserRole child = new UserRole(Name = '全体試験部門', ParentRoleId = first.Id);
            insert child;
            OrgExplorerPageRequest request = structureRequest(null, first.Id);
            Test.startTest();
            Integer beforeQueries = Limits.getQueries();
            OrgExplorerPageResponse response = OrgExplorerController.getPage(request);
            Integer queryCost = Limits.getQueries() - beforeQueries;
            Test.stopTest();
            Assert.isTrue(queryCost <= 3, '構造・ページ外の親・直属人数をそれぞれ一括照会');
            Map<Id, OrgExplorerPageResponse.Node> nodes = indexNodes(response.nodes);
            Assert.isTrue(nodes.containsKey(first.Id), '一つ目のルートを含む');
            Assert.isTrue(nodes.containsKey(second.Id), '別のルートも含む');
            Assert.areEqual('ROLE:' + first.Id, nodes.get(child.Id).parentKey, '子の階層関係を保つ');
        }

    }

    /**
     * ID 別の階層ノード索引
     * @param records 入力レコード一覧
     * @return ID 別の階層ノード索引
     */
    private static Map<Id, OrgExplorerPageResponse.Node> indexNodes(List<OrgExplorerPageResponse.Node> records) {
        Map<Id, OrgExplorerPageResponse.Node> nodes = new Map<Id, OrgExplorerPageResponse.Node>();
        for (OrgExplorerPageResponse.Node node : records) {
            nodes.put(node.recordId, node);
        }
        return nodes;
    }

    /**
     * 組織図の次ページの取得
     * @param request 操作要求と対象条件
     * @param previous 直前のページの結果
     * @return 組織図の次ページ
     */
    private static OrgExplorerPageResponse readNextPage(
        OrgExplorerPageRequest request,
        OrgExplorerPageResponse previous
    ) {
        request.paginationCursor = (Database.PaginationCursor) JSON.deserialize(
            JSON.serialize(previous.paginationCursor),
            Database.PaginationCursor.class
        );
        request.startIndex = previous.nextIndex;
        return OrgExplorerController.getPage(request);
    }

    /**
     * メンバー一覧のページ境界の確認
     * @param pages 検証するページ一覧
     * @param expected 期待するメンバー一覧
     */
    private static void assertMemberPages(List<OrgExplorerPageResponse> pages, List<User> expected) {
        Set<Id> actual = new Set<Id>();
        List<Id> actualOrder = new List<Id>();
        for (OrgExplorerPageResponse page : pages) {
            Assert.isFalse(page.memberColumns.contains('roleName'), 'ロール側の一覧にはロール列を追加しない');
            Assert.areEqual(expected.size(), page.memberTotalCount, '一覧カーソルの総件数を全ページで提供');
            for (OrgExplorerPageResponse.Node node : page.nodes) {
                Assert.isFalse(actual.contains(node.recordId), 'ページ境界の重複なし');
                actual.add(node.recordId);
                actualOrder.add(node.recordId);
            }
        }
        Assert.areEqual(new Map<Id, User>(expected).keySet(), actual, '作成した全員を欠落なく取得');
        List<Id> expectedOrder = new List<Id>();
        for (User record : expected) {
            expectedOrder.add(record.Id);
        }
        Assert.areEqual(expectedOrder, actualOrder, '同名境界を含め氏名とIDの順序を維持');
        Assert.areEqual(
            pages[0].nodes[1].label,
            pages[1].nodes[0].label,
            '同名ユーザーがページ境界をまたぐケースを検証'
        );
        Assert.areEqual(
            new List<String>{ 'label', 'email', 'department', 'title', 'managerName', 'employeeNumber', 'profileName', 'isActive' },
            pages[0].memberColumns,
            '参照可能な列を定義順で提供'
        );
        Assert.areEqual(false, pages[0].nodes[0].isActive, '無効ユーザーの状態を一覧へ提供');
        Assert.areEqual('試験部署', pages[0].nodes[0].department, '部署を一覧へ提供');
        Assert.isTrue(String.isNotBlank(pages[0].nodes[0].managerName), '可視上司の名前を提供');
        Assert.areEqual(testUser.Id, pages[0].nodes[0].managerId, '可視確認済みの上司へリンクできる');
        Assert.isTrue(String.isNotBlank(pages[0].nodes[0].profileName), '可視プロファイルの名前を提供');
        Assert.areEqual(2, pages[0].nodes.size(), '先頭は指定件数だけ返す');
        Assert.areEqual(expected.size() - 2, pages[pages.size() - 1].nodes.size(), '最終ページは残りだけ返す');
        Assert.isFalse(pages[pages.size() - 1].hasMore, '末尾で次ページを公開しない');
    }

    /**
     * テスト用レコードIDの生成
     * @param objectType 対象のオブジェクト型
     * @return テスト用レコードID
     */
    private static Id fakeId(Schema.SObjectType objectType) {
        return Id.valueOf(objectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001');
    }

    /**
     * 上司別メンバー取得要求の準備
     * @param scope 取得対象の範囲
     * @param parentId 親ノードのID
     * @return 上司別メンバー取得要求
     */
    private static OrgExplorerPageRequest managerRequest(String scope, Id parentId) {
        OrgExplorerPageRequest request = new OrgExplorerPageRequest();
        request.requestId = 'manager-page';
        request.mode = 'MANAGER';
        request.scope = scope;
        request.parentId = parentId;
        request.includeInactive = true;
        return request;
    }

    /**
     * 対象の上司の直前にあるページ境界
     * @param managerId 上司ユーザーのID
     * @return 対象の上司の直前にあるページ境界
     */
    private static Id previousManager(Id managerId) {
        List<User> previous = [
            SELECT
                 ManagerId
            FROM
                User
            WHERE
                ManagerId <: managerId
            ORDER BY ManagerId DESC
            LIMIT 1
        ];
        return previous.isEmpty() ? null : previous[0].ManagerId;
    }

    /**
     * 取得結果から組織構造を復元
     * @param afterId 前ページ末尾のID
     * @param activityFilter ユーザーの有効状態の絞り込み条件
     * @return 取得結果から組織構造を復元
     */
    private static OrgExplorerPageRequest structureFrom(Id afterId, String activityFilter) {
        OrgExplorerPageRequest request = managerRequest('MANAGER_STRUCTURE', null);
        request.includeInactive = activityFilter == 'ALL';
        if (afterId != null) {
            OrgExplorerCursorCodec.Cursor cursor = new OrgExplorerService().createPageCursor(request);
            cursor.lastId = afterId;
            request.cursor = new OrgExplorerCursorCodec().encode(cursor);
        }
        return request;
    }

    /**
     * 組織構造の取得要求
     * @param rootId 組織図の起点ID
     * @param firstRoleId 起点となるロールID
     * @return 組織構造の取得要求
     */
    private static OrgExplorerPageRequest structureRequest(Id rootId, Id firstRoleId) {
        OrgExplorerPageRequest request = new OrgExplorerPageRequest();
        request.requestId = 'structure-test';
        request.mode = 'ROLE';
        request.scope = 'ROLE_STRUCTURE';
        request.parentId = rootId;
        request.includeInactive = true;
        // 既存ロールの総数によらず、作成したロールから始まるページを検証する。
        for (UserRole previous : [
            SELECT
                 Id
            FROM
                UserRole
            WHERE
                Id <: firstRoleId
            ORDER BY Id DESC
            LIMIT 1
        ]) {
            OrgExplorerCursorCodec.Cursor cursor = new OrgExplorerService().createPageCursor(request);
            cursor.lastId = previous.Id;
            request.cursor = new OrgExplorerCursorCodec().encode(cursor);
        }
        return request;
    }

    /**
     * 構造取得へのメンバーカーソル転用の拒否
     */
    @IsTest
    static void testGetPage10() {
        System.runAs(testUser) {
            OrgExplorerPageRequest request = managerRequest('MANAGER_STRUCTURE', null);
            request.startIndex = 5;
            Test.startTest();
            Assert.areEqual('ページの有効期限または条件が変わりました。再読込してください。', getFailureMessage('PAGE', request), '固定の公開例外で要求を拒否');
            Integer queries = Limits.getQueries();
            Test.stopTest();
            Assert.areEqual(0, queries, '不正な位置から構造を照会しない');
        }
    }

    /**
     * 負の取得位置での部下の照会拒否
     */
    @IsTest
    static void testGetPage11() {
        System.runAs(testUser) {
            OrgExplorerPageRequest request = managerRequest('MANAGER_MEMBERS', testUser.Id);
            request.startIndex = -1;
            Test.startTest();
            Assert.areEqual('ページの有効期限または条件が変わりました。再読込してください。', getFailureMessage('PAGE', request), '固定の公開例外で要求を拒否');
            Test.stopTest();
        }
    }

    /**
     * 操作失敗時の公開エラーメッセージ
     * @param action 実行する操作
     * @param request 操作要求と対象条件
     * @return 操作失敗時の公開エラーメッセージ
     */
    private static String getFailureMessage(String action, Object request) {
        try {
            switch on action {
                when 'CAPABILITIES' {
                    OrgExplorerController.getCapabilities((String) request);
                }
                when 'ROLES' {
                    OrgExplorerController.searchRoles((OrgExplorerSearchRequest) request);
                }
                when 'MANAGERS' {
                    OrgExplorerController.searchManagers((OrgExplorerSearchRequest) request);
                }
                when else {
                    OrgExplorerController.getPage((OrgExplorerPageRequest) request);
                }
            }
            Assert.fail('不正な要求は公開例外で拒否する');
        } catch (AuraHandledException error) {
            return error.getMessage();
        }
        return null;
    }

    /**
     * 組織図で使用する上司と配下ユーザーのテストデータ
     */
    private class TeamData {

        /**
         * 階層テスト用の未保存ユーザー
         * @param lastName テストユーザーの姓
         * @return 階層テスト用の未保存ユーザー
         */
        private User createUser(String lastName) {
            return new User(
                ProfileId = UserInfo.getProfileId(),
                Alias = 'testuser',
                LastName = lastName,
                Email = 'test-user@example.com',
                Username = 'test-user.' + EncodingUtil.convertToHex(Crypto.generateAesKey(128)) + '@example.com',
                TimeZoneSidKey = 'Asia/Tokyo',
                LocaleSidKey = 'ja_JP',
                EmailEncodingKey = 'UTF-8',
                LanguageLocaleKey = 'ja'
            );
        }

        /**
         * 指定ロールのテスト用チームの作成
         * @param memberCount 準備するメンバー数
         * @param role 対象のロール
         * @return 指定ロールのテスト用チーム
         */
        private List<User> createTeam(Integer memberCount, UserRole role) {
            User root = createUser('上司検証A');
            root.IsActive = false;
            root.ManagerId = null;
            root.UserRoleId = null;
            insert root;
            User manager = createUser('上司検証B');
            manager.IsActive = false;
            manager.ManagerId = root.Id;
            manager.Title = '試験課長';
            manager.Department = '試験営業部';
            manager.UserRoleId = role?.Id;
            insert manager;
            List<User> members = new List<User>();
            for (Integer index = 0; index < memberCount; index++) {
                User member = createUser('直属検証' + index);
                member.IsActive = false;
                member.ManagerId = manager.Id;
                members.add(member);
            }
            insert members;
            List<User> team = new List<User>{ root, manager };
            team.addAll(members);
            return team;
        }

        /**
         * 無効なユーザーのテストデータ
         * @param count 準備するレコードの件数
         * @param managerId 上司ユーザーのID
         * @return 無効なユーザーのテストデータ
         */
        private List<User> createInactiveUsers(Integer count, Id managerId) {
            List<User> users = new List<User>();
            for (Integer index = 0; index < count; index++) {
                User record = createUser('探索試験' + index);
                record.IsActive = false;
                record.ManagerId = managerId;
                users.add(record);
            }
            return users;
        }

        /**
         * 無効な上司の配下のユーザーを有効化
         * @return 無効な上司の配下のユーザーを有効化
         */
        private List<User> createActiveReports() {
            List<User> team = createTeam(2, null);
            team[1].IsActive = true;
            team[2].IsActive = true;
            update new List<User>{ team[1], team[2] };
            return team;
        }
    }
}