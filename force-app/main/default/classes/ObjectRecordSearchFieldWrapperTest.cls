/**
 * 汎用レコード検索画面
 */
@IsTest
private with sharing class ObjectRecordSearchFieldWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 表示項目の設定とソート可否の初期値を確認
     */
    @IsTest
    static void testObjectRecordSearchFieldWrapper() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 明示されたソート可否を公開
            ObjectRecordSearchFieldWrapper sortableWrapper;
            sortableWrapper = new ObjectRecordSearchFieldWrapper(Contact.Email.getDescribe(), 'email');
            Assert.isTrue(sortableWrapper.sortable);

            // nullのソート可否は操作不可として公開
            ObjectRecordSearchFieldWrapper unspecifiedWrapper;
            unspecifiedWrapper = new ObjectRecordSearchFieldWrapper(null, 'text');
            Assert.isFalse(unspecifiedWrapper.sortable);

            // コンストラクタで受け取った値を公開
            ObjectRecordSearchFieldWrapper configuredWrapper;

            configuredWrapper = new ObjectRecordSearchFieldWrapper(
                'Industry',
                'Industry',
                'text'
            );

            Assert.areEqual('Industry', configuredWrapper.apiName);
            Assert.areEqual('Industry', configuredWrapper.label);
            Assert.areEqual('text', configuredWrapper.dataType);

            // null の表示項目値を空文字列へ変換
            ObjectRecordSearchFieldWrapper emptyWrapper;

            emptyWrapper = new ObjectRecordSearchFieldWrapper(null, null, null);

            Assert.areEqual('', emptyWrapper.apiName);
            Assert.areEqual('', emptyWrapper.label);
            Assert.areEqual('', emptyWrapper.dataType);
            Test.stopTest();
        }
    }
}