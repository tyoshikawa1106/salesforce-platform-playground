/**
 * Sandboxマスキングの対象オブジェクト
 */
@IsTest
public class SandboxMaskingObjectServiceTest {

    private static SandboxMaskingObjectService service = SandboxMaskingController.createObjectService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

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
            } catch (SandboxMaskingService.MaskingException e) {
                Assert.areEqual('選択したオブジェクトを更新できません。', e.getMessage());
            }
            Test.stopTest();
        }
    }

    /**
     * 自動採番、読み取り専用、未定義項目を除いて更新可能な項目を返す
     */
    @IsTest
    static void testGetWritableFieldNames() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Set<String> names = service.getWritableFieldNames(Case.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED),
                new Set<String>{'Subject', 'CaseNumber', 'CreatedDate', 'MissingFieldForMasking'});
            Test.stopTest();
            Assert.areEqual(new Set<String>{'Subject'}, names);
        }
    }

    /**
     * Describeで確定した場合は照会せず、複数対象の未確定項目は一回で照合する
     */
    @IsTest
    static void testGetWritableFieldsByObject() {
        System.runAs(testAdminUser) {
            Map<Schema.SObjectType, Set<String>> candidates = new Map<Schema.SObjectType, Set<String>>{
                Task.SObjectType => new Set<String>{'Description'},
                Contact.SObjectType => new Set<String>{'LastName'}
            };
            Test.startTest();
            Integer before = Limits.getQueries();
            Map<String, Set<String>> first = service.getWritableFieldsByObject(candidates);
            Assert.areEqual(before, Limits.getQueries());
            // Task.AccountId は参照専用。照会で返る Contact.AccountId は手動指定に含まれない
            candidates.get(Task.SObjectType).add('AccountId');
            candidates.get(Contact.SObjectType).add('CreatedDate');
            Map<String, Set<String>> second = service.getWritableFieldsByObject(candidates);
            Assert.areEqual(before + 1, Limits.getQueries());
            Test.stopTest();
            Assert.areEqual(new Set<String>{'LastName'}, first.get('Contact'));
            Assert.areEqual(new Set<String>{'Description'}, first.get('Task'));
            Assert.areEqual(first, second);
            Assert.areEqual(new Set<String>{'LastName', 'CreatedDate'}, candidates.get(Contact.SObjectType));
        }
    }
}