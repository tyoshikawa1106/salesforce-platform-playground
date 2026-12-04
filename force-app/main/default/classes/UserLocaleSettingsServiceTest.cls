/**
 * 言語・地域の候補と保存条件の検証
 */
@IsTest
private class UserLocaleSettingsServiceTest {

    private static UserLocaleSettingsService service = new UserLocaleSettingsService();
    private static User testUser = new User(Id = UserInfo.getUserId());

    @IsTest
    static void testCreateSettings() {
        System.runAs(testUser) {
            Test.startTest();
            // 候補外の現在値の保持
            UserLocaleSettingsWrapper result = service.createSettings(new List<User>{ new User(LanguageLocaleKey = 'ja', LocaleSidKey = 'en_GB') });

            Assert.areEqual('ja', result.language, '言語を保持する');
            Assert.areEqual('en_GB', result.locale, '現在の組み合わせを保持する');
            Assert.isTrue(result.languages.containsKey('en_US'), '英語を選べる');
            Assert.isTrue(result.locales.containsKey('ja_JP'), '日本を選べる');
            Assert.isTrue(result.canEdit, '管理者の更新権限を評価する');

            // null の取得結果の失敗判定
            result = service.createSettings(null);

            Assert.isFalse(result.canEdit, '未取得のまま編集できない');
            Assert.areEqual('言語・地域の設定を取得できませんでした。', result.errorMessage, '取得失敗を伝える');

            // 空の取得結果の失敗判定
            result = service.createSettings(new List<User>());

            Assert.isFalse(result.canEdit, '対象なしでは編集できない');
            Assert.areEqual('言語・地域の設定を取得できませんでした。', result.errorMessage, '対象なしを通知する');
            Test.stopTest();
        }
    }

    /**
     * 有効な入力の更新対象と、言語・地域の未入力および候補外の値を確認
     */
    @IsTest
    static void testPrepareSave() {
        System.runAs(testUser) {
            Test.startTest();
            UserLocaleSettingsWrapper valid = service.prepareSave('ja', 'ja_JP');
            Assert.areEqual('', valid.errorMessage, '有効な入力を受理する');
            Assert.areEqual(testUser.Id, valid.record.Id, '本人に固定する');
            Assert.areEqual(new Set<String>{ 'Id', 'LanguageLocaleKey', 'LocaleSidKey' }, valid.record.getPopulatedFieldsAsMap().keySet(), '許可した項目だけを更新する');
            for (String language : new List<String>{null, 'invalid'}) {
                Assert.areEqual('利用可能な言語を選択してください。', service.prepareSave(language, 'ja_JP').errorMessage, '未入力・候補外の言語を拒否する');
            }
            for (String locale : new List<String>{'', 'invalid'}) {
                Assert.areEqual('利用可能な地域を選択してください。', service.prepareSave('ja', locale).errorMessage, '未入力・候補外の地域を拒否する');
            }
            Test.stopTest();
        }
    }

    /**
     * 更新権限不足時のレコード生成の抑止
     */
    @IsTest
    static void testBuildUpdate() {
        UserLocaleSettingsWrapper options = new UserLocaleSettingsWrapper();

        System.runAs(testUser) {
            Test.startTest();
            UserLocaleSettingsWrapper result = service.buildUpdate('ja', 'ja_JP', options);
            Test.stopTest();
            Assert.areEqual('言語・地域を変更する権限がありません。', result.errorMessage, '権限不足を通知する');
            Assert.isNull(result.record.Id, '更新対象を作らない');
        }

    }

}