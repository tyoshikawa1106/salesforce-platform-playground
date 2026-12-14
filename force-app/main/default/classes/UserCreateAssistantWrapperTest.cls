/**
 * ユーザー作成アシスタント画面
 */
@IsTest
private with sharing class UserCreateAssistantWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * ユーザー未取得の表示項目は空で初期化
     */
    @IsTest
    static void testUserCreateAssistantWrapper() {
        System.runAs(testAdminUser) {
            Test.startTest();
            UserCreateAssistantWrapper form = new UserCreateAssistantWrapper();
            Test.stopTest();
            Assert.isFalse(form.deactivateSource);
            Assert.isTrue(form.copyPermissionSets);
            Assert.isTrue(form.copyPermissionSetGroups);
            Assert.isTrue(form.fields.isEmpty());
        }
    }
}