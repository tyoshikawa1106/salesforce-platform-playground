/**
 * 本人認証の検証と資格情報APIの通信境界
 */
@IsTest
private with sharing class ExternalClientAppManagerApiClientTest {
    private static ExternalClientAppManagerApiClient client = new ExternalClientAppManagerApiClient();
    private static User testUser = new User(Id = UserInfo.getUserId());
    private static final String APP_ID = '0xI' + '0'.repeat(11) + '1';
    private static final String STAGE_PATH = '/services/data/v68.0/apps/oauth/credentials/' + APP_ID
        + '/888' + '0'.repeat(11) + '1/staged/0ug' + '0'.repeat(11) + '1';

    /**
     * 引用符・ワイルドカードを含む検索語の照合
     */
    @IsTest
    static void escapesApplicationSearchTerm() {
        System.runAs(testUser) {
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
            Assert.areEqual(1, Limits.getCallouts(), '候補検索だけを行う');
            Test.stopTest();
        }
    }

    /**
     * 連続ドットを含む検索語の照合
     */
    @IsTest
    static void searchesApplicationWithConsecutiveDots() {
        System.runAs(testUser) {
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
            Assert.isNotNull(client.listApplications('..', null).get('records'), '空の検索結果も正常応答として返す');
            Assert.areEqual(1, Limits.getCallouts(), '検索要求を一度送信する');
            Test.stopTest();
        }
    }

    /**
     * 専用接続でJSON要求を送信
     */
    @IsTest
    static void sendsDedicatedCredentialRequest() {
        System.runAs(testUser) {
            Test.startTest();
            Test.setMock(HttpCalloutMock.class, new ResponseMock(201, '{"stagedCredentials":[]}'));
            Map<String, Object> result = client.request(
                STAGE_PATH.substringBeforeLast('/'),
                'POST',
                '{}'
            );
            Test.stopTest();
            Assert.isTrue(result.containsKey('stagedCredentials'), 'JSON応答を返却');
        }
    }

    /**
     * 本文のないDELETE成功を処理
     */
    @IsTest
    static void acceptsEmptyDeleteResponse() {
        System.runAs(testUser) {
            Test.startTest();
            Test.setMock(HttpCalloutMock.class, new ResponseMock(204, ''));
            Map<String, Object> result = client.request(STAGE_PATH, 'DELETE', null);
            Test.stopTest();
            Assert.isTrue(result.isEmpty(), '空本文を空Mapとして返却');
        }
    }

    /**
     * API 拒否時の応答本文・機密情報の非公開
     */
    @IsTest
    static void hidesRemoteFailureBody() {
        System.runAs(testUser) {
            Test.startTest();
            Test.setMock(HttpCalloutMock.class, new ResponseMock(403, 'PRIVATE_SECRET'));
            try {
                client.request('/services/data/v68.0/', 'GET', null);
                Assert.fail('API拒否を成功にしない');
            } catch (CalloutException e) {
                Assert.areEqual('HTTP 403', e.getMessage(), 'HTTP番号以外を返さない');
            }
            Test.stopTest();
        }
    }

    /**
     * 同じ組織・本人の接続を許可
     */
    @IsTest
    static void verifiesCurrentIdentity() {
        System.runAs(testUser) {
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
            Assert.areEqual(2, Limits.getCallouts(), 'REST接続確認後に本人を照合');
            Test.stopTest();
        }
    }

    /**
     * 別アカウントの認証を拒否
     */
    @IsTest
    static void rejectsDifferentIdentity() {
        System.runAs(testUser) {
            Test.startTest();
            Test.setMock(HttpCalloutMock.class, new ResponseMock(200, '{"organization_id":"other","user_id":"other"}'));
            try {
                client.verifyIdentity();
                Assert.fail('別の認証主体を許可しない');
            } catch (CalloutException e) {
                Assert.isTrue(e.getMessage().contains('一致しません'), '本人不一致を拒否');
            }
            Test.stopTest();
        }
    }

    /**
     * 許可したAPIルート以外を送信前に拒否
     */
    @IsTest
    static void rejectsExternalPath() {
        System.runAs(testUser) {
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
                try {
                    client.request(path, 'GET', null);
                    Assert.fail('組織外の接続先を許可しない');
                } catch (CalloutException e) {
                    Assert.isTrue(e.getMessage().contains('パス'), '不正パスを識別');
                }
            }
            Assert.areEqual(0, Limits.getCallouts(), '不正パスは送信前に拒否');
            Test.stopTest();
        }
    }

    /**
     * 未対応操作を拒否
     */
    @IsTest
    static void rejectsUnknownMethod() {
        System.runAs(testUser) {
            Test.startTest();
            try {
                client.request('/services/data/v68.0/', 'PUT', null);
                Assert.fail('未対応操作を許可しない');
            } catch (CalloutException e) {
                Assert.isTrue(e.getMessage().contains('操作'), '未対応操作を識別');
            }
            Test.stopTest();
        }
    }

    /**
     * 接続失敗時の未登録資格情報を再認証へ分類
     */
    @IsTest
    static void detectsMissingAuthentication() {
        System.runAs(testUser) {
            ExternalClientAppManagerApiClient.credentialAccess = new CredentialMock('missing');
            Test.setMock(HttpCalloutMock.class, new TransportFailure());
            Test.startTest();
            Assert.areEqual('REQUIRED', client.getAuthenticationStatus(), '未設定は認証が必要');
            Test.stopTest();
        }
    }

    /**
     * 不明な保存状態と未認証の区別
     */
    @IsTest
    static void detectsUnknownAuthentication() {
        System.runAs(testUser) {
            ExternalClientAppManagerApiClient.credentialAccess = new CredentialMock('unknown');
            Test.setMock(HttpCalloutMock.class, new TransportFailure());
            Test.startTest();
            Assert.areEqual('UNAVAILABLE', client.getAuthenticationStatus(), '不明は確認不能');
            Test.stopTest();
        }
    }

    /**
     * 設定済みでも本人性を照合
     */
    @IsTest
    static void validatesConfiguredAuthentication() {
        System.runAs(testUser) {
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
            Assert.areEqual('AUTHENTICATED', client.getAuthenticationStatus(), '接続の本人確認まで成功');
            Test.stopTest();
        }
    }

    /**
     * REST APIの401を再認証へ分類
     */
    @IsTest
    static void mapsUnauthorizedAuthentication() {
        System.runAs(testUser) {
            ExternalClientAppManagerApiClient.credentialAccess = new CredentialMock('configured');
            Test.setMock(HttpCalloutMock.class, new ResponseMock(401, 'PRIVATE'));
            Test.startTest();
            Assert.areEqual('REQUIRED', client.getAuthenticationStatus(), '認証拒否は再認証');
            Test.stopTest();
        }
    }

    /**
     * REST APIの権限拒否を確認不能へ分類
     */
    @IsTest
    static void mapsForbiddenAuthentication() {
        System.runAs(testUser) {
            ExternalClientAppManagerApiClient.credentialAccess = new CredentialMock('configured');
            Test.setMock(HttpCalloutMock.class, new ResponseMock(403, 'PRIVATE'));
            Test.startTest();
            Assert.areEqual('UNAVAILABLE', client.getAuthenticationStatus(), '権限不足は確認不能');
            Assert.isTrue(
                ExternalClientAppManagerApiClient.accessFailureMessage(new CalloutException('HTTP 403'))
                    .contains('コンシューマーの秘密へのアクセスを許可'),
                '設定名を案内'
            );
            Test.stopTest();
        }
    }

    /**
     * 現在組織の標準認証URLだけを許可
     */
    @IsTest
    static void preservesStandardAuthenticationUrl() {
        System.runAs(testUser) {
            ExternalClientAppManagerApiClient.credentialAccess = new CredentialMock('configured');
            Test.startTest();
            Assert.areEqual(
                Url.getOrgDomainUrl().toExternalForm() + '/auth',
                client.getAuthenticationUrl(),
                '標準URLを保持'
            );
            client.revokeAuthentication();
            Test.stopTest();
            Assert.areEqual(
                true,
                ((CredentialMock) ExternalClientAppManagerApiClient.credentialAccess).revoked,
                '本人の解除APIを呼ぶ'
            );
        }
    }

    /**
     * 外部URLと未設定URLを認証開始前に拒否
     */
    @IsTest
    static void rejectsForeignAuthenticationUrl() {
        System.runAs(testUser) {
            Test.startTest();
            CredentialMock mock = new CredentialMock('configured');
            ExternalClientAppManagerApiClient.credentialAccess = mock;
            for (String value : new List<String>{ 'https://example.com/auth', null, '', '   ' }) {
                mock.authenticationUrl = value;
                try {
                    client.getAuthenticationUrl();
                    Assert.fail('不正値を拒否');
                }
                catch (CalloutException e) {
                    Assert.isTrue(e.getMessage().contains('開始URL'), '欠落・不正値の理由を通知');
                }
            }
            Assert.areEqual(0, Limits.getCallouts(), '不正URLで通信しない');
            Test.stopTest();
        }
    }

    /**
     * 通信例外の詳細の非公開
     */
    @IsTest
    static void keepsUnexpectedErrorsPrivate() {
        System.runAs(testUser) {
            Test.startTest();
            String message = ExternalClientAppManagerApiClient.accessFailureMessage(new CalloutException('PRIVATE'));
            Assert.isFalse(message.contains('PRIVATE'), '内部情報を含まない');
            Assert.isTrue(message.contains('管理用API認証'), '確認先を案内');
            Test.stopTest();
        }
    }

    /**
     * 保存済み認証の失効時の再認証
     */
    @IsTest
    static void requiresAuthenticationForInvalidToken() {
        System.runAs(testUser) {
            ExternalClientAppManagerApiClient.credentialAccess = new CredentialMock('configured');
            Test.setMock(HttpCalloutMock.class, new IdentityResponseMock(403, 'Bad_OAuth_Token'));
            Test.startTest();
            Assert.areEqual('REQUIRED', client.getAuthenticationStatus(), '失効した保存済み認証を再認証へ案内');
            Test.stopTest();
        }
    }

    /**
     * UserInfoのトークン欠落応答を再認証へ案内
     */
    @IsTest
    static void requiresAuthenticationForMissingToken() {
        System.runAs(testUser) {
            ExternalClientAppManagerApiClient.credentialAccess = new CredentialMock('configured');
            Test.setMock(HttpCalloutMock.class, new IdentityResponseMock(403, 'Missing_OAuth_Token'));
            Test.startTest();
            Assert.areEqual('REQUIRED', client.getAuthenticationStatus(), '認証欠落を権限不足と混同しない');
            Test.stopTest();
        }
    }

    /**
     * 接続先組織の不一致による拒否
     */
    @IsTest
    static void keepsWrongOrganizationUnavailable() {
        System.runAs(testUser) {
            ExternalClientAppManagerApiClient.credentialAccess = new CredentialMock('configured');
            Test.setMock(HttpCalloutMock.class, new IdentityResponseMock(403, 'Wrong_Org'));
            Test.startTest();
            Assert.areEqual('UNAVAILABLE', client.getAuthenticationStatus(), '別組織の拒否を維持');
            Test.stopTest();
        }
    }

    /**
     * 資格情報 API の 403 と本人認証エラーの区別
     */
    @IsTest
    static void limitsTokenClassificationToUserInfo() {
        System.runAs(testUser) {
            Test.setMock(HttpCalloutMock.class, new ResponseMock(403, 'Bad_OAuth_Token'));
            Test.startTest();
            try {
                client.readConsumers('0xI' + '0'.repeat(11) + '1');
                Assert.fail('資格情報参照の拒否を維持');
            } catch (CalloutException e) {
                Assert.areEqual('HTTP 403', e.getMessage(), 'UserInfo以外は通常のアクセス拒否');
            }
            Test.stopTest();
        }
    }

    /**
     * 成功応答に含まれる不正 JSON の拒否
     */
    @IsTest
    static void rejectsInvalidJsonResponses() {
        System.runAs(testUser) {
            Test.startTest();
            for (String body : new List<String>{ '{"PRIVATE":', '[]', 'null', '"PRIVATE"', '123', 'true' }) {
                Test.setMock(HttpCalloutMock.class, new ResponseMock(200, body));
                try {
                    client.request('/services/data/v68.0/', 'GET', null);
                    Assert.fail('オブジェクト以外の応答を拒否');
                } catch (CalloutException error) {
                    Assert.areEqual('API応答の形式を確認できません。', error.getMessage(), '本文を含まない固定案内');
                }
            }
            Assert.areEqual(6, Limits.getCallouts(), '各応答を再送しない');
            Test.stopTest();
        }
    }

    /**
     * 通信例外の固定メッセージと再送の抑止
     */
    @IsTest
    static void hidesTransportExceptionWithoutRetry() {
        System.runAs(testUser) {
            Test.setMock(HttpCalloutMock.class, new TransportFailure());
            Test.startTest();
            try {
                client.request(STAGE_PATH.substringBeforeLast('/'), 'POST', '{}');
                Assert.fail('通信例外を成功にしない');
            } catch (CalloutException error) {
                Assert.isFalse(
                    ExternalClientAppManagerApiClient.accessFailureMessage(error).contains('PRIVATE'),
                    '公開案内に内部例外を含めない'
                );
            }
            Assert.areEqual(1, Limits.getCallouts(), '変更要求を再送しない');
            Test.stopTest();
        }
    }

    /**
     * 保存済み接続でも不正な本人応答は確認不能
     */
    @IsTest
    static void keepsMalformedIdentityUnavailable() {
        System.runAs(testUser) {
            ExternalClientAppManagerApiClient.credentialAccess = new CredentialMock('configured');
            Test.setMock(HttpCalloutMock.class, new ResponseMock(200, 'null'));
            Test.startTest();
            Assert.areEqual('UNAVAILABLE', client.getAuthenticationStatus(), '形式不正を再認証と推測しない');
            Assert.areEqual(1, Limits.getCallouts(), '本人確認を再送しない');
            Test.stopTest();
        }
    }

    /**
     * 本人情報が欠ける接続応答の拒否
     */
    @IsTest
    static void rejectsMissingIdentityFields() {
        System.runAs(testUser) {
            Test.setMock(HttpCalloutMock.class, new ResponseMock(200, '{}'));
            Test.startTest();
            try {
                client.verifyIdentity();
                Assert.fail('本人情報がなければ拒否');
            } catch (CalloutException error) {
                Assert.isTrue(error.getMessage().contains('一致しません'), '本人確認の失敗を通知');
            }
            Test.stopTest();
        }
    }

    /**
     * 保存状態に依存せずREST確認を先行して本人性を照合
     */
    @IsTest
    static void authenticatesAfterRestRefreshWithoutStoredStatusCheck() {
        System.runAs(testUser) {
            CredentialMock credentials = new CredentialMock('unknown');
            ExternalClientAppManagerApiClient.credentialAccess = credentials;
            IdentityResponseMock mock = new IdentityResponseMock(200, JSON.serialize(new Map<String, Object>{
                'organization_id' => UserInfo.getOrganizationId(), 'user_id' => UserInfo.getUserId()
            }));
            Test.setMock(HttpCalloutMock.class, mock);
            Test.startTest();
            Assert.areEqual('AUTHENTICATED', client.getAuthenticationStatus(), '実接続成功なら再認証不要');
            Assert.areEqual(0, credentials.statusCalls, '保存状態の事前判定を呼ばない');
            Assert.areEqual(2, mock.calls, 'GETで接続確認後に本人確認だけを実行');
            Test.stopTest();
        }
    }

    /**
     * REST確認から本人確認までの順序を検証する通信モック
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
            Assert.areEqual('GET', request.getMethod(), '更新操作を再送しない');
            Assert.isTrue(calls < 2, '確認要求を繰り返さない');
            String path = calls == 0 ? '/services/data/v68.0/' : '/services/oauth2/userinfo';
            Assert.areEqual('callout:ExternalClientAppManager' + path, request.getEndpoint(), '自動更新経路を先行');
            HttpResponse response = new HttpResponse();
            response.setStatusCode(calls == 0 ? 200 : statusCode);
            response.setBody(calls == 0 ? '{}' : body);
            calls++;
            return response;
        }
    }

    /**
     * 内部情報付きの通信例外を再現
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
     * 標準認証APIだけを差し替えるモック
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
     * 固定応答を使う通信モック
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
                Assert.areEqual('GET', request.getMethod(), '検索は参照だけ');
                Assert.areEqual(
                    expectedQuery,
                    EncodingUtil.urlDecode(request.getEndpoint().substringAfter('?q='), 'UTF-8'),
                    '対象条件・入力のエスケープ・候補上限を確認'
                );
            }
            Assert.isTrue(
                request.getEndpoint().startsWith('callout:ExternalClientAppManager/services/'),
                '管理専用接続へ固定'
            );
            Assert.areEqual('application/json', request.getHeader('Accept'), 'JSONを要求');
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
    static void selectsRequestedApplicationById() {

        System.runAs(testUser) {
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
            Assert.areEqual(0, ((List<Object>) response.get('records')).size(), '指定IDの取得結果を返す');
        }
    }

}