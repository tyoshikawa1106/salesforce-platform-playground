/**
 * Sandboxマスキングバッチ
 */
@IsTest
private with sharing class SandboxMaskingBatchWrapperTest {
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * マスキング結果の初期状態
     */
    @IsTest
    static void testCountError() {
        System.runAs(testAdminUser) {
            SandboxMaskingBatchWrapper wrapper = new SandboxMaskingBatchWrapper();
            Test.startTest();
            wrapper.countError('REQUIRED_FIELD_MISSING');
            wrapper.countError('REQUIRED_FIELD_MISSING');
            Test.stopTest();
            Assert.areEqual(2, wrapper.errorCounts.get('REQUIRED_FIELD_MISSING'));
        }
    }

    /** 連続したスコープのレコードと開始番号を混在させない */
    @IsTest
    static void testScopeInput() {
        System.runAs(testAdminUser) {
            Account first = new Account(Name = '先頭');
            Account second = new Account(Name = '続き');
            Test.startTest();
            SandboxMaskingBatchWrapper.ScopeInput initial = new SandboxMaskingBatchWrapper.ScopeInput(
                new List<Account>{ first },
                5111222
            );
            SandboxMaskingBatchWrapper.ScopeInput next = new SandboxMaskingBatchWrapper.ScopeInput(
                new List<Account>{ second },
                5111223
            );
            Test.stopTest();
            Assert.areEqual(first, initial.records[0]);
            Assert.areEqual(5111222, initial.firstSequence);
            Assert.areEqual(second, next.records[0]);
            Assert.areEqual(5111223, next.firstSequence);
        }
    }
}