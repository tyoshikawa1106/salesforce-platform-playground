/**
 * Sandboxマスキングバッチ
 */
@IsTest
private class SandboxMaskingBatchWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * マスキング結果の初期状態
     */
    @IsTest
    static void testCountError() {
        System.runAs(testAdminUser) {
            SandboxMaskingBatchWrapper wrapper = new SandboxMaskingBatchWrapper();
            Test.startTest();
            wrapper.countError('REQUIRED_FIELD_MISSING');
            wrapper.countError('REQUIRED_FIELD_MISSING');
            Test.stopTest();
            Assert.areEqual(2, wrapper.errorCounts.get('REQUIRED_FIELD_MISSING'));
        }
    }
}