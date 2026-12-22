/**
 * Apexバッチエクスプローラー画面
 */
@IsTest
private with sharing class ApexBatchExplorerControllerTest {
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * タブ別の列と予約情報を取得し、未対応タブは拒否
     */
    @IsTest
    static void testLoadPage() {
        System.runAs(testAdminUser) {
            Test.startTest();
            verifySupportedTabs();

            // 未対応のタブを拒否
            try {
                ApexBatchExplorerController.loadPage('{"tab":"unknown"}');
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('一覧を取得できません'));
            }
            Test.stopTest();
        }
    }

    /**
     * タブごとの表示列と予約情報の見出しを確認
     */
    private static void verifySupportedTabs() {
        Map<String, Integer> expectedSizes = new Map<String, Integer>{
            'schedule' => 13,
            'history' => 11,
            'batch' => 10,
            'scheduler' => 9
        };
        for (String tab : new List<String>{ 'schedule', 'batch', 'scheduler', 'history' }) {
            ApexBatchExplorerWrapper page = ApexBatchExplorerController.loadPage(
                JSON.serialize(new Map<String, Object>{ 'tab' => tab })
            );
            Assert.isNotNull(page.rows);
            Assert.isTrue(page.totalCount >= page.rows.size());
            Assert.areEqual(expectedSizes.get(tab), page.columns.size());
            List<String> fields = new List<String>();
            for (Map<String, String> column : page.columns) {
                fields.add(column.get('fieldName'));
                Assert.isFalse(column.get('label').endsWith('ID'));
            }
            if (tab == 'batch' || tab == 'scheduler') {
                Integer firstAudit = fields.size() - 4;
                Assert.areEqual(firstAudit, fields.indexOf('created'));
                Assert.areEqual(firstAudit + 1, fields.indexOf('createdBy'));
                Assert.areEqual(firstAudit + 2, fields.indexOf('modified'));
                Assert.areEqual(firstAudit + 3, fields.indexOf('modifiedBy'));
            } else if (tab == 'schedule') {
                Assert.areEqual('created', fields[fields.size() - 1]);
                Assert.areEqual('cron', fields[3]);
                Assert.areEqual('Cron式', page.columns[3].get('label'));
                Assert.areEqual('zone', fields[4]);
                Assert.areEqual('予約タイムゾーン', page.columns[4].get('label'));
            } else if (tab == 'history') {
                Integer last = fields.size() - 1;
                Assert.areEqual('errors', fields[last - 2]);
                Assert.areEqual('submitted', fields[last - 1]);
                Assert.areEqual('submitter', fields[last]);
                Assert.areEqual(AsyncApexJob.CreatedDate.getDescribe().getLabel(), page.columns[last - 1].get('label'));
                Assert.areEqual(User.Name.getDescribe().getLabel(), page.columns[last].get('label'));
                Assert.areEqual(AsyncApexJob.ExtendedStatus.getDescribe().getLabel(), page.columns[4].get('label'));
                Assert.areEqual(AsyncApexJob.CompletedDate.getDescribe().getLabel(), page.columns[5].get('label'));
            }
            Assert.isNotNull(page.cutoff);
        }
    }
}