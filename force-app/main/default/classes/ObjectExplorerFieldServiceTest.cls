/**
 * オブジェクトエクスプローラー画面
 */
@IsTest
private with sharing class ObjectExplorerFieldServiceTest {
    private static ObjectExplorerFieldService service = new ObjectExplorerFieldService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 可視なカスタム項目と正しい識別子を照合
     */
    @IsTest
    static void testAddAuditTarget() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Id fieldId = Id.valueOf('00N' + String.valueOf(1).leftPad(12, '0'));
            Map<Id, String> targets = new Map<Id, String>();
            service.addAuditTarget(targets, 'Example__c', 'Account.' + fieldId);
            service.addAuditTarget(targets, 'Unused__c', 'Account.invalid');
            Assert.areEqual(new Map<Id, String>{ fieldId => 'Example__c' }, targets);
            Test.stopTest();
        }
    }

    /**
     * 型ラベル・説明の対応と入力保持
     */
    @IsTest
    static void testCreateFieldTypeView() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Map<String, Object> data = new Map<String, Object>{
                'fields' => new List<Map<String, Object>>{
                    new Map<String, Object>{ 'apiName' => 'Name' },
                    new Map<String, Object>{ 'apiName' => 'Missing' }
                },
                'label' => '取引先'
            };
            List<EntityParticle> types = (List<EntityParticle>) JSON.deserialize(
                '[{"QualifiedApiName":"Name","FieldDefinition":{"DataType":"テキスト(80)","Description":"取引先の正式名称","IsFieldHistoryTracked":true}}]',
                List<EntityParticle>.class
            );
            Map<String, Object> view = service.createFieldTypeView(data, types);
            List<Map<String, Object>> fields = (List<Map<String, Object>>) view.get('fields');
            Assert.areEqual('テキスト(80)', fields[0].get('typeLabel'));
            Assert.areEqual('取引先の正式名称', fields[0].get('description'));
            Assert.areEqual(true, fields[0].get('historyTracked'));
            Assert.isNull(fields[1].get('historyTracked'));
            Assert.isNull(fields[1].get('description'));
            Assert.areEqual('型情報を取得できません', fields[1].get('typeLabel'));
            Assert.isFalse(((List<Map<String, Object>>) data.get('fields'))[0].containsKey('typeLabel'));
            Test.stopTest();
        }
    }

    /**
     * 項目の分類行に所有者の表示名を反映
     */
    @IsTest
    static void testCreateRows() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<FieldDefinition> records = (List<FieldDefinition>) JSON.deserialize(
                '[{"QualifiedApiName":"Name","ComplianceGroup":"PII","BusinessOwnerId":"' +
                    String.valueOf(testAdminUser.Id) +
                    '"},{"QualifiedApiName":"AccountNumber"},{"QualifiedApiName":"NoSuchField"}]',
                List<FieldDefinition>.class
            );
            Map<String, Object> view = service.createRows(
                records,
                Account.SObjectType,
                new Map<Id, String>{ testAdminUser.Id => '所有者' }
            );
            Assert.areEqual(2, view.size());
            Assert.areEqual('所有者', ((Map<String, Object>) view.get('Name')).get('ownerLabel'));
            Assert.areEqual(true, ((Map<String, Object>) view.get('Name')).get('editable'));
            Test.stopTest();
        }
    }

    /**
     * 分類レコードから参照先の所有者IDを抽出
     */
    @IsTest
    static void testCollectOwnerIds() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<FieldDefinition> records = (List<FieldDefinition>) JSON.deserialize(
                '[{"QualifiedApiName":"Name","ComplianceGroup":"PII","BusinessOwnerId":"' +
                    String.valueOf(testAdminUser.Id) +
                    '"},{"QualifiedApiName":"AccountNumber"},{"QualifiedApiName":"NoSuchField"}]',
                List<FieldDefinition>.class
            );
            Assert.areEqual(new Set<Id>{ testAdminUser.Id }, service.collectOwnerIds(records));
            Test.stopTest();
        }
    }

    /**
     * 監査情報の作成者IDを表示名に変換
     */
    @IsTest
    static void testCreateAuditView1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Id fieldId = Id.valueOf('00N' + String.valueOf(1).leftPad(12, '0'));
            Map<String, Object> record = createAuditRecord(fieldId);
            List<Map<String, Object>> records = service.readAuditRecords(
                new Map<String, Object>{ 'done' => true, 'records' => new List<Object>{ record } }
            );
            List<User> users = (List<User>) JSON.deserialize(
                '[{"Id":"' + String.valueOf(testAdminUser.Id) + '","Name":"作成者"}]',
                List<User>.class
            );
            Map<String, Object> view = service.createAuditView(
                new Map<Id, String>{ fieldId => 'Sample__c' },
                records,
                users
            );
            Assert.areEqual('作成者', ((Map<String, Object>) view.get('Sample__c')).get('createdByName'));
            Test.stopTest();
        }
    }

    /**
     * 監査情報に含まれるユーザーIDを集約
     */
    @IsTest
    static void testCollectAuditUserIds() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Id fieldId = Id.valueOf('00N' + String.valueOf(1).leftPad(12, '0'));
            Map<String, Object> record = createAuditRecord(fieldId);
            List<Map<String, Object>> records = service.readAuditRecords(
                new Map<String, Object>{ 'done' => true, 'records' => new List<Object>{ record } }
            );
            Assert.areEqual(new Set<Id>{ testAdminUser.Id }, service.collectAuditUserIds(records));
            Test.stopTest();
        }
    }

    /**
     * 対象の項目IDを監査情報の照会条件に含める
     */
    @IsTest
    static void testCreateAuditQuery() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Id fieldId = Id.valueOf('00N' + String.valueOf(1).leftPad(12, '0'));
            Assert.isTrue(service.createAuditQuery(new Set<Id>{ fieldId }).contains(String.valueOf(fieldId)));
            Test.stopTest();
        }
    }

    /**
     * 1件の項目IDから監査情報の取得要求を1件作成
     */
    @IsTest
    static void testCreateAuditBatches() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Id fieldId = Id.valueOf('00N' + String.valueOf(1).leftPad(12, '0'));
            Assert.areEqual(1, service.createAuditBatches(new Set<Id>{ fieldId }).size());
            Test.stopTest();
        }
    }

    /**
     * 日時照会の分割境界
     */
    @IsTest
    static void testCreateAuditBatchesWithSize() {
        System.runAs(testAdminUser) {
            Test.startTest();
            String prefix = '00N';
            Set<Id> ids = new Set<Id>{ prefix + '000000000001', prefix + '000000000002', prefix + '000000000003' };
            List<Set<Id>> batches = service.createAuditBatchesWithSize(ids, 2);
            Assert.areEqual(2, batches.size());
            Assert.areEqual(2, batches[0].size());
            Assert.areEqual(1, batches[1].size());
            Test.stopTest();
        }
    }

    /**
     * 未完了の日時応答を拒否
     */
    @IsTest
    static void testReadAuditRecords1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                service.readAuditRecords(new Map<String, Object>{ 'done' => false, 'records' => new List<Object>() });
                Assert.fail();
            } catch (AuraHandledException error) {
                Assert.isNotNull(error);
            }
            Test.stopTest();
        }
    }

    /**
     * 要求した日時の欠落を拒否
     */
    @IsTest
    static void testCreateAuditView2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                service.createAuditView(
                    new Map<Id, String>{ Id.valueOf('00N' + String.valueOf(1).leftPad(12, '0')) => 'Sample__c' },
                    new List<Map<String, Object>>(),
                    new List<User>()
                );
                Assert.fail();
            } catch (AuraHandledException error) {
                Assert.isNotNull(error);
            }
            Test.stopTest();
        }
    }

    /**
     * 標準項目の日時取得を除外
     */
    @IsTest
    static void testCreateAuditTargets() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<FieldDefinition> definitions = (List<FieldDefinition>) JSON.deserialize(
                '[{"QualifiedApiName":"Name","DurableId":"Account.Name"}]',
                List<FieldDefinition>.class
            );
            Assert.isTrue(
                service.createAuditTargets(
                        Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED),
                        definitions
                    )
                    .isEmpty()
            );
            Assert.isTrue(
                service.createAuditTargets(
                        Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED),
                        new List<FieldDefinition>()
                    )
                    .isEmpty()
            );
            Test.stopTest();
        }
    }

    /**
     * 日時応答のnull・null要素・必須ID欠落を拒否
     */
    @IsTest
    static void testReadAuditRecords2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            for (Map<String, Object> response : new List<Map<String, Object>>{
                null, new Map<String, Object>{ 'done' => true, 'records' => new List<Object>{ null } },
                new Map<String, Object>{ 'done' => true, 'records' => new List<Object>{ new Map<String, Object>{ 'Id' => '   ' } } }
            }) {
                try {
                    service.readAuditRecords(response);
                    Assert.fail();
                } catch (AuraHandledException e) {
                    Assert.isTrue(e.getMessage().contains('情報'));
                }
            }
            Assert.isTrue(service.readAuditRecords(new Map<String, Object>{ 'done' => true, 'records' => new List<Object>() }).isEmpty());
            Test.stopTest();
        }
    }

    /**
     * 作成者と更新者が同じ項目の監査レコード
     * @param fieldId 監査対象の項目ID
     * @return 作成者と更新者が同じ項目の監査レコード
     */
    private static Map<String, Object> createAuditRecord(Id fieldId) {
        Map<String, Object> record = new Map<String, Object>{
            'Id' => String.valueOf(fieldId),
            'CreatedDate' => '2026-01-01T00:00:00.000Z',
            'LastModifiedDate' => '2026-01-02T00:00:00.000Z',
            'CreatedById' => String.valueOf(testAdminUser.Id),
            'LastModifiedById' => String.valueOf(testAdminUser.Id)
        };
        return record;
    }
}