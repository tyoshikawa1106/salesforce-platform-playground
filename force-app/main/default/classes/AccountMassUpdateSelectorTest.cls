/**
 * 取引先一括更新画面
 */
@IsTest
private with sharing class AccountMassUpdateSelectorTest {

    private static AccountMassUpdateSelector selector = new AccountMassUpdateSelector();
    private static AccountMassUpdateService service = new AccountMassUpdateService();

    private static User testUser = new User(Id = UserInfo.getUserId());

    /**
     * 作成日時が同じ行を重複せずページ取得
     */
    @IsTest
    static void testSearchAccounts1() {

        System.runAs(testUser) {
            List<Account> records = new List<Account>{
                new Account(Name = '境界検索A'), new Account(Name = '境界検索B'),
                new Account(Name = '境界検索C')
            };
            insert records;
            Datetime created = Datetime.newInstance(2026, 9, 24, 12, 0, 0);
            for (Account record : records) {
                Test.setCreatedDate(record.Id, created);
            }

            AccountMassUpdateWrapper searchRequest1 = new AccountMassUpdateWrapper();
            searchRequest1.searchTerm = '境界検索';
            searchRequest1.startDate = Date.newInstance(2026, 9, 24);
            searchRequest1.endDate = Date.newInstance(2026, 9, 24);
            searchRequest1.afterCreated = null;
            searchRequest1.afterId = null;
            AccountMassUpdateWrapper query = service.prepareSearch(searchRequest1);
            Test.startTest();
            List<Account> first = selector.searchAccounts(query);
            AccountMassUpdateWrapper searchRequest2 = new AccountMassUpdateWrapper();
            searchRequest2.searchTerm = '境界検索';
            searchRequest2.startDate = null;
            searchRequest2.endDate = null;
            searchRequest2.afterCreated = first[1].CreatedDate;
            searchRequest2.afterId = first[1].Id;
            AccountMassUpdateWrapper nextQuery = service.prepareSearch(searchRequest2);
            List<Account> second = selector.searchAccounts(nextQuery);
            // 先頭に別の行があっても、指定した元のページだけを再取得する
            searchRequest1.pageIds = new List<Id>{ first[1].Id, first[2].Id };
            AccountMassUpdateWrapper refreshQuery = service.prepareSearch(searchRequest1);
            List<Account> refreshed = selector.searchAccounts(refreshQuery);
            Assert.areEqual(2, refreshed.size(), '追加行を含めない');
            Assert.areEqual(first[2].Id, refreshed[1].Id, '元の末尾行を維持する');
            Test.stopTest();
            Assert.areEqual(3, first.size(), '一致する全行を取得');
            Assert.areEqual(1, second.size(), '指定した境界の次から取得');
            Set<Id> seen = new Set<Id>();
            for (Integer position = 0; position < 2; position++) {
                seen.add(first[position].Id);
            }
            for (Account record : second) {
                Assert.isFalse(seen.contains(record.Id), '同一日時でも重複しない');
            }
        }
    }

    /**
     * 検索の制御文字をエスケープし空IDを短絡
     */
    @IsTest
    static void testLockAccounts1() {
        System.runAs(testUser) {
            insert new Account(Name = '法人_100%');
            insert new Account(Name = '法人A100X');
            AccountMassUpdateWrapper searchRequest3 = new AccountMassUpdateWrapper();
            searchRequest3.searchTerm = '_100%';
            searchRequest3.startDate = null;
            searchRequest3.endDate = null;
            searchRequest3.afterCreated = null;
            searchRequest3.afterId = null;
            AccountMassUpdateWrapper query = service.prepareSearch(searchRequest3);

            Test.startTest();
            Integer beforeQueries = Limits.getQueries();
            List<Account> empty = selector.lockAccounts(new Set<Id>(), query);
            Assert.areEqual(beforeQueries, Limits.getQueries(), '空IDでクエリしない');
            List<Account> result = selector.searchAccounts(query);
            List<Account> locked = selector.lockAccounts(new Set<Id>{ result[0].Id }, query);
            Assert.areEqual(1, locked.size(), '指定した法人だけをロック');
            Assert.areEqual(result[0].Id, locked[0].Id, 'ロックした対象IDを維持');
            Test.stopTest();
            Assert.isTrue(empty.isEmpty(), '空IDは空結果');
        }
    }

    /**
     * 検索の制御文字をエスケープし空IDを短絡
     */
    @IsTest
    static void testSearchAccounts2() {
        System.runAs(testUser) {
            insert new Account(Name = '法人_100%');
            insert new Account(Name = '法人A100X');
            AccountMassUpdateWrapper searchRequest3 = new AccountMassUpdateWrapper();
            searchRequest3.searchTerm = '_100%';
            searchRequest3.startDate = null;
            searchRequest3.endDate = null;
            searchRequest3.afterCreated = null;
            searchRequest3.afterId = null;
            AccountMassUpdateWrapper query = service.prepareSearch(searchRequest3);

            Test.startTest();
            List<Account> result = selector.searchAccounts(query);
            Test.stopTest();
            Assert.areEqual(1, result.size(), 'ワイルドカードを通常文字として扱う');
        }
    }

    /**
     * 個人取引先を検索とロックから除外
     */
    @IsTest
    static void testSearchAccounts3() {

        System.runAs(testUser) {
            List<RecordType> personTypes = personAccountTypes();
            // 個人取引先未有効の組織では法人検索の分岐を確認
            if (personTypes.isEmpty()) {
                Test.startTest();
                AccountMassUpdateWrapper searchRequest4 = new AccountMassUpdateWrapper();
                searchRequest4.searchTerm = '';
                searchRequest4.startDate = null;
                searchRequest4.endDate = null;
                searchRequest4.afterCreated = null;
                searchRequest4.afterId = null;
                AccountMassUpdateWrapper query = service.prepareSearch(searchRequest4);
                List<Account> result = selector.searchAccounts(query);
                Test.stopTest();
                Assert.isTrue(result.isEmpty(), '未有効組織でも検索可能');
                return;
            }
            createPersonAndBusiness(personTypes[0].Id);
            AccountMassUpdateWrapper searchRequest5 = new AccountMassUpdateWrapper();
            searchRequest5.searchTerm = '';
            searchRequest5.startDate = null;
            searchRequest5.endDate = null;
            searchRequest5.afterCreated = null;
            searchRequest5.afterId = null;
            AccountMassUpdateWrapper query = service.prepareSearch(searchRequest5);
            Test.startTest();
            List<Account> result = selector.searchAccounts(query);
            Test.stopTest();
            Assert.areEqual(1, result.size(), '個人を検索対象から除外');
        }
    }

    /**
     * 機能判定値に応じてレコードタイプと個人取引先の条件を生成
     */
    @IsTest
    static void testCreateSearchQuery() {
        System.runAs(testUser) {
            AccountMassUpdateWrapper request = new AccountMassUpdateWrapper();
            request.recordTypesEnabled = true;
            request.personAccountsEnabled = true;
            Test.startTest();
            String search = selector.createSearchQuery(request).query;
            Test.stopTest();
            Assert.isTrue(search.contains(', RecordTypeId'), '有効時だけレコードタイプを取得');
            Assert.isTrue(search.contains('AND' +
                ' IsPersonAccount = false'), '検索から個人取引先を除外');
        }
    }

    /**
     * 機能判定値に応じてレコードタイプと個人取引先の条件を生成
     */
    @IsTest
    static void testCreateLockQuery() {
        System.runAs(testUser) {
            AccountMassUpdateWrapper request = new AccountMassUpdateWrapper();
            request.recordTypesEnabled = true;
            request.personAccountsEnabled = true;
            Test.startTest();
            String locking = selector.createLockQuery(request);
            Test.stopTest();
            Assert.isTrue(locking.contains('AND' +
                ' IsPersonAccount = false ' +
                'FOR UPDATE'), 'ロック時も法人だけを対象にする');
        }
    }

    /**
     * 個人取引先の利用可否を確認
     * @return 個人取引先の登録に使用できるレコードタイプ
     */
    private static List<RecordType> personAccountTypes() {
        List<RecordType> personTypes = new List<RecordType>();
        if (Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).fields.getMap().containsKey('IsPersonAccount')) {
            personTypes = Database.query('SELECT' +
                ' Id ' +
                'FROM' +
                ' RecordType ' +
                'WHERE' +
                ' SObjectType = \'Account\' ' +
                'AND' +
                ' IsPersonType = true ' +
                'LIMIT 1');
        }
        return personTypes;
    }

    /**
     * 個人・法人を一件ずつ登録
     * @param recordTypeId 個人取引先のレコードタイプID
     * @return 個人・法人の順に並べた登録済み取引先
     */
    private static List<Account> createPersonAndBusiness(Id recordTypeId) {
        Account person = new Account();
        person.put('RecordTypeId', recordTypeId);
        person.put('LastName', '個人除外テスト');
        insert person;
        Account business = new Account(Name = '法人対象');
        insert business;
        return new List<Account>{person, business};
    }

    /**
     * 個人取引先を混在させた ID 指定でも法人だけをロック
     */
    @IsTest
    static void testLockAccounts2() {
        System.runAs(testUser) {
            List<RecordType> types = personAccountTypes();
            if (types.isEmpty()) {
                return;
            }
            List<Account> records = createPersonAndBusiness(types[0].Id);
            AccountMassUpdateWrapper query = service.prepareSearch(new AccountMassUpdateWrapper());
            Test.startTest();
            List<Account> locked = selector.lockAccounts(new Map<Id, Account>(records).keySet(), query);
            Test.stopTest();
            Assert.areEqual(1, locked.size(), '個人IDの改ざんを拒否');
            Assert.areEqual(records[1].Id, locked[0].Id, '更新時にも法人だけを取得');
        }
    }
}