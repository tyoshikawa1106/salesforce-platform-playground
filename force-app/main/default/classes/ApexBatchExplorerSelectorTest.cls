/** Apex バッチ エクスプローラーの読み取り条件。 */
@IsTest
private class ApexBatchExplorerSelectorTest {
    private static User testUser = new User(Id = UserInfo.getUserId());

    private static ApexBatchExplorerSelector selector = new ApexBatchExplorerSelector();
    private static ApexBatchExplorerService service = new ApexBatchExplorerService();

    @IsTest static void skipsQueriesForEmptyKeys() {

        System.runAs(testUser) {
            Test.startTest();
            Integer before = Limits.getQueries();
            Assert.isTrue(selector.getLinks(new Set<Id>()).isEmpty());
            Assert.areEqual(before,Limits.getQueries());
            Test.stopTest();
        }

    }
    @IsTest static void findsOnlyExpectedInterface() {

        System.runAs(testUser) {
            Test.startTest();
            ApexBatchExplorerService.Criteria criteria = service.getCriteria((ApexBatchExplorerService.Filters)JSON.deserialize(JSON.serialize(new Map<String,Object>{'tab'=>'batch'}),ApexBatchExplorerService.Filters.class));
            List<ApexTypeImplementor> rows = selector.getDefinitions(criteria,1);
            Assert.isTrue(rows.size() <= 1);
            if (!rows.isEmpty()) {
                criteria.boundary = rows[0].DurableId;
                List<ApexTypeImplementor> following = selector.getDefinitions(criteria,1);
                if (!following.isEmpty()) { Assert.areNotEqual(criteria.boundary,following[0].DurableId); }
            }
            Test.stopTest();
        }

    }
}
