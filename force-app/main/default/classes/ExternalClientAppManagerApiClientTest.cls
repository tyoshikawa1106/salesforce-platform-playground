/**
 * 外部クライアントアプリ認証管理画面
 */
@IsTest
private with sharing class ExternalClientAppManagerApiClientTest {
    private static ExternalClientAppManagerApiClient client = new ExternalClientAppManagerApiClient();
    private static User testAdminUser = new User(Id = UserInfo.getUserId());
    private static final String APP_ID = '0xI' + '0'.repeat(11) + '1';
    private static final String STAGE_PATH = '/services/data/v68.0/apps/oauth/credentials/' + APP_ID
        + '/888' + '0'.repeat(11) + '1/staged/0ug' + '0'.repeat(11) + '1';

    /**
     * 引用符・ワイルドカードを含む検索語の照合
     */
    @IsTest
    static void testListApplications1() {
        System.runAs(testAdminUser) {
            ResponseMock mock = new ResponseMock(200, '{"records":[],"done":true}');
            mock.expectedQuery = 'SELECT' +
                ' Id' +
                ',DeveloperName' +
                ',MasterLabel' +
                ',DistributionState ' +
                'FROM' +
                ' ExternalClientApplication'
                +
                    ' WHERE' +
                    ' DistributionState = \'Local\' ' +
                    'AND' +
                    ' DeveloperName != \'ExternalClientAppManager\''
                + ' AND' +
                    ' (MasterLabel LIKE \'%O\\\'Brien\\%\\_\\\\Name%\' OR DeveloperName LIKE \'%O\\\'Brien\\%\\_\\\\Name%\')'
                +
                    ' ORDER BY DeveloperName ' +
                    'LIMIT 200';
            Test.setMock(HttpCalloutMock.class, mock);
            Test.startTest();
            client.listApplications(' O\'Brien%_\\Name ', null);
            Assert.areEqual(1, Limits.getCallouts());
            Test.stopTest();
        }
    }

    /**
     * 連続ドットを含む検索語の照合
     */
    @IsTest
    static void testListApplications2() {
        System.runAs(testAdminUser) {
            ResponseMock mock = new ResponseMock(200, '{"records":[]}');
            mock.expectedQuery = 'SELECT' +
                ' Id' +
                ',DeveloperName' +
                ',MasterLabel' +
                ',DistributionState ' +
                'FROM' +
                ' ExternalClientApplication'
                +
                    ' WHERE' +
                    ' DistributionState = \'Local\' ' +
                    'AND' +
                    ' DeveloperName != \'ExternalClientAppManager\''
                + ' AND' +
                    ' (MasterLabel LIKE \'%..%\' ' +
                    'OR' +
                    ' DeveloperName LIKE \'%..%\')'
                +
                    ' ORDER BY DeveloperName ' +
                    'LIMIT 200';
            Test.setMock(HttpCalloutMock.class, mock);
            Test.startTest();
            Assert.isNotNull(client.listApplications('..', null).get('records'));
            Assert.areEqual(1, Limits.getCallouts());
            Test.stopTest();
        }
    }

    /**
     * 専用接続でJSON要求を送信
     */
    @IsTest
    static void testRequest1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Test.setMock(HttpCalloutMock.class, new ResponseMock(201, '{"stagedCredentials":[]}'));
            Map<String, Object> result = client.request(
                STAGE_PATH.substringBeforeLast('/'),
                'POST',
                '{}'
            );
            Test.stopTest();
            Assert.isTrue(result.containsKey('stagedCredentials'));
        }
    }

    /**
     * 本文のないDELETE成功を処理
     */
    @IsTest
    static void testRequest2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Test.setMock(HttpCalloutMock.class, new ResponseMock(204, ''));
            Map<String, Object> result = client.request(STAGE_PATH, 'DELETE', null);
            Test.stopTest();
            Assert.isTrue(result.isEmpty());
        }
    }

    /**
     * API 拒否時の応答本文・機密情報の非公開
     */
    @IsTest
    static void testRequest3() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Test.setMock(HttpCalloutMock.class, new ResponseMock(403, 'PRIVATE_SECRET'));
            CalloutException error = requestFailure('/services/data/v68.0/', 'GET', null);
            Assert.areEqual('HTTP 403', error.getMessage());
            Test.stopTest();
        }
    }

    /**
     * 同じ組織・本人の接続を許可
     */
    @IsTest
    static void testVerifyIdentity1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Test.setMock(
                HttpCalloutMock.class,
                new ResponseMock(
                    200,
                    JSON.serialize(
                        new Map<String, Object>{
                            'organization_id' => UserInfo.getOrganizationId(),
                            'user_id' => UserInfo.getUserId()
                        }
                    )
                )
            );
            client.verifyIdentity();
            Assert.areEqual(2, Limits.getCallouts());
            Test.stopTest();
        }
    }

    /**
     * 別アカウントの認証を拒否
     */
    @IsTest
    static void testVerifyIdentity2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Test.setMock(HttpCalloutMock.class, new ResponseMock(200, '{"organization_id":"other","user_id":"other"}'));
            try {
                client.verifyIdentity();
                Assert.fail();
            } catch (CalloutException e) {
                Assert.isTrue(e.getMessage().contains('一致しません'));
            }
            Test.stopTest();
        }
    }

    /**
     * 許可したAPIルート以外を送信前に拒否
     */
    @IsTest
    static void testRequest4() {
        System.runAs(testAdminUser) {
            Test.startTest();
            for (
                String path : new List<String>{
                    null,
                    'https://example.com',
                    '//example.com',
                    '/services/../outside',
                    '/services/data/v68.0/tooling/query/../sobjects',
                    '/services/data/v68.0/tooling/query/extra',
                    '/services/data/v68.0/sobjects/?q=..',
                    '/services/data/v68.0/apps/oauth/credentials/' + APP_ID + '/../outside',
                    '/services/:token',
                    '/services/example\n../outside',
                    '/services/example\n:token'
                }
            ) {
                CalloutException error = requestFailure(path, 'GET', null);
                Assert.isTrue(error.getMessage().contains('パス'));
            }
            Assert.areEqual(0, Limits.getCallouts());
            Test.stopTest();
        }
    }

    /**
     * 未対応操作を拒否
     */
    @IsTest
    static void testRequest5() {
        System.runAs(testAdminUser) {
            Test.startTest();
            CalloutException error = requestFailure('/services/data/v68.0/', 'PUT', null);
            Assert.isTrue(error.getMessage().contains('操作'));
            Test.stopTest();
        }
    }

    /**
     * 接続失敗時の未登録資格情報と不明な状態を区別
     */
    @IsTest
    static void testGetAuthenticationStatus1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Test.setMock(HttpCalloutMock.class, new TransportFailure());
            ExternalClientAppManagerApiClient.credentialAccess = new CredentialMock('missing');
            Assert.areEqual('REQUIRED', client.getAuthenticationStatus());
            ExternalClientAppManagerApiClient.credentialAccess = new CredentialMock('unknown');
            Assert.areEqual('UNAVAILABLE', client.getAuthenticationStatus());
            Test.stopTest();
        }
    }

    /**
     * 設定済みでも本人性を照合
     */
    @IsTest
    static void testGetAuthenticationStatus2() {
        System.runAs(testAdminUser) {
            ExternalClientAppManagerApiClient.credentialAccess = new CredentialMock('configured');
            Test.setMock(
                HttpCalloutMock.class,
                new ResponseMock(
                    200,
                    JSON.serialize(
                        new Map<String, Object>{
                            'organization_id' => UserInfo.getOrganizationId(),
                            'user_id' => UserInfo.getUserId()
                        }
                    )
                )
            );
            Test.startTest();
            Assert.areEqual('AUTHENTICATED', client.getAuthenticationStatus());
            Test.stopTest();
        }
    }

    /**
     * 認証切れと REST API の権限不足を区別
     */
    @IsTest
    static void testGetAuthenticationStatus3() {
        System.runAs(testAdminUser) {
            Test.startTest();
            ExternalClientAppManagerApiClient.credentialAccess = new CredentialMock('configured');
            Test.setMock(HttpCalloutMock.class, new ResponseMock(401, 'PRIVATE'));
            Assert.areEqual('REQUIRED', client.getAuthenticationStatus());
            Test.setMock(HttpCalloutMock.class, new ResponseMock(403, 'PRIVATE'));
            Assert.areEqual('UNAVAILABLE', client.getAuthenticationStatus());
            Test.stopTest();
        }
    }

    /**
     * REST APIの権限拒否を確認不能へ分類
     */
    @IsTest
    static void testAccessFailureMessage1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.isTrue(
                ExternalClientAppManagerApiClient.accessFailureMessage(new CalloutException('HTTP 403'))
                    .contains('コンシューマーの秘密へのアクセスを許可')
            );
            Test.stopTest();
        }
    }

    /**
     * 組織ドメインを使った外部クライアントアプリの認証URLを取得
     */
    @IsTest
    static void testGetAuthenticationUrl1() {
        System.runAs(testAdminUser) {
            ExternalClientAppManagerApiClient.credentialAccess = new CredentialMock('configured');
            Test.startTest();
            Assert.areEqual(Url.getOrgDomainUrl().toExternalForm() + '/auth', client.getAuthenticationUrl());
            Test.stopTest();
        }
    }

    /**
     * 外部ログイン情報の認証解除を依頼
     */
    @IsTest
    static void testRevokeAuthentication() {
        System.runAs(testAdminUser) {
            ExternalClientAppManagerApiClient.credentialAccess = new CredentialMock('configured');
            Test.startTest();
            client.revokeAuthentication();
            Test.stopTest();
            Assert.areEqual(true, ((CredentialMock) ExternalClientAppManagerApiClient.credentialAccess).revoked);
        }
    }

    /**
     * 外部URLと未設定URLを認証開始前に拒否
     */
    @IsTest
    static void testGetAuthenticationUrl2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            CredentialMock mock = new CredentialMock('configured');
            ExternalClientAppManagerApiClient.credentialAccess = mock;
            for (String value : new List<String>{ 'https://example.com/auth', null, '', '   ' }) {
                mock.authenticationUrl = value;
                try {
                    client.getAuthenticationUrl();
                    Assert.fail();
                }
                catch (CalloutException e) {
                    Assert.isTrue(e.getMessage().contains('開始URL'));
                }
            }
            Assert.areEqual(0, Limits.getCallouts());
            Test.stopTest();
        }
    }

    /**
     * 通信例外の詳細の非公開
     */
    @IsTest
    static void testAccessFailureMessage2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            String message = ExternalClientAppManagerApiClient.accessFailureMessage(new CalloutException('PRIVATE'));
            Assert.isFalse(message.contains('PRIVATE'));
            Assert.isTrue(message.contains('管理用API認証'));
            Test.setMock(HttpCalloutMock.class, new TransportFailure());
            CalloutException transportError = requestFailure(STAGE_PATH.substringBeforeLast('/'), 'POST', '{}');
            Assert.isFalse(ExternalClientAppManagerApiClient.accessFailureMessage(transportError).contains('PRIVATE'));
            Test.stopTest();
        }
    }

    /**
     * 本人確認が拒否された場合の資格情報の状態
     */
    @IsTest
    static void testGetAuthenticationStatus4() {
        System.runAs(testAdminUser) {
            Test.startTest();
            ExternalClientAppManagerApiClient.credentialAccess = new CredentialMock('configured');
            Map<String, String> expected = new Map<String, String>{
                'Bad_OAuth_Token' => 'REQUIRED',
                'Missing_OAuth_Token' => 'REQUIRED',
                'Wrong_Org' => 'UNAVAILABLE'
            };
            for (String reason : expected.keySet()) {
                Test.setMock(HttpCalloutMock.class, new IdentityResponseMock(403, reason));
                Assert.areEqual(expected.get(reason), client.getAuthenticationStatus());
            }
            Test.stopTest();
        }
    }

    /**
     * 資格情報 API の 403 と本人認証エラーの区別
     */
    @IsTest
    static void testReadConsumers() {
        System.runAs(testAdminUser) {
            Test.setMock(HttpCalloutMock.class, new ResponseMock(403, 'Bad_OAuth_Token'));
            Test.startTest();
            try {
                client.readConsumers('0xI' + '0'.repeat(11) + '1');
                Assert.fail();
            } catch (CalloutException e) {
                Assert.areEqual('HTTP 403', e.getMessage());
            }
            Test.stopTest();
        }
    }

    /**
     * 成功応答に含まれる不正 JSON の拒否
     */
    @IsTest
    static void testRequest6() {
        System.runAs(testAdminUser) {
            Test.startTest();
            for (String body : new List<String>{ '{"PRIVATE":', '[]', 'null', '"PRIVATE"', '123', 'true' }) {
                Test.setMock(HttpCalloutMock.class, new ResponseMock(200, body));
                CalloutException error = requestFailure('/services/data/v68.0/', 'GET', null);
                Assert.areEqual('API応答の形式を確認できません。', error.getMessage());
            }
            Assert.areEqual(6, Limits.getCallouts());
            Test.stopTest();
        }
    }

    /**
     * 通信例外の固定メッセージと再送の抑止
     */
    @IsTest
    static void testRequest7() {
        System.runAs(testAdminUser) {
            Test.setMock(HttpCalloutMock.class, new TransportFailure());
            Test.startTest();
            CalloutException error = requestFailure(STAGE_PATH.substringBeforeLast('/'), 'POST', '{}');
            Assert.isNotNull(error);
            Assert.areEqual(1, Limits.getCallouts());
            Test.stopTest();
        }
    }

    /**
     * 保存済み接続でも不正な本人応答は確認不能
     */
    @IsTest
    static void testGetAuthenticationStatus5() {
        System.runAs(testAdminUser) {
            ExternalClientAppManagerApiClient.credentialAccess = new CredentialMock('configured');
            Test.setMock(HttpCalloutMock.class, new ResponseMock(200, 'null'));
            Test.startTest();
            Assert.areEqual('UNAVAILABLE', client.getAuthenticationStatus());
            Assert.areEqual(1, Limits.getCallouts());
            Test.stopTest();
        }
    }

    /**
     * 本人情報が欠ける接続応答の拒否
     */
    @IsTest
    static void testVerifyIdentity3() {
        System.runAs(testAdminUser) {
            Test.setMock(HttpCalloutMock.class, new ResponseMock(200, '{}'));
            Test.startTest();
            try {
                client.verifyIdentity();
                Assert.fail();
            } catch (CalloutException error) {
                Assert.isTrue(error.getMessage().contains('一致しません'));
            }
            Test.stopTest();
        }
    }

    /**
     * 保存状態に依存せずREST確認を先行して本人性を照合
     */
    @IsTest
    static void testGetAuthenticationStatus6() {
        System.runAs(testAdminUser) {
            CredentialMock credentials = new CredentialMock('unknown');
            ExternalClientAppManagerApiClient.credentialAccess = credentials;
            IdentityResponseMock mock = new IdentityResponseMock(200, JSON.serialize(new Map<String, Object>{
                'organization_id' => UserInfo.getOrganizationId(), 'user_id' => UserInfo.getUserId()
            }));
            Test.setMock(HttpCalloutMock.class, mock);
            Test.startTest();
            Assert.areEqual('AUTHENTICATED', client.getAuthenticationStatus());
            Assert.areEqual(0, credentials.statusCalls);
            Assert.areEqual(2, mock.calls);
            Test.stopTest();
        }
    }

    /**
     * 外部クライアントアプリ認証管理画面
     */
    private class IdentityResponseMock implements HttpCalloutMock {
        private Integer statusCode;
        private String body;
        private Integer calls = 0;
        /**
         * 本人確認の応答を指定
         * @param statusCode 本人確認APIのHTTP番号
         * @param body 本人確認APIの応答本文
         */
        private IdentityResponseMock(Integer statusCode, String body) {
            this.statusCode = statusCode;
            this.body = body;
        }
        /**
         * 接続確認に続く GET 要求の照合
         * @param request 実行要求
         * @return 確認工程に対応する応答
         */
        public HttpResponse respond(HttpRequest request) {
            Assert.areEqual('GET', request.getMethod());
            Assert.isTrue(calls < 2);
            String path = calls == 0 ? '/services/data/v68.0/' : '/services/oauth2/userinfo';
            Assert.areEqual('callout:ExternalClientAppManager' + path, request.getEndpoint());
            HttpResponse response = new HttpResponse();
            response.setStatusCode(calls == 0 ? 200 : statusCode);
            response.setBody(calls == 0 ? '{}' : body);
            calls++;
            return response;
        }
    }

    /**
     * 外部クライアントアプリ認証管理画面
     */
    private class TransportFailure implements HttpCalloutMock {
        /**
         * 通信例外の模擬応答
         * @param request 模擬要求
         * @return 常に通信例外
         */
        public HttpResponse respond(HttpRequest request) {
            throw new CalloutException('PRIVATE transport details');
        }
    }

    /**
     * 外部クライアントアプリ認証管理画面
     */
    private class CredentialMock extends ExternalClientAppManagerApiClient.CredentialAccess {
        private String mode;
        private Integer statusCalls = 0;
        private Boolean revoked = false;
        private String authenticationUrl = Url.getOrgDomainUrl().toExternalForm() + '/auth';
        /**
         * 認証状態を指定
         * @param mode 保存状態または外部URLシナリオ
         */
        private CredentialMock(String mode) {
            this.mode = mode;
        }
        /**
         * 保存状態を固定
         * @return 標準APIの認証状態
         */
        public override ConnectApi.CredentialAuthenticationStatus getStatus() {
            statusCalls++;
            if (mode == 'missing') {
                return ConnectApi.CredentialAuthenticationStatus.NotConfigured;
            }
            if (mode == 'unknown') {
                return ConnectApi.CredentialAuthenticationStatus.Unknown;
            }
            return ConnectApi.CredentialAuthenticationStatus.Configured;
        }
        /**
         * 認証先を固定
         * @return 模擬URL
         */
        public override String getUrl() {
            return authenticationUrl;
        }
        /**
         * 実接続を解除せず呼び出しだけ記録
         */
        public override void revoke() {
            revoked = true;
        }
    }

    /**
     * 外部クライアントアプリ認証管理画面
     */
    private class ResponseMock implements HttpCalloutMock {
        private Integer statusCode;
        private String body;
        private String expectedQuery;
        /**
         * 固定応答を準備
         * @param statusCode HTTP番号
         * @param body JSON本文
         */
        private ResponseMock(Integer statusCode, String body) {
            this.statusCode = statusCode;
            this.body = body;
        }
        /**
         * 専用Named Credentialを検証して応答
         * @param request 検証対象
         * @return 固定応答
         */
        public HttpResponse respond(HttpRequest request) {
            if (expectedQuery != null) {
                Assert.areEqual('GET', request.getMethod());
                Assert.areEqual(
                    expectedQuery,
                    EncodingUtil.urlDecode(request.getEndpoint().substringAfter('?q='), 'UTF-8')
                );
            }
            Assert.isTrue(request.getEndpoint().startsWith('callout:ExternalClientAppManager/services/'));
            Assert.areEqual('application/json', request.getHeader('Accept'));
            HttpResponse response = new HttpResponse();
            response.setStatusCode(statusCode);
            response.setBody(body);
            return response;
        }
    }

    /**
     * 操作対象の照合は候補検索語よりIDを優先
     */
    @IsTest
    static void testListApplications3() {
        System.runAs(testAdminUser) {
            ResponseMock mock = new ResponseMock(200, '{"records":[],"done":true}');
            mock.expectedQuery = 'SELECT' +
                ' Id' +
                ',DeveloperName' +
                ',MasterLabel' +
                ',DistributionState ' +
                'FROM' +
                ' ExternalClientApplication'
                +
                    ' WHERE' +
                    ' DistributionState = \'Local\' ' +
                    'AND' +
                    ' DeveloperName != \'ExternalClientAppManager\''
                + ' AND' +
                    ' Id = \'' +
                    APP_ID +
                    '\' ORDER BY DeveloperName LIMIT 200';
            Test.setMock(HttpCalloutMock.class, mock);
            Test.startTest();
            Map<String, Object> response = client.listApplications('無視する検索語', APP_ID);
            Test.stopTest();
            Assert.areEqual(0, ((List<Object>) response.get('records')).size());
        }
    }

    /**
     * API の拒否理由を取得
     * @param path 要求先のパス
     * @param method HTTP メソッド
     * @param body 送信する本文
     * @return 通信または入力検証で発生した例外
     */
    private static CalloutException requestFailure(String path, String method, String body) {
        try {
            client.request(path, method, body);
            Assert.fail();
        } catch (CalloutException error) {
            return error;
        }
        return null;
    }
}