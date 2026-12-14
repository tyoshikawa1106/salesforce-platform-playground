/**
 * 汎用レコード検索画面
 */
@IsTest
private with sharing class ObjectRecordSearchFieldCatalogTest {
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * Describeのソート可否を表示項目へ反映
     */
    @IsTest
    static void testGetDisplayFields1() {
        List<ObjectRecordSearchFieldWrapper> fields;
        System.runAs(testAdminUser) {
            Test.startTest();
            fields = ObjectRecordSearchFieldCatalog.getDisplayFields('Contact', Contact.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED));
            Test.stopTest();
        }
        Map<String, Boolean> sortableByField = new Map<String, Boolean>();
        for (ObjectRecordSearchFieldWrapper field : fields) {
            sortableByField.put(field.apiName, field.sortable);
        }
        Assert.areEqual(true, sortableByField.get('Email'));
        Assert.areEqual(false, sortableByField.get('Description'));
    }

    /**
     * 取引先責任者の固定列の表示順とメール・電話の型を確認
     */
    @IsTest
    static void testGetDisplayFields2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 固定項目の順序と表示型を維持
            List<ObjectRecordSearchFieldWrapper> fields = ObjectRecordSearchFieldCatalog.getDisplayFields('Contact', Contact.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED));

            Assert.areEqual(9, fields.size());
            Assert.areEqual('Title', fields[0].apiName);
            Assert.areEqual('Description', fields[8].apiName);
            Assert.areEqual('email', fields[2].dataType);
            Assert.areEqual('phone', fields[3].dataType);
            Assert.areEqual('text', fields[8].dataType);

            // 未定義オブジェクトの固定表示列
            fields = ObjectRecordSearchFieldCatalog.getDisplayFields('Unknown', Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED));

            Assert.areEqual(0, fields.size());

            // 未有効項目と参照不可の項目を列から除外
            fields = ObjectRecordSearchFieldCatalog.getDisplayFields('Account', Contact.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED));
            Set<String> names = new Set<String>();
            for (ObjectRecordSearchFieldWrapper field : fields) {
                names.add(field.apiName);
            }
            Assert.isFalse(names.contains('Industry'));
            Test.stopTest();
        }
    }

    /**
     * 未有効項目と参照不可の項目を列から除外
     */
    @IsTest
    static void testGetAccessibleFieldDescribe() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.isNull(ObjectRecordSearchFieldCatalog.getAccessibleFieldDescribe(new Map<String, Schema.SObjectField>{ 'Name' => Account.Name }, 'Name', false));
            Test.stopTest();
        }
    }

}