/**
 * 言語・地域設定画面
 */
@IsTest
private with sharing class UserLocaleSettingsWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 初期状態の編集可否と更新対象
     */
    @IsTest
    static void testUserLocaleSettingsWrapper() {
        System.runAs(testAdminUser) {
            Test.startTest();
            UserLocaleSettingsWrapper wrapper = new UserLocaleSettingsWrapper();
            Test.stopTest();
            Assert.areEqual('', wrapper.language);
            Assert.areEqual('', wrapper.locale);
            Assert.areEqual('', wrapper.errorMessage);
            Assert.isFalse(wrapper.canEdit);
            Assert.isTrue(wrapper.languages.isEmpty());
            Assert.isTrue(wrapper.locales.isEmpty());
            Assert.isNull(wrapper.record.Id);
        }
    }
}