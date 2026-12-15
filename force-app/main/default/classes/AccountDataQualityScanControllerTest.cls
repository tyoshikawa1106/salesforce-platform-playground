/**
 * 取引先データ品質スキャン画面
 */
@IsTest
private with sharing class AccountDataQualityScanControllerTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * スキャン履歴がない場合の応答
     */
    @IsTest
    static void testGetLatestScan1() {
        AccountDataQualityScanWrapper result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = AccountDataQualityScanController.getLatestScan();

            Test.stopTest();
        }

        Assert.isNull(result);
    }

    /**
     * 取引先Cursorと管理レコードを作成してスキャンを開始
     */
    @IsTest
    static void testStartScan1() {
        insert new Account(Name = 'Controllerスキャン取引先');
        AccountDataQualityScanWrapper startResult;
        DataQualityScan__c savedScan;

        System.runAs(testAdminUser) {
            Test.startTest();

            startResult = AccountDataQualityScanController.startScan();

            Test.stopTest();
            savedScan = [
                SELECT
                     Status__c
                    ,Total_Count__c
                    ,Processed_Count__c
                    ,Requested_By__c
                FROM
                    DataQualityScan__c
                WHERE
                    Id =: startResult.scanId
            ];
        }

        Assert.areEqual(AccountDataQualityScanService.STATUS_PENDING, startResult.status);
        Assert.areEqual(AccountDataQualityScanService.STATUS_COMPLETED, savedScan.Status__c);
        Assert.areEqual(1, savedScan.Total_Count__c);
        Assert.areEqual(testAdminUser.Id, savedScan.Requested_By__c);
    }

    /**
     * 実行中スキャンがある場合は新しい開始を拒否
     */
    @IsTest
    static void testStartScan2() {
        System.runAs(testAdminUser) {
            insert new DataQualityScan__c(
                Status__c = AccountDataQualityScanService.STATUS_RUNNING,
                Target_Object__c = 'Account',
                Total_Count__c = 10,
                Processed_Count__c = 0,
                Missing_Phone_Count__c = 0,
                Missing_Industry_Count__c = 0,
                Missing_Address_Count__c = 0,
                Missing_Website_Count__c = 0,
                Missing_Account_Number_Count__c = 0,
                Started_At__c = System.now(),
                Requested_By__c = UserInfo.getUserId(),
                Active_Key__c = AccountDataQualityScanService.ACCOUNT_ACTIVE_KEY
            );
            Test.startTest();
            try {
                AccountDataQualityScanController.startScan();
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('実行中'));
            }
            Test.stopTest();
        }
    }

    /**
     * 同時開始要求の一意キー競合
     */
    @IsTest
    static void testInsertScanRecord() {
        System.runAs(testAdminUser) {
            AccountDataQualityScanService service = new AccountDataQualityScanService();
            DataQualityScan__c first = service.createPendingScan(0, testAdminUser.Id);
            DataQualityScan__c concurrent = service.createPendingScan(0, testAdminUser.Id);
            insert first;
            Database.SaveResult rejected = Database.insert(concurrent, false, AccessLevel.USER_MODE);
            Test.startTest();
            try {
                AccountDataQualityScanController.insertScanRecord(concurrent);
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains(rejected.getErrors()[0].getMessage()));
            }
            Test.stopTest();
            Assert.isNull(concurrent.Id);
        }
    }

    /**
     * 保存済みの直近スキャンを表示値へ変換
     */
    @IsTest
    static void testGetLatestScan2() {
        DataQualityScan__c scanRecord;
        AccountDataQualityScanWrapper result;

        System.runAs(testAdminUser) {
            scanRecord = new DataQualityScan__c(
                Target_Object__c = 'Account', Processed_Count__c = 0, Missing_Phone_Count__c = 0,
                Missing_Industry_Count__c = 0, Missing_Address_Count__c = 0, Missing_Website_Count__c = 0,
                Missing_Account_Number_Count__c = 0
            );
            scanRecord.Status__c = AccountDataQualityScanService.STATUS_COMPLETED;
            scanRecord.Total_Count__c = 4;
            scanRecord.Started_At__c = System.now();
            scanRecord.Requested_By__c = UserInfo.getUserId();
            scanRecord.Active_Key__c = null;
            scanRecord.Processed_Count__c = 4;
            scanRecord.Completed_At__c = System.now();
            insert scanRecord;
            Test.startTest();

            result = AccountDataQualityScanController.getLatestScan();

            Test.stopTest();
        }

        Assert.areEqual('', result.accessErrorMessage);
        Assert.areEqual(scanRecord.Id, result.scanId);
        Assert.areEqual(100, result.progressPercent);
    }

    /**
     * 参照権限不足なら履歴取得前に終了
     */
    @IsTest
    static void testGetLatestScanForAccess() {
        System.runAs(testAdminUser) {
            Test.startTest();
            AccountDataQualityScanWrapper result = AccountDataQualityScanController.getLatestScanForAccess(false);
            Assert.areEqual('取引先またはスキャン結果の参照権限が必要です。システム管理者にお問い合わせください。', result.accessErrorMessage);
            Assert.areEqual(0, Limits.getQueries());
            Assert.areEqual(0, Limits.getDmlStatements());
            Assert.areEqual(0, Limits.getQueueableJobs());
            Test.stopTest();
        }
    }

    /**
     * 参照権限不足なら開始前に終了
     */
    @IsTest
    static void testStartScanForAccess() {
        System.runAs(testAdminUser) {
            Test.startTest();
            AccountDataQualityScanWrapper result = AccountDataQualityScanController.startScanForAccess(false);
            Assert.areEqual('取引先またはスキャン結果の参照権限が必要です。システム管理者にお問い合わせください。', result.accessErrorMessage);
            Assert.areEqual(0, Limits.getQueries());
            Assert.areEqual(0, Limits.getDmlStatements());
            Assert.areEqual(0, Limits.getQueueableJobs());
            Test.stopTest();
        }
    }

}