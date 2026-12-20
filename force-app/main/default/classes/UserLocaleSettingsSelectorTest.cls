/**
 * 言語・地域設定画面
 */
@IsTest
private with sharing class UserLocaleSettingsSelectorTest {

    private static UserLocaleSettingsSelector selector = new UserLocaleSettingsSelector();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * ログインユーザーに限定した検索
     */
    @IsTest
    static void testGetCurrentUser() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<User> records = selector.getCurrentUser();
            Test.stopTest();
            Assert.areEqual(1, records.size());
            Assert.areEqual(testAdminUser.Id, records[0].Id);
            Assert.areEqual(UserInfo.getLanguage(), records[0].LanguageLocaleKey);
            Assert.areEqual(UserInfo.getLocale(), records[0].LocaleSidKey);
        }
    }
}