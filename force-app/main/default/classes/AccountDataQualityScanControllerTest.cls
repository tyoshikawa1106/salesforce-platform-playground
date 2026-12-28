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
                SELECT Status__c, TotalCount__c, ProcessedCount__c, RequestedBy__c
                FROM DataQualityScan__c
                WHERE Id = :startResult.scanId
            ];
        }
        Assert.areEqual(AccountDataQualityScanService.STATUS_PENDING, startResult.status);
        Assert.areEqual(AccountDataQualityScanService.STATUS_COMPLETED, savedScan.Status__c);
        Assert.areEqual(1, savedScan.TotalCount__c);
        Assert.areEqual(testAdminUser.Id, savedScan.RequestedBy__c);
    }

    /**
     * 実行中スキャンがある場合は新しい開始を拒否
     */
    @IsTest
    static void testStartScan2() {
        System.runAs(testAdminUser) {
            insert new DataQualityScan__c(
                Status__c = AccountDataQualityScanService.STATUS_RUNNING,
                TargetObject__c = 'Account',
                TotalCount__c = 10,
                ProcessedCount__c = 0,
                MissingPhoneCount__c = 0,
                MissingIndustryCount__c = 0,
                MissingAddressCount__c = 0,
                MissingWebsiteCount__c = 0,
                MissingAccountNumberCount__c = 0,
                StartedAt__c = System.now(),
                RequestedBy__c = UserInfo.getUserId(),
                ActiveKey__c = AccountDataQualityScanService.ACCOUNT_ACTIVE_KEY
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
                TargetObject__c = 'Account',
                ProcessedCount__c = 0,
                MissingPhoneCount__c = 0,
                MissingIndustryCount__c = 0,
                MissingAddressCount__c = 0,
                MissingWebsiteCount__c = 0,
                MissingAccountNumberCount__c = 0
            );
            scanRecord.Status__c = AccountDataQualityScanService.STATUS_COMPLETED;
            scanRecord.TotalCount__c = 4;
            scanRecord.StartedAt__c = System.now();
            scanRecord.RequestedBy__c = UserInfo.getUserId();
            scanRecord.ActiveKey__c = null;
            scanRecord.ProcessedCount__c = 4;
            scanRecord.CompletedAt__c = System.now();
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
    static void testGetLatestScanForAccess1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            AccountDataQualityScanWrapper result = AccountDataQualityScanController.getLatestScanForAccess(false);
            Assert.areEqual(
                '取引先またはスキャン結果の参照権限が必要です。システム管理者にお問い合わせください。',
                result.accessErrorMessage
            );
            Assert.areEqual(0, Limits.getQueries());
            Assert.areEqual(0, Limits.getDmlStatements());
            Assert.areEqual(0, Limits.getQueueableJobs());
            Test.stopTest();
        }
    }

    /**
     * 作成・編集不可の場合は実行中キーを保存しない
     */
    @IsTest
    static void testStartScanForAccess2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            AccountDataQualityScanWrapper result = AccountDataQualityScanController.startScanForAccess(true, false);
            Assert.isTrue(result.accessErrorMessage.contains('作成・編集権限'));
            Assert.areEqual(0, Limits.getQueries());
            Assert.areEqual(0, Limits.getDmlStatements());
            Assert.areEqual(0, Limits.getQueueableJobs());
            Test.stopTest();
        }
    }

    /**
     * 参照不可の場合はスキャンを開始しない
     */
    @IsTest
    static void testStartScanForAccess1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            AccountDataQualityScanWrapper result = AccountDataQualityScanController.startScanForAccess(false, false);
            Assert.areEqual(
                '取引先またはスキャン結果の参照権限が必要です。システム管理者にお問い合わせください。',
                result.accessErrorMessage
            );
            Assert.areEqual(0, Limits.getQueries());
            Assert.areEqual(0, Limits.getDmlStatements());
            Assert.areEqual(0, Limits.getQueueableJobs());
            Test.stopTest();
        }
    }

    /**
     * 参照判定後に管理レコードの照会が拒否されても内部情報を返さない
     */
    @IsTest
    static void testGetLatestScanForAccess2() {
        System.runAs(testAdminUser) {
            User restrictedUser = createRestrictedUser();
            System.runAs(restrictedUser) {
                Test.startTest();
                Assert.isFalse(
                    DataQualityScan__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).isAccessible()
                );
                try {
                    AccountDataQualityScanController.getLatestScanForAccess(true);
                    Assert.fail();
                } catch (AuraHandledException e) {
                    Assert.areEqual('スキャン状態を取得できませんでした。権限設定を確認してください。', e.getMessage());
                }
                Test.stopTest();
            }
        }
    }

    /**
     * 受付判定後に実行中キーの照会を拒否された場合はジョブを登録しない
     */
    @IsTest
    static void testStartScanForAccess3() {
        System.runAs(testAdminUser) {
            User restrictedUser = createRestrictedUser();
            System.runAs(restrictedUser) {
                Test.startTest();
                try {
                    AccountDataQualityScanController.startScanForAccess(true, true);
                    Assert.fail();
                } catch (AuraHandledException e) {
                    Assert.areEqual(
                        'スキャンを開始できませんでした。権限を確認してもう一度お試しください。',
                        e.getMessage()
                    );
                }
                Assert.areEqual(0, Limits.getQueueableJobs());
                Assert.areEqual(0, Limits.getDmlStatements());
                Test.stopTest();
            }
        }
    }

    /**
     * スキャン管理レコードを参照できない利用者の準備
     * @return 最小アクセス権限のテストユーザー
     */
    private static User createRestrictedUser() {
        Profile minimumAccess = [
            SELECT Id
            FROM Profile
            WHERE Name = 'Minimum Access - Salesforce'
            WITH USER_MODE
            LIMIT 1
        ];
        User restrictedUser = new User(
            LastName = '権限確認',
            Alias = 'scanmin',
            ProfileId = minimumAccess.Id,
            Username = 'scanmin.' + UserInfo.getOrganizationId() + '.' + System.now().getTime() + '@example.invalid',
            Email = 'scanmin@example.invalid',
            LanguageLocaleKey = 'ja',
            LocaleSidKey = 'ja_JP',
            TimeZoneSidKey = 'Asia/Tokyo',
            EmailEncodingKey = 'UTF-8'
        );
        insert restrictedUser;
        return restrictedUser;
    }
}