/**
 * テストデータ削除バッチ
 */
@IsTest
private with sharing class TestDataDeleteBatchWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 関連レコードを親より先に削除する順序を確認
     */
    @IsTest
    static void testTestDataDeleteBatchWrapper() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 子から親の削除順序を維持
            TestDataDeleteBatchWrapper plan = new TestDataDeleteBatchWrapper();
            List<String> names = plan.objectNames;
            Assert.isTrue(names.indexOf('WorkOrderLineItem') < names.indexOf('WorkOrder'));
            Assert.isTrue(names.indexOf('WorkOrder') < names.indexOf('Case'));
            Assert.isTrue(names.indexOf('Case') < names.indexOf('Entitlement'));
            Assert.isTrue(names.indexOf('Entitlement') < names.indexOf('ContractLineItem'));
            Assert.isTrue(names.indexOf('OrderItem') < names.indexOf('Order'));
            Assert.isTrue(names.indexOf('Order') < names.indexOf('Contract'));
            Assert.isTrue(names.indexOf('OpportunityLineItem') < names.indexOf('PricebookEntry'));
            Assert.areEqual('Account', names[names.size() - 1]);
            Assert.isFalse(names.contains('User'));
            Assert.isFalse(names.contains('PermissionSet'));
            Assert.isFalse(names.contains('Pricebook2'));

            // コピー元と複製後の集計状態の独立性
            TestDataDeleteBatchWrapper first = new TestDataDeleteBatchWrapper();
            first.errorCodes.add('ERROR');
            TestDataDeleteBatchWrapper second = new TestDataDeleteBatchWrapper(first);
            second.errorCodes.clear();
            second.objectNames.clear();
            Assert.areEqual(1, first.errorCodes.size());
            Assert.isFalse(first.objectNames.isEmpty());
            Test.stopTest();
        }
    }

}