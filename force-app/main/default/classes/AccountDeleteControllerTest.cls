/**
 * 取引先一括削除画面
 */
@IsTest
private with sharing class AccountDeleteControllerTest {
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * Sandbox区分では削除ジョブを受け付け、対象外の環境ではジョブIDを返さない
     */
    @IsTest
    static void testStartRun1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            if (!OrgEnvironment.isSandbox()) {
                AccountDeleteWrapper blocked = AccountDeleteController.startRun();
                Assert.areEqual(AccountDeleteController.getView(null).blockMessage, blocked.blockMessage);
                Assert.areEqual('', blocked.jobId);
                Test.stopTest();
                return;
            }
            AccountDeleteWrapper wrapper = AccountDeleteController.startRun();
            Assert.isNotNull(wrapper.jobId);
            System.abortJob(wrapper.jobId);
            Test.stopTest();
        }
    }

    /**
     * 初期表示の制限メッセージと受付後に追跡するジョブIDを確認
     */
    @IsTest
    static void testGetView() {
        System.runAs(testAdminUser) {
            Test.startTest();
            AccountDeleteWrapper initial = AccountDeleteController.getView(null);
            if (!OrgEnvironment.isSandbox()) {
                Assert.isTrue(initial.blockMessage.contains('でのみ実行'));
                Test.stopTest();
                return;
            }
            Assert.areEqual('', initial.blockMessage);
            AccountDeleteWrapper wrapper = AccountDeleteController.startRun();
            Assert.areEqual(
                wrapper.jobId,
                String.valueOf(AccountDeleteController.getView(Id.valueOf(wrapper.jobId)).latestJob.Id)
            );
            System.abortJob(wrapper.jobId);
            Test.stopTest();
        }
    }

    /**
     * 実行中ジョブとの重複を拒否
     */
    @IsTest
    static void testStartRun2() {
        System.runAs(testAdminUser) {
            insert new Account(Name = '削除受付対象');
            Test.startTest();
            if (!OrgEnvironment.isSandbox()) {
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

    /** 実組織の区分に依存せず受付拒否と許可を両方検証 */
    @IsTest
    static void testStartRun3() {
        System.runAs(testAdminUser) {
            Test.startTest();
            OrgEnvironment.sandboxOverride = false;
            AccountDeleteWrapper blocked = AccountDeleteController.startRun();
            Assert.isTrue(blocked.blockMessage.contains('Sandbox'));
            Assert.isTrue(String.isBlank(blocked.jobId));
            Assert.areEqual(0, [
                SELECT COUNT()
                FROM AsyncApexJob
                WHERE ApexClass.Name = 'AccountDeleteBatch' AND JobType = 'BatchApex'
            ]);
            OrgEnvironment.sandboxOverride = true;
            AccountDeleteWrapper accepted = AccountDeleteController.startRun();
            Assert.isTrue(String.isNotBlank(accepted.jobId));
            System.abortJob(accepted.jobId);
            Test.stopTest();
        }
    }
}