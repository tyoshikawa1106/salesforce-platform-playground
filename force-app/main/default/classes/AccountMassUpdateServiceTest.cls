/**
 * 取引先一括更新画面
 */
@IsTest
private with sharing class AccountMassUpdateServiceTest {
    private static AccountMassUpdateService boundedService = new AccountMassUpdateService(2);
    private static AccountMassUpdateService service = new AccountMassUpdateService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 日付境界を正規化し不完全なページ境界を拒否
     */
    @IsTest
    static void testPrepareSearch() {
        System.runAs(testAdminUser) {
            Date day = Date.newInstance(2026, 9, 24);
            Test.startTest();
            AccountMassUpdateWrapper searchRequest1 = new AccountMassUpdateWrapper();
            searchRequest1.searchTerm = '  法人  ';
            searchRequest1.startDate = day;
            searchRequest1.endDate = day;
            searchRequest1.afterCreated = null;
            searchRequest1.afterId = null;
            AccountMassUpdateWrapper result = service.prepareSearch(searchRequest1);
            AccountMassUpdateWrapper searchRequest2 = new AccountMassUpdateWrapper();
            searchRequest2.searchTerm = '';
            searchRequest2.startDate = null;
            searchRequest2.endDate = null;
            searchRequest2.afterCreated = System.now();
            searchRequest2.afterId = null;
            AccountMassUpdateWrapper invalid = service.prepareSearch(searchRequest2);
            AccountMassUpdateWrapper defaults = service.prepareSearch(null);
            searchRequest1.pageIds = new List<Id>();
            AccountMassUpdateWrapper emptyPage = service.prepareSearch(searchRequest1);
            Assert.areNotEqual('', emptyPage.errorMessage);
            Assert.areEqual('', defaults.searchTerm);
            Assert.isNull(defaults.startAt);
            Assert.isNull(defaults.endBefore);
            Test.stopTest();
            Assert.areEqual('法人', result.searchTerm);
            Assert.areEqual(Datetime.newInstance(day, Time.newInstance(0, 0, 0, 0)), result.startAt);
            Assert.areEqual(Datetime.newInstance(day.addDays(1), Time.newInstance(0, 0, 0, 0)), result.endBefore);
            Assert.areNotEqual('', invalid.errorMessage);
        }
    }

    /**
     * 保存対象の欠落・重複・上限超過・未設定行を検証
     */
    @IsTest
    static void testPrepareSave() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 欠落・重複・上限超過の保存要求を拒否
            Account record = new Account(
                Id = Id.valueOf(
                    Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'
                )
            );
            Map<Id, Datetime> inputsVersions = new Map<Id, Datetime>();
            List<Account> changes = new List<Account>();
            for (Integer position = 1; position <= 3; position++) {
                Id recordId = Id.valueOf(
                    Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() +
                        String.valueOf(position).leftPad(12, '0')
                );
                changes.add(new Account(Id = recordId, Rating = 'Hot'));
                inputsVersions.put(recordId, System.now());
            }
            AccountMassUpdateWrapper oversized = boundedService.prepareSave(changes, inputsVersions);
            AccountMassUpdateWrapper missing = boundedService.prepareSave(null, inputsVersions);
            AccountMassUpdateWrapper valid = boundedService.prepareSave(
                new List<Account>{ changes[0] },
                inputsVersions
            );
            Assert.areEqual(new Set<Id>{ record.Id }, valid.recordIds);
            AccountMassUpdateWrapper exact = boundedService.prepareSave(
                new List<Account>{ changes[0], changes[1] },
                inputsVersions
            );
            Assert.areEqual(2, exact.recordIds.size());
            Assert.areEqual('', exact.errorMessage);
            AccountMassUpdateWrapper duplicate = boundedService.prepareSave(
                new List<Account>{ changes[0], changes[0] },
                inputsVersions
            );
            AccountMassUpdateWrapper noVersion = boundedService.prepareSave(
                new List<Account>{ changes[0] },
                new Map<Id, Datetime>()
            );
            Assert.areEqual('更新権限を確認し、1〜2件の変更を指定してください。', oversized.errorMessage);
            Assert.areNotEqual('', missing.errorMessage);
            Assert.areNotEqual('', duplicate.errorMessage);
            Assert.areNotEqual('', noVersion.errorMessage);

            // 更新対象からの null 行の除外
            Map<Id, Datetime> missingVersions = new Map<Id, Datetime>{ null => System.now() };
            AccountMassUpdateWrapper result = service.prepareSave(new List<Account>{ null }, missingVersions);
            Assert.isTrue(result.errorMessage.contains('更新対象'));
            Assert.isTrue(result.recordIds.isEmpty());
            Assert.areEqual(0, Limits.getDmlStatements());
            Test.stopTest();
        }
    }

    /**
     * 入力を変更せず変更なし・取得不可・変更行を判定
     */
    @IsTest
    static void testBuildUpdates() {
        System.runAs(testAdminUser) {
            Account record = (Account) JSON.deserialize(
                '{"Id":"' +
                    Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() +
                    '000000000001","OwnerId":"' +
                    testAdminUser.Id +
                    '","LastModifiedDate":"2026-01-01T00:00:00.000Z"}',
                Account.class
            );
            List<Account> current = new List<Account>{ record };
            Map<Id, Datetime> versions = new Map<Id, Datetime>{ record.Id => current[0].LastModifiedDate };
            List<Account> changes = new List<Account>{ new Account(Id = record.Id, Rating = 'Hot') };
            Test.startTest();
            AccountMassUpdateWrapper changed = service.buildUpdates(changes, versions, current);
            AccountMassUpdateWrapper missing = service.buildUpdates(changes, versions, new List<Account>());
            AccountMassUpdateWrapper stale = service.buildUpdates(
                changes,
                new Map<Id, Datetime>{ record.Id => current[0].LastModifiedDate.addSeconds(-1) },
                current
            );
            Assert.isTrue(stale.errors.containsKey(record.Id));
            AccountMassUpdateWrapper same = service.buildUpdates(
                new List<Account>{ new Account(Id = record.Id, OwnerId = current[0].OwnerId) },
                versions,
                current
            );
            Test.stopTest();
            Assert.areEqual('Hot', changed.records[0].Rating);
            Assert.isNull(current[0].Rating);
            Assert.isTrue(missing.errors.containsKey(record.Id));
            Assert.isTrue(same.records.isEmpty());
            Assert.isTrue(same.successIds.contains(record.Id));
        }
    }

    /**
     * 入力を変更せず表示件数を制限
     */
    @IsTest
    static void testCreatePage() {
        System.runAs(testAdminUser) {
            List<Account> records = new List<Account>();
            for (Integer position = 0; position < 3; position++) {
                records.add(new Account(Name = '表示行 ' + position));
            }
            Test.startTest();
            AccountMassUpdateWrapper first = boundedService.createPage(
                new List<Account>{ records[0] },
                new List<String>()
            );
            AccountMassUpdateWrapper exact = boundedService.createPage(
                new List<Account>{ records[0], records[1] },
                new List<String>()
            );
            AccountMassUpdateWrapper result = boundedService.createPage(records, new List<String>{ 'Rating' });
            Test.stopTest();
            Assert.areEqual(1, first.records.size());
            Assert.isFalse(first.hasNext);
            Assert.areEqual(2, exact.records.size());
            Assert.isFalse(exact.hasNext);
            Assert.areEqual(2, result.records.size());
            Assert.isTrue(result.hasNext);
            Assert.areEqual(3, records.size());
        }
    }

    /**
     * 保存結果を成功・失敗へ分け、事前の判定結果を引き継ぐ
     */
    @IsTest
    static void testCreateSaveResult() {
        System.runAs(testAdminUser) {
            List<Account> records = new List<Account>{ new Account(Name = '保存成功'), new Account(Name = '保存失敗') };
            insert records;
            AccountMassUpdateWrapper prepared = new AccountMassUpdateWrapper();
            prepared.records = new List<Account>{
                new Account(Id = records[0].Id, Rating = 'Hot'),
                new Account(Id = records[1].Id, OwnerId = null)
            };
            Id unchangedId = Id.valueOf(
                Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'
            );
            prepared.successIds.add(unchangedId);
            prepared.errors.put(unchangedId, '事前判定');
            Test.startTest();
            List<Database.SaveResult> results = Database.update(prepared.records, false, AccessLevel.USER_MODE);
            AccountMassUpdateWrapper result = service.createSaveResult(prepared, results);
            Test.stopTest();
            Assert.areEqual(new List<Id>{ unchangedId, records[0].Id }, result.successIds);
            Assert.areEqual('事前判定', result.errors.get(unchangedId));
            Assert.isTrue(
                result.errors.get(records[1].Id).contains(String.valueOf(results[1].getErrors()[0].getStatusCode()))
            );
            Assert.areEqual(1, prepared.successIds.size());
            Assert.areEqual(1, prepared.errors.size());
        }
    }

    /**
     * 取引先の参照権限がない場合は検索を拒否
     */
    @IsTest
    static void testPrepareSearchWithAccess() {
        System.runAs(testAdminUser) {
            Test.startTest();
            AccountMassUpdateWrapper search = service.prepareSearchWithAccess(null, false);
            Test.stopTest();
            Assert.areEqual('取引先の参照権限が必要です。システム管理者にお問い合わせください。', search.errorMessage);
        }
    }

    /**
     * 参照権限がない場合は保存対象のIDを返さず検索と同じエラーを通知
     */
    @IsTest
    static void testPrepareSaveWithAccess() {
        System.runAs(testAdminUser) {
            Test.startTest();
            AccountMassUpdateWrapper search = service.prepareSearchWithAccess(null, false);
            AccountMassUpdateWrapper save = service.prepareSaveWithAccess(
                new List<Account>(),
                new Map<Id, Datetime>(),
                false
            );
            Test.stopTest();
            Assert.areEqual(search.errorMessage, save.errorMessage);
            Assert.isTrue(save.recordIds.isEmpty());
        }
    }
}