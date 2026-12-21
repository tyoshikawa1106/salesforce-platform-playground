/**
 * 言語・地域設定画面
 */
@IsTest
private with sharing class UserLocaleSettingsServiceTest {
    private static UserLocaleSettingsService service = new UserLocaleSettingsService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 現在の言語とロケールを保持し、選択肢と更新可否を返す
     */
    @IsTest
    static void testCreateSettings() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 候補外の現在値の保持
            UserLocaleSettingsWrapper result = service.createSettings(new List<User>{
                new User(LanguageLocaleKey = 'ja', LocaleSidKey = 'en_GB')
            });

            Assert.areEqual('ja', result.language);
            Assert.areEqual('en_GB', result.locale);
            Assert.isTrue(result.languages.containsKey('en_US'));
            Assert.isTrue(result.locales.containsKey('ja_JP'));
            Assert.isTrue(result.canEdit);

            // null の取得結果の失敗判定
            result = service.createSettings(null);

            Assert.isFalse(result.canEdit);
            Assert.areEqual('言語・地域の設定を取得できませんでした。もう一度お試しください。', result.errorMessage);

            // 空の取得結果の失敗判定
            result = service.createSettings(new List<User>());

            Assert.isFalse(result.canEdit);
            Assert.areEqual('言語・地域の設定を取得できませんでした。もう一度お試しください。', result.errorMessage);
            Test.stopTest();
        }
    }

    /**
     * 有効な入力の更新対象と、言語・地域の未入力および候補外の値を確認
     */
    @IsTest
    static void testPrepareSave() {
        System.runAs(testAdminUser) {
            Test.startTest();
            UserLocaleSettingsWrapper valid = service.prepareSave('ja', 'ja_JP');
            Assert.areEqual('', valid.errorMessage);
            Assert.areEqual(testAdminUser.Id, valid.record.Id);
            Assert.areEqual(
                new Set<String>{ 'Id', 'LanguageLocaleKey', 'LocaleSidKey' },
                valid.record.getPopulatedFieldsAsMap().keySet()
            );
            for (String language : new List<String>{ null, 'invalid' }) {
                Assert.areEqual(
                    '利用可能な言語を選択してください。',
                    service.prepareSave(language, 'ja_JP').errorMessage
                );
            }
            for (String locale : new List<String>{ '', 'invalid' }) {
                Assert.areEqual('利用可能な地域を選択してください。', service.prepareSave('ja', locale).errorMessage);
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
        System.runAs(testAdminUser) {
            Test.startTest();
            UserLocaleSettingsWrapper result = service.buildUpdate('ja', 'ja_JP', options);
            Test.stopTest();
            Assert.areEqual(
                '言語・地域を変更する権限が必要です。システム管理者にお問い合わせください。',
                result.errorMessage
            );
            Assert.isNull(result.record.Id);
        }
    }

    /**
     * 重複した拒否理由をまとめ、参照可能な項目だけをラベルで表示
     */
    @IsTest
    static void testDescribeLocaleSave1() {
        System.runAs(testAdminUser) {
            Database.SaveResult result = (Database.SaveResult) JSON.deserialize(
                '{"success":false,"errors":[' +
                    '{"statusCode":"REQUIRED_FIELD_MISSING","message":"入力必須","fields":["LocaleSidKey","UnknownField"]},' +
                    '{"statusCode":"REQUIRED_FIELD_MISSING","message":"入力必須","fields":["LocaleSidKey"]},' +
                    '{"statusCode":"STRING_TOO_LONG","message":"長さ超過","fields":[]}]}',
                Database.SaveResult.class
            );
            Test.startTest();
            String reasons = UserLocaleSettingsService.describeLocaleSave(result.getErrors());
            Test.stopTest();
            String label = User.LocaleSidKey.getDescribe().getLabel();
            Assert.areEqual(
                '「' + label + '」：入力必須（REQUIRED_FIELD_MISSING）\n長さ超過（STRING_TOO_LONG）',
                reasons
            );
        }
    }

    /**
     * IDのない更新で発生した例外から本文とエラーコードを引き継ぐ
     */
    @IsTest
    static void testDescribeLocaleSave2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                update as user new User();
                Assert.fail();
            } catch (DmlException e) {
                String reason = UserLocaleSettingsService.describeLocaleSave(e);
                Assert.isTrue(reason.contains(e.getDmlMessage(0)));
                Assert.isTrue(reason.contains('（' + e.getDmlType(0) + '）'));
            }
            Test.stopTest();
        }
    }
}