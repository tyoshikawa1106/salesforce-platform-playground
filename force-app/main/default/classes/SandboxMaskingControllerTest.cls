/**
 * Sandbox マスキングの対象選択と受付テスト
 */
@IsTest
private class SandboxMaskingControllerTest {
    /**
     * 機能に同梱する権限セットをテスト内でのみ割り当て
     */
    @TestSetup
    static void grantFeatureAccess() {
        if (!FeatureManagement.checkPermission('RunSandboxMasking')) {
            PermissionSet permission = [
                SELECT
                     Id
                FROM
                    PermissionSet
                WHERE
                    Name = 'LwcSandboxMasking'
                WITH SYSTEM_MODE
                LIMIT 1
            ];
            insert as system new PermissionSetAssignment(AssigneeId = UserInfo.getUserId(), PermissionSetId = permission.Id);
        }
    }

    /**
     * マスキング画面からの実行可否
     */
    @IsTest
    static void verifiesControllerBehavior() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            if (!OrgEnvironment.isSandbox() || !FeatureManagement.checkPermission('RunSandboxMasking')) {
                try {
                    SandboxMaskingController.getObjects();
                    Assert.fail('受付を拒否');
                } catch (AuraHandledException e) {
                    Assert.isNotNull(e);
                }
                return;
            }
            try {
                SandboxMaskingController.getFields('User');
                Assert.fail('対象外オブジェクトを拒否');
            } catch (AuraHandledException expected) {
                Assert.isNotNull(expected);
            }
            Assert.isFalse(SandboxMaskingController.getObjects().isEmpty());
            Assert.isFalse(SandboxMaskingController.getFields('Contact').isEmpty());
            Assert.areEqual(0, SandboxMaskingController.preview().get('Contact'));
            Account company = new Account(Name='一括実行テスト');
            insert as user company;
            Contact contact = new Contact(LastName='担当者', AccountId=company.Id);
            Lead lead = new Lead(LastName='リード', Company='一括実行テスト');
            insert as user contact;
            insert as user lead;
            Test.startTest();
            Id firstJob = SandboxMaskingController.startRun();
            Test.stopTest();
            Account savedCompany = [
                SELECT
                     Name
                FROM
                    Account
                WHERE
                    Id =: company.Id
                WITH USER_MODE
            ];
            Assert.areEqual('テスト' + company.Id, savedCompany.Name);
            List<AsyncApexJob> nextJobs = [
                SELECT
                     Id
                FROM
                    AsyncApexJob
                WHERE
                    ApexClass.Name = 'SandboxMaskingBatch'
                AND
                    JobType = 'BatchApex'
                AND
                    Id !=: firstJob
                WITH USER_MODE
            ];
            Assert.areEqual(2, nextJobs.size(), '1回の受付から取引先責任者・リードの後続ジョブを登録');
            Contact queriedContact = [
                SELECT
                     LastName
                FROM
                    Contact
                WHERE
                    Id=: contact.Id
                WITH USER_MODE
            ];
            Assert.areEqual(String.valueOf(contact.Id), queriedContact.LastName);
            Lead queriedLead = [
                SELECT
                     LastName
                FROM
                    Lead
                WHERE
                    Id=: lead.Id
                WITH USER_MODE
            ];
            Assert.areEqual(String.valueOf(lead.Id), queriedLead.LastName);
        }
    }
}