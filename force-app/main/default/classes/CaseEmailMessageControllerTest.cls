/**
 * ケースメールメッセージ一覧画面
 */
@IsTest
private with sharing class CaseEmailMessageControllerTest {

    private static CaseEmailMessageSelector messageSelector = new CaseEmailMessageSelector();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * ケースに紐づくメールメッセージ件数を返却
     */
    @IsTest
    static void testGetEmailMessageCount1() {
        Case caseRecord = new Case(Subject = 'メール件数 Controller テスト');
        insert caseRecord;
        insert new List<EmailMessage>{
            createEmailMessage(caseRecord.Id, '件数対象 1', System.now()),
            createEmailMessage(caseRecord.Id, '件数対象 2', System.now())
        };
        Integer result;
        System.runAs(testAdminUser) {
            Test.startTest();

            result = CaseEmailMessageController.getEmailMessageCount(caseRecord.Id);

            Test.stopTest();
        }
        Assert.areEqual(2, result);
    }

    /**
     * ケースID未指定なら0件を返し、別種のIDは拒否
     */
    @IsTest
    static void testGetEmailMessageCount2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // null のケース ID は 0 件として返却
            Integer result;

            result = CaseEmailMessageController.getEmailMessageCount(null);

            Assert.areEqual(0, result);

            // Case 以外の ID による件数取得を拒否
            Id nonCaseId = UserInfo.getUserId();
            try {
                CaseEmailMessageController.getEmailMessageCount(nonCaseId);
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isNotNull(e);
            }
            Test.stopTest();
        }
    }

    /**
     * ケースに紐づくメールメッセージを返却
     */
    @IsTest
    static void testGetEmailMessages1() {
        Case caseRecord = new Case(Subject = 'メール一覧 Controller テスト');
        insert caseRecord;
        Datetime earlierMessageDate = Datetime.newInstance(2026, 7, 16, 9, 0, 0);
        insert new List<EmailMessage>{
            createEmailMessage(caseRecord.Id, '古い Controller 取得対象', earlierMessageDate),
            createEmailMessage(caseRecord.Id, '新しい Controller 取得対象', earlierMessageDate.addHours(1))
        };
        Database.PaginationCursor paginationCursor;
        CaseEmailMessageWrapper result;
        System.runAs(testAdminUser) {
            Test.startTest();

            paginationCursor = messageSelector.getPaginationCursorByCaseId(caseRecord.Id);
            result = CaseEmailMessageController.getEmailMessages(caseRecord.Id, paginationCursor, 0);

            Test.stopTest();
        }
        Assert.areEqual(2, result.emailMessages.size());
        Assert.areEqual('古い Controller 取得対象', result.emailMessages[0].Subject);
        Assert.areEqual('新しい Controller 取得対象', result.emailMessages[1].Subject);
        Assert.isTrue(result.emailMessages[0].Incoming);
        Assert.areEqual('テスト用メール本文', result.emailMessages[0].TextBody);
        Assert.isFalse(result.hasNextPage);
        Assert.isNotNull(result.paginationCursor);
        Assert.areEqual(0, result.nextIndex);
    }

    /**
     * ケースID未指定時の空結果、別種のIDと不正な継続位置の拒否を確認
     */
    @IsTest
    static void testGetEmailMessages2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // ケース ID が null の場合は空結果を返却
            CaseEmailMessageWrapper result;

            result = CaseEmailMessageController.getEmailMessages(null, null, 0);

            Assert.areEqual(0, result.emailMessages.size());

            // ケース以外の ID を拒否
            Id nonCaseId = UserInfo.getUserId();
            try {
                CaseEmailMessageController.getEmailMessages(nonCaseId, null, 0);
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isNotNull(e);
            }

            // 不正な継続位置を問い合わせ前に拒否
            Integer queries = Limits.getQueries();
            try {
                CaseEmailMessageController.getEmailMessages(null, null, -1);
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isNotNull(e);
            }
            Assert.areEqual(queries, Limits.getQueries());
            Test.stopTest();
        }
    }

    /**
     * ケース ID 未指定時の空ページ
     */
    @IsTest
    static void testGetEmailMessages3() {
        Case caseRecord = new Case(Subject = 'null ケース ID と既存 Cursor テスト');
        insert caseRecord;
        insert createEmailMessage(caseRecord.Id, '取得してはいけないメール', System.now());
        Database.PaginationCursor paginationCursor;
        CaseEmailMessageWrapper result;
        System.runAs(testAdminUser) {
            Test.startTest();

            paginationCursor = messageSelector.getPaginationCursorByCaseId(
                caseRecord.Id
            );
            result = CaseEmailMessageController.getEmailMessages(null, paginationCursor, 0);

            Test.stopTest();
        }
        // 既存 Cursor からメールを取得していないことを件数で確認
        Integer emailMessageCount = result.emailMessages.size();
        Assert.areEqual(0, emailMessageCount);
        Assert.isNull(result.paginationCursor);
    }

    /**
     * ケースに関連するテストメールの準備
     * @param caseId 対象のケースID
     * @param subject 対象の件名
     * @param messageDate メールの日時
     * @return ケースに関連するテストメール
     */
    private static EmailMessage createEmailMessage(Id caseId, String subject, Datetime messageDate) {
        EmailMessage emailMessageRecord = new EmailMessage();
        emailMessageRecord.ParentId = caseId;
        emailMessageRecord.RelatedToId = caseId;
        emailMessageRecord.Subject = subject;
        emailMessageRecord.FromAddress = 'sender@example.com';
        emailMessageRecord.ToAddress = 'recipient@example.com';
        emailMessageRecord.MessageDate = messageDate;
        emailMessageRecord.Incoming = true;
        emailMessageRecord.Status = '0';
        emailMessageRecord.TextBody = 'テスト用メール本文';
        return emailMessageRecord;
    }
}