/**
 * 取引先データ品質スキャン画面
 */
@IsTest
private with sharing class AccountDataQualityScanQueueableTest {
    private static final DataQualityScan__c EMPTY_SCAN = new DataQualityScan__c(
        Target_Object__c = 'Account', Processed_Count__c = 0, Missing_Phone_Count__c = 0,
        Missing_Industry_Count__c = 0, Missing_Address_Count__c = 0, Missing_Website_Count__c = 0,
        Missing_Account_Number_Count__c = 0
    );

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 1区間で全取引先を集計して完了
     */
    @IsTest
    static void testEnqueueInitialJob1() {
        insert new Account(Name = '不足項目のある取引先');
        DataQualityScan__c scanRecord;
        Database.Cursor accountCursor;
        DataQualityScan__c result;

        System.runAs(testAdminUser) {
            scanRecord = EMPTY_SCAN.clone();
            scanRecord.Status__c = AccountDataQualityScanService.STATUS_PENDING;
            scanRecord.Total_Count__c = 1;
            scanRecord.Started_At__c = System.now();
            scanRecord.Requested_By__c = UserInfo.getUserId();
            scanRecord.Active_Key__c = AccountDataQualityScanService.ACCOUNT_ACTIVE_KEY;
            insert scanRecord;
            accountCursor = new AccountDataQualityScanSelector().createAccountCursor();
            Test.startTest();

            new AccountDataQualityScanQueueable(accountCursor, 0, scanRecord.Id).enqueueInitialJob();

            Test.stopTest();
            result = getScan(scanRecord.Id);
        }

        Assert.areEqual(AccountDataQualityScanService.STATUS_COMPLETED, result.Status__c);
        Assert.areEqual(1, result.Processed_Count__c);
        Assert.areEqual(1, result.Missing_Phone_Count__c);
        Assert.isNull(result.Active_Key__c);
    }

    /**
     * 対象0件でも完了状態を記録
     */
    @IsTest
    static void testEnqueueInitialJob2() {
        DataQualityScan__c scanRecord;
        Database.Cursor accountCursor;
        DataQualityScan__c result;

        System.runAs(testAdminUser) {
            scanRecord = EMPTY_SCAN.clone();
            scanRecord.Status__c = AccountDataQualityScanService.STATUS_PENDING;
            scanRecord.Total_Count__c = 0;
            scanRecord.Started_At__c = System.now();
            scanRecord.Requested_By__c = UserInfo.getUserId();
            scanRecord.Active_Key__c = AccountDataQualityScanService.ACCOUNT_ACTIVE_KEY;
            insert scanRecord;
            accountCursor = new AccountDataQualityScanSelector().createAccountCursor();
            Test.startTest();

            new AccountDataQualityScanQueueable(accountCursor, 0, scanRecord.Id).enqueueInitialJob();

            Test.stopTest();
            result = getScan(scanRecord.Id);
        }

        Assert.areEqual(AccountDataQualityScanService.STATUS_COMPLETED, result.Status__c);
        Assert.areEqual(0, result.Processed_Count__c);
    }

    /**
     * 端数を含む複数区間を実際に連鎖して全件を重複なく集計
     */
    @IsTest
    static void testEnqueueInitialJob3() {
        List<Account> accounts = new List<Account>();
        for (Integer index = 0; index < 5; index++) {
            Account accountRecord = new Account(Name = '連鎖取引先' + index);
            accountRecord.Phone = index < 2 ? '03-0000-0000' : null;
            accountRecord.Website = index < 4 ? 'https://example.com' : null;
            accounts.add(accountRecord);
        }
        insert accounts;
        DataQualityScan__c result;

        System.runAs(testAdminUser) {
            DataQualityScan__c scanRecord = createPendingScan(accounts.size());
            insert scanRecord;
            Database.Cursor accountCursor = new AccountDataQualityScanSelector().createAccountCursor();
            AccountDataQualityScanQueueable job = new AccountDataQualityScanQueueable(accountCursor, 0, scanRecord.Id);
            job.setFetchSizeForTest(2);
            Test.startTest();

            job.enqueueInitialJob();

            Test.stopTest();
            result = getScan(scanRecord.Id);
        }

        Assert.areEqual(AccountDataQualityScanService.STATUS_COMPLETED, result.Status__c);
        Assert.areEqual(5, result.Processed_Count__c);
        Assert.areEqual(3, result.Missing_Phone_Count__c);
        Assert.areEqual(1, result.Missing_Website_Count__c);
        Assert.isNull(result.Active_Key__c);
        Assert.isNotNull(result.Completed_At__c);
    }

    /**
     * 既定の連鎖数を超えるスキャンの完了
     */
    @IsTest
    static void testEnqueueInitialJob4() {
        List<Account> accounts = new List<Account>();
        for (Integer index = 0; index < 6; index++) {
            accounts.add(new Account(Name = '6段連鎖取引先' + index));
        }
        insert accounts;
        DataQualityScan__c result;

        System.runAs(testAdminUser) {
            DataQualityScan__c scanRecord = createPendingScan(accounts.size());
            insert scanRecord;
            Database.Cursor accountCursor = new AccountDataQualityScanSelector().createAccountCursor();
            AccountDataQualityScanQueueable job = new AccountDataQualityScanQueueable(accountCursor, 0, scanRecord.Id);
            job.setFetchSizeForTest(1);
            Test.startTest();

            job.enqueueInitialJob();

            Test.stopTest();
            result = getScan(scanRecord.Id);
        }

        Assert.areEqual(AccountDataQualityScanService.STATUS_COMPLETED, result.Status__c);
        Assert.areEqual(6, result.Processed_Count__c);
        Assert.areEqual(6, result.Missing_Phone_Count__c);
        Assert.isNull(result.Active_Key__c);
    }

    /**
     * 非同期失敗を安全な文言で記録し再実行を許可
     */
    @IsTest
    static void testExecute1() {
        DataQualityScan__c result;

        System.runAs(testAdminUser) {
            DataQualityScan__c scanRecord = EMPTY_SCAN.clone();
            scanRecord.Status__c = AccountDataQualityScanService.STATUS_RUNNING;
            scanRecord.Total_Count__c = 10;
            scanRecord.Started_At__c = System.now();
            scanRecord.Requested_By__c = UserInfo.getUserId();
            scanRecord.Active_Key__c = AccountDataQualityScanService.ACCOUNT_ACTIVE_KEY;
            insert scanRecord;
            AccountDataQualityScanQueueable job = new AccountDataQualityScanQueueable(null, 0, scanRecord.Id);
            Test.startTest();

            job.execute(new FailedFinalizerContext());

            Test.stopTest();
            result = getScan(scanRecord.Id);
        }

        Assert.areEqual(AccountDataQualityScanService.STATUS_FAILED, result.Status__c);
        Assert.areEqual(AccountDataQualityScanService.SAFE_FAILURE_MESSAGE, result.Error_Message__c);
        Assert.isNull(result.Active_Key__c);
        Assert.isNotNull(result.Completed_At__c);
    }

    /**
     * 標準ジョブに残す例外と Finalizer が保存する DML 原文
     */
    @IsTest
    static void testExecute2() {
        System.runAs(testAdminUser) {
            AccountDataQualityScanService service = new AccountDataQualityScanService();
            DataQualityScan__c scan = service.createPendingScan(0, testAdminUser.Id);
            insert scan;
            Test.startTest();
            try {
                update as user new DataQualityScan__c();
                Assert.fail();
            } catch (DmlException e) {
                FailedFinalizerContext context = new FailedFinalizerContext();
                context.failure = AccountDataQualityScanService.jobFailure('スキャン進捗の保存', e);
                Assert.isTrue(context.failure.getMessage().contains(e.getDmlMessage(0)));
                new AccountDataQualityScanQueueable(null, 0, scan.Id).execute(context);
                DataQualityScan__c failed = getScan(scan.Id);
                Assert.isTrue(failed.Error_Message__c.contains(e.getDmlMessage(0)));
                Assert.isNull(failed.Active_Key__c);
            }
            Test.stopTest();
        }
    }

    /**
     * カーソル未指定時のジョブ登録拒否
     */
    @IsTest
    static void testEnqueueInitialJob5() {
        System.runAs(testAdminUser) {
            Id scanId = Id.valueOf(DataQualityScan__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001');
            AccountDataQualityScanQueueable job = new AccountDataQualityScanQueueable(null, 0, scanId);
            Test.startTest();
            try {
                job.enqueueInitialJob();
                Assert.fail();
            } catch (AccountDataQualityScanService.ScanException e) {
                Assert.areEqual('スキャンを開始するための状態がありません。', e.getMessage());
            }
            Assert.areEqual(0, Limits.getQueueableJobs());
            Test.stopTest();
        }
    }

    /**
     * スキャン ID 未指定時のジョブ登録拒否
     */
    @IsTest
    static void testEnqueueInitialJob6() {
        System.runAs(testAdminUser) {
            Database.Cursor accountCursor = new AccountDataQualityScanSelector().createAccountCursor();
            AccountDataQualityScanQueueable job = new AccountDataQualityScanQueueable(accountCursor, 0, null);
            Test.startTest();
            try {
                job.enqueueInitialJob();
                Assert.fail();
            } catch (AccountDataQualityScanService.ScanException e) {
                Assert.areEqual('スキャンを開始するための状態がありません。', e.getMessage());
            }
            Assert.areEqual(0, Limits.getQueueableJobs());
            Test.stopTest();
        }
    }

    /**
     * 取引先データ品質スキャン画面
     */
    private class FailedFinalizerContext implements FinalizerContext {
        public Exception failure = new AccountDataQualityScanService.ScanException('内部障害の詳細');

        /**
         * 永続化しないテストジョブのIDを返却
         * @return ジョブ未登録のためnull
         */
        public Id getAsyncApexJobId() {
            return null;
        }

        /**
         * テスト用リクエスト識別子を返却
         * @return 固定のテスト用識別子
         */
        public String getRequestId() {
            return 'quality-scan-test-request';
        }

        /**
         * 非同期ジョブの未処理例外を通知
         * @return 未処理例外の終了状態
         */
        public ParentJobResult getResult() {
            return ParentJobResult.UNHANDLED_EXCEPTION;
        }

        /**
         * 利用者向け文言に含めない内部障害を返却
         * @return テスト用の内部例外
         */
        public Exception getException() {
            return failure;
        }
    }

    /**
     * 継続カーソル消失時の集計停止
     */
    @IsTest
    static void testExecute3() {
        System.runAs(testAdminUser) {
            DataQualityScan__c scan = createPendingScan(0);
            insert scan;
            Test.startTest();
            System.enqueueJob(new AccountDataQualityScanQueueable(null, 0, scan.Id));
            try {
                Test.stopTest();
                Assert.fail();
            } catch (AccountDataQualityScanService.ScanException e) {
                Assert.isTrue(e.getMessage().contains('継続するための状態'));
            }
        }
    }

    /**
     * テスト対象スキャンの再取得
     * @param scanId 対象スキャンのID
     * @return テスト対象スキャン
     */
    private static DataQualityScan__c getScan(Id scanId) {
        return [
            SELECT
                 Status__c
                ,Active_Key__c
                ,Processed_Count__c
                ,Missing_Phone_Count__c
                ,Missing_Website_Count__c
                ,Completed_At__c
                ,Error_Message__c
            FROM
                DataQualityScan__c
            WHERE
                Id =: scanId
        ];
    }

    /**
     * 区間処理の開始前となるスキャンを作成
     * @param totalCount 区間処理で読み取る対象件数
     * @return 保存前の実行待ちスキャン
     */
    private static DataQualityScan__c createPendingScan(Integer totalCount) {
        DataQualityScan__c scan = EMPTY_SCAN.clone();
        scan.Status__c = AccountDataQualityScanService.STATUS_PENDING;
        scan.Total_Count__c = totalCount;
        scan.Started_At__c = System.now();
        scan.Requested_By__c = UserInfo.getUserId();
        scan.Active_Key__c = AccountDataQualityScanService.ACCOUNT_ACTIVE_KEY;
        return scan;
    }
}