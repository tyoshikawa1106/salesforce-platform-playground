/**
 * 取引先データ品質スキャン画面
 */
@IsTest
private with sharing class AccountDataQualityScanWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 集計値が未設定の場合とアクセス拒否時の初期値を確認
     */
    @IsTest
    static void testAccountDataQualityScanWrapper() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // nullの集計値をゼロとして画面表示値へ変換
            DataQualityScan__c scanRecord = new DataQualityScan__c();
            AccountDataQualityScanWrapper result;

            result = new AccountDataQualityScanWrapper(scanRecord, null);

            Assert.areEqual(0, result.totalCount);
            Assert.areEqual(0, result.processedCount);
            Assert.areEqual(0, result.missingPhoneCount);
            Assert.areEqual('', result.status);
            Assert.areEqual(0, result.progressPercent);
            Assert.areEqual('', result.errorMessage);

            // 権限不足の案内を空の集計結果に付加
            AccountDataQualityScanWrapper wrapper = new AccountDataQualityScanWrapper('参照できません');
            Assert.areEqual('参照できません', wrapper.accessErrorMessage);
            Assert.areEqual(0, wrapper.totalCount);
            Test.stopTest();
        }
    }

}