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

    /**
     * 重複した拒否理由をまとめ、参照可能な項目だけをラベルで表示
     */
    @IsTest
    static void testDescribeScanSave1() {
        System.runAs(testAdminUser) {
            Database.SaveResult result = (Database.SaveResult) JSON.deserialize(
                '{"success":false,"errors":[' +
                    '{"statusCode":"REQUIRED_FIELD_MISSING","message":"入力必須","fields":["Status__c","UnknownField"]},' +
                    '{"statusCode":"REQUIRED_FIELD_MISSING","message":"入力必須","fields":["Status__c"]},' +
                    '{"statusCode":"STRING_TOO_LONG","message":"長さ超過","fields":[]}]}',
                Database.SaveResult.class
            );
            Test.startTest();
            String reasons = AccountDataQualityScanWrapper.describeScanSave(result.getErrors());
            Test.stopTest();
            String label = DataQualityScan__c.Status__c.getDescribe().getLabel();
            Assert.areEqual(
                '「' + label + '」：入力必須（REQUIRED_FIELD_MISSING）\n長さ超過（STRING_TOO_LONG）',
                reasons
            );
        }
    }

    /**
     * IDのない更新で発生した例外から本文とエラーコードを引き継ぐ
     */
    @IsTest
    static void testDescribeScanSave2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                update as user new DataQualityScan__c();
                Assert.fail();
            } catch (DmlException e) {
                String reason = AccountDataQualityScanWrapper.describeScanSave(e);
                Assert.isTrue(reason.contains(e.getDmlMessage(0)));
                Assert.isTrue(reason.contains('（' + e.getDmlType(0) + '）'));
            }
            Test.stopTest();
        }
    }
}