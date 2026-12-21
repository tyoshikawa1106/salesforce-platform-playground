/**
 * Sandboxマスキング画面
 */
@IsTest
private with sharing class SandboxMaskingWrapperTest {
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 置換方法と対象項目の初期値
     */
    @IsTest
    static void testSandboxMaskingWrapper() {
        System.runAs(testAdminUser) {
            Test.startTest();
            SandboxMaskingWrapper wrapper = new SandboxMaskingWrapper('メール', 'Email', new List<String>{ 'EMAIL' });
            Test.stopTest();
            Assert.isNull(wrapper.dataType);
            Assert.areEqual('メール', wrapper.label);
            Assert.areEqual('EMAIL', wrapper.methods[0]);
            Assert.areEqual('Email', wrapper.value);
        }
    }
}