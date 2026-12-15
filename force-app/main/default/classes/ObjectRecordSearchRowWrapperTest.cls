/**
 * 汎用レコード検索画面
 */
@IsTest
private with sharing class ObjectRecordSearchRowWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 表示項目の有無に応じたレコード行の初期化を確認
     */
    @IsTest
    static void testObjectRecordSearchRowWrapper() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // レコード行の表示値を公開
            Account populatedAccountRecord = new Account(Id = Id.valueOf(Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'), Name = 'Wrapper Row Account');
            populatedAccountRecord.Industry = 'Technology';
            ObjectRecordSearchRowWrapper populatedWrapper;

            populatedWrapper = new ObjectRecordSearchRowWrapper(
                populatedAccountRecord,
                'Name',
                new List<ObjectRecordSearchFieldWrapper>{
                    new ObjectRecordSearchFieldWrapper(
                        'Industry',
                        'Industry',
                        'text'
                    )
                }
            );

            Assert.areEqual(populatedAccountRecord.Id, populatedWrapper.id);
            Assert.areEqual('Wrapper Row Account', populatedWrapper.name);
            Assert.isTrue(populatedWrapper.recordUrl.contains('/lightning/r/Account/'));
            Assert.areEqual('Technology', populatedWrapper.fieldValues.get('Industry'));

            // null の表示項目一覧を空の表示値 Map へ変換
            Account emptyAccountRecord = new Account(Name = 'Wrapper Empty Field Account');
            ObjectRecordSearchRowWrapper emptyWrapper;

            emptyWrapper = new ObjectRecordSearchRowWrapper(
                emptyAccountRecord,
                'Name',
                null
            );

            Assert.isTrue(emptyWrapper.fieldValues.isEmpty());
            Test.stopTest();
        }
    }
}