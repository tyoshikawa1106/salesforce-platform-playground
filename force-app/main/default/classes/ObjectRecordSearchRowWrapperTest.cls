/**
 * 汎用レコード検索画面
 */
@IsTest
private with sharing class ObjectRecordSearchRowWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * レコード行の表示値を公開
     */
    @IsTest
    static void testObjectRecordSearchRowWrapper1() {
        Account accountRecord = new Account(Id = Id.valueOf(Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'), Name = 'Wrapper Row Account');
        accountRecord.Industry = 'Technology';
        ObjectRecordSearchRowWrapper wrapper;

        System.runAs(testAdminUser) {
            Test.startTest();

            wrapper = new ObjectRecordSearchRowWrapper(
                accountRecord,
                'Name',
                new List<ObjectRecordSearchFieldWrapper>{
                    new ObjectRecordSearchFieldWrapper(
                        'Industry',
                        'Industry',
                        'text'
                    )
                }
            );

            Test.stopTest();
        }

        Assert.areEqual(accountRecord.Id, wrapper.id);
        Assert.areEqual('Wrapper Row Account', wrapper.name);
        Assert.isTrue(wrapper.recordUrl.contains('/lightning/r/Account/'));
        Assert.areEqual('Technology', wrapper.fieldValues.get('Industry'));
    }

    /**
     * null の表示項目一覧を空の表示値 Map へ変換
     */
    @IsTest
    static void testObjectRecordSearchRowWrapper2() {
        Account accountRecord = new Account(Name = 'Wrapper Empty Field Account');
        ObjectRecordSearchRowWrapper wrapper;

        System.runAs(testAdminUser) {
            Test.startTest();

            wrapper = new ObjectRecordSearchRowWrapper(
                accountRecord,
                'Name',
                null
            );

            Test.stopTest();
        }

        Assert.isTrue(wrapper.fieldValues.isEmpty());
    }
}