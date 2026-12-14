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
        setupDeleteAccess();

        System.runAs(testAdminUser) {
            Boolean developmentEnvironment = OrgEnvironment.isDevelopmentEnvironment();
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
            Assert.areEqual(developmentEnvironment ? 0 : 1, accountCount);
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
        setupDeleteAccess();

        System.runAs(testAdminUser) {
            Boolean developmentEnvironment = OrgEnvironment.isDevelopmentEnvironment();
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
            Assert.areEqual(developmentEnvironment ? 2 : 0, (Integer) wrapper.get('successCount'));
            Assert.areEqual(developmentEnvironment ? 1 : 3, (Integer) wrapper.get('failureCount'));
            Map<String, Object> details = (Map<String, Object>) wrapper.get('errorCounts');
            String expectedCode = developmentEnvironment ? 'ENTITY_IS_DELETED' : 'EXECUTION_BLOCKED';
            Assert.areEqual(developmentEnvironment ? 1 : 3, (Integer) details.get(expectedCode));
            Integer accountCount = [
                SELECT
                     COUNT()
                FROM
                    Account
            ];
            Assert.areEqual(developmentEnvironment ? 0 : 2, accountCount);
        }
    }

    /**
     * 取引先削除のテスト用権限の割り当て
     */
    private static void setupDeleteAccess() {
        if (FeatureManagement.checkPermission('RunAccountDelete')) {
            return;
        }
        List<CustomPermission> permissions = [
            SELECT
                 Id
            FROM
                CustomPermission
            WHERE
                DeveloperName = 'RunAccountDelete'
        ];
        PermissionSet access = new PermissionSet();
        access.Name = 'AccountDeleteBatchTestAccess';
        access.Label = '取引先削除バッチテスト用';
        insert access;
        SetupEntityAccess entityAccess = new SetupEntityAccess();
        entityAccess.ParentId = access.Id;
        entityAccess.SetupEntityId = permissions[0].Id;
        insert entityAccess;
        PermissionSetAssignment assignment = new PermissionSetAssignment();
        assignment.AssigneeId = testAdminUser.Id;
        assignment.PermissionSetId = access.Id;
        insert assignment;
    }
}