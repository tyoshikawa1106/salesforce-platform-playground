/**
 * 取引先一括削除バッチ
 */
@IsTest
private with sharing class AccountDeleteBatchServiceTest {
    private static AccountDeleteBatchService service = new AccountDeleteBatchService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    private static final List<UserPermissionAccess> ADMIN_PERMISSIONS = (List<UserPermissionAccess>) JSON.deserialize(
        '[{"PermissionsModifyAllData":true}]',
        List<UserPermissionAccess>.class
    );

    /**
     * 環境と権限の組み合わせごとに開始可否と拒否理由を確認
     */
    @IsTest
    static void testGetBlockMessageForConditions() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // Sandbox区分と権限の組み合わせに応じて削除可否と拒否理由を返す
            // 実行可能時に前回の拒否理由を解除
            String allowedMessage = service.getBlockMessageForConditions(true, true, true);
            Assert.isTrue(service.getBlockMessageForConditions(true, false, true).contains('すべてのデータの編集'));
            Assert.isTrue(service.getBlockMessageForConditions(true, null, true).contains('すべてのデータの編集'));
            Assert.areEqual('', allowedMessage);

            // 権限判定値だけで拒否理由と判定の優先順位を確認
            String noCrud = service.getBlockMessageForConditions(true, true, false);
            String environmentFirst = service.getBlockMessageForConditions(false, true, false);

            Assert.areEqual('取引先の参照・削除権限が必要です。システム管理者にお問い合わせください。', noCrud);
            Assert.areEqual('Scratch Org・Sandboxでのみ実行できます。', environmentFirst);

            // Sandbox区分の判定が未設定または無効なら削除を拒否
            String expectedMessage = 'Scratch Org・Sandboxでのみ実行できます。';
            String deniedMessage = service.getBlockMessageForConditions(false, true, true);
            Assert.areEqual(expectedMessage, service.getBlockMessageForConditions(null, true, true));
            Assert.areEqual(expectedMessage, deniedMessage);
            Test.stopTest();
        }
    }

    /**
     * 開始可否に応じた成功件数と失敗理由を確認
     */
    @IsTest
    static void testApplyStartConditions() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 開始条件を満たす場合はエラーなしで処理を開始
            AccountDeleteBatchWrapper allowedCurrent = new AccountDeleteBatchWrapper();
            allowedCurrent.failureCount = 2;
            allowedCurrent.errorMessage = '以前のエラー';
            String allowedMessage = service.getBlockMessageForConditions(true, true, true);
            AccountDeleteBatchWrapper allowedStarted = service.applyStartConditions(allowedCurrent, allowedMessage);
            Assert.areEqual('', allowedStarted.errorMessage);

            // 開始拒否を失敗として記録し、成功件数を増やさない
            AccountDeleteBatchWrapper deniedCurrent = new AccountDeleteBatchWrapper();
            deniedCurrent.successCount = 2;
            deniedCurrent.failureCount = 1;
            String expectedMessage = 'Scratch Org・Sandboxでのみ実行できます。';
            String deniedMessage = service.getBlockMessageForConditions(false, true, true);
            AccountDeleteBatchWrapper deniedStarted = service.applyStartConditions(deniedCurrent, deniedMessage);
            Assert.areEqual(expectedMessage, deniedStarted.errorMessage);
            Assert.areEqual(1, deniedStarted.failureCount);
            Assert.areEqual(0, deniedStarted.errorCounts.get('START_BLOCKED'));
            Test.stopTest();
        }
    }

    /**
     * 実行可否に応じた失敗件数と処理状態を確認
     */
    @IsTest
    static void testApplyExecutionConditions() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 実行条件を満たす場合は既存の失敗件数を引き継ぎ、元の結果を保持
            AccountDeleteBatchWrapper allowedCurrent = new AccountDeleteBatchWrapper();
            allowedCurrent.failureCount = 2;
            allowedCurrent.errorMessage = '以前のエラー';
            String allowedMessage = service.getBlockMessageForConditions(true, true, true);
            AccountDeleteBatchWrapper allowedWrapper = service.applyExecutionConditions(
                allowedCurrent,
                new List<Account>(),
                allowedMessage
            );
            Assert.areEqual('', allowedWrapper.errorMessage);
            Assert.areEqual(2, allowedWrapper.failureCount);
            Assert.areEqual('以前のエラー', allowedCurrent.errorMessage);

            // 実行拒否時に処理対象の件数を既存の失敗件数に加算
            AccountDeleteBatchWrapper deniedCurrent = new AccountDeleteBatchWrapper();
            deniedCurrent.successCount = 2;
            deniedCurrent.failureCount = 1;
            String expectedMessage = 'Scratch Org・Sandboxでのみ実行できます。';
            String accountPrefix = Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix();
            List<Account> accounts = new List<Account>{
                new Account(Id = Id.valueOf(accountPrefix + '000000000001'), Name = '拒否A'),
                new Account(Id = Id.valueOf(accountPrefix + '000000000002'), Name = '拒否B'),
                new Account(Id = Id.valueOf(accountPrefix + '000000000003'), Name = '失敗C')
            };
            String deniedMessage = service.getBlockMessageForConditions(false, true, true);
            AccountDeleteBatchWrapper deniedWrapper = service.applyExecutionConditions(
                deniedCurrent,
                accounts,
                deniedMessage
            );
            Assert.areEqual(expectedMessage, deniedWrapper.errorMessage);
            Assert.areEqual(4, deniedWrapper.failureCount);
            Assert.areEqual(2, deniedWrapper.successCount);
            Assert.areEqual(3, deniedWrapper.errorCounts.get('EXECUTION_BLOCKED'));
            Assert.areEqual(1, deniedCurrent.failureCount);
            Assert.areEqual('', deniedCurrent.errorMessage);
            Assert.isTrue(deniedCurrent.errorCounts.isEmpty());
            Test.stopTest();
        }
    }

    /**
     * 現在の実行環境と権限に対応する受付制限メッセージを取得
     */
    @IsTest
    static void testGetBlockMessage() {
        System.runAs(testAdminUser) {
            Boolean sandbox = OrgEnvironment.isSandbox();
            String expectedMessage = sandbox ? '' : 'Scratch Org・Sandboxでのみ実行できます。';
            Test.startTest();
            String message = service.getBlockMessage(ADMIN_PERMISSIONS);
            Test.stopTest();
            Assert.areEqual(expectedMessage, message);
        }
    }

    /**
     * 開始時に環境制限と他の削除ジョブの実行状況を確認
     */
    @IsTest
    static void testCheckStartConditions() {
        System.runAs(testAdminUser) {
            Boolean sandbox = OrgEnvironment.isSandbox();
            String expectedMessage = sandbox ? '' : 'Scratch Org・Sandboxでのみ実行できます。';
            AccountDeleteBatchWrapper current = new AccountDeleteBatchWrapper();
            Test.startTest();
            AccountDeleteBatchWrapper started = service.checkStartConditions(
                current,
                new List<AsyncApexJob>(),
                ADMIN_PERMISSIONS
            );
            AccountDeleteBatchWrapper blocked = service.checkStartConditions(
                current,
                new List<AsyncApexJob>{ new AsyncApexJob() },
                ADMIN_PERMISSIONS
            );
            Assert.areEqual(sandbox ? '実行中の取引先削除があります。' : expectedMessage, blocked.errorMessage);
            Test.stopTest();
            Assert.areEqual(expectedMessage, started.errorMessage);
            Assert.areEqual(0, started.failureCount);
        }
    }

    /**
     * 処理開始前に実行条件を再確認し、対象がない場合は失敗件数を増やさない
     */
    @IsTest
    static void testCheckExecutionConditions1() {
        System.runAs(testAdminUser) {
            Boolean sandbox = OrgEnvironment.isSandbox();
            String expectedMessage = sandbox ? '' : 'Scratch Org・Sandboxでのみ実行できます。';
            AccountDeleteBatchWrapper current = new AccountDeleteBatchWrapper();
            Test.startTest();
            AccountDeleteBatchWrapper executed = service.checkExecutionConditions(
                current,
                new List<Account>(),
                ADMIN_PERMISSIONS
            );
            Test.stopTest();
            Assert.areEqual(expectedMessage, executed.errorMessage);
            Assert.areEqual(0, executed.failureCount);
        }
    }

    /**
     * 開始後に権限が取得できなくなった処理単位だけを失敗に加算
     */
    @IsTest
    static void testCheckExecutionConditions2() {
        System.runAs(testAdminUser) {
            AccountDeleteBatchWrapper current = new AccountDeleteBatchWrapper();
            current.successCount = 3;
            List<Account> scope = new List<Account>{ new Account(), new Account() };
            Test.startTest();
            AccountDeleteBatchWrapper wrapper = service.checkExecutionConditions(
                current,
                scope,
                new List<UserPermissionAccess>()
            );
            AccountDeleteBatchWrapper denied = service.checkStartConditions(current, new List<AsyncApexJob>(), null);
            Test.stopTest();
            Assert.isTrue(String.isNotBlank(wrapper.errorMessage));
            Assert.areEqual(wrapper.errorMessage, denied.errorMessage);
            Assert.areEqual(2, wrapper.failureCount);
            Assert.areEqual(2, wrapper.errorCounts.get('EXECUTION_BLOCKED'));
            Assert.areEqual(3, wrapper.successCount);
            Assert.areEqual(0, current.failureCount);
        }
    }

    /**
     * 部分成功を集計
     */
    @IsTest
    static void testAggregateDeleteResults1() {
        System.runAs(testAdminUser) {
            List<Account> accounts = createMixedAccounts();
            AccountDeleteBatchWrapper current = new AccountDeleteBatchWrapper();
            Test.startTest();
            List<Database.DeleteResult> results = deleteForResults(accounts);
            AccountDeleteBatchWrapper wrapper = service.aggregateDeleteResults(results, current);
            Test.stopTest();
            Assert.areEqual(1, wrapper.successCount);
            Assert.areEqual(1, wrapper.failureCount);
            Assert.areEqual(1, wrapper.errorCounts.get('ENTITY_IS_DELETED'));
            Assert.areEqual(0, current.successCount);
            Assert.areEqual(0, current.failureCount);
            Assert.isTrue(current.errorCounts.isEmpty());
            Integer accountCount = [
                SELECT COUNT()
                FROM Account
            ];
            Assert.areEqual(0, accountCount);
        }
    }

    /**
     * 引数の集計値だけを累積
     */
    @IsTest
    static void testAggregateDeleteResults2() {
        System.runAs(testAdminUser) {
            Account first = new Account(Name = '前半');
            insert first;
            Account second = new Account(Name = '後半');
            insert second;
            AccountDeleteBatchWrapper initial = new AccountDeleteBatchWrapper();
            Test.startTest();
            List<Database.DeleteResult> firstResults = deleteForResults(new List<Account>{ first });
            List<Database.DeleteResult> secondResults = deleteForResults(new List<Account>{ second });
            AccountDeleteBatchWrapper firstWrapper = service.aggregateDeleteResults(firstResults, initial);
            AccountDeleteBatchWrapper secondWrapper = service.aggregateDeleteResults(secondResults, firstWrapper);
            AccountDeleteBatchWrapper independent = service.aggregateDeleteResults(secondResults, initial);
            Test.stopTest();
            Assert.areEqual(2, secondWrapper.successCount);
            Assert.areEqual(1, firstWrapper.successCount);
            Assert.areEqual(1, independent.successCount);
            Assert.areEqual(0, initial.successCount);
        }
    }

    /**
     * 通知本文の件数・失敗理由の順序と非公開情報の除外を確認
     */
    @IsTest
    static void testBuildBody() {
        System.runAs(testAdminUser) {
            Test.startTest();
            verifyDeletionSummary();

            // コードの表示順と非公開情報の除外
            AccountDeleteBatchWrapper overflow = new AccountDeleteBatchWrapper();
            overflow.failureCount = 3;
            overflow.errorCounts.put('EXECUTION_BLOCKED', 2);
            overflow.errorCounts.put('DELETE_FAILED', 1);
            overflow.errorMessage = '非公開の理由';
            AsyncApexJob overflowJob = (AsyncApexJob) JSON.deserialize(
                '{"Id":"707000000000001","NumberOfErrors":0}',
                AsyncApexJob.class
            );
            String overflowBody = service.buildBody(overflowJob, overflow);
            Assert.isTrue(overflowBody.contains('ジョブID: ' + overflowJob.Id));
            Assert.isTrue(overflowBody.endsWith('DELETE_FAILED: 1件\nEXECUTION_BLOCKED: 2件'));
            Assert.isFalse(overflowBody.contains(overflow.errorMessage));

            // 部分成功時にも取引先と失敗理由を通知しない
            List<Account> accounts = createMixedAccounts();
            List<Database.DeleteResult> results = deleteForResults(accounts);
            AccountDeleteBatchWrapper partialWrapper = service.aggregateDeleteResults(
                results,
                new AccountDeleteBatchWrapper()
            );
            String expectedMessage = results[1].getErrors()[0].getMessage();
            AsyncApexJob partialJob = (AsyncApexJob) JSON.deserialize('{"NumberOfErrors":0}', AsyncApexJob.class);
            String partialBody = service.buildBody(partialJob, partialWrapper);
            Assert.isFalse(partialBody.contains(expectedMessage));
            Assert.isTrue(partialBody.contains('ENTITY_IS_DELETED: 1件'));
            for (Account account : accounts) {
                Assert.isFalse(partialBody.contains(String.valueOf(account.Id).left(15)));
                Assert.isFalse(partialBody.contains(account.Name));
            }
            Assert.isTrue(partialBody.contains('・削除対象:'));
            Test.stopTest();
        }
    }

    /**
     * 対象なしの完了結果を通知
     */
    @IsTest
    static void testFinishRun1() {
        System.runAs(testAdminUser) {
            AsyncApexJob job = (AsyncApexJob) JSON.deserialize(
                '{"Status":"Processing","NumberOfErrors":0}',
                AsyncApexJob.class
            );
            AccountDeleteBatchWrapper wrapper = new AccountDeleteBatchWrapper();
            Test.startTest();
            Boolean sent = service.finishRun(new List<AsyncApexJob>{ job }, wrapper);
            Assert.areEqual(1, Limits.getEmailInvocations());
            Test.stopTest();
            Assert.isTrue(sent);
        }
    }

    /**
     * ジョブ一覧が未設定または空の場合は通知しない
     */
    @IsTest
    static void testFinishRun2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // nullのジョブ一覧では通知不可
            AccountDeleteBatchWrapper missingWrapper = new AccountDeleteBatchWrapper();
            Boolean missingSent = service.finishRun(null, missingWrapper);
            Assert.areEqual(0, Limits.getEmailInvocations());
            Assert.isFalse(missingSent);

            // 空のジョブ一覧では通知不可
            AccountDeleteBatchWrapper emptyWrapper = new AccountDeleteBatchWrapper();
            Boolean emptySent = service.finishRun(new List<AsyncApexJob>(), emptyWrapper);
            Assert.areEqual(0, Limits.getEmailInvocations());
            Assert.isFalse(emptySent);
            Test.stopTest();
        }
    }

    /**
     * 未処理レコード件数を推測せず障害を通知
     */
    @IsTest
    static void testFinishRun3() {
        System.runAs(testAdminUser) {
            AsyncApexJob job = (AsyncApexJob) JSON.deserialize(
                '{"Status":"Processing","NumberOfErrors":1}',
                AsyncApexJob.class
            );
            AccountDeleteBatchWrapper wrapper = new AccountDeleteBatchWrapper();
            wrapper.successCount = 2;
            wrapper.failureCount = 1;
            Test.startTest();
            Boolean sent = service.finishRun(new List<AsyncApexJob>{ job }, wrapper);
            Test.stopTest();
            Assert.isTrue(sent);
        }
    }

    /**
     * 複数スコープの同じエラーコードを累積
     */
    @IsTest
    static void testAggregateDeleteResults3() {
        System.runAs(testAdminUser) {
            List<Account> accounts = createDeletedAccounts();
            AccountDeleteBatchWrapper initial = new AccountDeleteBatchWrapper();
            Test.startTest();
            List<Database.DeleteResult> results = deleteForResults(accounts);
            AccountDeleteBatchWrapper first = service.aggregateDeleteResults(
                new List<Database.DeleteResult>{ results[0] },
                initial
            );
            AccountDeleteBatchWrapper exact = service.aggregateDeleteResults(
                new List<Database.DeleteResult>{ results[1] },
                first
            );
            AccountDeleteBatchWrapper overflow = service.aggregateDeleteResults(
                new List<Database.DeleteResult>{ results[2] },
                exact
            );
            Test.stopTest();
            Assert.isTrue(initial.errorCounts.isEmpty());
            Assert.areEqual(1, first.errorCounts.get('ENTITY_IS_DELETED'));
            Assert.areEqual(3, overflow.errorCounts.get('ENTITY_IS_DELETED'));
            Assert.areEqual(3, overflow.failureCount);
        }
    }

    /**
     * 法人取引先と個人取引先を一緒に削除
     */
    @IsTest
    static void testAggregateDeleteResults4() {
        System.runAs(testAdminUser) {
            Account business = createAccount('法人混在');
            insert business;
            List<Account> targets = new List<Account>{ business };
            Id contactId;
            Id personTypeId = findPersonRecordType();
            if (personTypeId != null) {
                Account person = createPersonAccount(personTypeId);
                targets.add(person);
                contactId = getPersonContactId(person.Id);
            }
            Test.startTest();
            List<Database.DeleteResult> results = deleteForResults(targets);
            AccountDeleteBatchWrapper wrapper = service.aggregateDeleteResults(
                results,
                new AccountDeleteBatchWrapper()
            );
            Test.stopTest();
            Assert.areEqual(targets.size(), wrapper.successCount);
            Assert.areEqual(0, wrapper.failureCount);
            if (contactId != null) {
                List<Contact> contacts = [SELECT IsDeleted FROM Contact WHERE Id = :contactId ALL ROWS];
                Assert.areEqual(1, contacts.size());
                Assert.isTrue(contacts[0].IsDeleted);
            }
        }
    }

    /**
     * 削除件数がゼロの場合や失敗がない場合の通知本文を確認
     */
    private static void verifyDeletionSummary() {
        // 対象なしの完了結果を通知
        AsyncApexJob job = (AsyncApexJob) JSON.deserialize(
            '{"Status":"Processing","NumberOfErrors":0}',
            AsyncApexJob.class
        );
        AccountDeleteBatchWrapper wrapper = new AccountDeleteBatchWrapper();

        String body = service.buildBody(job, wrapper);

        Assert.isTrue(body.contains('削除成功件数（確定済み）: 0'));
        Assert.isTrue(body.endsWith('なし'));
        Assert.isFalse(body.contains('JOB_NOT_FULLY_PROCESSED'));
        Assert.isTrue(body.contains('実行可能な環境: Scratch Org・Sandbox'));
        Assert.isTrue(body.contains('必要な権限: すべてのデータの編集、取引先の参照・削除権限'));
        Assert.isTrue(body.contains('バッチ開始時に実行ユーザーが参照できる取引先全件（法人・個人取引先を含む）'));
        Assert.isTrue(body.contains('実行ユーザーのレコード削除権限を適用'));
        Assert.isTrue(body.contains('通常削除（ごみ箱の完全削除は行わない）'));

        // 未処理レコード件数を推測せず障害を通知
        job = (AsyncApexJob) JSON.deserialize('{"Status":"Processing","NumberOfErrors":1}', AsyncApexJob.class);
        wrapper = new AccountDeleteBatchWrapper();
        wrapper.successCount = 2;
        wrapper.failureCount = 1;

        body = service.buildBody(job, wrapper);

        Assert.isTrue(body.contains('削除失敗件数（確定済み）: 1'));
        Assert.isTrue(body.contains('削除成功件数（確定済み）: 2'));
        Assert.isTrue(body.contains('JOB_NOT_FULLY_PROCESSED'));
        Assert.isTrue(wrapper.errorCounts.isEmpty());
    }

    /**
     * テスト内で実際のDML結果を準備
     * @param accounts 削除結果を取得するテストデータ
     * @return 個別の削除結果
     */
    private static List<Database.DeleteResult> deleteForResults(List<Account> accounts) {
        List<Database.DeleteResult> results = Database.delete(accounts, false, AccessLevel.USER_MODE);
        return results;
    }

    /**
     * 再削除で失敗する取引先3件の作成
     * @return 再削除で失敗する取引先3件の作成
     */
    private static List<Account> createDeletedAccounts() {
        List<Account> accounts = new List<Account>{
            createAccount('失敗A'),
            createAccount('失敗B'),
            createAccount('失敗C')
        };
        insert accounts;
        delete accounts;
        return accounts;
    }

    /**
     * 削除できる取引先と削除済みの取引先を準備
     * @return 成功と失敗を一件ずつ返す削除対象
     */
    private static List<Account> createMixedAccounts() {
        Account good = createAccount('非公開テスト成功先');
        insert good;
        Account gone = createAccount('削除済み');
        insert gone;
        delete gone;
        return new List<Account>{ good, gone };
    }

    /**
     * 削除結果を確認するための未保存の取引先
     * @param accountName 取引先名
     * @return 未保存の取引先
     */
    private static Account createAccount(String accountName) {
        Account accountRecord = new Account();
        accountRecord.Name = accountName;
        return accountRecord;
    }

    /**
     * 個人取引先に対応する取引先責任者のIDを取得
     * @param personId 個人取引先ID
     * @return 連動削除の確認対象となる取引先責任者ID
     */
    private static Id getPersonContactId(Id personId) {
        SObject person = Database.queryWithBinds(
            'SELECT PersonContactId FROM Account WHERE Id = :personId',
            new Map<String, Object>{ 'personId' => personId },
            AccessLevel.USER_MODE
        )[0];
        Id contactId = (Id) person.get('PersonContactId');
        Assert.isNotNull(contactId);
        return contactId;
    }

    /**
     * 実行ユーザーが利用可能な個人取引先レコードタイプの取得
     * @return 有効かつ利用可能なレコードタイプのID。該当なしの場合はnull
     */
    private static Id findPersonRecordType() {
        Schema.DescribeSObjectResult info = Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED);
        if (!info.fields.getMap().containsKey('IsPersonAccount')) {
            return null;
        }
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
     * 連動削除の検証に使う個人取引先を登録
     * @param personTypeId 利用可能な個人取引先レコードタイプID
     * @return 登録済みの個人取引先
     */
    private static Account createPersonAccount(Id personTypeId) {
        Account person = new Account();
        person.put('RecordTypeId', personTypeId);
        person.put('LastName', '削除確認用');
        insert person;
        return person;
    }
}