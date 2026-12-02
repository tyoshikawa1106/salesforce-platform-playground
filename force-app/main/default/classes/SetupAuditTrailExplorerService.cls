/**
 * 設定変更履歴の検索期間と表示データ
 */
public with sharing class SetupAuditTrailExplorerService {
    private static final Integer CSV_TEXT_BUDGET = 500000;

    /**
     * 履歴参照権限の判定
     * @param permissions 実行ユーザーの実効権限
     * @throws AuraHandledException 権限を確認できないか、権限が不足する場合
     */
    public static void requireAccess(List<UserPermissionAccess> permissions) {
        // 権限不足と照会失敗で、それぞれの対処方法を伝える
        String message;
        if (permissions.isEmpty()) {
            message = '利用権限の確認：権限を確認できませんでした。もう一度お試しください。';
        } else if (permissions[0].PermissionsViewSetupAuditTrail != true) {
            message = '利用権限の確認：「設定変更履歴の参照」権限が必要です。システム管理者にお問い合わせください。';
        }
        if (message != null) {
            // 画面とApex呼び出し元に同じ拒否理由を返す
            AuraHandledException error = new AuraHandledException(message);
            error.setMessage(message);
            throw error;
        }
    }

    /**
     * 対象月と指定日の検証
     * @param monthStart 対象月の初日。
     * @param day 指定日。未指定なら月全体。
     */
    public static void checkPeriod(Date monthStart, Date day) {
        if (monthStart?.day() != 1 || (day ?? monthStart).toStartOfMonth() != monthStart) {
            throw new AuraHandledException('対象月と日付を確認してください。');
        }
    }

    /**
     * カーソルの日時と ID の検証
     * @param nextId 直前ページの境界レコードID。
     * @param nextTime 直前ページの境界日時。
     */
    public static void checkCursor(Id nextId, Datetime nextTime) {
        if ((nextId == null) != (nextTime == null)) {
            throw new AuraHandledException('ページの取得条件が不正です。');
        }
    }

    /**
     * 利用者のタイムゾーンでの日付境界
     * @param day 指定日。未指定なら月全体。
     * @return 日付に対応する午前0時。
     */
    public static Datetime midnight(Date day) {
        return Datetime.newInstance(day, Time.newInstance(0, 0, 0, 0));
    }

    /**
     * 件数・文字数上限付き CSV ページ
     */
    public class CsvPage {
        public SetupAuditTrailExplorerWrapper result { get; private set; }
        private Integer maximum;
        @TestVisible private Integer textBudget = CSV_TEXT_BUDGET;
        private Integer textLength = 0;

        /**
         * CSV ページの初期化
         * @param maximum 出力可能な最大件数。
         */
        public CsvPage(Integer maximum) {
            this.maximum = maximum;
            result = new SetupAuditTrailExplorerWrapper();
        }

        /**
         * CSV ページへの明細追加と次ページへの繰り越し
         * @param rows 前回の照会に続く明細。
         * @return 上限を超える行がまだ見つからなければtrue。
         */
        public Boolean append(List<SetupAuditTrail> rows) {
            for (SetupAuditTrail row : rows) {
                textLength += length(row.Action) + length(row.Display) + length(row.CreatedBy?.Username) +
                    length(row.ResponsibleNamespacePrefix) + length(row.Section) + length(row.DelegateUser) +
                    length(row.CreatedByContext) + length(row.CreatedByIssuer);
                if (result.records.size() == maximum || (textLength > textBudget && !result.records.isEmpty())) {
                    SetupAuditTrail last = result.records[result.records.size() - 1];
                    result.nextId = last.Id;
                    result.nextTime = last.CreatedDate;
                    return false;
                }
                result.records.add(row);
            }
            return true;
        }
    }

    /**
     * 未入力を考慮した文字数の取得
     * @param value 判定または変換する値
     * @return 未入力を考慮した文字数
     */
    private static Integer length(String value) {
        return value?.length() ?? 0;
    }

    /**
     * 重複を除いた絞り込み候補
     * @param rows 取得した設定変更履歴。
     * @param sizeLimit ページに含める最大件数。
     * @return 取得ページと続きのカーソル。
     */
    public static SetupAuditTrailExplorerWrapper summarizeOptions(List<SetupAuditTrail> rows, Integer sizeLimit) {
        SetupAuditTrailExplorerWrapper response = page(rows, sizeLimit);
        Set<String> actions = new Set<String>();
        Set<String> sections = new Set<String>();
        Set<String> namespaces = new Set<String>();
        Set<String> delegates = new Set<String>();
        response.userOptions = new Map<String, String>();
        response.userNames = new Map<String, String>();
        for (SetupAuditTrail row : rows) {
            collectUserOption(response, row);
            actions.add(row.Action);
            sections.add(row.Section);
            namespaces.add(row.ResponsibleNamespacePrefix);
            delegates.add(row.DelegateUser);
        }
        actions.remove(null);
        sections.remove(null);
        namespaces.remove(null);
        delegates.remove(null);
        response.options = new Map<String, List<String>>{
            'action' => new List<String>(actions),
            'section' => new List<String>(sections),
            'namespacePrefix' => new List<String>(namespaces),
            'delegateUser' => new List<String>(delegates)
        };
        return response;
    }

    /**
     * 履歴の作成者 ID に対応する絞り込み候補
     * @param response 処理に使用する応答
     * @param row 判定対象の履歴行
     */
    private static void collectUserOption(SetupAuditTrailExplorerWrapper response, SetupAuditTrail row) {
        if (row.CreatedById == null || row.CreatedBy == null) {
            return;
        }
        String userId = String.valueOf(row.CreatedById);
        if (String.isNotBlank(row.CreatedBy.Username)) {
            response.userOptions.put(userId, row.CreatedBy.Username);
        }
        if (String.isNotBlank(row.CreatedBy.Name)) {
            response.userNames.put(userId, row.CreatedBy.Name);
        }
    }

    /**
     * 監査履歴の1ページ分の組み立て
     * @param rows 取得済みの監査履歴
     * @param sizeLimit 取得件数の上限
     * @return 監査履歴の1ページ分
     */
    private static SetupAuditTrailExplorerWrapper page(List<SetupAuditTrail> rows, Integer sizeLimit) {
        SetupAuditTrailExplorerWrapper response = new SetupAuditTrailExplorerWrapper();
        if (rows.size() <= sizeLimit) {
            return response;
        }
        SetupAuditTrail lastRow = rows[sizeLimit - 1];
        response.nextId = lastRow.Id;
        response.nextTime = lastRow.CreatedDate;
        for (Integer index = rows.size() - 1; index >= sizeLimit; index--) {
            rows.remove(index);
        }
        return response;
    }

    /**
     * セクション照合結果とページ境界
     * @param rows 作成日時・ID降順の照合行。
     * @param sizeLimit 読み進める元ページの件数。
     * @param section 表示言語のセクション名。未指定なら全行を返す。
     * @return 一致行がなくても元ページの続きを取得できる応答。
     */
    public static SetupAuditTrailExplorerWrapper summarizeMatches(List<SetupAuditTrail> rows, Integer sizeLimit, String section) {
        SetupAuditTrailExplorerWrapper result = page(rows, sizeLimit);
        if (String.isBlank(section)) {
            result.records = rows;
            return result;
        }
        for (SetupAuditTrail row : rows) {
            if (section.equals(row.Section)) {
                result.records.add(row);
            }
        }
        return result;
    }

    /**
     * 履歴明細ページ
     * @param rows 取得した設定変更履歴。
     * @param sizeLimit ページに含める最大件数。
     * @return 取得ページと続きのカーソル。
     */
    public static SetupAuditTrailExplorerWrapper summarizeDetails(List<SetupAuditTrail> rows, Integer sizeLimit) {
        SetupAuditTrailExplorerWrapper response = page(rows, sizeLimit);
        response.records = rows;
        return response;
    }

    /**
     * ページ単位の履歴集計
     * @param rows 取得した設定変更履歴。
     * @param sizeLimit ページに含める最大件数。
     * @return 分析集計と続きのカーソル。
     */
    public static SetupAuditTrailExplorerWrapper summarizeChart(List<SetupAuditTrail> rows, Integer sizeLimit) {
        SetupAuditTrailExplorerWrapper response = page(rows, sizeLimit);
        Map<String, SetupAuditTrailExplorerWrapper.Bucket> buckets = new Map<String, SetupAuditTrailExplorerWrapper.Bucket>();
        for (SetupAuditTrail row : rows) {
            String day = String.valueOf(row.CreatedDate.date());
            String key = JSON.serialize(new List<String>{
                day, row.CreatedById, row.Action, row.Section, row.ResponsibleNamespacePrefix, row.DelegateUser
            });
            SetupAuditTrailExplorerWrapper.Bucket bucket = buckets.get(key);
            if (bucket == null) {
                bucket = new SetupAuditTrailExplorerWrapper.Bucket();
                bucket.day = day;
                bucket.userId = row.CreatedById;
                bucket.userName = row.CreatedBy?.Name;
                bucket.loginName = row.CreatedBy?.Username;
                bucket.action = row.Action;
                bucket.section = row.Section;
                bucket.namespacePrefix = row.ResponsibleNamespacePrefix;
                bucket.delegateUser = row.DelegateUser;
                bucket.count = 0;
                buckets.put(key, bucket);
            }
            bucket.count++;
        }
        response.buckets = buckets.values();
        return response;
    }
}