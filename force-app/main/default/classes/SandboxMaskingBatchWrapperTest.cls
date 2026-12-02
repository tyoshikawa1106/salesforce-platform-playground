/**
 * マスキングバッチの集計結果テスト
 */
@IsTest
private class SandboxMaskingBatchWrapperTest {
    /**
     * マスキング結果の初期状態
     */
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