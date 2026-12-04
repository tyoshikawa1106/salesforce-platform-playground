/**
 * 未確認の削除要求がバッチを開始しないことを検証
 */
@IsTest
private with sharing class TestDataDeleteControllerTest {

    private static TestDataDeleteService service = new TestDataDeleteService();

    private static User testUser = new User(Id = UserInfo.getUserId());

    private static List<Organization> organizations = [
        SELECT
             IsSandbox
            ,OrganizationType
            ,TrialExpirationDate
        FROM
            Organization
        LIMIT 1
    ];
    private static String environmentError = service.getEnvironment(organizations) == TestDataDeleteService.Environment.DEVELOPMENT ? '' : '開発組織でのみ実行できます。';

    /**
     * 確認済み要求だけを受け付け同じジョブを追跡
     */
    @IsTest
    static void testStartRun1() {
        System.runAs(testUser) {
            Test.startTest();
            TestDataDeleteWrapper accepted = TestDataDeleteController.startRun('DELETE_ALL');
            Assert.areEqual(environmentError, accepted.errorMessage, '実環境の受付条件を適用');
            if (String.isEmpty(environmentError)) {
                Assert.isTrue(String.isNotBlank(accepted.jobId), '受付したジョブIDを返す');
                TestDataDeleteWrapper duplicate = TestDataDeleteController.startRun('DELETE_ALL');
                Assert.areEqual('', duplicate.jobId, '実行中の再受付を拒否');
                System.abortJob(accepted.jobId);
            } else {
                Assert.areEqual('', accepted.jobId, '許可外の環境ではジョブを作成しない');
                Integer batchJobCount = [
                    SELECT
                         COUNT()
                    FROM
                        AsyncApexJob
                    WHERE
                        ApexClass.Name = 'TestDataDeleteBatch'
                ];
                Assert.areEqual(0, batchJobCount, '開始拒否時に非同期処理を登録しない');
            }
            Test.stopTest();
        }
    }

    /**
     * 確認済み要求だけを受け付け同じジョブを追跡
     */
    @IsTest
    static void testGetView1() {
        System.runAs(testUser) {
            if (String.isNotEmpty(environmentError)) {
                Assert.areEqual(environmentError, TestDataDeleteController.getView(null).errorMessage, '許可外の環境で開始不可');
                return;
            }
            TestDataDeleteWrapper accepted = TestDataDeleteController.startRun('DELETE_ALL');
            Test.startTest();
            TestDataDeleteWrapper view = TestDataDeleteController.getView(accepted.jobId);
            Assert.areEqual('RUNNING', view.executionState, '実行中を検知');
            Assert.areEqual(accepted.jobId, String.valueOf(view.jobs[0].Id), '同じジョブを追跡');
            System.abortJob(accepted.jobId);
            Test.stopTest();
        }
    }

    /**
     * 実効権限を適用して残件数を取得
     */
    @IsTest
    static void testGetRemaining1() {

        System.runAs(testUser) {
            insert new Account(Name = '任意の名称');
            Test.startTest();
            TestDataDeleteWrapper response = TestDataDeleteController.getRemaining('Account');
            Test.stopTest();
            Assert.areEqual(environmentError, response.errorMessage, '実環境に応じて件数取得を許可または拒否');
            Assert.areEqual(String.isEmpty(environmentError) ? 1 : 0, response.remaining, '許可された環境でだけ全件数を取得');
        }
    }

    /**
     * 未確認の削除開始を拒否
     */
    @IsTest
    static void testStartRun2() {

        System.runAs(testUser) {
            Test.startTest();
            TestDataDeleteWrapper response = TestDataDeleteController.startRun('');
            Test.stopTest();
            Assert.areEqual('', response.jobId, '確認なしに起動しない');
            Assert.isTrue(String.isEmpty(environmentError) ? response.errorMessage.contains('確認') : response.errorMessage == environmentError, '未確認または環境拒否の理由を区別');
        }
    }

    /**
     * 対象外オブジェクトを拒否
     */
    @IsTest
    static void testGetRemaining2() {

        System.runAs(testUser) {
            Test.startTest();
            TestDataDeleteWrapper response = TestDataDeleteController.getRemaining('User');
            Test.stopTest();
            Assert.isTrue(String.isEmpty(environmentError) ? response.errorMessage.contains('対象では') : response.errorMessage == environmentError, '対象外または環境拒否の理由を区別');
        }
    }

    /**
     * 現在の実行条件を取得
     */
    @IsTest
    static void testGetView2() {

        System.runAs(testUser) {
            Test.startTest();
            TestDataDeleteWrapper response = TestDataDeleteController.getView(null);
            Test.stopTest();
            Assert.areEqual(environmentError, response.errorMessage, '初期画面にも実環境の判定を適用');
            Assert.isTrue(response.jobs.isEmpty(), '未指定のジョブを推測しない');
        }
    }

    /**
     * 有効な価格表エントリを除外せず集計
     */
    @IsTest
    static void testGetRemaining3() {

        System.runAs(testUser) {
            Product2 product = new Product2(Name = '通常の価格', IsActive = true);
            insert product;
            update new Pricebook2(Id = Test.getStandardPricebookId(), IsActive = true);
            insert new PricebookEntry(Pricebook2Id = Test.getStandardPricebookId(), Product2Id = product.Id, UnitPrice = 1200, IsActive = true);
            Test.startTest();
            TestDataDeleteWrapper response = TestDataDeleteController.getRemaining('PricebookEntry');
            Test.stopTest();
            Assert.areEqual(environmentError, response.errorMessage, '価格件数にも実環境の判定を適用');
            Assert.areEqual(String.isEmpty(environmentError) ? 1 : 0, response.remaining, '許可時だけ通常の価格表エントリを集計');
        }

    }

    /**
     * 権限不足時の実行状況取得の拒否
     */
    @IsTest
    static void testGetViewForConditions() {
        System.runAs(testUser) {
            UserPermissionAccess denied = (UserPermissionAccess) JSON.deserialize('{"PermissionsModifyAllData":false}', UserPermissionAccess.class);
            Test.startTest();
            TestDataDeleteWrapper result = TestDataDeleteController.getViewForConditions(null, new List<UserPermissionAccess>{ denied }, TestDataDeleteService.Environment.DEVELOPMENT);
            Assert.areEqual('「すべてのデータの編集」権限が必要です。', result.errorMessage, '実効権限がなければ拒否');
            Assert.areEqual('', result.jobId, '拒否時にジョブを受け付けない');
            Assert.areEqual(0, Limits.getQueries(), '拒否後にデータやジョブを照会しない');
            Assert.areEqual(0, Limits.getDmlStatements(), '拒否後にデータ変更やジョブ登録をしない');
            Test.stopTest();
        }
    }

    /**
     * 権限不足時の残件数取得の拒否
     */
    @IsTest
    static void testGetRemainingForConditions() {
        System.runAs(testUser) {
            UserPermissionAccess denied = (UserPermissionAccess) JSON.deserialize('{"PermissionsModifyAllData":false}', UserPermissionAccess.class);
            Test.startTest();
            TestDataDeleteWrapper result = TestDataDeleteController.getRemainingForConditions('Account', new List<UserPermissionAccess>{ denied }, TestDataDeleteService.Environment.DEVELOPMENT);
            Assert.areEqual('「すべてのデータの編集」権限が必要です。', result.errorMessage, '実効権限がなければ拒否');
            Assert.areEqual('', result.jobId, '拒否時にジョブを受け付けない');
            Assert.areEqual(0, Limits.getQueries(), '拒否後にデータやジョブを照会しない');
            Assert.areEqual(0, Limits.getDmlStatements(), '拒否後にデータ変更やジョブ登録をしない');
            Test.stopTest();
        }
    }

    /**
     * 権限不足時の削除開始の拒否
     */
    @IsTest
    static void testStartRunForConditions() {
        System.runAs(testUser) {
            UserPermissionAccess denied = (UserPermissionAccess) JSON.deserialize('{"PermissionsModifyAllData":false}', UserPermissionAccess.class);
            Test.startTest();
            TestDataDeleteWrapper result = TestDataDeleteController.startRunForConditions('DELETE_ALL', new List<UserPermissionAccess>{ denied }, TestDataDeleteService.Environment.DEVELOPMENT);
            Assert.areEqual('「すべてのデータの編集」権限が必要です。', result.errorMessage, '実効権限がなければ拒否');
            Assert.areEqual('', result.jobId, '拒否時にジョブを受け付けない');
            Assert.areEqual(0, Limits.getQueries(), '拒否後にデータやジョブを照会しない');
            Assert.areEqual(0, Limits.getDmlStatements(), '拒否後にデータ変更やジョブ登録をしない');
            Test.stopTest();
        }
    }

}