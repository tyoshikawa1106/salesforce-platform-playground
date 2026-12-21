/**
 * オブジェクトエクスプローラー画面
 */
@IsTest
private with sharing class ObjectExplorerAuthenticationServiceTest {
    private static ObjectExplorerAuthenticationService service = new ObjectExplorerAuthenticationService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 認証状態ごとの画面表示
     */
    @IsTest
    static void testCreateAuthenticationState() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Map<String, Object> configured = service.createAuthenticationState(
                ConnectApi.CredentialAuthenticationStatus.Configured
            );
            Map<String, Object> required = service.createAuthenticationState(
                ConnectApi.CredentialAuthenticationStatus.NotConfigured
            );
            Map<String, Object> unknown = service.createAuthenticationState(
                ConnectApi.CredentialAuthenticationStatus.Unknown
            );
            Map<String, Object> missing = service.createAuthenticationState(null);
            Test.stopTest();
            Assert.areEqual(new Set<String>{ 'status', 'message' }, configured.keySet());
            Assert.areEqual('AUTHENTICATED', configured.get('status'));
            Assert.areEqual('', configured.get('message'));
            Assert.areEqual('REQUIRED', required.get('status'));
            Assert.areEqual('Salesforce APIを使用します。認証ボタンをクリックしてください。', required.get('message'));
            Assert.areEqual('UNAVAILABLE', unknown.get('status'));
            Assert.areEqual(unknown, missing);
        }
    }

    /**
     * 接続時の 401 による再認証判定
     */
    @IsTest
    static void testCreateAuthenticationFailure() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Map<String, Object> rejected = service.createAuthenticationFailure(
                new SalesforceApiClient.IntegrationException('[OE-AUTH-401]')
            );
            Map<String, Object> forbidden = service.createAuthenticationFailure(
                new SalesforceApiClient.IntegrationException('[OE-API-HTTP-403]')
            );
            Map<String, Object> internalFailure = service.createAuthenticationFailure(
                new QueryException('PRIVATE_VALUE [OE-AUTH-401]')
            );
            Map<String, Object> mismatch = service.createAuthenticationFailure(
                new SalesforceApiClient.IntegrationException('[OE-IDENTITY-MISMATCH]')
            );
            Test.stopTest();
            Assert.areEqual('REQUIRED', rejected.get('status'));
            Assert.areEqual('UNAVAILABLE', forbidden.get('status'));
            Assert.isTrue(String.valueOf(forbidden.get('message')).contains('403'));
            Assert.isTrue(String.valueOf(mismatch.get('message')).contains('組織またはユーザーが一致'));
            Assert.areEqual('UNAVAILABLE', internalFailure.get('status'));
            Assert.isFalse(String.valueOf(internalFailure).contains('PRIVATE_VALUE'));
        }
    }

    /**
     * 自組織の認証URLを許可し、未指定や他のホストを拒否
     */
    @IsTest
    static void testRequireAuthenticationUrl() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 現在の組織の標準認証 URL の許可
            String value = Url.getOrgDomainUrl().toExternalForm() + '/services/auth/test?state=opaque';
            String result = service.requireAuthenticationUrl(value);
            Assert.areEqual(value, result);

            // 未指定・別ホスト・類似ホストの認証 URL の拒否
            String origin = Url.getOrgDomainUrl().toExternalForm();
            for (
                String invalid : new List<String>{
                    null,
                    '',
                    'javascript:alert(1)',
                    'https://example.com/auth',
                    origin + '.example.com/auth',
                    origin + '@example.com/auth'
                }
            ) {
                try {
                    service.requireAuthenticationUrl(invalid);
                    Assert.fail();
                } catch (AuraHandledException e) {
                    Assert.areEqual(
                        '[OE-AUTH-URL] API認証の開始URLを取得できませんでした。システム管理者にお問い合わせください。',
                        e.getMessage()
                    );
                }
            }
            Test.stopTest();
        }
    }
}