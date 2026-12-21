/**
 * Sandboxマスキングバッチ
 */
@IsTest
private with sharing class SandboxMaskingBatchServiceTest {
    private static SandboxMaskingObjectService objects = new SandboxMaskingObjectService(new SandboxMaskingSelector());
    private static SandboxMaskingService definition = new SandboxMaskingService(objects);
    private static SandboxMaskingBatchService service = new SandboxMaskingBatchService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 実行ジョブの取得と照会結果が空または未指定の場合の拒否
     */
    @IsTest
    static void testRequireJob() {
        System.runAs(testAdminUser) {
            AsyncApexJob job = new AsyncApexJob();
            Test.startTest();
            Assert.areEqual(job, service.requireJob(new List<AsyncApexJob>{ job }));
            for (List<AsyncApexJob> missing : new List<List<AsyncApexJob>>{ null, new List<AsyncApexJob>() }) {
                try {
                    service.requireJob(missing);
                    Assert.fail();
                } catch (SandboxMaskingService.MaskingException e) {
                    Assert.areEqual('マスキングの実行ジョブを取得できませんでした。', e.getMessage());
                }
            }
            Test.stopTest();
        }
    }

    /**
     * 手動ルールの置換値と空欄・置換済みの保持
     */
    @IsTest
    static void testBuildUpdates1() {
        System.runAs(testAdminUser) {
            List<Account> scope = new List<Account>{
                new Account(Name = '入力済み', Description = '検証値'),
                new Account(Name = '置換済み', Description = '********'),
                new Account(Name = '空欄')
            };
            insert as user scope;
            Test.startTest();
            List<SObject> updates = service.buildUpdates(
                new SandboxMaskingBatchWrapper.ScopeInput(scope, 5111222),
                new Map<String, String>{ 'Description' => 'MANUAL' },
                Account.SObjectType
            ).records;
            Test.stopTest();
            Assert.areEqual(1, updates.size());
            Assert.areEqual(scope[0].Id, updates[0].Id);
            Assert.areEqual('********', updates[0].get('Description'));
        }
    }

    /**
     * 項目の最大長に合わせてマスク文字列を短縮
     */
    @IsTest
    static void testMaskForLength() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.areEqual('****', SandboxMaskingBatchService.maskForLength(4));
            Assert.areEqual('********', SandboxMaskingBatchService.maskForLength(8));
            Test.stopTest();
        }
    }

    /**
     * 置換済みの取引先説明は再実行時の更新対象から除外
     */
    @IsTest
    static void testBuildUpdates2() {
        System.runAs(testAdminUser) {
            Account source = new Account(Name = '文字数の検証', Description = '検証');
            insert as user source;
            Map<String, List<String>> selection = definition.resolveManualFields(new Map<String, String>{
                'Account' => 'Description'
            });
            Map<String, String> rules = definition.getRulesFor(
                objects.describeTarget('Account'),
                selection.get('Account')
            );
            Test.startTest();
            List<SObject> updates = service.buildUpdates(
                new SandboxMaskingBatchWrapper.ScopeInput(new List<Account>{ source }, 5111222),
                rules,
                Account.SObjectType
            ).records;
            update as user updates;
            Test.stopTest();
            List<Account> savedRows = [
                SELECT Description
                FROM Account
                WHERE Id = :source.Id
                WITH USER_MODE
            ];
            Assert.areEqual(1, savedRows.size());
            Account saved = savedRows[0];
            Assert.areEqual('********', saved.Description);
            Assert.isTrue(
                service.buildUpdates(
                    new SandboxMaskingBatchWrapper.ScopeInput(new List<Account>{ saved }, 5111222),
                    rules,
                    Account.SObjectType
                ).records.isEmpty()
            );
        }
    }

    /**
     * 活動の空欄・置換済みの説明は対象外とし、変更分だけ返す
     */
    @IsTest
    static void testBuildUpdates3() {
        System.runAs(testAdminUser) {
            Task sample = new Task(Subject = '確認対象');
            insert as user sample;
            List<SObject> scope = new List<SObject>{
                new Task(Id = sample.Id),
                new Task(Id = sample.Id, Description = '********'),
                new Task(Id = sample.Id, Description = '変更対象')
            };
            Map<String, String> rules = new Map<String, String>{ 'Description' => 'DESCRIPTION' };
            Test.startTest();
            List<SObject> updates = service.buildUpdates(
                new SandboxMaskingBatchWrapper.ScopeInput(scope, 5111222),
                rules,
                Task.SObjectType
            ).records;
            Test.stopTest();
            Assert.areEqual(1, updates.size());
            Assert.areEqual(sample.Id, updates[0].Id);
            Assert.areEqual('********', updates[0].get('Description'));
            try {
                service.buildUpdates(
                    new SandboxMaskingBatchWrapper.ScopeInput(scope, 5111222),
                    rules,
                    Event.SObjectType
                );
                Assert.fail();
            } catch (SandboxMaskingService.MaskingException e) {
                Assert.isTrue(e.getMessage().contains('対象外'));
            }
        }
    }

    /**
     * 共通連番の上限値と番号の使い切り
     */
    @IsTest
    static void testBuildUpdates4() {
        System.runAs(testAdminUser) {
            Contact sample = new Contact(LastName = '確認対象', Phone = '元の番号');
            insert as user sample;
            Map<String, String> rules = new Map<String, String>{ 'Phone' => 'PHONE' };
            List<SObject> scope = new List<SObject>{ sample };
            Test.startTest();
            SandboxMaskingBatchService.ScopeUpdates updates = service.buildUpdates(
                new SandboxMaskingBatchWrapper.ScopeInput(scope, 9999999),
                rules,
                Contact.SObjectType
            );
            Assert.areEqual('0009999999', updates.records[0].get('Phone'));
            try {
                service.buildUpdates(
                    new SandboxMaskingBatchWrapper.ScopeInput(scope, updates.nextSequence),
                    rules,
                    Contact.SObjectType
                );
                Assert.fail();
            } catch (SandboxMaskingService.MaskingException e) {
                Assert.isTrue(e.getMessage().contains('使い切り'));
            }
            Test.stopTest();
        }
    }

    /**
     * オブジェクトをまたぐ連番、空欄の保持、新規実行の開始番号
     */
    @IsTest
    static void testBuildUpdates5() {
        System.runAs(testAdminUser) {
            Account company = new Account(Name = '確認', Phone = '入力済み');
            insert as user company;
            Contact person = new Contact(LastName = '確認', Fax = '入力済み');
            insert as user person;
            Map<String, String> rules = new Map<String, String>{ 'Phone' => 'PHONE', 'Fax' => 'PHONE' };
            Test.startTest();
            SandboxMaskingBatchService.ScopeUpdates first = service.buildUpdates(
                new SandboxMaskingBatchWrapper.ScopeInput(new List<Account>{ company }, 5111222),
                rules,
                Account.SObjectType
            );
            SandboxMaskingBatchService.ScopeUpdates next = service.buildUpdates(
                new SandboxMaskingBatchWrapper.ScopeInput(new List<Contact>{ person }, first.nextSequence),
                rules,
                Contact.SObjectType
            );
            SandboxMaskingBatchService.ScopeUpdates independent = service.buildUpdates(
                new SandboxMaskingBatchWrapper.ScopeInput(new List<Contact>{ person }, 5111222),
                rules,
                Contact.SObjectType
            );
            Assert.areEqual('0005111222', first.records[0].get('Phone'));
            Assert.areEqual('0005111223', next.records[0].get('Fax'));
            Assert.areEqual('0005111222', independent.records[0].get('Fax'));
            Test.stopTest();
        }
    }

    /**
     * 取引先責任者の役職をID付き文字列に置換し、不明な置換方法を拒否
     */
    @IsTest
    static void testBuildUpdates6() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Contact source = new Contact(
                LastName = 'テスト',
                Title = '元の役職',
                Email = 'sample@example.com',
                Phone = '1234567'
            );
            insert as user source;
            Map<String, String> rules = new Map<String, String>{
                'FirstName' => 'FIRST_NAME',
                'LastName' => 'RECORD_ID',
                'Title' => 'TEXT',
                'Email' => 'EMAIL',
                'Phone' => 'PHONE'
            };
            SandboxMaskingBatchService.ScopeUpdates first = service.buildUpdates(
                new SandboxMaskingBatchWrapper.ScopeInput(new List<SObject>{ source }, 5111222),
                rules,
                Contact.SObjectType
            );
            Contact masked = (Contact) first.records[0];
            Assert.areEqual(source.Id, masked.Id);
            Assert.areEqual('テスト' + source.Id, masked.Title);
            Assert.isNull(masked.FirstName);
            Assert.areEqual(String.valueOf(source.Id), masked.LastName);
            Assert.areEqual(String.valueOf(source.Id).toLowerCase() + '@example.com', masked.Email);
            Assert.areEqual('0005111222', masked.Phone);
            Contact other = new Contact(LastName = '別レコード', Phone = '1234567');
            insert as user other;
            List<SObject> repeated = service.buildUpdates(
                new SandboxMaskingBatchWrapper.ScopeInput(new List<SObject>{ other, source }, first.nextSequence),
                rules,
                Contact.SObjectType
            ).records;
            Assert.areEqual('0005111223', repeated[0].get('Phone'));
            Assert.areEqual('0005111224', repeated[1].get('Phone'));
            update as user new Contact(Id = source.Id, Phone = masked.Phone);
            List<Contact> queriedContactRows = [
                SELECT Phone
                FROM Contact
                WHERE Id = :source.Id
                WITH USER_MODE
            ];
            Assert.areEqual(1, queriedContactRows.size());
            Contact queriedContact = queriedContactRows[0];
            Assert.areEqual(masked.Phone, queriedContact.Phone);
            Assert.isNull(masked.Description);
            try {
                service.buildUpdates(
                    new SandboxMaskingBatchWrapper.ScopeInput(new List<SObject>{ source }, 5111222),
                    new Map<String, String>{ 'Email' => 'UNKNOWN' },
                    Contact.SObjectType
                );
                Assert.fail();
            } catch (SandboxMaskingService.MaskingException e) {
                Assert.isTrue(e.getMessage().contains('置換方法'));
            }
            Test.stopTest();
        }
    }

    /**
     * マスキング結果の成功件数・失敗件数とエラー別件数を集計
     */
    @IsTest
    static void testSummarize() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<Database.SaveResult> results = Database.insert(
                new List<Contact>{ new Contact(), new Contact(LastName = 'テスト') },
                false,
                AccessLevel.USER_MODE
            );
            SandboxMaskingBatchWrapper wrapper = service.summarize(new SandboxMaskingBatchWrapper(), results);
            Assert.areEqual(1, wrapper.succeeded);
            Assert.areEqual(1, wrapper.failed);
            Assert.areEqual(1, wrapper.errorCounts.get('REQUIRED_FIELD_MISSING'));
            Test.stopTest();
        }
    }

    /**
     * マスキング実行結果に失敗レコード数とエラー種別を表示
     */
    @IsTest
    static void testDescribeRun1() {
        System.runAs(testAdminUser) {
            List<Database.SaveResult> results = Database.insert(
                new List<Contact>{ new Contact(), new Contact(LastName = 'テスト') },
                false,
                AccessLevel.USER_MODE
            );
            SandboxMaskingBatchWrapper wrapper = service.summarize(new SandboxMaskingBatchWrapper(), results);
            Test.startTest();
            SandboxMaskingBatchWrapper lead = new SandboxMaskingBatchWrapper();
            lead.failed = 2;
            lead.scopeErrors = 1;
            String summary = service.describeRun(new Map<String, SandboxMaskingBatchWrapper>{
                'Contact' => wrapper,
                'Lead' => lead
            });
            Assert.isTrue(summary.contains('エラー件数（レコード）: 3件'));
            Assert.isTrue(summary.contains('REQUIRED_FIELD_MISSING: 1件'));
            Assert.isTrue(summary.contains('未集計のバッチ処理エラー: 1 ブロック'));
            Test.stopTest();
        }
    }

    /**
     * 追加対象オブジェクトの実行概要
     */
    @IsTest
    static void testDescribeRun2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            String summary = service.describeRun(new Map<String, SandboxMaskingBatchWrapper>{
                'Opportunity' => new SandboxMaskingBatchWrapper()
            });
            Assert.isTrue(summary.contains('Opportunity'));
            Test.stopTest();
        }
    }
}