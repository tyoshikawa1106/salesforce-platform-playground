/**
 * 汎用レコード検索画面
 */
@IsTest
private with sharing class ObjectRecordSearchControllerTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * メトリクスキーに対応する検索設定を返却
     */
    @IsTest
    static void testGetObjectConfig1() {
        ObjectRecordSearchConfigWrapper config;

        System.runAs(testAdminUser) {
            Test.startTest();

            config = ObjectRecordSearchController.getObjectConfig('accounts');

            Test.stopTest();
        }

        Assert.areEqual('accounts', config.metricKey);
        Assert.areEqual('Account', config.objectApiName);
        Assert.areEqual('Name', config.nameFieldApiName);
        Assert.isTrue(config.createable);
        Assert.isTrue(config.updateable);
        Assert.isTrue(config.nameFieldCreateable);
        Assert.isTrue(config.nameFieldUpdateable);
        Assert.isTrue(config.displayFields.size() > 0);
        Map<String, ObjectRecordSearchFieldWrapper> displayFieldsByApiName = new Map<String, ObjectRecordSearchFieldWrapper>();
        for (
            ObjectRecordSearchFieldWrapper displayField : config.displayFields
        ) {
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
    }

    /**
     * Name 項目の検索語でレコード一覧を返却
     */
    @IsTest
    static void testSearchRecords1() {
        ObjectRecordSearchRequestWrapper request = createSearchRequest(
            'accounts',
            'Alpha'
        );
        request.pageNumber = 1;
        ObjectRecordSearchResultWrapper result;

        System.runAs(testAdminUser) {
            insert new List<Account>{
                new Account(Name = '検索対象 Alpha', Industry = 'Technology', Type = 'Prospect', BillingState = '東京都', BillingCity = '千代田区'),
                new Account(Name = '検索対象 Beta')
            };
            Test.startTest();

            result = ObjectRecordSearchController.searchRecords(request);

            Test.stopTest();
        }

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
        ObjectRecordSearchRequestWrapper request = createSearchRequest(
            'accounts',
            ' '
        );
        ObjectRecordSearchResultWrapper result;

        System.runAs(testAdminUser) {
            insert new List<Account>{
                new Account(Name = '検索対象 Alpha'),
                new Account(Name = '検索対象 Beta')
            };
            Test.startTest();

            result = ObjectRecordSearchController.searchRecords(request);

            Test.stopTest();
        }

        Assert.areEqual(2, result.records.size());
        Assert.areEqual(50, result.pageSize);
        Assert.areEqual(1, result.pageNumber);
    }

    /**
     * 削除 ID が null の場合は空の削除結果を返却
     */
    @IsTest
    static void testDeleteRecords1() {
        ObjectRecordSearchDeleteWrapper result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = ObjectRecordSearchController.deleteRecords(
                'accounts',
                null
            );

            Test.stopTest();
        }

        Assert.areEqual(0, result.requestedCount);
        Assert.areEqual(0, result.deletedCount);
        Assert.areEqual(0, result.errors.size());
    }

    /**
     * 未対応メトリクスキーは画面向けエラーへ変換
     */
    @IsTest
    static void testSearchRecords3() {
        ObjectRecordSearchRequestWrapper request = createSearchRequest(
            'unknown',
            null
        );
        request.pageNumber = 1;

        System.runAs(testAdminUser) {
            Test.startTest();

            try {
                ObjectRecordSearchController.searchRecords(request);
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('別のカードを選択'));
            }

            Test.stopTest();
        }
    }

    /**
     * 不正なページ取得位置は画面向けエラーへ変換
     */
    @IsTest
    static void testSearchRecords4() {
        ObjectRecordSearchRequestWrapper request = createSearchRequest(
            'accounts',
            null
        );
        request.startIndex = -1;

        System.runAs(testAdminUser) {
            Test.startTest();

            try {
                ObjectRecordSearchController.searchRecords(request);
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

            result = ObjectRecordSearchController.deleteRecords(
                'accounts',
                new List<Id>{ target.Id }
            );

            Test.stopTest();
            Integer accountCount = [
                SELECT
                     COUNT()
                FROM
                    Account
                WHERE
                    Name = '削除対象外'
            ];
            Assert.areEqual(1, accountCount);
        }

        Assert.areEqual(1, result.requestedCount);
        Assert.areEqual(1, result.deletedCount);
        Assert.areEqual(0, result.errors.size());
        Integer remainingAccountCount = [
            SELECT
                 COUNT()
            FROM
                Account
            WHERE
                Id =: target.Id
            AND
                IsDeleted = FALSE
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

            result = ObjectRecordSearchController.deleteRecords(
                'accounts',
                new List<Id>{ target.Id, target.Id }
            );

            Test.stopTest();
        }

        Assert.areEqual(2, result.requestedCount);
        Assert.areEqual(1, result.deletedCount);
        Assert.areEqual(1, result.errors.size());
    }

    /**
     * 設定取得の未対応メトリクスはカード選択用メッセージへ変換
     */
    @IsTest
    static void testGetObjectConfig2() {
        String errorMessage;

        System.runAs(testAdminUser) {
            Test.startTest();

            errorMessage = getConfigErrorMessage('unknown');

            Test.stopTest();
        }

        Assert.areEqual('このカードのレコード一覧は表示できません。別のカードを選択してください。', errorMessage);
    }

    /**
     * 削除の未対応メトリクスはカード選択用メッセージへ変換
     */
    @IsTest
    static void testDeleteRecords4() {
        String errorMessage;

        System.runAs(testAdminUser) {
            Test.startTest();

            errorMessage = getDeleteErrorMessage('unknown');

            Test.stopTest();
        }

        Assert.areEqual('このカードのレコード一覧は表示できません。別のカードを選択してください。', errorMessage);
    }

    /**
     * 検索フローのページ継続と同じカーソルでの前ページ復帰
     */
    @IsTest
    static void testSearchRecordsForRequest() {

        ObjectRecordSearchController controller = new ObjectRecordSearchController();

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
            ObjectRecordSearchResultWrapper first = controller.searchRecordsForRequest(request, 2);
            request.paginationCursor = first.paginationCursor;
            request.startIndex = first.nextIndex;
            request.pageNumber = 2;
            request = (ObjectRecordSearchRequestWrapper) JSON.deserialize(JSON.serialize(request), ObjectRecordSearchRequestWrapper.class);
            ObjectRecordSearchResultWrapper nextPage = controller.searchRecordsForRequest(request, 2);
            request.startIndex = 0;
            request.pageNumber = 1;
            ObjectRecordSearchResultWrapper previous = controller.searchRecordsForRequest(request, 2);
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
     * 検索設定のエラー内容の取得
     * @param metricKey 対象の指標キー
     * @return 検索設定のエラー内容
     */
    private static String getConfigErrorMessage(String metricKey) {
        try {
            ObjectRecordSearchController.getObjectConfig(metricKey);
            return null;
        } catch (AuraHandledException e) {
            return e.getMessage();
        }
    }

    /**
     * 削除拒否理由の取得
     * @param metricKey 対象の指標キー
     * @return 削除拒否理由
     */
    private static String getDeleteErrorMessage(String metricKey) {
        try {
            ObjectRecordSearchController.deleteRecords(
                metricKey,
                new List<Id>{ UserInfo.getUserId() }
            );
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
}