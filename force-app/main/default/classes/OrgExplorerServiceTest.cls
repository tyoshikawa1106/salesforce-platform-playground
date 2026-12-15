/**
 * 組織エクスプローラー画面
 */
@IsTest
private with sharing class OrgExplorerServiceTest {

    private static OrgExplorerCursorCodec cursorCodec = new OrgExplorerCursorCodec();
    private static OrgExplorerService service = new OrgExplorerService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 関連項目・ロールの権限不足時のカード表示制限
     */
    @IsTest
    static void testCreateManagerStructure1() {
        System.runAs(testAdminUser) {
            Id targetId = Id.valueOf(
                UserRole.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'
            );
            User manager = new User(
                Id = testAdminUser.Id,
                IsActive = false,
                UserRoleId = targetId,
                Title = '課長',
                Department = '試験部署'
            );
            List<User> records = new List<User>{ manager };
            List<UserRole> roles = new List<UserRole>{ new UserRole(Id = targetId, Name = '試験ロール') };
            OrgExplorerService.ManagerPageData wrapper = new OrgExplorerService.ManagerPageData(
                new List<AggregateResult>(),
                records
            );
            wrapper.roles = roles;
            OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();
            access.titleEnabled = false;
            access.departmentEnabled = false;
            access.membershipEnabled = false;
            Test.startTest();
            OrgExplorerPageResponse hidden = service.createManagerStructure(
                wrapper,
                managerRequest('MANAGER_STRUCTURE', null),
                access
            );
            access.membershipEnabled = true;
            access.rolesEnabled = true;
            wrapper.roles.clear();
            OrgExplorerPageResponse missingRole = service.createManagerStructure(
                wrapper,
                managerRequest('MANAGER_STRUCTURE', null),
                access
            );
            Test.stopTest();
            Assert.areEqual('', hidden.nodes[0].title);
            Assert.areEqual('UNAVAILABLE', hidden.nodes[0].titleState);
            Assert.areEqual('', hidden.nodes[0].department);
            Assert.areEqual('UNAVAILABLE', hidden.nodes[0].departmentState);
            Assert.areEqual('', hidden.cardRoles.get(manager.Id).get('name'));
            Assert.areEqual('UNAVAILABLE', hidden.cardRoles.get(manager.Id).get('state'));
            Assert.areEqual('', missingRole.cardRoles.get(manager.Id).get('name'));
            Assert.areEqual('UNAVAILABLE', missingRole.cardRoles.get(manager.Id).get('state'));
        }
    }

    /**
     * 参照可能な上司の部下数と次ページの有無を返す
     */
    @IsTest
    static void testCreateManagerStructure2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 先読みがある場合は最後に公開した可視上司から継続
            OrgExplorerService.ManagerPageData wrapper = createManagerPage(1);
            OrgExplorerPageRequest request = managerRequest('MANAGER_STRUCTURE', null);

            OrgExplorerPageResponse response = new OrgExplorerService(1, 50)
                .createManagerStructure(wrapper, request, new OrgExplorerAccessPolicy());
            OrgExplorerCursorCodec.Cursor cursor = cursorCodec.decode(response.nextCursor);

            Assert.isTrue(response.hasMore);
            Assert.areEqual(1, response.nodes.size());
            Assert.areEqual(1, response.memberCounts.size());
            Assert.areEqual(1, response.memberCounts.get(wrapper.records[0].Id));
            Assert.areEqual(wrapper.records[0].Id, cursor.lastId);
            Assert.areEqual(testAdminUser.Id, cursor.viewerId);
            Assert.areEqual(request.scope, cursor.scope);

            // 取得上限ちょうどのページでの継続値の省略
            wrapper = createManagerPage(2);

            response = new OrgExplorerService(2, 50)
                .createManagerStructure(
                    wrapper,
                    managerRequest('MANAGER_STRUCTURE', null),
                    new OrgExplorerAccessPolicy()
                );

            Assert.areEqual(2, response.nodes.size());
            Assert.isFalse(response.hasMore);
            Assert.isTrue(String.isBlank(response.nextCursor));
            Test.stopTest();
        }
    }

    /**
     * 参照可能な境界がない未完了集計の ID 非公開
     */
    @IsTest
    static void testCreateManagerStructure3() {
        System.runAs(testAdminUser) {
            OrgExplorerService.ManagerPageData wrapper = createManagerPage(0);
            Test.startTest();
            try {
                new OrgExplorerService(1, 50)
                    .createManagerStructure(
                        wrapper,
                        managerRequest('MANAGER_STRUCTURE', null),
                        new OrgExplorerAccessPolicy()
                    );
                Assert.fail();
            } catch (AuraHandledException error) {
                Assert.areEqual('参照権限が必要です。システム管理者にお問い合わせください。', error.getMessage());
            }
            Test.stopTest();
        }
    }

    /**
     * 未保存のロールを直接変換
     */
    @IsTest
    static void testCreateRoleNode() {
        System.runAs(testAdminUser) {
            UserRole role = new UserRole(Id = (Id) (UserRole.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'), Name = '試験部門');
            Test.startTest();
            OrgExplorerPageResponse.Node node = service.createRoleNode(role);
            Test.stopTest();
            Assert.areEqual('ROLE:' + role.Id, node.key);
            Assert.areEqual(role.Name, node.label);
        }
    }

    /**
     * 未保存の一件から上司候補を変換
     */
    @IsTest
    static void testCreateManagerSearchResults() {
        System.runAs(testAdminUser) {
            Test.startTest();
            OrgExplorerPageResponse result = service.createManagerSearchResults(
                new OrgExplorerService.ManagerPageData(new List<AggregateResult>(), new List<User>{ new User(Id = testAdminUser.Id, LastName = '候補') }),
                new OrgExplorerAccessPolicy()
            );
            Test.stopTest();
            Assert.areEqual(testAdminUser.Id, result.nodes[0].recordId);
            Assert.isFalse(result.hasMore);
        }
    }

    /**
     * 未取得の親ロールIDだけを追加取得の対象とする
     */
    @IsTest
    static void testGetUnloadedRoleParentIds() {
        System.runAs(testAdminUser) {
            List<UserRole> records = syntheticRoles(4);
            Id outsideId = targetId(9);
            records[0].ParentRoleId = outsideId;
            records[1].ParentRoleId = records[0].Id;
            OrgExplorerService limitedService = new OrgExplorerService(3, 50);
            Test.startTest();
            Set<Id> parentIds = limitedService.getUnloadedRoleParentIds(records);
            Test.stopTest();
            Assert.areEqual(new Set<Id>{ outsideId }, parentIds);
        }
    }

    /**
     * ロールの親の参照可否と上限時のページ情報を確認
     */
    @IsTest
    static void testCreateRolePage() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 親ロールの参照可否に応じて親キーを設定し、続きの有無を返す
            List<UserRole> parentRecords = syntheticRoles(4);
            Id outsideId = targetId(9);
            parentRecords[0].ParentRoleId = outsideId;
            parentRecords[1].ParentRoleId = parentRecords[0].Id;
            OrgExplorerPageRequest request = structureRequest(outsideId);
            OrgExplorerService parentLimitedService = new OrgExplorerService(3, 50);
            OrgExplorerPageResponse parentResponse = parentLimitedService.createRolePage(parentRecords, new List<UserRole>(), request);
            OrgExplorerPageResponse visible = parentLimitedService.createRolePage(
                parentRecords,
                new List<UserRole>{ new UserRole(Id = outsideId) },
                request
            );
            Assert.areEqual(3, parentResponse.nodes.size());
            Assert.isTrue(parentResponse.hasMore);
            Assert.areEqual('', parentResponse.nodes[0].parentKey);
            Assert.areEqual('ROLE:' + outsideId, visible.nodes[0].parentKey);
            Assert.areEqual('ROLE:' + parentRecords[0].Id, parentResponse.nodes[1].parentKey);

            // 取得上限ちょうどの構造の最終ページ判定
            OrgExplorerService exactLimitedService = new OrgExplorerService(3, 50);
            List<UserRole> exactRecords = syntheticRoles(3);
            OrgExplorerPageResponse exactResponse = exactLimitedService.createRolePage(
                exactRecords,
                new List<UserRole>(),
                structureRequest(null)
            );
            Assert.areEqual(3, exactResponse.nodes.size());
            Assert.isFalse(exactResponse.hasMore);
            Assert.isTrue(String.isBlank(exactResponse.nextCursor));
            Test.stopTest();
        }
    }

    /**
     * 先読み行を除いた表示対象のロールだけを人数集計に渡す
     */
    @IsTest
    static void testGetMemberCountRoleIds() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 少量データによる先読みの除外と未確認親・継続境界の検証
            List<UserRole> records = syntheticRoles(4);
            Id outsideId = targetId(9);
            records[0].ParentRoleId = outsideId;
            records[1].ParentRoleId = records[0].Id;
            OrgExplorerPageRequest request = structureRequest(outsideId);
            OrgExplorerService limitedService = new OrgExplorerService(3, 50);

            OrgExplorerPageResponse response = limitedService.createRolePage(records, new List<UserRole>(), request);
            OrgExplorerCursorCodec.Cursor cursor = cursorCodec.decode(response.nextCursor);
            Set<Id> countIds = limitedService.getMemberCountRoleIds(response, new OrgExplorerAccessPolicy());

            Assert.areEqual(records[2].Id, cursor.lastId);
            Assert.areEqual(3, countIds.size());
            Assert.isFalse(countIds.contains(records[3].Id));
            Assert.isFalse(countIds.contains(outsideId));

            // 所属参照権限がない場合の人数照会の拒否
            OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();
            access.membershipEnabled = false;
            response = new OrgExplorerPageResponse();
            OrgExplorerPageResponse.Node node = new OrgExplorerPageResponse.Node();
            node.recordId = targetId(1);
            response.nodes.add(node);

            Set<Id> ids = service.getMemberCountRoleIds(response, access);

            Assert.isTrue(ids.isEmpty());
            Test.stopTest();
        }
    }

    /**
     * 参照可能な集計対象だけのゼロ件補完
     */
    @IsTest
    static void testCreateRoleMemberCounts1() {
        System.runAs(testAdminUser) {
            Id visibleId = targetId(1);
            Id hiddenId = targetId(2);
            Test.startTest();
            Map<Id, Integer> counts = service.createRoleMemberCounts(
                new Set<Id>{ visibleId },
                new List<AggregateResult>()
            );
            Test.stopTest();
            Assert.areEqual(0, counts.get(visibleId));
            Assert.isFalse(counts.containsKey(hiddenId));
        }
    }

    /**
     * 一件の集計結果を対象ロールへ対応
     */
    @IsTest
    static void testCreateRoleMemberCounts2() {
        System.runAs(testAdminUser) {
            UserRole role = new UserRole(Name = '集計対象');
            insert role;
            testAdminUser.UserRoleId = role.Id;
            update testAdminUser;
            List<AggregateResult> groups = [
                SELECT
                     UserRoleId targetId
                    ,COUNT(Id) memberCount
                FROM
                    User
                WHERE
                    Id =: testAdminUser.Id
                GROUP BY UserRoleId
            ];
            Test.startTest();
            Map<Id, Integer> counts = service.createRoleMemberCounts(new Set<Id>{ role.Id }, groups);
            Test.stopTest();
            Assert.areEqual(1, counts.get(role.Id));
        }
    }

    /**
     * ロール検索の候補上限と絞り込み案内を確認
     */
    @IsTest
    static void testCreateRoleSearchResults() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 上限超過時の候補の絞り込み案内
            OrgExplorerService limitedService = new OrgExplorerService(1000, 1);
            List<UserRole> roles = new List<UserRole>{
                new UserRole(Name = '先頭候補'),
                new UserRole(Name = '先読み候補')
            };

            OrgExplorerPageResponse response = limitedService.createRoleSearchResults(roles);

            Assert.areEqual(1, response.nodes.size());
            Assert.areEqual(roles[0].Name, response.nodes[0].label);
            Assert.isTrue(response.hasMore);

            // 上限ちょうどの候補の表示
            limitedService = new OrgExplorerService(1000, 1);
            roles = new List<UserRole>{ new UserRole(Name = '候補') };

            response = limitedService.createRoleSearchResults(roles);

            Assert.areEqual(1, response.nodes.size());
            Assert.isFalse(response.hasMore);
            Test.stopTest();
        }
    }

    /**
     * テスト対象のレコードID
     * @param value 判定または変換する値
     * @return テスト対象のレコードID
     */
    private static Id targetId(Integer value) {
        return Id.valueOf('00E' + String.valueOf(value).leftPad(12, '0'));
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
     * 直属人数が異なる上司のテスト用ページ
     * @param visibleCount 表示可能な件数
     * @return 直属人数が異なる上司のテスト用ページ
     */
    private static OrgExplorerService.ManagerPageData createManagerPage(Integer visibleCount) {
        User manager = createUser('境界検証上司');
        manager.IsActive = false;
        manager.ManagerId = testAdminUser.Id;
        insert manager;
        User member = createUser('境界検証部下');
        member.IsActive = false;
        member.ManagerId = manager.Id;
        insert member;
        Set<Id> reportIds = new Set<Id>{ manager.Id, member.Id };
        List<AggregateResult> groups = [
            SELECT
                 ManagerId managerId
                ,COUNT(Id) memberCount
            FROM
                User
            WHERE
                Id IN: reportIds
            GROUP BY ManagerId
            ORDER BY ManagerId
        ];
        Set<Id> visibleIds = service.getManagerGroupIds(groups, visibleCount);
        List<User> records = [
            SELECT
                 Id
                ,Name
                ,IsActive
                ,ManagerId
                ,UserRoleId
                ,Title
                ,Department
            FROM
                User
            WHERE
                Id IN: visibleIds
            ORDER BY Id
        ];
        Assert.areEqual(2, groups.size());
        return new OrgExplorerService.ManagerPageData(groups, records);
    }

    /**
     * 組織構造の取得要求
     * @param rootId 組織図の起点ID
     * @return 組織構造の取得要求
     */
    private static OrgExplorerPageRequest structureRequest(Id rootId) {
        OrgExplorerPageRequest request = new OrgExplorerPageRequest();
        request.requestId = 'structure-test';
        request.mode = 'ROLE';
        request.scope = 'ROLE_STRUCTURE';
        request.parentId = rootId;
        request.includeInactive = true;
        return request;
    }

    /**
     * 組織構造のテスト用ロール
     * @param count 準備するレコードの件数
     * @return 組織構造のテスト用ロール
     */
    private static List<UserRole> syntheticRoles(Integer count) {
        List<UserRole> records = new List<UserRole>();
        for (Integer index = 1; index <= count; index++) {
            records.add(new UserRole(Id = targetId(index), Name = '構造部門' + index));
        }
        return records;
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
}