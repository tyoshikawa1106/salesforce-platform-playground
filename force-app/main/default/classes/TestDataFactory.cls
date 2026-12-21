/**
 * 共通クラス: Apex テストデータ作成
 */
@IsTest
public with sharing class TestDataFactory {
    /**
     * テストレコードの保存方法
     */
    public enum SaveMode {
        // 作成したレコードを保存して返却
        INSERT_RECORD,
        // 作成したレコードを保存せず返却
        DO_NOT_INSERT
    }

    /**
     * システム管理者ユーザー取得
     * @return 現在ログインユーザーの Id だけを持つ User レコード
     */
    public static User getAdminTestUser() {
        User userRecord = new User();
        userRecord.Id = UserInfo.getUserId();
        return userRecord;
    }

    /**
     * テスト用の取引先
     * @param accountName 使用する取引先名
     * @param saveOption INSERT_RECORD は保存して返す。DO_NOT_INSERT は未保存で返す
     * @return 作成した取引先レコード
     */
    public static Account createAccount(String accountName, SaveMode saveOption) {
        Account accountRecord = new Account();
        accountRecord.Name = accountName;
        if (saveOption == SaveMode.INSERT_RECORD) {
            insert accountRecord;
        }
        return accountRecord;
    }

    /**
     * テスト用の取引先責任者
     * @param accountRecord 紐づける取引先
     * @param lastName 使用する姓
     * @param saveOption INSERT_RECORD は保存して返す。DO_NOT_INSERT は未保存で返す
     * @return 作成した取引先責任者レコード
     */
    public static Contact createContact(Account accountRecord, String lastName, SaveMode saveOption) {
        Contact contactRecord = new Contact();
        contactRecord.AccountId = accountRecord.Id;
        contactRecord.LastName = lastName;
        if (saveOption == SaveMode.INSERT_RECORD) {
            insert contactRecord;
        }
        return contactRecord;
    }

    /**
     * テスト用の商談
     * @param accountRecord 紐づける取引先
     * @param opportunityName 使用する商談名
     * @param saveOption INSERT_RECORD は保存して返す。DO_NOT_INSERT は未保存で返す
     * @return 作成した商談レコード
     */
    public static Opportunity createOpportunity(Account accountRecord, String opportunityName, SaveMode saveOption) {
        Opportunity opportunityRecord = new Opportunity();
        opportunityRecord.AccountId = accountRecord.Id;
        opportunityRecord.Name = opportunityName;
        opportunityRecord.StageName = 'Prospecting';
        opportunityRecord.CloseDate = Date.today().addDays(30);
        if (saveOption == SaveMode.INSERT_RECORD) {
            insert opportunityRecord;
        }
        return opportunityRecord;
    }

    /**
     * テスト用の商品
     * @param productName 使用する商品名
     * @param saveOption INSERT_RECORD は保存して返す。DO_NOT_INSERT は未保存で返す
     * @return 作成した商品レコード
     */
    public static Product2 createProduct(String productName, SaveMode saveOption) {
        Product2 productRecord = new Product2();
        productRecord.Name = productName;
        productRecord.IsActive = true;
        if (saveOption == SaveMode.INSERT_RECORD) {
            insert productRecord;
        }
        return productRecord;
    }

    /**
     * テスト用の価格表エントリ
     * @param productRecord 紐づける商品
     * @param saveOption INSERT_RECORD は保存して返す。DO_NOT_INSERT は未保存で返す
     * @return 作成した価格表エントリレコード
     */
    public static PricebookEntry createPricebookEntry(Product2 productRecord, SaveMode saveOption) {
        PricebookEntry pricebookEntryRecord = new PricebookEntry();
        pricebookEntryRecord.Pricebook2Id = Test.getStandardPricebookId();
        pricebookEntryRecord.Product2Id = productRecord.Id;
        pricebookEntryRecord.UnitPrice = 1200;
        pricebookEntryRecord.IsActive = true;
        if (saveOption == SaveMode.INSERT_RECORD) {
            insert pricebookEntryRecord;
        }
        return pricebookEntryRecord;
    }

    /**
     * テスト用の商談商品
     * @param opportunityRecord 紐づける商談
     * @param pricebookEntryRecord 紐づける価格表エントリ
     * @param saveOption INSERT_RECORD は保存して返す。DO_NOT_INSERT は未保存で返す
     * @return 作成した商談商品レコード
     */
    public static OpportunityLineItem createOpportunityLineItem(
        Opportunity opportunityRecord,
        PricebookEntry pricebookEntryRecord,
        SaveMode saveOption
    ) {
        OpportunityLineItem lineItemRecord = new OpportunityLineItem();
        lineItemRecord.OpportunityId = opportunityRecord.Id;
        lineItemRecord.PricebookEntryId = pricebookEntryRecord.Id;
        lineItemRecord.Quantity = 1;
        lineItemRecord.UnitPrice = pricebookEntryRecord.UnitPrice;
        if (saveOption == SaveMode.INSERT_RECORD) {
            insert lineItemRecord;
        }
        return lineItemRecord;
    }

    /**
     * テスト用のリード
     * @param lastName 使用する姓
     * @param company 使用する会社名
     * @param saveOption INSERT_RECORD は保存して返す。DO_NOT_INSERT は未保存で返す
     * @return 作成したリードレコード
     */
    public static Lead createLead(String lastName, String company, SaveMode saveOption) {
        Lead leadRecord = new Lead();
        leadRecord.LastName = lastName;
        leadRecord.Company = company;
        if (saveOption == SaveMode.INSERT_RECORD) {
            insert leadRecord;
        }
        return leadRecord;
    }

    /**
     * テスト用のケース
     * @param subject 使用する件名
     * @param saveOption INSERT_RECORD は保存して返す。DO_NOT_INSERT は未保存で返す
     * @return 作成したケースレコード
     */
    public static Case createCase(String subject, SaveMode saveOption) {
        Case caseRecord = new Case();
        caseRecord.Subject = subject;
        if (saveOption == SaveMode.INSERT_RECORD) {
            insert caseRecord;
        }
        return caseRecord;
    }
}