/**
 * 汎用レコード検索画面
 */
@IsTest
private with sharing class ObjectRecordSearchFieldCatalogTest {
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 項目定義のソート可否と取引先責任者の固定列を確認
     */
    @IsTest
    static void testGetDisplayFields() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // Describeのソート可否を表示項目へ反映
            List<ObjectRecordSearchFieldWrapper> describedFields;
            describedFields = ObjectRecordSearchFieldCatalog.getDisplayFields(
                'Contact',
                Contact.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED)
            );
            Map<String, Boolean> sortableByField = new Map<String, Boolean>();
            for (ObjectRecordSearchFieldWrapper field : describedFields) {
                sortableByField.put(field.apiName, field.sortable);
            }
            Assert.areEqual(true, sortableByField.get('Email'));
            Assert.areEqual(false, sortableByField.get('Description'));

            // 取引先責任者の固定列の表示順とメール・電話の型を確認
            // 固定項目の順序と表示型を維持
            List<ObjectRecordSearchFieldWrapper> contactFields = ObjectRecordSearchFieldCatalog.getDisplayFields(
                'Contact',
                Contact.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED)
            );

            Assert.areEqual(9, contactFields.size());
            Assert.areEqual('Title', contactFields[0].apiName);
            Assert.areEqual('Description', contactFields[8].apiName);
            Assert.areEqual('email', contactFields[2].dataType);
            Assert.areEqual('phone', contactFields[3].dataType);
            Assert.areEqual('text', contactFields[8].dataType);

            // 未定義オブジェクトの固定表示列
            contactFields = ObjectRecordSearchFieldCatalog.getDisplayFields(
                'Unknown',
                Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED)
            );

            Assert.areEqual(0, contactFields.size());

            // 未有効項目と参照不可の項目を列から除外
            contactFields = ObjectRecordSearchFieldCatalog.getDisplayFields(
                'Account',
                Contact.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED)
            );
            Set<String> names = new Set<String>();
            for (ObjectRecordSearchFieldWrapper field : contactFields) {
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
            Assert.isNull(
                ObjectRecordSearchFieldCatalog.getAccessibleFieldDescribe(
                    new Map<String, Schema.SObjectField>{ 'Name' => Account.Name },
                    'Name',
                    false
                )
            );
            Test.stopTest();
        }
    }
}