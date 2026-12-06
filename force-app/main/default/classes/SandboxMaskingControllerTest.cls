/**
 * Sandbox マスキングの対象選択と受付テスト
 */
@IsTest
private class SandboxMaskingControllerTest {

    private static ProductData products = new ProductData();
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
    static void testGetObjects1() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingServiceTest.useNonSandbox();
            try {
                SandboxMaskingController.getObjects();
                Assert.fail('対象外組織では一覧取得を拒否');
            } catch (AuraHandledException expected) {
                Assert.isNotNull(expected);
            }
        }
    }

    /**
     * 対象外環境での画面表示・受付の拒否
     */
    @IsTest
    static void testGetPreview1() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingServiceTest.useNonSandbox();
            try {
                SandboxMaskingController.getPreview();
                Assert.fail('対象外組織ではプレビューを拒否');
            } catch (AuraHandledException expected) {
                Assert.isNotNull(expected);
            }
        }
    }

    /**
     * 対象外環境での画面表示・受付の拒否
     */
    @IsTest
    static void testStartRun1() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingServiceTest.useNonSandbox();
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
    static void testGetFields() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingServiceTest.useSandbox();
            try {
                SandboxMaskingController.getFields('User');
                Assert.fail('対象外オブジェクトを拒否');
            } catch (AuraHandledException expected) {
                Assert.isNotNull(expected);
            }
            Assert.isFalse(SandboxMaskingController.getFields('Contact').isEmpty());
        }
    }

    /**
     * 確認用の件数・置換ルールと対象オブジェクトの制限
     */
    @IsTest
    static void testGetObjects2() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingServiceTest.useSandbox();
            Assert.isFalse(SandboxMaskingController.getObjects().isEmpty());
        }
    }

    /**
     * 確認用の件数・置換ルールと対象オブジェクトの制限
     */
    @IsTest
    static void testPreview1() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingServiceTest.useSandbox();
            Assert.areEqual(0, SandboxMaskingController.preview().get('Contact'));
        }
    }

    /**
     * 確認用の件数・置換ルールと対象オブジェクトの制限
     */
    @IsTest
    static void testGetPreview2() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingServiceTest.useSandbox();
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
    static void testGetPreview3() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingServiceTest.useSandbox();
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

    /** データのある追加対象だけを、実際の件数・項目とともに初期選択する */
    @IsTest
    static void testGetPopulatedPreview1() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingServiceTest.useSandbox();
            insert as user new Case(Subject = '初期表示の検証', Status = 'New', Origin = 'Phone');
            Test.startTest();
            Map<String, SandboxMaskingPreviewWrapper> result = SandboxMaskingController.getPopulatedPreview(
                new List<String>{'Case', 'Opportunity', 'Case'}
            );
            Test.stopTest();
            Assert.areEqual(new Set<String>{'Case'}, result.keySet(), '空の候補と重複を除く');
            Assert.areEqual(1, result.get('Case').recordCount, '参照可能なケースの件数');
            Assert.isTrue(String.isNotBlank(result.get('Case').objectLabel), 'ピルとフォームのラベル');
            Assert.isFalse(result.get('Case').fields.isEmpty(), '自動対象項目を初期表示');
        }
    }

    /** データのある価格表は、自動対象項目のある組織でだけ初期選択する */
    @IsTest
    static void testGetPopulatedPreview3() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingServiceTest.useSandbox();
            insert as user new Pricebook2(Name = '初期選択の検証');
            Boolean hasAutomaticFields = !SandboxMaskingController.getFields('Pricebook2').isEmpty();
            Test.startTest();
            Map<String, SandboxMaskingPreviewWrapper> result = SandboxMaskingController.getPopulatedPreview(new List<String>{'Pricebook2'});
            Test.stopTest();
            Assert.areEqual(hasAutomaticFields, result.containsKey('Pricebook2'), 'レコードが存在しても自動対象項目が必要');
            Assert.isTrue(SandboxMaskingController.getAdditionalCount('Pricebook2') > 0, '手動追加の対象として照会できる');
        }
    }

    /** 初期選択でも手動追加と同じ対象制限を適用する */
    @IsTest
    static void testGetPopulatedPreview2() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingServiceTest.useSandbox();
            try {
                SandboxMaskingController.getPopulatedPreview(new List<String>{'User'});
                Assert.fail('対象外オブジェクトを拒否');
            } catch (AuraHandledException expected) {
                Assert.isNotNull(expected);
            }
        }
    }

    /**
     * 手動設定に誤りがあればどのオブジェクトも開始しない
     */
    @IsTest
    static void testStartRunWithFields1() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingServiceTest.useSandbox();
            Map<String, String> inputs = new Map<String, String>{'Contact' => 'Email, Phone'};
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
     * 標準オブジェクトの標準テキスト系項目を置換し、混在する他の型を保持する
     */
    @IsTest
    static void testStartRunWithFields2() {
        SandboxMaskingServiceTest.useSandbox();
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SObject product = products.newEditableProduct();
            if (product == null) {
                return;
            }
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
     * 受付から全5対象の更新と後続ジョブ登録
     */
    @IsTest
    static void testStartRun2() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingServiceTest.useSandbox();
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

    /**
     * 検索用の API 名と組織の表示ラベルを返し、既定対象とユーザーを除外
     */
    @IsTest
    static void testGetAdditionalObjects1() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingServiceTest.useSandbox();
            Map<String, String> labelsByName = new Map<String, String>();
            for (SandboxMaskingWrapper option : SandboxMaskingController.getAdditionalObjects()) {
                Assert.isTrue(String.isNotBlank(option.label), 'ラベル検索に使う表示名');
                Assert.isFalse(labelsByName.containsKey(option.value), 'API 名ごとに候補を一意に返す');
                labelsByName.put(option.value, option.label);
            }
            for (String excluded : new List<String>{'User', 'Account', 'Contact', 'Lead', 'Task', 'Event'}) {
                Assert.isFalse(labelsByName.containsKey(excluded), '追加対象外の API 名: ' + excluded);
            }
            SObject product = products.newEditableProduct();
            if (product != null) {
                String productLabel = product.getSObjectType().getDescribe(SObjectDescribeOptions.DEFERRED).getLabel();
                Assert.areEqual(productLabel, labelsByName.get('Product2'));
            }
        }
    }

    /**
     * 対象外組織からの追加候補照会を拒否
     */
    @IsTest
    static void testGetAdditionalObjects2() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingServiceTest.useNonSandbox();
            try {
                SandboxMaskingController.getAdditionalObjects();
                Assert.fail('対象外組織の追加候補を返さない');
            } catch (AuraHandledException expected) {
                Assert.isNotNull(expected);
            }
        }
    }

    /**
     * 追加対象の件数を返し、既定対象の二重指定を拒否
     */
    @IsTest
    static void testGetAdditionalCount() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingServiceTest.useSandbox();
            try {
                SandboxMaskingController.getAdditionalCount('Account');
                Assert.fail('既定対象の二重指定を拒否');
            } catch (AuraHandledException expected) {
                Assert.isNotNull(expected);
            }
            SObject product = products.newEditableProduct();
            if (product != null) {
                product.put('Name', '追加対象');
                insert as user product;
                Assert.areEqual(1, SandboxMaskingController.getAdditionalCount('Product2'));
            }
        }
    }

    /**
     * 対象外組織には対象件数を公開しない
     */
    @IsTest
    static void testPreview2() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingServiceTest.useNonSandbox();
            try {
                SandboxMaskingController.preview();
                Assert.fail('対象外組織の件数は返さない');
            } catch (AuraHandledException expected) {
                Assert.isNotNull(expected);
            }
        }
    }

    /**
     * 商品データの準備とオブジェクト・項目権限の確認
     */
    private class ProductData {

        /**
         * 商品の検証データに使う項目の有無と権限を照合する
         * @param info 導入先の商品オブジェクト定義
         * @return 検証対象の項目を使用できる場合は true
         */
        private Boolean canUseProductFields(Schema.DescribeSObjectResult info) {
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