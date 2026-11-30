/** Sandboxマスキングの BatchService の動作を確認 */
@IsTest
private class SandboxMaskingBatchServiceTest {
    @IsTest
    static void verifiesBatchServiceBehavior() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Contact source = new Contact(LastName = 'テスト', Title='元の役職', Email='sample@example.com', Phone='1234567');
            insert as user source;
            SandboxMaskingBatchService service = new SandboxMaskingBatchService();
            Map<String, String> rules = new Map<String, String>{'FirstName'=>'FIRST_NAME','LastName'=>'RECORD_ID','Title'=>'TEXT','Email'=>'EMAIL','Phone'=>'PHONE'};
            Contact masked = (Contact)service.buildUpdates(new List<SObject>{source}, rules, Contact.SObjectType)[0];
            Assert.areEqual(source.Id, masked.Id);
            Assert.areEqual('テスト' + source.Id, masked.Title);
            Assert.isNull(masked.FirstName);
            Assert.areEqual(String.valueOf(source.Id), masked.LastName);
            Assert.areEqual(String.valueOf(source.Id).toLowerCase() + '@example.com', masked.Email);
            Assert.isTrue(Pattern.matches('0000[0-9]{30}', masked.Phone));
            Contact other = new Contact(LastName = '別レコード', Phone='1234567');
            insert as user other;
            List<SObject> repeated = service.buildUpdates(new List<SObject>{other, source}, rules, Contact.SObjectType);
            Assert.areNotEqual(masked.Phone, repeated[0].get('Phone'));
            Assert.areEqual(masked.Phone, repeated[1].get('Phone'));
            update as user new Contact(Id=source.Id, Phone=masked.Phone);
            Assert.areEqual(masked.Phone, [SELECT Phone FROM Contact WHERE Id=:source.Id WITH USER_MODE].Phone);
            Assert.isNull(masked.Description);
            List<Database.SaveResult> results = Database.insert(new List<Contact>{ new Contact(), new Contact(LastName='テスト') }, false, AccessLevel.USER_MODE);
            SandboxMaskingBatchWrapper wrapper = service.summarize(new SandboxMaskingBatchWrapper(), results);
            Assert.areEqual(1, wrapper.succeeded);
            Assert.areEqual(1, wrapper.failed);
            Assert.areEqual(1, wrapper.errorCounts.get('REQUIRED_FIELD_MISSING'));
            Test.startTest();
            SandboxMaskingBatchWrapper lead = new SandboxMaskingBatchWrapper();
            lead.failed = 2;
            lead.scopeErrors = 1;
            String summary = service.describeRun(new Map<String,SandboxMaskingBatchWrapper>{'Contact' => wrapper, 'Lead' => lead});
            Assert.isTrue(summary.contains('エラー件数（レコード）: 3 件'));
            Assert.isTrue(summary.contains('REQUIRED_FIELD_MISSING: 1 件'));
            Assert.isTrue(summary.contains('未集計のバッチ処理エラー: 1 ブロック'));
            service.notifyUser(summary);
            Assert.areEqual(1, Limits.getEmailInvocations());
            Test.stopTest();
        }
    }
}
