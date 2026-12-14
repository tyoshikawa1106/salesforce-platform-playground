/**
 * オブジェクトエクスプローラー画面
 */
@IsTest
private with sharing class ObjectExplorerAccessPolicyTest {
    private static ObjectExplorerAccessPolicy access = new ObjectExplorerAccessPolicy();
    private static ObjectExplorerAccessPolicy.RequestValidator validator = new ObjectExplorerAccessPolicy.RequestValidator();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 内部情報を伏せて公開可能な診断だけを選ぶ
     */
    @IsTest
    static void testErrorPublication() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 想定外の例外本文の非公開
            SalesforceApiProtocol.Publication result = ObjectExplorerAccessPolicy.errorPublication(new QueryException('PRIVATE_VALUE'));

            Assert.areEqual(SalesforceApiProtocol.Publication.INTERNAL, result);

            // 許可した API 診断のみの公開
            result = ObjectExplorerAccessPolicy.errorPublication(new SalesforceApiClient.IntegrationException('HTTP 401'));

            Assert.areEqual(SalesforceApiProtocol.Publication.CONTROLLED, result);
            Test.stopTest();
        }
    }

    /**
     * JSON構文・型・長さの不正を拒否
     */
    @IsTest
    static void testReadJsonArray1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            for (String value : new List<String>{ '{', 'null', '{}', '[1,2,3]' }) {
                try {
                    access.readJsonArray(value, 5, '入力形式エラー');
                    Assert.fail();
                } catch (AuraHandledException error) {
                    Assert.areEqual('入力形式エラー', error.getMessage());
                }
            }
            Test.stopTest();
        }
    }

    /**
     * 無効になった既存分類を維持する候補
     */
    @IsTest
    static void testCreateValidationOptions() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Map<String, Object> options = access.createValidationOptions(
                new Map<String, Object>{ 'complianceGroup' => 'LegacyA;LegacyB' }
            );
            Set<String> values = new Set<String>();
            for (Map<String, String> choice : (List<Map<String, String>>) options.get('ComplianceGroup')) {
                values.add(choice.get('value'));
            }
            Assert.isTrue(values.containsAll(new Set<String>{ 'LegacyA', 'LegacyB' }));
            Test.stopTest();
        }
    }

    /**
     * 既存の分類値がない場合も通常の選択肢を返す
     */
    @IsTest
    static void testGetOptions() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 無効になった既存分類を維持する候補
            Assert.areEqual(access.getOptions(), access.createValidationOptions(new Map<String, Object>()));

            Assert.areEqual(
                new Set<String>{ 'ComplianceGroup', 'SecurityClassification', 'BusinessStatus' },
                access.getOptions().keySet()
            );
            Test.stopTest();
        }
    }

    /**
     * 取引先のAPI名をオブジェクト定義に解決
     */
    @IsTest
    static void testRequireObject1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.areEqual(Account.SObjectType, access.requireObject('Account'));
            Test.stopTest();
        }
    }

    /**
     * 取引先名を有効な項目として受け付ける
     */
    @IsTest
    static void testValidateField1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.areEqual(
                'Name',
                access.validateField(Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED), Account.Name)
                    .getName()
            );
            Test.stopTest();
        }
    }

    /**
     * 取引先名が編集可能な項目であることを確認
     */
    @IsTest
    static void testIsEditable1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.isTrue(
                ObjectExplorerAccessPolicy.isEditable(
                    Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED),
                    Account.Name.getDescribe()
                )
            );
            Test.stopTest();
        }
    }

    /**
     * 空のJSON配列を0件の入力として受け付ける
     */
    @IsTest
    static void testReadJsonArray2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            access.requireClassificationEditAccess(
                (List<UserPermissionAccess>) JSON.deserialize(
                    '[{"PermissionsCustomizeApplication":true}]',
                    List<UserPermissionAccess>.class
                )
            );
            Assert.areEqual(0, access.readJsonArray('[]', 10, '不正').size());
            Test.stopTest();
        }
    }

    /**
     * 標準システム項目の分類非対応を表示と保存入口で共通判定
     */
    @IsTest
    static void testIsEditable2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            for (Schema.SObjectType objectType : new List<Schema.SObjectType>{Account.SObjectType, Contact.SObjectType, Lead.SObjectType}) {
                Schema.DescribeSObjectResult info = objectType.getDescribe(SObjectDescribeOptions.DEFERRED);
                for (String name : new List<String>{'Id', 'IsDeleted', 'SystemModstamp', 'CreatedById', 'LastModifiedById', 'MasterRecordId'}) {
                    Schema.SObjectField token = info.fields.getMap().get(name);
                    Assert.isFalse(ObjectExplorerAccessPolicy.isEditable(info, token.getDescribe()));
                    try {
                        access.validateField(info, token);
                        Assert.fail();
                    } catch (AuraHandledException error) {
                        Assert.isTrue(error.getMessage().contains('対象外'));
                    }
                }
                Assert.isTrue(ObjectExplorerAccessPolicy.isEditable(info, info.fields.getMap().get('CreatedDate').getDescribe()));
                Assert.isTrue(ObjectExplorerAccessPolicy.isEditable(info, info.fields.getMap().get('LastModifiedDate').getDescribe()));
            }
            Assert.isTrue(ObjectExplorerAccessPolicy.isEditable(Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED), Account.Name.getDescribe()));
            Test.stopTest();
        }
    }

    /**
     * 標準のデータ分類変更権限だけでも編集を許可
     */
    @IsTest
    static void testRequireClassificationEditAccess1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<UserPermissionAccess> permissions = (List<UserPermissionAccess>) JSON.deserialize(
                '[{"PermissionsModifyDataClassification":true,"PermissionsCustomizeApplication":false}]',
                List<UserPermissionAccess>.class
            );
            access.requireClassificationEditAccess(permissions);
            Assert.isTrue(permissions[0].PermissionsModifyDataClassification);
            Test.stopTest();
        }
    }

    /**
     * 標準権限がどちらも無効なら編集を拒否
     */
    @IsTest
    static void testRequireClassificationEditAccess2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<UserPermissionAccess> permissions = (List<UserPermissionAccess>) JSON.deserialize(
                '[{"PermissionsModifyDataClassification":false,"PermissionsCustomizeApplication":false}]',
                List<UserPermissionAccess>.class
            );
            try {
                access.requireClassificationEditAccess(permissions);
                Assert.fail();
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('データ分類の変更'));
            }
            Test.stopTest();
        }
    }

    /**
     * 存在しない対象を拒否
     */
    @IsTest
    static void testRequireObject2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                access.requireObject('NoSuchExplorerObject');
                Assert.fail();
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('参照できません'));
            }
            Test.stopTest();
        }
    }

    /**
     * 未取得の項目を拒否
     */
    @IsTest
    static void testValidateField2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                access.validateField(Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED), null);
                Assert.fail();
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('参照できません'));
            }
            Test.stopTest();
        }
    }

    /**
     * 編集権限の不足を拒否
     */
    @IsTest
    static void testRequireClassificationEditAccess3() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                access.requireClassificationEditAccess(new List<UserPermissionAccess>());
                Assert.fail();
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('カスタマイズ'));
            }
            Test.stopTest();
        }
    }

    /**
     * 項目名と対応する定義を項目ごとの処理情報に格納
     */
    @IsTest
    static void testCreateFieldContexts1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Map<String, Object> values = draft();
            List<Object> changes = validator.parseChanges(
                JSON.serialize(
                    new List<Object>{
                        new Map<String, Object>{ 'apiName' => 'name', 'original' => values, 'draft' => values }
                    }
                )
            );
            List<ObjectExplorerClassifyService.FieldContext> contexts = validator.createFieldContexts(
                Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED),
                changes
            );
            Assert.areEqual('Name', contexts[0].fieldName);
            Assert.isNull(contexts[0].definition);
            Test.stopTest();
        }
    }

    /**
     * 取引先名に対応する項目定義を永続IDで関連付ける
     */
    @IsTest
    static void testBindDefinitions() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Map<String, Object> values = draft();
            List<Object> changes = validator.parseChanges(
                JSON.serialize(
                    new List<Object>{
                        new Map<String, Object>{ 'apiName' => 'name', 'original' => values, 'draft' => values }
                    }
                )
            );
            List<ObjectExplorerClassifyService.FieldContext> contexts = validator.createFieldContexts(
                Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED),
                changes
            );
            FieldDefinition definition = (FieldDefinition) JSON.deserialize(
                '{"QualifiedApiName":"Name","DurableId":"Account.Name"}',
                FieldDefinition.class
            );
            List<ObjectExplorerClassifyService.FieldContext> bound = validator.bindDefinitions(
                contexts,
                new List<FieldDefinition>{ definition }
            );
            Assert.areEqual('Account.Name', bound[0].definition.DurableId);
            Test.stopTest();
        }
    }

    /**
     * 未指定の所有者IDを空文字に正規化
     */
    @IsTest
    static void testNormalizeOwnerId() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.areEqual('', validator.normalizeOwnerId(''));
            Assert.areEqual(
                String.valueOf(testAdminUser.Id),
                validator.normalizeOwnerId(String.valueOf(testAdminUser.Id).substring(0, 15))
            );
            Test.stopTest();
        }
    }

    /**
     * 項目の重複を拒否
     */
    @IsTest
    static void testCreateFieldContexts2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Map<String, Object> item = new Map<String, Object>{
                'apiName' => 'Name',
                'original' => draft(),
                'draft' => draft()
            };
            try {
                validator.createFieldContexts(
                    Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED),
                    new List<Object>{ item, item }
                );
                Assert.fail();
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('重複'));
            }
            Test.stopTest();
        }
    }

    /**
     * 選択肢外の値を拒否
     */
    @IsTest
    static void testValidateOption() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                access.validateOption('securityClassification', 'INVALID', access.getOptions());
                Assert.fail();
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('選択肢'));
            }
            Test.stopTest();
        }
    }

    /**
     * 名前による所有者指定の拒否
     */
    @IsTest
    static void testValidateOwnerDraft() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Map<String, Object> values = draft();
            values.put('ownerLabel', '推測名');
            try {
                validator.validateOwnerDraft(values);
                Assert.fail();
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('不正'));
            }
            Test.stopTest();
        }
    }

    /**
     * null・空・空白入力をJSON解析前に拒否
     */
    @IsTest
    static void testReadJsonArray3() {
        System.runAs(testAdminUser) {
            Test.startTest();
            for (String value : new List<String>{ null, '', '   ' }) {
                try {
                    access.readJsonArray(value, 100, '入力形式エラー');
                    Assert.fail();
                } catch (AuraHandledException e) {
                    Assert.isTrue(e.getMessage().contains('入力形式エラー'));
                }
            }
            Test.stopTest();
        }
    }

    /**
     * 入力中の分類設定の準備
     * @return 入力中の分類設定
     */
    private static Map<String, Object> draft() {
        return new Map<String, Object>{
            'complianceGroup' => '',
            'securityClassification' => '',
            'businessStatus' => '',
            'ownerId' => ''
        };
    }
}