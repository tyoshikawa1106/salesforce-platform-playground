/**
 * Sandboxマスキング画面
 */
@IsTest
private with sharing class SandboxMaskingSelectorTest {
    private static SandboxMaskingSelector selector = new SandboxMaskingSelector();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * マスキング設定の取得結果
     */
    @IsTest
    static void testCountRecords() {
        System.runAs(testAdminUser) {
            Account account = new Account(Name = 'テスト');
            insert as user account;
            Test.startTest();
            Integer before = Limits.getQueries();
            Assert.areEqual(0, selector.countRecords('  ', ''));
            Assert.areEqual(before, Limits.getQueries());
            Assert.areEqual(1, selector.countRecords('Account', ''));
            Test.stopTest();
        }
    }

    /**
     * 任意項目の欠落とシステム管理項目の除外
     */
    @IsTest
    static void testSelectWritableFields() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<EntityParticle> fields = selector.selectWritableFields(
                new Set<String>{ 'ContentVersion' },
                new Set<String>{ 'Title', 'FileExtension', 'Unknown__c' }
            );
            Assert.areEqual(1, fields.size());
            Assert.areEqual('Title', fields[0].QualifiedApiName);
            Assert.areEqual('ContentVersion', fields[0].EntityDefinition.QualifiedApiName);
            Integer before = Limits.getQueries();
            Assert.isTrue(
                selector.selectWritableFields(new Set<String>{ 'ContentVersion' }, new Set<String>()).isEmpty()
            );
            Assert.isTrue(selector.selectWritableFields(new Set<String>(), new Set<String>{ 'Name' }).isEmpty());
            Assert.areEqual(before, Limits.getQueries());
            Test.stopTest();
        }
    }

    /** 実効権限を本人の一件に限定し、操作の判定項目を取得 */
    @IsTest
    static void testSelectPermissions() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<UserPermissionAccess> permissions = selector.selectPermissions();
            Test.stopTest();
            Assert.areEqual(1, permissions.size());
            Assert.isTrue(permissions[0].PermissionsModifyAllData);
        }
    }

    /** 更新可能な取引先を含めて履歴を対象外にする */
    @IsTest
    static void testSelectRecordObjectDefinitions() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<EntityDefinition> definitions = selector.selectRecordObjectDefinitions();
            Test.stopTest();
            Set<String> names = new Set<String>();
            for (EntityDefinition definition : definitions) {
                names.add(definition.QualifiedApiName);
            }
            Assert.isTrue(names.contains('Account'));
            Assert.isFalse(names.contains('LoginHistory'));
        }
    }

    /** 実行要求を送っていないときに受付を妨げない */
    @IsTest
    static void testHasActiveJob() {
        System.runAs(testAdminUser) {
            SandboxMaskingSelector.MaskingJobs jobs = new SandboxMaskingSelector.MaskingJobs();
            Test.startTest();
            Boolean running = jobs.hasActiveJob();
            Test.stopTest();
            Assert.isFalse(running);
        }
    }
}