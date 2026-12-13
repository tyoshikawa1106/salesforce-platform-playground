/**
 * 取引先一括削除バッチ
 */
@IsTest
private with sharing class AccountDeleteBatchServiceTest {

    private static AccountDeleteBatchService service = new AccountDeleteBatchService();

    private static User testUser = new User(Id = UserInfo.getUserId());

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
        PermissionSet access = new PermissionSet(Name = 'AccountDeleteTestAccess', Label = '取引先削除テスト用');
        insert access;
        insert new SetupEntityAccess(ParentId = access.Id, SetupEntityId = permissions[0].Id);
        insert new PermissionSetAssignment(AssigneeId = testUser.Id, PermissionSetId = access.Id);
    }

    @IsTest
    static void testGetBlockMessageForConditions1() {
        System.runAs(testUser) {
            Test.startTest();
            // 実行可能時に前回の拒否理由を解除
            String message = service.getBlockMessageForConditions(true, true, true);
            Assert.areEqual('', message, '開発環境かつ必要な権限があれば実行を許可');

            // 権限判定値だけで拒否理由と判定の優先順位を確認
            String noFeature = service.getBlockMessageForConditions(true, false, true);
            String noCrud = service.getBlockMessageForConditions(true, true, false);
            String environmentFirst = service.getBlockMessageForConditions(false, false, false);
            String featureFirst = service.getBlockMessageForConditions(true, false, false);

            Assert.areEqual('取引先一括削除の利用権限がありません。', noFeature, 'カスタム権限がなければ拒否');
            Assert.areEqual('取引先の参照・削除権限が必要です。', noCrud, '参照・削除の両方を持たなければ拒否');
            Assert.areEqual('Scratch Org・Developer Edition・Sandboxでのみ実行できます。', environmentFirst, '環境による拒否を最優先');
            Assert.areEqual(noFeature, featureFirst, 'CRUDよりカスタム権限の拒否を優先');
            Test.stopTest();
        }
    }

    /**
     * 実行可能時に前回の拒否理由を解除
     */
    @IsTest
    static void testApplyStartConditions1() {
        System.runAs(testUser) {
            AccountDeleteBatchWrapper current = new AccountDeleteBatchWrapper();
            current.failureCount = 2;
            current.errorMessage = '以前のエラー';
            Test.startTest();
            String message = service.getBlockMessageForConditions(true, true, true);
            AccountDeleteBatchWrapper started = service.applyStartConditions(current, message);
            Assert.areEqual('', started.errorMessage, '開始時の判定も最新の条件を使う');
            Test.stopTest();
        }
    }

    /**
     * 実行可能時に前回の拒否理由を解除
     */
    @IsTest
    static void testApplyExecutionConditions1() {
        System.runAs(testUser) {
            AccountDeleteBatchWrapper current = new AccountDeleteBatchWrapper();
            current.failureCount = 2;
            current.errorMessage = '以前のエラー';
            Test.startTest();
            String message = service.getBlockMessageForConditions(true, true, true);
            AccountDeleteBatchWrapper wrapper = service.applyExecutionConditions(current, new List<Account>(), message);
            Test.stopTest();
            Assert.areEqual('', wrapper.errorMessage, '現在の条件を満たせばエラーを解消');
            Assert.areEqual(2, wrapper.failureCount, '実行可能な対象を失敗に加算しない');
            Assert.areEqual('以前のエラー', current.errorMessage, '入力の状態を変更しない');
        }
    }

    /**
     * 現在の組織環境に応じた実行可否
     */
    @IsTest
    static void testGetBlockMessage() {
        setupDeleteAccess();

        System.runAs(testUser) {
            Boolean developmentEnvironment = OrgEnvironment.isDevelopmentEnvironment();
            String expectedMessage = developmentEnvironment ? '' : 'Scratch Org・Developer Edition・Sandboxでのみ実行できます。';
            Test.startTest();
            String message = service.getBlockMessage();
            Test.stopTest();
            Assert.areEqual(expectedMessage, message, '公開入口は実際の組織環境で判定');
        }
    }

    /**
     * 現在の組織環境に応じた実行可否
     */
    @IsTest
    static void testCheckStartConditions() {
        setupDeleteAccess();

        System.runAs(testUser) {
            Boolean developmentEnvironment = OrgEnvironment.isDevelopmentEnvironment();
            String expectedMessage = developmentEnvironment ? '' : 'Scratch Org・Developer Edition・Sandboxでのみ実行できます。';
            AccountDeleteBatchWrapper current = new AccountDeleteBatchWrapper();
            Test.startTest();
            AccountDeleteBatchWrapper started = service.checkStartConditions(current, new List<AsyncApexJob>());
            AccountDeleteBatchWrapper blocked = service.checkStartConditions(current, new List<AsyncApexJob>{ new AsyncApexJob() });
            Assert.areEqual(developmentEnvironment ? '実行中の取引先削除があります。' : expectedMessage, blocked.errorMessage, '他のジョブがあれば開始拒否');
            Test.stopTest();
            Assert.areEqual(expectedMessage, started.errorMessage, '開始時も実際の環境制限を適用');
            Assert.areEqual(0, started.failureCount, '開始時に対象件数を推測しない');
        }
    }

    /**
     * 現在の組織環境に応じた実行可否
     */
    @IsTest
    static void testCheckExecutionConditions() {
        setupDeleteAccess();

        System.runAs(testUser) {
            Boolean developmentEnvironment = OrgEnvironment.isDevelopmentEnvironment();
            String expectedMessage = developmentEnvironment ? '' : 'Scratch Org・Developer Edition・Sandboxでのみ実行できます。';
            AccountDeleteBatchWrapper current = new AccountDeleteBatchWrapper();
            Test.startTest();
            AccountDeleteBatchWrapper executed = service.checkExecutionConditions(current, new List<Account>());
            Test.stopTest();
            Assert.areEqual(expectedMessage, executed.errorMessage, '削除直前も実際の環境制限を適用');
            Assert.areEqual(0, executed.failureCount, '空スコープの失敗件数を増やさない');
        }
    }

    /**
     * 部分成功を集計
     */
    @IsTest
    static void testAggregateDeleteResults1() {

        System.runAs(testUser) {
            List<Account> accounts = createMixedAccounts();
            AccountDeleteBatchWrapper current = new AccountDeleteBatchWrapper();
            Test.startTest();
            List<Database.DeleteResult> results = deleteForResults(accounts);
            AccountDeleteBatchWrapper wrapper = service.aggregateDeleteResults(results, current);
            Test.stopTest();
            Assert.areEqual(1, wrapper.successCount, '成功したAccountだけを加算');
            Assert.areEqual(1, wrapper.failureCount, '削除済みAccountは失敗一件');
            Assert.areEqual(1, wrapper.errorCounts.get('ENTITY_IS_DELETED'), '失敗したレコードのコードを集計');
            Assert.areEqual(0, current.successCount, '引数の成功件数を変更しない');
            Assert.areEqual(0, current.failureCount, '引数の失敗件数を変更しない');
            Assert.isTrue(current.errorCounts.isEmpty(), '引数の集計を変更しない');
            Integer accountCount = [
                SELECT
                     COUNT()
                FROM
                    Account
            ];
            Assert.areEqual(0, accountCount, '正常レコードの削除を維持');
        }
    }

    /**
     * 引数の集計値だけを累積
     */
    @IsTest
    static void testAggregateDeleteResults2() {

        System.runAs(testUser) {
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
            Assert.areEqual(2, secondWrapper.successCount, '引数で渡した件数を累積');
            Assert.areEqual(1, firstWrapper.successCount, '以前の戻り値を変更しない');
            Assert.areEqual(1, independent.successCount, 'Service内に以前の件数を保持しない');
            Assert.areEqual(0, initial.successCount, '最初の入力値を変更しない');
        }
    }

    @IsTest
    static void testBuildBody1() {
        System.runAs(testUser) {
            Test.startTest();
            // 対象なしの完了結果を通知
            AsyncApexJob job = (AsyncApexJob) JSON.deserialize('{"Status":"Processing","NumberOfErrors":0}', AsyncApexJob.class);
            AccountDeleteBatchWrapper wrapper = new AccountDeleteBatchWrapper();

            String body = service.buildBody(job, wrapper);

            Assert.isTrue(body.contains('削除成功件数（確定済み）: 0'), '0件を表示');
            Assert.isTrue(body.endsWith('なし'), '失敗がないことを明記');
            Assert.isFalse(body.contains('JOB_NOT_FULLY_PROCESSED'), 'Processingを失敗としない');
            Assert.isTrue(body.contains('実行可能な環境: Scratch Org・Developer Edition・Sandbox'), '実行できる環境を通知');
            Assert.isTrue(body.contains('必要な権限: 取引先一括削除の利用権限、および取引先の参照・削除権限'), '必要な権限を通知');
            Assert.isTrue(body.contains('バッチ開始時に実行ユーザーが参照できる取引先全件（法人・個人取引先を含む）'), '削除対象の範囲を通知');
            Assert.isTrue(body.contains('実行ユーザーのレコード削除権限を適用'), 'レコード単位の権限適用を通知');
            Assert.isTrue(body.contains('通常削除（ごみ箱の完全削除は行わない）'), '削除方式を通知');

            // 未処理レコード件数を推測せず障害を通知
            job = (AsyncApexJob) JSON.deserialize('{"Status":"Processing","NumberOfErrors":1}', AsyncApexJob.class);
            wrapper = new AccountDeleteBatchWrapper();
            wrapper.successCount = 2;
            wrapper.failureCount = 1;

            body = service.buildBody(job, wrapper);

            Assert.isTrue(body.contains('削除失敗件数（確定済み）: 1'), 'ジョブのエラー数をレコード件数として加算しない');
            Assert.isTrue(body.contains('削除成功件数（確定済み）: 2'), '渡された成功件数を通知');
            Assert.isTrue(body.contains('JOB_NOT_FULLY_PROCESSED'), 'ジョブの処理エラーを理由として通知');
            Assert.isTrue(wrapper.errorCounts.isEmpty(), '通知用の追加情報で引数を変更しない');
            Test.stopTest();
        }
    }

    /**
     * 対象なしの完了結果を通知
     */
    @IsTest
    static void testFinishRun1() {
        System.runAs(testUser) {
            AsyncApexJob job = (AsyncApexJob) JSON.deserialize('{"Status":"Processing","NumberOfErrors":0}', AsyncApexJob.class);
            AccountDeleteBatchWrapper wrapper = new AccountDeleteBatchWrapper();
            Test.startTest();
            Boolean sent = service.finishRun(new List<AsyncApexJob>{ job }, wrapper);
            Assert.areEqual(1, Limits.getEmailInvocations(), '0件でも通知');
            Test.stopTest();
            Assert.isTrue(sent, 'Serviceは送信受付結果を返す');
        }
    }

    /**
     * nullのジョブ一覧では通知不可
     */
    @IsTest
    static void testFinishRun2() {

        System.runAs(testUser) {
            AccountDeleteBatchWrapper wrapper = new AccountDeleteBatchWrapper();
            Test.startTest();
            Boolean sent = service.finishRun(null, wrapper);
            Assert.areEqual(0, Limits.getEmailInvocations(), 'ジョブ情報なしではメール送信しない');
            Test.stopTest();
            Assert.isFalse(sent, 'nullのリストは通知不可として返す');
        }
    }

    /**
     * 空のジョブ一覧では通知不可
     */
    @IsTest
    static void testFinishRun3() {

        System.runAs(testUser) {
            AccountDeleteBatchWrapper wrapper = new AccountDeleteBatchWrapper();
            Test.startTest();
            Boolean sent = service.finishRun(new List<AsyncApexJob>(), wrapper);
            Assert.areEqual(0, Limits.getEmailInvocations(), 'ジョブ情報なしではメール送信しない');
            Test.stopTest();
            Assert.isFalse(sent, '空のリストは通知不可として返す');
        }
    }

    /**
     * 未処理レコード件数を推測せず障害を通知
     */
    @IsTest
    static void testFinishRun4() {
        System.runAs(testUser) {
            AsyncApexJob job = (AsyncApexJob) JSON.deserialize('{"Status":"Processing","NumberOfErrors":1}', AsyncApexJob.class);
            AccountDeleteBatchWrapper wrapper = new AccountDeleteBatchWrapper();
            wrapper.successCount = 2;
            wrapper.failureCount = 1;
            Test.startTest();
            Boolean sent = service.finishRun(new List<AsyncApexJob>{ job }, wrapper);
            Test.stopTest();
            Assert.isTrue(sent, '処理障害があっても通知を受け付ける');
        }
    }

    /**
     * 本番相当の環境で開始と実行を拒否し、拒否件数を集計
     */
    @IsTest
    static void testGetBlockMessageForConditions2() {
        AccountDeleteBatchService blockedService = new AccountDeleteBatchService();

        System.runAs(testUser) {
            String expectedMessage = 'Scratch Org・Developer Edition・Sandboxでのみ実行できます。';
            Test.startTest();
            String message = blockedService.getBlockMessageForConditions(false, true, true);
            Assert.areEqual(expectedMessage, blockedService.getBlockMessageForConditions(null, true, true), '判定不能な環境も拒否');
            Test.stopTest();
            Assert.areEqual(expectedMessage, message, '本番相当の環境は権限にかかわらず拒否');
        }
    }

    /**
     * 本番相当の環境で開始と実行を拒否し、拒否件数を集計
     */
    @IsTest
    static void testApplyStartConditions2() {
        AccountDeleteBatchService blockedService = new AccountDeleteBatchService();

        System.runAs(testUser) {
            AccountDeleteBatchWrapper current = new AccountDeleteBatchWrapper();
            current.successCount = 2;
            current.failureCount = 1;
            String expectedMessage = 'Scratch Org・Developer Edition・Sandboxでのみ実行できます。';
            Test.startTest();
            String message = blockedService.getBlockMessageForConditions(false, true, true);
            AccountDeleteBatchWrapper started = blockedService.applyStartConditions(current, message);
            Test.stopTest();
            Assert.areEqual(expectedMessage, started.errorMessage, '開始時に環境の拒否理由を保持');
            Assert.areEqual(1, started.failureCount, '開始時は対象件数を推測して加算しない');
            Assert.areEqual(0, started.errorCounts.get('START_BLOCKED'), '件数不明の開始拒否を記録');
        }
    }

    /**
     * 本番相当の環境で開始と実行を拒否し、拒否件数を集計
     */
    @IsTest
    static void testApplyExecutionConditions2() {
        AccountDeleteBatchService blockedService = new AccountDeleteBatchService();

        System.runAs(testUser) {
            AccountDeleteBatchWrapper current = new AccountDeleteBatchWrapper();
            current.successCount = 2;
            current.failureCount = 1;
            String expectedMessage = 'Scratch Org・Developer Edition・Sandboxでのみ実行できます。';
            String accountPrefix = Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix();
            List<Account> accounts = new List<Account>{
                new Account(Id = Id.valueOf(accountPrefix + '000000000001'), Name = '拒否A'),
                new Account(Id = Id.valueOf(accountPrefix + '000000000002'), Name = '拒否B'),
                new Account(Id = Id.valueOf(accountPrefix + '000000000003'), Name = '失敗C')
            };
            Test.startTest();
            String message = blockedService.getBlockMessageForConditions(false, true, true);
            AccountDeleteBatchWrapper wrapper = blockedService.applyExecutionConditions(current, accounts, message);
            Test.stopTest();
            Assert.areEqual(expectedMessage, wrapper.errorMessage, '削除直前にも環境の拒否理由を保持');
            Assert.areEqual(4, wrapper.failureCount, '削除できなかったスコープ全件を失敗に加算');
            Assert.areEqual(2, wrapper.successCount, '以前の成功件数は維持');
            Assert.areEqual(3, wrapper.errorCounts.get('EXECUTION_BLOCKED'), '拒否された全件を集計');
            Assert.areEqual(1, current.failureCount, '入力値を変更しない');
            Assert.areEqual('', current.errorMessage, '入力のエラーメッセージを変更しない');
            Assert.isTrue(current.errorCounts.isEmpty(), '入力の集計を変更しない');
        }
    }

    /**
     * 複数スコープの同じエラーコードを累積
     */
    @IsTest
    static void testAggregateDeleteResults3() {
        AccountDeleteBatchService boundedService = new AccountDeleteBatchService();

        System.runAs(testUser) {
            List<Account> accounts = createDeletedAccounts();
            AccountDeleteBatchWrapper initial = new AccountDeleteBatchWrapper();
            Test.startTest();
            List<Database.DeleteResult> results = deleteForResults(accounts);
            AccountDeleteBatchWrapper first = boundedService.aggregateDeleteResults(
                new List<Database.DeleteResult>{ results[0] }, initial
            );
            AccountDeleteBatchWrapper exact = boundedService.aggregateDeleteResults(
                new List<Database.DeleteResult>{ results[1] }, first
            );
            AccountDeleteBatchWrapper overflow = boundedService.aggregateDeleteResults(
                new List<Database.DeleteResult>{ results[2] }, exact
            );
            Test.stopTest();
            Assert.isTrue(initial.errorCounts.isEmpty(), '入力状態を変更しない');
            Assert.areEqual(1, first.errorCounts.get('ENTITY_IS_DELETED'), '最初の集計は独立');
            Assert.areEqual(3, overflow.errorCounts.get('ENTITY_IS_DELETED'), '全スコープの件数を加算');
            Assert.areEqual(3, overflow.failureCount, '全失敗件数を保持');
        }
    }

    /**
     * コードの表示順と非公開情報の除外
     */
    @IsTest
    static void testBuildBody2() {
        AccountDeleteBatchService boundedService = new AccountDeleteBatchService();

        System.runAs(testUser) {
            AccountDeleteBatchWrapper overflow = new AccountDeleteBatchWrapper();
            overflow.failureCount = 3;
            overflow.errorCounts.put('EXECUTION_BLOCKED', 2);
            overflow.errorCounts.put('DELETE_FAILED', 1);
            overflow.errorMessage = '非公開の理由';
            Test.startTest();
            AsyncApexJob job = (AsyncApexJob) JSON.deserialize('{"Id":"707000000000001","NumberOfErrors":0}', AsyncApexJob.class);
            String body = boundedService.buildBody(job, overflow);
            Test.stopTest();
            Assert.isTrue(body.contains('ジョブID: ' + job.Id), 'ジョブを特定できる');
            Assert.isTrue(body.endsWith('DELETE_FAILED: 1件\nEXECUTION_BLOCKED: 2件'), 'コード順に件数だけ表示');
            Assert.isFalse(body.contains(overflow.errorMessage), 'メッセージは通知しない');
        }
    }

    /**
     * 法人取引先と個人取引先を一緒に削除
     */
    @IsTest
    static void testAggregateDeleteResults4() {

        System.runAs(testUser) {
            Boolean enabled = Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED)
                .fields.getMap()
                .containsKey('IsPersonAccount');
            if (!enabled) {
                Test.startTest();
                Assert.isFalse(enabled, '個人取引先無効環境では専用項目へ依存しない');
                Test.stopTest();
                return;
            }
            List<SObject> recordTypes = Database.query(
                'SELECT' +
                ' Id ' +
                'FROM' +
                ' RecordType ' +
                'WHERE' +
                ' SObjectType = \'Account\' ' +
                'AND' +
                ' IsPersonType = true ' +
                'LIMIT 1'
            );
            Assert.isFalse(recordTypes.isEmpty(), '有効環境には個人取引先レコードタイプが必要');
            Account person = new Account();
            person.put('RecordTypeId', recordTypes[0].get('Id'));
            person.put('LastName', '削除確認用');
            insert person;
            Id personId = person.Id;
            List<SObject> people = Database.queryWithBinds(
                'SELECT' +
                ' PersonContactId ' +
                'FROM' +
                ' Account ' +
                'WHERE' +
                ' Id = :personId',
                new Map<String, Object>{ 'personId' => personId },
                AccessLevel.USER_MODE
            );
            Id contactId = (Id) people[0].get('PersonContactId');
            Account business = new Account(Name = '法人混在');
            insert business;

            Test.startTest();
            List<Database.DeleteResult> results = deleteForResults(new List<Account>{ person, business });
            AccountDeleteBatchWrapper wrapper = service.aggregateDeleteResults(results, new AccountDeleteBatchWrapper());
            Test.stopTest();
            Assert.areEqual(2, wrapper.successCount, '関連Contact分は加算しない');
            Assert.areEqual(0, wrapper.failureCount, '混在しても正常削除');
            List<Contact> contacts = [
                SELECT
                     IsDeleted
                FROM
                    Contact
                WHERE
                    Id =: contactId
                ALL ROWS
            ];
            Assert.areEqual(1, contacts.size(), '対応Contactの削除状態を確認');
            Assert.isTrue(contacts[0].IsDeleted, '対応Contactも連動削除');
        }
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
            new Account(Name = '失敗A'), new Account(Name = '失敗B'), new Account(Name = '失敗C')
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
        Account good = new Account(Name = '非公開テスト成功先');
        insert good;
        Account gone = new Account(Name = '削除済み');
        insert gone;
        delete gone;
        return new List<Account>{ good, gone };
    }

    /**
     * 部分成功時にも取引先と失敗理由を通知しない
     */
    @IsTest
    static void testBuildBody3() {
        System.runAs(testUser) {
            List<Account> accounts = createMixedAccounts();
            List<Database.DeleteResult> results = deleteForResults(accounts);
            AccountDeleteBatchWrapper wrapper = service.aggregateDeleteResults(results, new AccountDeleteBatchWrapper());
            Test.startTest();
            String expectedMessage = results[1].getErrors()[0].getMessage();
            AsyncApexJob job = (AsyncApexJob) JSON.deserialize('{"NumberOfErrors":0}', AsyncApexJob.class);
            String body = service.buildBody(job, wrapper);
            Test.stopTest();
            Assert.isFalse(body.contains(expectedMessage), 'DMLの詳細は通知しない');
            Assert.isTrue(body.contains('ENTITY_IS_DELETED: 1件'), 'エラーコードを集計');
            for (Account account : accounts) {
                Assert.isFalse(body.contains(String.valueOf(account.Id).left(15)), '取引先IDは通知しない');
                Assert.isFalse(body.contains(account.Name), '取引先名は通知しない');
            }
            Assert.isTrue(body.contains('・削除対象:'), '条件は箇条書き');
        }
    }
}
