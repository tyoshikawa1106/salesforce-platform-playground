/**
 * Sandboxマスキング画面
 */
@IsTest
private with sharing class SandboxMaskingControllerTest {
    private static SandboxMaskingObjectService objects = new SandboxMaskingObjectService(new SandboxMaskingSelector());
    private static SandboxMaskingService service = new SandboxMaskingService(
        objects,
        SandboxMaskingService.Execution.SCREEN
    );

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    private static ProductData products = new ProductData();

    /**
     * 対象外の環境ではマスキング内容のプレビューを拒否
     */
    @IsTest
    static void testGetPreview1() {
        System.runAs(testAdminUser) {
            SandboxMaskingServiceTest.useNonSandbox();
            Test.startTest();
            try {
                SandboxMaskingController.getPreview();
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('Sandbox でのみ実行'));
            }
            Test.stopTest();
        }
    }

    /**
     * 対象外の環境ではマスキングの開始を拒否
     */
    @IsTest
    static void testStartRunWithFields3() {
        System.runAs(testAdminUser) {
            SandboxMaskingServiceTest.useNonSandbox();
            Test.startTest();
            try {
                SandboxMaskingController.startRunWithFields(null);
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('Sandbox でのみ実行'));
            }
            Test.stopTest();
        }
    }

    /**
     * ユーザーの項目取得を拒否し、取引先責任者の項目を返す
     */
    @IsTest
    static void testGetFields() {
        System.runAs(testAdminUser) {
            SandboxMaskingServiceTest.useSandbox();
            Test.startTest();
            try {
                SandboxMaskingController.getFields('User');
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('選択したオブジェクトを更新できません'));
            }
            Assert.isFalse(SandboxMaskingController.getFields('Contact').isEmpty());
            Test.stopTest();
        }
    }

    /**
     * 取引先責任者が未登録の場合はプレビューに0件と表示
     */
    @IsTest
    static void testGetPreview4() {
        System.runAs(testAdminUser) {
            SandboxMaskingServiceTest.useSandbox();
            Test.startTest();
            Assert.areEqual(0, SandboxMaskingController.getPreview().get('Contact').recordCount);
            Test.stopTest();
        }
    }

    /**
     * プレビューに標準のマスキング対象5種類を含める
     */
    @IsTest
    static void testGetPreview2() {
        System.runAs(testAdminUser) {
            SandboxMaskingServiceTest.useSandbox();
            insert as user new Contact(LastName = '確認対象');
            insert as user new Event(
                Subject = '確認対象',
                StartDateTime = System.now(),
                EndDateTime = System.now().addHours(1)
            );
            SandboxMaskingController.INITIAL_MANUAL_FIELDS.clear();
            Test.startTest();
            Map<String, SandboxMaskingPreviewWrapper> initial = SandboxMaskingController.getPreview();
            Test.stopTest();
            Assert.areEqual(new Set<String>{ 'Account', 'Contact', 'Lead', 'Task', 'Event' }, initial.keySet());
            Assert.areEqual(1, initial.get('Contact').recordCount);
            Assert.areEqual(1, initial.get('Event').recordCount);
            for (String activity : new List<String>{ 'Task', 'Event' }) {
                Map<String, List<String>> methodsByField = new Map<String, List<String>>();
                for (SandboxMaskingWrapper field : initial.get(activity).fields) {
                    methodsByField.put(field.value, field.methods);
                }
                Assert.areEqual(new List<String>{ 'DESCRIPTION' }, methodsByField.get('Description'));
            }
        }
    }

    /**
     * 画面用の初期値が既定対象と追加対象に反映されることを確認
     */
    @IsTest
    static void testGetPreview3() {
        System.runAs(testAdminUser) {
            SandboxMaskingServiceTest.useSandbox();
            SandboxMaskingController.INITIAL_MANUAL_FIELDS.clear();
            SandboxMaskingController.INITIAL_MANUAL_FIELDS.put('Account', new List<String>{ 'Description' });
            String extra = 'Account';
            for (SandboxMaskingWrapper option : objects.listAdditional()) {
                if (option.value == 'Product2') {
                    extra = option.value;
                    SandboxMaskingController.INITIAL_MANUAL_FIELDS.put(extra, new List<String>{
                        'Name',
                        'Description'
                    });
                    break;
                }
            }
            Test.startTest();
            Map<String, SandboxMaskingPreviewWrapper> initial = SandboxMaskingController.getPreview();
            Test.stopTest();
            Set<String> expectedTargets = new Set<String>(SandboxMaskingService.getRunOrder());
            expectedTargets.add(extra);
            Assert.areEqual(expectedTargets, initial.keySet());
            Assert.areEqual(new List<String>{ 'Description' }, initial.get('Account').initialFieldNames);
            Assert.isTrue(initial.get('Event').initialFieldNames.isEmpty());
            Assert.areEqual(
                SandboxMaskingController.INITIAL_MANUAL_FIELDS.get(extra),
                initial.get(extra).initialFieldNames
            );
            Assert.isTrue(String.isNotBlank(initial.get(extra).objectLabel));
            Assert.areEqual(
                service.getRulesFor(objects.describeTarget(extra), null).size(),
                initial.get(extra).fields.size()
            );
        }
    }

    /** データのある追加対象だけを、実際の件数・項目とともに初期選択する */
    @IsTest
    static void testGetPopulatedPreview1() {
        System.runAs(testAdminUser) {
            SandboxMaskingServiceTest.useSandbox();
            insert as user new Case(Subject = '初期表示の検証', Status = 'New', Origin = 'Phone');
            Test.startTest();
            Map<String, SandboxMaskingPreviewWrapper> result = SandboxMaskingController.getPopulatedPreview(
                new List<String>{ 'Case', 'Opportunity', 'Case' }
            );
            Test.stopTest();
            Assert.areEqual(new Set<String>{ 'Case' }, result.keySet());
            Assert.areEqual(1, result.get('Case').recordCount);
            Assert.isTrue(String.isNotBlank(result.get('Case').objectLabel));
            Assert.isFalse(result.get('Case').fields.isEmpty());
        }
    }

    /** データのある価格表は、自動対象項目のある組織でだけ初期選択する */
    @IsTest
    static void testGetPopulatedPreview3() {
        System.runAs(testAdminUser) {
            SandboxMaskingServiceTest.useSandbox();
            insert as user new Pricebook2(Name = '初期選択の検証');
            Boolean hasAutomaticFields = !SandboxMaskingController.getFields('Pricebook2').isEmpty();
            Test.startTest();
            Map<String, SandboxMaskingPreviewWrapper> result = SandboxMaskingController.getPopulatedPreview(
                new List<String>{ 'Pricebook2' }
            );
            Test.stopTest();
            Assert.areEqual(hasAutomaticFields, result.containsKey('Pricebook2'));
            Assert.isTrue(SandboxMaskingController.getAdditionalCount('Pricebook2') > 0);
        }
    }

    /** 初期選択でも手動追加と同じ対象制限を適用する */
    @IsTest
    static void testGetPopulatedPreview2() {
        System.runAs(testAdminUser) {
            SandboxMaskingServiceTest.useSandbox();
            Test.startTest();
            try {
                SandboxMaskingController.getPopulatedPreview(new List<String>{ 'User' });
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('選択したオブジェクトを更新できません'));
            }
            Test.stopTest();
        }
    }

    /**
     * 手動設定に誤りがあればどのオブジェクトも開始しない
     */
    @IsTest
    static void testStartRunWithFields1() {
        System.runAs(testAdminUser) {
            SandboxMaskingServiceTest.useSandbox();
            Map<String, String> inputs = new Map<String, String>{ 'Contact' => 'Email, Phone' };
            inputs.put('Task', 'MissingFieldForMasking__c');
            inputs.put('Account', 'Description, NumberOfEmployees');
            Test.startTest();
            try {
                SandboxMaskingController.startRunWithFields(inputs);
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('Task.MissingFieldForMasking__c'));
                Assert.isTrue(e.getMessage().contains('Account.NumberOfEmployees'));
            }
            Test.stopTest();
            Integer jobs = [
                SELECT COUNT()
                FROM AsyncApexJob
                WHERE ApexClass.Name = 'SandboxMaskingBatch'
                WITH USER_MODE
            ];
            Assert.areEqual(0, jobs);
        }
    }

    /**
     * 標準テキスト系項目を置換し、指定しない他の型を保持する
     */
    @IsTest
    static void testStartRunWithFields2() {
        SandboxMaskingServiceTest.useSandbox();
        System.runAs(testAdminUser) {
            SObject product = products.newEditableProduct();
            Account accountRecord = new Account(
                Name = '手動設定の確認',
                Description = '会社説明',
                NumberOfEmployees = 12
            );
            insert as user accountRecord;
            Map<String, String> inputs = new Map<String, String>{ 'Account' => 'Description' };
            products.insertForMasking(product, inputs);
            Test.startTest();
            SandboxMaskingController.startRunWithFields(inputs);
            Test.stopTest();
            List<Account> savedAccountRows = [
                SELECT Description, NumberOfEmployees
                FROM Account
                WHERE Id = :accountRecord.Id
                WITH USER_MODE
            ];
            Assert.areEqual(1, savedAccountRows.size());
            Account savedAccount = savedAccountRows[0];
            Assert.areEqual('********', savedAccount.Description);
            Assert.areEqual(12, savedAccount.NumberOfEmployees);
            products.assertMasked(product);
        }
    }

    /**
     * 受付から全5対象の更新と後続ジョブ登録
     */
    @IsTest
    static void testStartRunWithFields4() {
        System.runAs(testAdminUser) {
            SandboxMaskingServiceTest.useSandbox();
            Account company = new Account(Name = '一括実行テスト');
            insert as user company;
            Contact contact = new Contact(LastName = '担当者', AccountId = company.Id);
            Lead lead = new Lead(LastName = 'リード', Company = '一括実行テスト');
            insert as user contact;
            insert as user lead;
            Task todo = new Task(Subject = '確認する', Description = 'ToDoの記録');
            Event meeting = new Event(
                Subject = '打ち合わせ',
                Description = '行動の記録',
                StartDateTime = System.now(),
                EndDateTime = System.now().addHours(1)
            );
            insert as user todo;
            insert as user meeting;
            Test.startTest();
            SandboxMaskingSelector.MaskingJobs jobs = new SandboxMaskingSelector.MaskingJobs();
            Assert.isFalse(jobs.hasActiveJob());
            Id firstJob = SandboxMaskingController.startRunWithFields(null);
            Assert.isTrue(jobs.hasActiveJob());
            // 受付済みの状態での再実行を拒否し、先行ジョブの後続処理は継続
            try {
                SandboxMaskingController.startRunWithFields(new Map<String, String>());
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.areEqual(1, [
                    SELECT COUNT()
                    FROM AsyncApexJob
                    WHERE ApexClass.Name = 'SandboxMaskingBatch' AND JobType = 'BatchApex'
                    WITH SYSTEM_MODE
                ]);
            }
            Test.stopTest();
            List<Account> savedCompanyRows = [
                SELECT Name
                FROM Account
                WHERE Id = :company.Id
                WITH USER_MODE
            ];
            Assert.areEqual(1, savedCompanyRows.size());
            Account savedCompany = savedCompanyRows[0];
            Assert.areEqual('テスト' + company.Id, savedCompany.Name);
            assertFollowingJobs(firstJob);
            List<Task> savedTaskRows = [SELECT Subject, Description FROM Task WHERE Id = :todo.Id WITH USER_MODE];
            Assert.areEqual(1, savedTaskRows.size());
            Task savedTask = savedTaskRows[0];
            List<Event> savedEventRows = [SELECT Subject, Description FROM Event WHERE Id = :meeting.Id WITH USER_MODE];
            Assert.areEqual(1, savedEventRows.size());
            Event savedEvent = savedEventRows[0];
            Assert.areEqual('********', savedTask.Description);
            Assert.areEqual(todo.Subject, savedTask.Subject);
            Assert.areEqual('********', savedEvent.Description);
            Assert.areEqual(meeting.Subject, savedEvent.Subject);
            assertMaskedNames(contact.Id, lead.Id);
        }
    }

    /**
     * 検索用の API 名と組織の表示ラベルを返し、既定対象とユーザーを除外
     */
    @IsTest
    static void testGetAdditionalObjects1() {
        System.runAs(testAdminUser) {
            SandboxMaskingServiceTest.useSandbox();
            Map<String, String> labelsByName = new Map<String, String>();
            Test.startTest();
            for (SandboxMaskingWrapper option : SandboxMaskingController.getAdditionalObjects()) {
                Assert.isTrue(String.isNotBlank(option.label));
                Assert.isFalse(labelsByName.containsKey(option.value));
                labelsByName.put(option.value, option.label);
            }
            for (String excluded : new List<String>{ 'User', 'Account', 'Contact', 'Lead', 'Task', 'Event' }) {
                Assert.isFalse(labelsByName.containsKey(excluded));
            }
            SObject product = products.newEditableProduct();
            if (product != null) {
                String productLabel = product.getSObjectType().getDescribe(SObjectDescribeOptions.DEFERRED).getLabel();
                Assert.areEqual(productLabel, labelsByName.get('Product2'));
            }
            Test.stopTest();
        }
    }

    /**
     * 対象外組織からの追加候補照会を拒否
     */
    @IsTest
    static void testGetAdditionalObjects2() {
        System.runAs(testAdminUser) {
            SandboxMaskingServiceTest.useNonSandbox();
            Test.startTest();
            try {
                SandboxMaskingController.getAdditionalObjects();
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('Sandbox でのみ実行'));
            }
            Test.stopTest();
        }
    }

    /**
     * 追加対象の件数を返し、既定対象の二重指定を拒否
     */
    @IsTest
    static void testGetAdditionalCount() {
        System.runAs(testAdminUser) {
            SandboxMaskingServiceTest.useSandbox();
            Test.startTest();
            try {
                SandboxMaskingController.getAdditionalCount('Account');
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('既定の対象です'));
            }
            SObject product = products.newEditableProduct();
            if (product != null) {
                product.put('Name', '追加対象');
                insert as user product;
                Assert.areEqual(1, SandboxMaskingController.getAdditionalCount('Product2'));
            }
            Test.stopTest();
        }
    }

    /**
     * 取引先に続く4件のマスキングジョブの登録を確認
     * @param firstJob 最初の取引先マスキングジョブID
     */
    private static void assertFollowingJobs(Id firstJob) {
        Integer jobCount = [
            SELECT COUNT()
            FROM AsyncApexJob
            WHERE ApexClass.Name = 'SandboxMaskingBatch' AND JobType = 'BatchApex' AND Id != :firstJob
            WITH USER_MODE
        ];
        Assert.areEqual(4, jobCount);
    }

    /**
     * 取引先責任者とリードの姓がそれぞれのIDに置き換わったことを確認
     * @param contactId 取引先責任者ID
     * @param leadId リードID
     */
    private static void assertMaskedNames(Id contactId, Id leadId) {
        List<Contact> savedContactRows = [SELECT LastName FROM Contact WHERE Id = :contactId WITH USER_MODE];
        Assert.areEqual(1, savedContactRows.size());
        Contact savedContact = savedContactRows[0];
        List<Lead> savedLeadRows = [SELECT LastName FROM Lead WHERE Id = :leadId WITH USER_MODE];
        Assert.areEqual(1, savedLeadRows.size());
        Lead savedLead = savedLeadRows[0];
        Assert.areEqual(String.valueOf(contactId), savedContact.LastName);
        Assert.areEqual(String.valueOf(leadId), savedLead.LastName);
    }

    /**
     * Sandboxマスキング画面
     */
    private class ProductData {
        /**
         * 利用可能な場合に商品を登録してマスキング対象に追加
         * @param product 未保存の商品。利用できない場合は null
         * @param inputs オブジェクトごとの対象項目
         */
        private void insertForMasking(SObject product, Map<String, String> inputs) {
            if (product != null) {
                product.put('Name', 'マスキング検証');
                product.put('Description', '商品説明');
                product.put('IsActive', true);
                insert as user product;
                inputs.put('Product2', 'Name, Description');
            }
        }

        /**
         * 商品を登録した場合にテキスト項目だけが更新されたことを確認
         * @param product 検証用の商品。利用できない場合は null
         */
        private void assertMasked(SObject product) {
            if (product != null) {
                SObject saved = Database.queryWithBinds(
                    'SELECT Name, Description, IsActive FROM Product2 WHERE Id = :productId',
                    new Map<String, Object>{ 'productId' => product.Id },
                    AccessLevel.USER_MODE
                )[0];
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
        private Boolean canUseProductFields(Schema.DescribeSObjectResult info) {
            Map<String, Schema.SObjectField> fields = info.fields.getMap();
            for (String name : new List<String>{ 'Name', 'Description', 'IsActive' }) {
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
         * マスキングの検証に使える商品の準備
         * @return テストに必要な権限を持つ未保存の商品。対象外の場合は null
         */
        private SObject newEditableProduct() {
            Schema.SObjectType productType = Schema.getGlobalDescribe().get('Product2');
            if (productType == null) {
                return null;
            }
            Schema.DescribeSObjectResult info = productType.getDescribe(SObjectDescribeOptions.DEFERRED);
            if (!info.isCreateable() || !info.isUpdateable() || !info.isAccessible() || !info.isQueryable()) {
                return null;
            }
            if (!canUseProductFields(info)) {
                return null;
            }
            return productType.newSObject();
        }
    }
}