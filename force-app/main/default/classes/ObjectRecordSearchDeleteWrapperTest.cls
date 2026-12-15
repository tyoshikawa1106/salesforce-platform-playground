/**
 * 汎用レコード検索画面
 */
@IsTest
private with sharing class ObjectRecordSearchDeleteWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 削除結果の件数とエラーの保持・初期値を確認
     */
    @IsTest
    static void testObjectRecordSearchDeleteWrapper() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // コンストラクタで受け取った値を公開
            ObjectRecordSearchDeleteWrapper populatedWrapper;

            populatedWrapper = new ObjectRecordSearchDeleteWrapper(
                2,
                1,
                new List<String>{
                    '削除できないレコードがありました。権限や関連データを確認してください。'
                }
            );

            Assert.areEqual(2, populatedWrapper.requestedCount);
            Assert.areEqual(1, populatedWrapper.deletedCount);
            Assert.areEqual('削除できないレコードがありました。権限や関連データを確認してください。', populatedWrapper.errors[0]);

            // null の件数とエラー一覧を空値へ変換
            ObjectRecordSearchDeleteWrapper emptyWrapper;

            emptyWrapper = new ObjectRecordSearchDeleteWrapper(null, null, null);

            Assert.areEqual(0, emptyWrapper.requestedCount);
            Assert.areEqual(0, emptyWrapper.deletedCount);
            Assert.isTrue(emptyWrapper.errors.isEmpty());
            Test.stopTest();
        }
    }
}