/**
 * マスキングの実行条件と項目別ルールテスト
 */
@IsTest
public class SandboxMaskingServiceTest {
    /** テストで選択した組織区分を非同期処理まで引き継ぐ。 */
    private class MaskingEnvironment extends SandboxMaskingService.OrganizationContext {
        private Boolean sandbox;

        private MaskingEnvironment(Boolean sandbox) {
            this.sandbox = sandbox;
        }

        public override Boolean isSandbox() {
            return this.sandbox;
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
     * マスキング対象と項目の判定
     */
    @IsTest
    static void testCheckAccess() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingService service = new SandboxMaskingService();
            service.checkAccess(true, true);
            for (Boolean allowed : new List<Boolean>{false, null}) {
                try {
                    service.checkAccess(allowed, true);
                    Assert.fail('組織を拒否');
                } catch (SandboxMaskingService.MaskingException e) {
                    Assert.isTrue(e.getMessage().contains('Sandbox'));
                }
            }
            try {
                service.checkAccess(true, false);
                Assert.fail('権限なしを拒否');
            } catch (SandboxMaskingService.MaskingException e) {
                Assert.isTrue(e.getMessage().contains('権限'));
            }
        }
    }

    /**
     * マスキング対象と項目の判定
     */
    @IsTest
    static void testGetObject() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingService service = new SandboxMaskingService();
            try {
                service.getObject('User');
                Assert.fail('対象外のオブジェクトを拒否');
            } catch (SandboxMaskingService.MaskingException e) {
                Assert.isNotNull(e);
            }
        }
    }

    /**
     * オブジェクト別の画面候補と実行入口の制限を確認
     */
    @IsTest
    static void testGetObjects() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingService service = new SandboxMaskingService();
            Set<String> objects = new Set<String>();
            for (SandboxMaskingWrapper item : service.getObjects()) {
                objects.add(item.value);
            }
            for (Schema.SObjectType token : new List<Schema.SObjectType>{
                Account.SObjectType, Contact.SObjectType, Lead.SObjectType, Task.SObjectType, Event.SObjectType
            }) {
                Schema.DescribeSObjectResult info = token.getDescribe(SObjectDescribeOptions.DEFERRED);
                Assert.areEqual(info.isQueryable() && info.isAccessible() && info.isUpdateable(), objects.contains(info.getName()));
            }
        }
    }

    /**
     * 固定対象とユーザーを追加候補から除外
     */
    @IsTest
    static void testAdditionalObjects() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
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
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Test.startTest();
            SandboxMaskingService service = new SandboxMaskingService();
            Assert.isTrue(service.resolveManualFields(null).isEmpty());
            for (SandboxMaskingWrapper option : service.additionalObjects()) {
                if (option.value == 'Case' || option.value == 'Product2') {
                    assertAutomaticSelection(service, option.value);
                }
            }
            try {
                service.resolveManualFields(new Map<String, String>{'Account' => 'Description', 'account' => 'Description'});
                Assert.fail('同じ対象を二重に登録しない');
            } catch (SandboxMaskingService.MaskingException expected) {
                Assert.isTrue(expected.getMessage().contains('同じオブジェクト'));
            }
            Test.stopTest();
        }
    }

    /**
     * 手動欄を空にできるのは自動対象のある追加オブジェクトだけ
     * @param service 受付時の項目検証
     * @param name 実行組織で利用できる追加対象
     */
    private static void assertAutomaticSelection(SandboxMaskingService service, String name) {
        Map<String, String> automatic = service.rulesFor(service.getObject(name));
        try {
            Map<String, List<String>> selection = service.resolveManualFields(new Map<String, String>{name => ''});
            Assert.isFalse(automatic.isEmpty(), '自動対象のある追加オブジェクトを受理');
            Assert.areEqual(new List<String>(), selection.get(name));
        } catch (SandboxMaskingService.MaskingException expected) {
            Assert.isTrue(automatic.isEmpty());
            Assert.isTrue(expected.getMessage().contains(name));
            Assert.isTrue(expected.getMessage().contains('項目を指定'));
        }
    }

    /**
     * 追加対象を含むバッチの実行順
     */
    @IsTest
    static void testRunOrder() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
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
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Test.startTest();
            SandboxMaskingService service = new SandboxMaskingService();
            Assert.isTrue(service.resolveManualFields(new Map<String, String>{'Event' => ' , \n '}).isEmpty());
            Map<String, String> inputs = new Map<String, String>{'Contact' => 'Email, \r\nPhone', 'Task' => 'Description'};
            Map<String, List<String>> selected = service.resolveManualFields(inputs);
            Assert.isFalse(selected.containsKey('Contact'), 'メール・電話は手動指定から除外');
            Assert.areEqual(new List<String>{'Description'}, selected.get('Task'));
            Test.stopTest();
        }
    }

    /**
     * 参照できる取引先と取引先責任者で項目ごとのマスキング方法を確認
     */
    @IsTest
    static void testGetFields() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingService service = new SandboxMaskingService();
            ExpectedFields expectedFields = new ExpectedFields();
            Map<String, Map<String, String>> rules = expectedFields.fixedRules(service.hasPersonAccounts());
            for (SandboxMaskingWrapper objectOption : service.getObjects()) {
                Map<String, String> fixed = rules.get(objectOption.value);
                if (fixed == null) {
                    continue;
                }
                Schema.DescribeSObjectResult info = service.getObject(objectOption.value);
                Map<String, Schema.SObjectField> fields = info.fields.getMap();
                Set<String> expected = expectedFields.existingFieldNames(fields, fixed.keySet());
                Boolean permitted = expectedFields.canMaskFields(fields, expected);
                try {
                    Set<String> actual = new Set<String>();
                    for (SandboxMaskingWrapper item : service.getFields(info)) {
                        actual.add(item.value);
                        if (expected.contains(item.value)) {
                            Assert.areEqual(new List<String>{fixed.get(item.value)}, item.methods, objectOption.value + '.' + item.value);
                        } else {
                            Schema.DisplayType kind = fields.get(item.value).getDescribe().getType();
                            Assert.isTrue(kind == Schema.DisplayType.Email || kind == Schema.DisplayType.Phone, '自動対象の型 ' + objectOption.value + '.' + item.value);
                        }
                    }
                    Assert.isTrue(permitted);
                    Assert.isTrue(actual.containsAll(expected));
                } catch (SandboxMaskingService.MaskingException e) {
                    Assert.isFalse(permitted);
                    Assert.isTrue(e.getMessage().contains('権限'));
                }
            }
        }
    }

    /**
     * 個人取引先の有効・無効に応じた項目選択
     */
    @IsTest
    static void testCustomerRules() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingStandardRules rules = new SandboxMaskingStandardRules();
            Map<String, String> business = rules.customerRules(Account.SObjectType, false);
            Map<String, String> person = rules.customerRules(Account.SObjectType, true);
            Assert.isFalse(business.containsKey('PersonEmail'));
            Assert.areEqual('EMAIL', person.get('PersonEmail'));
            Assert.areEqual('RECORD_ID', person.get('LastName'));
            Assert.areEqual(business.get('Name'), person.get('Name'));
        }
    }

    /**
     * 利用できない任意項目の除外と読み取り専用項目の拒否
     */
    @IsTest
    static void testValidateFixedFields() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingStandardRules service = new SandboxMaskingStandardRules();
            Map<String, String> rules = new Map<String, String>{'Phone' => 'PHONE', 'PersonEmail' => 'EMAIL'};
            service.validateFixedFields(rules, new Map<String, Schema.SObjectField>{'Phone' => Account.Phone});
            Assert.areEqual(new Map<String, String>{'Phone' => 'PHONE'}, rules);
            try {
                service.validateFixedFields(new Map<String, String>{'Id' => 'TEXT'}, new Map<String, Schema.SObjectField>{'Id' => Account.Id});
                Assert.fail('読み取り専用項目を更新対象にしない');
            } catch (SandboxMaskingService.MaskingException expected) {
                Assert.isTrue(expected.getMessage().contains('権限'));
            }
        }
    }

    /**
     * 手動項目の更新権限と一意制約
     */
    @IsTest
    static void testManualFieldError() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingManualFieldService service = new SandboxMaskingManualFieldService();
            Assert.isNull(service.manualFieldError(true, false));
            Assert.isTrue(service.manualFieldError(false, false).contains('参照・更新'));
            Assert.isTrue(service.manualFieldError(true, true).contains('一意'));
        }
    }

    /**
     * 未定義項目と読み取り専用項目を一括で拒否
     */
    @IsTest
    static void testValidatedNames() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingManualFieldService service = new SandboxMaskingManualFieldService();
            try {
                service.validatedNames(ContentVersion.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED), new List<String>{'MissingFieldForMasking__c', 'FileExtension'});
                Assert.fail('無効な手動項目を拒否');
            } catch (SandboxMaskingService.MaskingException expected) {
                Assert.isTrue(expected.getMessage().contains('MissingFieldForMasking__c'));
                Assert.isTrue(expected.getMessage().contains('FileExtension'));
            }
        }
    }

    /**
     * 長文を含む追加項目の長さに合わせたスコープ
     */
    @IsTest
    static void testScopeSize() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingService service = new SandboxMaskingService();
            Assert.areEqual(200, service.scopeSize('Account', null));
            Assert.areEqual(50, service.scopeSize('Task', new List<String>()));
            Integer length = Account.Description.getDescribe().getLength();
            Assert.areEqual(Math.min(200, Math.max(1, 500000 / length)), service.scopeSize('Account', new List<String>{'Description'}));
        }
    }

    /** スキーマから期待する固定項目と権限を照合する。 */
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

        /**
         * テスト対象の固定項目を一括して読み書きできるか照合
         * @param fields 組織の項目定義
         * @param expected 存在する固定項目
         * @return 全項目を読み書きできる場合は true
         */
        private Boolean canMaskFields(Map<String, Schema.SObjectField> fields, Set<String> expected) {
            for (String name : expected) {
                Schema.DescribeFieldResult field = fields.get(name).getDescribe();
                if (!field.isAccessible() || !field.isUpdateable()) {
                    return false;
                }
            }
            return true;
        }
    }
}