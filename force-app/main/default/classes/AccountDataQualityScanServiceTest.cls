/**
 * 取引先データ品質スキャン画面
 */
@IsTest
private with sharing class AccountDataQualityScanServiceTest {
    private static AccountDataQualityScanService service = new AccountDataQualityScanService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());
    private static final DataQualityScan__c EMPTY_SCAN = new DataQualityScan__c(
        TargetObject__c = 'Account',
        ProcessedCount__c = 0,
        MissingPhoneCount__c = 0,
        MissingIndustryCount__c = 0,
        MissingAddressCount__c = 0,
        MissingWebsiteCount__c = 0,
        MissingAccountNumberCount__c = 0
    );

    /**
     * 保存処理名と行別の失敗理由を後続処理へ引き継ぐ例外
     */
    @IsTest
    static void testCreateJobFailure() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                update as user new DataQualityScan__c();
                Assert.fail();
            } catch (DmlException e) {
                AsyncException failure = AccountDataQualityScanService.createJobFailure('スキャン進捗の保存', e);
                Assert.isTrue(failure.getMessage().startsWith('スキャン進捗の保存：'));
                Assert.isTrue(failure.getMessage().contains(e.getDmlMessage(0)));
                Assert.areEqual(e.getMessage(), failure.getCause().getMessage());
            }
            Test.stopTest();
        }
    }

    /** 保存済みの実行中キー、総件数、処理位置の不一致を個別に拒否 */
    @IsTest
    static void testValidateScanPosition() {
        System.runAs(testAdminUser) {
            DataQualityScan__c scan = service.createPendingScan(501, testAdminUser.Id);
            scan.ProcessedCount__c = 500;
            DataQualityScan__c noKey = scan.clone();
            noKey.ActiveKey__c = null;
            DataQualityScan__c differentTotal = scan.clone();
            differentTotal.TotalCount__c = 500;
            DataQualityScan__c differentPosition = scan.clone();
            differentPosition.ProcessedCount__c = 0;
            Test.startTest();
            service.validateScanPosition(scan, 500, 501);
            for (
                DataQualityScan__c invalid : new List<DataQualityScan__c>{ noKey, differentTotal, differentPosition }
            ) {
                try {
                    service.validateScanPosition(invalid, 500, 501);
                    Assert.fail();
                } catch (AccountDataQualityScanService.ScanException e) {
                    Assert.areEqual('スキャンの実行状態と保存された進捗が一致しません。', e.getMessage());
                }
            }
            Test.stopTest();
        }
    }

    /**
     * 不足件数の累積と途中・最終区間の遷移、処理対象外の状態を確認
     */
    @IsTest
    static void testApplyChunk() {
        System.runAs(testAdminUser) {
            Test.startTest();
            verifyCompletedChunk();

            verifyBillingAddress();

            // 途中区間では累積値を保持して処理中を継続
            DataQualityScan__c partialScanRecord = EMPTY_SCAN.clone();
            partialScanRecord.Status__c = AccountDataQualityScanService.STATUS_PENDING;
            partialScanRecord.TotalCount__c = 5;
            partialScanRecord.StartedAt__c = System.now();
            partialScanRecord.RequestedBy__c = UserInfo.getUserId();
            partialScanRecord.ActiveKey__c = AccountDataQualityScanService.ACCOUNT_ACTIVE_KEY;
            DataQualityScan__c partialResult;

            partialResult = service.applyChunk(
                partialScanRecord,
                new List<Account>{ new Account(Name = '途中取引先') },
                1
            );

            Assert.areEqual(AccountDataQualityScanService.STATUS_RUNNING, partialResult.Status__c);
            Assert.areEqual(1, partialResult.ProcessedCount__c);
            Assert.areEqual(AccountDataQualityScanService.ACCOUNT_ACTIVE_KEY, partialResult.ActiveKey__c);

            // 終了済みスキャンの再集計を拒否
            DataQualityScan__c finishedScanRecord = EMPTY_SCAN.clone();
            finishedScanRecord.Status__c = AccountDataQualityScanService.STATUS_COMPLETED;
            finishedScanRecord.TotalCount__c = 1;
            finishedScanRecord.StartedAt__c = System.now();
            finishedScanRecord.RequestedBy__c = UserInfo.getUserId();
            finishedScanRecord.ActiveKey__c = null;
            try {
                service.applyChunk(finishedScanRecord, new List<Account>(), 1);
                Assert.fail();
            } catch (AccountDataQualityScanService.ScanException e) {
                Assert.isTrue(e.getMessage().contains('終了済み'));
            }

            // 管理レコードがない場合は処理単位の集計を拒否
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
     * スキャンの失敗を記録し、対象がない場合は更新しない
     */
    @IsTest
    static void testMarkFailed() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 失敗時は再実行できる状態へ変更
            DataQualityScan__c scanRecord = EMPTY_SCAN.clone();
            scanRecord.Status__c = AccountDataQualityScanService.STATUS_RUNNING;
            scanRecord.TotalCount__c = 1;
            scanRecord.StartedAt__c = System.now();
            scanRecord.RequestedBy__c = UserInfo.getUserId();
            scanRecord.ActiveKey__c = AccountDataQualityScanService.ACCOUNT_ACTIVE_KEY;
            DataQualityScan__c result;

            result = service.markFailed(scanRecord, null);

            Assert.areEqual(AccountDataQualityScanService.STATUS_FAILED, result.Status__c);
            Assert.areEqual(AccountDataQualityScanService.SAFE_FAILURE_MESSAGE, result.ErrorMessage__c);
            Assert.isNull(result.ActiveKey__c);
            Assert.areEqual(AccountDataQualityScanService.STATUS_RUNNING, scanRecord.Status__c);

            // 管理レコードが存在しない場合の失敗記録はIDを持たない
            Assert.isNull(service.markFailed(null, '処理失敗').Id);
            Test.stopTest();
        }
    }

    /**
     * 空の一覧と先頭レコードの取得を確認
     */
    @IsTest
    static void testGetFirstScan() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 空の検索結果を非 null のスキャン管理レコードへ変換
            DataQualityScan__c result;

            result = service.getFirstScan(new List<DataQualityScan__c>());

            Assert.isNotNull(result);
            Assert.isNull(result.Id);

            // スキャン一覧の先頭レコードを返す
            DataQualityScan__c scan = service.createPendingScan(2, testAdminUser.Id);
            scan.Id = Id.valueOf(
                DataQualityScan__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() +
                    '000000000001'
            );
            scan.ProcessedCount__c = 1;
            Assert.areEqual(scan, service.getFirstScan(new List<DataQualityScan__c>{ scan }));
            Test.stopTest();
        }
    }

    /**
     * 保存済みの実行中スキャンがない場合だけ開始を許可
     */
    @IsTest
    static void testCanStartScan() {
        Id savedScanId = Id.valueOf(
            DataQualityScan__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000000'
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
                Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).isAccessible() &&
                    DataQualityScan__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).isAccessible(),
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
            Assert.areEqual(0, service.createPendingScan(null, testAdminUser.Id).TotalCount__c);
            Assert.areEqual(AccountDataQualityScanService.STATUS_PENDING, scan.Status__c);
            Assert.areEqual(testAdminUser.Id, scan.RequestedBy__c);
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
            scan.Id = Id.valueOf(
                DataQualityScan__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() +
                    '000000000001'
            );
            scan.ProcessedCount__c = 1;
            AccountDataQualityScanWrapper halfway = service.createViewModel(scan);
            Assert.areEqual(50, halfway.progressPercent);
            scan.Status__c = AccountDataQualityScanService.STATUS_COMPLETED;
            scan.TotalCount__c = 0;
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
            scan.Id = Id.valueOf(
                DataQualityScan__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() +
                    '000000000001'
            );
            scan.ProcessedCount__c = 1;
            scan.Status__c = AccountDataQualityScanService.STATUS_COMPLETED;
            Assert.isTrue(service.isCompleted(scan));
            Test.stopTest();
        }
    }

    /**
     * 不足項目を累積して最終区間で完了へ遷移
     */
    private static void verifyCompletedChunk() {
        DataQualityScan__c scanRecord = EMPTY_SCAN.clone();
        scanRecord.Status__c = AccountDataQualityScanService.STATUS_PENDING;
        scanRecord.TotalCount__c = 2;
        scanRecord.StartedAt__c = System.now();
        scanRecord.RequestedBy__c = UserInfo.getUserId();
        scanRecord.ActiveKey__c = AccountDataQualityScanService.ACCOUNT_ACTIVE_KEY;
        Account completeAccount = createCompleteAccount('完全な取引先');
        Account missingAccount = new Account(Name = '不足する取引先');
        DataQualityScan__c result;

        result = service.applyChunk(scanRecord, new List<Account>{ completeAccount, missingAccount }, 2);

        Assert.areEqual(AccountDataQualityScanService.STATUS_COMPLETED, result.Status__c);
        Assert.areEqual(2, result.ProcessedCount__c);
        Assert.areEqual(1, result.MissingPhoneCount__c);
        Assert.areEqual(1, result.MissingIndustryCount__c);
        Assert.areEqual(1, result.MissingAddressCount__c);
        Assert.areEqual(1, result.MissingWebsiteCount__c);
        Assert.areEqual(1, result.MissingAccountNumberCount__c);
        Assert.isNull(result.ActiveKey__c);
        Assert.isNotNull(result.CompletedAt__c);
        Assert.areEqual(AccountDataQualityScanService.STATUS_PENDING, scanRecord.Status__c);
        Assert.areEqual(0, scanRecord.ProcessedCount__c);
    }

    /**
     * 請求先住所の5項目のいずれかが空なら住所不足として集計
     */
    private static void verifyBillingAddress() {
        DataQualityScan__c scanRecord = EMPTY_SCAN.clone();
        scanRecord.Status__c = AccountDataQualityScanService.STATUS_RUNNING;
        scanRecord.TotalCount__c = 1;
        scanRecord.StartedAt__c = System.now();
        scanRecord.RequestedBy__c = UserInfo.getUserId();
        scanRecord.ActiveKey__c = AccountDataQualityScanService.ACCOUNT_ACTIVE_KEY;
        Account accountRecord = createCompleteAccount('郵便番号なし取引先');
        accountRecord.BillingPostalCode = null;
        DataQualityScan__c result;

        result = service.applyChunk(scanRecord, new List<Account>{ accountRecord }, 1);

        Assert.areEqual(1, result.MissingAddressCount__c);
        Assert.areEqual(0, result.MissingPhoneCount__c);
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