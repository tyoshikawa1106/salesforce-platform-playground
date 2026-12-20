/**
 * 言語・地域設定画面
 */
@IsTest
private with sharing class UserLocaleSettingsControllerTest {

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
     * 言語設定の保存と不正な値の拒否を確認
     */
    @IsTest
    static void testSaveSettings() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 本人の言語と地域だけを保存
            List<User> beforeRecords = [
                SELECT
                     TimeZoneSidKey
                    ,EmailEncodingKey
                FROM
                    User
                WHERE
                    Id =: testAdminUser.Id
            ];
            UserLocaleSettingsWrapper validResult = UserLocaleSettingsController.saveSettings('en_US', 'en_GB');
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
            Assert.areEqual('', validResult.errorMessage);
            Assert.areEqual('en_US', records[0].LanguageLocaleKey);
            Assert.areEqual('en_GB', records[0].LocaleSidKey);
            Assert.areEqual(beforeRecords[0].TimeZoneSidKey, records[0].TimeZoneSidKey);
            Assert.areEqual(beforeRecords[0].EmailEncodingKey, records[0].EmailEncodingKey);

            // 無効な入力の DML 抑止
            Integer statementsBeforeInvalidInput = Limits.getDmlStatements();
            UserLocaleSettingsWrapper invalidResult = UserLocaleSettingsController.saveSettings('invalid', 'ja_JP');
            Assert.areEqual('利用可能な言語を選択してください。', invalidResult.errorMessage);
            Assert.areEqual(statementsBeforeInvalidInput, Limits.getDmlStatements());
            Test.stopTest();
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
}