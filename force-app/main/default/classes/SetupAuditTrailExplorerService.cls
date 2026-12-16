/**
 * 設定変更履歴エクスプローラー画面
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
    public static Datetime getMidnight(Date day) {
        return Datetime.newInstance(day, Time.newInstance(0, 0, 0, 0));
    }

    /**
     * 設定変更履歴エクスプローラー画面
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
            // ページごとに履歴と続きの位置を初期化
            this.result = new SetupAuditTrailExplorerWrapper();
        }

        /**
         * CSV ページへの明細追加と次ページへの繰り越し
         * @param rows 前回の照会に続く明細。
         * @return 上限を超える行がまだ見つからなければtrue。
         */
        public Boolean append(List<SetupAuditTrail> rows) {
            for (SetupAuditTrail row : rows) {
                // CSVに含める文字項目の合計長を加算
                this.textLength += getTextLength(row.Action) + getTextLength(row.Display) + getTextLength(row.CreatedBy?.Username) +
                    getTextLength(row.ResponsibleNamespacePrefix) + getTextLength(row.Section) + getTextLength(row.DelegateUser) +
                    getTextLength(row.CreatedByContext) + getTextLength(row.CreatedByIssuer);
                // 最初の行を確保し、件数または文字数の上限でページを区切る
                if (this.result.records.size() == this.maximum || (this.textLength > this.textBudget && !this.result.records.isEmpty())) {
                    // 未収録の行を次回取得できるように直前の履歴を基準に設定
                    SetupAuditTrail last = this.result.records[this.result.records.size() - 1];
                    // 同一時刻の履歴を区別する境界IDを保持
                    this.result.nextId = last.Id;
                    // 次回の取得範囲を決める変更日時を保持
                    this.result.nextTime = last.CreatedDate;
                    return false;
                }
                // ページに収まった履歴だけを収録
                this.result.records.add(row);
            }
            return true;
        }
    }

    /**
     * 未入力を考慮した文字数の取得
     * @param value 判定または変換する値
     * @return 未入力を考慮した文字数
     */
    private static Integer getTextLength(String value) {
        return value?.length() ?? 0;
    }

    /**
     * 重複を除いた絞り込み候補
     * @param rows 取得した設定変更履歴。
     * @param sizeLimit ページに含める最大件数。
     * @return 取得ページと続きのカーソル。
     */
    public static SetupAuditTrailExplorerWrapper summarizeOptions(List<SetupAuditTrail> rows, Integer sizeLimit) {
        // 候補抽出後の再開位置を確定
        SetupAuditTrailExplorerWrapper response = buildPageBoundary(rows, sizeLimit);
        Set<String> actions = new Set<String>();
        Set<String> sections = new Set<String>();
        Set<String> namespaces = new Set<String>();
        Set<String> delegates = new Set<String>();
        response.userOptions = new Map<String, String>();
        response.userNames = new Map<String, String>();
        for (Integer index = 0; index < Math.min(rows.size(), sizeLimit); index++) {
            SetupAuditTrail row = rows[index];
            // 参照できる作成者の情報だけを絞り込み候補に含める
            if (row.CreatedById != null && row.CreatedBy != null) {
                String userId = String.valueOf(row.CreatedById);
                if (String.isNotBlank(row.CreatedBy.Username)) {
                    response.userOptions.put(userId, row.CreatedBy.Username);
                }
                if (String.isNotBlank(row.CreatedBy.Name)) {
                    response.userNames.put(userId, row.CreatedBy.Name);
                }
            }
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
     * 元の履歴を保持したまま次ページの境界を設定
     * @param rows 取得済みの監査履歴
     * @param sizeLimit 取得件数の上限
     * @return 次ページの境界だけを設定した応答
     */
    private static SetupAuditTrailExplorerWrapper buildPageBoundary(List<SetupAuditTrail> rows, Integer sizeLimit) {
        SetupAuditTrailExplorerWrapper response = new SetupAuditTrailExplorerWrapper();
        if (rows.size() <= sizeLimit) {
            return response;
        }
        SetupAuditTrail lastRow = rows[sizeLimit - 1];
        response.nextId = lastRow.Id;
        response.nextTime = lastRow.CreatedDate;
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
        // 一致件数の集計を再開する境界を確定
        SetupAuditTrailExplorerWrapper result = buildPageBoundary(rows, sizeLimit);
        Boolean includeAll = String.isBlank(section);
        for (Integer index = 0; index < Math.min(rows.size(), sizeLimit); index++) {
            SetupAuditTrail row = rows[index];
            if (includeAll || section.equals(row.Section)) {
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
        // 詳細一覧の続きの位置を確定
        SetupAuditTrailExplorerWrapper response = buildPageBoundary(rows, sizeLimit);
        // 先読みした1件は次のページで表示
        for (Integer index = 0; index < Math.min(rows.size(), sizeLimit); index++) {
            response.records.add(rows[index]);
        }
        return response;
    }

    /**
     * ページ単位の履歴集計
     * @param rows 取得した設定変更履歴。
     * @param sizeLimit ページに含める最大件数。
     * @return 分析集計と続きのカーソル。
     */
    public static SetupAuditTrailExplorerWrapper summarizeChart(List<SetupAuditTrail> rows, Integer sizeLimit) {
        // グラフの集計対象と次回の取得位置を確定
        SetupAuditTrailExplorerWrapper response = buildPageBoundary(rows, sizeLimit);
        Map<String, SetupAuditTrailExplorerWrapper.Bucket> buckets = new Map<String, SetupAuditTrailExplorerWrapper.Bucket>();
        for (Integer index = 0; index < Math.min(rows.size(), sizeLimit); index++) {
            SetupAuditTrail row = rows[index];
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
                buckets.put(key, bucket);
            }
            bucket.count++;
        }
        response.buckets = buckets.values();
        return response;
    }

    /**
     * 代理ユーザーの表示名の索引
     * @param delegates 実行者から参照可能な代理ユーザー
     * @return 小文字のログイン名と表示名の対応
     */
    public static Map<String, String> getDelegateNames(List<User> delegates) {
        // 代理操作のない履歴には空の索引を用意
        Map<String, String> names = new Map<String, String>();
        // 参照できたユーザーだけを候補に含める
        for (User delegate : delegates) {
            // 履歴とユーザーのログイン名の大文字小文字の違いを吸収
            names.put(delegate.Username.toLowerCase(), delegate.Name);
        }
        // 一覧と分析画面の名前解決に同じ索引を使用
        return names;
    }

    /**
     * 画面とCSVに共通する設定変更履歴の列見出し
     * @return 項目API名と利用者の言語での表示ラベル
     */
    public static Map<String, String> getColumnLabels() {
        // 履歴と関連ユーザーのラベルを同じ索引に保持
        Map<String, String> labels = new Map<String, String>();
        // 一覧とCSVの表示対象項目に限定
        for (Schema.SObjectField field : new List<Schema.SObjectField>{
            SetupAuditTrail.CreatedDate, User.Username, SetupAuditTrail.ResponsibleNamespacePrefix,
            SetupAuditTrail.Action, SetupAuditTrail.Display, SetupAuditTrail.Section, SetupAuditTrail.DelegateUser,
            SetupAuditTrail.Id, SetupAuditTrail.CreatedById, SetupAuditTrail.SystemModstamp, SetupAuditTrail.CreatedByContext, SetupAuditTrail.CreatedByIssuer
        }) {
            // 実行者の言語で表示項目の定義を取得
            Schema.DescribeFieldResult definition = field.getDescribe();
            // 項目API名を画面の列名と対応付ける
            labels.put(definition.getName(), definition.getLabel());
        }
        // 両方の出力で使用する列名を返却
        return labels;
    }

    /**
     * 代理操作のある履歴から照会対象を抽出
     * @param rows 集計対象の履歴
     * @return 重複を除いた代理ユーザーのログイン名
     */
    public static Set<String> collectDelegateNames(List<SetupAuditTrail> rows) {
        // 同じ代理ユーザーを一度だけ照会
        Set<String> delegates = new Set<String>();
        // 現在のページに含まれる履歴だけを対象にする
        for (SetupAuditTrail row : rows) {
            // 本人による操作は照会対象から除外
            if (String.isNotBlank(row.DelegateUser)) {
                // 表示名の解決に必要なログイン名を保持
                delegates.add(row.DelegateUser);
            }
        }
        // 代理操作がなければ空の集合を返却
        return delegates;
    }
}