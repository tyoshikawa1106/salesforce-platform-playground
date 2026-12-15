/**
 * Sandboxマスキングの標準項目
 */
@IsTest
public class SandboxMaskingStandardRulesTest {

    private static SandboxMaskingStandardRules service = new SandboxMaskingStandardRules();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 個人取引先の有効判定と個人メール項目の有無を照合
     */
    @IsTest
    static void testUsesPersonAccounts() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Boolean enabled = SandboxMaskingStandardRules.usesPersonAccounts();
            Test.stopTest();
            Assert.areEqual(Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).fields.getMap().containsKey('PersonEmail'), enabled);
        }
    }

    /**
     * 個人用の置換規則が法人用の規則に混入しないことを確認
     */
    @IsTest
    static void testCustomerRules() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Map<String, String> person = service.customerRules(Account.SObjectType, true);
            Map<String, String> business = service.customerRules(Account.SObjectType, false);
            Test.stopTest();
            Assert.areEqual('EMAIL', person.get('PersonEmail'));
            Assert.areEqual('RECORD_ID', person.get('LastName'));
            Assert.areEqual(business.get('Name'), person.get('Name'));
            Assert.areEqual('TEXT', business.get('Name'));
            Assert.isFalse(business.containsKey('PersonEmail'));
        }
    }

    /**
     * 顧客、活動、追加対象ごとの置換方法と更新不可項目の除外を確認
     */
    @IsTest
    static void testFixedRules() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Map<String, String> accountRules = service.fixedRules(Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED));
            Map<String, String> leadRules = service.fixedRules(Lead.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED));
            Map<String, String> contactRules = service.fixedRules(Contact.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED));
            Map<String, String> taskRules = service.fixedRules(Task.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED));
            Map<String, String> eventRules = service.fixedRules(Event.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED));
            Map<String, String> product2Rules = service.fixedRules(Product2.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED));
            Map<String, String> caseRules = service.fixedRules(Case.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED));
            Test.stopTest();
            Assert.areEqual('PHONE', accountRules.get('Phone'));
            Assert.areEqual('COMPANY', leadRules.get('Company'));
            Assert.areEqual('EMAIL', contactRules.get('Email'));
            Assert.areEqual('STREET', contactRules.get('MailingStreet'));
            Assert.areEqual('DESCRIPTION', taskRules.get('Description'));
            Assert.areEqual('DESCRIPTION', eventRules.get('Description'));
            Assert.isFalse(product2Rules.containsKey('Name'));
            Assert.isFalse(caseRules.containsKey('ContactEmail'));
        }
    }
}
