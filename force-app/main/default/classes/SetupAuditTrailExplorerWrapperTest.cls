/**
 * 設定変更履歴の履歴ページの初期値のテスト
 */
@IsTest
private class SetupAuditTrailExplorerWrapperTest {
    /**
     * 初期状態の空コレクション
     */
    @IsTest
    static void testSetupAuditTrailExplorerWrapper() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SetupAuditTrailExplorerWrapper result = new SetupAuditTrailExplorerWrapper();
            Assert.areEqual(0, result.records.size(), '一覧を空で初期化します。');
            Assert.areEqual(0, result.buckets.size(), '集計を空で初期化します。');
        }
    }
}