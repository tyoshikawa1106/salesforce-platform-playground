/**
 * 取引先データ品質スキャン画面
 */
@IsTest
private with sharing class AccountDataQualityScanSelectorTest {
    private static AccountDataQualityScanSelector selector = new AccountDataQualityScanSelector();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * カーソルから指定件数の取引先を取得し、末尾を過ぎた場合は空の結果を返す
     */
    @IsTest
    static void testFetchAccounts1() {
        insert new Account(Name = 'Cursor取引先1');
        insert new Account(Name = 'Cursor取引先2');
        Database.Cursor accountCursor;
        List<Account> accounts;
        System.runAs(testAdminUser) {
            Test.startTest();
            accountCursor = selector.createAccountCursor();
            accounts = selector.fetchAccounts(accountCursor, 0, 500);
            Assert.isTrue(selector.fetchAccounts(accountCursor, 2, 1).isEmpty());
            Test.stopTest();
        }
        Assert.areEqual(2, accounts.size());
    }

    /**
     * 登録した取引先2件を検索カーソルに含める
     */
    @IsTest
    static void testCreateAccountCursor() {
        insert new Account(Name = 'Cursor取引先1');
        insert new Account(Name = 'Cursor取引先2');
        Database.Cursor accountCursor;
        System.runAs(testAdminUser) {
            Test.startTest();
            accountCursor = selector.createAccountCursor();
            Test.stopTest();
        }
        Assert.areEqual(2, accountCursor.getNumRecords());
    }

    /**
     * 不正なCursor取得条件は空結果へ変換
     */
    @IsTest
    static void testFetchAccounts2() {
        List<Account> accounts;
        System.runAs(testAdminUser) {
            Test.startTest();

            accounts = selector.fetchAccounts(null, -1, 0);

            Test.stopTest();
        }
        Assert.areEqual(0, accounts.size());
    }

    /**
     * ID未指定時はクエリを発行せず、指定時は該当スキャンを取得
     */
    @IsTest
    static void testGetScansById() {
        DataQualityScan__c scanRecord;
        System.runAs(testAdminUser) {
            scanRecord = new DataQualityScan__c(
                TargetObject__c = 'Account',
                ProcessedCount__c = 0,
                MissingPhoneCount__c = 0,
                MissingIndustryCount__c = 0,
                MissingAddressCount__c = 0,
                MissingWebsiteCount__c = 0,
                MissingAccountNumberCount__c = 0
            );
            scanRecord.Status__c = AccountDataQualityScanService.STATUS_PENDING;
            scanRecord.TotalCount__c = 10;
            scanRecord.StartedAt__c = System.now();
            scanRecord.RequestedBy__c = UserInfo.getUserId();
            scanRecord.ActiveKey__c = AccountDataQualityScanService.ACCOUNT_ACTIVE_KEY;
            insert scanRecord;
            Test.startTest();
            List<DataQualityScan__c> byId = selector.getScansById(scanRecord.Id);
            Integer queriesBeforeEmptyId = Limits.getQueries();
            Assert.isTrue(selector.getScansById(null).isEmpty());
            Assert.areEqual(queriesBeforeEmptyId, Limits.getQueries());
            Assert.areEqual(scanRecord.Id, byId[0].Id);
            Assert.areEqual(1, byId.size());
            Test.stopTest();
        }
    }

    /**
     * 実行中のスキャンを1件取得
     */
    @IsTest
    static void testGetActiveScans() {
        DataQualityScan__c scanRecord;
        List<DataQualityScan__c> activeScans;
        System.runAs(testAdminUser) {
            scanRecord = new DataQualityScan__c(
                TargetObject__c = 'Account',
                ProcessedCount__c = 0,
                MissingPhoneCount__c = 0,
                MissingIndustryCount__c = 0,
                MissingAddressCount__c = 0,
                MissingWebsiteCount__c = 0,
                MissingAccountNumberCount__c = 0
            );
            scanRecord.Status__c = AccountDataQualityScanService.STATUS_PENDING;
            scanRecord.TotalCount__c = 10;
            scanRecord.StartedAt__c = System.now();
            scanRecord.RequestedBy__c = UserInfo.getUserId();
            scanRecord.ActiveKey__c = AccountDataQualityScanService.ACCOUNT_ACTIVE_KEY;
            insert scanRecord;
            Test.startTest();
            activeScans = selector.getActiveScans();
            Test.stopTest();
        }
        Assert.areEqual(1, activeScans.size());
        Assert.areEqual(scanRecord.Id, activeScans[0].Id);
    }

    /**
     * 最新のスキャンを1件取得
     */
    @IsTest
    static void testGetLatestScans() {
        DataQualityScan__c scanRecord;
        List<DataQualityScan__c> latestScans;
        System.runAs(testAdminUser) {
            scanRecord = new DataQualityScan__c(
                TargetObject__c = 'Account',
                ProcessedCount__c = 0,
                MissingPhoneCount__c = 0,
                MissingIndustryCount__c = 0,
                MissingAddressCount__c = 0,
                MissingWebsiteCount__c = 0,
                MissingAccountNumberCount__c = 0
            );
            scanRecord.Status__c = AccountDataQualityScanService.STATUS_PENDING;
            scanRecord.TotalCount__c = 10;
            scanRecord.StartedAt__c = System.now();
            scanRecord.RequestedBy__c = UserInfo.getUserId();
            scanRecord.ActiveKey__c = AccountDataQualityScanService.ACCOUNT_ACTIVE_KEY;
            insert scanRecord;
            Test.startTest();
            latestScans = selector.getLatestScans();
            Test.stopTest();
        }
        Assert.areEqual(1, latestScans.size());
        Assert.areEqual(scanRecord.Id, latestScans[0].Id);
    }
}