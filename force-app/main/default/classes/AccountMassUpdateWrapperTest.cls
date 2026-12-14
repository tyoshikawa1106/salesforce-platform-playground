/**
 * 取引先一括更新画面
 */
@IsTest
private with sharing class AccountMassUpdateWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 空の応答を初期化
     */
    @IsTest
    static void testAccountMassUpdateWrapper() {
        System.runAs(testAdminUser) {
            Test.startTest();
            AccountMassUpdateWrapper wrapper = new AccountMassUpdateWrapper();
            Test.stopTest();
            Assert.areEqual('', wrapper.errorMessage);
            Assert.isTrue(wrapper.records.isEmpty());
            Assert.isTrue(wrapper.errors.isEmpty());
            Assert.isTrue(wrapper.successIds.isEmpty());
            Assert.isFalse(wrapper.hasNext);
            Assert.isNull(wrapper.startDate);
            Assert.isNull(wrapper.endDate);
            Assert.isNull(wrapper.startAt);
            Assert.isNull(wrapper.endBefore);
            Assert.isNull(wrapper.afterCreated);
            Assert.isNull(wrapper.afterId);
        }
    }
}