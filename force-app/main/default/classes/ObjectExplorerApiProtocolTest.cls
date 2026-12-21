/**
 * オブジェクトエクスプローラー画面
 */
@IsTest
private with sharing class ObjectExplorerApiProtocolTest {
    private static ObjectExplorerApiProtocol.CustomFieldCodec customCodec =
        new ObjectExplorerApiProtocol.CustomFieldCodec();
    private static ObjectExplorerApiProtocol.RecordReader reader = new ObjectExplorerApiProtocol.RecordReader();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    private static MetadataMessages metadata = new MetadataMessages();

    /**
     * ネイティブ分類の未設定・所有者・識別子を通信せず保持
     */
    @IsTest
    static void testCreateFieldRows() {
        System.runAs(testAdminUser) {
            FieldDefinition definition = (FieldDefinition) JSON.deserialize(
                '{"QualifiedApiName":"Name","DurableId":"Account.Name","ComplianceGroup":"PII;HIPAA",' +
                    '"SecurityClassification":"Public","BusinessStatus":null,"BusinessOwnerId":"' +
                    testAdminUser.Id +
                    '"}',
                FieldDefinition.class
            );
            Test.startTest();
            Map<String, Map<String, Object>> rows = reader.createFieldRows(new List<FieldDefinition>{ definition });
            Assert.areEqual(new Set<String>{ 'Name' }, rows.keySet());
            Assert.areEqual('Account.Name', rows.get('Name').get('DurableId'));
            Assert.areEqual('PII;HIPAA', rows.get('Name').get('ComplianceGroup'));
            Assert.areEqual('Public', rows.get('Name').get('SecurityClassification'));
            Assert.areEqual(null, rows.get('Name').get('BusinessStatus'));
            Assert.areEqual(String.valueOf(testAdminUser.Id), rows.get('Name').get('BusinessOwnerId'));
            Assert.areEqual(0, Limits.getCallouts());
            Test.stopTest();
        }
    }

    /**
     * 未完了・属性欠落・重複した分類応答を拒否
     */
    @IsTest
    static void testReadClassifyData() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Map<String, Object> row = classifyRow();
            Map<String, Object> response = new Map<String, Object>{
                'done' => false,
                'records' => new List<Object>{ row }
            };
            Set<String> requested = new Set<String>{ 'Name' };
            assertInvalidClassification(response, requested, '不足');

            response.put('done', true);
            row.remove('BusinessOwnerId');
            assertInvalidClassification(response, requested, '属性');

            response.put('records', new List<Object>{ classifyRow(), classifyRow() });
            assertInvalidClassification(response, new Set<String>{ 'Name', 'Phone' }, '一致');

            for (
                Map<String, Object> invalid : new List<Map<String, Object>>{
                    null,
                    new Map<String, Object>{ 'done' => true, 'records' => null },
                    new Map<String, Object>{ 'done' => true, 'records' => new List<Object>{ null } }
                }
            ) {
                assertInvalidClassification(invalid, requested, '分類');
            }
            for (String missing : new List<String>{ null, '', '   ' }) {
                Map<String, Object> invalidRow = classifyRow();
                invalidRow.put('DurableId', missing);
                response.put('records', new List<Object>{ invalidRow });
                assertInvalidClassification(response, requested, '属性');
            }

            Map<String, Object> record = classifyRow();
            Map<String, Map<String, Object>> rows = reader.readClassifyData(
                new Map<String, Object>{ 'done' => true, 'records' => new List<Object>{ record } },
                new Set<String>{ 'Name' }
            );

            Assert.areEqual(record, rows.get('Name'));
            Test.stopTest();
        }
    }

    /**
     * 分類更新時に項目定義を保持し、不正な更新要求を拒否
     */
    @IsTest
    static void testCreateUpdateRequest() {
        System.runAs(testAdminUser) {
            Test.startTest();
            verifyLookupDefinition();

            // 数式などの既存定義を維持して分類更新を要求
            // 繰返し要素・数式・名前空間属性を保持して分類解除
            String formulaDefinition =
                '<fullName>Account.Probe__c</fullName><formula>Amount__c * 2</formula><label>値</label>' +
                '<securityClassification>Public</securityClassification><type>Picklist</type><valueSet>' +
                '<restricted>true</restricted><valueSetDefinition><sorted>false</sorted><value>' +
                '<fullName>A</fullName><default>true</default></value><value><fullName>B</fullName>' +
                '<default>false</default></value></valueSetDefinition></valueSet>' +
                '<writeRequiresMasterRead xsi:nil="true"/>';

            Dom.XmlNode formulaSource = metadata.readDefinition(
                metadata.customResponse(formulaDefinition),
                'Account.Probe__c'
            );
            Dom.XmlNode formulaField = metadata.customRequestField(
                metadata.createCustomRequest('Account.Probe__c', formulaSource, new Map<String, Object>())
            );

            String formulaNs = 'http://soap.sforce.com/2006/04/metadata';
            Assert.areEqual('Amount__c * 2', formulaField.getChildElement('formula', formulaNs).getText());
            Assert.isTrue(String.isBlank(formulaField.getChildElement('securityClassification', formulaNs).getText()));
            List<Dom.XmlNode> values = formulaField.getChildElement('valueSet', formulaNs)
                .getChildElement('valueSetDefinition', formulaNs)
                .getChildElements();
            Assert.areEqual(3, values.size());
            Assert.areEqual('B', values[2].getChildElement('fullName', formulaNs).getText());
            Assert.areEqual(
                'true',
                formulaField.getChildElement('writeRequiresMasterRead', formulaNs).getAttributeValue(
                    'nil',
                    'http://www.w3.org/2001/XMLSchema-instance'
                )
            );

            // 標準項目の分類を安全なSOAP要求へ変換
            Map<String, Map<String, Object>> fields = new Map<String, Map<String, Object>>{
                'Account.Name' => new Map<String, Object>{ 'fullName' => 'Account.Name', 'businessStatus' => 'Active' }
            };

            String formulaXml = customCodec.createUpdateRequest(fields, new Map<String, Dom.XmlNode>());

            Assert.isTrue(formulaXml.contains('Account.Name'));
            Assert.isTrue(formulaXml.contains('Active'));

            // 更新要求を作成する前に対象の一致と必須値を検証
            try {
                metadata.createCustomRequest('Account.Probe__c', null, new Map<String, Object>());
                Assert.fail();
            } catch (SalesforceApiClient.IntegrationException e) {
                Assert.isTrue(e.getMessage().contains('一致'));
            }

            List<Map<String, Map<String, Object>>> invalidFields = new List<Map<String, Map<String, Object>>>{
                null,
                new Map<String, Map<String, Object>>{ 'Account.Name' => null },
                new Map<String, Map<String, Object>>()
            };
            List<String> expectedReasons = new List<String>{ '定義', '定義', '1～10' };
            for (Integer index = 0; index < invalidFields.size(); index++) {
                try {
                    customCodec.createUpdateRequest(invalidFields[index], new Map<String, Dom.XmlNode>());
                    Assert.fail();
                } catch (SalesforceApiClient.IntegrationException e) {
                    Assert.isTrue(e.getMessage().contains(expectedReasons[index]));
                }
            }
            Test.stopTest();
        }
    }

    /**
     * メタデータ応答の項目定義を取得し、異常応答と欠落・重複を拒否
     */
    @IsTest
    static void testReadCustomDefinitions() {
        System.runAs(testAdminUser) {
            Test.startTest();
            verifyFieldDefinition();

            // 定義取得時の SOAP Fault の分類
            HttpResponse raw = metadata.customResponse('');
            raw.setStatusCode(500);
            raw.setBody(
                '<env:Envelope xmlns:env="http://schemas.xmlsoap.org/soap/envelope/"><env:Body><env:Fault>' +
                    '<faultstring>PRIVATE_VALUE</faultstring></env:Fault></env:Body></env:Envelope>'
            );
            try {
                metadata.readDefinition(raw, 'Account.Probe__c');
                Assert.fail();
            } catch (SalesforceApiClient.IntegrationException e) {
                Assert.areEqual(
                    'Metadata APIの項目定義を取得できませんでした。最新状態を再取得してください。',
                    e.getMessage()
                );
            }
            HttpResponse rejected = metadata.customResponse('<fullName>Account.Probe__c</fullName><type>Text</type>');
            rejected.setStatusCode(403);
            try {
                metadata.readDefinition(rejected, 'Account.Probe__c');
                Assert.fail();
            } catch (SalesforceApiClient.IntegrationException e) {
                Assert.isTrue(e.getMessage().contains('取得できません'));
            }

            // 読み取れないカスタム項目定義を例外として通知
            for (
                String value : new List<String>{
                    '',
                    '<fullName>Account.Other__c</fullName><type>Text</type>',
                    '<fullName>Account.Probe__c</fullName>'
                }
            ) {
                try {
                    metadata.readDefinition(metadata.customResponse(value), 'Account.Probe__c');
                    Assert.fail();
                } catch (SalesforceApiClient.IntegrationException e) {
                    Assert.isTrue(String.isNotBlank(e.getMessage()));
                }
            }

            // 定義の欠落と同じ定義の重複を拒否
            for (
                List<String> names : new List<List<String>>{
                    new List<String>{ 'Account.A__c' },
                    new List<String>{ 'Account.A__c', 'Account.A__c' }
                }
            ) {
                try {
                    customCodec.readCustomDefinitions(metadata.batchResponse(names), new Set<String>{
                        'Account.A__c',
                        'Account.B__c'
                    });
                    Assert.fail();
                } catch (SalesforceApiClient.IntegrationException e) {
                    Assert.isTrue(
                        new Set<String>{
                            'Metadata APIの項目定義に不足があります。',
                            '取得したカスタム項目定義が一致しません。'
                        }.contains(e.getMessage())
                    );
                }
            }
            Test.stopTest();
        }
    }

    /**
     * 不正なカスタム項目定義の追加を拒否
     */
    @IsTest
    static void testAppendCustomDefinition() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                customCodec.appendCustomDefinition(null, null, null);
                Assert.fail();
            } catch (SalesforceApiClient.IntegrationException e) {
                Assert.isTrue(e.getMessage().contains('定義'));
            }
            Test.stopTest();
        }
    }

    /**
     * 最大10項目を一括取得し逆順の応答も完全名で照合
     */
    @IsTest
    static void testCreateReadRequest() {
        System.runAs(testAdminUser) {
            Set<String> names = new Set<String>();
            for (Integer i = 0; i < 10; i++) {
                String name = 'Account.Field' + i + '__c';
                names.add(name);
            }
            Test.startTest();
            String request = customCodec.createReadRequest(names);

            Set<String> tooMany = names.clone();
            tooMany.add('Account.Field10__c');
            for (Set<String> invalidNames : new List<Set<String>>{ null, new Set<String>(), tooMany }) {
                try {
                    customCodec.createReadRequest(invalidNames);
                    Assert.fail();
                } catch (SalesforceApiClient.IntegrationException e) {
                    Assert.isTrue(e.getMessage().contains('1～10'));
                }
            }
            Test.stopTest();
            Assert.areEqual(10, request.countMatches('<met:fullNames>'));
        }
    }

    /**
     * 標準項目の分類を安全なSOAP要求へ変換
     */
    @IsTest
    static void testGetSafeSaveMessage() {
        System.runAs(testAdminUser) {
            Test.startTest();
            String safeMessage = ObjectExplorerApiProtocol.getSafeSaveMessage(new QueryException('PRIVATE'));
            Test.stopTest();
            Assert.areEqual('項目の保存に失敗しました。編集内容と権限を確認してください。', safeMessage);
        }
    }

    /**
     * 送信後の未確認と明示拒否を区別
     */
    @IsTest
    static void testGetSaveStage() {
        System.runAs(testAdminUser) {
            Test.startTest();
            ObjectExplorerApiProtocol.SaveState state = new ObjectExplorerApiProtocol.SaveState();
            state.sent = true;
            Assert.isTrue(ObjectExplorerApiProtocol.getSaveStage(state).startsWith('[OE-SAVE-UNCONFIRMED]'));
            state.rejected = true;
            Assert.isTrue(ObjectExplorerApiProtocol.getSaveStage(state).startsWith('[OE-SAVE-REJECTED]'));
            Test.stopTest();
        }
    }

    /**
     * 検索条件の真偽値・複合定義と説明を分類更新から保護
     */
    private static void verifyLookupDefinition() {
        String definition =
            '<fullName>Account.Probe__c</fullName><businessStatus>Hidden</businessStatus>' +
            '<description>説明 &amp; 値</description><inlineHelpText>{!input}</inlineHelpText>' +
            '<label>参照</label><lookupFilter><active>true</active><filterItems><field>User.IsActive</field>' +
            '<operation>equals</operation><value>True</value></filterItems><isOptional>false</isOptional>' +
            '</lookupFilter><referenceTo>User</referenceTo><relationshipName>Probes</relationshipName>' +
            '<type>Lookup</type>';
        Dom.XmlNode source = metadata.readDefinition(metadata.customResponse(definition), 'Account.Probe__c');
        String xml = metadata.createCustomRequest('Account.Probe__c', source, new Map<String, Object>{
            'businessStatus' => 'Active',
            'complianceGroup' => 'PII;GDPR'
        });
        Dom.XmlNode field = metadata.customRequestField(xml);
        String ns = 'http://soap.sforce.com/2006/04/metadata';
        Assert.areEqual('Active', field.getChildElement('businessStatus', ns).getText());
        Assert.areEqual('説明 & 値', field.getChildElement('description', ns).getText());
        Assert.areEqual('{!input}', field.getChildElement('inlineHelpText', ns).getText());
        Assert.isFalse(xml.contains('{!input}'));
        Dom.XmlNode filter = field.getChildElement('lookupFilter', ns);
        Assert.areEqual('true', filter.getChildElement('active', ns).getText());
        Assert.areEqual('false', filter.getChildElement('isOptional', ns).getText());
        Assert.areEqual(
            'User.IsActive',
            filter.getChildElement('filterItems', ns).getChildElement('field', ns).getText()
        );
        Assert.areEqual('User', field.getChildElement('referenceTo', ns).getText());
        Assert.areEqual('PII;GDPR', field.getChildElement('complianceGroup', ns).getText());
    }

    /**
     * 分類更新前に検索条件と説明を含むカスタム項目定義を読み込む
     */
    private static void verifyFieldDefinition() {
        // 検索条件の真偽値・複合定義と説明を分類更新から保護
        String definition =
            '<fullName>Account.Probe__c</fullName><businessStatus>Hidden</businessStatus>' +
            '<description>説明 &amp; 値</description><inlineHelpText>{!input}</inlineHelpText>' +
            '<label>参照</label><lookupFilter><active>true</active><filterItems><field>User.IsActive</field>' +
            '<operation>equals</operation><value>True</value></filterItems><isOptional>false</isOptional>' +
            '</lookupFilter><referenceTo>User</referenceTo><relationshipName>Probes</relationshipName>' +
            '<type>Lookup</type>';

        Dom.XmlNode source = metadata.readDefinition(metadata.customResponse(definition), 'Account.Probe__c');

        String ns = 'http://soap.sforce.com/2006/04/metadata';
        Assert.areEqual('Hidden', source.getChildElement('businessStatus', ns).getText());

        // 最大10項目を一括取得し逆順の応答も完全名で照合
        Set<String> names = new Set<String>();
        List<String> reversed = new List<String>();
        for (Integer i = 0; i < 10; i++) {
            String name = 'Account.Field' + i + '__c';
            names.add(name);
            reversed.add('Account.Field' + (9 - i) + '__c');
        }

        Map<String, Dom.XmlNode> definitions = customCodec.readCustomDefinitions(
            metadata.batchResponse(reversed),
            names
        );

        Assert.areEqual(names, definitions.keySet());
        for (String name : names) {
            Assert.areEqual(
                name,
                definitions.get(name).getChildElement('label', 'http://soap.sforce.com/2006/04/metadata').getText()
            );
        }
    }

    /**
     * 分類情報の不正な応答を理由ごとに拒否することを確認
     * @param response 検証するAPI応答
     * @param requested 要求した項目名
     * @param reason 例外本文に含まれる拒否理由
     */
    private static void assertInvalidClassification(
        Map<String, Object> response,
        Set<String> requested,
        String reason
    ) {
        try {
            reader.readClassifyData(response, requested);
            Assert.fail();
        } catch (SalesforceApiClient.IntegrationException e) {
            Assert.isTrue(e.getMessage().contains(reason));
        }
    }

    /**
     * オブジェクトエクスプローラー画面
     */
    private class MetadataMessages {
        /**
         * 項目定義読取の模擬SOAP応答
         * @param definition 項目定義XML
         * @return 一項目だけの応答
         */
        private HttpResponse customResponse(String definition) {
            HttpResponse response = new HttpResponse();
            response.setStatusCode(200);
            response.setBody(
                '<env:Envelope xmlns:env="http://schemas.xmlsoap.org/soap/envelope/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">' +
                    '<env:Body><readMetadataResponse xmlns="http://soap.sforce.com/2006/04/metadata"><result>' +
                    '<records>' +
                    definition +
                    '</records></result></readMetadataResponse></env:Body></env:Envelope>'
            );
            return response;
        }

        /**
         * 生成要求をXMLとして再解析して更新定義を取得
         * @param xml 更新要求
         * @return 要求内の一項目
         */
        private Dom.XmlNode customRequestField(String xml) {
            Dom.Document doc = new Dom.Document();
            doc.load(xml);
            return doc.getRootElement()
                .getChildElement('Body', 'http://schemas.xmlsoap.org/soap/envelope/')
                .getChildElement('updateMetadata', 'http://soap.sforce.com/2006/04/metadata')
                .getChildElements()[0];
        }

        /**
         * 単一の模擬応答を一括読取の契約で取得
         * @param response 検証する応答
         * @param name 同じ項目完全名
         * @return 照合済み定義
         */
        private Dom.XmlNode readDefinition(HttpResponse response, String name) {
            return customCodec.readCustomDefinitions(response, new Set<String>{ name }).get(name);
        }

        /**
         * 単一のカスタム定義を一括更新へ渡す
         * @param name 項目完全名
         * @param definition 取得済み定義
         * @param classification 分類属性
         * @return 一括更新XML
         */
        private String createCustomRequest(String name, Dom.XmlNode definition, Map<String, Object> classification) {
            return customCodec.createUpdateRequest(
                new Map<String, Map<String, Object>>{ name => classification },
                new Map<String, Dom.XmlNode>{ name => definition }
            );
        }

        /**
         * 任意順序の定義応答を作成
         * @param names 応答へ含める完全名の順序
         * @return 一括読取の模擬応答
         */
        private HttpResponse batchResponse(List<String> names) {
            HttpResponse response = new HttpResponse();
            response.setStatusCode(200);
            String records = '';
            for (String name : names) {
                records +=
                    '<records><fullName>' + name + '</fullName><label>' + name + '</label><type>Text</type></records>';
            }
            response.setBody(
                '<env:Envelope xmlns:env="http://schemas.xmlsoap.org/soap/envelope/"><env:Body>' +
                    '<readMetadataResponse xmlns="http://soap.sforce.com/2006/04/metadata"><result>' +
                    records +
                    '</result></readMetadataResponse></env:Body></env:Envelope>'
            );
            return response;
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