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
     * 対象外環境での画面表示・受付の拒否
     */
    @IsTest
    static void rejectsUnsupportedEnvironment() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            if (OrgEnvironment.isSandbox() && FeatureManagement.checkPermission('RunSandboxMasking')) {
                return;
            }
            try {
                SandboxMaskingController.getObjects();
                Assert.fail('対象外組織では一覧取得を拒否');
            } catch (AuraHandledException expected) {
                Assert.isNotNull(expected);
            }
            try {
                SandboxMaskingController.getPreview();
                Assert.fail('対象外組織ではプレビューを拒否');
            } catch (AuraHandledException expected) {
                Assert.isNotNull(expected);
            }
            try {
                SandboxMaskingController.startRun();
                Assert.fail('対象外組織では受付を拒否');
            } catch (AuraHandledException expected) {
                Assert.isNotNull(expected);
            }
        }
    }

    /**
     * 確認用の件数・置換ルールと対象オブジェクトの制限
     */
    @IsTest
    static void previewsTargets() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            if (!OrgEnvironment.isSandbox()) {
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
            insert as user new Contact(LastName='確認対象');
            insert as user new Event(Subject='確認対象', StartDateTime=System.now(), EndDateTime=System.now().addHours(1));
            Map<String, SandboxMaskingPreviewWrapper> initial = SandboxMaskingController.getPreview();
            Assert.areEqual(new Set<String>{'Account','Contact','Lead','Task','Event'}, initial.keySet());
            Assert.areEqual(1, initial.get('Contact').recordCount);
            Assert.areEqual(1, initial.get('Event').recordCount);
            Assert.areEqual(1, initial.get('Task').fields.size());
            Assert.areEqual('Description', initial.get('Task').fields[0].value);
            Assert.areEqual(new List<String>{'DESCRIPTION'}, initial.get('Event').fields[0].methods);
        }
    }

    /**
     * 受付から全5対象の更新と後続ジョブ登録
     */
    @IsTest
    static void runsAllTargets() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            if (!OrgEnvironment.isSandbox()) {
                return;
            }
            Account company = new Account(Name='一括実行テスト');
            insert as user company;
            Contact contact = new Contact(LastName='担当者', AccountId=company.Id);
            Lead lead = new Lead(LastName='リード', Company='一括実行テスト');
            insert as user contact;
            insert as user lead;
            Task todo = new Task(Subject='確認する', Description='ToDoの記録');
            Event meeting = new Event(Subject='打ち合わせ', Description='行動の記録',
                StartDateTime=System.now(), EndDateTime=System.now().addHours(1));
            insert as user todo;
            insert as user meeting;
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
            Assert.areEqual(4, nextJobs.size(), '1回の受付で行動まで後続ジョブを登録');
            Task savedTask = [SELECT Subject, Description FROM Task WHERE Id = :todo.Id WITH USER_MODE];
            Event savedEvent = [SELECT Subject, Description FROM Event WHERE Id = :meeting.Id WITH USER_MODE];
            Assert.areEqual('********', savedTask.Description);
            Assert.areEqual(todo.Subject, savedTask.Subject);
            Assert.areEqual('********', savedEvent.Description);
            Assert.areEqual(meeting.Subject, savedEvent.Subject);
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