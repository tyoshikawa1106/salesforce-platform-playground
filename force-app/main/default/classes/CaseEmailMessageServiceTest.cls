/**
 * ケースメールメッセージ一覧画面
 */
@IsTest
private with sharing class CaseEmailMessageServiceTest {

    private static CaseEmailMessageService service = new CaseEmailMessageService();
    private static CaseEmailMessageSelector selector = new CaseEmailMessageSelector();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * Case ID を検証済み ID として返却
     */
    @IsTest
    static void testValidateCaseId1() {
        Case caseRecord = new Case(Id = Id.valueOf(Case.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'));
        CaseEmailMessageService.CaseIdValidationResult result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = service.validateCaseId(caseRecord.Id);

            Test.stopTest();
        }

        Assert.isTrue(result.isValid);
        Assert.areEqual(caseRecord.Id, result.caseId);
        Assert.areEqual('', result.errorMessage);
    }

    /**
     * null を許容
     */
    @IsTest
    static void testValidateCaseId2() {
        CaseEmailMessageService.CaseIdValidationResult result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = service.validateCaseId(null);

            Test.stopTest();
        }

        Assert.isTrue(result.isValid);
        Assert.isNull(result.caseId);
        Assert.areEqual('', result.errorMessage);
    }

    /**
     * Case 以外の ID を拒否
     */
    @IsTest
    static void testValidateCaseId3() {
        Id nonCaseId = testAdminUser.Id;

        CaseEmailMessageService.CaseIdValidationResult result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = service.validateCaseId(nonCaseId);

            Test.stopTest();
        }

        Assert.isFalse(result.isValid);
        Assert.isNull(result.caseId);
        Assert.isTrue(result.errorMessage.contains('ケースレコード'));
    }

    /**
     * 初回ページの問い合わせ条件を作成
     */
    @IsTest
    static void testCreatePageQuery1() {
        Case caseRecord = new Case(Id = Id.valueOf(Case.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'));
        CaseEmailMessageService.PageQueryResult result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = service.createPageQuery(caseRecord.Id, null, null);

            Test.stopTest();
        }

        Assert.isTrue(result.isValid);
        Assert.areEqual(caseRecord.Id, result.pageQuery.caseId);
        Assert.isNull(result.pageQuery.paginationCursor);
        Assert.areEqual(0, result.pageQuery.startIndex);
        Assert.areEqual(50, result.pageQuery.fetchSize);
        Assert.areEqual('', result.errorMessage);
    }

    /**
     * 負のページ取得位置を拒否
     */
    @IsTest
    static void testCreatePageQuery2() {
        CaseEmailMessageService.PageQueryResult result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = service.createPageQuery(null, null, -1);

            Test.stopTest();
        }

        Assert.isFalse(result.isValid);
        Assert.isNull(result.pageQuery);
        Assert.isTrue(result.errorMessage.contains('次のメール'));
    }

    /**
     * PaginationCursorなしの途中位置を拒否
     */
    @IsTest
    static void testCreatePageQuery3() {
        CaseEmailMessageService.PageQueryResult result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = service.createPageQuery(null, null, 50);

            Test.stopTest();
        }

        Assert.isFalse(result.isValid);
        Assert.isNull(result.pageQuery);
        Assert.isTrue(result.errorMessage.contains('再読み込み'));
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
     * Cursor の残件数に合わせて取得件数を縮小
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
     * Cursor の残件数に合わせて取得件数を縮小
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
     * null の問い合わせ条件を空の問い合わせ条件へ変換
     */
    @IsTest
    static void testPreparePageFetch2() {
        CaseEmailMessageService.PageQuery result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = service.preparePageFetch(null, null);

            Test.stopTest();
        }

        Assert.areEqual(0, result.startIndex);
        Assert.areEqual(0, result.fetchSize);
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
        CaseEmailMessageService.PageQuery pageQuery = service.createPageQuery(
                caseRecord.Id,
                null,
                0
            )
            .pageQuery;
        Database.PaginationCursor paginationCursor = selector.getPaginationCursorByCaseId(
            caseRecord.Id
        );
        pageQuery.startIndex = paginationCursor.getNumRecords();
        CaseEmailMessageService.PageQuery result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = service.preparePageFetch(pageQuery, paginationCursor);

            Test.stopTest();
        }

        Assert.areEqual(0, result.fetchSize);
    }

    /**
     * カーソル未指定時の入力条件の維持
     */
    @IsTest
    static void testPreparePageFetch4() {
        CaseEmailMessageService.PageQuery source = new CaseEmailMessageService.PageQuery();
        source.fetchSize = 50;

        System.runAs(testAdminUser) {
            Test.startTest();
            CaseEmailMessageService.PageQuery prepared = service.preparePageFetch(source, null);
            Test.stopTest();
            Assert.areEqual(50, source.fetchSize);
            Assert.areEqual(0, prepared.fetchSize);
        }
    }

}