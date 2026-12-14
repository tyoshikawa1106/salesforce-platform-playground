/**
 * 汎用レコード検索画面
 */
@IsTest
private with sharing class ObjectRecordSearchRequestWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 検索リクエストの未指定項目を既定値で初期化
     */
    @IsTest
    static void testObjectRecordSearchRequestWrapper() {
        ObjectRecordSearchRequestWrapper wrapper;

        System.runAs(testAdminUser) {
            Test.startTest();

            wrapper = new ObjectRecordSearchRequestWrapper();

            Test.stopTest();
        }

        Assert.areEqual('', wrapper.metricKey);
        Assert.areEqual('', wrapper.searchTerm);
        Assert.areEqual(0, wrapper.startIndex);
        Assert.isNull(wrapper.paginationCursor);
        Assert.areEqual('', wrapper.sortBy);
        Assert.areEqual('asc', wrapper.sortDirection);
        Assert.areEqual(1, wrapper.pageNumber);
    }
}