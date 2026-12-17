/**
 * 共通クラス: Salesforce 組織の環境判定
 */
@IsTest
private with sharing class OrgEnvironmentTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * トランザクション内の Sandbox 判定の再利用
     */
    @IsTest
    static void testIsSandbox() {
        System.runAs(testAdminUser) {
            List<Organization> orgRows = [
                SELECT
                     IsSandbox
                FROM
                    Organization
                WITH SYSTEM_MODE
                LIMIT 1
            ];
            Assert.areEqual(1, orgRows.size());
            Organization org = orgRows[0];
            Test.startTest();
            Integer queriesBefore = Limits.getQueries();
            Boolean first = OrgEnvironment.isSandbox();
            Integer afterFirst = Limits.getQueries();
            Boolean second = OrgEnvironment.isSandbox();
            Integer afterSecond = Limits.getQueries();
            Test.stopTest();

            Assert.areEqual(org.IsSandbox, first);
            Assert.areEqual(first, second);
            Assert.areEqual(queriesBefore + 1, afterFirst);
            Assert.areEqual(afterFirst, afterSecond);
        }
    }
}