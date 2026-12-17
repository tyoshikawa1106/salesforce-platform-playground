/**
 * 取引先一括削除画面
 */
@IsTest
private with sharing class AccountDeleteServiceTest {

    private static AccountDeleteService service = new AccountDeleteService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    private static final List<UserPermissionAccess> ADMIN_PERMISSIONS = (List<UserPermissionAccess>) JSON.deserialize(
        '[{"PermissionsModifyAllData":true}]', List<UserPermissionAccess>.class
    );

    /**
     * 実効権限が欠落している場合は受付不可
     */
    @IsTest
    static void testGetBlockMessage() {
        System.runAs(testAdminUser) {
            Test.startTest();
            String absent = service.getBlockMessage(null);
            String empty = service.getBlockMessage(new List<UserPermissionAccess>());
            Test.stopTest();
            Assert.isTrue(absent.contains(OrgEnvironment.isDevelopmentEnvironment() ? 'すべてのデータの編集' : 'でのみ実行'));
            Assert.areEqual(absent, empty);
        }
    }

    /**
     * 標準ジョブを画面応答へ反映
     */
    @IsTest
    static void testCreateView() {
        System.runAs(testAdminUser) {
            Test.startTest();
            String blockMessage = service.getBlockMessage(ADMIN_PERMISSIONS);
            AccountDeleteWrapper wrapper = service
                .createView(
                    blockMessage,
                    new List<AsyncApexJob>{
                        (AsyncApexJob) JSON.deserialize('{"Status":"Aborted"}', AsyncApexJob.class)
                    }
                );
            Test.stopTest();
            Assert.areEqual(OrgEnvironment.isDevelopmentEnvironment() ? 'Aborted' : null, wrapper.latestJob.Status);
        }
    }

    /**
     * 登録済みジョブがあれば開始を拒否
     */
    @IsTest
    static void testCreateStartView() {
        System.runAs(testAdminUser) {
            Test.startTest();
            AccountDeleteWrapper wrapper = service
                .createStartView(ADMIN_PERMISSIONS, new List<AsyncApexJob>{ new AsyncApexJob() });
            Test.stopTest();
            Assert.isTrue(wrapper.blockMessage.contains(OrgEnvironment.isDevelopmentEnvironment() ? '実行中' : 'でのみ実行'));
            Assert.areEqual('', wrapper.jobId);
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
            Assert.isTrue(service.getBlockMessageForConditions(true, false, true).contains('すべてのデータの編集'));
            Assert.isTrue(service.getBlockMessageForConditions(true, null, true).contains('すべてのデータの編集'));
            Assert.areEqual('Scratch Org・Developer Edition・Sandboxでのみ実行できます。', service.getBlockMessageForConditions(false, true, true));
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
            AccountDeleteWrapper wrapper = service.createAcceptedView(jobId);
            Test.stopTest();
            Assert.areEqual(String.valueOf(jobId), wrapper.jobId);
            Assert.areEqual('バッチを受け付けました。処理結果をメールで通知します。', wrapper.message);
        }
    }
}