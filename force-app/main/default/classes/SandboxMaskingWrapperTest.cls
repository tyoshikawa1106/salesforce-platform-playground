/** マスキング対象と項目別の置換方法テスト */
@IsTest
private class SandboxMaskingWrapperTest {
    @IsTest
    static void verifiesWrapperBehavior() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingWrapper wrapper = new SandboxMaskingWrapper('メール', 'Email', new List<String>{'EMAIL'});
            Assert.areEqual('EMAIL', wrapper.methods[0]);
            Assert.areEqual('Email', wrapper.value);
        }
    }
}