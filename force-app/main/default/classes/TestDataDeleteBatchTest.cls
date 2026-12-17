/**
 * テストデータ削除バッチ
 */
@IsTest
private with sharing class TestDataDeleteBatchTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    private static Boolean deletionAllowed = OrgEnvironment.isSandbox();
    private static String environmentError = deletionAllowed ? '' : 'Scratch Org・Sandboxと「すべてのデータの編集」権限が必要です。システム管理者にお問い合わせください。';

    /**
     * テストデータ削除バッチ
     */
    private class Context implements Database.BatchableContext {
        private Id jobId;
        /**
         * 標準ジョブをfinish用に保持
         * @param jobId テスト内の標準ジョブ
         */
        private Context(Id jobId) {
            this.jobId = jobId;
        }
        /**
         * 現在のジョブを返却
         * @return テスト対象のジョブ
         */
        public Id getJobId() {
            return this.jobId;
        }
        /**
         * 子ワーカーなしのコンテキストを表現
         * @return 子ワーカージョブなし
         */
        public Id getChildJobId() {
            return null;
        }
    }

    /**
     * 最後の段階は後続を作らずメールを一度だけ送る
     */
    @IsTest
    static void testExecute1() {
        System.runAs(testAdminUser) {
            Account target = new Account(Name = '最後の取引先');
            insert target;
            TestDataDeleteBatchWrapper last = new TestDataDeleteBatchWrapper();
            last.position = last.objectNames.indexOf('Account');
            Test.startTest();
            Id jobId = Database.executeBatch(new TestDataDeleteBatch(last), 200);
            TestDataDeleteBatch batch = new TestDataDeleteBatch(last);
            Context context = new Context(jobId);
            executeSelectedRecord(batch, context, target.Id);
            batch.finish(context);
            TestDataDeleteBatchWrapper state = readState(batch);
            Assert.areEqual(environmentError, state.errorMessage);
            Assert.areEqual(deletionAllowed ? last.objectNames.size() : last.position, state.position);
            Assert.areEqual(1, Limits.getEmailInvocations());
            Integer batchJobCount = [
                SELECT
                     COUNT()
                FROM
                    AsyncApexJob
                WHERE
                    ApexClass.Name = 'TestDataDeleteBatch'
                AND
                    JobType = 'BatchApex'
            ];
            Assert.areEqual(1, batchJobCount);
            System.abortJob(jobId);
            Test.stopTest();
        }
    }

    /**
     * 完了後に次の段階を一つだけ登録
     */
    @IsTest
    static void testExecute2() {
        System.runAs(testAdminUser) {
            Product2 target = new Product2(Name = '最後の商品');
            insert target;
            TestDataDeleteBatchWrapper last = new TestDataDeleteBatchWrapper();
            last.position = last.objectNames.indexOf('Account');
            TestDataDeleteBatchWrapper current = new TestDataDeleteBatchWrapper();
            current.position = current.objectNames.indexOf('Product2');
            Test.startTest();
            Id currentJob = Database.executeBatch(new TestDataDeleteBatch(last), 200);
            TestDataDeleteBatch batch = new TestDataDeleteBatch(current);
            Context context = new Context(currentJob);
            executeSelectedRecord(batch, context, target.Id);
            batch.finish(context);
            Assert.areEqual(environmentError, readState(batch).errorMessage);
            List<AsyncApexJob> next = [
                SELECT
                     Id
                FROM
                    AsyncApexJob
                WHERE
                    ApexClass.Name = 'TestDataDeleteBatch'
                AND
                    JobType = 'BatchApex'
                AND
                    Id !=: currentJob
            ];
            Assert.areEqual(deletionAllowed ? 1 : 0, next.size());
            Assert.areEqual(deletionAllowed ? 0 : 1, Limits.getEmailInvocations());
            try {
                new TestDataDeleteBatch(last).start(new Context(currentJob));
                Assert.fail();
            } catch (TestDataDeleteBatch.DeleteRunException e) {
                Assert.isTrue(deletionAllowed ? e.getMessage().contains('別の削除ジョブ') : e.getMessage() == environmentError);
            }
            System.abortJob(currentJob);
            if (deletionAllowed) {
                System.abortJob(next[0].Id);
            }
            Test.stopTest();
        }
    }

    /**
     * 子レコードが残っている場合の親削除の抑止
     */
    @IsTest
    static void testExecute3() {
        System.runAs(testAdminUser) {
            Product2 target = new Product2(Name = '処理対象の商品');
            insert target;
            TestDataDeleteBatchWrapper last = new TestDataDeleteBatchWrapper();
            last.position = last.objectNames.indexOf('Account');
            TestDataDeleteBatchWrapper current = new TestDataDeleteBatchWrapper();
            current.position = current.objectNames.indexOf('Product2');
            Test.startTest();
            Id jobId = Database.executeBatch(new TestDataDeleteBatch(last), 200);
            TestDataDeleteBatch batch = new TestDataDeleteBatch(current);
            Context context = new Context(jobId);
            executeSelectedRecord(batch, context, target.Id);
            insert new Product2(Name = '残存商品');
            batch.finish(context);
            Assert.areEqual(environmentError, readState(batch).errorMessage);
            Assert.areEqual(current.position, readState(batch).position);
            Assert.areEqual(1, Limits.getEmailInvocations());
            Integer batchJobCount = [
                SELECT
                     COUNT()
                FROM
                    AsyncApexJob
                WHERE
                    ApexClass.Name = 'TestDataDeleteBatch'
                AND
                    JobType = 'BatchApex'
            ];
            Assert.areEqual(1, batchJobCount);
            System.abortJob(jobId);
            Test.stopTest();
        }
    }

    /**
     * 一スコープで全取引先を削除
     */
    @IsTest
    static void testExecute4() {
        System.runAs(testAdminUser) {
            List<Account> accounts = new List<Account>{
                new Account(Name = '任意の名称A'), new Account(Name = '任意の名称B')
            };
            insert accounts;
            TestDataDeleteBatchWrapper plan = new TestDataDeleteBatchWrapper();
            plan.position = plan.objectNames.indexOf('Account');
            Test.startTest();
            if (deletionAllowed) {
                Id jobId = Database.executeBatch(new TestDataDeleteBatch(plan), 2);
                Test.stopTest();
                Integer accountCount = [
                    SELECT
                         COUNT()
                    FROM
                        Account
                ];
                Assert.areEqual(0, accountCount);
                List<AsyncApexJob> jobs = [
                    SELECT
                         Status
                        ,NumberOfErrors
                    FROM
                        AsyncApexJob
                    WHERE
                        Id =: jobId
                ];
                Assert.areEqual('Completed', jobs[0].Status);
                Assert.areEqual(0, jobs[0].NumberOfErrors);
            } else {
                TestDataDeleteBatch batch = new TestDataDeleteBatch(plan);
                try {
                    batch.start(null);
                    Assert.fail();
                } catch (TestDataDeleteBatch.DeleteRunException e) {
                    Assert.areEqual(environmentError, e.getMessage());
                }
                batch.execute(null, accounts);
                Test.stopTest();
                Integer remainingAccountCount = [
                    SELECT
                         COUNT()
                    FROM
                        Account
                ];
                Assert.areEqual(2, remainingAccountCount);
                Assert.areEqual(environmentError, readState(batch).errorMessage);
            }
        }
    }

    /**
     * 子を分割削除しても親を保持
     */
    @IsTest
    static void testExecute5() {
        System.runAs(testAdminUser) {
            Account parent = new Account(Name = '親の保持確認');
            insert parent;
            List<Contact> contacts = new List<Contact>{
                new Contact(LastName = '前半', AccountId = parent.Id),
                new Contact(LastName = '後半', AccountId = parent.Id)
            };
            insert contacts;
            List<SObject> firstScope = new List<SObject>{ contacts[0] };
            List<SObject> secondScope = new List<SObject>{ contacts[1] };
            TestDataDeleteBatchWrapper plan = new TestDataDeleteBatchWrapper();
            plan.position = plan.objectNames.indexOf('Contact');
            TestDataDeleteBatch batch = new TestDataDeleteBatch(plan);
            Test.startTest();
            batch.execute(null, firstScope);
            Integer contactCount = [
                SELECT
                     COUNT()
                FROM
                    Contact
            ];
            Assert.areEqual(deletionAllowed ? 1 : 2, contactCount);
            Integer accountCount = [
                SELECT
                     COUNT()
                FROM
                    Account
            ];
            Assert.areEqual(1, accountCount);
            TestDataDeleteBatch restored = (TestDataDeleteBatch) JSON.deserialize(
                JSON.serialize(batch),
                TestDataDeleteBatch.class
            );
            restored.execute(null, secondScope);
            Test.stopTest();
            Integer remainingContactCount = [
                SELECT
                     COUNT()
                FROM
                    Contact
            ];
            Assert.areEqual(deletionAllowed ? 0 : 2, remainingContactCount);
            Integer remainingAccountCount = [
                SELECT
                     COUNT()
                FROM
                    Account
            ];
            Assert.areEqual(1, remainingAccountCount);
            Map<String, Object> state = (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(restored));
            Map<String, Object> result = (Map<String, Object>) state.get('wrapper');
            Assert.areEqual(deletionAllowed ? 2 : 0, result.get('successCount'));
            Assert.areEqual(environmentError, result.get('errorMessage'));
            Assert.areEqual(deletionAllowed ? 2 : 0, result.get('totalSuccessCount'));
            Assert.areEqual(0, result.get('failureCount'));
        }
    }

    /**
     * 部分失敗をスコープ間で保持
     */
    @IsTest
    static void testExecute6() {
        System.runAs(testAdminUser) {
            Account first = new Account(Name = '前半');
            insert first;
            Account gone = new Account(Name = '既削除');
            insert gone;
            Account last = new Account(Name = '後半');
            insert last;
            delete gone;
            TestDataDeleteBatchWrapper plan = new TestDataDeleteBatchWrapper();
            plan.position = plan.objectNames.indexOf('Account');
            TestDataDeleteBatch batch = new TestDataDeleteBatch(plan);
            Test.startTest();
            batch.execute(null, new List<SObject>{ first, gone });
            TestDataDeleteBatch restored = (TestDataDeleteBatch) JSON.deserialize(
                JSON.serialize(batch),
                TestDataDeleteBatch.class
            );
            restored.execute(null, new List<SObject>{ last });
            Test.stopTest();
            Map<String, Object> state = (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(restored));
            Map<String, Object> result = (Map<String, Object>) state.get('wrapper');
            Assert.areEqual(deletionAllowed ? 2 : 0, result.get('successCount'));
            Assert.areEqual(environmentError, result.get('errorMessage'));
            Integer accountCount = [
                SELECT
                     COUNT()
                FROM
                    Account
            ];
            Assert.areEqual(deletionAllowed ? 0 : 2, accountCount);
            Assert.areEqual(deletionAllowed ? 1 : 0, result.get('failureCount'));
        }
    }

    /**
     * 無効な削除計画の DML 抑止
     */
    @IsTest
    static void testExecute7() {
        System.runAs(testAdminUser) {
            Account account = new Account(Name = '保持');
            insert account;
            TestDataDeleteBatchWrapper plan = new TestDataDeleteBatchWrapper();
            plan.objectNames[0] = 'User';
            Test.startTest();
            TestDataDeleteBatch batch = new TestDataDeleteBatch(plan);
            try {
                batch.start(null);
                Assert.fail();
            } catch (TestDataDeleteBatch.DeleteRunException e) {
                Assert.areEqual(deletionAllowed ? '削除対象の定義が不正です。' : environmentError, e.getMessage());
            }
            batch.execute(null, new List<SObject>{ account });
            batch.finish(null);
            Assert.areEqual(1, Limits.getEmailInvocations());
            Test.stopTest();
            Integer accountCount = [
                SELECT
                     COUNT()
                FROM
                    Account
            ];
            Assert.areEqual(1, accountCount);
        }
    }

    /**
     * 保持された状態から停止理由と完了位置を確認
     * @param batch 検証するバッチの実行後状態
     * @return 保持された計画と集計値
     */
    private static TestDataDeleteBatchWrapper readState(TestDataDeleteBatch batch) {
        Map<String, Object> state = (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(batch));
        return (TestDataDeleteBatchWrapper) JSON.deserialize(JSON.serialize(state.get('wrapper')), TestDataDeleteBatchWrapper.class);
    }

    /**
     * 開始時に選ばれたレコードを同じバッチのスコープとして処理
     * @param batch 終了処理まで状態を引き継ぐバッチ
     * @param context 実行中の標準ジョブ
     * @param expectedId 許可環境で処理するレコード
     */
    private static void executeSelectedRecord(TestDataDeleteBatch batch, Context context, Id expectedId) {
        if (!deletionAllowed) {
            return;
        }
        Database.QueryLocatorIterator records = batch.start(context).iterator();
        Assert.isTrue(records.hasNext());
        SObject record = records.next();
        Assert.areEqual(expectedId, record.Id);
        Assert.isFalse(records.hasNext());
        batch.execute(context, new List<SObject>{ record });
        Assert.areEqual(1, readState(batch).successCount);
    }

    /**
     * 直接呼び出しでも対象外の組織では削除せず、許可時だけ削除
     */
    @IsTest
    static void testExecute8() {
        System.runAs(testAdminUser) {
            Account target = new Account(Name = '組織判定');
            insert target;
            List<SObject> scope = new List<SObject>{ target };
            TestDataDeleteBatchWrapper plan = new TestDataDeleteBatchWrapper();
            plan.position = plan.objectNames.indexOf('Account');
            Test.startTest();
            OrgEnvironment.sandboxOverride = false;
            new TestDataDeleteBatch(plan).execute(null, scope);
            Assert.areEqual(1, [SELECT COUNT() FROM Account WHERE Id = :target.Id]);
            OrgEnvironment.sandboxOverride = true;
            new TestDataDeleteBatch(plan).execute(null, scope);
            Test.stopTest();
            Assert.areEqual(0, [SELECT COUNT() FROM Account WHERE Id = :target.Id]);
        }
    }

    /** 計画外の型が混ざる場合は正しい対象も含めて削除を拒否 */
    @IsTest
    static void testExecute9() {
        System.runAs(testAdminUser) {
            Account parent = new Account(Name = '保持対象');
            insert as user parent;
            Contact child = new Contact(LastName = '削除候補', AccountId = parent.Id);
            insert as user child;
            TestDataDeleteBatchWrapper plan = new TestDataDeleteBatchWrapper();
            plan.position = plan.objectNames.indexOf('Contact');
            Test.startTest();
            OrgEnvironment.sandboxOverride = true;
            try {
                new TestDataDeleteBatch(plan).execute(null, new List<SObject>{ child, parent });
                Assert.fail();
            } catch (TestDataDeleteBatch.DeleteRunException e) {
                Assert.isTrue(e.getMessage().contains('計画'));
            }
            Assert.areEqual(1, [SELECT COUNT() FROM Contact WHERE Id = :child.Id WITH USER_MODE]);
            new TestDataDeleteBatch(plan).execute(null, new List<SObject>{ child });
            Test.stopTest();
            Assert.areEqual(0, [SELECT COUNT() FROM Contact WHERE Id = :child.Id WITH USER_MODE]);
            Assert.areEqual(1, [SELECT COUNT() FROM Account WHERE Id = :parent.Id WITH USER_MODE]);
        }
    }
}