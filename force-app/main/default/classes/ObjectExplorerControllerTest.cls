/**
 * オブジェクトエクスプローラー画面
 */
@IsTest
private with sharing class ObjectExplorerControllerTest {
    private static ObjectExplorerSelector selector = new ObjectExplorerSelector();

    private static ObjectExplorerApiProtocol.RecordReader recordReader = new ObjectExplorerApiProtocol.RecordReader();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    private static FieldDefinitions fieldDefinitions = new FieldDefinitions();

    /**
     * 分類要求の変更状態
     */
    public enum ChangeMode {
        UNCHANGED,
        CHANGE_STATUS
    }

    /**
     * 不正JSONを更新前に拒否し公開エラーへ変換
     */
    @IsTest
    static void testSaveClassifyData1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.areEqual('保存要求の検証：変更内容が不正です。配列で指定してください。', rejectedSaveMessage('{'));
            Assert.areEqual(0, Limits.getCallouts());
            Assert.areEqual(0, Limits.getDmlStatements());
            Test.stopTest();
        }
    }

    /**
     * 保存後のHTTP失敗でも確定済みの項目別拒否を維持
     */
    @IsTest
    static void testSaveClassifyData2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            String message = assertVerificationFailure(503, 'PRIVATE_RESPONSE');
            Assert.isTrue(message.contains('保存結果の再取得・照合：'));
            Assert.isTrue(message.contains('[OE-API-HTTP-503]'));
            Test.stopTest();
        }
    }

    /**
     * 保存後の不正な応答型を安全な確認不能として通知
     */
    @IsTest
    static void testSaveClassifyData3() {
        System.runAs(testAdminUser) {
            Test.startTest();
            String message = assertVerificationFailure(200, '{"done":true,"records":"PRIVATE_RESPONSE"}');
            Assert.isTrue(message.contains('保存結果の再取得・照合：分類の取得結果に不足があります。'));
            Test.stopTest();
        }
    }

    /**
     * カスタム項目の監査情報を項目名と日時に対応付ける
     */
    @IsTest
    static void testReadFieldAudit1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Id fieldId = new List<Id>(auditTargets().keySet())[0];
            Map<String, Object> row = new Map<String, Object>{
                'Id' => fieldId,
                'CreatedDate' => '2026-01-01T00:00:00.000Z',
                'LastModifiedDate' => '2026-01-02T00:00:00.000Z',
                'CreatedById' => testAdminUser.Id,
                'LastModifiedById' => testAdminUser.Id
            };
            AuditMock mock = new AuditMock();
            mock.responses.add(
                httpResponse(
                    200,
                    JSON.serialize(new Map<String, Object>{ 'done' => true, 'records' => new List<Object>{ row } })
                )
            );
            Test.setMock(HttpCalloutMock.class, mock);
            Map<String, Object> result = (Map<String, Object>) JSON.deserializeUntyped(
                JSON.serialize(ObjectExplorerController.readFieldAudit(auditTargets()))
            );
            Assert.isTrue(result.containsKey('Example1__c'));
            Map<String, Object> field = (Map<String, Object>) result.get('Example1__c');
            Assert.areEqual('2026-01-01T00:00:00.000Z', field.get('createdDate'));
            Assert.areEqual(String.valueOf(testAdminUser.Id), field.get('createdById'));
            Assert.areEqual(3, mock.requests.size());
            Assert.isTrue(
                EncodingUtil.urlDecode(mock.requests[2].getEndpoint(), 'UTF-8').contains(String.valueOf(fieldId))
            );
            Test.stopTest();
        }
    }

    /**
     * 監査対象のない組織情報では通信せず空の結果を返す
     */
    @IsTest
    static void testGetFieldAudit() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Integer beforeCalls = Limits.getCallouts();
            Assert.isTrue(
                ((Map<String, Object>) JSON.deserializeUntyped(
                    JSON.serialize(ObjectExplorerController.getFieldAudit('Organization'))
                )).isEmpty()
            );
            Assert.areEqual(beforeCalls, Limits.getCallouts());
            Test.stopTest();
        }
    }

    /**
     * 監査 API の失敗箇所の通知と応答本文の非公開
     */
    @IsTest
    static void testReadFieldAudit2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 接続先組織の確認とTooling照会のどちらで失敗したかを公開メッセージで区別する
            assertAuditFailure(new List<HttpResponse>{ null }, 'API接続・本人確認：[OE-API-CONNECTION]');
            assertAuditFailure(
                new List<HttpResponse>{ httpResponse(401, 'PRIVATE_RESPONSE') },
                'API接続・本人確認：[OE-AUTH-401]'
            );
            assertAuditFailure(
                new List<HttpResponse>{ httpResponse(200, '{}'), httpResponse(200, '{}') },
                'API接続・本人確認：[OE-IDENTITY-MISMATCH]'
            );
            assertAuditFailure(
                new List<HttpResponse>{
                    httpResponse(200, '{}'),
                    identityResponse(),
                    httpResponse(403, 'PRIVATE_RESPONSE')
                },
                '項目の作成・更新情報のAPI取得：[OE-API-HTTP-403]'
            );
            assertAuditFailure(
                new List<HttpResponse>{
                    httpResponse(200, '{}'),
                    identityResponse(),
                    httpResponse(200, '{"done":false,"records":[]}')
                },
                '項目の作成・更新情報のAPI取得：項目の作成・更新情報をすべて取得できませんでした。もう一度お試しください。'
            );
            assertAuditFailure(
                new List<HttpResponse>{
                    httpResponse(200, '{}'),
                    identityResponse(),
                    httpResponse(200, 'PRIVATE_RESPONSE')
                },
                '項目の作成・更新情報のAPI取得：[OE-API-RESPONSE]'
            );
            Assert.areEqual(13, Limits.getCallouts());
            Test.stopTest();
        }
    }

    /**
     * 取引先のAPI名と関連情報を画面に返す
     */
    @IsTest
    static void testGetObjectInfo() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Map<String, Object> structure = (Map<String, Object>) JSON.deserializeUntyped(
                JSON.serialize(ObjectExplorerController.getObjectInfo('Account', 'classify'))
            );
            Assert.areEqual('Account', structure.get('apiName'));
            Assert.isTrue(((List<Object>) structure.get('relations')).isEmpty());
            Assert.isFalse(((List<Object>) structure.get('fields')).isEmpty());
            Test.stopTest();
        }
    }

    /**
     * オブジェクト検索で一致する候補を返す
     */
    @IsTest
    static void testSearchObjects() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.isFalse(
                ((List<Object>) JSON.deserializeUntyped(
                    JSON.serialize(ObjectExplorerController.searchObjects('Account'))
                )).isEmpty()
            );
            Test.stopTest();
        }
    }

    /**
     * 分類一覧の行を項目名で参照できる形で返す
     */
    @IsTest
    static void testGetClassifyData() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Map<String, Object> classified = (Map<String, Object>) JSON.deserializeUntyped(
                JSON.serialize(ObjectExplorerController.getClassifyData('Account'))
            );
            Assert.isTrue(((Map<String, Object>) classified.get('rows')).containsKey('Name'));
            Assert.isTrue(((Map<String, Object>) classified.get('options')).containsKey('BusinessStatus'));
            Assert.areEqual(0, Limits.getCallouts());
            Test.stopTest();
        }
    }

    /**
     * 所有者IDを解決し、不正な入力では解析の詳細を非公開にする
     */
    @IsTest
    static void testResolveClassifyOwners() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 指定したユーザーIDを分類所有者に解決
            Map<String, Object> owners = (Map<String, Object>) JSON.deserializeUntyped(
                JSON.serialize(
                    ObjectExplorerController.resolveClassifyOwners(JSON.serialize(new List<Id>{ testAdminUser.Id }))
                )
            );
            Assert.isTrue(owners.containsKey(String.valueOf(testAdminUser.Id)));

            // 入力構文エラーの解析詳細の非公開
            try {
                ObjectExplorerController.resolveClassifyOwners('{');
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.areEqual('CSVの所有者ID要求が不正です。配列で指定してください。', e.getMessage());
            }
            Test.stopTest();
        }
    }

    /**
     * 所有者の検索語が未指定なら通信せず空の候補を返す
     */
    @IsTest
    static void testSearchClassifyOwners() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.isTrue(
                ((List<Object>) JSON.deserializeUntyped(
                    JSON.serialize(ObjectExplorerController.searchClassifyOwners(null))
                )).isEmpty()
            );
            Assert.areEqual(0, Limits.getCallouts());
            Test.stopTest();
        }
    }

    /**
     * 画面を経由しない保存でも別ユーザーの接続を拒否
     */
    @IsTest
    static void testSaveClassifyData4() {
        System.runAs(testAdminUser) {
            AuditMock mock = new AuditMock();
            mock.responses[1] = httpResponse(
                200,
                JSON.serialize(new Map<String, String>{
                    'organization_id' => UserInfo.getOrganizationId(),
                    'user_id' => 'PRIVATE_USER'
                })
            );
            Test.setMock(HttpCalloutMock.class, mock);
            Test.startTest();
            String message = rejectedSaveMessage(changes(new List<String>{ 'Name' }, ChangeMode.CHANGE_STATUS));
            Assert.isFalse(message.contains('PRIVATE_USER'));
            Test.stopTest();
            Assert.areEqual(2, mock.requests.size());
            Assert.isTrue(mock.requests[0].getEndpoint().endsWith('/services/data/v68.0/'));
            Assert.isTrue(mock.requests[1].getEndpoint().endsWith('/services/oauth2/userinfo'));
        }
    }

    /**
     * 標準項目の保存と再取得の接続
     */
    @IsTest
    static void testSaveClassifyData5() {
        System.runAs(testAdminUser) {
            Test.startTest();
            SaveMock mock = new SaveMock('Account', new Set<String>{ 'Name' }, 'success');
            Test.setMock(HttpCalloutMock.class, mock);
            List<Object> results = ObjectExplorerController.saveClassifyData(
                'Account',
                changes(new List<String>{ 'Name' }, ChangeMode.CHANGE_STATUS)
            );
            Map<String, Object> result = (Map<String, Object>) results[0];
            Assert.areEqual(true, result.get('success'));
            Assert.areEqual('Name', result.get('apiName'));
            Assert.areEqual(1, mock.writes);
            Assert.areEqual(1, mock.reads);
            Assert.areEqual(4, Limits.getCallouts());
            Test.stopTest();
        }
    }

    /**
     * 標準・カスタム混在でカスタム項目の拒否だけを失敗として保持
     */
    @IsTest
    static void testSaveDefinedFields1() {
        System.runAs(testAdminUser) {
            List<String> names = new List<String>{ 'Name', 'Example1__c', 'Example2__c' };
            SaveMock mock = new SaveMock('Account', new Set<String>(names), 'rejectCustom');
            Test.setMock(HttpCalloutMock.class, mock);
            Test.startTest();
            List<Object> results = mock.saveDefinedFields(changes(names, ChangeMode.CHANGE_STATUS));
            Test.stopTest();
            Assert.areEqual(names.size(), results.size());
            for (Integer i = 0; i < names.size(); i++) {
                Map<String, Object> row = (Map<String, Object>) results[i];
                Assert.areEqual(names[i], row.get('apiName'));
                Assert.areEqual(i != 1, row.get('success'));
            }
            Assert.areEqual(1, mock.reads);
            Assert.isTrue(mock.updateBody.contains('維持する定義'));
            Assert.areEqual(1, mock.definitionReads);
            Assert.areEqual(1, mock.writes);
        }
    }

    /**
     * 変更のないカスタム項目の取得・更新省略
     */
    @IsTest
    static void testSaveDefinedFields2() {
        System.runAs(testAdminUser) {
            List<String> names = new List<String>{ 'Example1__c' };
            SaveMock mock = new SaveMock('Account', new Set<String>(names), 'success');
            Test.setMock(HttpCalloutMock.class, mock);
            Test.startTest();
            List<Object> results = mock.saveDefinedFields(changes(names, ChangeMode.UNCHANGED));
            Test.stopTest();
            Assert.areEqual(true, ((Map<String, Object>) results[0]).get('success'));
            Assert.areEqual(0, mock.definitionReads);
            Assert.areEqual(0, mock.writes);
        }
    }

    /**
     * 変更なしで更新要求を省略
     */
    @IsTest
    static void testSaveClassifyData6() {
        System.runAs(testAdminUser) {
            Test.startTest();
            SaveMock mock = new SaveMock('Account', new Set<String>{ 'Name' }, 'success');
            Test.setMock(HttpCalloutMock.class, mock);
            List<Object> results = ObjectExplorerController.saveClassifyData(
                'Account',
                changes(new List<String>{ 'Name' }, ChangeMode.UNCHANGED)
            );
            Assert.areEqual(true, ((Map<String, Object>) results[0]).get('success'));
            Assert.areEqual(0, mock.writes);
            Test.stopTest();
        }
    }

    /**
     * 応答順に依存せず個別拒否を維持
     */
    @IsTest
    static void testSaveClassifyData7() {
        System.runAs(testAdminUser) {
            Test.startTest();
            SaveMock mock = new SaveMock('Account', new Set<String>{ 'Name', 'Phone' }, 'rejectPhone');
            Test.setMock(HttpCalloutMock.class, mock);
            List<Object> results = ObjectExplorerController.saveClassifyData(
                'Account',
                changes(new List<String>{ 'Phone', 'Name' }, ChangeMode.CHANGE_STATUS)
            );
            Assert.areEqual('Phone', ((Map<String, Object>) results[0]).get('apiName'));
            Assert.areEqual(false, ((Map<String, Object>) results[0]).get('success'));
            Assert.areEqual(true, ((Map<String, Object>) results[1]).get('success'));
            Assert.areEqual(1, mock.writes);
            Test.stopTest();
        }
    }

    /**
     * 保存後の値の不一致
     */
    @IsTest
    static void testSaveClassifyData8() {
        System.runAs(testAdminUser) {
            Test.startTest();
            SaveMock mock = new SaveMock('Account', new Set<String>{ 'Name' }, 'stale');
            Test.setMock(HttpCalloutMock.class, mock);
            List<Object> results = ObjectExplorerController.saveClassifyData(
                'Account',
                changes(new List<String>{ 'Name' }, ChangeMode.CHANGE_STATUS)
            );
            Assert.areEqual(false, ((Map<String, Object>) results[0]).get('success'));
            Assert.areEqual(1, mock.writes);
            Test.stopTest();
        }
    }

    /**
     * 更新前の競合と通信失敗の接続
     */
    @IsTest
    static void testSaveClassifyData9() {
        System.runAs(testAdminUser) {
            Test.startTest();
            SaveMock mock = new SaveMock('Account', new Set<String>{ 'Name' }, 'success');
            Test.setMock(HttpCalloutMock.class, mock);
            List<Object> results = ObjectExplorerController.saveClassifyData(
                'Account',
                changes(new List<String>{ 'Name' }, ChangeMode.CHANGE_STATUS).replace(
                    '"securityClassification":"',
                    '"securityClassification":"Conflict'
                )
            );
            Assert.areEqual(false, ((Map<String, Object>) results[0]).get('success'));
            Assert.areEqual(0, mock.writes);
            Assert.isTrue(
                String.valueOf(((Map<String, Object>) results[0]).get('message')).contains('編集中に分類が変更')
            );
            SaveMock failed = new SaveMock('Account', new Set<String>{ 'Name' }, 'connectionError');
            Test.setMock(HttpCalloutMock.class, failed);
            results = ObjectExplorerController.saveClassifyData(
                'Account',
                changes(new List<String>{ 'Name' }, ChangeMode.CHANGE_STATUS)
            );
            Assert.areEqual(false, ((Map<String, Object>) results[0]).get('success'));
            Assert.isTrue(
                String.valueOf(((Map<String, Object>) results[0]).get('message')).contains('更新送信後の確認')
            );
            Assert.areEqual(0, failed.reads);
            Test.stopTest();
        }
    }

    /**
     * 接続・定義取得・事前照合失敗時の更新抑止
     */
    @IsTest
    static void testSaveDefinedFields3() {
        System.runAs(testAdminUser) {
            String request = changes(new List<String>{ 'Example1__c' }, ChangeMode.CHANGE_STATUS);
            Test.startTest();
            assertPrecheckFailure(request, 'connectionError');
            assertPrecheckFailure(request, 'definitionError');
            assertPrecheckFailure(request, 'definitionConflict');
            Assert.areEqual(3, Limits.getCallouts());
            Test.stopTest();
        }
    }

    /**
     * オブジェクトエクスプローラー画面
     */
    public class SaveMock implements HttpCalloutMock {
        private String objectName;
        private String scenario;
        private List<FieldDefinition> definitions;
        private Map<String, Map<String, Object>> originalRows;
        public Integer reads = 0;
        public String updateBody;
        public Integer writes = 0;
        public Integer definitionReads = 0;
        public HttpResponse verificationResponse;

        /**
         * 更新対象の標準・カスタム定義と模擬応答を対応付け
         * @param objectName テスト対象のオブジェクト
         * @param names 更新対象の項目名
         * @param scenario 再現する保存結果
         */
        public SaveMock(String objectName, Set<String> names, String scenario) {
            this.objectName = objectName;
            this.scenario = scenario;
            this.definitions = fieldDefinitions.testDefinitions(objectName, names);
            this.originalRows = recordReader.createFieldRows(this.definitions);
            Assert.areEqual(names, this.originalRows.keySet());
        }

        /**
         * 模擬項目定義による保存・再照合
         * @param request 更新内容
         * @return 項目別の保存結果
         */
        public List<Object> saveDefinedFields(String request) {
            List<Object> changes = new ObjectExplorerAccessPolicy.RequestValidator().parseChanges(request);
            List<ObjectExplorerClassifyService.FieldContext> contexts =
                new List<ObjectExplorerClassifyService.FieldContext>();
            for (Object item : changes) {
                Map<String, Object> change = (Map<String, Object>) item;
                ObjectExplorerClassifyService.FieldContext context = new ObjectExplorerClassifyService.FieldContext();
                context.objectName = this.objectName;
                context.fieldName = (String) change.get('apiName');
                context.customField = context.fieldName.endsWith('__c');
                context.change = change;
                contexts.add(context);
            }
            return new ObjectExplorerController.ClassificationSave().saveDefinedFields(
                changes,
                contexts,
                this.definitions
            );
        }

        /**
         * 要求先別の模擬応答
         * @param request 検証対象のHTTP要求
         * @return 模擬応答
         */
        public HttpResponse respond(HttpRequest request) {
            Assert.isTrue(request.getEndpoint().startsWith('callout:SalesforceApi/'));
            HttpResponse response = new HttpResponse();
            response.setStatusCode(200);
            String endpoint = request.getEndpoint();
            Map<String, HttpResponse> authentication = new Map<String, HttpResponse>{
                'callout:SalesforceApi/services/data/v68.0/' => httpResponse(200, '{}'),
                'callout:SalesforceApi/services/oauth2/userinfo' => identityResponse()
            };
            // 本人確認の応答は更新や再照会の実行回数に含めない
            return authentication.get(endpoint) ?? respondToSave(request, response);
        }

        /**
         * 分類保存と再取得の応答
         * @param request 本人確認後の要求
         * @param response 模擬応答
         * @return 保存または再取得の結果
         */
        private HttpResponse respondToSave(HttpRequest request, HttpResponse response) {
            String endpoint = request.getEndpoint();
            if (this.scenario == 'connectionError') {
                throw new CalloutException('通信を再現');
            }
            if (endpoint.contains('/services/Soap/')) {
                respondSoap(request, response);
                return response;
            }
            respondClassify(endpoint, response);
            return response;
        }

        /**
         * 標準項目の送信と個別拒否を再現
         * @param request 検証対象の要求
         * @param response 返却する模擬応答
         */
        private void respondSoap(HttpRequest request, HttpResponse response) {
            if (request.getBody().contains('readMetadata')) {
                respondCustom(request, response);
                return;
            }
            this.writes++;
            this.updateBody = request.getBody();
            String results = '';
            Dom.Document document = new Dom.Document();
            document.load(request.getBody());
            List<Dom.XmlNode> fields = document.getRootElement()
                .getChildElement('Body', 'http://schemas.xmlsoap.org/soap/envelope/')
                .getChildElement('updateMetadata', 'http://soap.sforce.com/2006/04/metadata')
                .getChildElements();
            for (Dom.XmlNode field : fields) {
                String name = field.getChildElement('fullName', 'http://soap.sforce.com/2006/04/metadata')
                    .getText()
                    .substringAfter('.');
                Assert.isTrue(this.originalRows.containsKey(name));
                Boolean success = !new Set<String>{ 'rejectPhone:Phone', 'rejectCustom:Example1__c' }.contains(
                    this.scenario + ':' + name
                );
                results +=
                    '<result><fullName>' +
                    this.objectName +
                    '.' +
                    name +
                    '</fullName><success>' +
                    String.valueOf(success) +
                    '</success>' +
                    (success ? '' : '<errors><statusCode>INVALID_FIELD</statusCode></errors>') +
                    '</result>';
            }
            response.setBody(
                '<env:Envelope xmlns:env="http://schemas.xmlsoap.org/soap/envelope/"><env:Body><updateMetadataResponse xmlns="http://soap.sforce.com/2006/04/metadata">' +
                    results +
                    '</updateMetadataResponse></env:Body></env:Envelope>'
            );
        }

        /**
         * カスタム定義の保持と同じIDへの更新を確認
         * @param request 検証対象の要求
         * @param response 返却する模擬応答
         */
        private void respondCustom(HttpRequest request, HttpResponse response) {
            this.definitionReads++;
            if (this.scenario == 'definitionError') {
                response.setStatusCode(500);
                response.setBody('PRIVATE_RESPONSE');
                return;
            }
            String ns = 'http://soap.sforce.com/2006/04/metadata';
            Dom.Document document = new Dom.Document();
            document.load(request.getBody());
            List<Dom.XmlNode> names = document.getRootElement()
                .getChildElement('Body', 'http://schemas.xmlsoap.org/soap/envelope/')
                .getChildElement('readMetadata', ns)
                .getChildElements();
            Assert.areEqual('CustomField', names.remove(0).getText());
            String records = '';
            for (Dom.XmlNode node : names) {
                Assert.areEqual('fullNames', node.getName());
                String fullName = node.getText();
                records = createCustomRecord(fullName) + records;
            }
            response.setBody(
                '<env:Envelope xmlns:env="http://schemas.xmlsoap.org/soap/envelope/"><env:Body>' +
                    '<readMetadataResponse xmlns="http://soap.sforce.com/2006/04/metadata"><result>' +
                    records +
                    '</result></readMetadataResponse></env:Body></env:Envelope>'
            );
        }

        /**
         * 一項目の模擬定義を完全名で対応付け
         * @param fullName 取得対象の完全名
         * @return 分類とラベルを含む模擬XML
         */
        private String createCustomRecord(String fullName) {
            String name = fullName.substringAfter('.');
            Assert.isTrue(this.originalRows.containsKey(name));
            String status = this.scenario == 'definitionConflict' ? '<businessStatus>Active</businessStatus>' : '';
            return (
                '<records><fullName>' +
                fullName +
                '</fullName><label>維持する定義</label>' +
                status +
                '<type>Text</type></records>'
            );
        }

        /**
         * 現在値と異なる許可済み利用状況を選択
         * @param name 対象項目
         * @return 変更後の利用状況
         */
        private String changedStatus(String name) {
            return fieldDefinitions.alternateStatus((String) this.originalRows.get(name).get('BusinessStatus'));
        }

        /**
         * 保存後に指定項目だけを含む分類応答
         * @param endpoint 要求先のAPIパス
         * @param response 返却する模擬応答
         */
        private void respondClassify(String endpoint, HttpResponse response) {
            Assert.isTrue(endpoint.contains('/query/?q='));
            this.reads++;
            if (this.verificationResponse != null) {
                response.setStatusCode(this.verificationResponse.getStatusCode());
                response.setBody(this.verificationResponse.getBody());
                return;
            }
            String query = EncodingUtil.urlDecode(endpoint.substringAfter('?q='), 'UTF-8');
            List<Object> rows = new List<Object>();
            Matcher names = Pattern.compile('\'([A-Za-z0-9_]+)\'').matcher(
                query.substringAfter('QualifiedApiName IN (')
            );
            Boolean reflectWrite = this.writes > 0 && this.scenario != 'stale';
            while (names.find()) {
                String name = names.group(1);
                Map<String, Object> row = this.originalRows.get(name).clone();
                row.put('BusinessStatus', reflectWrite ? changedStatus(name) : row.get('BusinessStatus'));
                rows.add(row);
            }
            response.setBody(JSON.serialize(new Map<String, Object>{ 'done' => true, 'records' => rows }));
        }
    }

    /**
     * オブジェクトエクスプローラー画面
     */
    private class AuditMock implements HttpCalloutMock {
        public List<HttpResponse> responses = new List<HttpResponse>{ httpResponse(200, '{}'), identityResponse() };
        public List<HttpRequest> requests = new List<HttpRequest>();

        /**
         * 要求順の応答の取り出し
         * @param request 実際に送信された監査または認証要求
         * @return 指定順のAPI応答
         */
        public HttpResponse respond(HttpRequest request) {
            this.requests.add(request);
            HttpResponse response = this.responses.remove(0);
            if (response == null) {
                throw new CalloutException('PRIVATE_RESPONSE');
            }
            return response;
        }
    }

    /**
     * 保存済み状態と実接続の結果から公開認証状態を決定
     */
    @IsTest
    static void testGetApiAuthentication() {
        System.runAs(testAdminUser) {
            CredentialMock mock = new CredentialMock();
            SalesforceApiClient.credentialAccess = mock;
            Test.setMock(HttpCalloutMock.class, new AuditMock());
            Test.startTest();
            Map<String, Object> result = ObjectExplorerController.getApiAuthentication();
            Assert.areEqual(new Map<String, Object>{ 'status' => 'AUTHENTICATED', 'message' => '' }, result);
            Assert.areEqual(2, Limits.getCallouts());
            mock.status = ConnectApi.CredentialAuthenticationStatus.NotConfigured;
            result = ObjectExplorerController.getApiAuthentication();
            Assert.areEqual(
                new Map<String, Object>{
                    'status' => 'REQUIRED',
                    'message' => 'Salesforce APIを使用します。認証ボタンをクリックしてください。'
                },
                result
            );
            Assert.areEqual(2, Limits.getCallouts());
            mock.status = ConnectApi.CredentialAuthenticationStatus.Configured;
            AuditMock denied = new AuditMock();
            denied.responses = new List<HttpResponse>{ httpResponse(401, 'PRIVATE_RESPONSE') };
            Test.setMock(HttpCalloutMock.class, denied);
            result = ObjectExplorerController.getApiAuthentication();
            Assert.areEqual('REQUIRED', result.get('status'));
            Assert.isFalse(JSON.serialize(result).contains('PRIVATE'));
            Test.stopTest();
        }
    }

    /**
     * API認証用のURLを認証処理から取得
     */
    @IsTest
    static void testGetApiAuthenticationUrl() {
        System.runAs(testAdminUser) {
            CredentialMock mock = new CredentialMock();
            SalesforceApiClient.credentialAccess = mock;
            Test.startTest();
            Assert.areEqual(mock.authenticationUrl, ObjectExplorerController.getApiAuthenticationUrl());
            Assert.areEqual(1, mock.urlRequests);
            mock.authenticationUrl = 'https://example.com/auth';
            try {
                ObjectExplorerController.getApiAuthenticationUrl();
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.areEqual(
                    '[OE-AUTH-URL] API認証の開始URLを取得できませんでした。システム管理者にお問い合わせください。',
                    e.getMessage()
                );
            }
            Assert.areEqual(2, mock.urlRequests);
            Test.stopTest();
        }
    }

    /**
     * 認証URLを要求せずにAPI認証を1回解除
     */
    @IsTest
    static void testRevokeApiAuthentication() {
        System.runAs(testAdminUser) {
            CredentialMock mock = new CredentialMock();
            SalesforceApiClient.credentialAccess = mock;
            Test.startTest();
            ObjectExplorerController.revokeApiAuthentication();
            Assert.areEqual(1, mock.revocations);
            Assert.areEqual(0, mock.urlRequests);
            Test.stopTest();
        }
    }

    /**
     * オブジェクトエクスプローラー画面
     */
    private class CredentialMock extends SalesforceApiClient.CredentialAccess {
        private ConnectApi.CredentialAuthenticationStatus status = ConnectApi.CredentialAuthenticationStatus.Configured;
        private String authenticationUrl = Url.getOrgDomainUrl().toExternalForm() + '/auth';
        private Integer urlRequests = 0;
        private Integer revocations = 0;

        /**
         * 指定した認証状態を取得
         * @return 標準認証状態
         */
        public override ConnectApi.CredentialAuthenticationStatus getStatus() {
            return this.status;
        }

        /**
         * 指定した認証URLを取得
         * @return 模擬する認証URL
         */
        public override String getUrl() {
            this.urlRequests++;
            return this.authenticationUrl;
        }

        /**
         * 実際の認証情報を変更せず解除要求を記録
         */
        public override void revoke() {
            this.revocations++;
        }
    }

    /**
     * オブジェクトエクスプローラー画面
     */
    private class FieldDefinitions {
        /**
         * 標準項目とテスト用カスタム項目の定義
         * @param objectName 対象オブジェクト
         * @param names テストで使用する項目名
         * @return 模擬要求と応答に共通の項目定義
         */
        private List<FieldDefinition> testDefinitions(String objectName, Set<String> names) {
            Set<String> standardNames = new Set<String>{ 'Name', 'Phone' };
            standardNames.retainAll(names);
            Set<String> simulatedNames = new Set<String>(names);
            simulatedNames.removeAll(standardNames);
            List<Object> custom = new List<Object>();
            for (String name : simulatedNames) {
                String suffix = name.substringBetween('Example', '__c');
                custom.add(new Map<String, Object>{
                    'QualifiedApiName' => name,
                    'DurableId' => objectName + '.00N' + suffix.leftPad(12, '0')
                });
            }
            List<FieldDefinition> definitions = selector.selectFieldsByNames(objectName, standardNames);
            definitions.addAll(
                (List<FieldDefinition>) JSON.deserialize(JSON.serialize(custom), List<FieldDefinition>.class)
            );
            return definitions;
        }

        /**
         * 現在値と異なる利用状況を要求と模擬応答で共用
         * @param currentStatus 元の利用状況
         * @return 変更後の利用状況
         */
        private String alternateStatus(String currentStatus) {
            return currentStatus == 'Active' ? 'Hidden' : 'Active';
        }
    }

    /**
     * 再取得失敗と更新時の確定済み拒否を区別
     * @param statusCode 再取得APIの応答ステータス
     * @param body 再取得APIの応答本文
     * @return 再取得に失敗した項目の公開メッセージ
     */
    private static String assertVerificationFailure(Integer statusCode, String body) {
        SaveMock writes = new SaveMock('Account', new Set<String>{ 'Name', 'Phone' }, 'rejectPhone');
        HttpResponse failedRead = new HttpResponse();
        failedRead.setStatusCode(statusCode);
        failedRead.setBody(body);
        writes.verificationResponse = failedRead;
        Test.setMock(HttpCalloutMock.class, writes);
        List<Object> results = ObjectExplorerController.saveClassifyData(
            'Account',
            changes(new List<String>{ 'Name', 'Phone' }, ChangeMode.CHANGE_STATUS)
        );
        Assert.areEqual(2, results.size());
        Map<String, Object> pending = (Map<String, Object>) results[0];
        Map<String, Object> rejected = (Map<String, Object>) results[1];
        Assert.areEqual('Name', pending.get('apiName'));
        Assert.areEqual(false, pending.get('success'));
        String message = (String) pending.get('message');
        Assert.isTrue(message.contains('[OE-SAVE-UNCONFIRMED]'));
        Assert.areEqual('Phone', rejected.get('apiName'));
        Assert.areEqual(false, rejected.get('success'));
        Assert.isTrue(((String) rejected.get('message')).contains('[OE-SAVE-REJECTED]'));
        Assert.isFalse(JSON.serialize(results).contains('PRIVATE_RESPONSE'));
        Assert.areEqual(1, writes.writes);
        Assert.areEqual(1, writes.reads);
        Assert.areEqual(0, Limits.getDmlStatements());
        return message;
    }

    /**
     * 日時取得の公開例外の抽出
     * @param responses 接続先確認からの応答順
     * @param expected 失敗段階と公開可能な理由
     */
    private static void assertAuditFailure(List<HttpResponse> responses, String expected) {
        AuditMock mock = new AuditMock();
        mock.responses = responses;
        Test.setMock(HttpCalloutMock.class, mock);
        try {
            ObjectExplorerController.readFieldAudit(auditTargets());
            Assert.fail();
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains(expected));
            Assert.isFalse(e.getMessage().contains('PRIVATE_RESPONSE'));
        }
    }

    /**
     * 更新前の拒否を確認し公開された理由を取得
     * @param input 分類保存要求
     * @return 画面へ返す拒否理由
     */
    private static String rejectedSaveMessage(String input) {
        try {
            ObjectExplorerController.saveClassifyData('Account', input);
        } catch (AuraHandledException e) {
            return e.getMessage();
        }
        Assert.fail();
        return null;
    }

    /**
     * 事前失敗に共通する未更新と公開情報の契約を確認
     * @param request 一項目の変更要求
     * @param scenario 模擬応答の失敗段階
     */
    private static void assertPrecheckFailure(String request, String scenario) {
        SaveMock mock = new SaveMock('Account', new Set<String>{ 'Example1__c' }, scenario);
        Test.setMock(HttpCalloutMock.class, mock);
        List<Object> results = mock.saveDefinedFields(request);
        Map<String, Object> result = (Map<String, Object>) results[0];
        Assert.areEqual(false, result.get('success'));
        Assert.areEqual(0, mock.writes);
        Assert.isFalse(JSON.serialize(result).contains('PRIVATE_RESPONSE'));
    }

    /**
     * 監査対象 ID と Tooling 応答の照合
     * @return 監査対象のIDと正式名
     */
    private static Map<Id, String> auditTargets() {
        return new Map<Id, String>{ Id.valueOf('00N' + '1'.leftPad(12, '0')) => 'Example1__c' };
    }

    /**
     * 画面と同じ四属性の変更要求
     * @param names 更新対象の項目名
     * @param requestedMode 分類要求の変更状態
     * @return 画面契約のJSON
     */
    public static String changes(List<String> names, ChangeMode requestedMode) {
        List<Object> result = new List<Object>();
        Map<String, Map<String, Object>> rows = recordReader.createFieldRows(
            fieldDefinitions.testDefinitions('Account', new Set<String>(names))
        );
        for (String name : names) {
            Map<String, Object> row = rows.get(name);
            List<String> compliance = new List<String>(
                new Set<String>(((String) row.get('ComplianceGroup') ?? '').split(';'))
            );
            compliance.sort();
            Map<String, Object> original = new Map<String, Object>{
                'complianceGroup' => String.join(compliance, ';'),
                'securityClassification' => row.get('SecurityClassification') ?? '',
                'businessStatus' => row.get('BusinessStatus') ?? '',
                'ownerId' => row.get('BusinessOwnerId') ?? ''
            };
            Map<String, Object> draft = original.clone();
            if (requestedMode == ChangeMode.CHANGE_STATUS) {
                draft.put('businessStatus', fieldDefinitions.alternateStatus((String) original.get('businessStatus')));
            }
            result.add(new Map<String, Object>{ 'apiName' => name, 'original' => original, 'draft' => draft });
        }
        return JSON.serialize(result);
    }

    /**
     * テスト用 HTTP 応答
     * @param status HTTPステータス
     * @param body 応答本文
     * @return 模擬HTTP応答
     */
    private static HttpResponse httpResponse(Integer status, String body) {
        HttpResponse response = new HttpResponse();
        response.setStatusCode(status);
        response.setBody(body);
        return response;
    }

    /**
     * 接続先組織の模擬応答
     * @return 組織確認用のREST応答
     */
    private static HttpResponse identityResponse() {
        return httpResponse(
            200,
            JSON.serialize(new Map<String, Object>{
                'organization_id' => UserInfo.getOrganizationId(),
                'user_id' => UserInfo.getUserId()
            })
        );
    }

    /** 一部の項目で競合があっても他の項目の保存を継続する */
    @IsTest
    static void testSaveClassifyData10() {
        System.runAs(testAdminUser) {
            SaveMock mock = new SaveMock('Account', new Set<String>{ 'Name', 'Phone' }, 'success');
            Test.setMock(HttpCalloutMock.class, mock);
            List<Object> entries = (List<Object>) JSON.deserializeUntyped(
                changes(new List<String>{ 'Name', 'Phone' }, ChangeMode.CHANGE_STATUS)
            );
            Map<String, Object> changed = (Map<String, Object>) entries[1];
            Map<String, Object> original = (Map<String, Object>) changed.get('original');
            original.put('securityClassification', 'Conflict');
            Test.startTest();
            List<Object> results = ObjectExplorerController.saveClassifyData('Account', JSON.serialize(entries));
            Test.stopTest();
            Assert.areEqual(2, results.size());
            Assert.areEqual(true, ((Map<String, Object>) results[0]).get('success'));
            Assert.areEqual(false, ((Map<String, Object>) results[1]).get('success'));
            Assert.isTrue(
                String.valueOf(((Map<String, Object>) results[1]).get('message')).contains('編集中に分類が変更')
            );
            Assert.areEqual(1, mock.writes);
        }
    }
}