/**
 * Sandboxマスキング画面
 */
@IsTest
public with sharing class SandboxMaskingServiceTest {
    private static SandboxMaskingObjectService objects = new SandboxMaskingObjectService(new SandboxMaskingSelector());
    private static SandboxMaskingService service = new SandboxMaskingService(objects);
    private static SandboxMaskingService.PreviewBuilder builder = new SandboxMaskingService.PreviewBuilder(service);

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * Sandboxマスキング画面
     */
    private class MaskingEnvironment extends SandboxMaskingService.OrganizationContext {
        private Boolean sandbox;

        /**
         * マスキングの実行環境の設定
         * @param sandbox Sandboxとして判定する場合はtrue
         */
        private MaskingEnvironment(Boolean sandbox) {
            this.sandbox = sandbox;
        }

        /**
         * 指定した環境での実行可否判定に使う組織区分
         * @return Sandbox として扱う場合は true
         */
        public override Boolean isSandbox() {
            return this.sandbox;
        }
    }

    /**
     * Sandbox以外と環境不明の場合に実行を拒否
     */
    @IsTest
    static void testCheckAccess() {
        System.runAs(testAdminUser) {
            Test.startTest();
            service.checkAccess(true, true);
            for (Boolean allowed : new List<Boolean>{ false, null }) {
                try {
                    service.checkAccess(allowed, true);
                    Assert.fail();
                } catch (SandboxMaskingService.MaskingException e) {
                    Assert.isTrue(e.getMessage().contains('Sandbox'));
                }
                try {
                    service.checkAccess(true, allowed);
                    Assert.fail();
                } catch (SandboxMaskingService.MaskingException e) {
                    Assert.isTrue(e.getMessage().contains('すべてのデータの編集'));
                }
            }
            Test.stopTest();
        }
    }

    /**
     * マスキング対象外のユーザーオブジェクトを拒否
     */
    @IsTest
    static void testGetAdditionalObject1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                service.getAdditionalObject('User');
                Assert.fail();
            } catch (SandboxMaskingService.MaskingException e) {
                Assert.isTrue(e.getMessage().contains('選択したオブジェクトを更新できません'));
            }
            Test.stopTest();
        }
    }

    /**
     * 自動対象の有無と手動指定の重複・優先順位を確認
     */
    @IsTest
    static void testResolveManualFields() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 追加対象の入力可能な項目を照合
            Assert.isTrue(service.resolveManualFields(null).isEmpty());
            for (SandboxMaskingWrapper option : objects.listAdditional()) {
                if (option.value == 'Case' || option.value == 'Product2') {
                    assertAutomaticSelection(option.value, '');
                    try {
                        service.resolveManualFields(new Map<String, String>{ option.value => 'CreatedDate' });
                        Assert.fail();
                    } catch (SandboxMaskingService.MaskingException e) {
                        Assert.isTrue(e.getMessage().contains('CreatedDate'));
                    }
                }
            }
            try {
                service.resolveManualFields(new Map<String, String>{
                    'Account' => 'Description',
                    'account' => 'Description'
                });
                Assert.fail();
            } catch (SandboxMaskingService.MaskingException e) {
                Assert.isTrue(e.getMessage().contains('同じオブジェクト'));
            }

            // 自動対象の電話とメールを手動入力から除外
            Assert.isTrue(service.resolveManualFields(new Map<String, String>{ 'Event' => ' , \n ' }).isEmpty());
            Map<String, String> inputs = new Map<String, String>{
                'Contact' => 'Email, \r\nPhone',
                'Task' => 'Description'
            };
            Map<String, List<String>> selected = service.resolveManualFields(inputs);
            Assert.isFalse(selected.containsKey('Contact'));
            Assert.areEqual(new List<String>{ 'Description' }, selected.get('Task'));
            Map<String, String> rules = service.getRulesFor(objects.describeTarget('Contact'), new List<String>{
                'LastName',
                'Description'
            });
            Assert.areEqual('RECORD_ID', rules.get('LastName'));
            Assert.areEqual('MANUAL', rules.get('Description'));
            Test.stopTest();
        }
    }

    /**
     * 追加対象を含むバッチの実行順
     */
    @IsTest
    static void testGetRunOrder() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.areEqual(
                new List<String>{ 'Account', 'Contact', 'Lead', 'Task', 'Event', 'Case', 'Opportunity' },
                SandboxMaskingService.getRunOrder(new Set<String>{ 'Account', 'Opportunity', 'Case' })
            );
            Test.stopTest();
        }
    }

    /**
     * 参照できる取引先と取引先責任者で項目ごとのマスキング方法を確認
     */
    @IsTest
    static void testGetFields() {
        System.runAs(testAdminUser) {
            ExpectedFields expectedFields = new ExpectedFields();
            Map<String, Map<String, String>> rules = expectedFields.getFixedRules(
                SandboxMaskingStandardRules.usesPersonAccounts()
            );
            Test.startTest();
            for (String objectName : rules.keySet()) {
                Map<String, String> fixed = rules.get(objectName);
                Schema.DescribeSObjectResult info = objects.describeTarget(objectName);
                Map<String, Schema.SObjectField> fields = info.fields.getMap();
                Set<String> expected = expectedFields.existingFieldNames(fields, fixed.keySet());
                Set<String> actual = new Set<String>();
                for (SandboxMaskingWrapper item : service.getFields(info)) {
                    actual.add(item.value);
                    if (expected.contains(item.value)) {
                        Assert.areEqual(new List<String>{ fixed.get(item.value) }, item.methods);
                    } else {
                        Schema.DisplayType kind = fields.get(item.value).getDescribe().getType();
                        Assert.isTrue(kind == Schema.DisplayType.Email || kind == Schema.DisplayType.Phone);
                    }
                }
                Assert.isTrue(actual.containsAll(expected));
            }
            Test.stopTest();
        }
    }

    /**
     * 長文を含む追加項目の長さに合わせたスコープ
     */
    @IsTest
    static void testCalculateScopeSize() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.areEqual(200, service.calculateScopeSize('Account', null));
            Assert.areEqual(50, service.calculateScopeSize('Task', new List<String>()));
            Integer length = Account.Description.getDescribe().getLength();
            Integer size = service.calculateScopeSize('Account', new List<String>{ 'Description' });
            // 長文を含む場合に文字数上限内で最大件数を取得し、短い項目では通常の上限を維持
            Assert.isTrue(size > 0 && size <= 200);
            Assert.isTrue(size * length <= 500000);
            Assert.isTrue(size == 200 || (size + 1) * length > 500000);
            Assert.areEqual(200, service.calculateScopeSize('Account', new List<String>{ 'Phone' }));
            Assert.areEqual(50, service.calculateScopeSize('Event', new List<String>{ 'Subject' }));
            Test.stopTest();
        }
    }

    /**
     * Sandboxマスキング画面
     */
    private class ExpectedFields {
        /**
         * オブジェクトごとに定めた固定の置換ルール
         * @param personAccounts 個人取引先が有効な場合は true
         * @return API名別の固定項目と置換ルール
         */
        private Map<String, Map<String, String>> getFixedRules(Boolean personAccounts) {
            Map<String, String> account = new Map<String, String>{
                'Name' => 'TEXT',
                'Phone' => 'PHONE',
                'Fax' => 'PHONE',
                'BillingStreet' => 'STREET',
                'ShippingStreet' => 'STREET'
            };
            if (personAccounts) {
                account.putAll(new Map<String, String>{
                    'LastName' => 'RECORD_ID',
                    'FirstName' => 'FIRST_NAME',
                    'PersonEmail' => 'EMAIL',
                    'PersonMailingStreet' => 'STREET',
                    'PersonOtherStreet' => 'STREET'
                });
            }
            return new Map<String, Map<String, String>>{
                'Account' => account,
                'Contact' => new Map<String, String>{
                    'FirstName' => 'FIRST_NAME',
                    'LastName' => 'RECORD_ID',
                    'MailingStreet' => 'STREET',
                    'OtherStreet' => 'STREET',
                    'Phone' => 'PHONE',
                    'Email' => 'EMAIL'
                }
            };
        }

        /**
         * 組織に存在する固定項目の API 名
         * @param fields 組織の項目定義
         * @param names 照合する項目名
         * @return 組織で利用できる項目名
         */
        private Set<String> existingFieldNames(Map<String, Schema.SObjectField> fields, Set<String> names) {
            Set<String> existing = new Set<String>();
            for (String name : names) {
                if (fields.containsKey(name)) {
                    existing.add(name);
                }
            }
            return existing;
        }
    }

    /** 許可された環境でのマスキングを検証する。 */
    public static void useSandbox() {
        SandboxMaskingService.currentOrganization = new MaskingEnvironment(true);
    }

    /** 対象外環境での実行拒否を検証する。 */
    public static void useNonSandbox() {
        SandboxMaskingService.currentOrganization = new MaskingEnvironment(false);
    }

    /**
     * 手動欄を空にできるのは自動対象のある追加オブジェクトだけ
     * @param name 実行組織で利用できる追加対象
     * @param input 空欄または対象外の日時項目
     */
    private static void assertAutomaticSelection(String name, String input) {
        Map<String, String> automatic = service.getRulesFor(objects.describeTarget(name), null);
        try {
            Map<String, List<String>> selection = service.resolveManualFields(new Map<String, String>{ name => input });
            Assert.isFalse(automatic.isEmpty());
            Assert.areEqual(new List<String>(), selection.get(name));
        } catch (SandboxMaskingService.MaskingException e) {
            Assert.isTrue(automatic.isEmpty());
            Assert.isTrue(e.getMessage().contains(name));
            Assert.isTrue(e.getMessage().contains('項目を指定'));
        }
    }

    /**
     * Sandboxでも実効権限を取得できない場合は更新を拒否
     */
    @IsTest
    static void testRequireAccess() {
        System.runAs(testAdminUser) {
            useSandbox();
            SandboxMaskingService target = new SandboxMaskingService(objects);
            Test.startTest();
            for (
                List<UserPermissionAccess> missing : new List<List<UserPermissionAccess>>{
                    null,
                    new List<UserPermissionAccess>()
                }
            ) {
                try {
                    target.requireAccess(missing);
                    Assert.fail();
                } catch (SandboxMaskingService.MaskingException e) {
                    Assert.isTrue(e.getMessage().contains('すべてのデータの編集'));
                }
            }
            Test.stopTest();
        }
    }

    /**
     * 追加対象に指定された既定の取引先を拒否
     */
    @IsTest
    static void testGetAdditionalObject2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.areEqual(Product2.SObjectType, service.getAdditionalObject('Product2').getSObjectType());
            try {
                service.getAdditionalObject('Account');
                Assert.fail();
            } catch (SandboxMaskingService.MaskingException e) {
                Assert.areEqual('既定の対象です。', e.getMessage());
            }
            Test.stopTest();
        }
    }

    /**
     * 重複する追加候補も入力件数に含め、20件まで許可
     */
    @IsTest
    static void testValidatePreviewNames() {
        System.runAs(testAdminUser) {
            List<String> names = new List<String>();
            for (Integer i = 0; i < 20; i++) {
                names.add('Case');
            }
            Test.startTest();
            Set<String> accepted = builder.validatePreviewNames(names);
            names.add('Case');
            try {
                builder.validatePreviewNames(names);
                Assert.fail();
            } catch (SandboxMaskingService.MaskingException e) {
                Assert.isTrue(e.getMessage().contains('20件'));
            }
            Test.stopTest();
            Assert.areEqual(new Set<String>{ 'Case' }, accepted);
        }
    }

    /**
     * 空の追加候補と既定対象の表示条件
     */
    @IsTest
    static void testBuildPreview() {
        System.runAs(testAdminUser) {
            List<SandboxMaskingService.TargetCount> rows = new List<SandboxMaskingService.TargetCount>{
                new SandboxMaskingService.TargetCount(objects.describeTarget('Account'), 0)
            };
            Map<String, List<String>> initial = new Map<String, List<String>>{
                'Account' => new List<String>{ 'Description' }
            };
            Test.startTest();
            Map<String, SandboxMaskingPreviewWrapper> configured = builder.buildPreview(
                rows,
                initial,
                SandboxMaskingService.PreviewMode.CONFIGURED
            );
            Map<String, SandboxMaskingPreviewWrapper> automatic = builder.buildPreview(
                rows,
                initial,
                SandboxMaskingService.PreviewMode.AUTOMATIC_ONLY
            );
            Test.stopTest();
            Assert.areEqual(initial.get('Account'), configured.get('Account').initialFieldNames);
            Assert.isTrue(automatic.isEmpty());
        }
    }

    /** 個人取引先に対応する取引先責任者だけを重複処理から除外 */
    @IsTest
    static void testGetRecordFilter() {
        System.runAs(testAdminUser) {
            Boolean personAccounts = Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED)
                .fields.getMap()
                .containsKey('IsPersonAccount');
            Test.startTest();
            Assert.areEqual('', service.getRecordFilter('Account'));
            Assert.areEqual(personAccounts ? ' WHERE IsPersonAccount = false' : '', service.getRecordFilter('Contact'));
            Test.stopTest();
        }
    }
}