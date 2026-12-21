/**
 * 共通クラス: Salesforce API 通信
 */
@IsTest
private with sharing class SalesforceApiClientTest {
    private static SalesforceApiClient client = new SalesforceApiClient();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 標準APIの失敗を固定案内へ変換
     */
    @IsTest
    static void testGetAuthenticationUrl1() {
        System.runAs(testAdminUser) {
            CredentialMock mock = new CredentialMock();
            mock.fail = true;
            SalesforceApiClient.credentialAccess = mock;
            Test.startTest();
            try {
                client.getAuthenticationUrl();
                Assert.fail();
            } catch (SalesforceApiClient.IntegrationException e) {
                Assert.areEqual(
                    'API認証を開始できませんでした。接続設定と権限についてシステム管理者にお問い合わせください。',
                    e.getMessage()
                );
            }
            Test.stopTest();
        }
    }

    /**
     * 接続と応答の失敗を区別し、詳しい本文は公開しない
     */
    @IsTest
    static void testRequest1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Map<String, DiagnosticMock> failures = new Map<String, DiagnosticMock>{
                '[OE-API-TIMEOUT]' => new DiagnosticMock(200, '', 'Read timed out PRIVATE_VALUE'),
                '[OE-API-CONNECTION]' => new DiagnosticMock(200, '', 'PRIVATE_VALUE'),
                '[OE-API-RESPONSE]' => new DiagnosticMock(200, 'PRIVATE_VALUE', null)
            };
            for (String code : failures.keySet()) {
                Test.setMock(HttpCalloutMock.class, failures.get(code));
                try {
                    client.request('query/', 'GET', null);
                    Assert.fail();
                } catch (SalesforceApiClient.IntegrationException e) {
                    Assert.isTrue(e.getMessage().contains(code));
                    Assert.isFalse(e.getMessage().contains('PRIVATE'));
                }
            }
            Test.stopTest();
        }
    }

    /**
     * 更新要求のHTTP拒否を結果不明と区別
     */
    @IsTest
    static void testRequest2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Test.setMock(HttpCalloutMock.class, new DiagnosticMock(403, 'PRIVATE_VALUE', null));
            try {
                client.request('query/', 'PATCH', '{}');
                Assert.fail();
            } catch (SalesforceApiClient.RejectedUpdateException e) {
                Assert.isTrue(e.getMessage().contains('HTTP 403'));
                Assert.isFalse(e.getMessage().contains('PRIVATE'));
            }
            Test.stopTest();
        }
    }

    /**
     * サーバーエラー時の保存結果不明の判定
     */
    @IsTest
    static void testRequest3() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Test.setMock(HttpCalloutMock.class, new DiagnosticMock(503, 'PRIVATE_VALUE', null));
            try {
                client.request('query/', 'PATCH', '{}');
                Assert.fail();
            } catch (SalesforceApiClient.IntegrationException e) {
                Assert.isTrue(e.getMessage().contains('HTTP 503'));
                Assert.isFalse(e.getMessage().contains('PRIVATE'));
            }
            Test.stopTest();
        }
    }

    /**
     * JSON の入力値による認証差し込みの防止
     */
    @IsTest
    static void testRequest4() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Test.setMock(HttpCalloutMock.class, new JsonBodyMock());
            Assert.isTrue(client.request('query/', 'PATCH', '{"value":"{!input}"}').isEmpty());
            Test.stopTest();
        }
    }

    /**
     * 任意URLや未対応操作を通信前に拒否
     */
    @IsTest
    static void testRequest5() {
        System.runAs(testAdminUser) {
            Test.startTest();
            for (
                String path : new List<String>{
                    null,
                    '',
                    'https://example.com',
                    '/query/',
                    '../query/',
                    'tooling/query/../sobjects',
                    'query/extra',
                    'other/?q=..'
                }
            ) {
                try {
                    client.request(path, 'GET', null);
                    Assert.fail();
                } catch (SalesforceApiClient.IntegrationException e) {
                    Assert.isTrue(e.getMessage().contains('要求形式'));
                }
            }
            try {
                client.request('query/', 'DELETE', null);
                Assert.fail();
            } catch (SalesforceApiClient.IntegrationException e) {
                Assert.isTrue(e.getMessage().contains('要求形式'));
            }
            Assert.areEqual(0, Limits.getCallouts());
            Test.stopTest();
        }
    }

    /**
     * 検索条件内のドットとコロンを変えずに固定の照会先へ送る
     */
    @IsTest
    static void testRequest6() {
        System.runAs(testAdminUser) {
            Test.startTest();
            for (String resourcePath : new List<String>{ 'query/', 'tooling/query/' }) {
                String path = resourcePath + '?q=SELECT+Id+FROM+Account+WHERE+Name=\'A..B:C\'';
                DiagnosticMock mock = new DiagnosticMock(200, '{"records":[]}', null);
                mock.expectedEndpoint = 'callout:SalesforceApi/services/data/v68.0/' + path;
                Test.setMock(HttpCalloutMock.class, mock);
                Assert.isNotNull(client.request(path, 'GET', null).get('records'));
            }
            Assert.areEqual(2, Limits.getCallouts());
            Test.stopTest();
        }
    }

    /**
     * 共通クラス: Salesforce API 通信
     */
    private class DiagnosticMock implements HttpCalloutMock {
        private Integer status;
        private String body;
        private String exceptionMessage;
        private String expectedEndpoint;

        /**
         * 模擬応答と接続失敗の種類を指定
         * @param status HTTP番号
         * @param body 模擬API本文
         * @param exceptionMessage 接続例外、nullは通常の応答
         */
        DiagnosticMock(Integer status, String body, String exceptionMessage) {
            this.status = status;
            this.body = body;
            this.exceptionMessage = exceptionMessage;
        }

        /**
         * 指定した通信応答の再現
         * @param request 模擬するHTTP要求
         * @return 指定したHTTP応答
         */
        public HttpResponse respond(HttpRequest request) {
            if (this.expectedEndpoint != null) {
                Assert.areEqual(this.expectedEndpoint, request.getEndpoint());
            }
            if (this.exceptionMessage != null) {
                throw new CalloutException(this.exceptionMessage);
            }
            HttpResponse response = new HttpResponse();
            response.setStatusCode(this.status);
            response.setBody(this.body);
            return response;
        }
    }

    /**
     * 組織・ユーザーの個別不一致と照合不能を拒否
     */
    @IsTest
    static void testVerifyIdentity() {
        System.runAs(testAdminUser) {
            String orgId = UserInfo.getOrganizationId();
            String userId = UserInfo.getUserId();
            Test.startTest();
            for (
                String body : new List<String>{
                    JSON.serialize(new Map<String, String>{ 'organization_id' => 'other', 'user_id' => userId }),
                    JSON.serialize(new Map<String, String>{ 'organization_id' => orgId, 'user_id' => 'other' }),
                    '{}',
                    'PRIVATE_RESPONSE'
                }
            ) {
                Test.setMock(HttpCalloutMock.class, new DiagnosticMock(200, body, null));
                try {
                    client.verifyIdentity();
                    Assert.fail();
                } catch (SalesforceApiClient.IntegrationException e) {
                    Assert.isTrue(
                        e.getMessage().startsWith(
                            body == 'PRIVATE_RESPONSE' ? '[OE-API-RESPONSE]' : '[OE-IDENTITY-MISMATCH]'
                        )
                    );
                    Assert.isFalse(e.getMessage().contains(body));
                }
            }
            Assert.areEqual(8, Limits.getCallouts());
            Test.stopTest();
        }
    }

    /**
     * 共通クラス: Salesforce API 通信
     */
    private class JsonBodyMock implements HttpCalloutMock {
        /**
         * 要求本文の照合と本文なしの成功応答
         * @param request 共通通信の要求
         * @return 本文なし成功
         */
        public HttpResponse respond(HttpRequest request) {
            Assert.isTrue(request.getEndpoint().startsWith('callout:SalesforceApi/'));
            Assert.isFalse(request.getBody().contains('{!'));
            Assert.areEqual(
                '{!input}',
                ((Map<String, Object>) JSON.deserializeUntyped(request.getBody())).get('value')
            );
            HttpResponse response = new HttpResponse();
            response.setStatusCode(204);
            response.setBody('');
            return response;
        }
    }

    /**
     * Metadata更新を固定のSOAP接続先へ送信
     */
    @IsTest
    static void testSendMetadataUpdate() {
        System.runAs(testAdminUser) {
            DiagnosticMock mock = new DiagnosticMock(200, '<result/>', null);
            mock.expectedEndpoint = 'callout:SalesforceApi/services/Soap/m/68.0';
            Test.setMock(HttpCalloutMock.class, mock);
            Test.startTest();
            HttpResponse response = client.sendMetadataUpdate('<request/>');
            Test.stopTest();
            Assert.areEqual('<result/>', response.getBody());
        }
    }

    /**
     * 認証済み状態でも実接続先の組織一致を確認
     */
    @IsTest
    static void testGetAuthenticationStatus1() {
        System.runAs(testAdminUser) {
            SalesforceApiClient.credentialAccess = new CredentialMock();
            Test.setMock(
                HttpCalloutMock.class,
                new DiagnosticMock(
                    200,
                    JSON.serialize(new Map<String, Object>{
                        'organization_id' => UserInfo.getOrganizationId(),
                        'user_id' => UserInfo.getUserId()
                    }),
                    null
                )
            );
            Test.startTest();
            ConnectApi.CredentialAuthenticationStatus status = client.getAuthenticationStatus();
            Assert.areEqual(ConnectApi.CredentialAuthenticationStatus.Configured, status);
            Assert.areEqual(2, Limits.getCallouts());
            Test.stopTest();
        }
    }

    /**
     * 認証未設定時の API 照会の抑止
     */
    @IsTest
    static void testGetAuthenticationStatus2() {
        System.runAs(testAdminUser) {
            CredentialMock mock = new CredentialMock();
            mock.status = ConnectApi.CredentialAuthenticationStatus.NotConfigured;
            SalesforceApiClient.credentialAccess = mock;
            Test.startTest();
            Assert.areEqual(ConnectApi.CredentialAuthenticationStatus.NotConfigured, client.getAuthenticationStatus());
            Assert.areEqual(0, Limits.getCallouts());
            Test.stopTest();
        }
    }

    /**
     * 標準APIの認証開始URLをそのまま返却
     */
    @IsTest
    static void testGetAuthenticationUrl2() {
        System.runAs(testAdminUser) {
            SalesforceApiClient.credentialAccess = new CredentialMock();
            Test.startTest();
            Assert.areEqual(Url.getOrgDomainUrl().toExternalForm() + '/auth', client.getAuthenticationUrl());
            Test.stopTest();
        }
    }

    /**
     * 本人用認証情報の解除を一度だけ委譲
     */
    @IsTest
    static void testRevokeAuthentication1() {
        System.runAs(testAdminUser) {
            CredentialMock mock = new CredentialMock();
            SalesforceApiClient.credentialAccess = mock;
            Test.startTest();
            client.revokeAuthentication();
            Test.stopTest();
            Assert.areEqual(1, mock.revocations);
        }
    }

    /**
     * 認証解除の失敗から標準APIの内部情報を遮断
     */
    @IsTest
    static void testRevokeAuthentication2() {
        System.runAs(testAdminUser) {
            CredentialMock mock = new CredentialMock();
            mock.fail = true;
            SalesforceApiClient.credentialAccess = mock;
            Test.startTest();
            try {
                client.revokeAuthentication();
                Assert.fail();
            } catch (SalesforceApiClient.IntegrationException e) {
                Assert.areEqual(
                    'API認証の解除結果を確認できませんでした。画面を再読み込みして確認してください。',
                    e.getMessage()
                );
            }
            Test.stopTest();
        }
    }

    /**
     * 共通クラス: Salesforce API 通信
     */
    private class CredentialMock extends SalesforceApiClient.CredentialAccess {
        private ConnectApi.CredentialAuthenticationStatus status = ConnectApi.CredentialAuthenticationStatus.Configured;
        private Boolean fail = false;
        private String authenticationUrl = Url.getOrgDomainUrl().toExternalForm() + '/auth';
        private Integer revocations = 0;

        /**
         * 保存済みの認証状態を再現
         * @return 指定した標準認証状態
         */
        public override ConnectApi.CredentialAuthenticationStatus getStatus() {
            if (this.fail) {
                throw new CalloutException('PRIVATE_STATUS');
            }
            return this.status;
        }

        /**
         * 認証開始URLの成功または標準API失敗を再現
         * @return 現在組織の認証URL
         */
        public override String getUrl() {
            if (this.fail) {
                throw new CalloutException('PRIVATE_AUTH_DETAIL');
            }
            return this.authenticationUrl;
        }

        /**
         * 実際の認証情報を変更せず解除要求を記録
         */
        public override void revoke() {
            if (this.fail) {
                throw new CalloutException('PRIVATE_AUTH_DETAIL');
            }
            this.revocations++;
        }
    }

    /**
     * JSON の null 応答の拒否
     */
    @IsTest
    static void testRequest7() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Test.setMock(HttpCalloutMock.class, new DiagnosticMock(200, 'null', null));
            try {
                client.request('query/', 'GET', null);
                Assert.fail();
            } catch (SalesforceApiClient.IntegrationException e) {
                Assert.isTrue(e.getMessage().contains('OE-API-RESPONSE'));
            }
            Test.stopTest();
        }
    }

    /**
     * 状態取得の失敗や欠落時も接続先組織を検証
     */
    @IsTest
    static void testGetAuthenticationStatus3() {
        System.runAs(testAdminUser) {
            CredentialMock mock = new CredentialMock();
            mock.status = null;
            SalesforceApiClient.credentialAccess = mock;
            String response = JSON.serialize(new Map<String, Object>{
                'organization_id' => UserInfo.getOrganizationId(),
                'user_id' => UserInfo.getUserId()
            });
            Test.setMock(HttpCalloutMock.class, new DiagnosticMock(200, response, null));
            Test.startTest();
            Assert.areEqual(ConnectApi.CredentialAuthenticationStatus.Configured, client.getAuthenticationStatus());
            mock.fail = true;
            Assert.areEqual(ConnectApi.CredentialAuthenticationStatus.Configured, client.getAuthenticationStatus());
            Test.setMock(HttpCalloutMock.class, new DiagnosticMock(403, 'PRIVATE_API', null));
            try {
                client.getAuthenticationStatus();
                Assert.fail();
            } catch (SalesforceApiClient.IntegrationException e) {
                Assert.isTrue(e.getMessage().startsWith('[OE-API-HTTP-403]'));
            }
            Assert.areEqual(5, Limits.getCallouts());
            Test.stopTest();
        }
    }

    /**
     * URLの欠落を固定エラーで拒否
     */
    @IsTest
    static void testGetAuthenticationUrl3() {
        System.runAs(testAdminUser) {
            CredentialMock mock = new CredentialMock();
            SalesforceApiClient.credentialAccess = mock;
            Test.startTest();
            for (String value : new List<String>{ null, '', '   ' }) {
                mock.authenticationUrl = value;
                try {
                    client.getAuthenticationUrl();
                    Assert.fail();
                } catch (SalesforceApiClient.IntegrationException e) {
                    Assert.isTrue(e.getMessage().contains('開始'));
                }
            }
            Test.stopTest();
        }
    }

    /**
     * 認証拒否・権限拒否・サーバー障害を固定コードで区別
     */
    @IsTest
    static void testRequest8() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Map<Integer, String> bodies = new Map<Integer, String>{
                401 => '[{"errorCode":"INVALID_SESSION_ID","message":"PRIVATE_VALUE"}]',
                403 => '[{"errorCode":"PRIVATE_CODE","message":"PRIVATE_VALUE"}]',
                503 => 'PRIVATE_VALUE'
            };
            Map<Integer, String> codes = new Map<Integer, String>{
                401 => 'OE-AUTH-401',
                403 => 'OE-API-HTTP-403',
                503 => 'OE-API-HTTP-503'
            };
            for (Integer status : bodies.keySet()) {
                Test.setMock(HttpCalloutMock.class, new DiagnosticMock(status, bodies.get(status), null));
                try {
                    client.request('query/', 'GET', null);
                    Assert.fail();
                } catch (SalesforceApiClient.IntegrationException e) {
                    Assert.isTrue(e.getMessage().contains(codes.get(status)));
                    Assert.isFalse(e.getMessage().contains('PRIVATE'));
                    Assert.areEqual(status == 401, e.getMessage().contains('Salesforceコード：INVALID_SESSION_ID'));
                }
            }
            Test.stopTest();
        }
    }
}