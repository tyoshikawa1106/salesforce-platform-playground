/**
 * ケースのメール履歴テスト
 */
@IsTest
private with sharing class CaseEmailMessageControllerTest {

    private static User testUser = new User(Id = UserInfo.getUserId());

    /**
     * ケースに紐づくメールメッセージ件数を返却
     */
    @IsTest
    static void shouldReturnEmailMessageCountForCase() {
        Case caseRecord = new Case(Subject = 'メール件数 Controller テスト');
        insert caseRecord;
        insert new List<EmailMessage>{
            createEmailMessage(caseRecord.Id, '件数対象 1', System.now()),
            createEmailMessage(caseRecord.Id, '件数対象 2', System.now())
        };
        Integer result;

        System.runAs(testUser) {
            Test.startTest();

            result = CaseEmailMessageController.getEmailMessageCount(caseRecord.Id);

            Test.stopTest();
        }

        Assert.areEqual(2, result, 'ケースに紐づくメールメッセージ件数を返す必要あり');
    }

    /**
     * null のケース ID は 0 件として返却
     */
    @IsTest
    static void shouldReturnZeroCountWhenCaseIdIsNull() {
        Integer result;

        System.runAs(testUser) {
            Test.startTest();

            result = CaseEmailMessageController.getEmailMessageCount(null);

            Test.stopTest();
        }

        Assert.areEqual(0, result, 'ケース ID が null の場合は 0 件を返す必要あり');
    }

    /**
     * Case 以外の ID による件数取得を拒否
     */
    @IsTest
    static void shouldRejectNonCaseIdForCount() {
        Id nonCaseId = UserInfo.getUserId();

        System.runAs(testUser) {
            Test.startTest();
            try {
                CaseEmailMessageController.getEmailMessageCount(nonCaseId);
                Assert.fail('Case 以外の ID は AuraHandledException にする必要あり');
            } catch (AuraHandledException e) {
                Assert.isNotNull(e, 'Case 以外の ID は利用者向け例外に変換する必要あり');
            }
            Test.stopTest();
        }
    }

    /**
     * ケースに紐づくメールメッセージを返却
     */
    @IsTest
    static void shouldReturnEmailMessagesForCase() {
        Case caseRecord = new Case(Subject = 'メール一覧 Controller テスト');
        insert caseRecord;
        Datetime earlierMessageDate = Datetime.newInstance(2026, 7, 16, 9, 0, 0);
        insert new List<EmailMessage>{
            createEmailMessage(caseRecord.Id, '古い Controller 取得対象', earlierMessageDate),
            createEmailMessage(caseRecord.Id, '新しい Controller 取得対象', earlierMessageDate.addHours(1))
        };
        Database.PaginationCursor paginationCursor;
        CaseEmailMessagePageWrapper result;

        System.runAs(testUser) {
            Test.startTest();

            paginationCursor = new CaseEmailMessageSelector().getPaginationCursorByCaseId(caseRecord.Id);
            result = CaseEmailMessageController.getEmailMessages(caseRecord.Id, paginationCursor, 0);

            Test.stopTest();
        }

        Assert.areEqual(2, result.emailMessages.size(), 'ケースに紐づくメールメッセージを 2 件返す必要あり');
        Assert.areEqual(
            '古い Controller 取得対象',
            result.emailMessages[0].Subject,
            '取得結果を送信日時の昇順にする必要あり'
        );
        Assert.areEqual(
            '新しい Controller 取得対象',
            result.emailMessages[1].Subject,
            '新しいメールを古いメールの後に返す必要あり'
        );
        Assert.isTrue(result.emailMessages[0].Incoming, '取得結果に受信方向を含む必要あり');
        Assert.areEqual('テスト用メール本文', result.emailMessages[0].TextBody, '取得結果にメール本文を含む必要あり');
        Assert.isFalse(result.hasNextPage, '2 件の取得結果では次ページを返さない必要あり');
        Assert.isNotNull(result.paginationCursor, 'LWCへPaginationCursorを返す必要あり');
        Assert.areEqual(0, result.nextIndex, '最終ページの次の取得位置は 0 にする必要あり');
    }

    /**
     * ケース ID が null の場合は空結果を返却
     */
    @IsTest
    static void shouldReturnEmptyListWhenCaseIdIsNull() {
        CaseEmailMessagePageWrapper result;

        System.runAs(testUser) {
            Test.startTest();

            result = CaseEmailMessageController.getEmailMessages(null, null, 0);

            Test.stopTest();
        }

        Assert.areEqual(0, result.emailMessages.size(), 'ケース ID がない場合は空のページを返す必要あり');
    }

    /**
     * ケース ID 未指定時の空ページ
     */
    @IsTest
    static void shouldReturnEmptyListWhenCaseIdIsNullAndCursorExists() {
        Case caseRecord = new Case(Subject = 'null ケース ID と既存 Cursor テスト');
        insert caseRecord;
        insert createEmailMessage(caseRecord.Id, '取得してはいけないメール', System.now());
        Database.PaginationCursor paginationCursor;
        CaseEmailMessagePageWrapper result;

        System.runAs(testUser) {
            Test.startTest();

            paginationCursor = new CaseEmailMessageSelector().getPaginationCursorByCaseId(
                caseRecord.Id
            );
            result = CaseEmailMessageController.getEmailMessages(null, paginationCursor, 0);

            Test.stopTest();
        }

        // 既存 Cursor からメールを取得していないことを件数で確認
        Integer emailMessageCount = result.emailMessages.size();
        Assert.areEqual(
            0,
            emailMessageCount,
            'ケース ID が null の場合は既存 Cursor のレコードを取得しない必要あり'
        );
        Assert.isNull(
            result.paginationCursor,
            'ケース ID が null の空ページでは既存 Cursor を返さない必要あり'
        );
    }

    /**
     * ケース以外の ID を拒否
     */
    @IsTest
    static void shouldRejectNonCaseId() {
        Id nonCaseId = UserInfo.getUserId();

        System.runAs(testUser) {
            Test.startTest();
            try {
                CaseEmailMessageController.getEmailMessages(nonCaseId, null, 0);
                Assert.fail('ケース以外の ID は AuraHandledException にする必要あり');
            } catch (AuraHandledException e) {
                Assert.isNotNull(e, 'ケース以外の ID は利用者向け例外に変換する必要あり');
            }
            Test.stopTest();
        }
    }

    /**
     * ケースに関連するテストメールの準備
     * @param caseId 対象のケースID
     * @param subject 対象の件名
     * @param messageDate メールの日時
     * @return ケースに関連するテストメール
     */
    private static EmailMessage createEmailMessage(Id caseId, String subject, Datetime messageDate) {
        return new EmailMessage(
            ParentId = caseId,
            RelatedToId = caseId,
            Subject = subject,
            FromAddress = 'sender@example.com',
            ToAddress = 'recipient@example.com',
            MessageDate = messageDate,
            Incoming = true,
            Status = '0',
            TextBody = 'テスト用メール本文'
        );
    }

    /**
     * 不正な継続位置を問い合わせ前に拒否
     */
    @IsTest
    static void rejectsNegativePagePosition() {
        System.runAs(testUser) {
            Test.startTest();
            Integer queries = Limits.getQueries();
            try {
                CaseEmailMessageController.getEmailMessages(null, null, -1);
                Assert.fail('負の開始位置を拒否');
            } catch (AuraHandledException e) {
                Assert.isNotNull(e, '画面用例外へ変換');
            }
            Assert.areEqual(queries, Limits.getQueries(), '不正な条件で問い合わせない');
            Test.stopTest();
        }
    }

}