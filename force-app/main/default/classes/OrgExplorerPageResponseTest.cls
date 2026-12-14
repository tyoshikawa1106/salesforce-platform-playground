/**
 * 組織エクスプローラー画面
 */
@IsTest
private with sharing class OrgExplorerPageResponseTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * ページ応答の継続有無、カーソル、人数の初期値を確認
     */
    @IsTest
    static void testOrgExplorerPageResponse() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 未設定のページ応答を初期化
            OrgExplorerPageResponse value = new OrgExplorerPageResponse();

            Assert.areEqual(false, value.hasMore);
            Assert.isNull(value.paginationCursor);
            Assert.isNull(value.memberTotalCount);
            Assert.areEqual(0, value.nextIndex);
            Assert.areEqual('', value.memberNotice);

            // 応答ごとのコレクションの独立性
            OrgExplorerPageResponse first = new OrgExplorerPageResponse();

            first.nodes.add(new OrgExplorerPageResponse.Node());
            first.memberColumns.add('label');
            first.memberColumnLabels.put('label', '氏名');
            first.memberCounts.put(UserInfo.getUserId(), 1);
            first.cardRoles.put(UserInfo.getUserId(), new Map<String, String>{ 'name' => '試験ロール' });
            OrgExplorerPageResponse second = new OrgExplorerPageResponse();

            Assert.isTrue(second.nodes.isEmpty());
            Assert.isTrue(second.memberColumns.isEmpty());
            Assert.isTrue(second.memberColumnLabels.isEmpty());
            Assert.isTrue(second.memberCounts.isEmpty());
            Assert.isTrue(second.cardRoles.isEmpty());
            Test.stopTest();
        }
    }

    /**
     * ノードの未設定状態を初期化
     */
    @IsTest
    static void testNode() {
        System.runAs(testAdminUser) {
            Test.startTest();
            OrgExplorerPageResponse.Node value = new OrgExplorerPageResponse.Node();
            Test.stopTest();
            Assert.areEqual('', value.key);
            Assert.areEqual('', value.kind);
            Assert.isNull(value.recordId);
            Assert.areEqual('', value.parentKey);
            Assert.areEqual(false, value.isActive);
            Assert.areEqual('NOT_APPLICABLE', value.titleState);
            Assert.areEqual('NOT_APPLICABLE', value.departmentState);
            Assert.areEqual('', value.email);
            Assert.isNull(value.managerId);
            Assert.areEqual('', value.managerName);
            Assert.areEqual('', value.employeeNumber);
            Assert.areEqual('', value.profileName);
            Assert.areEqual('', value.roleName);
        }
    }
}