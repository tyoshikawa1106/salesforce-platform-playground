/**
 * 組織エクスプローラー画面
 */
@IsTest
private with sharing class OrgExplorerSelectorTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());
    private static OrgExplorerSelector selector = new OrgExplorerSelector();

    /**
     * 上司 ID 未指定時のユーザー照会の省略
     */
    @IsTest
    static void testSelectManagers1() {
        System.runAs(testAdminUser) {
            List<String> fields = new OrgExplorerAccessPolicy().getUserFields('MANAGER_STRUCTURE');
            Test.startTest();
            List<User> nullResult = selector.selectManagers(null, fields, 'ALL');
            List<User> emptyResult = selector.selectManagers(new Set<Id>(), fields, 'ALL');
            Integer queryCount = Limits.getQueries();
            Test.stopTest();
            Assert.isTrue(nullResult.isEmpty() && emptyResult.isEmpty());
            Assert.areEqual(0, queryCount);
        }
    }

    /**
     * 起点の可視確認はIDだけを一回で取得
     */
    @IsTest
    static void testSelectManagerParentUser1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<User> records = selector.selectManagerParentUser(testAdminUser.Id);
            Integer queryCount = Limits.getQueries();
            Test.stopTest();
            Assert.areEqual(1, records.size());
            Assert.areEqual(testAdminUser.Id, records[0].Id);
            Assert.areEqual(new Set<String>{ 'Id' }, records[0].getPopulatedFieldsAsMap().keySet());
            Assert.areEqual(1, queryCount);
        }
    }

    /**
     * 親の参照確認はIDだけに限定し、表示用のロール名と分離
     */
    @IsTest
    static void testSelectRoles1() {
        System.runAs(testAdminUser) {
            UserRole role = new UserRole(Name = '参照確認ロール');
            insert role;
            Test.startTest();
            List<UserRole> noIds = selector.selectRoles(null, new List<String>{ 'Id' });
            List<UserRole> empty = selector.selectRoles(new Set<Id>(), new List<String>{ 'Id' });
            Integer skippedQueries = Limits.getQueries();
            List<UserRole> references = selector.selectRoles(new Set<Id>{ role.Id }, new List<String>{ 'Id' });
            List<UserRole> namedRoles = selector.selectRoles(new Set<Id>{ role.Id }, new List<String>{ 'Id', 'Name' });
            Test.stopTest();
            Assert.isTrue(noIds.isEmpty() && empty.isEmpty());
            Assert.areEqual(0, skippedQueries);
            Assert.areEqual(new Set<String>{ 'Id' }, references[0].getPopulatedFieldsAsMap().keySet());
            Assert.areEqual(new Set<String>{ 'Id', 'Name' }, namedRoles[0].getPopulatedFieldsAsMap().keySet());
        }
    }

    /**
     * 親の参照確認はIDだけに限定し、表示用のロール名と分離
     */
    @IsTest
    static void testSelectManagers2() {
        System.runAs(testAdminUser) {
            UserRole role = new UserRole(Name = '参照確認ロール');
            insert role;
            Test.startTest();
            List<User> parents = selector.selectManagers(new Set<Id>{ testAdminUser.Id }, new List<String>{ 'Id' }, 'ALL');
            Test.stopTest();
            Assert.areEqual(new Set<String>{ 'Id' }, parents[0].getPopulatedFieldsAsMap().keySet());
        }
    }

    /**
     * 複数上司の一括集計と所属・親の保持
     */
    @IsTest
    static void testSelectRoles2() {
        System.runAs(testAdminUser) {
            UserRole role = new UserRole(Name = '一括試験ロール');
            insert role;
            User root = createUser('一括試験最上位');
            root.IsActive = false;
            insert root;
            Map<String, List<User>> team = createManagerTeam(root, role);
            List<User> managers = team.get('managers');
            List<User> members = team.get('members');
            Test.startTest();
            OrgExplorerPageRequest request = new OrgExplorerPageRequest();
            request.includeInactive = true;
            List<AggregateResult> groups = selector.selectManagerGroups(request, root.Id);
            Set<Id> ids = new Set<Id>{ root.Id };
            ids.addAll(new Map<Id, User>(managers).keySet());
            List<User> records = selector.selectManagers(
                ids,
                new List<String>{ 'Id', 'ManagerId', 'UserRoleId' },
                'ALL'
            );
            List<UserRole> roles = selector.selectRoles(new Set<Id>{ role.Id }, new List<String>{ 'Id', 'Name' });
            Integer queryCount = Limits.getQueries();
            Test.stopTest();
            Assert.areEqual(3, queryCount);
            Map<Id, User> nodes = new Map<Id, User>(records);
            Map<Id, Integer> counts = new Map<Id, Integer>();
            for (AggregateResult groupRecord : groups) {
                counts.put((Id) groupRecord.get('managerId'), (Integer) groupRecord.get('memberCount'));
            }
            Assert.areEqual(role.Id, roles[0].Id);
            for (User manager : managers) {
                Assert.isTrue(nodes.containsKey(manager.Id));
                Assert.areEqual(root.Id, nodes.get(manager.Id).ManagerId);
                Assert.areEqual(1, counts.get(manager.Id));
                Assert.areEqual(role.Id, nodes.get(manager.Id).UserRoleId);
            }
            for (User member : members) {
                Assert.isFalse(nodes.containsKey(member.Id));
            }
        }
    }

    /**
     * 親ロール・ゼロ件を含む直接所属人数
     */
    @IsTest
    static void testCountRoleMembers1() {
        System.runAs(testAdminUser) {
            UserRole root = new UserRole(Name = '集計会社', DeveloperName = 'CountCompany');
            insert root;
            List<UserRole> roles = new List<UserRole>{
                new UserRole(Name = '集計営業部', DeveloperName = 'CountSales', ParentRoleId = root.Id),
                new UserRole(Name = '集計総務部', DeveloperName = 'CountAdmin', ParentRoleId = root.Id),
                new UserRole(Name = '別会社', DeveloperName = 'CountOther')
            };
            insert roles;
            testAdminUser.UserRoleId = root.Id;
            update testAdminUser;
            List<User> users = new List<User>();
            for (Integer index = 0; index < 3; index++) {
                User record = createUser('人数集計' + index);
                record.IsActive = false;
                record.UserRoleId = roles[index == 2 ? 2 : 0].Id;
                users.add(record);
            }
            insert users;
            OrgExplorerPageRequest request = new OrgExplorerPageRequest();
            request.requestId = 'count-page';
            request.mode = 'ROLE';
            request.scope = 'ROLE_STRUCTURE';
            request.parentId = root.Id;
            Test.startTest();
            Set<Id> roleIds = new Set<Id>{ root.Id, roles[0].Id, roles[1].Id, roles[2].Id };
            List<AggregateResult> active = selector.countRoleMembers(roleIds, request);
            request.includeInactive = true;
            List<AggregateResult> allUsers = selector.countRoleMembers(roleIds, request);
            Integer beforeRows = Limits.getQueryRows();
            Integer beforeQueries = Limits.getQueries();
            List<AggregateResult> grouped = selector.countRoleMembers(new Set<Id>{ root.Id, roles[0].Id }, request);
            Assert.areEqual(1, Limits.getQueries() - beforeQueries);
            Assert.areEqual(grouped.size(), Limits.getQueryRows() - beforeRows);
            Integer emptyQueries = Limits.getQueries();
            Assert.isTrue(selector.countRoleMembers(new Set<Id>(), request).isEmpty());
            Assert.areEqual(emptyQueries, Limits.getQueries());
            Test.stopTest();
            Map<Id, Integer> activeCounts = countMap(active);
            Map<Id, Integer> allCounts = countMap(allUsers);
            Assert.areEqual(1, activeCounts.get(root.Id));
            Assert.isFalse(activeCounts.containsKey(roles[0].Id));
            Assert.areEqual(2, allCounts.get(roles[0].Id));
            Assert.isFalse(allCounts.containsKey(roles[1].Id));
            Assert.areEqual(1, allCounts.get(roles[2].Id));
        }
    }

    /**
     * 親と複数の子ロールを固定回数で取得し、境界から継続
     */
    @IsTest
    static void testSelectRoleStructurePage() {
        System.runAs(testAdminUser) {
            UserRole root = new UserRole(Name = '構造試験会社', DeveloperName = 'StructureCompany');
            insert root;
            List<UserRole> roles = new List<UserRole>{
                new UserRole(Name = '構造試験部門A', ParentRoleId = root.Id),
                new UserRole(Name = '構造試験部門B', ParentRoleId = root.Id)
            };
            insert roles;
            User inactive = createUser('構造人数試験');
            inactive.IsActive = false;
            inactive.UserRoleId = roles[0].Id;
            insert inactive;
            // 実際のテストロールの直前から取得し、組織全体の先頭ページに依存しない。
            List<UserRole> previous = [
                SELECT
                     Id
                FROM
                    UserRole
                WHERE
                    Id <: root.Id
                ORDER BY Id DESC
                LIMIT 1
            ];
            Id boundary = previous.isEmpty() ? null : previous[0].Id;
            Test.startTest();
            Integer beforeQueries = Limits.getQueries();
            List<UserRole> records = selector.selectRoleStructurePage(boundary);
            Set<Id> ids = new Map<Id, UserRole>(records).keySet();
            Integer queryCost = Limits.getQueries() - beforeQueries;
            List<UserRole> next = selector.selectRoleStructurePage(root.Id);
            Test.stopTest();
            Assert.areEqual(1, queryCost);
            Set<Id> children = new Map<Id, UserRole>(roles).keySet();
            Assert.isTrue(ids.containsAll(children));
            Set<Id> nextIds = new Map<Id, UserRole>(next).keySet();
            Assert.isTrue(nextIds.containsAll(children));
            Assert.isFalse(nextIds.contains(root.Id));
            Assert.isTrue(ids.contains(root.Id));
            Assert.isTrue(ids.containsAll(new Map<Id, UserRole>(roles).keySet()));
        }
    }

    /**
     * 親と複数の子ロールを固定回数で取得し、境界から継続
     */
    @IsTest
    static void testCountRoleMembers2() {
        System.runAs(testAdminUser) {
            UserRole root = new UserRole(Name = '構造試験会社', DeveloperName = 'StructureCompany');
            insert root;
            List<UserRole> roles = new List<UserRole>{
                new UserRole(Name = '構造試験部門A', ParentRoleId = root.Id),
                new UserRole(Name = '構造試験部門B', ParentRoleId = root.Id)
            };
            insert roles;
            User inactive = createUser('構造人数試験');
            inactive.IsActive = false;
            inactive.UserRoleId = roles[0].Id;
            insert inactive;
            // 実際のテストロールの直前から取得し、組織全体の先頭ページに依存しない。
            OrgExplorerPageRequest request = new OrgExplorerPageRequest();
            request.includeInactive = true;
            Test.startTest();
            Set<Id> roleIds = new Set<Id>(new Map<Id, UserRole>(roles).keySet());
            roleIds.add(root.Id);
            Integer beforeCount = Limits.getQueries();
            List<AggregateResult> counts = selector.countRoleMembers(roleIds, request);
            Assert.areEqual(1, Limits.getQueries() - beforeCount);
            request.includeInactive = false;
            List<AggregateResult> activeOnly = selector.countRoleMembers(roleIds, request);
            Test.stopTest();
            Assert.areEqual(1, countMap(counts).get(roles[0].Id));
            Assert.isFalse(countMap(activeOnly).containsKey(roles[0].Id));
        }
    }

    /**
     * 一ロール・一メンバーで候補と標準ページングを直接確認
     */
    @IsTest
    static void testSelectUsers() {
        System.runAs(testAdminUser) {
            UserRole role = createCandidateRole();
            User member = createCandidateMember(role);
            Test.startTest();
            Assert.isTrue(selector.selectUsers(null, new List<String>{ 'Id' }).isEmpty());
            Assert.areEqual(member.Id, selector.selectUsers(new Set<Id>{ member.Id }, new List<String>{ 'Id' })[0].Id);
            Test.stopTest();
        }
    }

    /**
     * 一ロール・一メンバーで候補と標準ページングを直接確認
     */
    @IsTest
    static void testSearchRoles() {
        System.runAs(testAdminUser) {
            UserRole role = createCandidateRole();
            Test.startTest();
            Assert.areEqual(role.Id, selector.searchRoles('', 'UnitCandidate')[0].Id);
            Assert.areEqual(role.Id, selector.searchRoles('単体', '')[0].Id);
            Assert.isFalse(selector.searchRoles('', '').isEmpty());
            Test.stopTest();
        }
    }

    /**
     * 一ロール・一メンバーで候補と標準ページングを直接確認
     */
    @IsTest
    static void testSelectMemberRecords() {
        System.runAs(testAdminUser) {
            UserRole role = createCandidateRole();
            User member = createCandidateMember(role);
            OrgExplorerPageRequest request = new OrgExplorerPageRequest();
            request.mode = 'ROLE';
            request.parentId = role.Id;
            request.includeInactive = true;
            Test.startTest();
            Set<Id> ids = new Set<Id>{ member.Id };
            Assert.areEqual(member.Id, selector.selectMemberRecords(request, new List<String>{ 'Id' }, ids)[0].Id);
            Assert.isTrue(selector.selectMemberRecords(request, new List<String>{ 'Id' }, new Set<Id>()).isEmpty());
            Test.stopTest();
        }
    }

    /**
     * 一ロール・一メンバーで候補と標準ページングを直接確認
     */
    @IsTest
    static void testFetchMemberPage() {
        System.runAs(testAdminUser) {
            UserRole role = createCandidateRole();
            createCandidateMember(role);
            OrgExplorerPageRequest request = new OrgExplorerPageRequest();
            request.mode = 'ROLE';
            request.parentId = role.Id;
            request.includeInactive = true;
            Test.startTest();
            Database.PaginationCursor cursor = selector.createMemberCursor(request);
            Database.CursorFetchResult fetched = selector.fetchMemberPage(cursor, 0, 1);
            Assert.isNull(selector.fetchMemberPage(cursor, 0, 0));
            Assert.areEqual(1, fetched.getRecords().size());
            Test.stopTest();
        }
    }

    /**
     * 一ロール・一メンバーで候補と標準ページングを直接確認
     */
    @IsTest
    static void testSelectProfiles() {
        System.runAs(testAdminUser) {
            UserRole role = createCandidateRole();
            User member = createCandidateMember(role);
            Test.startTest();
            Assert.isTrue(selector.selectProfiles(new Set<Id>()).isEmpty());
            Assert.areEqual(member.ProfileId, selector.selectProfiles(new Set<Id>{ member.ProfileId })[0].Id);
            Test.stopTest();
        }
    }

    /**
     * 一ロール・一メンバーで候補と標準ページングを直接確認
     */
    @IsTest
    static void testSelectManagerGroups() {
        System.runAs(testAdminUser) {
            UserRole role = createCandidateRole();
            createCandidateMember(role);
            OrgExplorerPageRequest request = new OrgExplorerPageRequest();
            request.mode = 'ROLE';
            request.parentId = role.Id;
            request.includeInactive = true;
            Test.startTest();
            Assert.isFalse(selector.selectManagerGroups(request, (Id) (User.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000000')).isEmpty());
            request.includeInactive = false;
            selector.selectManagerGroups(request, null);
            Test.stopTest();
        }
    }

    /**
     * 一ロール・一メンバーで候補と標準ページングを直接確認
     */
    @IsTest
    static void testSearchManagerGroups() {
        System.runAs(testAdminUser) {
            UserRole role = createCandidateRole();
            createCandidateMember(role);
            OrgExplorerSearchRequest search = new OrgExplorerSearchRequest();
            search.term = '単体';
            search.activityFilter = 'ALL';
            Test.startTest();
            selector.searchManagerGroups(search);
            search.activityFilter = 'ACTIVE';
            Assert.isTrue(selector.searchManagerGroups(search).isEmpty());
            Test.stopTest();
        }
    }

    /**
     * 一ロール・一メンバーで候補と標準ページングを直接確認
     */
    @IsTest
    static void testSelectManagers3() {
        System.runAs(testAdminUser) {
            UserRole role = createCandidateRole();
            User member = createCandidateMember(role);
            OrgExplorerPageRequest request = new OrgExplorerPageRequest();
            request.mode = 'ROLE';
            request.parentId = role.Id;
            request.includeInactive = true;
            OrgExplorerSearchRequest search = new OrgExplorerSearchRequest();
            search.term = '単体';
            search.activityFilter = 'ALL';
            Test.startTest();
            Set<Id> ids = new Set<Id>{ member.Id };
            request.includeInactive = false;
            selector.selectManagerGroups(request, null);
            selector.searchManagerGroups(search);
            Assert.isTrue(selector.selectManagers(ids, new List<String>{ 'Id' }, 'ACTIVE').isEmpty());
            Test.stopTest();
        }
    }

    /**
     * 上司IDが未指定なら照会を省略
     */
    @IsTest
    static void testSelectManagerParentUser2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<User> records = selector.selectManagerParentUser(null);
            Integer queries = Limits.getQueries();
            Test.stopTest();
            Assert.isTrue(records.isEmpty());
            Assert.areEqual(0, queries);
        }
    }

    /**
     * 集計結果からメンバー件数を取得
     * @param groups グループ別の入力データ
     * @return 集計結果からメンバー件数を取得
     */
    private static Map<Id, Integer> countMap(List<AggregateResult> groups) {
        Map<Id, Integer> result = new Map<Id, Integer>();
        for (AggregateResult groupRecord : groups) {
            result.put((Id) groupRecord.get('targetId'), (Integer) groupRecord.get('memberCount'));
        }
        return result;
    }

    /**
     * 一括照会用の上司・部下の作成
     * @param root テストする組織図の起点
     * @param role 対象のロール
     * @return 一括照会用の上司・部下
     */
    private static Map<String, List<User>> createManagerTeam(User root, UserRole role) {
        List<User> managers = new List<User>();
        for (Integer index = 0; index < 2; index++) {
            User manager = createUser('一括上司' + index);
            manager.IsActive = false;
            manager.ManagerId = root.Id;
            manager.UserRoleId = role.Id;
            managers.add(manager);
        }
        insert managers;
        List<User> members = new List<User>();
        for (User manager : managers) {
            User member = createUser('一括部下');
            member.IsActive = false;
            member.ManagerId = manager.Id;
            members.add(member);
        }
        insert members;
        return new Map<String, List<User>>{ 'managers' => managers, 'members' => members };
    }

    /**
     * 階層テスト用の未保存ユーザー
     * @param lastName テストユーザーの姓
     * @return 階層テスト用の未保存ユーザー
     */
    private static User createUser(String lastName) {
        User userRecord = new User();
        userRecord.ProfileId = UserInfo.getProfileId();
        userRecord.Alias = 'testuser';
        userRecord.LastName = lastName;
        userRecord.Email = 'test-user@example.com';
        userRecord.Username = 'test-user.' + EncodingUtil.convertToHex(Crypto.generateAesKey(128)) + '@example.com';
        userRecord.TimeZoneSidKey = 'Asia/Tokyo';
        userRecord.LocaleSidKey = 'ja_JP';
        userRecord.EmailEncodingKey = 'UTF-8';
        userRecord.LanguageLocaleKey = 'ja';
        return userRecord;
    }

    /**
     * 検索対象のロールの登録
     * @return 検索対象のロールの登録
     */
    private static UserRole createCandidateRole() {
        UserRole role = new UserRole();
        role.Name = '単体候補';
        role.DeveloperName = 'UnitCandidate';
        insert role;
        return role;
    }

    /**
     * ロールと上司を持つ無効なメンバーの登録
     * @param role メンバーに割り当てるロール
     * @return ロールと上司を持つ無効なメンバーの登録
     */
    private static User createCandidateMember(UserRole role) {
        User member = createUser('単体メンバー');
        member.IsActive = false;
        member.UserRoleId = role.Id;
        member.ManagerId = testAdminUser.Id;
        insert member;
        return member;
    }
}