/**
 * 汎用レコード検索画面
 */
@IsTest
private with sharing class ObjectRecordSearchFieldWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 明示されたソート可否を公開
     */
    @IsTest
    static void testObjectRecordSearchFieldWrapper1() {
        ObjectRecordSearchFieldWrapper wrapper;
        System.runAs(testAdminUser) {
            Test.startTest();
            wrapper = new ObjectRecordSearchFieldWrapper(Contact.Email.getDescribe(), 'email');
            Test.stopTest();
        }
        Assert.isTrue(wrapper.sortable);
    }

    /**
     * nullのソート可否は操作不可として公開
     */
    @IsTest
    static void testObjectRecordSearchFieldWrapper2() {
        ObjectRecordSearchFieldWrapper wrapper;
        System.runAs(testAdminUser) {
            Test.startTest();
            wrapper = new ObjectRecordSearchFieldWrapper(null, 'text');
            Test.stopTest();
        }
        Assert.isFalse(wrapper.sortable);
    }

    /**
     * コンストラクタで受け取った値を公開
     */
    @IsTest
    static void testObjectRecordSearchFieldWrapper3() {
        ObjectRecordSearchFieldWrapper wrapper;

        System.runAs(testAdminUser) {
            Test.startTest();

            wrapper = new ObjectRecordSearchFieldWrapper(
                'Industry',
                'Industry',
                'text'
            );

            Test.stopTest();
        }

        Assert.areEqual('Industry', wrapper.apiName);
        Assert.areEqual('Industry', wrapper.label);
        Assert.areEqual('text', wrapper.dataType);
    }

    /**
     * null の表示項目値を空文字列へ変換
     */
    @IsTest
    static void testObjectRecordSearchFieldWrapper4() {
        ObjectRecordSearchFieldWrapper wrapper;

        System.runAs(testAdminUser) {
            Test.startTest();

            wrapper = new ObjectRecordSearchFieldWrapper(null, null, null);

            Test.stopTest();
        }

        Assert.areEqual('', wrapper.apiName);
        Assert.areEqual('', wrapper.label);
        Assert.areEqual('', wrapper.dataType);
    }
}