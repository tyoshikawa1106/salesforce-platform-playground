/**
 * Apex バッチ エクスプローラー画面
 */
@IsTest
private class ApexBatchExplorerWrapperTest {
    private static User testUser = new User(Id = UserInfo.getUserId());

    @IsTest static void testApexBatchExplorerWrapper() {

        System.runAs(testUser) {
            Test.startTest();
            ApexBatchExplorerWrapper wrapper = new ApexBatchExplorerWrapper();
            Assert.isTrue(wrapper.rows.isEmpty());
            Assert.areEqual('',wrapper.nextCursor);
            Assert.isNull(wrapper.cutoff);
            Test.stopTest();
        }

    }
}