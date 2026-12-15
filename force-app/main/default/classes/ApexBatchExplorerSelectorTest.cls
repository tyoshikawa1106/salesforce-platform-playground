/**
 * Apexバッチエクスプローラー画面
 */
@IsTest
private class ApexBatchExplorerSelectorTest {

    private static ApexBatchExplorerSelector selector = new ApexBatchExplorerSelector();
    private static ApexBatchExplorerService service = new ApexBatchExplorerService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 照会対象のIDが空ならリンクを検索しない
     */
    @IsTest
    static void testGetLinks() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Integer before = Limits.getQueries();
            Assert.isTrue(selector.getLinks(new Set<Id>()).isEmpty());
            Assert.areEqual(before,Limits.getQueries());
            Test.stopTest();
        }
    }

    /**
     * クラス定義の取得上限と次ページの境界を確認
     */
    @IsTest
    static void testGetDefinitions() {
        System.runAs(testAdminUser) {
            Test.startTest();
            ApexBatchExplorerService.Filters filters = new ApexBatchExplorerService.Filters();
            filters.tab = 'batch';
            ApexBatchExplorerService.Criteria criteria = service.getCriteria(filters);
            List<ApexTypeImplementor> rows = selector.getDefinitions(criteria,1);
            Assert.isTrue(rows.size() <= 1);
            if (!rows.isEmpty()) {
                criteria.boundary = rows[0].DurableId;
                List<ApexTypeImplementor> following = selector.getDefinitions(criteria,1);
                if (!following.isEmpty()) {
                    Assert.areNotEqual(criteria.boundary, following[0].DurableId);
                }
            }
            Test.stopTest();
        }
    }
}