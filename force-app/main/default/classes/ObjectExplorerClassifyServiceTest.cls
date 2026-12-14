/**
 * オブジェクトエクスプローラー画面
 */
@IsTest
private with sharing class ObjectExplorerClassifyServiceTest {

    private static ObjectExplorerClassifyService service = new ObjectExplorerClassifyService();
    private static ObjectExplorerClassifyService.Preparation preparation = new ObjectExplorerClassifyService.Preparation();
    private static ObjectExplorerClassifyService.SaveResults results = new ObjectExplorerClassifyService.SaveResults();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 更新の送信成功と保存確定を区別し、拒否された行に理由を設定
     */
    @IsTest
    static void testApplyUpdateResults() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 送信成功は再取得による確認まで保留
            ObjectExplorerClassifyService.FieldContext source = context(false);
            source.sent = true;
            List<ObjectExplorerClassifyService.FieldContext> updated = results.applyUpdateResults(
                new List<ObjectExplorerClassifyService.FieldContext>{ source },
                new Map<String, String>{ 'Account.Name' => '' }
            );
            Assert.areEqual(false, updated[0].completed);
            Assert.areEqual(true, updated[0].sent);

            // 部分結果の保持と例外の安全な公開
            ObjectExplorerClassifyService.FieldContext pending = context(false);
            pending.sent = true;
            List<ObjectExplorerClassifyService.FieldContext> rejected = results.applyUpdateResults(
                new List<ObjectExplorerClassifyService.FieldContext>{pending}, new Map<String, String>{'Account.Name' => '拒否'}
            );
            Assert.areEqual('[OE-SAVE-REJECTED] APIによる更新拒否：拒否', rejected[0].result.get('message'));
            Assert.isFalse(pending.completed);
            Test.stopTest();
        }
    }

    /**
     * 再確認が必要な項目だけを抽出
     */
    @IsTest
    static void testGetVerificationNames() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 送信成功は再取得による確認まで保留
            ObjectExplorerClassifyService.FieldContext source = context(false);
            source.sent = true;
            List<ObjectExplorerClassifyService.FieldContext> updated = results.applyUpdateResults(
                new List<ObjectExplorerClassifyService.FieldContext>{ source },
                new Map<String, String>{ 'Account.Name' => '' }
            );
            Assert.areEqual(new Set<String>{ 'Name' }, results.getVerificationNames(updated));

            // 部分結果の保持と例外の安全な公開
            List<ObjectExplorerClassifyService.FieldContext> rejected = rejectedFields();
            List<ObjectExplorerClassifyService.FieldContext> unchanged = results.failPendingFields(
                rejected,
                new SalesforceApiClient.IntegrationException('後続失敗')
            );
            Assert.isTrue(results.getVerificationNames(unchanged).isEmpty());
            Test.stopTest();
        }
    }

    /**
     * 複数選択値の重複と順序を正規化して比較用の値を作る
     */
    @IsTest
    static void testSnapshot() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 複数値の比較と分類以外の保持
            Map<String, Object> current = new Map<String, Object>{
                'complianceGroup' => 'PII;GDPR;PII',
                'label' => '維持',
                'length' => 80
            };
            Map<String, Object> original = service.snapshot(current);
            Assert.areEqual('GDPR;PII', original.get('complianceGroup'));

            // 分類の未設定値の正規化と保存済み空白値の保持
            Map<String, Object> missing = service.snapshot(new Map<String, Object>{'complianceGroup' => null});
            Map<String, Object> empty = service.snapshot(new Map<String, Object>{'complianceGroup' => ''});
            Map<String, Object> whitespace = service.snapshot(new Map<String, Object>{'complianceGroup' => '  '});

            Assert.areEqual('', missing.get('complianceGroup'));
            Assert.areEqual(missing, empty);
            Assert.areEqual('  ', whitespace.get('complianceGroup'));
            Test.stopTest();
        }
    }

    /**
     * 複数値の比較と分類以外の保持
     */
    @IsTest
    static void testPrepareUpdate1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Map<String, Object> current = new Map<String, Object>{
                'complianceGroup' => 'PII;GDPR;PII',
                'label' => '維持',
                'length' => 80
            };
            Map<String, Object> original = service.snapshot(current);
            Map<String, Object> draft = new Map<String, Object>(original);
            draft.put('complianceGroup', '');
            Map<String, Object> updated = service.prepareUpdate(current, original, draft);
            Assert.isNull(updated.get('complianceGroup'));
            Assert.areEqual('維持', updated.get('label'));
            Assert.areEqual('PII;GDPR;PII', current.get('complianceGroup'));
            Test.stopTest();
        }
    }

    /**
     * 編集中の分類変更を拒否
     */
    @IsTest
    static void testPrepareUpdate2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Map<String, Object> original = service.snapshot(new Map<String, Object>());
            try {
                service.prepareUpdate(new Map<String, Object>{ 'complianceGroup' => 'PII' }, original, original);
                Assert.fail();
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('変更'));
            }
            Test.stopTest();
        }
    }

    /**
     * ユーザーとグループの同時指定を拒否
     */
    @IsTest
    static void testPrepareUpdate3() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Map<String, Object> original = service.snapshot(new Map<String, Object>());
            Map<String, Object> draft = new Map<String, Object>(original);
            draft.put('businessOwnerUser', 'owner@example.com');
            draft.put('businessOwnerGroup', 'Owners');
            try {
                service.prepareUpdate(new Map<String, Object>(), original, draft);
                Assert.fail();
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('どちらか'));
            }
            Test.stopTest();
        }
    }

    /**
     * 標準項目の完全名と保存後の照合値を準備
     */
    @IsTest
    static void testPrepareField1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            ObjectExplorerClassifyService.FieldContext source = context(false);
            ObjectExplorerClassifyService.FieldContext prepared = preparation.prepareField(
                source,
                nativeRow(),
                new Map<Id, SObject>()
            );
            Assert.areEqual('Account.Name', prepared.metadata.get('fullName'));
            Assert.areEqual('', prepared.expected.get('complianceGroup'));
            Assert.isTrue(source.metadata.isEmpty());
            Assert.isFalse(prepared.completed);
            Test.stopTest();
        }
    }

    /**
     * 保存後の分類が期待値と一致した項目を成功とする
     */
    @IsTest
    static void testVerifyField1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            ObjectExplorerClassifyService.FieldContext source = context(false);
            ObjectExplorerClassifyService.FieldContext prepared = preparation.prepareField(
                source,
                nativeRow(),
                new Map<Id, SObject>()
            );
            ObjectExplorerClassifyService.FieldContext verified = preparation.verifyField(
                prepared,
                nativeRow(),
                new Map<Id, SObject>()
            );
            Assert.areEqual(true, verified.result.get('success'));
            Test.stopTest();
        }
    }

    /**
     * 処理対象の項目名を集合として抽出
     */
    @IsTest
    static void testGetFieldNames() {
        System.runAs(testAdminUser) {
            Test.startTest();
            ObjectExplorerClassifyService.FieldContext source = context(false);
            Assert.areEqual(
                new Set<String>{ 'Name' },
                service.getFieldNames(new List<ObjectExplorerClassifyService.FieldContext>{ source })
            );
            Test.stopTest();
        }
    }

    /**
     * カスタム項目の非分類属性を保持
     */
    @IsTest
    static void testPrepareCustomField() {
        System.runAs(testAdminUser) {
            Test.startTest();
            ObjectExplorerClassifyService.FieldContext prepared = preparation.prepareField(
                context(true),
                nativeRow(),
                new Map<Id, SObject>()
            );
            Map<String, Object> metadata = new Map<String, Object>{
                'fullName' => 'Account.Name',
                'label' => '維持',
                'length' => 80
            };
            ObjectExplorerClassifyService.FieldContext custom = preparation.prepareCustomField(
                prepared,
                new Map<String, Object>{ 'FullName' => 'Account.Name', 'Metadata' => metadata }
            );
            Assert.areEqual(80, custom.metadata.get('length'));
            Assert.areEqual('維持', custom.metadata.get('label'));
            Test.stopTest();
        }
    }

    /**
     * API応答の別項目へのマッピングを拒否
     */
    @IsTest
    static void testPrepareField2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Map<String, Object> row = nativeRow();
            row.put('DurableId', 'Account.Phone');
            try {
                preparation.prepareField(context(false), row, new Map<Id, SObject>());
                Assert.fail();
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('一致'));
            }
            Test.stopTest();
        }
    }

    /**
     * 所有者の競合を拒否
     */
    @IsTest
    static void testPrepareField3() {
        System.runAs(testAdminUser) {
            Test.startTest();
            ObjectExplorerClassifyService.FieldContext source = context(false);
            ((Map<String, Object>) source.change.get('original')).put('ownerId', String.valueOf(testAdminUser.Id));
            try {
                preparation.prepareField(source, nativeRow(), new Map<Id, SObject>());
                Assert.fail();
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('所有者'));
            }
            Test.stopTest();
        }
    }

    /**
     * 更新後の値不一致を拒否
     */
    @IsTest
    static void testVerifyField2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            ObjectExplorerClassifyService.FieldContext source = preparation.prepareField(
                context(false),
                nativeRow(),
                new Map<Id, SObject>()
            );
            Map<String, Object> row = nativeRow();
            row.put('ComplianceGroup', 'PII');
            try {
                preparation.verifyField(source, row, new Map<Id, SObject>());
                Assert.fail();
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('一致'));
            }
            Test.stopTest();
        }
    }

    /**
     * 送信済みの更新対象を完全名で抽出
     */
    @IsTest
    static void testSelectUpdates() {
        System.runAs(testAdminUser) {
            Test.startTest();
            ObjectExplorerClassifyService.FieldContext pending = context(false);
            pending.original.put('complianceGroup', '');
            pending.expected.put('complianceGroup', 'PII');
            pending.sent = true;
            Assert.areEqual(
                new Set<String>{ 'Account.Name' },
                results.selectUpdates(new List<ObjectExplorerClassifyService.FieldContext>{ pending })
                    .keySet()
            );
            Test.stopTest();
        }
    }

    /**
     * 未確定の項目にAPIの拒否理由を設定
     */
    @IsTest
    static void testFailPendingFields() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<ObjectExplorerClassifyService.FieldContext> rejected = rejectedFields();
            List<ObjectExplorerClassifyService.FieldContext> unchanged = results.failPendingFields(
                rejected,
                new SalesforceApiClient.IntegrationException('後続失敗')
            );
            Assert.areEqual('[OE-SAVE-REJECTED] APIによる更新拒否：拒否', unchanged[0].result.get('message'));
            Test.stopTest();
        }
    }

    /**
     * 項目ごとの処理結果を保存結果の一覧に変換
     */
    @IsTest
    static void testCreateSaveResults1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<ObjectExplorerClassifyService.FieldContext> rejected = rejectedFields();
            List<ObjectExplorerClassifyService.FieldContext> unchanged = results.failPendingFields(
                rejected,
                new SalesforceApiClient.IntegrationException('後続失敗')
            );
            Assert.areEqual(1, results.createSaveResults(unchanged).size());
            Test.stopTest();
        }
    }

    /**
     * 想定外の例外から内部情報を除いて項目エラーを返す
     */
    @IsTest
    static void testFailField() {
        System.runAs(testAdminUser) {
            Test.startTest();
            ObjectExplorerClassifyService.FieldContext pending = context(false);
            pending.original.put('complianceGroup', '');
            pending.expected.put('complianceGroup', 'PII');
            pending.sent = true;
            ObjectExplorerClassifyService.FieldContext unknown = results.failField(
                pending,
                new IllegalArgumentException('内部情報')
            );
            Assert.isFalse(((String) unknown.result.get('message')).contains('内部情報'));
            Assert.isTrue(((String) unknown.result.get('message')).contains('確認できません'));
            Test.stopTest();
        }
    }

    /**
     * 一括更新の通信失敗を変更行だけへ反映し確定済み・変更なしを保持
     */
    @IsTest
    static void testFailUpdates() {
        ObjectExplorerClassifyService.FieldContext pending = context(false);
        pending.expected.put('complianceGroup', 'PII');
        pending.sent = true;
        ObjectExplorerClassifyService.FieldContext completed = new ObjectExplorerClassifyService.FieldContext(pending);
        completed.fieldName = 'Phone';
        completed.completed = true;
        completed.result = new Map<String, Object>{'apiName' => 'Phone', 'success' => true};
        ObjectExplorerClassifyService.FieldContext unchanged = context(false);
        unchanged.fieldName = 'Description';
        ObjectExplorerClassifyService.FieldContext custom = new ObjectExplorerClassifyService.FieldContext(pending);
        custom.fieldName = 'Custom__c';
        custom.customField = true;
        List<ObjectExplorerClassifyService.FieldContext> contexts = new List<ObjectExplorerClassifyService.FieldContext>{custom, pending, completed, unchanged};

        System.runAs(testAdminUser) {
            Test.startTest();
            List<ObjectExplorerClassifyService.FieldContext> updated = results.failUpdates(contexts, new SalesforceApiClient.IntegrationException('一括通信失敗'));
            Test.stopTest();
            Assert.areEqual(contexts.size(), updated.size());
            Assert.areEqual(false, updated[0].result.get('success'));
            Assert.areEqual('Name', updated[1].fieldName);
            Assert.areEqual(false, updated[1].result.get('success'));
            Assert.isTrue(String.valueOf(updated[1].result.get('message')).contains('更新結果を確認できませんでした'));
            Assert.areEqual(completed.result, updated[2].result);
            Assert.areEqual(unchanged, updated[3]);
            Assert.isFalse(pending.completed);
            Assert.isTrue(updated[1].completed);
        }
    }

    /**
     * 結果未確定を拒否
     */
    @IsTest
    static void testCreateSaveResults2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                results.createSaveResults(new List<ObjectExplorerClassifyService.FieldContext>{ context(false) });
                Assert.fail();
            } catch (SalesforceApiClient.IntegrationException error) {
                Assert.isTrue(error.getMessage().contains('確認'));
            }
            Test.stopTest();
        }
    }

    /**
     * 個別更新が必要なカスタム項目だけを入力順で選択
     */
    @IsTest
    static void testGetCustomReadIndexes() {
        ObjectExplorerClassifyService.FieldContext changed = context(true);
        changed.expected = new Map<String, Object>{ 'businessStatus' => 'Active' };
        ObjectExplorerClassifyService.FieldContext completed = new ObjectExplorerClassifyService.FieldContext(changed);
        completed.completed = true;
        ObjectExplorerClassifyService.FieldContext unchanged = context(true);
        unchanged.expected = unchanged.original;
        ObjectExplorerClassifyService.FieldContext standard = new ObjectExplorerClassifyService.FieldContext(changed);
        standard.customField = false;
        List<ObjectExplorerClassifyService.FieldContext> contexts = new List<ObjectExplorerClassifyService.FieldContext>{
            changed, completed, unchanged, standard, new ObjectExplorerClassifyService.FieldContext(changed)
        };

        contexts[0].fieldName = 'First__c';
        contexts[4].fieldName = 'Second__c';
        System.runAs(testAdminUser) {
            Test.startTest();
            Map<String, Integer> indexes = results.getCustomReadIndexes(contexts);
            Test.stopTest();
            Assert.areEqual(new Map<String,Integer>{'Account.First__c'=>0,'Account.Second__c'=>4}, indexes);
            Assert.isFalse(changed.sent);
            Assert.areEqual(5, contexts.size());
        }
    }

    /**
     * 編集開始時の分類がnullなら保存準備を拒否
     */
    @IsTest
    static void testPrepareUpdate4() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Map<String, Object> baseline = service.snapshot(new Map<String, Object>());
            try {
                service.prepareUpdate(new Map<String, Object>(), null, baseline);
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('不正'));
            }
            Test.stopTest();
        }
    }

    /**
     * 編集後の分類がnullなら保存準備を拒否
     */
    @IsTest
    static void testPrepareUpdate5() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Map<String, Object> baseline = service.snapshot(new Map<String, Object>());
            try {
                service.prepareUpdate(new Map<String, Object>(), baseline, null);
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('不正'));
            }
            Test.stopTest();
        }
    }

    /**
     * 事前検証失敗時の他項目の保存準備
     */
    @IsTest
    static void testPrepareFields() {
        System.runAs(testAdminUser) {
            ObjectExplorerClassifyService.FieldContext valid = context(false);
            ObjectExplorerClassifyService.FieldContext missing = context(false);
            missing.fieldName = 'Missing__c';
            Test.startTest();
            List<ObjectExplorerClassifyService.FieldContext> prepared = preparation.prepareFields(new List<ObjectExplorerClassifyService.FieldContext>{ valid, missing }, new Map<String, Map<String, Object>>{ 'Name' => nativeRow() }, new Map<Id, SObject>());
            Test.stopTest();
            Assert.areEqual(2, prepared.size());
            Assert.areEqual('Account.Name', prepared[0].metadata.get('fullName'));
            Assert.isTrue(prepared[1].completed);
            Assert.areEqual(false, prepared[1].result.get('success'));
        }
    }

    /**
     * API により拒否された項目の結果
     * @return API により拒否された項目の結果
     */
    private static List<ObjectExplorerClassifyService.FieldContext> rejectedFields() {
        ObjectExplorerClassifyService.FieldContext pending = context(false);
        pending.original.put('complianceGroup', '');
        pending.expected.put('complianceGroup', 'PII');
        pending.sent = true;
        List<ObjectExplorerClassifyService.FieldContext> rejected = results.applyUpdateResults(
            new List<ObjectExplorerClassifyService.FieldContext>{ pending },
            new Map<String, String>{ 'Account.Name' => '拒否' }
        );
        return rejected;
    }

    /**
     * 分類項目の入力値の準備
     * @return 分類項目の入力値
     */
    private static Map<String, Object> values() {
        return new Map<String, Object>{
            'complianceGroup' => '',
            'securityClassification' => '',
            'businessStatus' => '',
            'ownerId' => ''
        };
    }

    /**
     * 分類項目のテスト条件
     * @param custom カスタム項目かどうか
     * @return 分類項目のテスト条件
     */
    private static ObjectExplorerClassifyService.FieldContext context(Boolean custom) {
        ObjectExplorerClassifyService.FieldContext value = new ObjectExplorerClassifyService.FieldContext();
        value.objectName = 'Account';
        value.fieldName = 'Name';
        value.customField = custom;
        value.definition = (FieldDefinition) JSON.deserialize(
            '{"QualifiedApiName":"Name","DurableId":"Account.Name"}',
            FieldDefinition.class
        );
        value.change = new Map<String, Object>{ 'original' => values(), 'draft' => values() };
        return value;
    }

    /**
     * 標準項目を表すテスト行
     * @return 標準項目を表すテスト行
     */
    private static Map<String, Object> nativeRow() {
        return new Map<String, Object>{
            'QualifiedApiName' => 'Name',
            'DurableId' => 'Account.Name',
            'ComplianceGroup' => null,
            'SecurityClassification' => null,
            'BusinessStatus' => null,
            'BusinessOwnerId' => null
        };
    }
}