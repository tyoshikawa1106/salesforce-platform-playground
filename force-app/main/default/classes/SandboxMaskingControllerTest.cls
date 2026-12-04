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
            SandboxMaskingController.INITIAL_MANUAL_FIELDS.clear();
            Map<String, SandboxMaskingPreviewWrapper> initial = SandboxMaskingController.getPreview();
            Assert.areEqual(new Set<String>{'Account','Contact','Lead','Task','Event'}, initial.keySet());
            Assert.areEqual(1, initial.get('Contact').recordCount);
            Assert.areEqual(1, initial.get('Event').recordCount);
            for (String activity : new List<String>{'Task', 'Event'}) {
                Map<String, List<String>> methodsByField = new Map<String, List<String>>();
                for (SandboxMaskingWrapper field : initial.get(activity).fields) {
                    methodsByField.put(field.value, field.methods);
                }
                Assert.areEqual(new List<String>{'DESCRIPTION'}, methodsByField.get('Description'));
            }
        }
    }

    /**
     * 画面用の初期値が既定対象と追加対象に反映されることを確認
     */
    @IsTest
    static void previewsConfiguredManualFields() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            if (!OrgEnvironment.isSandbox()) {
                return;
            }
            SandboxMaskingController.INITIAL_MANUAL_FIELDS.clear();
            SandboxMaskingController.INITIAL_MANUAL_FIELDS.put('Account', new List<String>{'Description'});
            String extra = 'Account';
            for (SandboxMaskingWrapper option : new SandboxMaskingService().additionalObjects()) {
                if (option.value == 'Product2') {
                    extra = option.value;
                    SandboxMaskingController.INITIAL_MANUAL_FIELDS.put(extra, new List<String>{'Name', 'Description'});
                    break;
                }
            }
            Map<String, SandboxMaskingPreviewWrapper> initial = SandboxMaskingController.getPreview();
            Set<String> expectedTargets = new Set<String>(SandboxMaskingService.runOrder());
            expectedTargets.add(extra);
            Assert.areEqual(expectedTargets, initial.keySet());
            Assert.areEqual(new List<String>{'Description'}, initial.get('Account').initialFieldNames);
            Assert.isTrue(initial.get('Event').initialFieldNames.isEmpty());
            Assert.areEqual(SandboxMaskingController.INITIAL_MANUAL_FIELDS.get(extra), initial.get(extra).initialFieldNames);
            Assert.isTrue(String.isNotBlank(initial.get(extra).objectLabel));
            SandboxMaskingService service = new SandboxMaskingService();
            Assert.areEqual(service.rulesFor(service.getObject(extra)).size(),
                initial.get(extra).fields.size());
        }
    }

    /**
     * 手動設定に誤りがあればどのオブジェクトも開始しない
     */
    @IsTest
    static void rejectsManualFieldsBeforeEnqueue() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingService service = new SandboxMaskingService();
            Assert.isTrue(service.resolveManualFields(new Map<String, String>{'Event' => ' , \n '}).isEmpty());
            Map<String, String> inputs = new Map<String, String>{'Contact' => 'Email, \r\nPhone', 'Task' => 'Description'};
            Map<String, List<String>> selected = service.resolveManualFields(inputs);
            Assert.isFalse(selected.containsKey('Contact'), 'メール・電話は手動指定から除外');
            Assert.areEqual(new List<String>{'Description'}, selected.get('Task'));
            inputs.put('Task', 'MissingFieldForMasking__c');
            try {
                SandboxMaskingController.startRunWithFields(inputs);
                Assert.fail('不正な入力で実行を開始しない');
            } catch (AuraHandledException e) {
                Assert.isNotNull(e);
            }
            Integer jobs = [SELECT COUNT() FROM AsyncApexJob WHERE ApexClass.Name = 'SandboxMaskingBatch' WITH USER_MODE];
            Assert.areEqual(0, jobs);
        }
    }

    /**
     * 追加対象の自動項目に応じて手動入力を検証し、結果の通知順に含める
     */
    @IsTest
    static void checksAdditionalTargets() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingService service = new SandboxMaskingService();
            Set<String> choices = new Set<String>();
            for (SandboxMaskingWrapper option : service.additionalObjects()) {
                choices.add(option.value);
            }
            Assert.isFalse(choices.contains('User'));
            Assert.isFalse(choices.contains('Account'));
            if (!choices.isEmpty()) {
                String extra = new List<String>(choices)[0];
                try {
                    Map<String, List<String>> selected = service.resolveManualFields(new Map<String, String>{extra => ', '});
                    Assert.isFalse(service.rulesFor(service.getObject(extra)).isEmpty());
                    Assert.isTrue(selected.containsKey(extra));
                } catch (SandboxMaskingService.MaskingException e) {
                    Assert.isTrue(service.rulesFor(service.getObject(extra)).isEmpty());
                    Assert.isTrue(e.getMessage().contains(extra));
                }
            }
            Assert.areEqual(new List<String>{'Account','Contact','Lead','Task','Event','Case','Opportunity'},
                SandboxMaskingService.runOrder(new Set<String>{'Account','Opportunity','Case'}));
            String summary = new SandboxMaskingBatchService().describeRun(
                new Map<String,SandboxMaskingBatchWrapper>{'Opportunity' => new SandboxMaskingBatchWrapper()});
            Assert.isTrue(summary.contains('Opportunity'));
        }
    }

    /**
     * 標準オブジェクトの標準テキスト系項目を置換し、混在する他の型を保持する
     */
    @IsTest
    static void masksProductTextFieldsOnly() {
        if (!OrgEnvironment.isSandbox()) {
            return;
        }
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Schema.SObjectType productType = Schema.getGlobalDescribe().get('Product2');
            if (productType == null) {
                return;
            }
            Schema.DescribeSObjectResult info = productType.getDescribe(SObjectDescribeOptions.DEFERRED);
            if (!info.isCreateable() || !info.isUpdateable() || !info.isAccessible() || !info.isQueryable()) {
                return;
            }
            if (!canUseProductFields(info)) {
                return;
            }
            SObject product = productType.newSObject();
            product.put('Name', 'マスキング検証');
            product.put('Description', '商品説明');
            product.put('IsActive', true);
            insert as user product;
            Test.startTest();
            SandboxMaskingController.startRunWithFields(new Map<String, String>{
                'Product2' => 'Name, Description, IsActive'
            });
            Test.stopTest();
            SObject saved = Database.queryWithBinds('SELECT Name, Description, IsActive FROM Product2 WHERE Id = :productId',
                new Map<String, Object>{'productId' => product.Id}, AccessLevel.USER_MODE)[0];
            Assert.areEqual('********', saved.get('Name'));
            Assert.areEqual('********', saved.get('Description'));
            Assert.areEqual(true, saved.get('IsActive'));
        }
    }

    /**
     * 商品の検証データに使う項目の有無と権限を照合する
     * @param info 導入先の商品オブジェクト定義
     * @return 検証対象の項目を使用できる場合は true
     */
    private static Boolean canUseProductFields(Schema.DescribeSObjectResult info) {
        Map<String, Schema.SObjectField> fields = info.fields.getMap();
        for (String name : new List<String>{'Name', 'Description', 'IsActive'}) {
            Schema.SObjectField token = fields.get(name);
            if (token == null) {
                return false;
            }
            Schema.DescribeFieldResult field = token.getDescribe();
            if (!field.isAccessible() || !field.isCreateable() || !field.isUpdateable()) {
                return false;
            }
        }
        return true;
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
