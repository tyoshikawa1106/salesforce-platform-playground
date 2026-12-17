/**
 * 取引先一括削除バッチ
 */
@IsTest
private with sharing class AccountDeleteBatchTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 実際の環境に応じて削除または開始拒否を適用
     */
    @IsTest
    static void testExecute1() {
        System.runAs(testAdminUser) {
            Boolean sandbox = OrgEnvironment.isSandbox();
            Account account = new Account(Name = '削除対象');
            insert account;
            AccountDeleteBatch batch = new AccountDeleteBatch();
            Test.startTest();
            Database.QueryLocator blocked = batch.createStartQuery('実行条件を満たしていません。');
            Database.QueryLocator allowed = batch.createStartQuery('');
            Database.QueryLocatorIterator blockedRecords = blocked.iterator();
            Database.QueryLocatorIterator allowedRecords = allowed.iterator();
            Assert.isFalse(blockedRecords.hasNext());
            Assert.isTrue(allowedRecords.hasNext());
            Assert.areEqual(account.Id, allowedRecords.next().Id);
            Assert.isFalse(allowedRecords.hasNext());
            Assert.areEqual(1, [SELECT COUNT() FROM Account WHERE Id = :account.Id]);
            Id jobId = Database.executeBatch(batch, 2000);
            Test.stopTest();
            Integer accountCount = [
                SELECT
                     COUNT()
                FROM
                    Account
            ];
            Assert.areEqual(sandbox ? 0 : 1, accountCount);
            AsyncApexJob job = [
                SELECT
                     Status
                    ,NumberOfErrors
                FROM
                    AsyncApexJob
                WHERE
                    Id =: jobId
            ];
            Assert.areEqual('Completed', job.Status);
            Assert.areEqual(0, job.NumberOfErrors);
        }
    }

    /**
     * 直列化したスコープ間で件数を保持
     */
    @IsTest
    static void testExecute2() {
        System.runAs(testAdminUser) {
            Boolean sandbox = OrgEnvironment.isSandbox();
            Account first = new Account(Name = '前半');
            insert first;
            Account gone = new Account(Name = '削除済み');
            insert gone;
            Account second = new Account(Name = '後半');
            insert second;
            delete gone;
            AccountDeleteBatch batch = new AccountDeleteBatch();
            Test.startTest();
            batch.execute(null, new List<SObject>{ first, gone });
            String snapshot = JSON.serialize(batch);
            AccountDeleteBatch restored = (AccountDeleteBatch) JSON.deserialize(snapshot, AccountDeleteBatch.class);
            restored.execute(null, new List<SObject>{ second });
            Map<String, Object> state = (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(restored));
            Test.stopTest();
            Map<String, Object> wrapper = (Map<String, Object>) state.get('wrapper');
            Assert.areEqual(sandbox ? 2 : 0, (Integer) wrapper.get('successCount'));
            Assert.areEqual(sandbox ? 1 : 3, (Integer) wrapper.get('failureCount'));
            Map<String, Object> details = (Map<String, Object>) wrapper.get('errorCounts');
            String expectedCode = sandbox ? 'ENTITY_IS_DELETED' : 'EXECUTION_BLOCKED';
            Assert.areEqual(sandbox ? 1 : 3, (Integer) details.get(expectedCode));
            Integer accountCount = [
                SELECT
                     COUNT()
                FROM
                    Account
            ];
            Assert.areEqual(sandbox ? 0 : 2, accountCount);
        }
    }

    /**
     * 直接呼び出しでも対象外の組織では削除せず、許可時だけ削除
     */
    @IsTest
    static void testExecute3() {
        System.runAs(testAdminUser) {
            Account target = new Account(Name = '組織判定');
            insert target;
            List<SObject> scope = new List<SObject>{ target };
            Test.startTest();
            OrgEnvironment.sandboxOverride = false;
            new AccountDeleteBatch().execute(null, scope);
            Assert.areEqual(1, [SELECT COUNT() FROM Account WHERE Id = :target.Id]);
            OrgEnvironment.sandboxOverride = true;
            new AccountDeleteBatch().execute(null, scope);
            Test.stopTest();
            Assert.areEqual(0, [SELECT COUNT() FROM Account WHERE Id = :target.Id]);
        }
    }
}