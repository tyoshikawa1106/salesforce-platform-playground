/**
 * 汎用レコード検索画面
 */
@IsTest
private with sharing class ObjectRecordSearchDeleteWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * コンストラクタで受け取った値を公開
     */
    @IsTest
    static void testObjectRecordSearchDeleteWrapper1() {
        ObjectRecordSearchDeleteWrapper wrapper;

        System.runAs(testAdminUser) {
            Test.startTest();

            wrapper = new ObjectRecordSearchDeleteWrapper(
                2,
                1,
                new List<String>{
                    '削除できないレコードがありました。権限や関連データを確認してください。'
                }
            );

            Test.stopTest();
        }

        Assert.areEqual(2, wrapper.requestedCount);
        Assert.areEqual(1, wrapper.deletedCount);
        Assert.areEqual('削除できないレコードがありました。権限や関連データを確認してください。', wrapper.errors[0]);
    }

    /**
     * null の件数とエラー一覧を空値へ変換
     */
    @IsTest
    static void testObjectRecordSearchDeleteWrapper2() {
        ObjectRecordSearchDeleteWrapper wrapper;

        System.runAs(testAdminUser) {
            Test.startTest();

            wrapper = new ObjectRecordSearchDeleteWrapper(null, null, null);

            Test.stopTest();
        }

        Assert.areEqual(0, wrapper.requestedCount);
        Assert.areEqual(0, wrapper.deletedCount);
        Assert.isTrue(wrapper.errors.isEmpty());
    }
}