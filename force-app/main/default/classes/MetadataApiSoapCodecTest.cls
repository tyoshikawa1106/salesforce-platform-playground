/**
 * 共通クラス: Metadata API SOAP メッセージ変換
 */
@IsTest
private with sharing class MetadataApiSoapCodecTest {
    private static MetadataApiSoapCodec codec = new MetadataApiSoapCodec();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 分類属性と認証欄のXMLを生成
     */
    @IsTest
    static void testSerializeRequest() {
        System.runAs(testAdminUser) {
            Test.startTest();
            String xml = createStandardRequest(
                new Map<String, Map<String, Object>>{
                    'Account.Name' => new Map<String, Object>{
                        'fullName' => 'Account.Name',
                        'businessStatus' => '{!value}&<',
                        'label' => '変更禁止'
                    }
                }
            );
            Assert.isTrue(xml.contains('<met:fullName>Account.Name</met:fullName>'));
            Assert.isTrue(xml.contains('&#123;!value}&amp;&lt;'));
            Assert.isTrue(xml.contains('<met:sessionId>{!$Credential.OAuthToken}</met:sessionId>'));
            Assert.isFalse(xml.contains('変更禁止'));
            Test.stopTest();
        }
    }

    /**
     * 項目の完全名ごとに更新の成功と拒否を判定
     */
    @IsTest
    static void testReadUpdateResults1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 応答順ではなく完全名で照合
            Map<String, String> results = codec.readUpdateResults(
                response(
                    '<result><fullName>Account.Name</fullName><success>false</success><errors>' +
                        '<statusCode>INVALID_FIELD</statusCode></errors></result><result>' +
                        '<fullName>Account.Phone</fullName><success>true</success></result>'
                ),
                new Set<String>{ 'Account.Phone', 'Account.Name' }
            );
            Assert.areEqual('', results.get('Account.Phone'));
            Assert.isTrue(results.get('Account.Name').contains('INVALID_FIELD'));

            // 項目の非対応と分類値エラーの区別
            results = codec.readUpdateResults(
                response('<result><fullName>Account.Id</fullName><success>false</success><errors>' +
                    '<fields>FieldOrColumn</fields><message>PRIVATE_VALUE</message>' +
                    '<statusCode>INVALID_OR_NULL_FOR_RESTRICTED_PICKLIST</statusCode></errors></result>'),
                new Set<String>{'Account.Id'}
            );

            Assert.isTrue(results.get('Account.Id').contains('分類更新対象として拒否'));
            Assert.isTrue(results.get('Account.Id').contains('FieldOrColumn'));
            Assert.isFalse(results.get('Account.Id').contains('PRIVATE_VALUE'));

            results = codec.readUpdateResults(
                response('<result><fullName>Account.Name</fullName><success>false</success><errors>' +
                    '<fields>SecurityClassification</fields>' +
                    '<statusCode>INVALID_OR_NULL_FOR_RESTRICTED_PICKLIST</statusCode></errors></result>'),
                new Set<String>{'Account.Name'}
            );

            Assert.isFalse(results.get('Account.Name').contains('分類更新対象として拒否'));
            Assert.isTrue(results.get('Account.Name').contains('INVALID_OR_NULL_FOR_RESTRICTED_PICKLIST'));
            Test.stopTest();
        }
    }

    /**
     * 対象と異なる項目定義の拒否
     */
    @IsTest
    static void testAppendMetadataField1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                createStandardRequest(
                    new Map<String, Map<String, Object>>{
                        'Account.Name' => new Map<String, Object>{ 'fullName' => 'Account.Phone' }
                    }
                );
                Assert.fail();
            } catch (SalesforceApiClient.IntegrationException error) {
                Assert.isTrue(error.getMessage().contains('一致'));
            }
            Test.stopTest();
        }
    }

    /**
     * 不正な項目完全名の拒否
     */
    @IsTest
    static void testAppendMetadataField2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                createStandardRequest(
                    new Map<String, Map<String, Object>>{ 'Account.Name/' => new Map<String, Object>() }
                );
                Assert.fail();
            } catch (SalesforceApiClient.IntegrationException error) {
                Assert.isTrue(error.getMessage().contains('不正'));
            }
            Test.stopTest();
        }
    }

    /**
     * 更新結果の欠落
     */
    @IsTest
    static void testReadUpdateResults2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                codec.readUpdateResults(response(''), new Set<String>{ 'Account.Name' });
                Assert.fail();
            } catch (SalesforceApiClient.IntegrationException error) {
                Assert.isTrue(error.getMessage().contains('不足'));
            }
            Test.stopTest();
        }
    }

    /**
     * 対象外の更新結果の拒否
     */
    @IsTest
    static void testReadUpdateResults3() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                codec.readUpdateResults(
                    response('<result><fullName>Account.Phone</fullName><success>true</success></result>'),
                    new Set<String>{ 'Account.Name' }
                );
                Assert.fail();
            } catch (SalesforceApiClient.IntegrationException error) {
                Assert.isTrue(error.getMessage().contains('一致'));
            }
            Test.stopTest();
        }
    }

    /**
     * 未知の更新ステータスの拒否
     */
    @IsTest
    static void testReadUpdateResults4() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                codec.readUpdateResults(
                    response('<result><fullName>Account.Name</fullName></result>'),
                    new Set<String>{ 'Account.Name' }
                );
                Assert.fail();
            } catch (SalesforceApiClient.IntegrationException error) {
                Assert.isTrue(error.getMessage().contains('成否'));
            }
            Test.stopTest();
        }
    }

    /**
     * 壊れた XML 応答の拒否
     */
    @IsTest
    static void testReadUpdateResults5() {
        System.runAs(testAdminUser) {
            Test.startTest();
            HttpResponse raw = new HttpResponse();
            raw.setStatusCode(200);
            raw.setBody('invalid');
            try {
                codec.readUpdateResults(raw, new Set<String>{ 'Account.Name' });
                Assert.fail();
            } catch (SalesforceApiClient.IntegrationException error) {
                Assert.isTrue(error.getMessage().contains('形式'));
            }
            Test.stopTest();
        }
    }

    /**
     * 未知の SOAP Fault の保存結果判定
     */
    @IsTest
    static void testReadUpdateResults6() {
        System.runAs(testAdminUser) {
            Test.startTest();
            HttpResponse raw = new HttpResponse();
            raw.setStatusCode(500);
            raw.setBody(
                '<env:Envelope xmlns:env="http://schemas.xmlsoap.org/soap/envelope/"><env:Body><env:Fault/></env:Body></env:Envelope>'
            );
            try {
                codec.readUpdateResults(raw, new Set<String>{ 'Account.Name' });
                Assert.fail();
            } catch (SalesforceApiClient.IntegrationException error) {
                Assert.isTrue(error.getMessage().contains('[OE-SAVE-UNCONFIRMED]'));
            }
            Test.stopTest();
        }
    }

    /**
     * null応答や空白本文をXML解析前に拒否
     */
    @IsTest
    static void testReadOperation() {
        System.runAs(testAdminUser) {
            Test.startTest();
            HttpResponse response = new HttpResponse();
            response.setStatusCode(200);
            for (HttpResponse value : new List<HttpResponse>{ null, response }) {
                try {
                    codec.readOperation(value, 'updateMetadataResponse', '更新結果不明');
                    Assert.fail();
                } catch (SalesforceApiClient.IntegrationException e) {
                    Assert.isTrue(e.getMessage().contains('応答形式'));
                }
            }
            response.setBody('   ');
                try {
                    codec.readOperation(response, 'updateMetadataResponse', '更新結果不明');
                    Assert.fail();
                } catch (SalesforceApiClient.IntegrationException e) {
                    Assert.isTrue(e.getMessage().contains('応答形式'));
                }
            Test.stopTest();
        }
    }

    /**
     * 完全名が未指定または空白の場合はXML生成前に拒否
     */
    @IsTest
    static void testRequireFullName() {
        System.runAs(testAdminUser) {
            Test.startTest();
            for (String name : new List<String>{ null, '', '   ' }) {
                try {
                    codec.requireFullName(name);
                    Assert.fail();
                } catch (SalesforceApiClient.IntegrationException e) {
                    Assert.isTrue(e.getMessage().contains('識別子'));
                }
            }
            Test.stopTest();
        }
    }

    /**
     * 識別名が必須の定義に値がない場合はXMLへの追加を拒否
     */
    @IsTest
    static void testAppendMetadataField3() {
        System.runAs(testAdminUser) {
            Test.startTest();
                try {
                    codec.appendMetadataField(null, 'Account.Name', null);
                    Assert.fail();
                } catch (SalesforceApiClient.IntegrationException e) {
                    Assert.isTrue(e.getMessage().contains('識別名'));
                }
            Test.stopTest();
        }
    }

    /**
     * 分類以外のXML定義を属性・ネスト・空要素ごと保持
     */
    @IsTest
    static void testCopyDefinitionElement() {
        System.runAs(testAdminUser) {
            Dom.Document source = new Dom.Document();
            source.load('<root xmlns:x="urn:test" plain="value" x:kind="Text"><child>text</child><empty/></root>');
            Dom.Document target = new Dom.Document();
            Dom.XmlNode parent = target.createRootElement('parent', null, null);
            Test.startTest();
            codec.copyDefinitionElement(source.getRootElement(), parent);
            Test.stopTest();
            // 送信するXMLを再読込し、接頭辞付き属性の名前空間を確認
            Dom.Document serialized = new Dom.Document();
            serialized.load(target.toXmlString());
            Dom.XmlNode copied = serialized.getRootElement().getChildElement('root', null);
            Assert.areEqual('value', copied.getAttribute('plain', null));
            Assert.areEqual('Text', copied.getAttribute('kind', 'urn:test'));
            Assert.areEqual('text', copied.getChildElement('child', null).getText());
            Assert.isNotNull(copied.getChildElement('empty', null));
        }
    }

    /**
     * APIモック応答の生成
     * @param results 処理結果の一覧
     * @return APIモック応答
     */
    private static HttpResponse response(String results) {
        HttpResponse value = new HttpResponse();
        value.setStatusCode(200);
        value.setBody(
            '<env:Envelope xmlns:env="http://schemas.xmlsoap.org/soap/envelope/"><env:Body><updateMetadataResponse xmlns="http://soap.sforce.com/2006/04/metadata">' +
                results +
                '</updateMetadataResponse></env:Body></env:Envelope>'
        );
        return value;
    }

    /**
     * 標準項目だけの要求を生成
     * @param fields 検証する分類定義
     * @return 一括更新XML
     */
    private static String createStandardRequest(Map<String, Map<String, Object>> fields) {
        Dom.Document doc = codec.createRequestDocument('updateMetadata');
        Dom.XmlNode operation = doc.getRootElement().getChildElement('Body', 'http://schemas.xmlsoap.org/soap/envelope/').getChildElement('updateMetadata', 'http://soap.sforce.com/2006/04/metadata');
        for (String fullName : fields.keySet()) {
            codec.appendMetadataField(operation, fullName, fields.get(fullName));
        }
        return codec.serializeRequest(doc);
    }
}