/**
 * Sandboxマスキングのプレビュー
 */
@IsTest
public with sharing class SandboxMaskingPreviewWrapperTest {
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 対象件数と項目を保持し、ラベルと手動項目は未設定であることを確認
     */
    @IsTest
    static void testSandboxMaskingPreviewWrapper() {
        System.runAs(testAdminUser) {
            Test.startTest();
            SandboxMaskingWrapper field = new SandboxMaskingWrapper('電話', 'Phone', new List<String>{ 'PHONE' });
            SandboxMaskingPreviewWrapper preview = new SandboxMaskingPreviewWrapper(3, new List<SandboxMaskingWrapper>{
                field
            });
            SandboxMaskingPreviewWrapper empty = new SandboxMaskingPreviewWrapper(0, new List<SandboxMaskingWrapper>());
            Test.stopTest();
            Assert.areEqual(3, preview.recordCount);
            Assert.areEqual(new List<SandboxMaskingWrapper>{ field }, preview.fields);
            Assert.isNull(preview.objectLabel);
            Assert.isNull(preview.initialFieldNames);
            Assert.areEqual(0, empty.recordCount);
            Assert.isTrue(empty.fields.isEmpty());
        }
    }
}