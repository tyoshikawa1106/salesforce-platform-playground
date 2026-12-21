/**
 * テストデータ削除バッチ
 */
@IsTest
private with sharing class TestDataDeleteBatchServiceTest {
    private static TestDataDeleteBatchService service = new TestDataDeleteBatchService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 削除段階の切り替えと集計値の引き継ぎを確認
     */
    @IsTest
    static void testCreateNext() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 全体の集計値を引き継ぎ、次の削除対象の集計を初期化
            // 価格の段階と次の対象をまたいでも全体件数を保持
            TestDataDeleteBatchWrapper totalsCurrent = new TestDataDeleteBatchWrapper();
            totalsCurrent.position = totalsCurrent.objectNames.indexOf('PricebookEntry');
            totalsCurrent.totalSuccessCount = 27;
            totalsCurrent.totalFailureCount = 2;

            TestDataDeleteBatchWrapper standard = service.createNext(totalsCurrent);
            TestDataDeleteBatchWrapper product = service.createNext(standard);

            Assert.areEqual(27, product.totalSuccessCount);
            Assert.areEqual(2, product.totalFailureCount);
            Assert.areEqual(0, product.successCount);

            // 一段階だけ進め集計を初期化
            TestDataDeleteBatchWrapper first = new TestDataDeleteBatchWrapper();
            first.successCount = 200;
            TestDataDeleteBatchWrapper totalsNext = service.createNext(first);
            Assert.areEqual(1, totalsNext.position);
            Assert.areEqual(0, totalsNext.successCount);
            Assert.areEqual(0, first.position);

            // カスタム価格の次に標準価格へ進む
            totalsCurrent = new TestDataDeleteBatchWrapper();
            totalsCurrent.position = totalsCurrent.objectNames.indexOf('PricebookEntry');
            totalsCurrent.successCount = 3;

            totalsNext = service.createNext(totalsCurrent);

            Assert.areEqual(totalsCurrent.position, totalsNext.position);
            Assert.isTrue(totalsNext.standardPricePhase);
            Assert.isTrue(new TestDataDeleteBatchWrapper(totalsNext).standardPricePhase);
            Assert.areEqual(0, totalsNext.successCount);
            Assert.isFalse(totalsCurrent.standardPricePhase);

            // 標準価格の次に商品へ進む
            TestDataDeleteBatchWrapper productsCurrent = new TestDataDeleteBatchWrapper();
            productsCurrent.position = productsCurrent.objectNames.indexOf('PricebookEntry');
            productsCurrent.standardPricePhase = true;
            TestDataDeleteBatchWrapper productsNext = service.createNext(productsCurrent);
            Assert.areEqual('Product2', productsNext.objectNames[productsNext.position]);
            Assert.isFalse(productsNext.standardPricePhase);
            Test.stopTest();
        }
    }

    /**
     * 削除の完了と途中停止を区別して結果メールを作成
     */
    @IsTest
    static void testBuildResultMail() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 価格の段階と次の対象をまたいでも全体件数を保持
            TestDataDeleteBatchWrapper current = new TestDataDeleteBatchWrapper();
            current.position = current.objectNames.indexOf('PricebookEntry');
            current.totalSuccessCount = 27;
            current.totalFailureCount = 2;

            TestDataDeleteBatchWrapper standard = service.createNext(current);
            TestDataDeleteBatchWrapper product = service.createNext(standard);
            Messaging.SingleEmailMessage mail = service.buildResultMail(
                product,
                '途中停止',
                'PricebookEntry: 削除失敗'
            );

            Assert.areEqual('テストデータ一括削除: 途中停止', mail.getSubject());
            Assert.isTrue(mail.getPlainTextBody().contains('27件'));
            Assert.isTrue(mail.getPlainTextBody().contains('2件'));
            Assert.isTrue(mail.getPlainTextBody().contains('PricebookEntry: 削除失敗'));
            Assert.areEqual(testAdminUser.Id, mail.getTargetObjectId());

            // 正常終了時のメール本文
            current = new TestDataDeleteBatchWrapper();

            mail = service.buildResultMail(current, '完了', '最後の対象まで処理を終了しました。');

            Assert.areEqual('テストデータ一括削除: 完了', mail.getSubject());
            Assert.isFalse(mail.getPlainTextBody().contains('停止理由'));
            Assert.isFalse(mail.getSaveAsActivity());
            Test.stopTest();
        }
    }

    /**
     * 組織と権限、ファイル処理の条件に応じた実行可否を確認
     */
    @IsTest
    static void testCheckExecution() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 組織種別、実効権限、削除対象に応じた実行可否を確認
            // 本番環境を拒否
            TestDataDeleteBatchWrapper environmentResult = service.checkExecution(
                new TestDataDeleteBatchWrapper(),
                access(true),
                TestDataDeleteService.Environment.DISALLOWED
            );
            Assert.isNotNull(environmentResult.errorMessage);
            Assert.isTrue(environmentResult.errorMessage.contains('Scratch Org・Sandbox'));

            // 実効権限不足を拒否
            environmentResult = service.checkExecution(
                new TestDataDeleteBatchWrapper(),
                access(false),
                TestDataDeleteService.Environment.SANDBOX
            );
            Assert.isTrue(environmentResult.errorMessage.contains('権限'));

            // 変更された削除計画を拒否
            TestDataDeleteBatchWrapper environmentPlan = new TestDataDeleteBatchWrapper();
            environmentPlan.objectNames[0] = 'User';
            environmentResult = service.checkExecution(
                environmentPlan,
                access(true),
                TestDataDeleteService.Environment.SANDBOX
            );
            Assert.isTrue(environmentResult.errorMessage.contains('不正'));

            // 実行可能な取引先削除段階を許可
            environmentPlan = new TestDataDeleteBatchWrapper();
            environmentPlan.position = environmentPlan.objectNames.indexOf('Account');
            environmentResult = service.checkExecution(
                environmentPlan,
                access(true),
                TestDataDeleteService.Environment.SANDBOX
            );
            Assert.areEqual('', environmentResult.errorMessage);
            Assert.isTrue(environmentResult.targetObjectExists);

            // ファイル処理の実行条件と既存の停止理由の保持を確認
            // 全ファイル照会権限なしでもファイル削除段階を許可
            TestDataDeleteBatchWrapper filesPlan = new TestDataDeleteBatchWrapper();
            filesPlan.position = filesPlan.objectNames.indexOf('ContentDocument');

            TestDataDeleteBatchWrapper filesResult = service.checkExecution(
                filesPlan,
                access(true),
                TestDataDeleteService.Environment.SANDBOX
            );

            Assert.areEqual('', filesResult.errorMessage);

            // 拒否済みの計画と組織に存在しない機能を区別
            TestDataDeleteBatchWrapper current = new TestDataDeleteBatchWrapper();
            current.errorMessage = '前のスコープで停止';

            TestDataDeleteBatchWrapper rejected = service.checkExecution(
                current,
                new List<UserPermissionAccess>(),
                TestDataDeleteService.Environment.SANDBOX
            );
            Assert.areEqual(current.errorMessage, rejected.errorMessage);
            Test.stopTest();
        }
    }

    /**
     * 未処理の例外や削除対象の残存を停止理由に反映
     */
    @IsTest
    static void testGetStopReason1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 未処理のスコープ例外で後続を停止
            List<AsyncApexJob> jobs = new List<AsyncApexJob>{
                (AsyncApexJob) JSON.deserialize('{"NumberOfErrors":1}', AsyncApexJob.class)
            };
            String reason = service.getStopReason(new TestDataDeleteBatchWrapper(), jobs, 0);
            Assert.isTrue(reason.contains('未処理'));

            // 残存レコードがあれば後続を停止
            jobs = new List<AsyncApexJob>{
                (AsyncApexJob) JSON.deserialize('{"NumberOfErrors":0}', AsyncApexJob.class)
            };
            reason = service.getStopReason(new TestDataDeleteBatchWrapper(), jobs, 1);
            Assert.isTrue(reason.contains('残って'));

            // 拒否済みの計画と組織に存在しない機能を区別
            TestDataDeleteBatchWrapper current = new TestDataDeleteBatchWrapper();
            current.errorMessage = '前のスコープで停止';

            Assert.areEqual(current.errorMessage, service.getStopReason(current, new List<AsyncApexJob>(), 0));

            // 価格削除の順序と完了時の継続可否を確認
            TestDataDeleteBatchWrapper plan = new TestDataDeleteBatchWrapper();
            plan.position = plan.objectNames.indexOf('PricebookEntry');
            AsyncApexJob job = (AsyncApexJob) JSON.deserialize('{"NumberOfErrors":0}', AsyncApexJob.class);

            plan.standardPricePhase = true;
            plan.position = plan.objectNames.indexOf('Account');
            Assert.areEqual('', service.getStopReason(plan, new List<AsyncApexJob>{ job }, 0));
            Test.stopTest();
        }
    }

    /**
     * 削除の成否を集計し、元の集計結果を変更しない
     */
    @IsTest
    static void testAggregateResults() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Account first = new Account(Name = '削除可能');
            insert first;
            Account gone = new Account(Name = '削除済み');
            insert gone;
            delete gone;
            List<Database.DeleteResult> results = Database.delete(new List<Account>{ first, gone }, false);
            TestDataDeleteBatchWrapper original = new TestDataDeleteBatchWrapper();
            TestDataDeleteBatchWrapper result = service.aggregateResults(original, results);
            Assert.areEqual(1, result.successCount);
            Assert.areEqual(1, result.failureCount);
            Assert.areEqual(0, original.successCount);
            Assert.isTrue(result.errorCodes.contains('ENTITY_IS_DELETED'));
            Test.stopTest();
        }
    }

    /**
     * 削除に失敗した場合は停止理由に失敗内容を含める
     */
    @IsTest
    static void testGetStopReason2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Account first = new Account(Name = '削除可能');
            insert first;
            Account gone = new Account(Name = '削除済み');
            insert gone;
            delete gone;
            List<Database.DeleteResult> results = Database.delete(new List<Account>{ first, gone }, false);
            TestDataDeleteBatchWrapper original = new TestDataDeleteBatchWrapper();
            TestDataDeleteBatchWrapper result = service.aggregateResults(original, results);
            String reason = service.getStopReason(
                result,
                new List<AsyncApexJob>{ (AsyncApexJob) JSON.deserialize('{"NumberOfErrors":0}', AsyncApexJob.class) },
                0
            );
            Assert.isTrue(reason.contains('削除失敗'));
            Test.stopTest();
        }
    }

    /**
     * 拒否済みの計画と組織に存在しない機能を区別
     */
    @IsTest
    static void testGetObjectError() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.areEqual('', service.getObjectError('OptionalObject__c', null));
            Assert.areEqual(
                'Userの参照・削除権限が必要です。システム管理者にお問い合わせください。',
                service.getObjectError('User', User.SObjectType)
            );
            Test.stopTest();
        }
    }

    /**
     * 価格表エントリの処理段階に応じて標準価格の抽出条件を切り替える
     */
    @IsTest
    static void testGetStageRecordFilter() {
        System.runAs(testAdminUser) {
            TestDataDeleteBatchWrapper plan = new TestDataDeleteBatchWrapper();
            plan.position = plan.objectNames.indexOf('PricebookEntry');
            Test.startTest();
            Assert.isTrue(service.getStageRecordFilter(plan).contains(' NOT IN '));
            plan.standardPricePhase = true;
            Assert.isTrue(service.getStageRecordFilter(plan).contains(' IN '));
            plan.position = plan.objectNames.indexOf('Account');
            Assert.areEqual('IsDeleted = false', service.getStageRecordFilter(plan));
            Test.stopTest();
        }
    }

    /**
     * 取引先責任者の抽出条件から削除済みレコードを除外
     */
    @IsTest
    static void testGetRecordFilter() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.isTrue(service.getRecordFilter('Contact').startsWith('IsDeleted = false'));
            Test.stopTest();
        }
    }

    /**
     * 削除権限のテスト条件
     * @param allowed 実行を許可するか
     * @return 削除権限のテスト条件
     */
    private static List<UserPermissionAccess> access(Boolean allowed) {
        return new List<UserPermissionAccess>{
            (UserPermissionAccess) JSON.deserialize(
                '{"PermissionsModifyAllData":' + allowed + ',"PermissionsQueryAllFiles":false}',
                UserPermissionAccess.class
            )
        };
    }
}