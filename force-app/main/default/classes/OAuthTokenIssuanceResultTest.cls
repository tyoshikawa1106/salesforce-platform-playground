/**
 * OAuthトークン発行結果
 */
@IsTest
public with sharing class OAuthTokenIssuanceResultTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * トークンと接続情報、エラーがすべて未設定であることを確認
     */
    @IsTest
    static void testOAuthTokenIssuanceResult() {
        System.runAs(testAdminUser) {
            Test.startTest();
            OAuthTokenIssuanceResult result = new OAuthTokenIssuanceResult();
            Test.stopTest();
            Assert.isNull(result.accessToken);
            Assert.isNull(result.refreshToken);
            Assert.isNull(result.idToken);
            Assert.isNull(result.instanceUrl);
            Assert.isNull(result.scope);
            Assert.isNull(result.tokenType);
            Assert.isNull(result.errorMessage);
        }
    }
}