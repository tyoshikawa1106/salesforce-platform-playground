/**
 * テストデータ一括削除画面
 */
@IsTest
private with sharing class TestDataDeleteControllerTest {
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    private static String environmentError = OrgEnvironment.isSandbox()
        ? ''
        : 'Scratch Org・Sandboxでのみ実行できます。';

    /**
     * 一括削除の確認後に環境を判定し、受付後の重複起動を防止
     */
    @IsTest
    static void testStartRun1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            TestDataDeleteWrapper accepted = TestDataDeleteController.startRun('DELETE_ALL');
            Assert.areEqual(environmentError, accepted.errorMessage);
            if (String.isEmpty(environmentError)) {
                Assert.isTrue(String.isNotBlank(accepted.jobId));
                TestDataDeleteWrapper duplicate = TestDataDeleteController.startRun('DELETE_ALL');
                Assert.areEqual('', duplicate.jobId);
                System.abortJob(accepted.jobId);
            } else {
                Assert.areEqual('', accepted.jobId);
                Integer batchJobCount = [
                    SELECT COUNT()
                    FROM AsyncApexJob
                    WHERE ApexClass.Name = 'TestDataDeleteBatch'
                ];
                Assert.areEqual(0, batchJobCount);
            }
            Test.stopTest();
        }
    }

    /**
     * 指定した削除ジョブの実行状態または環境による制限理由を返す
     */
    @IsTest
    static void testGetView1() {
        System.runAs(testAdminUser) {
            Id jobId;
            if (String.isEmpty(environmentError)) {
                TestDataDeleteWrapper accepted = TestDataDeleteController.startRun('DELETE_ALL');
                jobId = accepted.jobId;
            }
            Test.startTest();
            TestDataDeleteWrapper view = TestDataDeleteController.getView(jobId);
            if (String.isNotEmpty(environmentError)) {
                Assert.areEqual(environmentError, view.errorMessage);
            } else {
                Assert.areEqual('RUNNING', view.executionState);
                Assert.areEqual(jobId, view.jobs[0].Id);
                System.abortJob(jobId);
            }
            Test.stopTest();
        }
    }

    /**
     * 実効権限を適用して残件数を取得
     */
    @IsTest
    static void testGetRemaining1() {
        System.runAs(testAdminUser) {
            insert new Account(Name = '任意の名称');
            Test.startTest();
            TestDataDeleteWrapper response = TestDataDeleteController.getRemaining('Account');
            Test.stopTest();
            Assert.areEqual(environmentError, response.errorMessage);
            Assert.areEqual(String.isEmpty(environmentError) ? 1 : 0, response.remaining);
        }
    }

    /**
     * 未確認の削除開始を拒否
     */
    @IsTest
    static void testStartRun2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            TestDataDeleteWrapper response = TestDataDeleteController.startRun('');
            Test.stopTest();
            Assert.areEqual('', response.jobId);
            Assert.isTrue(
                String.isEmpty(environmentError)
                    ? response.errorMessage.contains('確認')
                    : response.errorMessage == environmentError
            );
        }
    }

    /**
     * 対象外オブジェクトを拒否
     */
    @IsTest
    static void testGetRemaining2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            TestDataDeleteWrapper response = TestDataDeleteController.getRemaining('User');
            Test.stopTest();
            Assert.isTrue(
                String.isEmpty(environmentError)
                    ? response.errorMessage.contains('対象では')
                    : response.errorMessage == environmentError
            );
        }
    }

    /**
     * 現在の実行条件を取得
     */
    @IsTest
    static void testGetView2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            TestDataDeleteWrapper response = TestDataDeleteController.getView(null);
            Test.stopTest();
            Assert.areEqual(environmentError, response.errorMessage);
            Assert.isTrue(response.jobs.isEmpty());
        }
    }

    /**
     * 有効な価格表エントリを除外せず集計
     */
    @IsTest
    static void testGetRemaining3() {
        System.runAs(testAdminUser) {
            Product2 product = new Product2(Name = '通常の価格', IsActive = true);
            insert product;
            update new Pricebook2(Id = Test.getStandardPricebookId(), IsActive = true);
            insert new PricebookEntry(
                Pricebook2Id = Test.getStandardPricebookId(),
                Product2Id = product.Id,
                UnitPrice = 1200,
                IsActive = true
            );
            Test.startTest();
            TestDataDeleteWrapper response = TestDataDeleteController.getRemaining('PricebookEntry');
            Test.stopTest();
            Assert.areEqual(environmentError, response.errorMessage);
            Assert.areEqual(String.isEmpty(environmentError) ? 1 : 0, response.remaining);
        }
    }

    /**
     * 権限不足時の実行状況取得の拒否
     */
    @IsTest
    static void testGetViewForConditions() {
        System.runAs(testAdminUser) {
            UserPermissionAccess denied = (UserPermissionAccess) JSON.deserialize(
                '{"PermissionsModifyAllData":false}',
                UserPermissionAccess.class
            );
            Test.startTest();
            TestDataDeleteWrapper result = TestDataDeleteController.getViewForConditions(
                null,
                new List<UserPermissionAccess>{ denied },
                TestDataDeleteService.Environment.SANDBOX
            );
            Assert.areEqual(
                '「すべてのデータの編集」権限が必要です。システム管理者にお問い合わせください。',
                result.errorMessage
            );
            Assert.areEqual('', result.jobId);
            Assert.areEqual(0, Limits.getQueries());
            Assert.areEqual(0, Limits.getDmlStatements());
            Test.stopTest();
        }
    }

    /**
     * 権限不足時の残件数取得の拒否
     */
    @IsTest
    static void testGetRemainingForConditions() {
        System.runAs(testAdminUser) {
            UserPermissionAccess denied = (UserPermissionAccess) JSON.deserialize(
                '{"PermissionsModifyAllData":false}',
                UserPermissionAccess.class
            );
            Test.startTest();
            TestDataDeleteWrapper result = TestDataDeleteController.getRemainingForConditions(
                'Account',
                new List<UserPermissionAccess>{ denied },
                TestDataDeleteService.Environment.SANDBOX
            );
            Assert.areEqual(
                '「すべてのデータの編集」権限が必要です。システム管理者にお問い合わせください。',
                result.errorMessage
            );
            Assert.areEqual('', result.jobId);
            Assert.areEqual(0, Limits.getQueries());
            Assert.areEqual(0, Limits.getDmlStatements());
            Test.stopTest();
        }
    }

    /**
     * 権限不足時の削除開始の拒否
     */
    @IsTest
    static void testStartRunForConditions() {
        System.runAs(testAdminUser) {
            UserPermissionAccess denied = (UserPermissionAccess) JSON.deserialize(
                '{"PermissionsModifyAllData":false}',
                UserPermissionAccess.class
            );
            Test.startTest();
            TestDataDeleteWrapper result = TestDataDeleteController.startRunForConditions(
                'DELETE_ALL',
                new List<UserPermissionAccess>{ denied },
                TestDataDeleteService.Environment.SANDBOX
            );
            Assert.areEqual(
                '「すべてのデータの編集」権限が必要です。システム管理者にお問い合わせください。',
                result.errorMessage
            );
            Assert.areEqual('', result.jobId);
            Assert.areEqual(0, Limits.getQueries());
            Assert.areEqual(0, Limits.getDmlStatements());
            Test.stopTest();
        }
    }

    /** 実組織の区分に依存せず受付拒否と許可を両方検証 */
    @IsTest
    static void testStartRun3() {
        System.runAs(testAdminUser) {
            Test.startTest();
            OrgEnvironment.sandboxOverride = false;
            TestDataDeleteWrapper blocked = TestDataDeleteController.startRun('DELETE_ALL');
            Assert.isTrue(blocked.errorMessage.contains('Sandbox'));
            Assert.isTrue(String.isBlank(blocked.jobId));
            Assert.areEqual(0, [
                SELECT COUNT()
                FROM AsyncApexJob
                WHERE ApexClass.Name = 'TestDataDeleteBatch' AND JobType = 'BatchApex'
            ]);
            OrgEnvironment.sandboxOverride = true;
            TestDataDeleteWrapper accepted = TestDataDeleteController.startRun('DELETE_ALL');
            Assert.isTrue(String.isNotBlank(accepted.jobId));
            System.abortJob(accepted.jobId);
            Test.stopTest();
        }
    }
}