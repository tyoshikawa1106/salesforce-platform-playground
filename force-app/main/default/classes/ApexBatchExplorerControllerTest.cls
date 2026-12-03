/** Apex バッチ エクスプローラーの公開入口。 */
@IsTest
private class ApexBatchExplorerControllerTest {
    private static User testUser = new User(Id = UserInfo.getUserId());
    @IsTest static void loadsFourTabs() {

        System.runAs(testUser) {
            Test.startTest();
            Map<String,Integer> expectedSizes = new Map<String,Integer>{'schedule'=>11,'history'=>10,'batch'=>11,'scheduler'=>9};
            for (String tab : new List<String>{'schedule','batch','scheduler','history'}) {
                ApexBatchExplorerWrapper page = ApexBatchExplorerController.loadPage(JSON.serialize(new Map<String,Object>{'tab'=>tab}));
                Assert.isNotNull(page.rows,tab);
                Assert.areEqual(expectedSizes.get(tab),page.columns.size(),tab);
                String lastField = tab == 'history' ? 'submitted' : 'created';
                Assert.areEqual(lastField,page.columns[page.columns.size()-1].get('fieldName'));
                if (tab == 'history') {
                    Assert.areEqual(AsyncApexJob.CreatedDate.getDescribe().getLabel(),page.columns[page.columns.size()-1].get('label'));
                    Assert.areEqual('errors',page.columns[page.columns.size()-2].get('fieldName'));
                    Assert.areEqual(AsyncApexJob.CompletedDate.getDescribe().getLabel(),page.columns[4].get('label'));
                }
                Assert.isNotNull(page.cutoff,tab);
            }
            Test.stopTest();
        }

    }
    @IsTest static void rejectsAnUnknownTab() {

        System.runAs(testUser) {
            Test.startTest();
            try {
                ApexBatchExplorerController.loadPage('{"tab":"unknown"}');
                Assert.fail('未対応タブ');
            } catch (AuraHandledException expected) { Assert.isNotNull(expected); }
            Test.stopTest();
        }

    }
}
