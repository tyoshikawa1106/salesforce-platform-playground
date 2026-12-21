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
    static void testExchangeCode1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            OAuthTokenIssuanceResult result = OAuthTokenIssuanceController.exchangeCode(null);
            Integer callouts = Limits.getCallouts();
            Test.stopTest();
            Assert.areEqual(0, callouts);
            Assert.areEqual('認可コードの交換に必要な情報が不足しています。', result.errorMessage);
        }
    }

    /** 通信失敗と不正な応答のどちらにも非公開の文字列を含める */
    private class FailedExchange implements HttpCalloutMock {
        /**
         * 交換先の二つの異常経路を再現
         * @param request テスト用の認可情報
         * @return JSONに変換できない応答
         */
        public HttpResponse respond(HttpRequest request) {
            if (request.getBody().contains('code=unreachable')) {
                throw new CalloutException('private-response');
            }
            HttpResponse response = new HttpResponse();
            response.setStatusCode(200);
            response.setBody('private-response');
            return response;
        }
    }

    /** 通信失敗と解析失敗を区別し、認証サーバーの本文や例外を公開しない */
    @IsTest
    static void testExchangeCode2() {
        System.runAs(testAdminUser) {
            Test.setMock(HttpCalloutMock.class, new FailedExchange());
            Map<String, String> input = new Map<String, String>{
                'clientId' => 'client',
                'redirectUri' => 'https://example.invalid/callback',
                'code' => 'unreachable',
                'codeVerifier' => 'a'.repeat(43)
            };
            Test.startTest();
            OAuthTokenIssuanceResult failure = OAuthTokenIssuanceController.exchangeCode(input);
            input.put('code', 'unreadable');
            OAuthTokenIssuanceResult malformed = OAuthTokenIssuanceController.exchangeCode(input);
            Test.stopTest();
            Assert.areEqual(
                'トークン交換先に接続できませんでした。組織の通信許可を確認してください。',
                failure.errorMessage
            );
            Assert.areEqual('トークン交換で有効な応答を受け取れませんでした。', malformed.errorMessage);
            Assert.isNull(malformed.accessToken);
        }
    }
}