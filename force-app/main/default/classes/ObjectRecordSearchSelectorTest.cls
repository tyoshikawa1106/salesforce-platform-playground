/**
 * 汎用レコード検索画面
 */
@IsTest
private with sharing class ObjectRecordSearchSelectorTest {
    private static ObjectRecordSearchSelector selector = new ObjectRecordSearchSelector();
    private static ObjectRecordSearchService service = new ObjectRecordSearchService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 通常の取引先責任者と個人取引先の連動レコードが混在する場合の削除対象
     */
    @IsTest
    static void testGetRecordsById4() {
        System.runAs(testAdminUser) {
            Contact regular = new Contact(LastName = '通常');
            insert regular;
            Set<Id> ids = new Set<Id>{ regular.Id };
            // 未有効の組織でも通常の取引先責任者が削除対象になることを検証
            if (
                Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED)
                    .fields.getMap()
                    .containsKey('IsPersonAccount')
            ) {
                List<RecordType> types = Database.query(
                    'SELECT Id FROM RecordType WHERE SObjectType = \'Account\' AND IsPersonType = true AND IsActive = true LIMIT 1',
                    AccessLevel.USER_MODE
                );
                if (!types.isEmpty()) {
                    Account person = new Account(RecordTypeId = types[0].Id);
                    person.put('LastName', '個人');
                    insert person;
                    Contact linked = [SELECT Id FROM Contact WHERE AccountId = :person.Id WITH USER_MODE LIMIT 1];
                    ids.add(linked.Id);
                }
            }
            Test.startTest();
            List<SObject> records = selector.getRecordsById('Contact', ids);
            Test.stopTest();
            Assert.areEqual(new List<Id>{ regular.Id }, recordIds(records));
        }
    }

    /**
     * 名称条件をbindして標準カーソルから取得
     */
    @IsTest
    static void testSearchRecords1() {
        System.runAs(testAdminUser) {
            insert new List<Account>{ new Account(Name = 'Selector Alpha'), new Account(Name = 'Selector Beta') };
            Test.startTest();
            ObjectRecordSearchQueryPlan.SearchQueryRequest request = createSearchRequest(' Selector Alpha ');
            Database.PaginationCursor cursor = selector.createPaginationCursor(request);
            request.paginationCursor = cursor;
            Database.CursorFetchResult fetched = selector.searchRecords(request);
            ObjectRecordSearchResultWrapper page = service.createSearchResult(request, fetched);
            Assert.areEqual(cursor, request.paginationCursor);
            Test.stopTest();
            Assert.areEqual(1, page.records.size());
            Assert.areEqual('Selector Alpha', page.records[0].name);
            Assert.isFalse(page.hasNextPage);
        }
    }

    /**
     * 対象なしの検索結果を空ページとして返却
     */
    @IsTest
    static void testSearchRecords2() {
        System.runAs(testAdminUser) {
            insert new Account(Name = '検索に一致しない取引先');
            Test.startTest();
            ObjectRecordSearchQueryPlan.SearchQueryRequest request = createSearchRequest('No matching records');
            request.paginationCursor = selector.createPaginationCursor(request);
            Database.CursorFetchResult fetched = selector.searchRecords(request);
            ObjectRecordSearchResultWrapper page = service.createSearchResult(request, fetched);
            Test.stopTest();
            Assert.areEqual(0, page.records.size());
            Assert.isFalse(page.hasNextPage);
        }
    }

    /**
     * 指定 ID を bind 値にして一致レコードを取得
     */
    @IsTest
    static void testGetRecordsById1() {
        Account target = new Account(Name = '取得対象');
        List<SObject> records;
        System.runAs(testAdminUser) {
            insert new List<Account>{ target, new Account(Name = '取得対象外') };
            Test.startTest();

            records = selector.getRecordsById('Account', new Set<Id>{ target.Id });

            Test.stopTest();
        }
        Assert.areEqual(1, records.size());
        Assert.areEqual(target.Id, (Id) records[0].get('Id'));
    }

    /**
     * IDの未指定・空集合と未対応オブジェクトの扱いを確認
     */
    @IsTest
    static void testGetRecordsById2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // ID が null の場合は空リストを返却
            List<SObject> missingRecords;

            missingRecords = selector.getRecordsById('Account', null);

            Assert.areEqual(0, missingRecords.size());

            // ID が空の場合は空リストを返却
            List<SObject> emptyRecords;

            emptyRecords = selector.getRecordsById('Account', new Set<Id>());

            Assert.areEqual(0, emptyRecords.size());

            // 未対応オブジェクトは ID 未指定でも拒否
            try {
                selector.getRecordsById('UnknownObject__c', new Set<Id>());
                Assert.fail();
            } catch (IllegalArgumentException e) {
                Assert.isTrue(e.getMessage().contains('許可されていない'));
            }
            Test.stopTest();
        }
    }

    /**
     * 対象外オブジェクトの ID の除外
     */
    @IsTest
    static void testGetRecordsById3() {
        Id nonAccountId = UserInfo.getUserId();
        List<SObject> records;
        System.runAs(testAdminUser) {
            insert new Account(Name = '対象外IDでは取得しない取引先');
            Test.startTest();

            records = selector.getRecordsById('Account', new Set<Id>{ nonAccountId });

            Test.stopTest();
        }
        Assert.areEqual(0, records.size());
    }

    /**
     * 継続ページでのカーソル欠落の拒否
     */
    @IsTest
    static void testSearchRecords3() {
        System.runAs(testAdminUser) {
            Test.startTest();
            ObjectRecordSearchRequestWrapper input = new ObjectRecordSearchRequestWrapper();
            input.metricKey = 'accounts';
            ObjectRecordSearchService.SearchContextResult context = service.resolveSearchContext(input.metricKey);
            ObjectRecordSearchSortSupport.SortSpec sortSpec = ObjectRecordSearchSortSupport.createSortSpec(
                context.context,
                input
            );
            ObjectRecordSearchService.SearchQueryRequestResult prepared = service.createSearchQueryRequest(
                context.context,
                input,
                sortSpec
            );
            try {
                selector.searchRecords(prepared.searchQueryRequest);
                Assert.fail();
            } catch (IllegalArgumentException e) {
                Assert.isTrue(e.getMessage().contains('カーソル'));
            }
            Test.stopTest();
        }
    }

    /**
     * 選択リストの設定順と同値内のID順を取得
     */
    @IsTest
    static void testSearchRecords4() {
        System.runAs(testAdminUser) {
            insert new List<Opportunity>{
                new Opportunity(Name = '順序A', StageName = 'Prospecting', CloseDate = Date.today()),
                new Opportunity(Name = '順序B', StageName = 'Needs Analysis', CloseDate = Date.today()),
                new Opportunity(Name = '順序C', StageName = 'Prospecting', CloseDate = Date.today())
            };
            List<Opportunity> ascending = [
                SELECT Id
                FROM Opportunity
                ORDER BY StageName ASC NULLS LAST, Id ASC
            ];
            List<Opportunity> descending = [
                SELECT Id
                FROM Opportunity
                ORDER BY StageName DESC NULLS LAST, Id ASC
            ];
            Test.startTest();
            Assert.areEqual(recordIds(ascending), readSortedIds('opportunities', 'StageName', 'asc'));
            Assert.areEqual(recordIds(descending), readSortedIds('opportunities', 'StageName', 'desc'));
            Test.stopTest();
        }
    }

    /**
     * Booleanの両値を指定方向で取得
     */
    @IsTest
    static void testSearchRecords5() {
        System.runAs(testAdminUser) {
            insert new List<Product2>{
                new Product2(Name = '有効A', IsActive = true),
                new Product2(Name = '無効', IsActive = false),
                new Product2(Name = '有効B', IsActive = true)
            };
            List<Product2> ascending = [
                SELECT Id
                FROM Product2
                ORDER BY IsActive ASC NULLS LAST, Id ASC
            ];
            List<Product2> descending = [
                SELECT Id
                FROM Product2
                ORDER BY IsActive DESC NULLS LAST, Id ASC
            ];
            Test.startTest();
            Assert.areEqual(recordIds(ascending), readSortedIds('products', 'IsActive', 'asc'));
            Assert.areEqual(recordIds(descending), readSortedIds('products', 'IsActive', 'desc'));
            Test.stopTest();
        }
    }

    /**
     * nullの選択値を末尾に置き同値内のID順を維持
     */
    @IsTest
    static void testSearchRecords6() {
        System.runAs(testAdminUser) {
            insert new List<Account>{
                new Account(Name = '設定済みA', Industry = 'Retail'),
                new Account(Name = '設定済みB', Industry = 'Retail'),
                new Account(Name = '未設定A'),
                new Account(Name = '未設定B')
            };
            List<Account> expected = [
                SELECT Id
                FROM Account
                ORDER BY Industry ASC NULLS LAST, Id ASC
            ];
            Test.startTest();
            Assert.areEqual(recordIds(expected), readSortedIds('accounts', 'Industry', 'asc'));
            Test.stopTest();
        }
    }

    /**
     * 標準カーソルの新規作成と継続取得
     */
    @IsTest
    static void testCreatePaginationCursor() {
        System.runAs(testAdminUser) {
            ObjectRecordSearchQueryPlan.SearchQueryRequest request = createSearchRequest('Selector Alpha');
            Test.startTest();
            Database.PaginationCursor cursor = selector.createPaginationCursor(request);
            Assert.isNull(request.paginationCursor);
            request.paginationCursor = cursor;
            Database.PaginationCursor reused = selector.createPaginationCursor(request);
            Assert.areEqual(cursor, reused);
            Test.stopTest();
        }
    }

    /**
     * 検索順に並んだIDの取得
     * @param key 対象データを識別するキー
     * @param field 判定対象の項目
     * @param direction 並べ替え方向
     * @return 検索順に並んだID
     */
    private static List<Id> readSortedIds(String key, String field, String direction) {
        ObjectRecordSearchRequestWrapper input = new ObjectRecordSearchRequestWrapper();
        input.metricKey = key;
        input.sortBy = field;
        input.sortDirection = direction;
        ObjectRecordSearchContext context = service.resolveSearchContext(key).context;
        ObjectRecordSearchSortSupport.SortSpec sortSpec = ObjectRecordSearchSortSupport.createSortSpec(context, input);
        ObjectRecordSearchQueryPlan.SearchQueryRequest request = service.createSearchQueryRequest(
            context,
            input,
            sortSpec
        ).searchQueryRequest;
        request.paginationCursor = selector.createPaginationCursor(request);
        Database.CursorFetchResult fetched = selector.searchRecords(request);
        return recordIds(fetched.getRecords());
    }

    /**
     * 検索結果のレコードID一覧
     * @param records 入力レコード一覧
     * @return 検索結果のレコードID一覧
     */
    private static List<Id> recordIds(List<SObject> records) {
        List<Id> ids = new List<Id>();
        for (SObject record : records) {
            ids.add(record.Id);
        }
        return ids;
    }

    /**
     * 検索語ごとの確認に共通する標準検索要求を生成
     * @param searchTerm 各テストが確認する検索語
     * @return 対象・ソート条件を解決済みの要求
     */
    private static ObjectRecordSearchQueryPlan.SearchQueryRequest createSearchRequest(String searchTerm) {
        ObjectRecordSearchRequestWrapper input = new ObjectRecordSearchRequestWrapper();
        input.metricKey = 'accounts';
        input.searchTerm = searchTerm;
        ObjectRecordSearchService.SearchContextResult context = service.resolveSearchContext(input.metricKey);
        ObjectRecordSearchSortSupport.SortSpec sortSpec = ObjectRecordSearchSortSupport.createSortSpec(
            context.context,
            input
        );
        ObjectRecordSearchService.SearchQueryRequestResult prepared = service.createSearchQueryRequest(
            context.context,
            input,
            sortSpec
        );
        return prepared.searchQueryRequest;
    }
}