/**
 * 組織エクスプローラー画面
 */
@IsTest
private with sharing class OrgExplorerSearchRequestTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 未設定の検索要求を初期化
     */
    @IsTest
    static void testOrgExplorerSearchRequest() {
        System.runAs(testAdminUser) {
            Test.startTest();
            OrgExplorerSearchRequest value = new OrgExplorerSearchRequest();
            Test.stopTest();
            Assert.areEqual('', value.requestId);
            Assert.areEqual('', value.term);
            Assert.areEqual('', value.developerName);
            Assert.areEqual('ALL', value.activityFilter);
        }
    }
}