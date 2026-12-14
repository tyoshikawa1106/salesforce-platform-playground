/**
 * 言語・地域設定画面
 */
@IsTest
private class UserLocaleSettingsControllerTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 本人の設定と選択肢を取得
     */
    @IsTest
    static void testGetSettings() {
        System.runAs(testAdminUser) {
            Test.startTest();
            UserLocaleSettingsWrapper result = UserLocaleSettingsController.getSettings();
            Test.stopTest();
            Assert.areEqual('', result.errorMessage);
            Assert.areEqual(UserInfo.getLanguage(), result.language);
            Assert.areEqual(UserInfo.getLocale(), result.locale);
            Assert.isTrue(result.languages.containsKey('ja'));
        }
    }

    /**
     * 本人の言語と地域だけを保存
     */
    @IsTest
    static void testSaveSettings1() {
        System.runAs(testAdminUser) {
            List<User> beforeRecords = [
                SELECT
                     TimeZoneSidKey
                    ,EmailEncodingKey
                FROM
                    User
                WHERE
                    Id =: testAdminUser.Id
            ];
            Test.startTest();
            UserLocaleSettingsWrapper result = UserLocaleSettingsController.saveSettings('en_US', 'en_GB');
            Test.stopTest();
            List<User> records = [
                SELECT
                     LanguageLocaleKey
                    ,LocaleSidKey
                    ,TimeZoneSidKey
                    ,EmailEncodingKey
                FROM
                    User
                WHERE
                    Id =: testAdminUser.Id
            ];
            Assert.areEqual('', result.errorMessage);
            Assert.areEqual('en_US', records[0].LanguageLocaleKey);
            Assert.areEqual('en_GB', records[0].LocaleSidKey);
            Assert.areEqual(beforeRecords[0].TimeZoneSidKey, records[0].TimeZoneSidKey);
            Assert.areEqual(beforeRecords[0].EmailEncodingKey, records[0].EmailEncodingKey);
        }
    }

    /**
     * 更新対象を保存できなかった場合は、成功扱いにせず入力値を保持
     */
    @IsTest
    static void testUpdateSettings() {
        System.runAs(testAdminUser) {
            UserLocaleSettingsWrapper prepared = new UserLocaleSettingsWrapper();
            prepared.language = 'ja';
            prepared.locale = 'ja_JP';
            Database.SaveResult rejected = Database.update(prepared.record, false, AccessLevel.USER_MODE);
            Test.startTest();
            UserLocaleSettingsWrapper result = UserLocaleSettingsController.updateSettings(prepared);
            Test.stopTest();
            Assert.isTrue(result.errorMessage.contains(rejected.getErrors()[0].getMessage()));
            Assert.areEqual('ja_JP', result.locale);
        }
    }

    /**
     * 無効な入力の DML 抑止
     */
    @IsTest
    static void testSaveSettings2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            UserLocaleSettingsWrapper result = UserLocaleSettingsController.saveSettings('invalid', 'ja_JP');
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();
            Assert.areEqual('利用可能な言語を選択してください。', result.errorMessage);
            Assert.areEqual(0, statements);
        }
    }
}