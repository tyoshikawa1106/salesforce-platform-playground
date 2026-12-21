/**
 * オブジェクトエクスプローラー画面
 */
@IsTest
private with sharing class ObjectExplorerServiceTest {
    private static ObjectExplorerService service = new ObjectExplorerService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 表示モード別の項目情報と未対応モードの拒否を確認
     */
    @IsTest
    static void testGetObjectInfo() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 取得範囲ごとの項目定義と関連有無
            Map<String, Object> full = service.getObjectInfo('Account', 'reference');
            Map<String, Object> fields = service.getObjectInfo('Account', 'fields');
            Map<String, Object> classified = service.getObjectInfo('Account', 'classify');
            Assert.areEqual(full.get('fields'), fields.get('fields'));
            Assert.areEqual(full.get('fields'), classified.get('fields'));
            Assert.isTrue(((List<Map<String, Object>>) fields.get('relations')).isEmpty());
            Assert.isTrue(((List<Map<String, Object>>) classified.get('relations')).isEmpty());
            Assert.isFalse(((List<Map<String, Object>>) full.get('relations')).isEmpty());

            // 所有者参照の保持と監査参照の除外
            Map<String, Object> data = service.getObjectInfo('User', null);
            Set<String> fieldNames = new Set<String>();
            for (Map<String, Object> field : (List<Map<String, Object>>) data.get('fields')) {
                fieldNames.add((String) field.get('apiName'));
            }
            Assert.isTrue(fieldNames.contains('CreatedById'));
            Assert.isTrue(fieldNames.contains('LastModifiedById'));
            Boolean accountOwner = false;
            for (Map<String, Object> relation : (List<Map<String, Object>>) data.get('relations')) {
                Set<String> seen = new Set<String>();
                for (Object raw : (List<Object>) relation.get('links')) {
                    Map<String, Object> link = (Map<String, Object>) raw;
                    String name = (String) link.get('field');
                    Assert.isTrue(seen.add(name));
                    Assert.isFalse(new Set<String>{ 'CreatedById', 'LastModifiedById' }.contains(name));
                    if (
                        relation.get('direction') == 'IN' &&
                        relation.get('apiName') == 'Account' &&
                        name == 'OwnerId'
                    ) {
                        accountOwner = true;
                    }
                }
            }
            Assert.isTrue(accountOwner);

            // 不明な表示モードを拒否
            try {
                service.getObjectInfo('Account', 'invalid');
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('表示モードを選択してください'));
            }
            Test.stopTest();
        }
    }

    /**
     * 参照可能な候補と検索条件
     */
    @IsTest
    static void testSearchObjects() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<Map<String, Object>> found = service.searchObjects('Account');
            Assert.isFalse(found.isEmpty());
            for (Map<String, Object> candidate : found) {
                Assert.isTrue(
                    ((String) candidate.get('apiName')).toLowerCase().contains('account') ||
                        ((String) candidate.get('label')).toLowerCase().contains('account')
                );
            }
            List<Map<String, Object>> candidates = service.searchObjects('');
            Map<String, Schema.SObjectType> objectTypes = Schema.getGlobalDescribe();
            for (Map<String, Object> candidate : candidates) {
                Assert.isTrue(
                    objectTypes.get((String) candidate.get('apiName'))
                        .getDescribe(SObjectDescribeOptions.DEFERRED)
                        .isAccessible()
                );
            }
            Assert.isTrue(service.searchObjects('__MISSING LABEL__').isEmpty());
            Assert.isTrue(service.searchObjects('NoSuchExplorerObjectXYZ').isEmpty());
            Test.stopTest();
        }
    }
}