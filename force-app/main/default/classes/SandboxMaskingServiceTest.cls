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
            Assert.areEqual(new Set<String>{'Account', 'Contact', 'Lead', 'Task', 'Event'}, objects);
            Map<String, Schema.SObjectField> available = Contact.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).fields.getMap();
            Set<String> contacts = new Set<String>();
            for (SandboxMaskingWrapper item : service.getFields(service.getObject('Contact'))) {
                contacts.add(item.value);
                if (item.value == 'LastName') {
                    Assert.areEqual(new List<String>{'RECORD_ID'}, item.methods);
                }
                if (item.value == 'FirstName') {
                    Assert.areEqual(new List<String>{'FIRST_NAME'}, item.methods);
                }
                if (!new Set<String>{'FirstName', 'LastName', 'MailingStreet', 'OtherStreet'}.contains(item.value)) {
                    Assert.isTrue(new Set<Schema.DisplayType>{Schema.DisplayType.Email, Schema.DisplayType.Phone}.contains(available.get(item.value).getDescribe().getType()));
                }
            }
            Assert.isTrue(contacts.containsAll(new Set<String>{'FirstName','LastName','Phone','Email'}));
            Set<String> accounts = new Set<String>();
            for (SandboxMaskingWrapper item : service.getFields(service.getObject('Account'))) {
                accounts.add(item.value);
            }
            Assert.isTrue(accounts.containsAll(new Set<String>{'Name','Phone','Fax','BillingStreet','ShippingStreet'}));
            Assert.isFalse(accounts.contains('Description'));
            Assert.isFalse(accounts.contains('BillingCity'));
            Assert.isFalse(accounts.contains('ShippingPostalCode'));
        }
    }
}