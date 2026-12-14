/**
 * Sandboxマスキング画面
 */
@IsTest
public class SandboxMaskingServiceTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * Sandboxマスキング画面
     */
    private class MaskingEnvironment extends SandboxMaskingService.OrganizationContext {
        private Boolean sandbox;

        private MaskingEnvironment(Boolean sandbox) {
            this.sandbox = sandbox;
        }

        public override Boolean isSandbox() {
            return this.sandbox;
        }
    }

    /**
     * Sandbox判定とマスキング実行権限の不足を区別して通知
     */
    @IsTest
    static void testCheckAccess() {
        System.runAs(testAdminUser) {
            SandboxMaskingService service = new SandboxMaskingService();
            Test.startTest();
            service.checkAccess(true, true);
            for (Boolean allowed : new List<Boolean>{false, null}) {
                try {
                    service.checkAccess(allowed, true);
                    Assert.fail();
                } catch (SandboxMaskingService.MaskingException e) {
                    Assert.isTrue(e.getMessage().contains('Sandbox'));
                }
            }
            try {
                service.checkAccess(true, false);
                Assert.fail();
            } catch (SandboxMaskingService.MaskingException e) {
                Assert.isTrue(e.getMessage().contains('権限'));
            }
            Test.stopTest();
        }
    }

    /**
     * マスキング対象外のユーザーオブジェクトを拒否
     */
    @IsTest
    static void testGetObject() {
        System.runAs(testAdminUser) {
            SandboxMaskingService service = new SandboxMaskingService();
            Test.startTest();
            try {
                service.getObject('User');
                Assert.fail();
            } catch (SandboxMaskingService.MaskingException e) {
                Assert.isNotNull(e);
            }
            Test.stopTest();
        }
    }

    /**
     * オブジェクト別の画面候補と実行入口の制限を確認
     */
    @IsTest
    static void testGetObjects() {
        System.runAs(testAdminUser) {
            SandboxMaskingService service = new SandboxMaskingService();
            Set<String> objects = new Set<String>();
            Test.startTest();
            for (SandboxMaskingWrapper item : service.getObjects()) {
                objects.add(item.value);
            }
            Test.stopTest();
            for (Schema.SObjectType token : new List<Schema.SObjectType>{
                Account.SObjectType, Contact.SObjectType, Lead.SObjectType, Task.SObjectType, Event.SObjectType
            }) {
                Schema.DescribeSObjectResult info = token.getDescribe(SObjectDescribeOptions.DEFERRED);
                Assert.areEqual(info.isQueryable(), objects.contains(info.getName()));
            }
        }
    }

    /**
     * 固定対象とユーザーを追加候補から除外
     */
    @IsTest
    static void testAdditionalObjects() {
        System.runAs(testAdminUser) {
            Test.startTest();
            SandboxMaskingService service = new SandboxMaskingService();
            Set<String> choices = new Set<String>();
            for (SandboxMaskingWrapper option : service.additionalObjects()) {
                choices.add(option.value);
            }
            Assert.isFalse(choices.contains('User'));
            Assert.isFalse(choices.contains('Account'));
            Test.stopTest();
        }
    }

    /**
     * 追加対象の入力可能な項目を照合
     */
    @IsTest
    static void testResolveManualFields1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            SandboxMaskingService service = new SandboxMaskingService();
            Assert.isTrue(service.resolveManualFields(null).isEmpty());
            for (SandboxMaskingWrapper option : service.additionalObjects()) {
                if (option.value == 'Case' || option.value == 'Product2') {
                    assertAutomaticSelection(service, option.value, '');
                    assertAutomaticSelection(service, option.value, 'CreatedDate');
                }
            }
            try {
                service.resolveManualFields(new Map<String, String>{'Account' => 'Description', 'account' => 'Description'});
                Assert.fail();
            } catch (SandboxMaskingService.MaskingException expected) {
                Assert.isTrue(expected.getMessage().contains('同じオブジェクト'));
            }
            Test.stopTest();
        }
    }

    /**
     * 追加対象を含むバッチの実行順
     */
    @IsTest
    static void testRunOrder() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.areEqual(new List<String>{'Account','Contact','Lead','Task','Event','Case','Opportunity'},
                SandboxMaskingService.runOrder(new Set<String>{'Account','Opportunity','Case'}));
            Test.stopTest();
        }
    }

    /**
     * 自動対象の電話とメールを手動入力から除外
     */
    @IsTest
    static void testResolveManualFields2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            SandboxMaskingService service = new SandboxMaskingService();
            Assert.isTrue(service.resolveManualFields(new Map<String, String>{'Event' => ' , \n '}).isEmpty());
            Map<String, String> inputs = new Map<String, String>{'Contact' => 'Email, \r\nPhone', 'Task' => 'Description'};
            Map<String, List<String>> selected = service.resolveManualFields(inputs);
            Assert.isFalse(selected.containsKey('Contact'));
            Assert.areEqual(new List<String>{'Description'}, selected.get('Task'));
            Map<String, String> rules = service.rulesFor(service.getObject('Contact'), new List<String>{'LastName', 'Description'});
            Assert.areEqual('RECORD_ID', rules.get('LastName'));
            Assert.areEqual('MANUAL', rules.get('Description'));
            Test.stopTest();
        }
    }

    /**
     * 参照できる取引先と取引先責任者で項目ごとのマスキング方法を確認
     */
    @IsTest
    static void testGetFields() {
        System.runAs(testAdminUser) {
            SandboxMaskingService service = new SandboxMaskingService();
            ExpectedFields expectedFields = new ExpectedFields();
            Map<String, Map<String, String>> rules = expectedFields.fixedRules(service.hasPersonAccounts());
            Test.startTest();
            for (SandboxMaskingWrapper objectOption : service.getObjects()) {
                Map<String, String> fixed = rules.get(objectOption.value);
                if (fixed == null) {
                    continue;
                }
                Schema.DescribeSObjectResult info = service.getObject(objectOption.value);
                Map<String, Schema.SObjectField> fields = info.fields.getMap();
                Set<String> expected = expectedFields.existingFieldNames(fields, fixed.keySet());
                Set<String> actual = new Set<String>();
                for (SandboxMaskingWrapper item : service.getFields(info)) {
                    actual.add(item.value);
                    if (expected.contains(item.value)) {
                        Assert.areEqual(new List<String>{fixed.get(item.value)}, item.methods);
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
     * 個人取引先の有効・無効に応じた項目選択
     */
    @IsTest
    static void testCustomerRules() {
        System.runAs(testAdminUser) {
            SandboxMaskingStandardRules rules = new SandboxMaskingStandardRules();
            Test.startTest();
            Map<String, String> business = rules.customerRules(Account.SObjectType, false);
            Map<String, String> person = rules.customerRules(Account.SObjectType, true);
            Test.stopTest();
            Assert.isFalse(business.containsKey('PersonEmail'));
            Assert.areEqual('EMAIL', person.get('PersonEmail'));
            Assert.areEqual('RECORD_ID', person.get('LastName'));
            Assert.areEqual(business.get('Name'), person.get('Name'));
        }
    }

    /**
     * 自動採番と未定義項目を候補から除く
     */
    @IsTest
    static void testWritableFields() {
        System.runAs(testAdminUser) {
            SandboxMaskingObjectService service = new SandboxMaskingObjectService();
            Test.startTest();
            Set<String> fields = service.writableFields(Case.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED),
                new Set<String>{'CaseNumber', 'Subject', 'Unknown__c'});
            Assert.areEqual(new Set<String>{'Subject'}, fields);
            Test.stopTest();
        }
    }

    /**
     * 未定義項目と読み取り専用項目を一括で拒否
     */
    @IsTest
    static void testValidatedNames() {
        System.runAs(testAdminUser) {
            SandboxMaskingManualFieldService service = new SandboxMaskingManualFieldService();
            Test.startTest();
            try {
                service.validatedNames(ContentVersion.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED), new List<String>{'MissingFieldForMasking__c', 'FileExtension'});
                Assert.fail();
            } catch (SandboxMaskingService.MaskingException expected) {
                Assert.isTrue(expected.getMessage().contains('MissingFieldForMasking__c'));
                Assert.isTrue(expected.getMessage().contains('FileExtension'));
            }
            Test.stopTest();
        }
    }

    /**
     * 長文を含む追加項目の長さに合わせたスコープ
     */
    @IsTest
    static void testScopeSize() {
        System.runAs(testAdminUser) {
            SandboxMaskingService service = new SandboxMaskingService();
            Test.startTest();
            Assert.areEqual(200, service.scopeSize('Account', null));
            Assert.areEqual(50, service.scopeSize('Task', new List<String>()));
            Integer length = Account.Description.getDescribe().getLength();
            Assert.areEqual(Math.min(200, Math.max(1, 500000 / length)), service.scopeSize('Account', new List<String>{'Description'}));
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
        private Map<String, Map<String, String>> fixedRules(Boolean personAccounts) {
            Map<String, String> account = new Map<String, String>{
                'Name'=>'TEXT', 'Phone'=>'PHONE', 'Fax'=>'PHONE', 'BillingStreet'=>'STREET', 'ShippingStreet'=>'STREET'
            };
            if (personAccounts) {
                account.putAll(new Map<String, String>{'LastName'=>'RECORD_ID', 'FirstName'=>'FIRST_NAME',
                    'PersonEmail'=>'EMAIL', 'PersonMailingStreet'=>'STREET', 'PersonOtherStreet'=>'STREET'});
            }
            return new Map<String, Map<String, String>>{
                'Account' => account,
                'Contact' => new Map<String, String>{
                    'FirstName'=>'FIRST_NAME', 'LastName'=>'RECORD_ID', 'MailingStreet'=>'STREET', 'OtherStreet'=>'STREET',
                    'Phone'=>'PHONE', 'Email'=>'EMAIL'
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
     * @param service 受付時の項目検証
     * @param name 実行組織で利用できる追加対象
     * @param input 空欄または対象外の日時項目
     */
    private static void assertAutomaticSelection(SandboxMaskingService service, String name, String input) {
        Map<String, String> automatic = service.rulesFor(service.getObject(name));
        try {
            Map<String, List<String>> selection = service.resolveManualFields(new Map<String, String>{name => input});
            Assert.isFalse(automatic.isEmpty());
            Assert.areEqual(new List<String>(), selection.get(name));
        } catch (SandboxMaskingService.MaskingException expected) {
            Assert.isTrue(automatic.isEmpty());
            Assert.isTrue(expected.getMessage().contains(name));
            Assert.isTrue(expected.getMessage().contains('項目を指定'));
        }
    }
}