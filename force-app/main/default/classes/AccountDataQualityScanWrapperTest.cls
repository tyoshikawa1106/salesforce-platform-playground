/**
 * 取引先データ品質スキャン画面
 */
@IsTest
private with sharing class AccountDataQualityScanWrapperTest {
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * nullの集計値をゼロとして画面表示値へ変換
     */
    @IsTest
    static void testAccountDataQualityScanWrapper1() {
        DataQualityScan__c scanRecord = new DataQualityScan__c();
        AccountDataQualityScanWrapper result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = new AccountDataQualityScanWrapper(scanRecord, null);

            Test.stopTest();
        }

        Assert.areEqual(0, result.totalCount);
        Assert.areEqual(0, result.processedCount);
        Assert.areEqual(0, result.missingPhoneCount);
        Assert.areEqual('', result.status);
        Assert.areEqual(0, result.progressPercent);
        Assert.areEqual('', result.errorMessage);
    }

    /**
     * 権限不足の案内を空の集計結果に付加
     */
    @IsTest
    static void testAccountDataQualityScanWrapper2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            AccountDataQualityScanWrapper wrapper = new AccountDataQualityScanWrapper('参照できません');
            Test.stopTest();
            Assert.areEqual('参照できません', wrapper.accessErrorMessage);
            Assert.areEqual(0, wrapper.totalCount);
        }
    }

}