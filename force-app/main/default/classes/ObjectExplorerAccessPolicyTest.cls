/**
 * オブジェクトエクスプローラー画面
 */
@IsTest
private with sharing class ObjectExplorerAccessPolicyTest {
    private static ObjectExplorerAccessPolicy access = new ObjectExplorerAccessPolicy();
    private static ObjectExplorerAccessPolicy.RequestValidator validator =
        new ObjectExplorerAccessPolicy.RequestValidator();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 内部情報を伏せて公開可能な診断だけを選ぶ
     */
    @IsTest
    static void testGetErrorPublication() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 例外が未指定の場合も内部情報として扱う
            Assert.areEqual(
                SalesforceApiProtocol.Publication.INTERNAL,
                ObjectExplorerAccessPolicy.getErrorPublication(null)
            );

            // 想定外の例外本文の非公開
            SalesforceApiProtocol.Publication result = ObjectExplorerAccessPolicy.getErrorPublication(
                new QueryException('PRIVATE_VALUE')
            );

            Assert.areEqual(SalesforceApiProtocol.Publication.INTERNAL, result);

            // 許可した API 診断のみの公開
            result = ObjectExplorerAccessPolicy.getErrorPublication(
                new SalesforceApiClient.IntegrationException('HTTP 401')
            );

            Assert.areEqual(SalesforceApiProtocol.Publication.CONTROLLED, result);
            Test.stopTest();
        }
    }

    /**
     * JSON配列の入力形式・件数・空入力を検証
     */
    @IsTest
    static void testReadJsonArray() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // JSON構文・型・長さの不正を拒否
            for (String value : new List<String>{ '{', 'null', '{}', '[1,2,3]' }) {
                try {
                    access.readJsonArray(value, 5, '入力形式エラー');
                    Assert.fail();
                } catch (AuraHandledException e) {
                    Assert.areEqual('入力形式エラー', e.getMessage());
                }
            }

            // 空のJSON配列を0件の入力として受け付ける
            access.requireClassificationEditAccess(
                (List<UserPermissionAccess>) JSON.deserialize(
                    '[{"PermissionsCustomizeApplication":true}]',
                    List<UserPermissionAccess>.class
                )
            );
            Assert.areEqual(0, access.readJsonArray('[]', 10, '不正').size());

            // null・空・空白入力をJSON解析前に拒否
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
     * 無効になった既存分類を維持する候補
     */
    @IsTest
    static void testCreateValidationOptions() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Map<String, Object> options = access.createValidationOptions(new Map<String, Object>{
                'complianceGroup' => 'LegacyA;LegacyB'
            });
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
     * 取引先の定義を返し、存在しないオブジェクトを拒否
     */
    @IsTest
    static void testRequireObject() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 取引先のAPI名をオブジェクト定義に解決
            Assert.areEqual(Account.SObjectType, access.requireObject('Account'));

            // 存在しない対象を拒否
            try {
                access.requireObject('NoSuchExplorerObject');
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('参照できません'));
            }
            Test.stopTest();
        }
    }

    /**
     * 有効な項目を受け付け、未取得の項目を拒否
     */
    @IsTest
    static void testValidateField() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 取引先名を有効な項目として受け付ける
            Assert.areEqual(
                'Name',
                access.validateField(
                    Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED),
                    Account.Name
                ).getName()
            );

            // 未取得の項目を拒否
            try {
                access.validateField(Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED), null);
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('参照できません'));
            }
            Test.stopTest();
        }
    }

    /**
     * 標準項目と監査項目の編集可否を確認
     */
    @IsTest
    static void testIsEditable() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 取引先名が編集可能な項目であることを確認
            Assert.isTrue(
                ObjectExplorerAccessPolicy.isEditable(
                    Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED),
                    Account.Name.getDescribe()
                )
            );

            // 標準システム項目の分類非対応を表示と保存入口で共通判定
            for (
                Schema.SObjectType objectType : new List<Schema.SObjectType>{
                    Account.SObjectType,
                    Contact.SObjectType,
                    Lead.SObjectType
                }
            ) {
                Schema.DescribeSObjectResult info = objectType.getDescribe(SObjectDescribeOptions.DEFERRED);
                for (
                    String name : new List<String>{
                        'Id',
                        'IsDeleted',
                        'SystemModstamp',
                        'CreatedById',
                        'LastModifiedById',
                        'MasterRecordId'
                    }
                ) {
                    Schema.SObjectField token = info.fields.getMap().get(name);
                    Assert.isFalse(ObjectExplorerAccessPolicy.isEditable(info, token.getDescribe()));
                    try {
                        access.validateField(info, token);
                        Assert.fail();
                    } catch (AuraHandledException e) {
                        Assert.isTrue(e.getMessage().contains('対象外'));
                    }
                }
                Assert.isTrue(
                    ObjectExplorerAccessPolicy.isEditable(info, info.fields.getMap().get('CreatedDate').getDescribe())
                );
                Assert.isTrue(
                    ObjectExplorerAccessPolicy.isEditable(
                        info,
                        info.fields.getMap().get('LastModifiedDate').getDescribe()
                    )
                );
            }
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
     * データ分類変更の権限と編集可否を組み合わせて判定
     */
    @IsTest
    static void testRequireClassificationEditAccess() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 標準のデータ分類変更権限だけでも編集を許可
            List<UserPermissionAccess> allowedPermissions = (List<UserPermissionAccess>) JSON.deserialize(
                '[{"PermissionsModifyDataClassification":true,"PermissionsCustomizeApplication":false}]',
                List<UserPermissionAccess>.class
            );
            access.requireClassificationEditAccess(allowedPermissions);
            Assert.isTrue(allowedPermissions[0].PermissionsModifyDataClassification);

            // 標準権限がどちらも無効なら編集を拒否
            List<UserPermissionAccess> deniedPermissions = (List<UserPermissionAccess>) JSON.deserialize(
                '[{"PermissionsModifyDataClassification":false,"PermissionsCustomizeApplication":false}]',
                List<UserPermissionAccess>.class
            );
            try {
                access.requireClassificationEditAccess(deniedPermissions);
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('データ分類の変更'));
            }

            // 編集権限の不足を拒否
            try {
                access.requireClassificationEditAccess(new List<UserPermissionAccess>());
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('カスタマイズ'));
            }
            Test.stopTest();
        }
    }

    /**
     * 項目ごとの処理情報を生成し、重複を拒否
     */
    @IsTest
    static void testCreateFieldContexts() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 項目名と対応する定義を項目ごとの処理情報に格納
            Map<String, Object> values = draft();
            List<Object> changes = validator.parseChanges(
                JSON.serialize(new List<Object>{
                    new Map<String, Object>{ 'apiName' => 'name', 'original' => values, 'draft' => values }
                })
            );
            List<ObjectExplorerClassifyService.FieldContext> contexts = validator.createFieldContexts(
                Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED),
                changes
            );
            Assert.areEqual('Name', contexts[0].fieldName);
            Assert.isNull(contexts[0].definition);

            // 項目の重複を拒否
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
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('重複'));
            }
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
                JSON.serialize(new List<Object>{
                    new Map<String, Object>{ 'apiName' => 'name', 'original' => values, 'draft' => values }
                })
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
     * 選択肢外の値を拒否
     */
    @IsTest
    static void testValidateOption() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                access.validateOption('securityClassification', 'INVALID', access.getOptions());
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('選択肢'));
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
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('不正'));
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
     * 設定参照権限の不足と取得不能時の拒否
     */
    @IsTest
    static void testRequireViewSetup() {
        System.runAs(testAdminUser) {
            List<UserPermissionAccess> denied = (List<UserPermissionAccess>) JSON.deserialize(
                '[{"PermissionsViewSetup":false}]',
                List<UserPermissionAccess>.class
            );
            Test.startTest();
            for (Integer i = 0; i < 2; i++) {
                try {
                    access.requireViewSetup(denied);
                    Assert.fail();
                } catch (AuraHandledException e) {
                    Assert.isTrue(e.getMessage().contains('設定・定義を参照'));
                }
                denied.clear();
            }
            Test.stopTest();
        }
    }
}