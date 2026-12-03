/**
 * Sandbox・スクラッチ組織のマスキングバッチテスト
 */
@IsTest
private class SandboxMaskingBatchTest {
    /**
     * 機能に同梱する権限セットをテスト内でのみ割り当て
     */
    private static void grantFeatureAccess() {
        if (!FeatureManagement.checkPermission('RunSandboxMasking')) {
            PermissionSet permission = [
                SELECT
                     Id
                FROM
                    PermissionSet
                WHERE
                    Name = 'LwcSandboxMasking'
                WITH SYSTEM_MODE
                LIMIT 1
            ];
            insert as system new PermissionSetAssignment(AssigneeId = UserInfo.getUserId(), PermissionSetId = permission.Id);
        }
    }

    /**
     * 組織と権限に応じたマスキング実行結果
     */
    @IsTest
    static void verifiesBatchBehavior() {
        grantFeatureAccess();
        System.runAs(new User(Id = UserInfo.getUserId())) {
            SandboxMaskingBatch batch = new SandboxMaskingBatch('Contact', new Map<String,SandboxMaskingBatchWrapper>());
            Contact person = new Contact(LastName='テスト', FirstName='名前', Phone='03-5555-0001', Email='original@example.com');
            insert as user person;
            if (!OrgEnvironment.isSandbox() || !FeatureManagement.checkPermission('RunSandboxMasking')) {
                try {
                    batch.execute(null, new List<SObject>{person});
                    Assert.fail('直接実行でも環境と権限が必要');
                } catch (SandboxMaskingService.MaskingException e) {
                    Contact queriedContact = [
                        SELECT
                             Email
                        FROM
                            Contact
                        WHERE
                            Id=: person.Id
                        WITH USER_MODE
                    ];
                    Assert.areEqual('original@example.com', queriedContact.Email);
                }
                return;
            }
            Test.startTest();
            Id jobId = Database.executeBatch(batch, 200);
            Test.stopTest();
            Assert.areEqual(0, new SandboxMaskingBatchSelector().getJob(jobId).NumberOfErrors);
            Contact saved = [
                SELECT
                     LastName
                    ,FirstName
                    ,Email
                    ,Phone
                FROM
                    Contact
                WHERE
                    Id=: person.Id
                WITH USER_MODE
            ];
            Assert.areEqual(String.valueOf(person.Id), saved.LastName);
            Assert.areEqual(18, saved.LastName.length());
            Assert.areEqual('********', saved.FirstName);
            Assert.isTrue(Pattern.matches('03[0-9]{8}', saved.Phone));
            Assert.areEqual(String.valueOf(person.Id).toLowerCase() + '@example.com', saved.Email);
        }
    }

