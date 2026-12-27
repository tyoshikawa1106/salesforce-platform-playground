/**
 * 汎用レコード検索画面
 */
@IsTest
private with sharing class ObjectRecordSearchControllerTest {
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * Name 項目の検索語でレコード一覧を返却
     */
    @IsTest
    static void testSearchRecords1() {
        ObjectRecordSearchRequestWrapper request = createSearchRequest('accounts', 'Alpha');
        request.pageNumber = 1;
        ObjectRecordSearchResultWrapper result;
        System.runAs(testAdminUser) {
            insert new List<Account>{
                new Account(
                    Name = '検索対象 Alpha',
                    Industry = 'Technology',
                    Type = 'Prospect',
                    BillingState = '東京都',
                    BillingCity = '千代田区'
                ),
                new Account(Name = '検索対象 Beta')
            };
            Test.startTest();

            result = ObjectRecordSearchController.searchRecords(request);

            Test.stopTest();
        }
        // 検索結果とともに画面へ返す設定を検証
        ObjectRecordSearchConfigWrapper config = result.config;
        Assert.areEqual('accounts', config.metricKey);
        Assert.areEqual('Account', config.objectApiName);
        Assert.areEqual('Name', config.nameFieldApiName);
        Assert.isTrue(config.createable);
        Assert.isTrue(config.updateable);
        Assert.isTrue(config.displayFields.size() > 0);
        Map<String, ObjectRecordSearchFieldWrapper> displayFieldsByApiName =
            new Map<String, ObjectRecordSearchFieldWrapper>();
        for (ObjectRecordSearchFieldWrapper displayField : config.displayFields) {
            displayFieldsByApiName.put(displayField.apiName, displayField);
        }
        Assert.isTrue(displayFieldsByApiName.containsKey('AccountNumber'));
        Assert.isTrue(displayFieldsByApiName.containsKey('Industry'));
        Assert.isTrue(displayFieldsByApiName.containsKey('BillingState'));
        Assert.isTrue(displayFieldsByApiName.containsKey('BillingCity'));
        Assert.isFalse(displayFieldsByApiName.containsKey('BillingCountry'));
        Assert.areEqual('text', displayFieldsByApiName.get('Industry').dataType);
        Assert.areEqual('phone', displayFieldsByApiName.get('Phone').dataType);
        Assert.areEqual('url', displayFieldsByApiName.get('Website').dataType);

        Assert.areEqual(1, result.records.size());
        Assert.areEqual('検索対象 Alpha', result.records[0].name);
        Assert.isTrue(result.records[0].recordUrl.contains('/lightning/r/Account/'));
        Assert.areEqual('Technology', result.records[0].fieldValues.get('Industry'));
        Assert.areEqual('Prospect', result.records[0].fieldValues.get('Type'));
        Assert.areEqual('東京都', result.records[0].fieldValues.get('BillingState'));
        Assert.areEqual('千代田区', result.records[0].fieldValues.get('BillingCity'));
    }

    /**
     * 検索語なしでも初期表示用レコード一覧を返却
     */
    @IsTest
    static void testSearchRecords2() {
        ObjectRecordSearchRequestWrapper request = createSearchRequest('accounts', ' ');
        ObjectRecordSearchResultWrapper result;
        System.runAs(testAdminUser) {
            insert new List<Account>{ new Account(Name = '検索対象 Alpha'), new Account(Name = '検索対象 Beta') };
            Test.startTest();

            result = ObjectRecordSearchController.searchRecords(request);

            Test.stopTest();
        }
        Assert.areEqual(2, result.records.size());
        Assert.areEqual(50, result.pageSize);
        Assert.areEqual(1, result.pageNumber);
    }

    /**
     * 削除IDの欠落と未対応キーへの応答を確認
     */
    @IsTest
    static void testDeleteRecords1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 削除 ID が null の場合は空の削除結果を返却
            ObjectRecordSearchDeleteWrapper result;

            result = ObjectRecordSearchController.deleteRecords('accounts', null);

            Assert.areEqual(0, result.requestedCount);
            Assert.areEqual(0, result.deletedCount);
            Assert.areEqual(0, result.errors.size());

            // 削除の未対応メトリクスはカード選択用メッセージへ変換
            String errorMessage;

            errorMessage = getDeleteErrorMessage('unknown');

            Assert.areEqual('このカードのレコード一覧は表示できません。別のカードを選択してください。', errorMessage);
            Test.stopTest();
        }
    }

    /**
     * 未対応キーと不正なページ位置を画面用エラーへ変換
     */
    @IsTest
    static void testSearchRecords3() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 未対応メトリクスキーは画面向けエラーへ変換
            ObjectRecordSearchRequestWrapper unsupportedRequest = createSearchRequest('unknown', null);
            unsupportedRequest.pageNumber = 1;

            try {
                ObjectRecordSearchController.searchRecords(unsupportedRequest);
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.areEqual(
                    'このカードのレコード一覧は表示できません。別のカードを選択してください。',
                    e.getMessage()
                );
            }

            // 不正なページ取得位置は画面向けエラーへ変換
            ObjectRecordSearchRequestWrapper invalidRequest = createSearchRequest('accounts', null);
            invalidRequest.startIndex = -1;

            try {
                ObjectRecordSearchController.searchRecords(invalidRequest);
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('一覧を更新'));
            }
            Test.stopTest();
        }
    }

    /**
     * 指定されたレコードを削除して結果を返却
     */
    @IsTest
    static void testDeleteRecords2() {
        Account target = new Account(Name = '削除対象 Gamma');
        ObjectRecordSearchDeleteWrapper result;
        System.runAs(testAdminUser) {
            insert new List<Account>{ target, new Account(Name = '削除対象外') };
            Test.startTest();

            result = ObjectRecordSearchController.deleteRecords('accounts', new List<Id>{ target.Id });

            Test.stopTest();
            Integer accountCount = [
                SELECT COUNT()
                FROM Account
                WHERE Name = '削除対象外'
            ];
            Assert.areEqual(1, accountCount);
        }
        Assert.areEqual(1, result.requestedCount);
        Assert.areEqual(1, result.deletedCount);
        Assert.areEqual(0, result.errors.size());
        Integer remainingAccountCount = [
            SELECT COUNT()
            FROM Account
            WHERE Id = :target.Id AND IsDeleted = FALSE
            ALL ROWS
        ];
        Assert.areEqual(0, remainingAccountCount);
    }

    /**
     * 重複した削除IDを未処理エラーとして返却
     */
    @IsTest
    static void testDeleteRecords3() {
        Account target = new Account(Name = '削除対象 Gamma');
        ObjectRecordSearchDeleteWrapper result;
        System.runAs(testAdminUser) {
            insert target;
            Test.startTest();

            result = ObjectRecordSearchController.deleteRecords('accounts', new List<Id>{ target.Id, target.Id });

            Test.stopTest();
        }
        Assert.areEqual(2, result.requestedCount);
        Assert.areEqual(1, result.deletedCount);
        Assert.areEqual(1, result.errors.size());
    }

    /**
     * 検索フローのページ継続と同じカーソルでの前ページ復帰
     */
    @IsTest
    static void testSearchRecordsForRequest1() {
        System.runAs(testAdminUser) {
            // 同じ検索フローに取得件数2を渡し、3件で継続と復帰を確認
            List<Account> accounts = new List<Account>();
            for (Integer index = 0; index < 3; index++) {
                accounts.add(new Account(Name = 'Pagination ' + index));
            }
            insert accounts;
            Test.startTest();
            ObjectRecordSearchRequestWrapper request = new ObjectRecordSearchRequestWrapper();
            request.metricKey = 'accounts';
            request.searchTerm = 'Pagination';
            ObjectRecordSearchResultWrapper first = ObjectRecordSearchController.searchRecordsForRequest(request, 2);
            request.paginationCursor = first.paginationCursor;
            request.startIndex = first.nextIndex;
            request.pageNumber = 2;
            request = (ObjectRecordSearchRequestWrapper) JSON.deserialize(
                JSON.serialize(request),
                ObjectRecordSearchRequestWrapper.class
            );
            ObjectRecordSearchResultWrapper nextPage = ObjectRecordSearchController.searchRecordsForRequest(request, 2);
            request.startIndex = 0;
            request.pageNumber = 1;
            ObjectRecordSearchResultWrapper previous = ObjectRecordSearchController.searchRecordsForRequest(request, 2);
            Test.stopTest();
            Assert.areEqual(2, first.records.size());
            Assert.isTrue(first.hasNextPage);
            Assert.areEqual(1, nextPage.records.size());
            Assert.isFalse(nextPage.hasNextPage);
            Assert.areNotEqual(first.records[1].id, nextPage.records[0].id);
            Assert.areEqual(first.records[0].id, previous.records[0].id);
            Assert.areEqual(first.records.size(), previous.records.size());
        }
    }

    /**
     * 削除拒否理由の取得
     * @param metricKey 対象の指標キー
     * @return 削除拒否理由
     */
    private static String getDeleteErrorMessage(String metricKey) {
        try {
            ObjectRecordSearchController.deleteRecords(metricKey, new List<Id>{ UserInfo.getUserId() });
            return null;
        } catch (AuraHandledException e) {
            return e.getMessage();
        }
    }

    /**
     * レコード検索要求の準備
     * @param metricKey 対象の指標キー
     * @param searchTerm 入力された検索語
     * @return レコード検索要求
     */
    private static ObjectRecordSearchRequestWrapper createSearchRequest(String metricKey, String searchTerm) {
        ObjectRecordSearchRequestWrapper request = new ObjectRecordSearchRequestWrapper();
        request.metricKey = metricKey;
        request.searchTerm = searchTerm;
        return request;
    }

    /**
     * 無効ユーザーは検索語に一致してもカードからの一覧に含めない
     */
    @IsTest
    static void testSearchRecords4() {
        System.runAs(testAdminUser) {
            String uniqueName = 'Inactive' + System.now().getTime();
            insert new User(
                LastName = uniqueName,
                Alias = 'inactive',
                IsActive = false,
                ProfileId = UserInfo.getProfileId(),
                Username = uniqueName + UserInfo.getOrganizationId() + '@example.invalid',
                Email = 'inactive@example.invalid',
                LanguageLocaleKey = 'ja',
                LocaleSidKey = 'ja_JP',
                TimeZoneSidKey = 'Asia/Tokyo',
                EmailEncodingKey = 'UTF-8'
            );
            ObjectRecordSearchRequestWrapper request = createSearchRequest('users', uniqueName);
            Test.startTest();
            ObjectRecordSearchResultWrapper filtered = ObjectRecordSearchController.searchRecords(request);
            ObjectRecordSearchResultWrapper visible = ObjectRecordSearchController.searchRecords(
                createSearchRequest('users', '')
            );
            Test.stopTest();
            Assert.isTrue(filtered.records.isEmpty());
            Assert.isFalse(visible.records.isEmpty());
        }
    }

    /**
     * LIKE の特殊文字を含む名称だけをページをまたいで取得
     */
    @IsTest
    static void testSearchRecordsForRequest2() {
        System.runAs(testAdminUser) {
            insert new List<Account>{
                new Account(Name = 'A_B50%\\X1'),
                new Account(Name = 'A_B50%\\X2'),
                new Account(Name = 'A1B50%\\X3'),
                new Account(Name = 'A_B500\\X4'),
                new Account(Name = 'A_B50%X5')
            };
            ObjectRecordSearchRequestWrapper request = new ObjectRecordSearchRequestWrapper();
            request.metricKey = 'accounts';
            request.searchTerm = 'A_B50%\\X';
            Test.startTest();
            ObjectRecordSearchResultWrapper first = ObjectRecordSearchController.searchRecordsForRequest(request, 1);
            request.paginationCursor = first.paginationCursor;
            request.startIndex = first.nextIndex;
            request.pageNumber = 2;
            ObjectRecordSearchResultWrapper second = ObjectRecordSearchController.searchRecordsForRequest(request, 1);
            Test.stopTest();
            Assert.areEqual(
                new Set<String>{ 'A_B50%\\X1', 'A_B50%\\X2' },
                new Set<String>{ first.records[0].name, second.records[0].name }
            );
            Assert.isFalse(second.hasNextPage);
        }
    }
}