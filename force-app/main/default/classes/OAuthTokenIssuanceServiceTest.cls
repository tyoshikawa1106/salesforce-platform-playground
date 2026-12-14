/**
 * OAuth トークン発行画面
 */
@IsTest
private with sharing class OAuthTokenIssuanceServiceTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    private static final String REDIRECT_URI = 'https://example.test/return?view=setup';
    private static final String CODE = 'code+test&=';
    private static final String VERIFIER = 'A'.repeat(43);

    /**
     * PKCEによる交換とIDトークンの返却
     */
    @IsTest
    static void testExchangeCode1() {
        System.runAs(testAdminUser) {
            Test.setMock(HttpCalloutMock.class, new TokenResponse(200,
                '{"access_token":"access","refresh_token":"refresh","id_token":"id.jwt","scope":"api","token_type":"Bearer"}',
                'secret+&'
            ));

            Test.startTest();
            OAuthTokenIssuanceResult result = new OAuthTokenIssuanceService().exchangeCode(authorization('secret+&', VERIFIER));
            Test.stopTest();

            Assert.areEqual('access', result.accessToken);
            Assert.areEqual('refresh', result.refreshToken);
            Assert.areEqual('id.jwt', result.idToken);
            Assert.areEqual('Bearer', result.tokenType);
            Assert.isNull(result.errorMessage);
        }
    }

    /**
     * シークレットと任意トークンがない場合の交換
     */
    @IsTest
    static void testExchangeCode2() {
        System.runAs(testAdminUser) {
            Test.setMock(HttpCalloutMock.class, new TokenResponse(200, '{"access_token":"access"}', null));

            Test.startTest();
            OAuthTokenIssuanceResult result = new OAuthTokenIssuanceService().exchangeCode(authorization(null, VERIFIER));
            Test.stopTest();

            Assert.areEqual('access', result.accessToken);
            Assert.isNull(result.refreshToken);
            Assert.isNull(result.idToken);
            Assert.isNull(result.errorMessage);
        }
    }

    /**
     * 不正な検証値を送信前に拒否
     */
    @IsTest
    static void testExchangeCode3() {
        System.runAs(testAdminUser) {
            Test.startTest();
            OAuthTokenIssuanceResult result = new OAuthTokenIssuanceService().exchangeCode(authorization(null, 'invalid'));
            Integer callouts = Limits.getCallouts();
            Test.stopTest();

            Assert.areEqual(0, callouts);
            Assert.isTrue(result.errorMessage.contains('PKCE'));
        }
    }

    /**
     * OAuth失敗時の機密情報の除外
     */
    @IsTest
    static void testExchangeCode4() {
        System.runAs(testAdminUser) {
            Test.setMock(HttpCalloutMock.class, new TokenResponse(
                400, '{"error":"invalid_grant","error_description":"private-response","access_token":"private-token"}', null
            ));

            Test.startTest();
            OAuthTokenIssuanceResult result = new OAuthTokenIssuanceService().exchangeCode(authorization(null, VERIFIER));
            Test.stopTest();

            Assert.isTrue(result.errorMessage.contains('期限切れ'));
            Assert.isFalse(result.errorMessage.contains('private-response'));
            Assert.isNull(result.accessToken);
        }
    }

    /**
     * JSON オブジェクト以外の応答のエラー表示
     */
    @IsTest
    static void testExchangeCode5() {
        System.runAs(testAdminUser) {
            Test.setMock(HttpCalloutMock.class, new TokenResponse(200, '["private-response"]', null));

            Test.startTest();
            OAuthTokenIssuanceResult result = new OAuthTokenIssuanceService().exchangeCode(authorization(null, VERIFIER));
            Test.stopTest();

            Assert.areEqual('トークン交換で有効な応答を受け取れませんでした。', result.errorMessage);
            Assert.isNull(result.accessToken);
        }
    }

    /**
     * OAuth トークン発行画面
     */
    private class TokenResponse implements HttpCalloutMock {
        private final Integer statusCode;
        private final String body;
        private final String secret;

        /**
         * リクエストの検証条件と応答を設定
         * @param statusCode Salesforce の応答ステータス
         * @param body 代替応答の本文
         * @param secret 送信を期待するシークレット、不要な場合は null
         */
        private TokenResponse(Integer statusCode, String body, String secret) {
            this.statusCode = statusCode;
            this.body = body;
            this.secret = secret;
        }

        /**
         * トークン要求を検証して代替応答を返却
         * @param request 送信されたトークン交換要求
         * @return テストの設定に応じた代替応答
         */
        public HttpResponse respond(HttpRequest request) {
            Assert.areEqual(Url.getOrgDomainUrl().toExternalForm() + '/services/oauth2/token', request.getEndpoint());
            Assert.areEqual('POST', request.getMethod());
            Map<String, String> fields = new Map<String, String>();
            for (String value : request.getBody().split('&')) {
                Integer separator = value.indexOf('=');
                fields.put(value.substring(0, separator), EncodingUtil.urlDecode(value.substring(separator + 1), 'UTF-8'));
            }
            Assert.areEqual('authorization_code', fields.get('grant_type'));
            Assert.areEqual('key', fields.get('client_id'));
            Assert.areEqual(REDIRECT_URI, fields.get('redirect_uri'));
            Assert.areEqual(CODE, fields.get('code'));
            Assert.areEqual(VERIFIER, fields.get('code_verifier'));
            Assert.areEqual(secret != null, fields.containsKey('client_secret'));
            Assert.areEqual(secret, fields.get('client_secret'));
            HttpResponse response = new HttpResponse();
            response.setStatusCode(statusCode);
            response.setBody(body);
            return response;
        }
    }

    /**
     * コールバックで一度だけ受け取った認可情報を準備
     * @param secret 対象アプリが要求するシークレット、null を許容
     * @param verifier 認可時の検証値または拒否対象の値
     * @return トークン交換要求
     */
    private static Map<String, String> authorization(String secret, String verifier) {
        return new Map<String, String>{
            'clientId' => 'key',
            'clientSecret' => secret,
            'redirectUri' => REDIRECT_URI,
            'code' => CODE,
            'codeVerifier' => verifier
        };
    }
}