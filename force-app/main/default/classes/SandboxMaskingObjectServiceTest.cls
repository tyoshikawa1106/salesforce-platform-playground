/**
 * Sandboxマスキングの対象オブジェクト
 */
@IsTest
public class SandboxMaskingObjectServiceTest {

    private static SandboxMaskingObjectService service = new SandboxMaskingObjectService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 既定の5オブジェクトを重複なく返すことを確認
     */
    @IsTest
    static void testListDefault() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<SandboxMaskingWrapper> options = service.listDefault();
            Test.stopTest();
            Set<String> names = new Set<String>();
            for (SandboxMaskingWrapper option : options) {
                names.add(option.value);
            }
            Assert.areEqual(5, options.size());
            Assert.areEqual(new Set<String>{'Account', 'Contact', 'Lead', 'Task', 'Event'}, names);
        }
    }

    /**
     * 追加候補には商品を含め、既定対象とユーザーを除外
     */
    @IsTest
    static void testListAdditional() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<SandboxMaskingWrapper> options = service.listAdditional();
            Test.stopTest();
            Set<String> names = new Set<String>();
            for (SandboxMaskingWrapper option : options) {
                names.add(option.value);
            }
            Assert.isTrue(names.contains('Product2'));
            Assert.isFalse(names.contains('Account'));
            Assert.isFalse(names.contains('User'));
        }
    }

    /**
     * 既定対象と追加対象を解決し、ユーザーを拒否
     */
    @IsTest
    static void testDescribeTarget() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.areEqual(Account.SObjectType, service.describeTarget('Account').getSObjectType());
            Assert.areEqual(Product2.SObjectType, service.describeTarget('Product2').getSObjectType());
            try {
                service.describeTarget('User');
                Assert.fail();
            } catch (SandboxMaskingService.MaskingException expected) {
                Assert.areEqual('選択したオブジェクトを更新できません。', expected.getMessage());
            }
            Test.stopTest();
        }
    }

    /**
     * 自動採番、読み取り専用、未定義項目を除いて更新可能な項目を返す
     */
    @IsTest
    static void testWritableFields() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Set<String> names = service.writableFields(Case.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED),
                new Set<String>{'Subject', 'CaseNumber', 'CreatedDate', 'MissingFieldForMasking'});
            Test.stopTest();
            Assert.areEqual(new Set<String>{'Subject'}, names);
        }
    }
}
