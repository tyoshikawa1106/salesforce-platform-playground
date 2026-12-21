/**
 * ケースメールメッセージ一覧画面
 */
public with sharing class CaseEmailMessageService {
    // 画面が 1 回に追加表示するメール件数
    private static final Integer PAGE_SIZE = 50;
    // Case 以外のレコードページからの呼び出しを LWC へ通知
    private static final String INVALID_CASE_MESSAGE =
        'ケースレコードを確認できませんでした。ページを再読み込みしてください。';
    // 不正なページ取得位置を LWC へ通知
    private static final String INVALID_START_INDEX_MESSAGE =
        '次のメールを読み込めませんでした。再読み込みしてください。';

    /**
     * ケース ID の検証
     *
     * @param caseId Case レコード ID
     * @return 検証結果、入力が null の場合も有効な結果
     */
    public CaseIdValidationResult validateCaseId(Id caseId) {
        if (caseId == null) {
            return new CaseIdValidationResult(true, null, '');
        }
        Schema.SObjectType objectType = caseId.getSObjectType();
        Boolean isCaseId = objectType == Case.SObjectType;
        if (!isCaseId) {
            return new CaseIdValidationResult(false, null, INVALID_CASE_MESSAGE);
        }
        return new CaseIdValidationResult(true, caseId, '');
    }

    /**
     * メール履歴のページ条件
     *
     * @param caseId 検証済みケースレコード ID
     * @param paginationCursor 前回ページから引き継いだ PaginationCursor
     * @param startIndex 取得開始位置（0 始まり）。初回は 0 または null
     * @return 有効な場合はページの取得条件、開始位置が不正な場合はエラーメッセージ
     */
    public PageQueryResult createPageQuery(Id caseId, Database.PaginationCursor paginationCursor, Integer startIndex) {
        // 未指定の開始位置を初回ページの 0 へ正規化
        Integer validatedStartIndex = startIndex ?? 0;
        // 負の位置または Cursor なしの途中位置を拒否
        if (validatedStartIndex < 0 || (paginationCursor == null && validatedStartIndex != 0)) {
            return new PageQueryResult(false, null, INVALID_START_INDEX_MESSAGE);
        }

        // Selector へ渡す問い合わせ条件を非 null の DTO として作成
        PageQuery pageQuery = new PageQuery();
        // 検証済み Case ID を問い合わせ対象として保持
        pageQuery.caseId = caseId;
        // 継続ページで受け取った Cursor を保持
        pageQuery.paginationCursor = paginationCursor;
        // 検証済みの取得開始位置を保持
        pageQuery.startIndex = validatedStartIndex;
        // 画面が一度に取得する既定件数を保持
        pageQuery.fetchSize = PAGE_SIZE;
        // 検証済みの問い合わせ条件を返却
        return new PageQueryResult(true, pageQuery, '');
    }

    /**
     * 残件数に応じた取得範囲
     *
     * @param pageQuery 検証済みのページ問い合わせ条件
     * @param paginationCursor Selector が作成した PaginationCursor
     * @return Cursor と残件数以内の取得件数を持つ問い合わせ条件
     */
    public PageQuery preparePageFetch(PageQuery pageQuery, Database.PaginationCursor paginationCursor) {
        // 問い合わせ条件がない場合も非 null の空条件を返却
        if (pageQuery == null) {
            return new PageQuery();
        }
        // 呼び出し元の条件を保持し、今回の取得条件だけを生成
        PageQuery prepared = new PageQuery();
        // 検証済みの問い合わせ対象を引き継ぐ
        prepared.caseId = pageQuery.caseId;
        // 同じ開始位置から取得
        prepared.startIndex = pageQuery.startIndex;
        // 初回または継続取得のカーソルを返却値へ設定
        prepared.paginationCursor = paginationCursor;
        // カーソルなしは取得しない条件として返却
        if (paginationCursor == null) {
            return prepared;
        }
        // 残件数を超えず、終端では取得を短絡
        Integer remainingRecords = Math.max(0, paginationCursor.getNumRecords() - prepared.startIndex);
        // 入力の上限を維持して今回の件数だけを縮小
        prepared.fetchSize = Math.min(pageQuery.fetchSize, remainingRecords);
        // 入力を変更せず確定した問い合わせ条件を返却
        return prepared;
    }

    /**
     * メール履歴の表示ページ
     *
     * @param paginationCursor ページ取得に使用した PaginationCursor
     * @param cursorFetchResult PaginationCursor が返したページ取得結果
     * @return 送信日時の昇順で並ぶメールと次ページ情報
     */
    public CaseEmailMessageWrapper createPage(
        Database.PaginationCursor paginationCursor,
        Database.CursorFetchResult cursorFetchResult
    ) {
        if (paginationCursor == null || cursorFetchResult == null) {
            return new CaseEmailMessageWrapper();
        }

        List<EmailMessage> emailMessages = new List<EmailMessage>();
        for (SObject record : cursorFetchResult.getRecords()) {
            emailMessages.add((EmailMessage) record);
        }

        Integer nextIndex = cursorFetchResult.getNextIndex();
        return new CaseEmailMessageWrapper(emailMessages, paginationCursor, nextIndex);
    }

    /**
     * ケースメールメッセージ一覧画面
     */
    public class PageQuery {
        public Id caseId;
        public Database.PaginationCursor paginationCursor;
        public Integer startIndex = 0;
        public Integer fetchSize = 0;
    }

    /**
     * ケースメールメッセージ一覧画面
     */
    public class CaseIdValidationResult {
        public Boolean isValid;
        public Id caseId;
        public String errorMessage;

        /**
         * ケースIDの検証結果
         * @param isValid 検証を通過したか
         * @param caseId 対象のケースID
         * @param errorMessage 検証で得られたエラーメッセージ
         */
        private CaseIdValidationResult(Boolean isValid, Id caseId, String errorMessage) {
            this.isValid = isValid == true;
            this.caseId = caseId;
            this.errorMessage = errorMessage ?? '';
        }
    }

    /**
     * ケースメールメッセージ一覧画面
     */
    public class PageQueryResult {
        public Boolean isValid;
        public PageQuery pageQuery;
        public String errorMessage;

        /**
         * ページ照会の判定結果
         * @param isValid 検証を通過したか
         * @param pageQuery ページ取得に使うクエリ情報
         * @param errorMessage 検証で得られたエラーメッセージ
         */
        private PageQueryResult(Boolean isValid, PageQuery pageQuery, String errorMessage) {
            this.isValid = isValid == true;
            this.pageQuery = pageQuery;
            this.errorMessage = errorMessage ?? '';
        }
    }
}