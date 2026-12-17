/**
 * テストデータ削除バッチ
 */
@IsTest
private with sharing class TestDataDeleteBatchSelectorTest {

    private static TestDataDeleteBatchSelector selector = new TestDataDeleteBatchSelector();
    private static TestDataDeleteBatchService service = new TestDataDeleteBatchService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 他のステージのデータが存在しても空カーソルから取得しない
     */
    @IsTest
    static void testGetEmptyRecords() {
        System.runAs(testAdminUser) {
            insert as user new Account(Name = '対象外の取引先');
            Test.startTest();
            Database.QueryLocator records = selector.getEmptyRecords();
            Test.stopTest();
            Assert.isFalse(records.iterator().hasNext());
        }
    }

    /**
     * 投入対象オブジェクトの取得クエリを検証
     */
    @IsTest
    static void testGetRemaining1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            verifyEmptyTarget('ContentDocument');
            verifyEmptyTarget('EmailMessage');
            verifyEmptyTarget('Task');
            verifyEmptyTarget('Event');
            verifyEmptyTarget('WorkOrderLineItem');
            verifyEmptyTarget('WorkOrder');
            verifyEmptyTarget('Case');
            verifyEmptyTarget('Entitlement');
            verifyEmptyTarget('ContractLineItem');
            verifyEmptyTarget('ServiceContract');
            verifyEmptyTarget('OrderItem');
            verifyEmptyTarget('Order');
            verifyEmptyTarget('OpportunityContactRole');
            verifyEmptyTarget('OpportunityLineItem');
            verifyEmptyTarget('Opportunity');
            verifyEmptyTarget('Contract');
            verifyEmptyTarget('Asset');
            verifyEmptyTarget('CampaignMember');
            verifyEmptyTarget('Campaign');
            verifyEmptyTarget('Lead');
            verifyEmptyTarget('Contact');
            verifyEmptyTarget('PricebookEntry');
            verifyEmptyTarget('Product2');
            Assert.areEqual(0, selector.getRemaining('Account', 'IsDeleted = false'));
            Test.stopTest();
        }
    }

    /**
     * 削除可否の判定に必要なSandbox区分と組織種別を取得
     */
    @IsTest
    static void testGetOrganizations() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<Organization> organizations = selector.getOrganizations();
            Test.stopTest();
            Assert.areEqual(1, organizations.size());
            Assert.isNotNull(organizations[0].IsSandbox);
            Assert.isTrue(String.isNotBlank(organizations[0].OrganizationType));
        }
    }

    /**
     * 実行ユーザーの全データ編集権限を取得
     */
    @IsTest
    static void testGetPermissions() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<UserPermissionAccess> permissions = selector.getPermissions();
            Test.stopTest();
            Assert.areEqual(1, permissions.size());
            Assert.isTrue(permissions[0].PermissionsModifyAllData);
        }
    }

    /**
     * ごみ箱の取引先を残件数から除外
     */
    @IsTest
    static void testGetRemaining2() {
        System.runAs(testAdminUser) {
            Account account = new Account(Name = '削除済み');
            insert account;
            insert new Account(Name = '残存');
            delete account;
            Test.startTest();
            Integer remaining = selector.getRemaining('Account', 'IsDeleted = false');
            Test.stopTest();
            Assert.areEqual(1, remaining);
        }
    }

    /**
     * 削除済みの取引先と混在する未削除の取引先をカーソルから取得
     */
    @IsTest
    static void testGetRecords1() {
        System.runAs(testAdminUser) {
            Account account = new Account(Name = '削除済み');
            insert account;
            insert new Account(Name = '残存');
            delete account;
            Test.startTest();
            Database.QueryLocator records = selector.getRecords('Account', 'IsDeleted = false');
            Test.stopTest();
            Assert.isTrue(records.iterator().hasNext());
        }
    }

    /**
     * 価格表エントリの残件数を確認し、商品と価格表は保持
     */
    @IsTest
    static void testGetRemaining3() {
        System.runAs(testAdminUser) {
            Pricebook2 custom = createPricebookEntries();
            Test.startTest();
            String filter = service.getRecordFilter('PricebookEntry');
            Assert.areEqual(2, selector.getRemaining('PricebookEntry', filter));
            delete as user [SELECT Id FROM PricebookEntry WHERE Pricebook2Id = :custom.Id];
            delete as user [SELECT Id FROM PricebookEntry WHERE Pricebook2.IsStandard = true];
            Test.stopTest();
            Assert.areEqual(0, selector.getRemaining('PricebookEntry', filter));
            Integer productCount = [
                SELECT
                     COUNT()
                FROM
                    Product2
            ];
            Assert.areEqual(1, productCount);
            Integer pricebookCount = [
                SELECT
                     COUNT()
                FROM
                    Pricebook2
                WHERE
                    Id =: custom.Id
            ];
            Assert.areEqual(1, pricebookCount);
        }
    }

    /**
     * 標準価格とカスタム価格のエントリを別の処理対象として取得
     */
    @IsTest
    static void testGetRecords2() {
        System.runAs(testAdminUser) {
            createPricebookEntries();
                    TestDataDeleteBatchWrapper plan = new TestDataDeleteBatchWrapper();
            plan.position = plan.objectNames.indexOf('PricebookEntry');
            Test.startTest();
            String customFilter = service.getStageRecordFilter(plan);
            List<SObject> customScope = collectScope(selector.getRecords('PricebookEntry', customFilter));
            Assert.areEqual(1, customScope.size());
            Database.delete(customScope, AccessLevel.USER_MODE);
            TestDataDeleteBatchWrapper standardPlan = service.createNext(plan);
            String standardFilter = service.getStageRecordFilter(standardPlan);
            List<SObject> standardScope = collectScope(selector.getRecords('PricebookEntry', standardFilter));
            Assert.areEqual(1, standardScope.size());
            Test.stopTest();
        }
    }

    /**
     * 指定IDのテストデータ削除ジョブを取得
     */
    @IsTest
    static void testGetJob() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Id jobId = Database.executeBatch(new TestDataDeleteBatch(new TestDataDeleteBatchWrapper()), 200);
            Assert.areEqual(jobId, selector.getJob(jobId)[0].Id);
            System.abortJob(jobId);
            Test.stopTest();
        }
    }

    /**
     * 自分自身を除いて実行中の削除ジョブを検索
     */
    @IsTest
    static void testGetOtherActiveJobs() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Id jobId = Database.executeBatch(new TestDataDeleteBatch(new TestDataDeleteBatchWrapper()), 200);
            Assert.isTrue(selector.getOtherActiveJobs(jobId).isEmpty());
            Assert.areEqual(jobId, selector.getOtherActiveJobs(null)[0].Id);
            System.abortJob(jobId);
            Test.stopTest();
        }
    }

    /**
     * 対象が空の場合のバッチカーソル
     * @param objectName 対象オブジェクト名
     */
    private static void verifyEmptyTarget(String objectName) {
        if (!Schema.getGlobalDescribe().containsKey(objectName)) {
            return;
        }
        String filter = service.getRecordFilter(objectName);
        Assert.areEqual(0, selector.getRemaining(objectName, filter));
        Database.QueryLocator records = selector.getRecords(objectName, filter);
        Assert.isFalse(records.iterator().hasNext());
    }

    /**
     * カーソルから処理対象を収集
     * @param locator 対象レコードを保持するカーソル
     * @return カーソルから処理対象を収集
     */
    private static List<SObject> collectScope(Database.QueryLocator locator) {
        Database.QueryLocatorIterator iterator = locator.iterator();
        List<SObject> result = new List<SObject>();
        while (iterator.hasNext()) {
            result.add(iterator.next());
        }
        return result;
    }

    /**
     * 標準価格と無効なカスタム価格を持つ価格表の作成
     * @return 標準価格と無効なカスタム価格を持つ価格表の作成
     */
    private static Pricebook2 createPricebookEntries() {
        Product2 product = new Product2();
        product.Name = '価格表の削除検証';
        product.IsActive = true;
        insert product;
        Id standardId = Test.getStandardPricebookId();
        Pricebook2 standardPricebook = new Pricebook2();
        standardPricebook.Id = standardId;
        standardPricebook.IsActive = true;
        update standardPricebook;
        PricebookEntry standardEntry = new PricebookEntry();
        standardEntry.Pricebook2Id = Test.getStandardPricebookId();
        standardEntry.Product2Id = product.Id;
        standardEntry.UnitPrice = 1200;
        standardEntry.IsActive = true;
        insert standardEntry;
        Pricebook2 custom = new Pricebook2();
        custom.Name = '無効な価格表も対象';
        custom.IsActive = false;
        insert custom;
        PricebookEntry customEntry = new PricebookEntry();
        customEntry.Product2Id = product.Id;
        customEntry.Pricebook2Id = custom.Id;
        customEntry.UnitPrice = 100;
        customEntry.IsActive = false;
        insert customEntry;
        return custom;
    }
}