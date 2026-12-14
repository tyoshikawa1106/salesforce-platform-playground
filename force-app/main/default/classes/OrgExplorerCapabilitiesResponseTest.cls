/**
 * 組織エクスプローラー画面
 */
@IsTest
private with sharing class OrgExplorerCapabilitiesResponseTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 未設定の機能応答を初期化
     */
    @IsTest
    static void testOrgExplorerCapabilitiesResponse() {
        System.runAs(testAdminUser) {
            Test.startTest();
            OrgExplorerCapabilitiesResponse value = new OrgExplorerCapabilitiesResponse();
            Test.stopTest();
            Assert.isTrue(value.cardFieldLabels.isEmpty());
            Assert.areEqual(false, value.managerModeEnabled);
            Assert.areEqual(false, value.roleModeEnabled);
            Assert.areEqual(false, value.roleMembersEnabled);
        }
    }
}