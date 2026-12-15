/**
 * 取引先一括削除画面
 */
@IsTest
private with sharing class AccountDeleteServiceTest {

    private static AccountDeleteService service = new AccountDeleteService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 標準ジョブを画面応答へ反映
     */
    @IsTest
    static void testCreateView() {
        setupDeleteAccess();

        System.runAs(testAdminUser) {
            Test.startTest();
            AccountDeleteWrapper response = service
                .createView(
                    new List<AsyncApexJob>{
                        (AsyncApexJob) JSON.deserialize('{"Status":"Aborted"}', AsyncApexJob.class)
                    }
                );
            Test.stopTest();
            Assert.areEqual(OrgEnvironment.isDevelopmentEnvironment() ? 'Aborted' : null, response.latestJob.Status);
        }
    }

    /**
     * 登録済みジョブがあれば開始を拒否
     */
    @IsTest
    static void testCreateStartView() {
        setupDeleteAccess();

        System.runAs(testAdminUser) {
            Test.startTest();
            AccountDeleteWrapper response = service
                .createStartView(new List<AsyncApexJob>{ new AsyncApexJob() });
            Test.stopTest();
            Assert.isTrue(response.blockMessage.contains(OrgEnvironment.isDevelopmentEnvironment() ? '実行中' : 'でのみ実行'));
            Assert.areEqual('', response.jobId);
        }
    }

    /**
     * 実際の権限差異を作らず許可・環境拒否・権限拒否を検証
     */
    @IsTest
    static void testGetBlockMessageForConditions() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.areEqual('', service.getBlockMessageForConditions(true, true, true));
            Assert.areEqual('Scratch Org・Developer Edition・Sandboxでのみ実行できます。', service.getBlockMessageForConditions(false, true, true));
            Assert.areEqual('取引先一括削除の利用権限が必要です。システム管理者にお問い合わせください。', service.getBlockMessageForConditions(true, false, true));
            Assert.areEqual('取引先の参照・削除権限が必要です。システム管理者にお問い合わせください。', service.getBlockMessageForConditions(true, true, false));
            Test.stopTest();
        }
    }

    /**
     * 削除受付時のジョブ ID
     */
    @IsTest
    static void testCreateAcceptedView() {
        System.runAs(testAdminUser) {
            Id jobId = Id.valueOf(AsyncApexJob.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001');
            Test.startTest();
            AccountDeleteWrapper response = service.createAcceptedView(jobId);
            Test.stopTest();
            Assert.areEqual(String.valueOf(jobId), response.jobId);
            Assert.areEqual('バッチを受け付けました。処理結果をメールで通知します。', response.message);
        }
    }

    /**
     * 取引先削除のテスト用権限の割り当て
     */
    private static void setupDeleteAccess() {
        if (FeatureManagement.checkPermission('RunAccountDelete')) {
            return;
        }
        List<CustomPermission> permissions = [
            SELECT
                 Id
            FROM
                CustomPermission
            WHERE
                DeveloperName = 'RunAccountDelete'
        ];
        PermissionSet access = new PermissionSet();
        access.Name = 'AccountDeleteServiceAccess';
        access.Label = 'AccountDeleteService テスト';
        insert access;
        SetupEntityAccess entityAccess = new SetupEntityAccess();
        entityAccess.ParentId = access.Id;
        entityAccess.SetupEntityId = permissions[0].Id;
        insert entityAccess;
        PermissionSetAssignment assignment = new PermissionSetAssignment();
        assignment.AssigneeId = testAdminUser.Id;
        assignment.PermissionSetId = access.Id;
        insert assignment;
    }
}