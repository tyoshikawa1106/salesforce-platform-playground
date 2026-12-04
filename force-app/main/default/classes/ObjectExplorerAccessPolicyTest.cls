/**
 * 参照権限・編集対象・保存要求の検証
 */
@IsTest
private with sharing class ObjectExplorerAccessPolicyTest {
    private static ObjectExplorerAccessPolicy access = new ObjectExplorerAccessPolicy();
    private static ObjectExplorerAccessPolicy.RequestValidator validator = new ObjectExplorerAccessPolicy.RequestValidator();

    private static User testUser = new User(Id = UserInfo.getUserId());

    @IsTest
    static void testErrorPublication() {
        System.runAs(testUser) {
            Test.startTest();
            // 想定外の例外本文の非公開
            SalesforceApiProtocol.Publication result = ObjectExplorerAccessPolicy.errorPublication(new QueryException('PRIVATE_VALUE'));

            Assert.areEqual(SalesforceApiProtocol.Publication.INTERNAL, result, '内部のSQL等を公開しない');

            // 許可した API 診断のみの公開
            result = ObjectExplorerAccessPolicy.errorPublication(new SalesforceApiClient.IntegrationException('HTTP 401'));

            Assert.areEqual(SalesforceApiProtocol.Publication.CONTROLLED, result, '固定診断の公開可否を区別');
            Test.stopTest();
        }
    }

    /**
     * JSON構文・型・長さの不正を拒否
     */
    @IsTest
    static void testReadJsonArray1() {
        System.runAs(testUser) {
            Test.startTest();
            for (String value : new List<String>{ '{', 'null', '{}', '[1,2,3]' }) {
                try {
                    access.readJsonArray(value, 5, '入力形式エラー');
                    Assert.fail('不正な配列を拒否');
                } catch (AuraHandledException error) {
                    Assert.areEqual('入力形式エラー', error.getMessage(), '内部解析内容を公開しない');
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
        System.runAs(testUser) {
            Test.startTest();
            Map<String, Object> options = access.createValidationOptions(
                new Map<String, Object>{ 'complianceGroup' => 'LegacyA;LegacyB' }
            );
            Set<String> values = new Set<String>();
            for (Map<String, String> choice : (List<Map<String, String>>) options.get('ComplianceGroup')) {
                values.add(choice.get('value'));
            }
            Assert.isTrue(values.containsAll(new Set<String>{ 'LegacyA', 'LegacyB' }), '既存の分類値を保持可能にする');
            Test.stopTest();
        }
    }

    @IsTest
    static void testGetOptions() {
        System.runAs(testUser) {
            Test.startTest();
            // 無効になった既存分類を維持する候補
            Assert.areEqual(
                access.getOptions(),
                access.createValidationOptions(new Map<String, Object>()),
                '既存値なしなら通常の候補を保持'
            );

            Assert.areEqual(
                new Set<String>{ 'ComplianceGroup', 'SecurityClassification', 'BusinessStatus' },
                access.getOptions().keySet(),
                '分類の候補を取得'
            );
            Test.stopTest();
        }
    }

    /**
     * 対象と標準権限を確認
     */
    @IsTest
    static void testRequireObject1() {
        System.runAs(testUser) {
            Test.startTest();
            Assert.areEqual(Account.SObjectType, access.requireObject('Account'), '実在する対象を返す');
            Test.stopTest();
        }
    }

    /**
     * 対象と標準権限を確認
     */
    @IsTest
    static void testValidateField1() {
        System.runAs(testUser) {
            Test.startTest();
            Assert.areEqual(
                'Name',
                access.validateField(Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED), Account.Name)
                    .getName(),
                '同じ項目を検証'
            );
            Test.stopTest();
        }
    }

    /**
     * 対象と標準権限を確認
     */
    @IsTest
    static void testIsEditable1() {
        System.runAs(testUser) {
            Test.startTest();
            Assert.isTrue(
                ObjectExplorerAccessPolicy.isEditable(
                    Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED),
                    Account.Name.getDescribe()
                ),
                '標準項目も分類の編集対象'
            );
            Test.stopTest();
        }
    }

    /**
     * 対象と標準権限を確認
     */
    @IsTest
    static void testReadJsonArray2() {
        System.runAs(testUser) {
            Test.startTest();
            access.requireClassificationEditAccess(
                (List<UserPermissionAccess>) JSON.deserialize(
                    '[{"PermissionsCustomizeApplication":true}]',
                    List<UserPermissionAccess>.class
                )
            );
            Assert.areEqual(0, access.readJsonArray('[]', 10, '不正').size(), '空配列は形式上有効');
            Test.stopTest();
        }
    }

    /**
     * 標準システム項目の分類非対応を表示と保存入口で共通判定
     */
    @IsTest
    static void testIsEditable2() {
        System.runAs(testUser) {
            Test.startTest();
            for (Schema.SObjectType objectType : new List<Schema.SObjectType>{Account.SObjectType, Contact.SObjectType, Lead.SObjectType}) {
                Schema.DescribeSObjectResult info = objectType.getDescribe(SObjectDescribeOptions.DEFERRED);
                for (String name : new List<String>{'Id', 'IsDeleted', 'SystemModstamp', 'CreatedById', 'LastModifiedById', 'MasterRecordId'}) {
                    Schema.SObjectField token = info.fields.getMap().get(name);
                    Assert.isFalse(ObjectExplorerAccessPolicy.isEditable(info, token.getDescribe()), '分類非対応の標準項目を編集対象にしない：' + name);
                    try {
                        access.validateField(info, token);
                        Assert.fail('保存入口でも分類非対応項目を拒否');
                    } catch (AuraHandledException error) {
                        Assert.isTrue(error.getMessage().contains('対象外'), 'API更新前に拒否');
                    }
                }
                Assert.isTrue(ObjectExplorerAccessPolicy.isEditable(info, info.fields.getMap().get('CreatedDate').getDescribe()), '分類更新できる作成日は除外しない');
                Assert.isTrue(ObjectExplorerAccessPolicy.isEditable(info, info.fields.getMap().get('LastModifiedDate').getDescribe()), '分類更新できる最終更新日は除外しない');
            }
            Assert.isTrue(ObjectExplorerAccessPolicy.isEditable(Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED), Account.Name.getDescribe()), 'レコード値の権限から分類更新不可を推定しない');
            Test.stopTest();
        }
    }

    /**
     * 標準のデータ分類変更権限だけでも編集を許可
     */
    @IsTest
    static void testRequireClassificationEditAccess1() {
        System.runAs(testUser) {
            Test.startTest();
            List<UserPermissionAccess> permissions = (List<UserPermissionAccess>) JSON.deserialize(
                '[{"PermissionsModifyDataClassification":true,"PermissionsCustomizeApplication":false}]',
                List<UserPermissionAccess>.class
            );
            access.requireClassificationEditAccess(permissions);
            Assert.isTrue(permissions[0].PermissionsModifyDataClassification, '分類変更権限のみで正常終了');
            Test.stopTest();
        }
    }

    /**
     * 標準権限がどちらも無効なら編集を拒否
     */
    @IsTest
    static void testRequireClassificationEditAccess2() {
        System.runAs(testUser) {
            Test.startTest();
            List<UserPermissionAccess> permissions = (List<UserPermissionAccess>) JSON.deserialize(
                '[{"PermissionsModifyDataClassification":false,"PermissionsCustomizeApplication":false}]',
                List<UserPermissionAccess>.class
            );
            try {
                access.requireClassificationEditAccess(permissions);
                Assert.fail('標準権限なしでの変更を拒否');
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('データ分類の変更'), '標準権限を案内');
            }
            Test.stopTest();
        }
    }

    /**
     * 存在しない対象を拒否
     */
    @IsTest
    static void testRequireObject2() {
        System.runAs(testUser) {
            Test.startTest();
            try {
                access.requireObject('NoSuchExplorerObject');
                Assert.fail('対象不明を拒否');
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('参照できません'), '対象不明を通知');
            }
            Test.stopTest();
        }
    }

    /**
     * 未取得の項目を拒否
     */
    @IsTest
    static void testValidateField2() {
        System.runAs(testUser) {
            Test.startTest();
            try {
                access.validateField(Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED), null);
                Assert.fail('項目なしを拒否');
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('参照できません'), '未取得を通知');
            }
            Test.stopTest();
        }
    }

    /**
     * 編集権限の不足を拒否
     */
    @IsTest
    static void testRequireClassificationEditAccess3() {
        System.runAs(testUser) {
            Test.startTest();
            try {
                access.requireClassificationEditAccess(new List<UserPermissionAccess>());
                Assert.fail('権限未取得を拒否');
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('カスタマイズ'), '必要権限を通知');
            }
            Test.stopTest();
        }
    }

    /**
     * 要求の形と項目の正式名を照合
     */
    @IsTest
    static void testCreateFieldContexts1() {
        System.runAs(testUser) {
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
            Assert.areEqual('Name', contexts[0].fieldName, '正式API名へ統一');
            Assert.isNull(contexts[0].definition, '入力を変更しない');
            Test.stopTest();
        }
    }

    /**
     * 要求の形と項目の正式名を照合
     */
    @IsTest
    static void testBindDefinitions() {
        System.runAs(testUser) {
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
            Assert.areEqual('Account.Name', bound[0].definition.DurableId, '完全IDを対応付け');
            Test.stopTest();
        }
    }

    /**
     * 要求の形と項目の正式名を照合
     */
    @IsTest
    static void testNormalizeOwnerId() {
        System.runAs(testUser) {
            Test.startTest();
            Assert.areEqual('', validator.normalizeOwnerId(''), '明示解除を保持');
            Assert.areEqual(
                String.valueOf(testUser.Id),
                validator.normalizeOwnerId(String.valueOf(testUser.Id).substring(0, 15)),
                'ID表記を正規化'
            );
            Test.stopTest();
        }
    }

    /**
     * 項目の重複を拒否
     */
    @IsTest
    static void testCreateFieldContexts2() {
        System.runAs(testUser) {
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
                Assert.fail('同じ項目を二重更新しない');
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('重複'), '重複を通知');
            }
            Test.stopTest();
        }
    }

    /**
     * 選択肢外の値を拒否
     */
    @IsTest
    static void testValidateOption() {
        System.runAs(testUser) {
            Test.startTest();
            try {
                access.validateOption('securityClassification', 'INVALID', access.getOptions());
                Assert.fail('未知の選択肢を拒否');
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('選択肢'), '候補不一致を通知');
            }
            Test.stopTest();
        }
    }

    /**
     * 名前による所有者指定の拒否
     */
    @IsTest
    static void testValidateOwnerDraft() {
        System.runAs(testUser) {
            Test.startTest();
            Map<String, Object> values = draft();
            values.put('ownerLabel', '推測名');
            try {
                validator.validateOwnerDraft(values);
                Assert.fail('名前による所有者指定を拒否');
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('不正'), '過剰な属性を拒否');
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

    /**
     * null・空・空白入力をJSON解析前に拒否
     */
    @IsTest
    static void testReadJsonArray3() {
        System.runAs(testUser) {
            Test.startTest();
            for (String value : new List<String>{ null, '', '   ' }) {
                try {
                    access.readJsonArray(value, 100, '入力形式エラー');
                    Assert.fail('必須値の欠落を拒否');
                } catch (AuraHandledException e) {
                    Assert.isTrue(e.getMessage().contains('入力形式エラー'), '欠落を明示したエラーで拒否');
                }
            }
            Test.stopTest();
        }
    }

}