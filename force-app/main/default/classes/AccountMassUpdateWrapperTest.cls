/**
 * 取引先一括更新画面
 */
@IsTest
private with sharing class AccountMassUpdateWrapperTest {
    private static AccountMassUpdateWrapper.AccountSaveResult saveResult =
        new AccountMassUpdateWrapper.AccountSaveResult();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 空の応答を初期化
     */
    @IsTest
    static void testAccountMassUpdateWrapper() {
        System.runAs(testAdminUser) {
            Test.startTest();
            AccountMassUpdateWrapper wrapper = new AccountMassUpdateWrapper();
            Test.stopTest();
            Assert.areEqual('', wrapper.errorMessage);
            Assert.isTrue(wrapper.records.isEmpty());
            Assert.isTrue(wrapper.errors.isEmpty());
            Assert.isTrue(wrapper.successIds.isEmpty());
            Assert.isFalse(wrapper.hasNext);
            Assert.isNull(wrapper.startDate);
            Assert.isNull(wrapper.endDate);
            Assert.isNull(wrapper.startAt);
            Assert.isNull(wrapper.endBefore);
            Assert.isNull(wrapper.afterCreated);
            Assert.isNull(wrapper.afterId);
        }
    }

    /**
     * 1 行に複数の理由がある部分成功形式を確認
     */
    @IsTest
    static void testDescribeAccountSave1() {
        System.runAs(testAdminUser) {
            Database.SaveResult result = (Database.SaveResult) JSON.deserialize(
                '{"success":false,"errors":[' +
                    '{"statusCode":"REQUIRED_FIELD_MISSING","message":"Name is required","fields":["Name"]},' +
                    '{"statusCode":"REQUIRED_FIELD_MISSING","message":"Name is required","fields":["Name"]},' +
                    '{"statusCode":"REQUIRED_FIELD_MISSING","message":"A different reason for the same code","fields":[]}]}',
                Database.SaveResult.class
            );
            Test.startTest();
            List<String> reasons = saveResult.describeAccountSave(result.getErrors()).split('\n');
            Test.stopTest();
            Assert.areEqual(2, reasons.size());
            Assert.isTrue(reasons[0].contains(Account.Name.getDescribe().getLabel()));
            Assert.isTrue(reasons[1].contains('A different reason for the same code'));
            Assert.isTrue(reasons[0].contains('Name is required'));
        }
    }

    /**
     * 全件を拒否した DML 例外も同じ案内に変換
     */
    @IsTest
    static void testDescribeAccountSave2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                insert as user new Account();
                Assert.fail();
            } catch (DmlException e) {
                Assert.isTrue(saveResult.describeAccountSave(e).contains(e.getDmlMessage(0)));
            }
            Test.stopTest();
        }
    }
}