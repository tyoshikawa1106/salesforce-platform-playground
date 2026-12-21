/**
 * 組織エクスプローラー画面
 */
@IsTest
private with sharing class OrgExplorerRequestServiceTest {
    private static OrgExplorerRequestService requestService = new OrgExplorerRequestService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * ロール検索条件の正規化と文字数制限を検証
     */
    @IsTest
    static void testValidateSearch() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // ロールを参照できない場合の検索拒否
            OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();
            access.rolesEnabled = false;
            OrgExplorerSearchRequest search = new OrgExplorerSearchRequest();
            search.requestId = 'test-search';

            String searchCode = requestService.validateSearch(search, access);

            Assert.areEqual('ACCESS_DENIED', searchCode);

            // 前後の空白を除いた検索語が上限ちょうどなら受理
            OrgExplorerSearchRequest normalRequest = new OrgExplorerSearchRequest();
            normalRequest.requestId = 'normalize-1';
            normalRequest.term = ' ' + 'x'.repeat(80) + ' ';
            access = new OrgExplorerAccessPolicy();

            String normalCode = requestService.validateSearch(normalRequest, access);

            Assert.areEqual('', normalCode);

            access = new OrgExplorerAccessPolicy();
            // API名の先頭文字とリクエストIDの必須チェック
            search = new OrgExplorerSearchRequest();
            search.requestId = 'default-role';
            search.developerName = 'SampleCompany';

            String valid = requestService.validateSearch(search, access);
            search.developerName = '1Invalid';
            String invalidApiName = requestService.validateSearch(search, access);
            search.requestId = '';
            String invalid = requestService.validateSearch(search, access);

            Assert.areEqual('', valid);
            Assert.areEqual('INVALID_REQUEST', invalidApiName);
            Assert.areEqual('INVALID_REQUEST', invalid);

            // 長すぎるロール名を検索前に拒否
            OrgExplorerSearchRequest longTermRequest = new OrgExplorerSearchRequest();
            longTermRequest.requestId = 'oversized-role-term';
            longTermRequest.term = 'x'.repeat(81);
            String longTermCode = requestService.validateSearch(longTermRequest, new OrgExplorerAccessPolicy());
            Integer queries = Limits.getQueries();
            Assert.areEqual('INVALID_REQUEST', longTermCode);
            Assert.areEqual(0, queries);
            Test.stopTest();
        }
    }

    /**
     * 要求IDの文字数上限と許可文字の検証
     */
    @IsTest
    static void testValidateEnvelope() {
        System.runAs(testAdminUser) {
            OrgExplorerPageRequest page = new OrgExplorerPageRequest();
            page.requestId = 'test-page';
            page.mode = 'ROLE';
            page.scope = 'ROLE_STRUCTURE';
            Test.startTest();
            String maximum = requestService.validateEnvelope(page, 'a'.repeat(64));
            String oversized = requestService.validateEnvelope(page, 'a'.repeat(65));
            String badEnvelope = requestService.validateEnvelope(page, '改変した値');
            Test.stopTest();
            Assert.areEqual('', maximum);
            Assert.areEqual('INVALID_REQUEST', oversized);
            Assert.areEqual('INVALID_REQUEST', badEnvelope);
        }
    }

    /**
     * 検索語の正規化前後の入力値の保持
     */
    @IsTest
    static void testNormalizeSearchTerm() {
        System.runAs(testAdminUser) {
            OrgExplorerSearchRequest request = new OrgExplorerSearchRequest();
            request.requestId = 'normalize-1';
            request.term = '  検索対象  ';

            Test.startTest();
            String normalized = requestService.normalizeSearchTerm(request.term);
            Test.stopTest();

            Assert.areEqual('検索対象', normalized);
            Assert.areEqual('  検索対象  ', request.term);
        }
    }

    /**
     * カーソルと取得位置の整合性および取得件数の範囲を確認
     */
    @IsTest
    static void testValidateMemberPosition1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 標準カーソルなしの途中位置を拒否
            OrgExplorerPageRequest request = memberRequest();
            request.startIndex = 50;

            String code = requestService.validateMemberPosition(request);

            Assert.areEqual('INVALID_CURSOR', code);

            // カーソルの負の取得位置の拒否
            request = memberRequest();
            request.startIndex = -1;

            code = requestService.validateMemberPosition(request);

            Assert.areEqual('INVALID_CURSOR', code);

            request = memberRequest();

            request.pageSize = null;
            String omitted = requestService.validateMemberPosition(request);
            request.pageSize = 5;
            String small = requestService.validateMemberPosition(request);
            request.pageSize = 0;
            String zero = requestService.validateMemberPosition(request);
            request.pageSize = -1;
            String negative = requestService.validateMemberPosition(request);
            request.pageSize = 1000;
            String maximum = requestService.validateMemberPosition(request);
            request.pageSize = 1001;
            String oversized = requestService.validateMemberPosition(request);

            Assert.areEqual('', omitted);
            Assert.areEqual('', small);
            Assert.areEqual('', maximum);
            Assert.areEqual('INVALID_REQUEST', zero);
            Assert.areEqual('INVALID_REQUEST', negative);
            Assert.areEqual('INVALID_REQUEST', oversized);
            Test.stopTest();
        }
    }

    /**
     * 上司検索の権限と不正な検索条件を検証
     */
    @IsTest
    static void testValidateManagerSearch() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 上司候補検索にも上司項目の参照を要求
            OrgExplorerAccessPolicy permittedAccess = new OrgExplorerAccessPolicy();
            permittedAccess.managerEnabled = false;
            OrgExplorerSearchRequest permittedRequest = new OrgExplorerSearchRequest();
            permittedRequest.requestId = 'permission-search';
            permittedRequest.term = '権限確認';
            String code = requestService.validateManagerSearch(permittedRequest, permittedAccess);
            Assert.areEqual('ACCESS_DENIED', code);

            // 不正な上司候補要求を照会前に拒否
            OrgExplorerAccessPolicy invalidAccess = new OrgExplorerAccessPolicy();
            OrgExplorerSearchRequest invalidRequest = new OrgExplorerSearchRequest();
            invalidRequest.requestId = 'invalid-search';
            invalidRequest.term = '上司候補';
            invalidRequest.activityFilter = 'UNKNOWN';
            String missing = requestService.validateManagerSearch(null, invalidAccess);
            String filter = requestService.validateManagerSearch(invalidRequest, invalidAccess);
            invalidRequest.activityFilter = 'ALL';
            invalidRequest.term = null;
            String empty = requestService.validateManagerSearch(invalidRequest, invalidAccess);
            // 上司候補は検索語の上限まで許可し、超過時は照会前に拒否
            invalidAccess.managerEnabled = true;
            invalidRequest.term = 'x'.repeat(80);
            String maximum = requestService.validateManagerSearch(invalidRequest, invalidAccess);
            invalidRequest.term = 'x'.repeat(81);
            String oversized = requestService.validateManagerSearch(invalidRequest, invalidAccess);
            Integer queryCount = Limits.getQueries();
            Assert.areEqual('INVALID_REQUEST', missing);
            Assert.areEqual('INVALID_REQUEST', filter);
            Assert.areEqual('INVALID_REQUEST', empty);
            Assert.areEqual('', maximum);
            Assert.areEqual('INVALID_REQUEST', oversized);
            Assert.areEqual(0, queryCount);
            Test.stopTest();
        }
    }

    /**
     * 先頭位置を許可し、メンバーの末尾を超える開始位置を拒否
     */
    @IsTest
    static void testValidateMemberPosition2() {
        System.runAs(testAdminUser) {
            OrgExplorerPageRequest request = memberRequest();
            request.paginationCursor = Database.getPaginationCursorWithBinds(
                'SELECT' + ' Id ' + 'FROM' + ' User ' + 'WHERE' + ' Id = :id',
                new Map<String, Object>{ 'id' => testAdminUser.Id },
                AccessLevel.USER_MODE
            );
            Test.startTest();
            String first = requestService.validateMemberPosition(request);
            request.startIndex = 1;
            String endPosition = requestService.validateMemberPosition(request);
            Test.stopTest();
            Assert.areEqual('', first);
            Assert.areEqual('INVALID_CURSOR', endPosition);
        }
    }

    /**
     * メンバーの残件数に合わせて取得件数を1件に制限
     */
    @IsTest
    static void testGetMemberFetchSize() {
        System.runAs(testAdminUser) {
            OrgExplorerPageRequest request = memberRequest();
            request.paginationCursor = Database.getPaginationCursorWithBinds(
                'SELECT' + ' Id ' + 'FROM' + ' User ' + 'WHERE' + ' Id = :id',
                new Map<String, Object>{ 'id' => testAdminUser.Id },
                AccessLevel.USER_MODE
            );
            Test.startTest();
            Integer size = requestService.getMemberFetchSize(request.paginationCursor, 0, 1);
            Test.stopTest();
            Assert.areEqual(1, size);
        }
    }

    /**
     * 所属・階層ページの境界、用途、対象IDと取得範囲を検証
     */
    @IsTest
    static void testValidatePage() {
        System.runAs(testAdminUser) {
            Test.startTest();
            verifyMemberPage();

            verifyHierarchyPermissions();

            verifyHierarchyRoot();

            // 廃止済みの取得範囲の拒否
            OrgExplorerPageRequest retiredRequest = new OrgExplorerPageRequest();
            retiredRequest.requestId = 'retired-scopes';
            retiredRequest.mode = 'ROLE';
            List<String> retiredCodes = new List<String>();
            for (
                String scope : new List<String>{
                    'MANAGER_ROOTS',
                    'MANAGER_CHILDREN',
                    'ROLE_ROOTS',
                    'ROLE_CHILDREN',
                    'NO_ROLE_MEMBERS'
                }
            ) {
                retiredRequest.scope = scope;
                retiredCodes.add(requestService.validatePage(retiredRequest, new OrgExplorerAccessPolicy()));
            }
            Integer queries = Limits.getQueries();
            Assert.areEqual(
                new List<String>{
                    'INVALID_REQUEST',
                    'INVALID_REQUEST',
                    'INVALID_REQUEST',
                    'INVALID_REQUEST',
                    'INVALID_REQUEST'
                },
                retiredCodes
            );
            Assert.areEqual(0, queries);

            // 不正な用途・対象型・検索条件を問い合わせ前に拒否
            OrgExplorerPageRequest missingParent = managerPage('MANAGER_MEMBERS', null);
            OrgExplorerPageRequest wrongScope = managerPage('UNKNOWN', null);
            OrgExplorerPageRequest wrongType = managerPage(
                'MANAGER_STRUCTURE',
                Id.valueOf(
                    UserRole.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'
                )
            );
            OrgExplorerPageRequest oversized = managerPage('MANAGER_STRUCTURE', null);
            oversized.cursor = 'x'.repeat(4097);
            OrgExplorerAccessPolicy invalidAccess = new OrgExplorerAccessPolicy();
            List<String> invalidCodes = new List<String>{
                requestService.validatePage(null, invalidAccess),
                requestService.validatePage(missingParent, invalidAccess),
                requestService.validatePage(wrongScope, invalidAccess),
                requestService.validatePage(wrongType, invalidAccess),
                requestService.validatePage(oversized, invalidAccess)
            };
            Integer queryCount = Limits.getQueries();
            for (String code : invalidCodes) {
                Assert.areEqual('INVALID_REQUEST', code);
            }
            Assert.areEqual(0, queryCount);

            // 取得位置を省略した構造要求の受付
            for (String mode : new List<String>{ 'ROLE', 'MANAGER' }) {
                OrgExplorerPageRequest defaultPageRequest = (OrgExplorerPageRequest) JSON.deserialize(
                    '{"requestId":"structure-json","mode":"' +
                        mode +
                        '","scope":"' +
                        mode +
                        '_STRUCTURE","includeInactive":true}',
                    OrgExplorerPageRequest.class
                );
                Assert.areEqual('', requestService.validatePage(defaultPageRequest, new OrgExplorerAccessPolicy()));
            }
            Test.stopTest();
        }
    }

    /**
     * 所属一覧に必要な親IDの種別と所属項目の参照権限を確認
     */
    private static void verifyMemberPage() {
        // 親 ID 未指定時の所属一覧の照会抑止
        OrgExplorerPageRequest request = new OrgExplorerPageRequest();
        request.requestId = 'missing-parent';
        request.mode = 'ROLE';
        request.scope = 'ROLE_MEMBERS';

        String code = requestService.validatePage(request, new OrgExplorerAccessPolicy());

        Assert.areEqual('INVALID_REQUEST', code);

        // ユーザー ID によるロール構造取得の拒否
        request = new OrgExplorerPageRequest();
        request.requestId = 'wrong-parent';
        request.mode = 'ROLE';
        request.scope = 'ROLE_STRUCTURE';
        request.parentId = testAdminUser.Id;

        code = requestService.validatePage(request, new OrgExplorerAccessPolicy());

        Assert.areEqual('INVALID_REQUEST', code);

        request = new OrgExplorerPageRequest();
        request.requestId = 'membership-denied';
        request.mode = 'ROLE';
        request.scope = 'ROLE_MEMBERS';
        request.parentId = Id.valueOf(
            UserRole.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() +
                String.valueOf(1).leftPad(12, '0')
        );
        OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();
        access.rolesEnabled = true;
        access.membershipEnabled = false;

        code = requestService.validatePage(request, access);

        Assert.areEqual('ACCESS_DENIED', code);
    }

    /**
     * 上司階層とロール階層の権限と入力条件を区別
     */
    private static void verifyHierarchyPermissions() {
        // 上司構造はロール参照権限なしでも上司項目の権限で利用可能
        OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();
        access.rolesEnabled = false;
        access.membershipEnabled = false;
        access.managerEnabled = true;
        OrgExplorerPageRequest request = new OrgExplorerPageRequest();
        request.requestId = 'manager-access';
        request.mode = 'MANAGER';
        request.scope = 'MANAGER_STRUCTURE';

        String code = requestService.validatePage(request, access);

        Assert.areEqual('', code);

        // ロールの参照権限があっても上司項目を参照できなければ拒否
        access = new OrgExplorerAccessPolicy();
        access.rolesEnabled = true;
        access.managerEnabled = false;
        // 壊れた継続値とモード・対象種別の混在を拒否
        request = new OrgExplorerPageRequest();
        request.requestId = 'manager-denied';
        request.mode = 'MANAGER';
        request.scope = 'MANAGER_STRUCTURE';

        code = requestService.validatePage(request, access);

        Assert.areEqual('ACCESS_DENIED', code);

        request = new OrgExplorerPageRequest();
        request.requestId = 'wrong-manager-mode';
        request.scope = 'MANAGER_STRUCTURE';

        request.mode = 'ROLE';
        code = requestService.validatePage(request, new OrgExplorerAccessPolicy());

        Assert.areEqual('INVALID_REQUEST', code);
    }

    /**
     * 階層の起点がない場合も必要な参照権限を確認
     */
    private static void verifyHierarchyRoot() {
        // 不正な起点・権限・条件のカーソルを拒否
        OrgExplorerPageRequest request = structureRequest(targetId(2000));
        OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();

        access.rolesEnabled = false;
        Assert.areEqual('ACCESS_DENIED', requestService.validatePage(request, access));
        request.parentId = null;
        Assert.areEqual('ACCESS_DENIED', requestService.validatePage(request, access));
        access.rolesEnabled = true;
        Assert.areEqual('', requestService.validatePage(request, access));

        // 直属部下の一覧でも上司項目の参照を要求
        access = new OrgExplorerAccessPolicy();
        access.managerEnabled = false;
        request = new OrgExplorerPageRequest();
        request.requestId = 'manager-members-access';
        request.mode = 'MANAGER';
        request.scope = 'MANAGER_MEMBERS';
        request.parentId = UserInfo.getUserId();

        String code = requestService.validatePage(request, access);

        Assert.areEqual('ACCESS_DENIED', code);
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
     * 上司別ページのテスト条件
     * @param scope 取得対象の範囲
     * @param parentId 親ノードのID
     * @return 上司別ページのテスト条件
     */
    private static OrgExplorerPageRequest managerPage(String scope, Id parentId) {
        OrgExplorerPageRequest request = new OrgExplorerPageRequest();
        request.requestId = 'manager-page';
        request.mode = 'MANAGER';
        request.scope = scope;
        request.parentId = parentId;
        request.includeInactive = true;
        return request;
    }
}