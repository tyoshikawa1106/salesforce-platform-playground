/**
 * ケースメールメッセージ一覧画面
 */
@IsTest
private with sharing class CaseEmailMessageServiceTest {
    private static CaseEmailMessageService service = new CaseEmailMessageService();
    private static CaseEmailMessageSelector selector = new CaseEmailMessageSelector();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * ケースIDと未指定値を受け付け、他のオブジェクトのIDを拒否
     */
    @IsTest
    static void testValidateCaseId() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // Case ID を検証済み ID として返却
            Case caseRecord = new Case(
                Id = Id.valueOf(
                    Case.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'
                )
            );
            CaseEmailMessageService.CaseIdValidationResult validResult;

            validResult = service.validateCaseId(caseRecord.Id);

            Assert.isTrue(validResult.isValid);
            Assert.areEqual(caseRecord.Id, validResult.caseId);
            Assert.areEqual('', validResult.errorMessage);

            // null を許容
            CaseEmailMessageService.CaseIdValidationResult missingResult;

            missingResult = service.validateCaseId(null);

            Assert.isTrue(missingResult.isValid);
            Assert.isNull(missingResult.caseId);
            Assert.areEqual('', missingResult.errorMessage);

            // Case 以外の ID を拒否
            Id nonCaseId = testAdminUser.Id;

            CaseEmailMessageService.CaseIdValidationResult invalidResult;

            invalidResult = service.validateCaseId(nonCaseId);

            Assert.isFalse(invalidResult.isValid);
            Assert.isNull(invalidResult.caseId);
            Assert.isTrue(invalidResult.errorMessage.contains('ケースレコード'));
            Test.stopTest();
        }
    }

    /**
     * 初回の問い合わせ条件を作成し、負の位置とカーソルのない途中位置を拒否
     */
    @IsTest
    static void testCreatePageQuery() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 初回ページの問い合わせ条件を作成
            Case caseRecord = new Case(
                Id = Id.valueOf(
                    Case.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'
                )
            );
            CaseEmailMessageService.PageQueryResult initialResult;

            initialResult = service.createPageQuery(caseRecord.Id, null, null);

            Assert.isTrue(initialResult.isValid);
            Assert.areEqual(caseRecord.Id, initialResult.pageQuery.caseId);
            Assert.isNull(initialResult.pageQuery.paginationCursor);
            Assert.areEqual(0, initialResult.pageQuery.startIndex);
            Assert.areEqual(50, initialResult.pageQuery.fetchSize);
            Assert.areEqual('', initialResult.errorMessage);

            // 負のページ取得位置を拒否
            CaseEmailMessageService.PageQueryResult negativeResult;

            negativeResult = service.createPageQuery(null, null, -1);

            Assert.isFalse(negativeResult.isValid);
            Assert.isNull(negativeResult.pageQuery);
            Assert.isTrue(negativeResult.errorMessage.contains('次のメール'));

            // PaginationCursorなしの途中位置を拒否
            CaseEmailMessageService.PageQueryResult missingResult;

            missingResult = service.createPageQuery(null, null, 50);

            Assert.isFalse(missingResult.isValid);
            Assert.isNull(missingResult.pageQuery);
            Assert.isTrue(missingResult.errorMessage.contains('再読み込み'));
            Test.stopTest();
        }
    }

    /**
     * PaginationCursorを作成しない入力は空ページへ変換
     */
    @IsTest
    static void testCreatePage1() {
        CaseEmailMessageWrapper result;
        System.runAs(testAdminUser) {
            Test.startTest();

            result = service.createPage(null, null);

            Test.stopTest();
        }
        Assert.areEqual(0, result.emailMessages.size());
        Assert.isFalse(result.hasNextPage);
    }

    /**
     * 残り1件のメールを件名とともにページへ格納
     */
    @IsTest
    static void testCreatePage2() {
        Case caseRecord = new Case(Subject = 'Service 残件数テスト');
        insert caseRecord;
        insert new EmailMessage(
            ParentId = caseRecord.Id,
            RelatedToId = caseRecord.Id,
            Subject = '残件数テスト',
            FromAddress = 'sender@example.com',
            ToAddress = 'recipient@example.com',
            Incoming = true,
            Status = '0'
        );
        CaseEmailMessageService.PageQueryResult pageQueryResult = service.createPageQuery(caseRecord.Id, null, 0);
        CaseEmailMessageService.PageQuery pageQuery = pageQueryResult.pageQuery;
        Database.PaginationCursor paginationCursor = selector.getPaginationCursorByCaseId(caseRecord.Id);
        System.runAs(testAdminUser) {
            Test.startTest();
            CaseEmailMessageWrapper page = service.createPage(paginationCursor, paginationCursor.fetchPage(0, 1));
            Assert.areEqual('残件数テスト', page.emailMessages[0].Subject);
            Assert.areEqual(1, page.emailMessages.size());
            Assert.isFalse(page.hasNextPage);
            Test.stopTest();
        }
        Assert.areEqual(50, pageQuery.fetchSize);
        Assert.isNull(pageQuery.paginationCursor);
    }

    /**
     * 既存カーソルを維持して取得件数を残り1件に調整
     */
    @IsTest
    static void testPreparePageFetch1() {
        Case caseRecord = new Case(Subject = 'Service 残件数テスト');
        insert caseRecord;
        insert new EmailMessage(
            ParentId = caseRecord.Id,
            RelatedToId = caseRecord.Id,
            Subject = '残件数テスト',
            FromAddress = 'sender@example.com',
            ToAddress = 'recipient@example.com',
            Incoming = true,
            Status = '0'
        );
        CaseEmailMessageService.PageQueryResult pageQueryResult = service.createPageQuery(caseRecord.Id, null, 0);
        CaseEmailMessageService.PageQuery pageQuery = pageQueryResult.pageQuery;
        Database.PaginationCursor paginationCursor = selector.getPaginationCursorByCaseId(caseRecord.Id);
        CaseEmailMessageService.PageQuery result;
        System.runAs(testAdminUser) {
            Test.startTest();
            result = service.preparePageFetch(pageQuery, paginationCursor);
            Test.stopTest();
        }
        Assert.areEqual(1, result.fetchSize);
        Assert.areEqual(paginationCursor, result.paginationCursor);
    }

    /**
     * 問い合わせ条件とカーソルの有無に応じた初期値を確認
     */
    @IsTest
    static void testPreparePageFetch2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // null の問い合わせ条件を空の問い合わせ条件へ変換
            CaseEmailMessageService.PageQuery result;

            result = service.preparePageFetch(null, null);

            Assert.areEqual(0, result.startIndex);
            Assert.areEqual(0, result.fetchSize);

            // カーソル未指定時の入力条件の維持
            CaseEmailMessageService.PageQuery source = new CaseEmailMessageService.PageQuery();
            source.fetchSize = 50;
            CaseEmailMessageService.PageQuery prepared = service.preparePageFetch(source, null);
            Assert.areEqual(50, source.fetchSize);
            Assert.areEqual(0, prepared.fetchSize);
            Test.stopTest();
        }
    }

    /**
     * Cursor の終端では取得件数をゼロへ変換
     */
    @IsTest
    static void testPreparePageFetch3() {
        Case caseRecord = new Case(Subject = 'Service Cursor 終端テスト');
        insert caseRecord;
        insert new EmailMessage(
            ParentId = caseRecord.Id,
            RelatedToId = caseRecord.Id,
            Subject = 'Cursor 終端テスト',
            FromAddress = 'sender@example.com',
            ToAddress = 'recipient@example.com',
            Incoming = true,
            Status = '0'
        );
        CaseEmailMessageService.PageQuery pageQuery = service.createPageQuery(caseRecord.Id, null, 0).pageQuery;
        Database.PaginationCursor paginationCursor = selector.getPaginationCursorByCaseId(caseRecord.Id);
        pageQuery.startIndex = paginationCursor.getNumRecords();
        CaseEmailMessageService.PageQuery result;
        System.runAs(testAdminUser) {
            Test.startTest();

            result = service.preparePageFetch(pageQuery, paginationCursor);

            Test.stopTest();
        }
        Assert.areEqual(0, result.fetchSize);
    }
}