/**
 * 共通クラス: Apex テストデータ作成
 */
@IsTest
private with sharing class TestDataFactoryTest {
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * システム管理者ユーザー取得
     */
    @IsTest
    static void testGetAdminTestUser() {
        System.runAs(testAdminUser) {
            Test.startTest();

            User actual = TestDataFactory.getAdminTestUser();

            Test.stopTest();
            Assert.areEqual(UserInfo.getUserId(), actual.Id);
        }
    }

    /**
     * 保存モード指定で取引先の保存有無を切り替え
     */
    @IsTest
    static void testCreateAccount() {
        System.runAs(testAdminUser) {
            Test.startTest();

            Account unsavedAccount = TestDataFactory.createAccount(
                'Factory Account Draft',
                TestDataFactory.SaveMode.DO_NOT_INSERT
            );
            Account savedAccount = TestDataFactory.createAccount(
                'Factory Account',
                TestDataFactory.SaveMode.INSERT_RECORD
            );

            Test.stopTest();
            Account queriedAccount = [
                SELECT Name
                FROM Account
                WHERE Id = :savedAccount.Id
                LIMIT 1
            ];
            Assert.isNull(unsavedAccount.Id);
            Assert.isNotNull(savedAccount.Id);
            Assert.areEqual('Factory Account', queriedAccount.Name);
        }
    }

    /**
     * 取引先に紐づく取引先責任者の保存有無を切り替える
     */
    @IsTest
    static void testCreateContact() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Account accountRecord = TestDataFactory.createAccount(
                'Factory Parent Account',
                TestDataFactory.SaveMode.INSERT_RECORD
            );
            Contact unsavedContact = TestDataFactory.createContact(
                accountRecord,
                'Factory Contact',
                TestDataFactory.SaveMode.DO_NOT_INSERT
            );
            Contact savedContact = TestDataFactory.createContact(
                accountRecord,
                'Factory Contact Saved',
                TestDataFactory.SaveMode.INSERT_RECORD
            );
            Test.stopTest();
            Assert.areEqual(accountRecord.Id, unsavedContact.AccountId);
            Assert.isNull(unsavedContact.Id);
            Assert.isNotNull(savedContact.Id);
        }
    }

    /**
     * 取引先に紐づく商談の保存有無を切り替える
     */
    @IsTest
    static void testCreateOpportunity() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Account accountRecord = TestDataFactory.createAccount(
                'Factory Parent Account',
                TestDataFactory.SaveMode.INSERT_RECORD
            );
            Opportunity opportunityRecord = TestDataFactory.createOpportunity(
                accountRecord,
                'Factory Opportunity',
                TestDataFactory.SaveMode.INSERT_RECORD
            );
            Opportunity unsavedOpportunity = TestDataFactory.createOpportunity(
                accountRecord,
                'Factory Opportunity',
                TestDataFactory.SaveMode.DO_NOT_INSERT
            );
            Test.stopTest();
            Assert.areEqual(accountRecord.Id, unsavedOpportunity.AccountId);
            Assert.isNull(unsavedOpportunity.Id);
            Assert.isNotNull(opportunityRecord.Id);
        }
    }

    /**
     * 商品に紐づく価格表エントリの保存有無を切り替える
     */
    @IsTest
    static void testCreatePricebookEntry() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Product2 productRecord = TestDataFactory.createProduct(
                'Factory Product',
                TestDataFactory.SaveMode.INSERT_RECORD
            );
            PricebookEntry pricebookEntryRecord = TestDataFactory.createPricebookEntry(
                productRecord,
                TestDataFactory.SaveMode.INSERT_RECORD
            );
            PricebookEntry unsavedPricebookEntry = TestDataFactory.createPricebookEntry(
                productRecord,
                TestDataFactory.SaveMode.DO_NOT_INSERT
            );
            Test.stopTest();
            Assert.areEqual(productRecord.Id, unsavedPricebookEntry.Product2Id);
            Assert.isNull(unsavedPricebookEntry.Id);
            Assert.isNotNull(pricebookEntryRecord.Id);
        }
    }

    /**
     * 商談に紐づく商談商品の保存有無を切り替える
     */
    @IsTest
    static void testCreateOpportunityLineItem() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Account accountRecord = TestDataFactory.createAccount(
                'Factory Parent Account',
                TestDataFactory.SaveMode.INSERT_RECORD
            );
            Product2 productRecord = TestDataFactory.createProduct(
                'Factory Product',
                TestDataFactory.SaveMode.INSERT_RECORD
            );
            PricebookEntry pricebookEntryRecord = TestDataFactory.createPricebookEntry(
                productRecord,
                TestDataFactory.SaveMode.INSERT_RECORD
            );
            Opportunity opportunityRecord = TestDataFactory.createOpportunity(
                accountRecord,
                'Factory Opportunity',
                TestDataFactory.SaveMode.INSERT_RECORD
            );
            OpportunityLineItem unsavedLineItem = TestDataFactory.createOpportunityLineItem(
                opportunityRecord,
                pricebookEntryRecord,
                TestDataFactory.SaveMode.DO_NOT_INSERT
            );
            OpportunityLineItem savedLineItem = TestDataFactory.createOpportunityLineItem(
                opportunityRecord,
                pricebookEntryRecord,
                TestDataFactory.SaveMode.INSERT_RECORD
            );
            Test.stopTest();
            Assert.areEqual(opportunityRecord.Id, unsavedLineItem.OpportunityId);
            Assert.areEqual(pricebookEntryRecord.Id, unsavedLineItem.PricebookEntryId);
            Assert.isNull(unsavedLineItem.Id);
            Assert.isNotNull(savedLineItem.Id);
        }
    }

    /**
     * リードの姓と会社名を設定し、指定された場合だけ保存
     */
    @IsTest
    static void testCreateLead() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Lead unsavedLead = TestDataFactory.createLead(
                'Factory Lead',
                'Factory Company',
                TestDataFactory.SaveMode.DO_NOT_INSERT
            );
            Lead savedLead = TestDataFactory.createLead(
                'Factory Lead Saved',
                'Factory Company',
                TestDataFactory.SaveMode.INSERT_RECORD
            );
            Test.stopTest();
            Assert.areEqual('Factory Lead', unsavedLead.LastName);
            Assert.areEqual('Factory Company', unsavedLead.Company);
            Assert.isNull(unsavedLead.Id);
            Assert.isNotNull(savedLead.Id);
        }
    }

    /**
     * ケースの件名を設定し、指定された場合だけ保存
     */
    @IsTest
    static void testCreateCase() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Case unsavedCase = TestDataFactory.createCase('Factory Case', TestDataFactory.SaveMode.DO_NOT_INSERT);
            Case savedCase = TestDataFactory.createCase('Factory Case Saved', TestDataFactory.SaveMode.INSERT_RECORD);
            Test.stopTest();
            Assert.areEqual('Factory Case', unsavedCase.Subject);
            Assert.isNull(unsavedCase.Id);
            Assert.isNotNull(savedCase.Id);
        }
    }
}