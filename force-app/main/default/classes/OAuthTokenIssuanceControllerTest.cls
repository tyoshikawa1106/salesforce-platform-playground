/**
 * OAuth トークン発行画面
 */
@IsTest
private with sharing class OAuthTokenIssuanceControllerTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 現在の組織の接続元を返却
     */
    @IsTest
    static void testGetAuthorizationOrigin() {
        System.runAs(testAdminUser) {
            Test.startTest();
            String origin = OAuthTokenIssuanceController.getAuthorizationOrigin();
            Test.stopTest();
            Assert.areEqual(Url.getOrgDomainUrl().toExternalForm(), origin);
        }
    }

    /**
     * 認可情報の不足を送信前に検知
     */
    @IsTest
    static void testExchangeCode() {
        System.runAs(testAdminUser) {
            Test.startTest();
            OAuthTokenIssuanceResult result = OAuthTokenIssuanceController.exchangeCode(null);
            Integer callouts = Limits.getCallouts();
            Test.stopTest();
            Assert.areEqual(0, callouts);
            Assert.isNotNull(result.errorMessage);
        }
    }
}