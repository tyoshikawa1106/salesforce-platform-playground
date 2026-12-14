/**
 * 組織エクスプローラー画面
 */
@IsTest
private with sharing class OrgExplorerMemberServiceTest {

    private static OrgExplorerMemberService service = new OrgExplorerMemberService();
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 未登録項目と参照権限不足の表示の区別
     */
    @IsTest
    static void testCreateUserNode() {
        System.runAs(testAdminUser) {
            OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();
            User record = new User(Id = testAdminUser.Id, IsActive = true, Title = '非公開役職', Department = '非公開部署');
            access.titleEnabled = false;
            access.departmentEnabled = false;
            access.emailEnabled = false;
            Test.startTest();
            OrgExplorerPageResponse.Node node = service.createUserNode(record, access);
            List<String> fields = access.getUserFields('MANAGER_MEMBERS');
            access.titleEnabled = true;
            OrgExplorerPageResponse.Node empty = service.createUserNode(new User(Id = testAdminUser.Id), access);
            Test.stopTest();
            Assert.areEqual('UNAVAILABLE', node.titleState);
            Assert.areEqual('', node.title);
            Assert.areEqual('UNAVAILABLE', node.departmentState);
            Assert.isFalse(fields.contains('Email'));
            Assert.areEqual('EMPTY', empty.titleState);
        }
    }

    /**
     * 所属一覧の項目権限を列と返却値の両方へ適用
     */
    @IsTest
    static void testCreateMemberPage1() {
        System.runAs(testAdminUser) {
            OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();
            access.emailEnabled = false;
            access.employeeNumberEnabled = false;
            access.departmentEnabled = false;
            access.titleEnabled = false;
            access.managerEnabled = false;
            access.profileEnabled = false;
            access.membershipEnabled = false;
            User record = new User(
                Id = testAdminUser.Id,
                Email = 'member@example.com',
                EmployeeNumber = 'DEMO-000001',
                Department = '非公開部署',
                Title = '非公開役職'
            );
            Test.startTest();
            OrgExplorerPageResponse response = service.createMemberPage(
                new OrgExplorerMemberService.MemberPageData(
                    new List<User>{ record },
                    new List<User>(),
                    new List<Profile>()
                ),
                memberRequest(),
                access
            );
            List<String> fields = access.getUserFields('MANAGER_MEMBERS');
            Test.stopTest();
            Assert.areEqual(new List<String>{ 'label', 'isActive' }, response.memberColumns);
            Assert.areEqual(new Set<String>{ 'label', 'isActive' }, response.memberColumnLabels.keySet());
            Assert.areEqual(User.Name.getDescribe().getLabel(), response.memberColumnLabels.get('label'));
            OrgExplorerPageResponse.Node node = response.nodes[0];
            Assert.areEqual('', node.email);
            Assert.areEqual('', node.employeeNumber);
            Assert.areEqual('', node.managerName);
            Assert.isNull(node.managerId);
            Assert.areEqual('', node.profileName);
            Assert.isFalse(fields.contains('Email'));
            Assert.isFalse(fields.contains('EmployeeNumber'));
            Assert.isFalse(fields.contains('ProfileId'));
        }
    }

    /**
     * ゼロ件でも項目定義のラベルを追加照会なしで提供
     */
    @IsTest
    static void testCreateMemberPage2() {
        System.runAs(testAdminUser) {
            OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();
            access.usersEnabled = true;
            access.emailEnabled = true;
            access.employeeNumberEnabled = true;
            access.departmentEnabled = true;
            access.titleEnabled = true;
            access.managerEnabled = true;
            access.profileEnabled = true;
            access.membershipEnabled = true;
            access.rolesEnabled = true;
            Test.startTest();
            Integer queriesBefore = Limits.getQueries();
            OrgExplorerPageResponse response = service.createMemberPage(
                new OrgExplorerMemberService.MemberPageData(new List<User>(), new List<User>(), new List<Profile>()),
                memberRequest(),
                access
            );
            Integer addedQueries = Limits.getQueries() - queriesBefore;
            Test.stopTest();
            Assert.areEqual(0, addedQueries);
            Assert.areEqual(
                new Map<String, String>{
                    'label' => User.Name.getDescribe().getLabel(),
                    'email' => User.Email.getDescribe().getLabel(),
                    'department' => User.Department.getDescribe().getLabel(),
                    'title' => User.Title.getDescribe().getLabel(),
                    'employeeNumber' => User.EmployeeNumber.getDescribe().getLabel(),
                    'isActive' => User.IsActive.getDescribe().getLabel()
                },
                response.memberColumnLabels
            );
            Assert.isTrue(response.nodes.isEmpty());
        }
    }

    /**
     * マネージャーのリンクにも関連先の可視性を適用
     */
    @IsTest
    static void testCreateMemberPage3() {
        System.runAs(testAdminUser) {
            List<User> managers = [
                SELECT
                     Id
                    ,Name
                FROM
                    User
                WHERE
                    Id =: testAdminUser.Id
            ];
            Assert.areEqual(1, managers.size());
            User manager = managers[0];
            User member = new User(Id = testAdminUser.Id, ManagerId = manager.Id);
            OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();
            access.emailEnabled = true;
            access.profileEnabled = true;
            access.managerEnabled = true;
            access.titleEnabled = true;
            String memberBefore = JSON.serialize(member);
            Test.startTest();
            OrgExplorerPageResponse response = service.createMemberPage(
                new OrgExplorerMemberService.MemberPageData(
                    new List<User>{ member },
                    new List<User>{ manager },
                    new List<Profile>()
                ),
                memberRequest(),
                access
            );
            OrgExplorerPageResponse original = response;
            Id visibleId = response.nodes[0].managerId;
            String visibleName = response.nodes[0].managerName;
            response = service.createMemberPage(
                new OrgExplorerMemberService.MemberPageData(
                    new List<User>{ member },
                    new List<User>(),
                    new List<Profile>()
                ),
                memberRequest(),
                access
            );
            Test.stopTest();
            Assert.areEqual(memberBefore, JSON.serialize(member));
            Assert.areEqual(manager.Name, original.nodes[0].managerName);
            Assert.areEqual(manager.Id, visibleId);
            Assert.areEqual(manager.Name, visibleName);
            Assert.isNull(response.nodes[0].managerId);
            Assert.areEqual('', response.nodes[0].managerName);
            Assert.areEqual('', response.nodes[0].email);
            Assert.areEqual('', response.nodes[0].profileName);
        }
    }

    /**
     * 一覧変換の上限を少量の未保存レコードで検証
     */
    @IsTest
    static void testCreateMemberPage4() {
        System.runAs(testAdminUser) {
            OrgExplorerMemberService.MemberPageData wrapper = new OrgExplorerMemberService.MemberPageData(
                new List<User>{ new User(Id = testAdminUser.Id, LastName = '先頭'), new User(LastName = '先読み') },
                new List<User>(),
                new List<Profile>()
            );
            OrgExplorerPageRequest request = memberRequest();
            request.mode = 'ROLE';
            request.scope = 'ROLE_MEMBERS';
            request.parentId = (Id) (UserRole.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001');
            request.pageSize = 1;
            Test.startTest();
            OrgExplorerPageResponse response = service.createMemberPage(wrapper, request, new OrgExplorerAccessPolicy());
            Test.stopTest();
            Assert.areEqual(1, response.nodes.size());
            Assert.areEqual(testAdminUser.Id, response.nodes[0].recordId);
        }
    }

    /**
     * 参照できない上司のIDを収集対象から除外
     */
    @IsTest
    static void testGetManagerIds1() {
        System.runAs(testAdminUser) {
            List<User> records = [
                SELECT
                     Id
                FROM
                    User
                WHERE
                    Id =: testAdminUser.Id
            ];
            OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();
            access.managerEnabled = false;
            access.membershipEnabled = false;
            access.profileEnabled = false;
            Test.startTest();
            Set<Id> managers = service.getManagerIds(records, access);
            Test.stopTest();
            Assert.isTrue(managers.isEmpty());
        }
    }

    /**
     * 参照できないロールのIDを収集対象から除外
     */
    @IsTest
    static void testGetRoleIds1() {
        System.runAs(testAdminUser) {
            List<User> records = [
                SELECT
                     Id
                FROM
                    User
                WHERE
                    Id =: testAdminUser.Id
            ];
            OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();
            access.managerEnabled = false;
            access.membershipEnabled = false;
            access.profileEnabled = false;
            Test.startTest();
            Set<Id> roles = service.getRoleIds(records, access, 'MANAGER_MEMBERS');
            Test.stopTest();
            Assert.isTrue(roles.isEmpty());
        }
    }

    /**
     * 参照できないプロファイルのIDを収集対象から除外
     */
    @IsTest
    static void testGetProfileIds1() {
        System.runAs(testAdminUser) {
            List<User> records = [
                SELECT
                     Id
                FROM
                    User
                WHERE
                    Id =: testAdminUser.Id
            ];
            OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();
            access.managerEnabled = false;
            access.membershipEnabled = false;
            access.profileEnabled = false;
            Test.startTest();
            Set<Id> profiles = service.getProfileIds(records, access);
            Test.stopTest();
            Assert.isTrue(profiles.isEmpty());
        }
    }

    /**
     * カーソルからメンバーを取得できない場合は空のID集合を返す
     */
    @IsTest
    static void testGetMemberIds1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Set<Id> members = service.getMemberIds(null);
            Test.stopTest();
            Assert.isTrue(members.isEmpty());
        }
    }

    /**
     * 取得結果がない場合は並べ替え後のメンバー一覧を空にする
     */
    @IsTest
    static void testOrderMemberRecords1() {
        System.runAs(testAdminUser) {
            List<User> records = [
                SELECT
                     Id
                FROM
                    User
                WHERE
                    Id =: testAdminUser.Id
            ];
            Test.startTest();
            List<User> ordered = service.orderMemberRecords(null, records);
            Test.stopTest();
            Assert.isTrue(ordered.isEmpty());
        }
    }

    /**
     * 可視な上司メンバーのロール名だけを公開
     */
    @IsTest
    static void testCreateMemberPage5() {
        System.runAs(testAdminUser) {
            Id targetId = Id.valueOf(UserRole.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001');
            User member = new User(Id = testAdminUser.Id, UserRoleId = targetId);
            OrgExplorerMemberService.MemberPageData data = new OrgExplorerMemberService.MemberPageData(
                new List<User>{ member }, new List<User>(), new List<Profile>()
            );
            data.roles.put(targetId, new UserRole(Id = targetId, Name = '営業担当'));
            OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();
            access.membershipEnabled = true;
            access.rolesEnabled = true;
            OrgExplorerPageRequest request = memberRequest();
            Test.startTest();
            OrgExplorerPageResponse visible = service.createMemberPage(data, request, access);
            data.roles.clear();
            OrgExplorerPageResponse hidden = service.createMemberPage(data, request, access);
            member.UserRoleId = null;
            OrgExplorerPageResponse unassigned = service.createMemberPage(data, request, access);
            data.roles.put(targetId, new UserRole(Id = targetId, Name = '非公開ロール'));
            member.UserRoleId = targetId;
            access.membershipEnabled = false;
            OrgExplorerPageResponse denied = service.createMemberPage(data, request, access);
            access.membershipEnabled = true;
            request.mode = 'ROLE';
            request.scope = 'ROLE_MEMBERS';
            OrgExplorerPageResponse roleMembers = service.createMemberPage(data, request, access);
            Test.stopTest();
            Assert.areEqual('営業担当', visible.nodes[0].roleName);
            Assert.areEqual('', hidden.nodes[0].roleName);
            Assert.areEqual('', unassigned.nodes[0].roleName);
            Assert.areEqual('', denied.nodes[0].roleName);
            Assert.isFalse(denied.memberColumns.contains('roleName'));
            Assert.areEqual('', roleMembers.nodes[0].roleName);
            Assert.isFalse(roleMembers.memberColumns.contains('roleName'));
        }
    }

    /**
     * 両モードの従業員番号の文字列表示と未登録時の空欄
     */
    @IsTest
    static void testCreateMemberPage6() {
        System.runAs(testAdminUser) {
            OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();
            access.employeeNumberEnabled = true;
            OrgExplorerMemberService.MemberPageData data = new OrgExplorerMemberService.MemberPageData(
                new List<User>{ new User(EmployeeNumber = '000007'), new User() },
                new List<User>(),
                new List<Profile>()
            );
            Test.startTest();
            for (String mode : new List<String>{ 'ROLE', 'MANAGER' }) {
                OrgExplorerPageRequest request = memberRequest();
                request.mode = mode;
                request.scope = mode + '_MEMBERS';
                OrgExplorerPageResponse page = service.createMemberPage(data, request, access);
                Assert.areEqual('000007', page.nodes[0].employeeNumber);
                Assert.areEqual('', page.nodes[1].employeeNumber);
                Assert.isTrue(page.memberColumns.contains('employeeNumber'));
            }
            Test.stopTest();
        }
    }

    /**
     * カーソルの取得結果からメンバーIDを抽出
     */
    @IsTest
    static void testGetMemberIds2() {
        System.runAs(testAdminUser) {
            Database.PaginationCursor cursor = createMemberCursor();
            Database.CursorFetchResult fetched = cursor.fetchPage(0, 1);
            Test.startTest();
            Set<Id> ids = service.getMemberIds(fetched);
            Test.stopTest();
            Assert.areEqual(new Set<Id>{ testAdminUser.Id }, ids);
        }
    }

    /**
     * カーソルの順序に合わせてメンバーを並べ、未取得のユーザーを除外
     */
    @IsTest
    static void testOrderMemberRecords2() {
        System.runAs(testAdminUser) {
            List<User> records = getCurrentMemberRecords();
            Database.PaginationCursor cursor = createMemberCursor();
            Database.CursorFetchResult fetched = cursor.fetchPage(0, 1);
            Test.startTest();
            List<User> ordered = service.orderMemberRecords(fetched, records);
            List<User> missing = service.orderMemberRecords(fetched, new List<User>());
            Test.stopTest();
            Assert.areEqual(testAdminUser.Id, ordered[0].Id);
            Assert.isTrue(missing.isEmpty());
        }
    }

    /**
     * メンバーの総件数とプロファイル名をページに反映
     */
    @IsTest
    static void testCreateMemberPage7() {
        System.runAs(testAdminUser) {
            List<User> records = getCurrentMemberRecords();
            User member = records[0];
            member.ManagerId = testAdminUser.Id;
            member.UserRoleId = (Id) (UserRole.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001');
            List<Profile> profiles = [
                SELECT
                     Id
                    ,Name
                FROM
                    Profile
                WHERE
                    Id =: member.ProfileId
            ];
            OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();
            Database.PaginationCursor cursor = createMemberCursor();
            Database.CursorFetchResult fetched = cursor.fetchPage(0, 1);
            OrgExplorerMemberService.MemberPageData data = new OrgExplorerMemberService.MemberPageData(records, records, profiles);
            data.paginationCursor = cursor;
            data.fetched = fetched;
            Test.startTest();
            OrgExplorerPageResponse page = service.createMemberPage(data, memberRequest(), access);
            Test.stopTest();
            Assert.areEqual(1, page.memberTotalCount);
            Assert.areEqual(profiles[0].Name, page.nodes[0].profileName);
        }
    }

    /**
     * メンバーの上司IDを関連ユーザーとして収集
     */
    @IsTest
    static void testGetManagerIds2() {
        System.runAs(testAdminUser) {
            List<User> records = getCurrentMemberRecords();
            records[0].ManagerId = testAdminUser.Id;
            OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();
            Test.startTest();
            Set<Id> managers = service.getManagerIds(records, access);
            Test.stopTest();
            Assert.areEqual(new Set<Id>{ testAdminUser.Id }, managers);
        }
    }

    /**
     * メンバーに設定されたロールIDを抽出
     */
    @IsTest
    static void testGetRoleIds2() {
        System.runAs(testAdminUser) {
            List<User> records = getCurrentMemberRecords();
            User member = records[0];
            member.UserRoleId = (Id) (UserRole.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001');
            OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();
            Test.startTest();
            Set<Id> roles = service.getRoleIds(records, access, 'MANAGER_MEMBERS');
            Test.stopTest();
            Assert.areEqual(new Set<Id>{ member.UserRoleId }, roles);
        }
    }

    /**
     * メンバーに設定されたプロファイルIDを抽出
     */
    @IsTest
    static void testGetProfileIds2() {
        System.runAs(testAdminUser) {
            List<User> records = getCurrentMemberRecords();
            User member = records[0];
            OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();
            Test.startTest();
            Set<Id> profileIds = service.getProfileIds(records, access);
            Test.stopTest();
            Assert.areEqual(new Set<Id>{ member.ProfileId }, profileIds);
        }
    }

    /**
     * 一覧に表示する実行ユーザーの取得
     * @return 一覧に表示する実行ユーザーの取得
     */
    private static List<User> getCurrentMemberRecords() {
        List<User> records = [
            SELECT
                 Id
                ,Name
                ,IsActive
                ,Email
                ,Title
                ,Department
                ,EmployeeNumber
                ,ProfileId
            FROM
                User
            WHERE
                Id =: testAdminUser.Id
        ];
        return records;
    }

    /**
     * メンバー取得要求の準備
     * @return メンバー取得要求
     */
    private static OrgExplorerPageRequest memberRequest() {
        OrgExplorerPageRequest request = new OrgExplorerPageRequest();
        request.requestId = 'member-fields';
        request.mode = 'MANAGER';
        request.scope = 'MANAGER_MEMBERS';
        request.parentId = testAdminUser.Id;
        return request;
    }

    /**
     * 実行ユーザーを1件含むページカーソル
     * @return 実行ユーザーを1件含むページカーソル
     */
    private static Database.PaginationCursor createMemberCursor() {
        Database.PaginationCursor cursor = Database.getPaginationCursorWithBinds(
            'SELECT' +
            ' Id ' +
            'FROM' +
            ' User ' +
            'WHERE' +
            ' Id = :id', new Map<String, Object>{ 'id' => testAdminUser.Id }, AccessLevel.USER_MODE
        );
        return cursor;
    }
}