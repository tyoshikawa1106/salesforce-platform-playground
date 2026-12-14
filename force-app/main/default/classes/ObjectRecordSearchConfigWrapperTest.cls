/**
 * 汎用レコード検索画面
 */
@IsTest
private with sharing class ObjectRecordSearchConfigWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 検索設定のメトリクス定義と操作可否を公開
     */
    @IsTest
    static void testWithDisplayFields() {
        ObjectMetricCatalog.MetricDefinition definition = ObjectMetricCatalog.getDefinition(
            'accounts'
        );
        Schema.DescribeSObjectResult objectDescribe = Account.SObjectType.getDescribe(
            SObjectDescribeOptions.DEFERRED
        );
        Schema.DescribeFieldResult nameFieldDescribe = Account.Name.getDescribe();
        List<ObjectRecordSearchFieldWrapper> displayFields = new List<ObjectRecordSearchFieldWrapper>{
            new ObjectRecordSearchFieldWrapper('Industry', 'Industry', 'text')
        };
        ObjectRecordSearchConfigWrapper wrapper;

        System.runAs(testAdminUser) {
            Test.startTest();

            wrapper = new ObjectRecordSearchConfigWrapper(
                definition,
                nameFieldDescribe,
                objectDescribe
            )
                .withDisplayFields(displayFields);

            Test.stopTest();
        }

        Assert.areEqual('accounts', wrapper.metricKey);
        Assert.areEqual('Account', wrapper.objectApiName);
        Assert.areEqual(nameFieldDescribe.getName(), wrapper.nameFieldApiName);
        Assert.areEqual(objectDescribe.isCreateable(), wrapper.createable);
        Assert.areEqual('Industry', wrapper.displayFields[0].apiName);
    }
}