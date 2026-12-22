/**
 * Sandboxマスキングの手動項目
 */
@IsTest
public with sharing class SandboxMaskingManualFieldServiceTest {
    private static SandboxMaskingObjectService objects = new SandboxMaskingObjectService(new SandboxMaskingSelector());
    private static SandboxMaskingStandardRules standard = new SandboxMaskingStandardRules(objects);
    private static SandboxMaskingManualFieldService service = new SandboxMaskingManualFieldService(objects, standard);

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 空欄、区切り文字、重複指定、追加対象の自動項目を判定
     */
    @IsTest
    static void testParseSelection() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.isTrue(service.parseSelection(null).isEmpty());
            Map<String, List<String>> selected = service.parseSelection(new Map<String, String>{
                'Account' => ' Description,\nDescription,Phone',
                'Task' => null,
                'Case' => ''
            });
            Assert.areEqual(new List<String>{ 'Description' }, selected.get('Account'));
            Assert.isFalse(selected.containsKey('Task'));
            Assert.areEqual(new List<String>(), selected.get('Case'));
            try {
                service.parseSelection(new Map<String, String>{ 'Account' => 'Name', 'account' => 'Name' });
                Assert.fail();
            } catch (SandboxMaskingService.MaskingException e) {
                Assert.isTrue(e.getMessage().contains('同じオブジェクト'));
            }
            // 有効な項目と非対応の型を混ぜても受け付けない
            try {
                service.parseSelection(new Map<String, String>{ 'Account' => 'Description, Phone, NumberOfEmployees' });
                Assert.fail();
            } catch (SandboxMaskingService.MaskingException e) {
                Assert.isTrue(e.getMessage().contains('Account.NumberOfEmployees'));
            }
            // 商品に電話・メール項目を追加した組織では自動対象になる。
            Boolean automatic = !standard.getFixedRules(
                Product2.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED)
            ).isEmpty();
            try {
                service.parseSelection(new Map<String, String>{
                    'Product2' => '',
                    'Account' => 'MissingFieldForMasking'
                });
                Assert.fail();
            } catch (SandboxMaskingService.MaskingException e) {
                Assert.areEqual(!automatic, e.getMessage().contains('Product2：マスキング対象がありません'));
                Assert.isTrue(e.getMessage().contains('Account.MissingFieldForMasking'));
            }
            Test.stopTest();
        }
    }

    /**
     * 手動項目の名称を正規化し、未定義項目と更新不可項目をまとめて拒否
     */
    @IsTest
    static void testGetValidatedNames() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<String> names = service.getValidatedNames(
                Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED),
                new List<String>{ ' ', ' description ', 'Description', 'Phone' }
            );
            Assert.areEqual(new List<String>{ 'Description' }, names);
            try {
                service.getValidatedNames(
                    ContentVersion.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED),
                    new List<String>{ 'MissingFieldForMasking', 'FileExtension' }
                );
                Assert.fail();
            } catch (SandboxMaskingService.MaskingException e) {
                Assert.isTrue(e.getMessage().contains('MissingFieldForMasking'));
                Assert.isTrue(e.getMessage().contains('FileExtension'));
                Assert.isTrue(e.getMessage().contains('更新可能な項目'));
            }
            Test.stopTest();
        }
    }
}