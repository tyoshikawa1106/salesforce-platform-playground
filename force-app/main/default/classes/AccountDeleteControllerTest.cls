/**
 * 取引先一括削除画面
 */
@IsTest
private with sharing class AccountDeleteControllerTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 開発環境では削除ジョブを受け付け、対象外の環境ではジョブIDを返さない
     */
    @IsTest
    static void testStartRun1() {
        setupDeleteAccess();

        System.runAs(testAdminUser) {
            Test.startTest();
            if (!OrgEnvironment.isDevelopmentEnvironment()) {
                AccountDeleteWrapper blocked = AccountDeleteController.startRun();
                Assert.areEqual(AccountDeleteController.getView(null).blockMessage, blocked.blockMessage);
                Assert.areEqual('', blocked.jobId);
                Test.stopTest();
                return;
            }
            AccountDeleteWrapper response = AccountDeleteController.startRun();
            Assert.isNotNull(response.jobId);
            System.abortJob(response.jobId);
            Test.stopTest();
        }
    }

    /**
     * 初期表示の制限メッセージと受付後に追跡するジョブIDを確認
     */
    @IsTest
    static void testGetView() {
        setupDeleteAccess();

        System.runAs(testAdminUser) {
            Test.startTest();
            AccountDeleteWrapper initial = AccountDeleteController.getView(null);
            if (!OrgEnvironment.isDevelopmentEnvironment()) {
                Assert.isTrue(initial.blockMessage.contains('でのみ実行'));
                Test.stopTest();
                return;
            }
            Assert.areEqual('', initial.blockMessage);
            AccountDeleteWrapper response = AccountDeleteController.startRun();
            Assert.areEqual(
                response.jobId,
                String.valueOf(AccountDeleteController.getView(Id.valueOf(response.jobId)).latestJob.Id)
            );
            System.abortJob(response.jobId);
            Test.stopTest();
        }
    }

    /**
     * 実行中ジョブとの重複を拒否
     */
    @IsTest
    static void testStartRun2() {
        setupDeleteAccess();

        System.runAs(testAdminUser) {
            insert new Account(Name = '削除受付対象');
            Test.startTest();
            if (!OrgEnvironment.isDevelopmentEnvironment()) {
                Assert.isTrue(AccountDeleteController.startRun().blockMessage.contains('でのみ実行'));
                Test.stopTest();
                return;
            }
            AccountDeleteWrapper first = AccountDeleteController.startRun();
            AccountDeleteWrapper second = AccountDeleteController.startRun();
            Assert.isTrue(second.blockMessage.contains('実行中'));
            Assert.areEqual('', second.jobId);
            System.abortJob(first.jobId);
            Test.stopTest();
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
        access.Name = 'AccountDeleteControllerAccess';
        access.Label = 'AccountDeleteController テスト';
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