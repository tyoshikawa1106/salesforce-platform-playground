/**
 * マスキングの置換値・集計・通知テスト
 */
@IsTest
private class SandboxMaskingBatchServiceTest {
    /**
     * 手動ルールの置換値と空欄・置換済みの保持
     */
    @IsTest
    static void testBuildUpdates1() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingBatchService service = new SandboxMaskingBatchService();
            List<Account> scope = new List<Account>{
                new Account(Name='入力済み', Description='検証値'),
                new Account(Name='置換済み', Description='********'),
                new Account(Name='空欄')
            };
            insert as user scope;
            List<SObject> updates = service.buildUpdates(scope, new Map<String,String>{'Description' => 'MANUAL'}, Account.SObjectType);
            Assert.areEqual(1, updates.size());
            Assert.areEqual(scope[0].Id, updates[0].Id);
            Assert.areEqual('********', updates[0].get('Description'));
        }
    }

    /**
     * 置換値の文字数境界と手動項目の保存・再実行
     */
    @IsTest
    static void testMaskForLength() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Test.startTest();
            Assert.areEqual('****', SandboxMaskingBatchService.maskForLength(4));
            Assert.areEqual('********', SandboxMaskingBatchService.maskForLength(8));
            Test.stopTest();
        }
    }

    /**
     * 置換値の文字数境界と手動項目の保存・再実行
     */
    @IsTest
    static void testBuildUpdates2() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Account source = new Account(Name='文字数の検証', Description='検証');
            insert as user source;
            SandboxMaskingService definition = new SandboxMaskingService();
            Map<String, List<String>> selection = definition.resolveManualFields(
                new Map<String, String>{'Account' => 'Description'}
            );
            Map<String, String> rules = definition.rulesFor(definition.getObject('Account'), selection.get('Account'));
            SandboxMaskingBatchService service = new SandboxMaskingBatchService();
            List<SObject> updates = service.buildUpdates(new List<Account>{source}, rules, Account.SObjectType);
            update as user updates;
            Account saved = [
                SELECT Description
                FROM Account
                WHERE Id = :source.Id
                WITH USER_MODE
            ];
            Assert.areEqual('********', saved.Description);
            Assert.isTrue(service.buildUpdates(new List<Account>{saved}, rules, Account.SObjectType).isEmpty());
        }
    }

    /**
     * 活動の空欄・置換済みの説明は対象外とし、変更分だけ返す
     */
    @IsTest
    static void testBuildUpdates3() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Task sample = new Task(Subject='確認対象');
            insert as user sample;
            List<SObject> scope = new List<SObject>{
                new Task(Id=sample.Id),
                new Task(Id=sample.Id, Description='********'),
                new Task(Id=sample.Id, Description='変更対象')
            };
            SandboxMaskingBatchService service = new SandboxMaskingBatchService();
            Map<String, String> rules = new Map<String, String>{'Description'=>'DESCRIPTION'};
            List<SObject> updates = service.buildUpdates(scope, rules, Task.SObjectType);
            Assert.areEqual(1, updates.size());
            Assert.areEqual(sample.Id, updates[0].Id);
            Assert.areEqual('********', updates[0].get('Description'));
            try {
                service.buildUpdates(scope, rules, Event.SObjectType);
                Assert.fail('異なる活動の ID を拒否');
            } catch (SandboxMaskingService.MaskingException expected) {
                Assert.isTrue(expected.getMessage().contains('対象外'));
            }
        }
    }

    /**
     * 市外局番の上限値と番号の使い切り
     */
    @IsTest
    static void testBuildUpdates4() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Contact sample = new Contact(LastName='確認対象', Phone='元の番号');
            insert as user sample;
            SandboxMaskingBatchService service = new SandboxMaskingBatchService();
            service.lastSequence.put('03', 99999998);
            Map<String, String> rules = new Map<String, String>{'Phone'=>'PHONE'};
            List<SObject> scope = new List<SObject>{sample};
            List<SObject> updates = service.buildUpdates(scope, rules, Contact.SObjectType);
            Assert.areEqual('0399999999', updates[0].get('Phone'));
            try {
                service.buildUpdates(scope, rules, Contact.SObjectType);
                Assert.fail('番号を使い切ったら新しい番号を発行しない');
            } catch (SandboxMaskingService.MaskingException expected) {
                Assert.isTrue(expected.getMessage().contains('使い切り'));
            }
        }
    }

    /**
     * 主住所別の採番と空欄・未知の都道府県の扱い
     */
    @IsTest
    static void testBuildUpdates5() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingBatchService service = new SandboxMaskingBatchService();
            Map<String, String> rules = new Map<String, String>{'Phone' => 'PHONE'};
            Contact source = new Contact(LastName = 'テスト');
            insert as user source;
            List<SObject> contacts = new List<SObject>();
            for (String state : new List<String>{'大阪府', ' 北海道 ', '富山県', '石川県', '地域不明', '東京都', null, '滋賀県', '福井県'}) {
                contacts.add(new Contact(Id=source.Id, MailingState=state, Phone='123'));
            }
            // 滋賀の次の候補が福井の 0776 で始まる境界を再現する。
            service.lastSequence.put('077', 5999999);
            Test.startTest();
            List<SObject> updates = service.buildUpdates(contacts, rules, Contact.SObjectType);
            List<String> actual = new List<String>();
            for (SObject record : updates) {
                actual.add((String)record.get('Phone'));
            }
            Assert.areEqual(new List<String>{'0600000001','0110000001','0760000001','0760000002','0X00000001',
                '0300000001','0300000002','0777000000','0776000001'}, actual, '元の電話番号に依存せず、局番ごとに一意の10文字を生成する。');
            Test.stopTest();
        }
    }

    /**
     * 項目の置換値とバッチ結果の集計
     */
    @IsTest
    static void testBuildUpdates6() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Test.startTest();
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
            Assert.areEqual('0300000001', masked.Phone);
            Contact other = new Contact(LastName = '別レコード', Phone='1234567');
            insert as user other;
            List<SObject> repeated = service.buildUpdates(new List<SObject>{other, source}, rules, Contact.SObjectType);
            Assert.areEqual('0300000002', repeated[0].get('Phone'));
            Assert.areEqual('0300000003', repeated[1].get('Phone'));
            update as user new Contact(Id=source.Id, Phone=masked.Phone);
            Contact queriedContact = [
                SELECT
                     Phone
                FROM
                    Contact
                WHERE
                    Id=: source.Id
                WITH USER_MODE
            ];
            Assert.areEqual(masked.Phone, queriedContact.Phone);
            Assert.isNull(masked.Description);
            try {
                service.buildUpdates(new List<SObject>{source}, new Map<String, String>{'Email' => 'UNKNOWN'}, Contact.SObjectType);
                Assert.fail('未対応の置換方法は更新データに変換しない');
            } catch (SandboxMaskingService.MaskingException expected) {
                Assert.isTrue(expected.getMessage().contains('置換方法'));
            }
            Test.stopTest();
        }
    }

    /**
     * 項目の置換値とバッチ結果の集計
     */
    @IsTest
    static void testSummarize() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Test.startTest();
            SandboxMaskingBatchService service = new SandboxMaskingBatchService();
            List<Database.SaveResult> results = Database.insert(new List<Contact>{ new Contact(), new Contact(LastName='テスト') }, false, AccessLevel.USER_MODE);
            SandboxMaskingBatchWrapper wrapper = service.summarize(new SandboxMaskingBatchWrapper(), results);
            Assert.areEqual(1, wrapper.succeeded);
            Assert.areEqual(1, wrapper.failed);
            Assert.areEqual(1, wrapper.errorCounts.get('REQUIRED_FIELD_MISSING'));
            Test.stopTest();
        }
    }

    /**
     * 項目の置換値とバッチ結果の集計
     */
    @IsTest
    static void testDescribeRun1() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingBatchService service = new SandboxMaskingBatchService();
            List<Database.SaveResult> results = Database.insert(new List<Contact>{ new Contact(), new Contact(LastName='テスト') }, false, AccessLevel.USER_MODE);
            SandboxMaskingBatchWrapper wrapper = service.summarize(new SandboxMaskingBatchWrapper(), results);
            Test.startTest();
            SandboxMaskingBatchWrapper lead = new SandboxMaskingBatchWrapper();
            lead.failed = 2;
            lead.scopeErrors = 1;
            String summary = service.describeRun(new Map<String,SandboxMaskingBatchWrapper>{'Contact' => wrapper, 'Lead' => lead});
            Assert.isTrue(summary.contains('エラー件数（レコード）: 3 件'));
            Assert.isTrue(summary.contains('REQUIRED_FIELD_MISSING: 1 件'));
            Assert.isTrue(summary.contains('未集計のバッチ処理エラー: 1 ブロック'));
            Test.stopTest();
        }
    }

    /**
     * 項目の置換値とバッチ結果の集計
     */
    @IsTest
    static void testNotifyUser() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Test.startTest();
            new SandboxMaskingBatchService().notifyUser('テスト実行結果');
            Assert.areEqual(1, Limits.getEmailInvocations());
            Test.stopTest();
        }
    }

    /**
     * 追加対象オブジェクトの実行概要
     */
    @IsTest
    static void testDescribeRun2() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Test.startTest();
            String summary = new SandboxMaskingBatchService().describeRun(
                new Map<String,SandboxMaskingBatchWrapper>{'Opportunity' => new SandboxMaskingBatchWrapper()});
            Assert.isTrue(summary.contains('Opportunity'));
            Test.stopTest();
        }
    }
}