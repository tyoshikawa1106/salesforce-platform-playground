/**
 * 取引先データ品質スキャン画面
 */
@IsTest
private with sharing class AccountDataQualityScanServiceTest {

    private static AccountDataQualityScanService service = new AccountDataQualityScanService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());
    private static final DataQualityScan__c EMPTY_SCAN = new DataQualityScan__c(
        Target_Object__c = 'Account', Processed_Count__c = 0, Missing_Phone_Count__c = 0,
        Missing_Industry_Count__c = 0, Missing_Address_Count__c = 0, Missing_Website_Count__c = 0,
        Missing_Account_Number_Count__c = 0
    );

    /**
     * 不足項目を累積して最終区間で完了へ遷移
     */
    @IsTest
    static void testApplyChunk1() {
        DataQualityScan__c scanRecord = EMPTY_SCAN.clone();
        scanRecord.Status__c = AccountDataQualityScanService.STATUS_PENDING;
        scanRecord.Total_Count__c = 2;
        scanRecord.Started_At__c = System.now();
        scanRecord.Requested_By__c = UserInfo.getUserId();
        scanRecord.Active_Key__c = AccountDataQualityScanService.ACCOUNT_ACTIVE_KEY;
        Account completeAccount = createCompleteAccount('完全な取引先');
        Account missingAccount = new Account(Name = '不足する取引先');
        DataQualityScan__c result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = service.applyChunk(scanRecord, new List<Account>{ completeAccount, missingAccount }, 2);

            Test.stopTest();
        }

        Assert.areEqual(AccountDataQualityScanService.STATUS_COMPLETED, result.Status__c);
        Assert.areEqual(2, result.Processed_Count__c);
        Assert.areEqual(1, result.Missing_Phone_Count__c);
        Assert.areEqual(1, result.Missing_Industry_Count__c);
        Assert.areEqual(1, result.Missing_Address_Count__c);
        Assert.areEqual(1, result.Missing_Website_Count__c);
        Assert.areEqual(1, result.Missing_Account_Number_Count__c);
        Assert.isNull(result.Active_Key__c);
        Assert.isNotNull(result.Completed_At__c);
        Assert.areEqual(AccountDataQualityScanService.STATUS_PENDING, scanRecord.Status__c);
        Assert.areEqual(0, scanRecord.Processed_Count__c);
    }

    /**
     * 請求先住所の5項目のいずれかが空なら住所不足として集計
     */
    @IsTest
    static void testApplyChunk2() {
        DataQualityScan__c scanRecord = EMPTY_SCAN.clone();
        scanRecord.Status__c = AccountDataQualityScanService.STATUS_RUNNING;
        scanRecord.Total_Count__c = 1;
        scanRecord.Started_At__c = System.now();
        scanRecord.Requested_By__c = UserInfo.getUserId();
        scanRecord.Active_Key__c = AccountDataQualityScanService.ACCOUNT_ACTIVE_KEY;
        Account accountRecord = createCompleteAccount('郵便番号なし取引先');
        accountRecord.BillingPostalCode = null;
        DataQualityScan__c result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = service.applyChunk(scanRecord, new List<Account>{ accountRecord }, 1);

            Test.stopTest();
        }

        Assert.areEqual(1, result.Missing_Address_Count__c);
        Assert.areEqual(0, result.Missing_Phone_Count__c);
    }

    /**
     * 途中区間では累積値を保持して処理中を継続
     */
    @IsTest
    static void testApplyChunk3() {
        DataQualityScan__c scanRecord = EMPTY_SCAN.clone();
        scanRecord.Status__c = AccountDataQualityScanService.STATUS_PENDING;
        scanRecord.Total_Count__c = 5;
        scanRecord.Started_At__c = System.now();
        scanRecord.Requested_By__c = UserInfo.getUserId();
        scanRecord.Active_Key__c = AccountDataQualityScanService.ACCOUNT_ACTIVE_KEY;
        DataQualityScan__c result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = service.applyChunk(scanRecord, new List<Account>{ new Account(Name = '途中取引先') }, 1);

            Test.stopTest();
        }

        Assert.areEqual(AccountDataQualityScanService.STATUS_RUNNING, result.Status__c);
        Assert.areEqual(1, result.Processed_Count__c);
        Assert.areEqual(AccountDataQualityScanService.ACCOUNT_ACTIVE_KEY, result.Active_Key__c);
    }

    /**
     * 失敗時は再実行できる状態へ変更
     */
    @IsTest
    static void testMarkFailed1() {
        DataQualityScan__c scanRecord = EMPTY_SCAN.clone();
        scanRecord.Status__c = AccountDataQualityScanService.STATUS_RUNNING;
        scanRecord.Total_Count__c = 1;
        scanRecord.Started_At__c = System.now();
        scanRecord.Requested_By__c = UserInfo.getUserId();
        scanRecord.Active_Key__c = AccountDataQualityScanService.ACCOUNT_ACTIVE_KEY;
        DataQualityScan__c result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = service.markFailed(scanRecord, null);

            Test.stopTest();
        }

        Assert.areEqual(AccountDataQualityScanService.STATUS_FAILED, result.Status__c);
        Assert.areEqual(AccountDataQualityScanService.SAFE_FAILURE_MESSAGE, result.Error_Message__c);
        Assert.isNull(result.Active_Key__c);
        Assert.areEqual(AccountDataQualityScanService.STATUS_RUNNING, scanRecord.Status__c);
    }

    /**
     * 終了済みスキャンの再集計を拒否
     */
    @IsTest
    static void testApplyChunk4() {
        DataQualityScan__c scanRecord = EMPTY_SCAN.clone();
        scanRecord.Status__c = AccountDataQualityScanService.STATUS_COMPLETED;
        scanRecord.Total_Count__c = 1;
        scanRecord.Started_At__c = System.now();
        scanRecord.Requested_By__c = UserInfo.getUserId();
        scanRecord.Active_Key__c = null;

        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                service.applyChunk(scanRecord, new List<Account>(), 1);
                Assert.fail();
            } catch (AccountDataQualityScanService.ScanException e) {
                Assert.isTrue(e.getMessage().contains('終了済み'));
            }
            Test.stopTest();
        }
    }

    /**
     * 空の検索結果を非 null のスキャン管理レコードへ変換
     */
    @IsTest
    static void testGetFirstScan1() {
        DataQualityScan__c result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = service.getFirstScan(new List<DataQualityScan__c>());

            Test.stopTest();
        }

        Assert.isNotNull(result);
        Assert.isNull(result.Id);
    }

    /**
     * 保存済みの実行中スキャンがない場合だけ開始を許可
     */
    @IsTest
    static void testCanStartScan() {
        Id savedScanId = Id.valueOf(
            DataQualityScan__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() +
            '000000000000'
        );
        DataQualityScan__c savedScan = new DataQualityScan__c(Id = savedScanId);
        Boolean canStartWithoutActiveScan;
        Boolean canStartWithActiveScan;

        System.runAs(testAdminUser) {
            Test.startTest();

            canStartWithoutActiveScan = service.canStartScan(new DataQualityScan__c());
            canStartWithActiveScan = service.canStartScan(savedScan);

            Test.stopTest();
        }

        Assert.isTrue(canStartWithoutActiveScan);
        Assert.isFalse(canStartWithActiveScan);
    }

    /**
     * 取引先とスキャンの参照権限に基づく閲覧可否の判定
     */
    @IsTest
    static void testCanReadScan() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.areEqual(
                Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).isAccessible() && DataQualityScan__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).isAccessible(),
                service.canReadScan()
            );
            Test.stopTest();
        }
    }

    /**
     * 待機中のスキャンを初期化し、件数未指定時は0件とする
     */
    @IsTest
    static void testCreatePendingScan() {
        System.runAs(testAdminUser) {
            Test.startTest();
            DataQualityScan__c scan = service.createPendingScan(2, testAdminUser.Id);
            Assert.areEqual(0, service.createPendingScan(null, testAdminUser.Id).Total_Count__c);
            Assert.areEqual(AccountDataQualityScanService.STATUS_PENDING, scan.Status__c);
            Assert.areEqual(testAdminUser.Id, scan.Requested_By__c);
            Test.stopTest();
        }
    }

    /**
     * スキャンの進捗率を画面表示用に変換
     */
    @IsTest
    static void testCreateViewModel() {
        System.runAs(testAdminUser) {
            Test.startTest();
            DataQualityScan__c scan = service.createPendingScan(2, testAdminUser.Id);
            Assert.isNull(service.createViewModel(scan));
            scan.Id = Id.valueOf(DataQualityScan__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001');
            scan.Processed_Count__c = 1;
            AccountDataQualityScanWrapper halfway = service.createViewModel(scan);
            Assert.areEqual(50, halfway.progressPercent);
            scan.Status__c = AccountDataQualityScanService.STATUS_COMPLETED;
            scan.Total_Count__c = 0;
            Assert.areEqual(100, service.createViewModel(scan).progressPercent);
            scan.Status__c = AccountDataQualityScanService.STATUS_PENDING;
            Assert.areEqual(0, service.createViewModel(scan).progressPercent);
            Test.stopTest();
        }
    }

    /**
     * 未作成・待機中のスキャンと完了状態の区別
     */
    @IsTest
    static void testIsCompleted() {
        System.runAs(testAdminUser) {
            Test.startTest();
            DataQualityScan__c scan = service.createPendingScan(2, testAdminUser.Id);
            Assert.isFalse(service.isCompleted(null));
            Assert.isFalse(service.isCompleted(scan));
            scan.Id = Id.valueOf(DataQualityScan__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001');
            scan.Processed_Count__c = 1;
            scan.Status__c = AccountDataQualityScanService.STATUS_COMPLETED;
            Assert.isTrue(service.isCompleted(scan));
            Test.stopTest();
        }
    }

    /**
     * スキャン一覧の先頭レコードを返す
     */
    @IsTest
    static void testGetFirstScan2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            DataQualityScan__c scan = service.createPendingScan(2, testAdminUser.Id);
            scan.Id = Id.valueOf(DataQualityScan__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001');
            scan.Processed_Count__c = 1;
            Assert.areEqual(scan, service.getFirstScan(new List<DataQualityScan__c>{ scan }));
            Test.stopTest();
        }
    }

    /**
     * 管理レコードが存在しない場合の失敗記録はIDを持たない
     */
    @IsTest
    static void testMarkFailed2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.isNull(service.markFailed(null, '処理失敗').Id);
            Test.stopTest();
        }
    }

    /**
     * 管理レコードがない場合は処理単位の集計を拒否
     */
    @IsTest
    static void testApplyChunk5() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                service.applyChunk(null, new List<Account>(), 0);
                Assert.fail();
            } catch (AccountDataQualityScanService.ScanException e) {
                Assert.isTrue(e.getMessage().contains('ありません'));
            }
            Test.stopTest();
        }
    }

    /**
     * 必須の品質チェック項目を満たす取引先の準備
     * @param accountName 取引先名
     * @return 必須の品質チェック項目を満たす取引先
     */
    private static Account createCompleteAccount(String accountName) {
        Account accountRecord = new Account();
        accountRecord.Name = accountName;
        accountRecord.Phone = '03-0000-0000';
        accountRecord.Industry = 'Technology';
        accountRecord.BillingStreet = '丸の内1-1-1';
        accountRecord.BillingCity = '千代田区';
        accountRecord.BillingState = '東京都';
        accountRecord.BillingPostalCode = '100-0005';
        accountRecord.BillingCountry = '日本';
        accountRecord.Website = 'https://example.com';
        accountRecord.AccountNumber = 'ACC-001';
        return accountRecord;
    }
}