/**
 * ケースメールメッセージ一覧画面
 */
public with sharing class CaseEmailMessageController {
    // 予期しない取得失敗時に LWC へ返す案内
    private static final String LOAD_ERROR_MESSAGE = 'メールメッセージを読み込めませんでした。時間をおいてもう一度お試しください。';

    // 静的 Apex 入口から入力検証を委譲
    private static final CaseEmailMessageService SERVICE = new CaseEmailMessageService();
    // 静的 Apex 入口からデータ取得を委譲
    private static final CaseEmailMessageSelector SELECTOR = new CaseEmailMessageSelector();

    /**
     * ケース別メール件数
     *
     * @param caseId メールの親ケース ID
     * @return ケースに紐づくメール件数。ケース ID が null なら 0
     */
    @AuraEnabled(cacheable=true)
    public static Integer getEmailMessageCount(Id caseId) {
        Id validatedCaseId = getValidatedCaseId(caseId);
        try {
            // 検証済みのケースに関連するメールの総数を照会
            Integer count = SELECTOR.getCountByCaseId(validatedCaseId);
            // メールがない場合も件数を見出しに反映
            return count;
        } catch (Exception e) {
            throw createHandledException(LOAD_ERROR_MESSAGE);
        }
    }

    /**
     * ケース別メール一覧（古い順）
     *
     * @param caseId メールの親ケース ID
     * @param paginationCursor 初回は null、続きは前のページで受け取ったカーソル
     * @param startIndex 取得開始位置（0 始まり）。初回は 0 または null
     * @return 古い順のメール最大 50 件と次ページ情報。ケース ID 未指定で初回取得した場合は空のページ
     */
    @AuraEnabled
    public static CaseEmailMessageWrapper getEmailMessages(
        Id caseId,
        Database.PaginationCursor paginationCursor,
        Integer startIndex
    ) {
        Id validatedCaseId = getValidatedCaseId(caseId);
        CaseEmailMessageService.PageQuery pageQuery = getPageQuery(
            validatedCaseId,
            paginationCursor,
            startIndex
        );
        try {
            // 初回ページだけ利用者権限で PaginationCursor を作成
            Database.PaginationCursor pageCursor = paginationCursor;
            if (pageCursor == null) {
                pageCursor = SELECTOR.getPaginationCursorByCaseId(validatedCaseId);
            }
            // Cursor の残件数に合わせた取得範囲を Service で確定
            pageQuery = SERVICE.preparePageFetch(pageQuery, pageCursor);
            // 確定済みの位置と件数で未加工の Cursor ページを取得
            Database.CursorFetchResult cursorFetchResult = SELECTOR.getByCaseId(pageQuery);
            // Cursor 取得結果を LWC 返却用ページへ変換
            CaseEmailMessageWrapper page = SERVICE.createPage(pageQuery.paginationCursor, cursorFetchResult);
            // 作成したページ応答を返却
            return page;
        } catch (Exception e) {
            throw createHandledException(LOAD_ERROR_MESSAGE);
        }
    }

    /**
     * 検証済みのケースIDの取得
     * @param caseId 対象のケースID
     * @return 検証済みのケースID
     */
    private static Id getValidatedCaseId(Id caseId) {
        CaseEmailMessageService.CaseIdValidationResult validationResult = SERVICE.validateCaseId(caseId);
        if (!validationResult.isValid) {
            throw createHandledException(validationResult.errorMessage);
        }
        return validationResult.caseId;
    }

    /**
     * メール履歴のページ取得条件
     * @param caseId 対象のケースID
     * @param paginationCursor ページ取得用のカーソル
     * @param startIndex ページの開始位置
     * @return メール履歴のページ取得条件
     */
    private static CaseEmailMessageService.PageQuery getPageQuery(
        Id caseId,
        Database.PaginationCursor paginationCursor,
        Integer startIndex
    ) {
        CaseEmailMessageService.PageQueryResult pageQueryResult = SERVICE.createPageQuery(
            caseId,
            paginationCursor,
            startIndex
        );
        if (!pageQueryResult.isValid) {
            throw createHandledException(pageQueryResult.errorMessage);
        }
        return pageQueryResult.pageQuery;
    }

    /**
     * 画面に返すエラーの生成
     * @param message 利用者に伝えるメッセージ
     * @return 画面に返すエラー
     */
    private static AuraHandledException createHandledException(String message) {
        return new AuraHandledException(message);
    }
}