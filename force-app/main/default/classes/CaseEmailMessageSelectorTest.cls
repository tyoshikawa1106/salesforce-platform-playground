/**
 * ケースメールメッセージ一覧画面
 */
@IsTest
private with sharing class CaseEmailMessageSelectorTest {

    private static CaseEmailMessageSelector selector = new CaseEmailMessageSelector();
    private static CaseEmailMessageService service = new CaseEmailMessageService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * ケースに紐づくメールメッセージ件数を返却
     */
    @IsTest
    static void testGetCountByCaseId1() {
        Case caseRecord = new Case(Subject = 'メール件数 Selector テスト');
        insert caseRecord;
        insert createEmailMessages(caseRecord.Id, 2, System.now());
        Integer result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = selector.getCountByCaseId(caseRecord.Id);

            Test.stopTest();
        }

        Assert.areEqual(2, result);
    }

    /**
     * nullのケースIDは0件として返却
     */
    @IsTest
    static void testGetCountByCaseId2() {
        Integer result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = selector.getCountByCaseId(null);

            Test.stopTest();
        }

        Assert.areEqual(0, result);
    }

    /**
     * 1件では次ページなしとして返却
     */
    @IsTest
    static void testGetByCaseId1() {
        Case caseRecord = createCaseWithEmailMessages(1);
        CaseEmailMessageWrapper result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = getInitialPage(caseRecord.Id, 2);

            Test.stopTest();
        }

        Assert.areEqual(1, result.emailMessages.size());
        Assert.isFalse(result.hasNextPage);
    }

    /**
     * 2件ちょうどでは次ページなしとして返却
     */
    @IsTest
    static void testGetByCaseId2() {
        Case caseRecord = createCaseWithEmailMessages(2);
        CaseEmailMessageWrapper result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = getInitialPage(caseRecord.Id, 2);

            Test.stopTest();
        }

        Assert.areEqual(2, result.emailMessages.size());
        Assert.isFalse(result.hasNextPage);
        Assert.areEqual(0, result.nextIndex);
    }

    /**
     * 3件を重複なく2ページへ分割
     */
    @IsTest
    static void testGetByCaseId3() {
        Case caseRecord = createCaseWithEmailMessages(3);
        CaseEmailMessageWrapper firstPage;
        CaseEmailMessageWrapper nextPage;

        System.runAs(testAdminUser) {
            Test.startTest();

            firstPage = getInitialPage(caseRecord.Id, 2);
            nextPage = getNextPage(caseRecord.Id, firstPage, 2);

            Test.stopTest();
        }

        Assert.areEqual(2, firstPage.emailMessages.size());
        Assert.isTrue(firstPage.hasNextPage);
        Assert.areEqual(1, nextPage.emailMessages.size());
        Assert.isFalse(nextPage.hasNextPage);
        Assert.areNotEqual(firstPage.emailMessages[1].Id, nextPage.emailMessages[0].Id);
        Assert.areEqual('メール 2', firstPage.emailMessages[0].Subject);
        Assert.areEqual('メール 0', nextPage.emailMessages[0].Subject);
    }

    /**
     * 送信日時のないメールを作成日時の順にページ取得
     */
    @IsTest
    static void testGetByCaseId4() {
        Case caseRecord = new Case(Subject = '送信日時なし Selector テスト');
        insert caseRecord;
        List<EmailMessage> emailMessages = new List<EmailMessage>{
            createUndatedEmailMessage(caseRecord.Id, '古い日時なしメール'),
            createUndatedEmailMessage(caseRecord.Id, '新しい日時なしメール')
        };
        insert emailMessages;
        Test.setCreatedDate(emailMessages[0].Id, Datetime.newInstance(2026, 7, 15, 9, 0, 0));
        Test.setCreatedDate(emailMessages[1].Id, Datetime.newInstance(2026, 7, 16, 9, 0, 0));
        CaseEmailMessageWrapper firstPage;
        CaseEmailMessageWrapper nextPage;

        System.runAs(testAdminUser) {
            Test.startTest();

            firstPage = getInitialPage(caseRecord.Id, 1);
            nextPage = getNextPage(caseRecord.Id, firstPage, 1);

            Test.stopTest();
        }

        Assert.areEqual('古い日時なしメール', firstPage.emailMessages[0].Subject);
        Assert.areEqual('新しい日時なしメール', nextPage.emailMessages[0].Subject);
    }

    /**
     * Cursor作成後の削除行を飛ばして次ページを取得
     */
    @IsTest
    static void testGetByCaseId5() {
        Case caseRecord = new Case(Subject = '削除行 Selector テスト');
        insert caseRecord;
        List<EmailMessage> emailMessages = createEmailMessages(
            caseRecord.Id,
            3,
            Datetime.newInstance(2026, 7, 16, 12, 0, 0)
        );
        insert emailMessages;
        CaseEmailMessageWrapper firstPage;
        CaseEmailMessageWrapper nextPage;

        System.runAs(testAdminUser) {
            Test.startTest();

            firstPage = getInitialPage(caseRecord.Id, 1);
            delete emailMessages[1];
            nextPage = getNextPage(caseRecord.Id, firstPage, 2);

            Test.stopTest();
        }

        Assert.areEqual(1, nextPage.emailMessages.size());
        Assert.areEqual(emailMessages[0].Id, nextPage.emailMessages[0].Id);
        Assert.isFalse(nextPage.hasNextPage);
    }

    /**
     * ケースIDがない場合は空ページを返却
     */
    @IsTest
    static void testGetByCaseId6() {
        CaseEmailMessageWrapper result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = getInitialPage(null, 2);

            Test.stopTest();
        }

        Assert.areEqual(0, result.emailMessages.size());
    }

    /**
     * メール履歴の先頭ページの取得
     * @param caseId 対象のケースID
     * @param fetchSize 1回に取得する件数
     * @return メール履歴の先頭ページ
     */
    private static CaseEmailMessageWrapper getInitialPage(Id caseId, Integer fetchSize) {
        CaseEmailMessageService.PageQuery pageQuery = new CaseEmailMessageService.PageQuery();
        pageQuery.caseId = caseId;
        pageQuery.startIndex = 0;
        pageQuery.fetchSize = fetchSize;
        return getPage(pageQuery);
    }

    /**
     * メール履歴の次ページの取得
     * @param caseId 対象のケースID
     * @param currentPage 現在の取得ページ
     * @param fetchSize 1回に取得する件数
     * @return メール履歴の次ページ
     */
    private static CaseEmailMessageWrapper getNextPage(
        Id caseId,
        CaseEmailMessageWrapper currentPage,
        Integer fetchSize
    ) {
        CaseEmailMessageService.PageQuery pageQuery = new CaseEmailMessageService.PageQuery();
        pageQuery.caseId = caseId;
        pageQuery.paginationCursor = currentPage.paginationCursor;
        pageQuery.startIndex = currentPage.nextIndex;
        pageQuery.fetchSize = fetchSize;
        return getPage(pageQuery);
    }

    /**
     * メール履歴の指定ページの取得
     * @param pageQuery ページ取得に使うクエリ情報
     * @return メール履歴の指定ページ
     */
    private static CaseEmailMessageWrapper getPage(CaseEmailMessageService.PageQuery pageQuery) {

        Database.PaginationCursor paginationCursor = pageQuery.paginationCursor;
        if (paginationCursor == null) {
            paginationCursor = selector.getPaginationCursorByCaseId(pageQuery.caseId);
        }
        pageQuery = service.preparePageFetch(pageQuery, paginationCursor);
        Database.CursorFetchResult cursorFetchResult = selector.getByCaseId(pageQuery);
        return service.createPage(pageQuery.paginationCursor, cursorFetchResult);
    }

    /**
     * ケースと関連メールの準備
     * @param count 準備するレコードの件数
     * @return ケースと関連メール
     */
    private static Case createCaseWithEmailMessages(Integer count) {
        Case caseRecord = new Case();
        caseRecord.Subject = 'ページ境界 Selector テスト ' + count;
        insert caseRecord;
        insert createEmailMessages(caseRecord.Id, count, Datetime.newInstance(2026, 7, 16, 12, 0, 0));
        return caseRecord;
    }

    /**
     * ケースに関連する複数メールの準備
     * @param caseId 対象のケースID
     * @param count 準備するレコードの件数
     * @param latestMessageDate 最新メールに設定する日時
     * @return ケースに関連する複数メール
     */
    private static List<EmailMessage> createEmailMessages(Id caseId, Integer count, Datetime latestMessageDate) {
        List<EmailMessage> emailMessages = new List<EmailMessage>();
        for (Integer index = 0; index < count; index++) {
            emailMessages.add(createEmailMessage(caseId, index, latestMessageDate));
        }
        return emailMessages;
    }

    /**
     * ケースに関連するテストメールの準備
     * @param caseId 対象のケースID
     * @param index 対象レコードの位置
     * @param latestMessageDate 最新メールに設定する日時
     * @return ケースに関連するテストメール
     */
    private static EmailMessage createEmailMessage(Id caseId, Integer index, Datetime latestMessageDate) {
        EmailMessage emailMessageRecord = new EmailMessage();
        emailMessageRecord.ParentId = caseId;
        emailMessageRecord.RelatedToId = caseId;
        emailMessageRecord.Subject = 'メール ' + index;
        emailMessageRecord.FromAddress = 'sender@example.com';
        emailMessageRecord.ToAddress = 'recipient@example.com';
        emailMessageRecord.MessageDate = latestMessageDate.addMinutes(-index);
        emailMessageRecord.Incoming = Math.mod(index, 2) == 0;
        emailMessageRecord.Status = Math.mod(index, 2) == 0 ? '0' : '3';
        emailMessageRecord.TextBody = 'テスト用メール本文';
        return emailMessageRecord;
    }

    /**
     * 日時未設定のテストメールの準備
     * @param caseId 対象のケースID
     * @param subject 対象の件名
     * @return 日時未設定のテストメール
     */
    private static EmailMessage createUndatedEmailMessage(Id caseId, String subject) {
        EmailMessage emailMessageRecord = new EmailMessage();
        emailMessageRecord.ParentId = caseId;
        emailMessageRecord.RelatedToId = caseId;
        emailMessageRecord.Subject = subject;
        emailMessageRecord.FromAddress = 'sender@example.com';
        emailMessageRecord.ToAddress = 'recipient@example.com';
        emailMessageRecord.Incoming = true;
        emailMessageRecord.Status = '0';
        emailMessageRecord.TextBody = 'テスト用メール本文';
        return emailMessageRecord;
    }
}