/**
 * 組織エクスプローラー画面
 */
@IsTest
private with sharing class OrgExplorerPageRequestTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 未設定のページ要求を初期化
     */
    @IsTest
    static void testOrgExplorerPageRequest() {
        System.runAs(testAdminUser) {
            Test.startTest();
            OrgExplorerPageRequest value = new OrgExplorerPageRequest();
            Test.stopTest();
            Assert.areEqual('', value.requestId);
            Assert.areEqual('', value.mode);
            Assert.areEqual('', value.scope);
            Assert.isNull(value.parentId);
            Assert.areEqual(false, value.includeInactive);
            Assert.areEqual('', value.cursor);
            Assert.isNull(value.paginationCursor);
            Assert.areEqual(0, value.startIndex);
            Assert.areEqual(1000, value.pageSize);
        }
    }
}