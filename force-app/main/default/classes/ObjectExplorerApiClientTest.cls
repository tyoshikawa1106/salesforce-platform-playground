/**
 * オブジェクトエクスプローラー画面
 */
@IsTest
private with sharing class ObjectExplorerApiClientTest {
    private static ObjectExplorerApiClient fields = new ObjectExplorerApiClient();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 監査対象IDが空または不正な場合はAPI通信前に拒否
     */
    @IsTest
    static void testReadFieldAudit() {
        System.runAs(testAdminUser) {
            Test.startTest();
            for (Set<Id> ids : new List<Set<Id>>{ new Set<Id>(), new Set<Id>{ UserInfo.getOrganizationId() } }) {
                try {
                    fields.readFieldAudit(ids);
                    Assert.fail();
                } catch (SalesforceApiClient.IntegrationException e) {
                    Assert.isTrue(String.isNotBlank(e.getMessage()));
                }
            }
            Assert.areEqual(0, Limits.getCallouts());
            Test.setMock(HttpCalloutMock.class, new AuditMock());
            Test.stopTest();
        }
    }

    /**
     * 監査情報の取得要求を2回に分け、どちらも該当なしの場合は空の結果を返す
     */
    @IsTest
    static void testReadFieldAuditBatches() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Test.setMock(HttpCalloutMock.class, new AuditMock());
            List<Set<Id>> batches = new List<Set<Id>>{
                new Set<Id>{ (Id) ('00N' + '000000000001') },
                new Set<Id>{ (Id) ('00N' + '000000000002') }
            };
            Assert.isTrue(fields.readFieldAuditBatches(batches).isEmpty());
            Assert.areEqual(2, Limits.getCallouts());
            Test.stopTest();
        }
    }

    /**
     * オブジェクトエクスプローラー画面
     */
    private class AuditMock implements HttpCalloutMock {
        /**
         * 許可された Tooling クエリの照合
         * @param request 監査要求
         * @return 完了済みの模擬応答
         */
        public HttpResponse respond(HttpRequest request) {
            Assert.isTrue(request.getEndpoint().startsWith('callout:SalesforceApi/services/data/v68.0/tooling/query/'));
            String query = EncodingUtil.urlDecode(request.getEndpoint().substringAfter('?q='), 'UTF-8');
            Assert.isTrue(query.contains('FROM' + ' CustomField ' + 'WHERE' + ' Id IN'));
            Assert.isTrue(query.contains('CreatedById' + ', LastModifiedDate' + ', LastModifiedById'));
            HttpResponse response = new HttpResponse();
            response.setStatusCode(200);
            response.setBody('{"done":true,"records":[]}');
            return response;
        }
    }

    /**
     * SOAP 認証拒否と XML エラーの区別
     */
    @IsTest
    static void testUpdateFields1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Test.setMock(HttpCalloutMock.class, new AuthenticationMock());
            try {
                fields.updateFields(
                    new Map<String, Map<String, Object>>{
                        'Account.Name' => new Map<String, Object>{
                            'fullName' => 'Account.Name',
                            'businessStatus' => 'Active'
                        }
                    },
                    new Set<String>()
                );
                Assert.fail();
            } catch (SalesforceApiClient.RejectedUpdateException e) {
                Assert.isTrue(e.getMessage().contains('[OE-AUTH-401]'));
                Assert.isFalse(e.getMessage().contains('PRIVATE'));
            }
            Test.stopTest();
        }
    }

    /**
     * 組織照合と分類クエリの接続
     */
    @IsTest
    static void testReadClassifyData1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Test.setMock(HttpCalloutMock.class, new ResponseMock('classify'));
            Map<String, Map<String, Object>> rows = fields.readClassifyData('Account', new Set<String>{ 'Name' });
            Assert.areEqual('Account.Name', rows.get('Name').get('DurableId'));
            Test.stopTest();
        }
    }

    /**
     * カスタム項目の完全名をメタデータ応答から取得
     */
    @IsTest
    static void testReadCustomFields1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Test.setMock(HttpCalloutMock.class, new ResponseMock('customRead'));
            Assert.areEqual(
                'Account.Example__c',
                fields.readCustomFields(new Set<String>{ 'Account.Example__c' })
                    .get('Account.Example__c')
                    .get('FullName')
            );
            Test.setMock(HttpCalloutMock.class, new ResponseMock('customWrite'));
            Test.stopTest();
        }
    }

    /**
     * 更新対象と定義の不一致を送信前に検出
     */
    @IsTest
    static void testUpdateFields2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Test.setMock(HttpCalloutMock.class, new ResponseMock('customRead'));
            fields.readCustomFields(new Set<String>{ 'Account.Example__c' });
            Map<String, Object> metadata = new Map<String, Object>{
                'label' => '維持',
                'unused' => null,
                'nested' => new Map<String, Object>{ 'keep' => '値', 'empty' => null },
                'values' => new List<Object>{ new Map<String, Object>{ 'value' => 'x', 'empty' => null }, 'plain' },
                'businessStatus' => null
            };
            Test.setMock(HttpCalloutMock.class, new ResponseMock('customWrite'));
            fields.updateFields(
                new Map<String, Map<String, Object>>{ 'Account.Example__c' => metadata },
                new Set<String>{ 'Account.Example__c' }
            );
            Assert.isTrue(metadata.containsKey('unused'));
            Integer sent = Limits.getCallouts();
            try {
                fields.updateFields(
                    new Map<String, Map<String, Object>>{ 'Account.Example__c' => metadata },
                    new Set<String>{ 'Account.Example__c' }
                );
                Assert.fail();
            } catch (SalesforceApiClient.IntegrationException e) {
                Assert.isTrue(e.getMessage().contains('一致'));
            }
            Assert.areEqual(sent, Limits.getCallouts());
            Test.stopTest();
        }
    }

    /**
     * カスタム10項目の取得・更新は各1回で個別拒否を保持
     */
    @IsTest
    static void testUpdateFields3() {
        System.runAs(testAdminUser) {
            Set<String> names = new Set<String>();
            for (Integer i = 0; i < 10; i++) {
                names.add('Account.Field' + i + '__c');
            }
            Test.setMock(HttpCalloutMock.class, new BulkMock(names));
            Test.startTest();
            Map<String, Map<String, Object>> records = fields.readCustomFields(names);
            Map<String, Map<String, Object>> updates = new Map<String, Map<String, Object>>();
            for (String name : names) {
                Map<String, Object> metadata = (Map<String, Object>) records.get(name).get('Metadata');
                metadata.put('businessStatus', 'Active');
                updates.put(name, metadata);
            }
            Map<String, String> results = fields.updateFields(updates, names);
            Assert.areEqual(2, Limits.getCallouts());
            Test.stopTest();
            Assert.areEqual(names, results.keySet());
            Assert.isTrue(results.get('Account.Field0__c').contains('INVALID_FIELD'));
            Assert.areEqual('', results.get('Account.Field9__c'));
        }
    }

    /**
     * オブジェクトエクスプローラー画面
     */
    private class BulkMock implements HttpCalloutMock {
        private Set<String> names;

        /**
         * 読取・更新を許可する同じ対象を固定
         * @param names 最大10項目の完全名
         */
        BulkMock(Set<String> names) {
            this.names = names;
        }

        /**
         * 一括読取と部分拒否を伴う更新を再現
         * @param request 一括SOAP要求
         * @return 順序を反転した模擬応答
         */
        public HttpResponse respond(HttpRequest request) {
            String ns = 'http://soap.sforce.com/2006/04/metadata';
            String records = '';
            HttpResponse response = new HttpResponse();
            response.setStatusCode(200);
            if (request.getBody().contains('readMetadata')) {
                Assert.areEqual(this.names.size(), request.getBody().countMatches('<met:fullNames>'));
                for (String name : this.names) {
                    records =
                        '<records><fullName>' +
                        name +
                        '</fullName><label>' +
                        name +
                        '</label><type>Text</type></records>' +
                        records;
                }
                response.setBody(
                    '<env:Envelope xmlns:env="http://schemas.xmlsoap.org/soap/envelope/"><env:Body><readMetadataResponse xmlns="' +
                        ns +
                        '"><result>' +
                        records +
                        '</result></readMetadataResponse></env:Body></env:Envelope>'
                );
                return response;
            }
            Dom.Document doc = new Dom.Document();
            doc.load(request.getBody());
            Assert.areEqual(
                'false',
                doc.getRootElement()
                    .getChildElement('Header', 'http://schemas.xmlsoap.org/soap/envelope/')
                    .getChildElement('AllOrNoneHeader', ns)
                    .getChildElement('allOrNone', ns)
                    .getText()
            );
            List<Dom.XmlNode> fields = doc.getRootElement()
                .getChildElement('Body', 'http://schemas.xmlsoap.org/soap/envelope/')
                .getChildElement('updateMetadata', ns)
                .getChildElements();
            Assert.areEqual(this.names.size(), fields.size());
            Set<String> actual = new Set<String>();
            for (Dom.XmlNode field : fields) {
                String name = field.getChildElement('fullName', ns).getText();
                actual.add(name);
                Assert.areEqual(name, field.getChildElement('label', ns).getText());
                Assert.areEqual('Active', field.getChildElement('businessStatus', ns).getText());
                Boolean success = name != 'Account.Field0__c';
                records =
                    '<result><fullName>' +
                    name +
                    '</fullName><success>' +
                    success +
                    '</success>' +
                    (success ? '' : '<errors><statusCode>INVALID_FIELD</statusCode></errors>') +
                    '</result>' +
                    records;
            }
            Assert.areEqual(this.names, actual);
            response.setBody(
                '<env:Envelope xmlns:env="http://schemas.xmlsoap.org/soap/envelope/"><env:Body><updateMetadataResponse xmlns="' +
                    ns +
                    '">' +
                    records +
                    '</updateMetadataResponse></env:Body></env:Envelope>'
            );
            return response;
        }
    }

    /**
     * SOAP生成・HTTP・結果検証の接続
     */
    @IsTest
    static void testUpdateFields4() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Test.setMock(HttpCalloutMock.class, new ResponseMock('soap'));
            Map<String, String> result = fields.updateFields(
                new Map<String, Map<String, Object>>{
                    'Account.Name' => new Map<String, Object>{
                        'fullName' => 'Account.Name',
                        'businessStatus' => 'Active'
                    }
                },
                new Set<String>()
            );
            Assert.areEqual('', result.get('Account.Name'));
            Test.stopTest();
        }
    }

    /**
     * 不正なカスタム項目の応答を拒否
     */
    @IsTest
    static void testReadCustomFields2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            for (String target : new List<String>{ 'Account/Name', 'Account.Name/invalid', 'Account.Name/' }) {
                try {
                    fields.readCustomFields(new Set<String>{ target });
                    Assert.fail();
                } catch (SalesforceApiClient.IntegrationException e) {
                    Assert.isTrue(e.getMessage().contains('不正'));
                }
            }
            Test.stopTest();
        }
    }

    /**
     * 分類取得条件の不足と上限超過を通信前に拒否
     */
    @IsTest
    static void testReadClassifyData2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 分類取得の件数制限と入力形式を検証
            try {
                fields.readClassifyData('Account', new Set<String>());
                Assert.fail();
            } catch (SalesforceApiClient.IntegrationException e) {
                Assert.isTrue(e.getMessage().contains('1～10'));
            }
            try {
                fields.readClassifyData('Account', new Set<String>{ 'Name/invalid' });
                Assert.fail();
            } catch (SalesforceApiClient.IntegrationException e) {
                Assert.isTrue(e.getMessage().contains('不正'));
            }
            Assert.areEqual(0, Limits.getCallouts());

            // 対象名・項目の欠落時の送信抑止
            for (String objectName : new List<String>{ null, '', '   ' }) {
                try {
                    fields.readClassifyData(objectName, new Set<String>{ 'Name' });
                    Assert.fail();
                } catch (SalesforceApiClient.IntegrationException e) {
                    Assert.isTrue(e.getMessage().contains('分類'));
                }
            }
            try {
                fields.readClassifyData('Account', null);
                Assert.fail();
            } catch (SalesforceApiClient.IntegrationException e) {
                Assert.isTrue(e.getMessage().contains('分類'));
            }
            for (String fieldName : new List<String>{ null, '', '   ' }) {
                try {
                    fields.readClassifyData('Account', new Set<String>{ fieldName });
                    Assert.fail();
                } catch (SalesforceApiClient.IntegrationException e) {
                    Assert.isTrue(e.getMessage().contains('識別子'));
                }
            }
            Assert.areEqual(0, Limits.getCallouts());
            Test.stopTest();
        }
    }

    /**
     * オブジェクトエクスプローラー画面
     */
    private class AuthenticationMock implements HttpCalloutMock {
        /**
         * 認証拒否を返却
         * @param request 標準分類のSOAP要求
         * @return HTTP 401
         */
        public HttpResponse respond(HttpRequest request) {
            HttpResponse result = new HttpResponse();
            result.setStatusCode(401);
            result.setBody('PRIVATE_VALUE');
            return result;
        }
    }

    /**
     * オブジェクトエクスプローラー画面
     */
    private class ResponseMock implements HttpCalloutMock {
        private String scenario;

        /**
         * 通信契約の検証ケースを選択
         * @param scenario 再現する応答種別
         */
        ResponseMock(String scenario) {
            this.scenario = scenario;
        }

        /**
         * HTTP 要求の照合と模擬応答
         * @param request 検証対象のHTTP要求
         * @return 模擬応答
         */
        public HttpResponse respond(HttpRequest request) {
            Assert.isTrue(request.getEndpoint().startsWith('callout:SalesforceApi/'));
            HttpResponse response = new HttpResponse();
            response.setStatusCode(200);
            if (new Set<String>{ 'classify', 'customRead' }.contains(this.scenario)) {
                respondRead(request, response);
            } else {
                respondWrite(request, response);
            }
            return response;
        }

        /**
         * 読み取り要求の対象と応答を確認
         * @param request 検証対象の要求
         * @param response 返却する模擬応答
         */
        private void respondRead(HttpRequest request, HttpResponse response) {
            if (this.scenario == 'classify') {
                String query = EncodingUtil.urlDecode(request.getEndpoint().substringAfter('?q='), 'UTF-8');
                Assert.isTrue(query.contains('EntityDefinition.QualifiedApiName = \'Account\''));
                Assert.isTrue(query.contains('QualifiedApiName IN (\'Name\')'));
                response.setBody(
                    JSON.serialize(new Map<String, Object>{
                        'done' => true,
                        'records' => new List<Object>{ classifyRow() }
                    })
                );
            } else if (this.scenario == 'customRead') {
                Assert.areEqual('POST', request.getMethod());
                Assert.isTrue(request.getBody().contains('readMetadata'));
                response.setBody(
                    '<env:Envelope xmlns:env="http://schemas.xmlsoap.org/soap/envelope/"><env:Body>' +
                        '<readMetadataResponse xmlns="http://soap.sforce.com/2006/04/metadata"><result><records>' +
                        '<fullName>Account.Example__c</fullName><description>保持する説明</description><label>維持</label>' +
                        '<type>Text</type></records></result></readMetadataResponse></env:Body></env:Envelope>'
                );
            }
        }

        /**
         * 更新要求と失敗応答を確認
         * @param request 検証対象の要求
         * @param response 返却する模擬応答
         */
        private void respondWrite(HttpRequest request, HttpResponse response) {
            if (this.scenario == 'customWrite') {
                Assert.areEqual('POST', request.getMethod());
                Dom.Document document = new Dom.Document();
                document.load(request.getBody());
                String ns = 'http://soap.sforce.com/2006/04/metadata';
                Dom.XmlNode field = document.getRootElement()
                    .getChildElement('Body', 'http://schemas.xmlsoap.org/soap/envelope/')
                    .getChildElement('updateMetadata', ns)
                    .getChildElements()[0];
                Assert.areEqual('維持', field.getChildElement('label', ns).getText());
                Assert.areEqual('保持する説明', field.getChildElement('description', ns).getText());
                Assert.isNull(field.getChildElement('nested', ns));
                Assert.isTrue(String.isBlank(field.getChildElement('businessStatus', ns).getText()));
                response.setBody(
                    '<env:Envelope xmlns:env="http://schemas.xmlsoap.org/soap/envelope/"><env:Body>' +
                        '<updateMetadataResponse xmlns="http://soap.sforce.com/2006/04/metadata"><result>' +
                        '<fullName>Account.Example__c</fullName><success>true</success></result>' +
                        '</updateMetadataResponse></env:Body></env:Envelope>'
                );
            } else if (this.scenario == 'soap') {
                Assert.areEqual('POST', request.getMethod());
                Assert.areEqual('updateMetadata', request.getHeader('SOAPAction'));
                Assert.areEqual('text/xml; charset=UTF-8', request.getHeader('Content-Type'));
                Assert.isTrue(request.getBody().contains('<met:fullName>Account.Name</met:fullName>'));
                response.setBody(
                    '<env:Envelope xmlns:env="http://schemas.xmlsoap.org/soap/envelope/"><env:Body>' +
                        '<updateMetadataResponse xmlns="http://soap.sforce.com/2006/04/metadata"><result>' +
                        '<fullName>Account.Name</fullName><success>true</success></result></updateMetadataResponse>' +
                        '</env:Body></env:Envelope>'
                );
            } else {
                Assert.fail();
            }
        }
    }

    /**
     * 更新Mapやカスタム項目集合が欠落した場合に拒否
     */
    @IsTest
    static void testUpdateFields5() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                fields.updateFields(null, new Set<String>());
                Assert.fail();
            } catch (SalesforceApiClient.IntegrationException e) {
                Assert.isTrue(e.getMessage().contains('定義'));
            }
            try {
                fields.updateFields(new Map<String, Map<String, Object>>(), null);
                Assert.fail();
            } catch (SalesforceApiClient.IntegrationException e) {
                Assert.isTrue(e.getMessage().contains('定義'));
            }
            Assert.areEqual(0, Limits.getCallouts());
            Test.stopTest();
        }
    }

    /**
     * 分類の模擬応答の必須属性
     * @return 未設定の分類応答
     */
    private static Map<String, Object> classifyRow() {
        return new Map<String, Object>{
            'DurableId' => 'Account.Name',
            'QualifiedApiName' => 'Name',
            'ComplianceGroup' => null,
            'SecurityClassification' => null,
            'BusinessStatus' => null,
            'BusinessOwnerId' => null
        };
    }
}