/**
 * Sandboxマスキングバッチ
 */
@IsTest
private with sharing class SandboxMaskingBatchTest {
    private static SandboxMaskingBatchSelector selector = new SandboxMaskingBatchSelector();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /** 実行不可の環境で受付を拒否し、ジョブを登録しない */
    @IsTest
    static void testEnqueue1() {
        System.runAs(testAdminUser) {
            SandboxMaskingServiceTest.useNonSandbox();
            Test.startTest();
            try {
                SandboxMaskingBatch.enqueue(new Map<String, List<String>>(), 200);
                Assert.fail();
            } catch (SandboxMaskingService.MaskingException e) {
                Assert.isTrue(e.getMessage().contains('Sandbox'));
            }
            Test.stopTest();
            List<AsyncApexJob> jobs = [
                SELECT Id
                FROM AsyncApexJob
                WHERE ApexClass.Name = 'SandboxMaskingBatch' AND JobType = 'BatchApex'
                WITH SYSTEM_MODE
            ];
            Assert.isTrue(jobs.isEmpty());
        }
    }

    /** 同じトランザクションでの二重受付を拒否し、先行ジョブを維持 */
    @IsTest
    static void testEnqueue2() {
        System.runAs(testAdminUser) {
            SandboxMaskingServiceTest.useSandbox();
            Map<String, List<String>> selection = new Map<String, List<String>>();
            Test.startTest();
            Id jobId = SandboxMaskingBatch.enqueue(selection, 200);
            try {
                SandboxMaskingBatch.enqueue(selection, 200);
                Assert.fail();
            } catch (SandboxMaskingService.MaskingException e) {
                Assert.isTrue(e.getMessage().contains('すでに実行中'));
            }
            System.abortJob(jobId);
            Test.stopTest();
            List<AsyncApexJob> jobs = [
                SELECT Id, Status
                FROM AsyncApexJob
                WHERE ApexClass.Name = 'SandboxMaskingBatch' AND JobType = 'BatchApex'
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(1, jobs.size());
            Assert.areEqual(jobId, jobs[0].Id);
            Assert.areEqual('Aborted', jobs[0].Status);
        }
    }

    /**
     * 取引先責任者の電話・メール・氏名の更新と正常終了
     */
    @IsTest
    static void testExecute1() {
        System.runAs(testAdminUser) {
            SandboxMaskingBatch batch = createBatch('Contact', true);
            Contact person = new Contact(
                LastName = 'テスト',
                FirstName = '名前',
                Phone = '03-5555-0001',
                Email = 'original@example.com'
            );
            insert as user person;
            Test.startTest();
            Id jobId = Database.executeBatch(batch, 200);
            Test.stopTest();
            List<AsyncApexJob> jobs = selector.selectJobs(jobId);
            Assert.areEqual(1, jobs.size());
            Assert.areEqual(0, jobs[0].NumberOfErrors);
            List<Contact> savedRows = [
                SELECT LastName, FirstName, Email, Phone
                FROM Contact
                WHERE Id = :person.Id
                WITH USER_MODE
            ];
            Assert.areEqual(1, savedRows.size());
            Contact saved = savedRows[0];
            Assert.areEqual(String.valueOf(person.Id), saved.LastName);
            Assert.areEqual(18, saved.LastName.length());
            Assert.areEqual('********', saved.FirstName);
            Assert.areEqual('0005111222', saved.Phone);
            Assert.areEqual(String.valueOf(person.Id).toLowerCase() + '@example.com', saved.Email);
        }
    }

    /**
     * 権限がある場合も Sandbox 以外では開始と直接更新を拒否
     */
    @IsTest
    static void testExecute2() {
        System.runAs(testAdminUser) {
            Contact person = new Contact(LastName = 'テスト', Email = 'original@example.com');
            insert as user person;
            SandboxMaskingBatch batch = createBatch('Contact', false);
            Test.startTest();
            try {
                batch.start(null);
                Assert.fail();
            } catch (SandboxMaskingService.MaskingException e) {
                Assert.isTrue(e.getMessage().contains('Sandbox'));
            }
            try {
                batch.execute(null, new List<SObject>{ person });
                Assert.fail();
            } catch (SandboxMaskingService.MaskingException e) {
                List<Contact> queriedContactRows = [
                    SELECT Email
                    FROM Contact
                    WHERE Id = :person.Id
                    WITH USER_MODE
                ];
                Assert.areEqual(1, queriedContactRows.size());
                Contact queriedContact = queriedContactRows[0];
                Assert.areEqual('original@example.com', queriedContact.Email);
            }
            Test.stopTest();
        }
    }

    /**
     * 法人・個人の住所マスキングと地域情報の保持
     */
    @IsTest
    static void testExecute3() {
        System.runAs(testAdminUser) {
            assertPersonAccountColumns();
            Account business = createBusinessAccount();
            Account person = createPersonAccount();

            Test.startTest();
            SandboxMaskingBatch batch = createBatch('Account', true);
            List<SObject> scope = new List<SObject>();
            Database.QueryLocatorIterator records = batch.start(null).iterator();
            while (records.hasNext()) {
                scope.add(records.next());
            }
            batch.execute(null, scope);
            Integer statements = Limits.getDmlStatements();
            batch.execute(null, new List<SObject>());
            Assert.areEqual(statements, Limits.getDmlStatements());
            Test.stopTest();
            List<Account> savedRows = [
                SELECT
                    Name,
                    Phone,
                    Fax,
                    BillingStreet,
                    BillingState,
                    BillingCity,
                    BillingPostalCode,
                    ShippingStreet,
                    ShippingCity,
                    ShippingPostalCode
                FROM Account
                WHERE Id = :business.Id
                WITH USER_MODE
            ];
            Assert.areEqual(1, savedRows.size());
            Account saved = savedRows[0];
            Assert.areEqual('テスト' + business.Id, saved.Name);
            assertBusinessPhones(saved);
            Assert.areEqual('********', saved.BillingStreet);
            Assert.areEqual('********', saved.ShippingStreet);
            Assert.areEqual(business.BillingState, saved.BillingState);
            Assert.areEqual(business.BillingCity, saved.BillingCity);
            Assert.areEqual(business.BillingPostalCode, saved.BillingPostalCode);
            Assert.areEqual(business.ShippingCity, saved.ShippingCity);
            Assert.areEqual(business.ShippingPostalCode, saved.ShippingPostalCode);
            if (person != null) {
                assertPersonResult(person.Id);
            }
        }
    }

    /**
     * リードの置換と後続の ToDo・行動の更新
     */
    @IsTest
    static void testExecute4() {
        System.runAs(testAdminUser) {
            Lead sample = new Lead(
                LastName = '元の姓',
                FirstName = '元の名',
                Company = 'テスト会社',
                Street = '丸の内1丁目',
                City = '千代田区',
                PostalCode = '1000005',
                Phone = '03-5555-0001',
                Email = 'before@example.com'
            );
            insert as user sample;
            Task todo = new Task(Subject = '確認する', Description = '連絡内容');
            Event meeting = new Event(
                Subject = '打ち合わせ',
                Description = '会議内容',
                StartDateTime = System.now(),
                EndDateTime = System.now().addHours(1)
            );
            insert as user todo;
            insert as user meeting;
            Test.startTest();
            Database.executeBatch(createBatch('Lead', true), 200);
            Test.stopTest();
            List<Lead> savedRows = [
                SELECT LastName, FirstName, Email, Phone, Company, Street, City, PostalCode
                FROM Lead
                WHERE Id = :sample.Id
                WITH USER_MODE
            ];
            Assert.areEqual(1, savedRows.size());
            Lead saved = savedRows[0];
            Assert.areEqual(String.valueOf(sample.Id), saved.LastName);
            Assert.areEqual('********', saved.FirstName);
            Assert.areEqual(String.valueOf(sample.Id).toLowerCase() + '@example.com', saved.Email);
            Assert.areEqual('0005111222', saved.Phone);
            Assert.areEqual('********', saved.Street);
            Assert.areEqual(sample.City, saved.City);
            Assert.areEqual(sample.PostalCode, saved.PostalCode);
            Assert.areEqual('株式会社' + sample.Id, saved.Company);
            Assert.areEqual('********', [SELECT Description FROM Task WHERE Id = :todo.Id WITH USER_MODE].Description);
            Assert.areEqual(
                '********',
                [SELECT Description FROM Event WHERE Id = :meeting.Id WITH USER_MODE].Description
            );
            Id userId = UserInfo.getUserId();
            List<FeedItem> posts = [SELECT Body FROM FeedItem WHERE ParentId = :userId WITH USER_MODE];
            Assert.areEqual(1, posts.size());
            Assert.isTrue(posts[0].Body.contains('対象オブジェクト: Event'));
            Assert.isFalse(posts[0].Body.contains('before@example.com'));
        }
    }

    /**
     * 通常の受付で使うバッチは実際の組織区分を適用する
     */
    @IsTest
    static void testExecute5() {
        System.runAs(testAdminUser) {
            Account company = new Account(Name = '確認用取引先', Description = '確認用の説明');
            insert as user company;
            SandboxMaskingBatch batch = new SandboxMaskingBatch(new Map<String, List<String>>{
                'Account' => new List<String>{ 'Description' }
            });
            Test.startTest();
            try {
                Database.QueryLocatorIterator records = batch.start(null).iterator();
                Assert.isTrue(OrgEnvironment.isSandbox());
                batch.execute(null, new List<SObject>{ records.next() });
                Assert.areEqual(
                    '********',
                    [SELECT Description FROM Account WHERE Id = :company.Id WITH USER_MODE].Description
                );
            } catch (SandboxMaskingService.MaskingException e) {
                Assert.isFalse(OrgEnvironment.isSandbox());
                Assert.isTrue(e.getMessage().contains('Sandbox'));
                Assert.areEqual(
                    company.Description,
                    [SELECT Description FROM Account WHERE Id = :company.Id WITH USER_MODE].Description
                );
            }
            Test.stopTest();
        }
    }

    /**
     * 受付後に後続の対象項目が利用できなくなった場合、完了した段階だけを反映
     */
    @IsTest
    static void testExecute6() {
        System.runAs(testAdminUser) {
            SandboxMaskingServiceTest.useSandbox();
            Account company = new Account(Name = '最初の段階');
            Contact contact = new Contact(LastName = '次の段階');
            insert as user company;
            insert as user contact;
            SandboxMaskingBatch batch = new SandboxMaskingBatch(new Map<String, List<String>>{
                'Contact' => new List<String>{ 'RemovedAfterAcceptance__c' }
            });
            Test.startTest();
            Id jobId = Database.executeBatch(batch, 200);
            Test.stopTest();
            List<AsyncApexJob> jobs = selector.selectJobs(jobId);
            Assert.areEqual(1, jobs.size());
            Assert.areEqual(0, jobs[0].NumberOfErrors);
            Assert.areEqual(
                'テスト' + company.Id,
                [SELECT Name FROM Account WHERE Id = :company.Id WITH USER_MODE].Name
            );
            Assert.areEqual(
                contact.LastName,
                [SELECT LastName FROM Contact WHERE Id = :contact.Id WITH USER_MODE].LastName
            );
            Id userId = UserInfo.getUserId();
            List<FeedItem> partial = [SELECT Body FROM FeedItem WHERE ParentId = :userId WITH USER_MODE];
            Assert.areEqual(1, partial.size());
            Assert.isTrue(partial[0].Body.contains('後続バッチを登録できませんでした。'));
            Assert.areEqual(0, [
                SELECT COUNT()
                FROM AsyncApexJob
                WHERE ApexClass.Name = 'SandboxMaskingBatch' AND JobType = 'BatchApex' AND Id != :jobId
                WITH USER_MODE
            ]);
        }
    }

    /**
     * 実行者フィードへの投稿と投稿失敗の区別
     */
    @IsTest
    static void testNotifyUser() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Id userId = UserInfo.getUserId();
            SandboxMaskingBatch.notifyUser(userId, 'テスト実行結果');
            List<FeedItem> posts = [SELECT Body FROM FeedItem WHERE ParentId = :userId WITH USER_MODE];
            Assert.areEqual(1, posts.size());
            Assert.areEqual('Sandboxマスキング 実行結果\nテスト実行結果', posts[0].Body);
            try {
                SandboxMaskingBatch.notifyUser(null, 'テスト実行結果');
                Assert.fail();
            } catch (SandboxMaskingService.MaskingException e) {
                Assert.isTrue(e.getMessage().contains('Chatter投稿に失敗'));
            }
            Test.stopTest();
        }
    }

    /**
     * 削除済み対象の更新失敗後も同じスコープの正常なレコードを更新
     */
    @IsTest
    static void testExecute7() {
        System.runAs(testAdminUser) {
            List<Contact> records = new List<Contact>{ new Contact(LastName = '削除'), new Contact(LastName = '正常') };
            insert as user records;
            Contact removed = records[0];
            delete as user removed;
            Test.startTest();
            createBatch('Contact', true).execute(null, records);
            Id retained = records[1].Id;
            List<Contact> saved = [SELECT LastName FROM Contact WHERE Id = :retained WITH USER_MODE];
            Assert.areEqual(String.valueOf(records[1].Id), saved[0].LastName);
            Test.stopTest();
        }
    }

    /** 個人取引先の判定・地域情報に必要な照会項目 */
    private static void assertPersonAccountColumns() {
        Map<String, Schema.SObjectField> personFields = new Map<String, Schema.SObjectField>{
            'IsPersonAccount' => null,
            'PersonMailingState' => null,
            'BillingState' => Account.BillingState
        };
        Assert.areEqual(
            new Set<String>{ 'Id', 'IsPersonAccount' },
            SandboxMaskingBatch.getContextColumns(Account.SObjectType, personFields)
        );
    }

    /**
     * 法人取引先の電話番号の置換結果
     * @param saved 保存後の取引先
     */
    private static void assertBusinessPhones(Account saved) {
        Assert.areEqual(new Set<String>{ '0005111222', '0005111223' }, new Set<String>{ saved.Phone, saved.Fax });
    }

    /**
     * 実行ユーザーが利用可能な個人取引先レコードタイプの取得
     * @return 有効かつ利用可能なレコードタイプのID。該当なしの場合はnull
     */
    private static Id findPersonRecordType() {
        if (!SandboxMaskingStandardRules.usesPersonAccounts()) {
            return null;
        }
        Schema.DescribeSObjectResult info = Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED);
        List<RecordType> types = Database.query(
            'SELECT Id FROM RecordType WHERE SObjectType = \'Account\' AND IsPersonType = true AND IsActive = true WITH USER_MODE ORDER BY Id'
        );
        Map<Id, Schema.RecordTypeInfo> byId = info.getRecordTypeInfosById();
        for (RecordType candidate : types) {
            if (byId.get(candidate.Id)?.isAvailable() == true) {
                return candidate.Id;
            }
        }
        return null;
    }

    /**
     * 個人取引先のマスキング結果の確認
     * @param personId 検証対象の個人取引先ID
     */
    private static void assertPersonResult(Id personId) {
        SObject savedPerson = Database.queryWithBinds(
            'SELECT' +
                ' LastName' +
                ', FirstName' +
                ', PersonEmail' +
                ', PersonMailingStreet' +
                ', PersonMailingCity' +
                ', PersonOtherStreet' +
                ', PersonOtherPostalCode ' +
                'FROM' +
                ' Account ' +
                'WHERE' +
                ' Id=:personId',
            new Map<String, Object>{ 'personId' => personId },
            AccessLevel.USER_MODE
        )[0];
        Assert.areEqual(String.valueOf(personId), savedPerson.get('LastName'));
        Assert.areEqual('********', savedPerson.get('FirstName'));
        Assert.isNull(savedPerson.get('PersonEmail'));
        Assert.areEqual('********', savedPerson.get('PersonMailingStreet'));
        Assert.areEqual('********', savedPerson.get('PersonOtherStreet'));
        Assert.areEqual('千代田区', savedPerson.get('PersonMailingCity'));
        Assert.areEqual('1000005', savedPerson.get('PersonOtherPostalCode'));
        Assert.isFalse(createBatch('Contact', true).start(null).iterator().hasNext());
    }

    /**
     * 指定した組織区分で実行するバッチ
     * @param objectName 処理を開始する対象
     * @param sandbox 実行を検証する組織区分
     * @return 権限確認とマスキングを行うバッチ
     */
    private static SandboxMaskingBatch createBatch(String objectName, Boolean sandbox) {
        if (sandbox) {
            SandboxMaskingServiceTest.useSandbox();
        } else {
            SandboxMaskingServiceTest.useNonSandbox();
        }
        return new SandboxMaskingBatch(objectName, new Map<String, List<String>>());
    }

    /**
     * 住所と電話番号を持つ法人取引先を登録
     * @return マスキング前の法人取引先
     */
    private static Account createBusinessAccount() {
        Account business = new Account();
        business.Name = 'テスト商事';
        business.Phone = '03-5555-0002';
        business.Fax = '03-5555-0003';
        business.BillingStreet = '丸の内1丁目1番地 テストビル';
        business.BillingCity = '千代田区';
        business.BillingPostalCode = '1000005';
        business.ShippingStreet = '建物A';
        business.ShippingCity = '中央区';
        business.ShippingPostalCode = '1030001';
        // コード選択リストを使用する組織では有効な地域コードを組織側で管理する
        Map<String, Schema.SObjectField> fields = Account.SObjectType.getDescribe(
            SObjectDescribeOptions.DEFERRED
        ).fields.getMap();
        if (!fields.containsKey('BillingStateCode')) {
            business.BillingState = '大阪府';
        }
        insert as user business;
        return business;
    }

    /**
     * 個人取引先を利用できる場合に住所の異なる個人取引先を登録
     * @return マスキング前の個人取引先。対象のレコードタイプがない場合はnull
     */
    private static Account createPersonAccount() {
        Id personTypeId = findPersonRecordType();
        if (personTypeId == null) {
            return null;
        }
        Account person = new Account();
        person.put('RecordTypeId', personTypeId);
        person.put('LastName', 'テスト');
        person.put('FirstName', '名前');
        person.put('PersonMailingStreet', '丸の内1丁目');
        person.put('PersonMailingCity', '千代田区');
        person.put('PersonOtherStreet', '建物B');
        person.put('PersonOtherPostalCode', '1000005');
        insert as user person;
        return person;
    }

    /**
     * 更新不要な番号も消費し、次スコープと後続バッチで連番を継続
     */
    @IsTest
    static void testExecute8() {
        System.runAs(testAdminUser) {
            Account first = new Account(Name = '確認1', Phone = '0005111222');
            Account second = new Account(Name = '確認2', Phone = '元の番号');
            insert as user new List<Account>{ first, second };
            Contact person = new Contact(LastName = '確認', Fax = '元の番号');
            insert as user person;
            Test.startTest();
            SandboxMaskingBatch batch = createBatch('Account', true);
            batch.execute(null, new List<Account>{ new Account(Id = first.Id, Phone = first.Phone) });
            batch.execute(null, new List<Account>{ new Account(Id = second.Id, Phone = second.Phone) });
            SandboxMaskingBatch nextBatch = new SandboxMaskingBatch('Contact', batch);
            nextBatch.execute(null, new List<Contact>{ new Contact(Id = person.Id, Fax = person.Fax) });
            Test.stopTest();
            List<Account> accounts = [SELECT Phone FROM Account WHERE Id = :second.Id WITH USER_MODE];
            List<Contact> contacts = [SELECT Fax FROM Contact WHERE Id = :person.Id WITH USER_MODE];
            Assert.areEqual('0005111223', accounts[0].Phone);
            Assert.areEqual('0005111224', contacts[0].Fax);
        }
    }

    /** 終了処理の直接呼び出しでも後続登録と結果投稿を拒否 */
    @IsTest
    static void testFinish() {
        System.runAs(testAdminUser) {
            SandboxMaskingBatch batch = createBatch('Account', false);
            Test.startTest();
            Integer before = Limits.getDmlStatements();
            try {
                batch.finish(null);
                Assert.fail();
            } catch (SandboxMaskingService.MaskingException e) {
                Assert.isTrue(e.getMessage().contains('Sandbox'));
            }
            Assert.areEqual(before, Limits.getDmlStatements());
            Test.stopTest();
            Assert.areEqual(0, [
                SELECT COUNT()
                FROM AsyncApexJob
                WHERE ApexClass.Name = 'SandboxMaskingBatch' AND JobType = 'BatchApex'
            ]);
        }
    }
}