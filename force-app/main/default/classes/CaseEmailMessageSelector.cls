/**
 * ケースメールメッセージ一覧画面
 */
public with sharing class CaseEmailMessageSelector {
    // UI で表示する最古メールを最大 100,000 件へ制限
    private static final String EMAIL_MESSAGE_QUERY =
        'SELECT' +
        ' Id' +
        ', ParentId' +
        ', Subject' +
        ', FromAddress' +
        ', ToAddress' +
        ', MessageDate' +
        ', Incoming' +
        ', TextBody' +
        ', CreatedDate ' +
        'FROM' +
        ' EmailMessage ' +
        'WHERE' +
        ' ParentId = :caseId ' +
        'ORDER BY MessageDate ASC NULLS LAST' +
        ', CreatedDate ASC' +
        ', Id ASC ' +
        'LIMIT 100000';

    /**
     * ケース別メール件数
     *
     * @param caseId メールの親ケース ID
     * @return ケースに紐づくメール件数。ケース ID が null なら 0
     */
    public Integer getCountByCaseId(Id caseId) {
        if (caseId == null) {
            return 0;
        }

        return [
            SELECT
                 COUNT()
            FROM
                EmailMessage
            WHERE
                ParentId =: caseId
            WITH USER_MODE
        ];
    }

    /**
     * メール履歴カーソルの作成
     *
     * @param caseId メールの親ケース ID
     * @return 古い順にメールを読むためのカーソル。ケース ID が null なら null
     */
    public Database.PaginationCursor getPaginationCursorByCaseId(Id caseId) {
        // ケース ID 未指定時は Cursor を作成せず短絡
        if (caseId == null) {
            // Cursor が存在しないことを呼び出し元へ通知
            return null;
        }

        // 利用者権限でケースメールの固定順 Cursor を作成
        Database.PaginationCursor paginationCursor = Database.getPaginationCursorWithBinds(
            EMAIL_MESSAGE_QUERY,
            new Map<String, Object>{ 'caseId' => caseId },
            AccessLevel.USER_MODE
        );
        // LWC のページ取得間で引き継ぐ Cursor を返却
        return paginationCursor;
    }

    /**
     * カーソルによるメール履歴の取得
     *
     * @param pageQuery ケース ID、PaginationCursor、取得位置、取得件数を持つ問い合わせ条件
     * @return 指定範囲のメール取得結果。ケース ID・カーソル・開始位置がない場合や、取得件数が正でない場合は null
     */
    public Database.CursorFetchResult getByCaseId(CaseEmailMessageService.PageQuery pageQuery) {
        // Cursor と取得範囲が不足する場合はページ取得を実行せず短絡
        if (
            pageQuery == null ||
            pageQuery.caseId == null ||
            pageQuery.paginationCursor == null ||
            pageQuery.startIndex == null ||
            pageQuery.fetchSize == null ||
            pageQuery.fetchSize <= 0
        ) {
            return null;
        }
        // Service が確定した位置と件数で未加工の Cursor ページを取得
        Database.CursorFetchResult cursorFetchResult = pageQuery.paginationCursor.fetchPage(
            pageQuery.startIndex,
            pageQuery.fetchSize
        );
        // 取得した未加工の Cursor ページを Controller へ返却
        return cursorFetchResult;
    }

}