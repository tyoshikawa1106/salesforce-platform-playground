/**
 * 組織エクスプローラー画面
 */
@IsTest
private with sharing class OrgExplorerControllerTest {

    private static TeamData teamData = new TeamData();

    private static OrgExplorerSelector selector = new OrgExplorerSelector();
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * ロール名の制御文字と初期API名を区別して照合
     */
    @IsTest
    static void testSearchRoles1() {
        System.runAs(testAdminUser) {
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
            Assert.areEqual('入力内容を確認してください。', getFailureMessage('ROLES', request));
            Test.stopTest();
            Assert.areEqual(1, literal.nodes.size());
            Assert.areEqual(roles[0].Id, literal.nodes[0].recordId);
            Assert.areEqual(roles[0].Id, initial.nodes[0].recordId);
        }
    }

    /**
     * 未入力候補と一文字前方一致を区別し、不正API名を拒否
     */
    @IsTest
    static void testSearchRoles2() {
        System.runAs(testAdminUser) {
            OrgExplorerSearchRequest request = new OrgExplorerSearchRequest();
            request.requestId = 'role-invalid';
            Test.startTest();
            OrgExplorerPageResponse empty = OrgExplorerController.searchRoles(request);
            request.term = '探';
            OrgExplorerPageResponse shortName = OrgExplorerController.searchRoles(request);
            request.term = '';
            request.developerName = 'Invalid%Name';
            Assert.areEqual('入力内容を確認してください。', getFailureMessage('ROLES', request));
            request.developerName = 'MissingRoleForExplorerTest';
            OrgExplorerPageResponse missing = OrgExplorerController.searchRoles(request);
            Test.stopTest();
            Assert.isNotNull(empty.nodes);
            Assert.isNotNull(shortName.nodes);
            Assert.areEqual(0, missing.nodes.size());
        }
    }

    /**
     * 空入力と名称検索でのロール候補の範囲
     */
    @IsTest
    static void testSearchRoles3() {
        System.runAs(testAdminUser) {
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
            Assert.isFalse(rootIds.isEmpty());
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
            Assert.areEqual(0, userRoleCount);
            Assert.isFalse(rootIds.contains(child.Id));
            Assert.areEqual(child.Id, matches.nodes[0].recordId);
        }
    }

    /**
     * null・異種ID・壊れた継続値を照会前に拒否
     */
    @IsTest
    static void testGetCapabilities1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.areEqual('入力内容を確認してください。', getFailureMessage('CAPABILITIES', null));
            Assert.areEqual('入力内容を確認してください。', getFailureMessage('CAPABILITIES', ''));
            Assert.areEqual('入力内容を確認してください。', getFailureMessage('CAPABILITIES', 'invalid*key'));
            Test.stopTest();
        }
    }

    /**
     * null・異種ID・壊れた継続値を照会前に拒否
     */
    @IsTest
    static void testGetPage1() {
        System.runAs(testAdminUser) {
            OrgExplorerPageRequest page = new OrgExplorerPageRequest();
            page.requestId = 'bad-page';
            page.mode = 'MANAGER';
            page.scope = 'ROLE_STRUCTURE';
            Test.startTest();
            Assert.areEqual('入力内容を確認してください。', getFailureMessage('PAGE', page));
            page.mode = 'ROLE';
            page.parentId = testAdminUser.Id;
            Assert.areEqual('入力内容を確認してください。', getFailureMessage('PAGE', page));
            page.parentId = null;
            page.cursor = 'invalid-base64';
            Assert.areEqual('ページの有効期限または条件が変わりました。再読込してください。', getFailureMessage('PAGE', page));
            Assert.areEqual('入力内容を確認してください。', getFailureMessage('PAGE', null));
            Integer queries = Limits.getQueries();
            Test.stopTest();
            Assert.areEqual(0, queries);
        }
    }

    /**
     * null・異種ID・壊れた継続値を照会前に拒否
     */
    @IsTest
    static void testSearchRoles4() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.areEqual('入力内容を確認してください。', getFailureMessage('ROLES', null));
            Test.stopTest();
        }
    }

    /**
     * 多数所属ユーザーを欠落・重複なくロール単位にページ取得
     */
    @IsTest
    static void testGetPage2() {
        System.runAs(testAdminUser) {
            UserRole role = new UserRole(Name = '所属一覧試験');
            insert role;
            List<User> members = teamData.createInactiveUsers(3, testAdminUser.Id);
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
            Assert.areEqual(first.nodes[0].recordId, revisited.nodes[0].recordId);
            Assert.areEqual(2, revisited.nodes.size());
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
        System.runAs(testAdminUser) {
            String request = 'caps-no-user';
            Test.startTest();
            OrgExplorerCapabilitiesResponse response = OrgExplorerController.getCapabilities(request);
            Integer queries = Limits.getQueries();
            Test.stopTest();
            Assert.areEqual(new OrgExplorerAccessPolicy().getCardFieldLabels(), response.cardFieldLabels);
            Assert.areEqual(0, queries);
            Assert.isFalse(JSON.serialize(response).contains('currentUserNode'));
        }
    }

    /**
     * 上司が参照不能・未登録の場合の応答
     */
    @IsTest
    static void testGetPage3() {
        System.runAs(testAdminUser) {
            OrgExplorerPageRequest request = managerRequest('MANAGER_MEMBERS', fakeId(User.SObjectType));
            Test.startTest();
            Assert.areEqual('対象を表示できません。検索または再読込をお試しください。', getFailureMessage('PAGE', request));
            Test.stopTest();
        }
    }

    /**
     * 一般メンバーを構造へ含めず直属人数を対応
     */
    @IsTest
    static void testGetPage4() {
        System.runAs(testAdminUser) {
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
            Assert.areEqual(role.Name, members.nodes[0].roleName);
            Assert.isTrue(members.memberColumns.contains('roleName'));
            Map<Id, OrgExplorerPageResponse.Node> nodes = indexNodes(response.nodes);
            Assert.isTrue(indexNodes(rootResponse.nodes).containsKey(team[0].Id));
            Assert.isTrue(nodes.containsKey(team[1].Id));
            Assert.isFalse(nodes.containsKey(team[2].Id));
            Assert.areEqual('USER:' + team[0].Id, nodes.get(team[1].Id).parentKey);
            Assert.areEqual(2, response.memberCounts.get(team[1].Id));
            Assert.areEqual('試験営業部', nodes.get(team[1].Id).department);
            Assert.areEqual('試験課長', nodes.get(team[1].Id).title);
            Assert.areEqual('試験営業ロール', response.cardRoles.get(team[1].Id).get('name'));
            Assert.areEqual('VALUE', response.cardRoles.get(team[1].Id).get('state'));
            Assert.areEqual('EMPTY', rootResponse.cardRoles.get(team[0].Id).get('state'));
        }
    }

    /**
     * 未入力を拒否し、氏名前方一致で下位の上司も取得
     */
    @IsTest
    static void testSearchManagers1() {
        System.runAs(testAdminUser) {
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
            Assert.areEqual(1, targets.size());
            User target = targets[0];
            Test.startTest();
            Assert.areEqual('入力内容を確認してください。', getFailureMessage('MANAGERS', request));
            request.term = target.Name;
            OrgExplorerPageResponse names = OrgExplorerController.searchManagers(request);
            Test.stopTest();
            Assert.areEqual(team[1].Id, names.nodes[0].recordId);
        }
    }

    /**
     * 氏名順ページを上司と表示条件へ固定して継続
     */
    @IsTest
    static void testGetPage5() {
        System.runAs(testAdminUser) {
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
            Assert.areEqual('ページの有効期限または条件が変わりました。再読込してください。', getFailureMessage('PAGE', request));
            request.paginationCursor = null;
            request.startIndex = 0;
            OrgExplorerPageResponse active = OrgExplorerController.getPage(request);
            Test.stopTest();
            Assert.areEqual(1, first.nodes.size());
            Assert.areEqual(2, first.memberTotalCount);
            Assert.areEqual(first.memberTotalCount, second.memberTotalCount);
            Assert.areEqual(1, second.nodes.size());
            Assert.areNotEqual(first.nodes[0].recordId, second.nodes[0].recordId);
            Assert.isTrue(active.nodes.isEmpty());
            Assert.isTrue(first.memberColumns.contains('isActive'));
            Assert.areEqual(manager.Id, first.nodes[0].managerId);
            Assert.isFalse(second.hasMore);
        }
    }

    /**
     * 構造の境界から続きだけを取得し、前ページの親へ接続
     */
    @IsTest
    static void testGetPage6() {
        System.runAs(testAdminUser) {
            List<User> team = teamData.createTeam(1, null);
            OrgExplorerPageRequest request = managerRequest('MANAGER_STRUCTURE', null);
            OrgExplorerCursorCodec.Cursor cursor = new OrgExplorerService().createPageCursor(request);
            cursor.lastId = team[0].Id;
            request.cursor = new OrgExplorerCursorCodec().encode(cursor);
            Test.startTest();
            OrgExplorerPageResponse next = OrgExplorerController.getPage(request);
            Test.stopTest();
            Map<Id, OrgExplorerPageResponse.Node> nodes = indexNodes(next.nodes);
            Assert.isFalse(nodes.containsKey(team[0].Id));
            Assert.isTrue(nodes.containsKey(team[1].Id));
            Assert.areEqual('USER:' + team[0].Id, nodes.get(team[1].Id).parentKey);
        }
    }

    /**
     * 有効ユーザーだけの人数・候補と無効な親の接続境界を確認
     */
    @IsTest
    static void testGetPage7() {
        System.runAs(testAdminUser) {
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
            Assert.areEqual(2, allUsers.memberCounts.get(team[1].Id));
            Assert.areEqual(1, activeUsers.memberCounts.get(team[1].Id));
            Assert.isFalse(nodes.containsKey(team[0].Id));
            Set<Id> groupedManagerIds = new OrgExplorerService().getManagerGroupIds(activeGroups, 1000);
            Assert.isFalse(groupedManagerIds.contains(team[0].Id));
            Assert.isTrue(nodes.containsKey(team[1].Id));
            Assert.areEqual('', nodes.get(team[1].Id).parentKey);
        }
    }

    /**
     * 有効ユーザーだけの人数・候補と無効な親の接続境界を確認
     */
    @IsTest
    static void testSearchManagers2() {
        System.runAs(testAdminUser) {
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
            Assert.areEqual(team[1].Id, candidates.nodes[0].recordId);
        }
    }

    /**
     * 構造取得と直接所属一覧を独立して提供
     */
    @IsTest
    static void testGetPage8() {
        System.runAs(testAdminUser) {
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
            Assert.areEqual('ROLE', nodes.get(root.Id).kind);
            Assert.areEqual('ROLE', nodes.get(child.Id).kind);
            Assert.areEqual('ROLE:' + root.Id, nodes.get(child.Id).parentKey);
            Assert.areEqual(0, members.nodes.size());
        }
    }

    /**
     * 起点なしで独立したルートと子ロールをまとめて取得
     */
    @IsTest
    static void testGetPage9() {
        System.runAs(testAdminUser) {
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
            Assert.isTrue(queryCost <= 3);
            Map<Id, OrgExplorerPageResponse.Node> nodes = indexNodes(response.nodes);
            Assert.isTrue(nodes.containsKey(first.Id));
            Assert.isTrue(nodes.containsKey(second.Id));
            Assert.areEqual('ROLE:' + first.Id, nodes.get(child.Id).parentKey);
        }
    }

    /**
     * 構造取得へのメンバーカーソル転用の拒否
     */
    @IsTest
    static void testGetPage10() {
        System.runAs(testAdminUser) {
            OrgExplorerPageRequest request = managerRequest('MANAGER_STRUCTURE', null);
            request.startIndex = 5;
            Test.startTest();
            Assert.areEqual('ページの有効期限または条件が変わりました。再読込してください。', getFailureMessage('PAGE', request));
            Integer queries = Limits.getQueries();
            Test.stopTest();
            Assert.areEqual(0, queries);
        }
    }

    /**
     * 負の取得位置での部下の照会拒否
     */
    @IsTest
    static void testGetPage11() {
        System.runAs(testAdminUser) {
            OrgExplorerPageRequest request = managerRequest('MANAGER_MEMBERS', testAdminUser.Id);
            request.startIndex = -1;
            Test.startTest();
            Assert.areEqual('ページの有効期限または条件が変わりました。再読込してください。', getFailureMessage('PAGE', request));
            Test.stopTest();
        }
    }

    /**
     * 組織エクスプローラー画面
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
            Assert.isFalse(page.memberColumns.contains('roleName'));
            Assert.areEqual(expected.size(), page.memberTotalCount);
            for (OrgExplorerPageResponse.Node node : page.nodes) {
                Assert.isFalse(actual.contains(node.recordId));
                actual.add(node.recordId);
                actualOrder.add(node.recordId);
            }
        }
        Assert.areEqual(new Map<Id, User>(expected).keySet(), actual);
        List<Id> expectedOrder = new List<Id>();
        for (User record : expected) {
            expectedOrder.add(record.Id);
        }
        Assert.areEqual(expectedOrder, actualOrder);
        Assert.areEqual(pages[0].nodes[1].label, pages[1].nodes[0].label);
        Assert.areEqual(
            new List<String>{ 'label', 'email', 'department', 'title', 'managerName', 'employeeNumber', 'profileName', 'isActive' },
            pages[0].memberColumns
        );
        Assert.areEqual(false, pages[0].nodes[0].isActive);
        Assert.areEqual('試験部署', pages[0].nodes[0].department);
        Assert.isTrue(String.isNotBlank(pages[0].nodes[0].managerName));
        Assert.areEqual(testAdminUser.Id, pages[0].nodes[0].managerId);
        Assert.isTrue(String.isNotBlank(pages[0].nodes[0].profileName));
        Assert.areEqual(2, pages[0].nodes.size());
        Assert.areEqual(expected.size() - 2, pages[pages.size() - 1].nodes.size());
        Assert.isFalse(pages[pages.size() - 1].hasMore);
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
            Assert.fail();
        } catch (AuraHandledException error) {
            return error.getMessage();
        }
        return null;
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
}