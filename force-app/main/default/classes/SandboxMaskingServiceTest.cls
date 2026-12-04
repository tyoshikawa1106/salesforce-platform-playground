/**
 * マスキングの実行条件と項目別ルールテスト
 */
@IsTest
private class SandboxMaskingServiceTest {
    /**
     * マスキング対象と項目の判定
     */
    @IsTest
    static void verifiesServiceBehavior() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingService service = new SandboxMaskingService();
            service.checkAccess(true, true);
            for (Boolean allowed : new List<Boolean>{false, null}) {
                try {
                    service.checkAccess(allowed, true);
                    Assert.fail('組織を拒否');
                } catch (SandboxMaskingService.MaskingException e) {
                    Assert.isTrue(e.getMessage().contains('Sandbox'));
                }
            }
            try {
                service.checkAccess(true, false);
                Assert.fail('権限なしを拒否');
            } catch (SandboxMaskingService.MaskingException e) {
                Assert.isTrue(e.getMessage().contains('権限'));
            }
            try {
                service.getObject('User');
                Assert.fail('対象外のオブジェクトを拒否');
            } catch (SandboxMaskingService.MaskingException e) {
                Assert.isNotNull(e);
            }
        }
    }

    /**
     * オブジェクト別の画面候補と実行入口の制限を確認
     */
    @IsTest
    static void limitsObjectsAndFields() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingService service = new SandboxMaskingService();
            Set<String> objects = new Set<String>();
            for (SandboxMaskingWrapper item : service.getObjects()) {
                objects.add(item.value);
            }
            for (Schema.SObjectType token : new List<Schema.SObjectType>{
                Account.SObjectType, Contact.SObjectType, Lead.SObjectType, Task.SObjectType, Event.SObjectType
            }) {
                Schema.DescribeSObjectResult info = token.getDescribe(SObjectDescribeOptions.DEFERRED);
                Assert.areEqual(info.isQueryable() && info.isAccessible() && info.isUpdateable(), objects.contains(info.getName()));
            }
            if (objects.contains('Contact')) {
                verifyFields(service, 'Contact', new Map<String, String>{
                    'FirstName'=>'FIRST_NAME', 'LastName'=>'RECORD_ID', 'MailingStreet'=>'STREET', 'OtherStreet'=>'STREET',
                    'Phone'=>'PHONE', 'Email'=>'EMAIL'
                });
            }
            if (objects.contains('Account')) {
                verifyFields(service, 'Account', new Map<String, String>{
                    'Name'=>'TEXT', 'Phone'=>'PHONE', 'Fax'=>'PHONE', 'BillingStreet'=>'STREET', 'ShippingStreet'=>'STREET'
                });
            }
        }
    }

    /**
     * 組織にある固定項目と権限不足時の拒否を照合する
     * @param service マスキング対象を取得するサービス
     * @param name 対象オブジェクトのAPI名
     * @param fixed 固定項目ごとの置換方法
     */
    private static void verifyFields(SandboxMaskingService service, String name, Map<String, String> fixed) {
        Schema.DescribeSObjectResult info = service.getObject(name);
        Map<String, Schema.SObjectField> fields = info.fields.getMap();
        if (name == 'Account' && service.hasPersonAccounts()) {
            fixed.putAll(new Map<String, String>{'LastName'=>'RECORD_ID', 'FirstName'=>'FIRST_NAME',
                'PersonEmail'=>'EMAIL', 'PersonMailingStreet'=>'STREET', 'PersonOtherStreet'=>'STREET'});
        }
        Set<String> expected = new Set<String>();
        Boolean permitted = true;
        for (String field : fixed.keySet()) {
            if (fields.containsKey(field)) {
                expected.add(field);
                Schema.DescribeFieldResult detail = fields.get(field).getDescribe();
                permitted = permitted && detail.isAccessible() && detail.isUpdateable();
            }
        }
        try {
            Set<String> actual = new Set<String>();
            for (SandboxMaskingWrapper item : service.getFields(info)) {
                actual.add(item.value);
                if (expected.contains(item.value)) {
                    Assert.areEqual(new List<String>{fixed.get(item.value)}, item.methods);
                } else {
                    Schema.DisplayType kind = fields.get(item.value).getDescribe().getType();
                    Assert.isTrue(kind == Schema.DisplayType.Email || kind == Schema.DisplayType.Phone);
                }
            }
            Assert.isTrue(permitted);
            Assert.isTrue(actual.containsAll(expected));
        } catch (SandboxMaskingService.MaskingException e) {
            Assert.isFalse(permitted);
            Assert.isTrue(e.getMessage().contains('権限'));
        }
    }
}