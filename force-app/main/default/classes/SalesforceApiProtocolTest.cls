/**
 * 共通クラス: Salesforce API 応答解析
 */
@IsTest
private with sharing class SalesforceApiProtocolTest {
    private static SalesforceApiProtocol.RecordReader reader = new SalesforceApiProtocol.RecordReader();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 標準認証URLの復元と接続先の制限を確認
     */
    @IsTest
    static void testGetOrganizationAuthenticationUrl() {
        System.runAs(testAdminUser) {
            Test.startTest();
            String origin = Url.getOrgDomainUrl().toExternalForm();
            String url = origin + '/auth?state=a%2Bb%26c&next=%2Fhome';
            String escaped = url.replace('&next=', '&amp;next=');
            Assert.areEqual(url, SalesforceApiProtocol.getOrganizationAuthenticationUrl(url));
            Assert.areEqual(url, SalesforceApiProtocol.getOrganizationAuthenticationUrl(escaped));
            Assert.areEqual(
                url,
                SalesforceApiProtocol.getOrganizationAuthenticationUrl(EncodingUtil.urlEncode(escaped, 'UTF-8'))
            );
            Assert.isNull(
                SalesforceApiProtocol.getOrganizationAuthenticationUrl(
                    EncodingUtil.urlEncode(origin + '.invalid/auth', 'UTF-8')
                )
            );
            Test.stopTest();
        }
    }

    /**
     * 公開可能な例外だけを処理段階に応じた案内へ変換
     */
    @IsTest
    static void testCreatePublicException() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 業務エラーの公開メッセージ
            AuraHandledException businessOriginal = new AuraHandledException('入力が不正です。');
            businessOriginal.setMessage('入力が不正です。');
            AuraHandledException businessResult = SalesforceApiProtocol.createPublicException(
                businessOriginal,
                '接続確認',
                SalesforceApiProtocol.Publication.CONTROLLED
            );
            Assert.areEqual('接続確認：入力が不正です。', businessResult.getMessage());

            // 処理段階と公開可能な原因だけを例外に含める
            // 連携エラーの公開メッセージ
            Exception integrationOriginal = new SalesforceApiClient.IntegrationException('HTTP 401');
            AuraHandledException integrationResult = SalesforceApiProtocol.createPublicException(
                integrationOriginal,
                '接続確認',
                SalesforceApiProtocol.Publication.CONTROLLED
            );

            Assert.areEqual('接続確認：HTTP 401', integrationResult.getMessage());

            // 想定外の例外メッセージの非公開
            integrationOriginal = new QueryException('PRIVATE_QUERY');
            integrationResult = SalesforceApiProtocol.createPublicException(
                integrationOriginal,
                '接続確認',
                SalesforceApiProtocol.Publication.INTERNAL
            );

            Assert.areEqual(
                '接続確認：処理に失敗しました。参照権限とAPI連携設定を確認してください。',
                integrationResult.getMessage()
            );
            Test.stopTest();
        }
    }

    /**
     * HTTP応答の状態とタイムアウトの案内、機密情報の非公開を確認
     */
    @IsTest
    static void testGetHttpMessage() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // HTTPステータスごとに認証、権限、サーバー側の失敗を区別
            // サーバーエラーと認証・権限エラーの区別
            HttpResponse statusResponse = new HttpResponse();
            statusResponse.setStatusCode(503);
            statusResponse.setBody('PRIVATE_VALUE');

            String result = SalesforceApiProtocol.getHttpMessage(statusResponse);

            Assert.isTrue(result.contains('[OE-API-HTTP-503]'));
            Assert.isTrue(result.contains('APIサーバー'));
            Assert.isFalse(result.contains('権限'));
            Assert.isFalse(result.contains('PRIVATE'));

            // API応答の許可済みコードだけを公開
            statusResponse = new HttpResponse();
            statusResponse.setStatusCode(401);
            statusResponse.setBody('[{"errorCode":"INVALID_SESSION_ID","message":"PRIVATE_VALUE"}]');
            result = SalesforceApiProtocol.getHttpMessage(statusResponse);

            Assert.isTrue(result.contains('[OE-AUTH-401]'));
            Assert.isTrue(result.contains('INVALID_SESSION_ID'));
            Assert.isFalse(result.contains('PRIVATE_VALUE'));

            statusResponse = new HttpResponse();
            statusResponse.setStatusCode(400);
            statusResponse.setBody('[{"errorCode":"REQUIRED_FIELD_MISSING","message":"PRIVATE_VALUE"}]');

            result = SalesforceApiProtocol.getHttpMessage(statusResponse);

            Assert.isTrue(result.contains('REQUIRED_FIELD_MISSING'));
            Assert.isFalse(result.contains('PRIVATE_VALUE'));

            // 既知のタイムアウトの分類と API 本文の非公開
            HttpResponse timeoutResponse = new HttpResponse();
            timeoutResponse.setStatusCode(400);
            timeoutResponse.setBody('[{"message":"PRIVATE"}]');
            String code = SalesforceApiProtocol.getHttpMessage(timeoutResponse);
            Assert.isTrue(code.contains('HTTP 400'));
            Assert.isFalse(code.contains('PRIVATE'));
            Test.stopTest();
        }
    }

    /**
     * 定義更新の公式エラーコードを未知扱いせず本文は秘匿
     */
    @IsTest
    static void testGetMetadataUpdateError() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Dom.Document soap = new Dom.Document();
            soap.load(
                '<result xmlns="http://soap.sforce.com/2006/04/metadata"><errors>' +
                    '<statusCode>INVALID_OR_NULL_FOR_RESTRICTED_PICKLIST</statusCode><fields>FieldOrColumn</fields>' +
                    '</errors></result>'
            );
            Assert.isTrue(
                SalesforceApiProtocol.getMetadataUpdateError(soap.getRootElement()).contains('FieldOrColumn')
            );
            soap = new Dom.Document();
            soap.load('<result xmlns="http://soap.sforce.com/2006/04/metadata"/>');
            Assert.isTrue(
                SalesforceApiProtocol.getMetadataUpdateError(soap.getRootElement()).contains(
                    'UNRECOGNIZED_API_ERROR_CODE'
                )
            );
            Test.stopTest();
        }
    }

    /**
     * 未知のコードを固定表記に置換
     */
    @IsTest
    static void testGetSafeCode() {
        System.runAs(testAdminUser) {
            Test.startTest();
            String code = SalesforceApiProtocol.getSafeCode('PRIVATE_VALUE');
            Test.stopTest();
            Assert.areEqual('UNRECOGNIZED_API_ERROR_CODE', code);
        }
    }

    /**
     * 接続タイムアウトを識別し、例外の原文を公開しない
     */
    @IsTest
    static void testGetConnectionMessage() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 接続エラーと認証失敗の区別
            String result = SalesforceApiProtocol.getConnectionMessage('PRIVATE_VALUE');

            Assert.isTrue(result.startsWith('[OE-API-CONNECTION]'));
            Assert.isFalse(result.contains('PRIVATE_VALUE'));

            // 既知のタイムアウトの分類と API 本文の非公開
            String timeout = SalesforceApiProtocol.getConnectionMessage('Read timed out: PRIVATE');

            Assert.isTrue(timeout.startsWith('[OE-API-TIMEOUT]'));
            Assert.isFalse(timeout.contains('PRIVATE'));
            Test.stopTest();
        }
    }

    /**
     * REST応答を非nullのMapへ制限し、空本文の成功を維持
     */
    @IsTest
    static void testReadResponse() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.isTrue(reader.readResponse(null).isEmpty());
            Assert.areEqual('value', reader.readResponse('{"key":"value"}').get('key'));
            for (String value : new List<String>{ 'null', '[]', '{' }) {
                try {
                    reader.readResponse(value);
                    Assert.fail();
                } catch (SalesforceApiClient.IntegrationException e) {
                    Assert.isTrue(e.getMessage().contains('OE-API-RESPONSE'));
                }
            }
            Test.stopTest();
        }
    }

    /**
     * 完了した監査応答の行を返し、未完了の応答と識別子のない行を区別して拒否
     */
    @IsTest
    static void testReadAuditRecords() {
        System.runAs(testAdminUser) {
            Map<String, Object> row = new Map<String, Object>{ 'Id' => 'field', 'CreatedById' => null };
            Map<String, Object> response = new Map<String, Object>{
                'done' => true,
                'records' => new List<Object>{ row }
            };
            Test.startTest();
            Assert.isTrue(
                reader.readAuditRecords(new Map<String, Object>{
                    'done' => true,
                    'records' => new List<Object>()
                }).isEmpty()
            );
            Assert.areEqual(row, reader.readAuditRecords(response)[0]);
            for (
                Map<String, Object> invalid : new List<Map<String, Object>>{
                    null,
                    new Map<String, Object>{ 'done' => false }
                }
            ) {
                try {
                    reader.readAuditRecords(invalid);
                    Assert.fail();
                } catch (AuraHandledException e) {
                    Assert.areEqual(
                        '項目の作成・更新情報をすべて取得できませんでした。もう一度お試しください。',
                        e.getMessage()
                    );
                }
            }
            for (Object invalidRow : new List<Object>{ null, new Map<String, Object>{ 'Id' => '' } }) {
                response.put('records', new List<Object>{ invalidRow });
                try {
                    reader.readAuditRecords(response);
                    Assert.fail();
                } catch (AuraHandledException e) {
                    Assert.areEqual('項目の作成・更新情報の行または識別子を確認できませんでした。', e.getMessage());
                }
            }
            Test.stopTest();
        }
    }

    /**
     * 空配列を受け付け、不正な配列には指定したエラーを返す
     */
    @IsTest
    static void testParseArray() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.isTrue(reader.parseArray('[]', 20, '入力不正').isEmpty());
            for (String value : new List<String>{ null, '', '  ', 'null', '{' }) {
                try {
                    reader.parseArray(value, 20, '入力不正');
                    Assert.fail();
                } catch (AuraHandledException e) {
                    Assert.areEqual('入力不正', e.getMessage());
                }
            }
            Test.stopTest();
        }
    }

    /**
     * 必須のテキスト属性を持たない応答を識別
     */
    @IsTest
    static void testHasRequiredText() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.isFalse(SalesforceApiProtocol.hasRequiredText(null, new Set<String>{ 'id' }));
            Assert.isFalse(SalesforceApiProtocol.hasRequiredText(new Map<String, Object>(), null));
            Assert.isFalse(
                SalesforceApiProtocol.hasRequiredText(new Map<String, Object>{ 'id' => '  ' }, new Set<String>{ 'id' })
            );
            Assert.isTrue(
                SalesforceApiProtocol.hasRequiredText(
                    new Map<String, Object>{ 'id' => 'value', 'optional' => null },
                    new Set<String>{ 'id' }
                )
            );
            Test.stopTest();
        }
    }
}