    /**
     * 直接実行時の権限不足による更新拒否
     */
    @IsTest
    static void rejectsDirectUpdateWithoutAccess() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            if (FeatureManagement.checkPermission('RunSandboxMasking') && OrgEnvironment.isSandbox()) {
                return;
            }
            Contact person = new Contact(LastName = 'テスト', Email = 'original@example.com');
            insert as user person;
            SandboxMaskingBatch batch = new SandboxMaskingBatch('Contact', new Map<String,SandboxMaskingBatchWrapper>());
            try {
                batch.execute(null, new List<SObject>{person});
                Assert.fail('更新直前に拒否');
            } catch (SandboxMaskingService.MaskingException expected) {
                Contact queriedContact = [
                    SELECT
                         Email
                    FROM
                        Contact
                    WHERE
                        Id =: person.Id
                    WITH USER_MODE
                ];
                Assert.areEqual('original@example.com', queriedContact.Email);
            }
        }
    }

    /**
     * 法人・個人の住所マスキングと地域情報の保持
     */
    @IsTest
    static void preservesRegionalAddress() {
        grantFeatureAccess();
        System.runAs(new User(Id = UserInfo.getUserId())) {
            if (!OrgEnvironment.isSandbox()) {
                return;
            }
            Account business = new Account(Name='テスト商事', Phone='03-5555-0002', Fax='03-5555-0003', BillingStreet='丸の内1丁目1番地 テストビル',
                BillingCity='千代田区', BillingPostalCode='1000005', ShippingStreet='建物A',
                ShippingCity='中央区', ShippingPostalCode='1030001');
            // コード選択リストを使用する組織では有効な地域コードを組織側で管理する
            Map<String, Schema.SObjectField> fields = Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).fields.getMap();
            if (!fields.containsKey('BillingStateCode')) {
                business.BillingState = '大阪府';
            }
            insert as user business;
            List<Id> ids = new List<Id>{business.Id};
            Id personTypeId = findPersonRecordType();
            if (personTypeId != null) {
                Account person = new Account();
                person.put('RecordTypeId', personTypeId);
                person.put('LastName', 'テスト');
                person.put('FirstName', '名前');
                person.put('PersonMailingStreet', '丸の内1丁目');
                person.put('PersonMailingCity', '千代田区');
                person.put('PersonOtherStreet', '建物B');
                person.put('PersonOtherPostalCode', '1000005');
                insert as user person;
                ids.add(person.Id);
            }
            SandboxMaskingBatch batch = new SandboxMaskingBatch();
            List<SObject> scope = new List<SObject>();
            Database.QueryLocatorIterator records = batch.start(null).iterator();
            while (records.hasNext()) {
                scope.add(records.next());
            }
            batch.execute(null, scope);
            Account saved = [
                SELECT
                     Name
                    ,Phone
                    ,Fax
                    ,BillingStreet
                    ,BillingState
                    ,BillingCity
                    ,BillingPostalCode
                    ,ShippingStreet
                    ,ShippingCity
                    ,ShippingPostalCode
                FROM
                    Account
                WHERE
                    Id=: business.Id
                WITH USER_MODE
            ];
            Assert.areEqual('テスト' + business.Id, saved.Name);
            assertBusinessPhones(saved);
            Assert.areEqual('********', saved.BillingStreet);
            Assert.areEqual('********', saved.ShippingStreet);
            Assert.areEqual(business.BillingState, saved.BillingState);
            Assert.areEqual(business.BillingCity, saved.BillingCity);
            Assert.areEqual(business.BillingPostalCode, saved.BillingPostalCode);
            Assert.areEqual(business.ShippingCity, saved.ShippingCity);
            Assert.areEqual(business.ShippingPostalCode, saved.ShippingPostalCode);
            if (ids.size() > 1) {
                assertPersonResult(ids[1]);
            }
        }
    }
    /**
     * 法人取引先の電話番号の置換結果
     * @param saved 保存後の取引先
     */
    private static void assertBusinessPhones(Account saved) {
        String prefix = saved.BillingState == '大阪府' ? '06' : '03';
        Assert.isTrue(Pattern.matches(prefix + '[0-9]{8}', saved.Phone), '請求先の地域に合わせて採番する。');
        Assert.isTrue(Pattern.matches(prefix + '[0-9]{8}', saved.Fax), 'FAX も同じ局番を使う。');
        Assert.areNotEqual(saved.Phone, saved.Fax, '同じレコードでも入力済み項目ごとに採番する。');
    }

    /**
     * 個人取引先レコードタイプの取得
     * @return 個人取引先レコードタイプ
     */
    private static Id findPersonRecordType() {
        if (!new SandboxMaskingService().hasPersonAccounts()) {
            return null;
        }
        // IsPersonType は個人取引先が有効な組織だけで照会
        List<RecordType> types = Database.queryWithBinds(
            'SELECT' +
            ' Id ' +
            'FROM' +
            ' RecordType ' +
            'WHERE' +
            ' SObjectType = :objectName ' +
            'AND' +
            ' IsPersonType = true ' +
            'AND' +
            ' IsActive = true ' +
            'LIMIT 1',
            new Map<String,Object>{'objectName' => 'Account'}, AccessLevel.USER_MODE);
        Assert.isFalse(types.isEmpty(), '個人取引先有効組織では個人レコードを検証する');
        return types[0].Id;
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
            new Map<String,Object>{'personId'=>personId}, AccessLevel.USER_MODE)[0];
        Assert.areEqual(String.valueOf(personId), savedPerson.get('LastName'));
        Assert.areEqual('********', savedPerson.get('FirstName'));
        Assert.isNull(savedPerson.get('PersonEmail'));
        Assert.areEqual('********', savedPerson.get('PersonMailingStreet'));
        Assert.areEqual('********', savedPerson.get('PersonOtherStreet'));
        Assert.areEqual('千代田区', savedPerson.get('PersonMailingCity'));
        Assert.areEqual('1000005', savedPerson.get('PersonOtherPostalCode'));
        Assert.areEqual(0, SandboxMaskingController.preview().get('Contact'));
    }

    /**
     * リードの会社名・氏名・番地・電話・メールの置換
     */
    @IsTest
    static void masksLeadInFinalStage() {
        grantFeatureAccess();
        System.runAs(new User(Id = UserInfo.getUserId())) {
            if (!OrgEnvironment.isSandbox()) {
                return;
            }
            Lead sample = new Lead(LastName='元の姓', FirstName='元の名', Company='テスト会社',
                Street='丸の内1丁目', City='千代田区', PostalCode='1000005', Phone='03-5555-0001', Email='before@example.com');
            insert as user sample;
            Test.startTest();
            Database.executeBatch(new SandboxMaskingBatch('Lead', new Map<String,SandboxMaskingBatchWrapper>()), 200);
            Test.stopTest();
            Lead saved = [
                SELECT
                     LastName
                    ,FirstName
                    ,Email
                    ,Phone
                    ,Company
                    ,Street
                    ,City
                    ,PostalCode
                FROM
                    Lead
                WHERE
                    Id=: sample.Id
                WITH USER_MODE
            ];
            Assert.areEqual(String.valueOf(sample.Id), saved.LastName);
            Assert.areEqual('********', saved.FirstName);
            Assert.areEqual(String.valueOf(sample.Id).toLowerCase() + '@example.com', saved.Email);
            Assert.isTrue(Pattern.matches('03[0-9]{8}', saved.Phone));
            Assert.areEqual('********', saved.Street);
            Assert.areEqual(sample.City, saved.City);
            Assert.areEqual(sample.PostalCode, saved.PostalCode);
            Assert.areEqual('株式会社' + sample.Id, saved.Company);
        }
    }
}