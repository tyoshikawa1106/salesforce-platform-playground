/**
 * ケースメールメッセージ一覧画面
 */
@IsTest
private with sharing class CaseEmailMessageWrapperTest {
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 引数なしで空ページを初期化
     */
    @IsTest
    static void testCaseEmailMessageWrapper1() {
        CaseEmailMessageWrapper result;

        System.runAs(testAdminUser) {
            Test.startTest();

            result = new CaseEmailMessageWrapper();

            Test.stopTest();
        }

        Assert.areEqual(0, result.emailMessages.size());
        Assert.isFalse(result.hasNextPage);
        Assert.isNull(result.paginationCursor);
        Assert.areEqual(0, result.nextIndex);
    }

    /**
     * メールメッセージと次ページ情報を保持
     */
    @IsTest
    static void testCaseEmailMessageWrapper2() {
        List<Case> caseRecords = new List<Case>{
            new Case(Subject = 'ページ Wrapper テスト 1'),
            new Case(Subject = 'ページ Wrapper テスト 2')
        };
        insert caseRecords;
        Set<Id> caseIds = new Map<Id, Case>(caseRecords).keySet();
        List<EmailMessage> emailMessages = new List<EmailMessage>{
            new EmailMessage(Subject = 'ページ Wrapper テスト')
        };
        Database.PaginationCursor paginationCursor;
        CaseEmailMessageWrapper result;

        System.runAs(testAdminUser) {
            Test.startTest();

            paginationCursor = Database.getPaginationCursorWithBinds(
                'SELECT' +
                ' Id ' +
                'FROM' +
                ' Case ' +
                'WHERE' +
                ' Id IN :caseIds ' +
                'ORDER BY Id',
                new Map<String, Object>{ 'caseIds' => caseIds },
                AccessLevel.USER_MODE
            );
            result = new CaseEmailMessageWrapper(emailMessages, paginationCursor, 1);

            Test.stopTest();
        }

        Assert.areEqual(1, result.emailMessages.size());
        Assert.isTrue(result.hasNextPage);
        Assert.areEqual(paginationCursor.getNumRecords(), result.paginationCursor.getNumRecords());
        Assert.areEqual(1, result.nextIndex);
    }
}