/**
 * ユーザー作成アシスタント画面
 */
@IsTest
private with sharing class UserCreateAssistantFieldInputTest {

    private static UserCreateAssistantFieldInput input = new UserCreateAssistantFieldInput();
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * クライアントからの固定項目の書き換え要求を拒否
     */
    @IsTest
    static void testApplyChanges1() {
        User source = new User(Id = testAdminUser.Id, ProfileId = UserInfo.getProfileId());
        String changes = JSON.serialize(new Map<String, Object>{
            'ProfileId' => UserInfo.getProfileId(), 'IsActive' => true, 'Alias' => 'ucatest',
            'LastName' => '固定項目試験', 'Username' => 'draft@example.com', 'Email' => 'draft@example.com',
            'TimeZoneSidKey' => 'Asia/Tokyo', 'LocaleSidKey' => UserInfo.getLocale(),
            'LanguageLocaleKey' => UserInfo.getLanguage(), 'EmailEncodingKey' => 'UTF-8'
        });

        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                input.applyChanges(source, changes, UserCreateAssistantFieldInput.Side.TARGET);
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isNotNull(e.getMessage());
            }
            Test.stopTest();
        }
    }

    /**
     * フォーム外の項目・表記違いの項目名の拒否
     */
    @IsTest
    static void testApplyChanges2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            for (String name : new List<String>{ 'ContactId', 'UserLicenseId', 'lastname', 'UnknownUserField__c' }) {
                User draft = new User();
                try {
                    input.applyChanges(draft, JSON.serialize(new Map<String,Object>{name => null}), UserCreateAssistantFieldInput.Side.SOURCE);
                    Assert.fail();
                } catch (AuraHandledException expected) {
                    Assert.isTrue(draft.getPopulatedFieldsAsMap().isEmpty());
                }
            }
            Test.stopTest();
        }
    }

    /**
     * 参照モードの要求に含まれたコピー元変更を拒否
     */
    @IsTest
    static void testCheckSourceUnchanged() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                input.checkSourceUnchanged('{"Email":"change@example.com"}');
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isNotNull(e.getMessage());
            }
            Test.stopTest();
        }
    }

    /**
     * すべての入力が空なら、新規ユーザーの必須値を拒否
     */
    @IsTest
    static void testApplyChanges3() {
        User source = new User(Id = testAdminUser.Id, ProfileId = UserInfo.getProfileId());

        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                input.applyChanges(source, '{}', UserCreateAssistantFieldInput.Side.TARGET);
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isNotNull(e.getMessage());
            }
            Test.stopTest();
        }
    }

    /**
     * 数値、日付、日時、時刻を項目型に合わせて変換
     */
    @IsTest
    static void testConvertValue1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // Salesforce 項目の精度による整数・小数の変換
            Object employees = input.convertValue(Account.NumberOfEmployees.getDescribe(), '12');
            Object revenue = input.convertValue(Account.AnnualRevenue.getDescribe(), '12345.67');

            Assert.areEqual(12, employees);
            Assert.areEqual(Decimal.valueOf('12345.67'), revenue);

            // 日付・日時・時刻の精度とタイムゾーンを維持
            Object day = input.convertValue(Opportunity.CloseDate.getDescribe(), '2025-01-15');
            Object instant = input.convertValue(User.CreatedDate.getDescribe(), '2025-01-15T05:30:42.000Z');
            Object clock = input.convertValue(BusinessHours.MondayStartTime.getDescribe(), '14:30:42.123Z');

            Assert.areEqual(Date.newInstance(2025, 1, 15), day);
            Assert.areEqual(Datetime.newInstanceGMT(2025, 1, 15, 5, 30, 42), instant);
            Assert.areEqual(Time.newInstance(14, 30, 42, 123), clock);
            Test.stopTest();
        }
    }

    /**
     * 時刻の範囲・形式が不正な入力を保存対象から除外
     */
    @IsTest
    static void testConvertValue2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                input.convertValue(BusinessHours.MondayStartTime.getDescribe(), 'not-a-time');
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isNotNull(e.getMessage());
            }
            Test.stopTest();
        }
    }

    /**
     * コピー元で編集した文字列・参照値・項目クリアを適用
     */
    @IsTest
    static void testApplyChanges4() {
        User record = new User(Department = '変更前', LastName = '元の姓');
        String changes = JSON.serialize(new Map<String, Object>{ 'Department' => '', 'LastName' => '変更後', 'ManagerId' => testAdminUser.Id });

        System.runAs(testAdminUser) {
            Test.startTest();
            input.applyChanges(record, changes, UserCreateAssistantFieldInput.Side.SOURCE);
            Test.stopTest();
            Assert.isNull(record.Department);
            Assert.areEqual('変更後', record.LastName);
            Assert.areEqual(testAdminUser.Id, record.ManagerId);
        }
    }

    /**
     * 暗号化項目の直接指定の拒否
     */
    @IsTest
    static void testApplyChanges5() {
        System.runAs(testAdminUser) {
            String excludedName = 'UnavailableUserField';
            for (Schema.SObjectField token : User.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).fields.getMap().values()) {
                Schema.DescribeFieldResult field = token.getDescribe();
                if (field.isEncrypted() || field.getType() == Schema.DisplayType.EncryptedString) {
                    excludedName = field.getName();
                    break;
                }
            }
            String payload = JSON.serialize(new Map<String, Object>{ excludedName => '入力検証' });
            Test.startTest();
            for (UserCreateAssistantFieldInput.Side side : UserCreateAssistantFieldInput.Side.values()) {
                User draft = new User();
                try {
                    new UserCreateAssistantFieldInput().applyChanges(draft, payload, side);
                    Assert.fail();
                } catch (AuraHandledException expected) {
                    Assert.isFalse(draft.getPopulatedFieldsAsMap().containsKey(excludedName));
                }
            }
            Test.stopTest();
        }
    }
}