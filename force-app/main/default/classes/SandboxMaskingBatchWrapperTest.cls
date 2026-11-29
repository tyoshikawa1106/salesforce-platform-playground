/** Sandboxマスキングの BatchWrapper の動作を確認 */
@IsTest
private class SandboxMaskingBatchWrapperTest {
    @IsTest
    static void verifiesBatchWrapperBehavior() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingBatchWrapper wrapper = new SandboxMaskingBatchWrapper();
            wrapper.countError('REQUIRED_FIELD_MISSING');
            wrapper.countError('REQUIRED_FIELD_MISSING');
            Assert.areEqual(2, wrapper.errorCounts.get('REQUIRED_FIELD_MISSING'));
        }
    }
}
