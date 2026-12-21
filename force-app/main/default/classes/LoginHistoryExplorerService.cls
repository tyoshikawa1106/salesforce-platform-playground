/**
 * ログイン履歴エクスプローラー画面
 */
public with sharing class LoginHistoryExplorerService {
    private static final List<String> MATCH_COLUMNS = new List<String>{
        'Application',
        'Browser',
        'Platform',
        'LoginUrl',
        'LoginSubType',
        'TlsProtocol',
        'ForwardedForIp',
        'CountryIso',
        'AuthMethodReference',
        'AuthContextClassRef',
        'CipherSuite',
        'ApiType',
        'ApiVersion',
        'ClientVersion',
        'OptionsIsGet',
        'OptionsIsPost',
        'AuthenticationServiceId',
        'LoginGeoId'
    };

    /**
     * ログイン履歴エクスプローラー画面
     */
    public class Criteria {
        public Date monthStart;
        public Date day;
        public Map<String, String> historyFilter;
        public Boolean allHistory;
        public Id userId;
        public String loginType;
        public String status;
        public String sourceIp;
        public Id nextId;
        public Datetime nextTime;
        public Datetime cutoff;
        // サーバーで確定した検索範囲。開始時刻を含み、終了時刻は含まない
        public Datetime startAt;
        public Datetime endAt;
        public Id recordId;
        public Boolean includeUserLabels;

        /**
         * SOQL 取得後に照合する履歴項目
         * @return ログイン履歴の項目 API 名と、各項目に完全一致させる値の対応
         */
        public Map<String, String> getHistoryTerms() {
            Map<String, String> terms = new Map<String, String>();
            // 状況が指定された場合だけ検索条件に反映
            if (String.isNotBlank(this.status)) {
                // 状況の前後空白による一致漏れを防止
                terms.put('Status', this.status.trim());
            }
            // 追加の列フィルターが指定された場合に適用
            if (this.historyFilter != null) {
                for (String column : MATCH_COLUMNS) {
                    String key = column.substring(0, 1).toLowerCase() + column.substring(1);
                    // 検索対象の列に対応する入力値を取得
                    String value = this.historyFilter.get(key);
                    if (String.isNotBlank(value)) {
                        terms.put(column, value.trim());
                    }
                }
            }
            return terms;
        }

        /**
         * 月別・日別の検索期間
         * @return 指定月との整合が取れた範囲。不正なら null。
         */
        public Criteria applyMonth() {
            // 日付の範囲を検証する基準月を取得
            Date month = this.monthStart;
            // 基準月の不正と対象月外の日付を拒否
            if (month == null || month.day() != 1 || (this.day != null && this.day.toStartOfMonth() != month)) {
                return null;
            }
            // 日付指定がない場合は月初から検索
            Date start = this.day == null ? month : this.day;
            // 検索対象に含めない翌日または翌月の初日を決定
            Date finish = this.day == null ? month.addMonths(1) : this.day.addDays(1);
            Time midnight = Time.newInstance(0, 0, 0, 0);
            // 実行者のタイムゾーンで検索開始日時を確定
            this.startAt = Datetime.newInstance(start, midnight);
            Datetime periodEnd = Datetime.newInstance(finish, midnight);
            // 選択した期間が既存の検索終了日時より早い場合に短縮
            if (periodEnd < this.endAt) {
                // 対象期間外の履歴を検索範囲から除外
                this.endAt = periodEnd;
            }
            return this;
        }
    }

    /**
     * 検索語との一致判定
     * @param row 判定対象の履歴行
     * @param terms 照合する検索語
     * @return 検索語との一致判定
     */
    private static Boolean matchesTerms(SObject row, Map<String, String> terms) {
        for (String column : terms.keySet()) {
            Object value = row.get(column);
            if (value == null || !terms.get(column).equals(String.valueOf(value))) {
                return false;
            }
        }
        return true;
    }

    /**
     * ログイン履歴の参照権限
     * @param permissions 現在のセッションの権限。
     * @return ログイン履歴の監視権限またはユーザー管理権限がある場合は true
     */
    public Boolean canMonitor(List<UserPermissionAccess> permissions) {
        return (
            !permissions.isEmpty() &&
            (permissions[0].PermissionsMonitorLoginHistory || permissions[0].PermissionsManageUsers)
        );
    }

    /**
     * 利用者のタイムゾーンでの検索期間判定
     * @param request 対象期間・絞り込み条件・続きの日時と ID を含む検索条件の JSON
     * @return 検索期間を設定した条件。条件が null、ページ境界が片方だけ、または対象月と日付が矛盾する場合は null
     */
    public Criteria readCriteria(String request) {
        Criteria criteria = (Criteria) JSON.deserialize(request, Criteria.class);
        if (criteria == null || (criteria.nextId == null) != (criteria.nextTime == null)) {
            return null;
        }
        Datetime now = System.now();
        if (criteria.cutoff == null || criteria.cutoff > now) {
            criteria.cutoff = now;
        }
        // 全期間・月別ともに検索前にIPアドレスの前後空白を除去
        criteria.sourceIp = criteria.sourceIp?.trim();
        criteria.endAt = criteria.cutoff;
        criteria.startAt = null;
        if (criteria.allHistory == true) {
            return criteria;
        }
        return criteria.applyMonth();
    }

    /**
     * 履歴に含まれるユーザー ID の抽出
     * @param records 1 ページ分のログイン履歴
     * @return 重複を除いたユーザー ID。
     */
    public Set<Id> collectUserIds(List<LoginHistory> records) {
        Set<Id> ids = new Set<Id>();
        for (LoginHistory record : records) {
            ids.add(record.UserId);
        }
        return ids;
    }

    /**
     * 履歴の表示行と次ページの開始位置
     * @param records 上限より1件多く取得した履歴。
     * @param size 先読み分を除いた、今回の照合対象件数の上限
     * @param terms ログイン履歴の項目 API 名と完全一致させる値。空なら全行が対象
     * @return 条件に一致した履歴。続きがある場合は、絞り込み前の最終行の日時と ID を含む
     */
    public LoginHistoryExplorerWrapper buildPage(List<LoginHistory> records, Integer size, Map<String, String> terms) {
        LoginHistoryExplorerWrapper wrapper = new LoginHistoryExplorerWrapper();
        for (Integer index = 0; index < Math.min(records.size(), size); index++) {
            LoginHistory row = records[index];
            // 一覧・件数・CSV で同一の表示列を照合
            if (matchesTerms(row, terms)) {
                wrapper.records.add(row);
            }
        }
        if (records.size() > size) {
            LoginHistory boundary = records[size - 1];
            wrapper.nextId = boundary.Id;
            wrapper.nextTime = boundary.LoginTime;
        }
        return wrapper;
    }

    /**
     * ユーザー ID 別の氏名とログイン名
     * @param users 履歴に含まれ、実行ユーザーが参照できるユーザー
     * @return ユーザーID別のログイン名と氏名
     */
    public UserLabels buildUserLabels(List<User> users) {
        // 履歴行から氏名とログイン名を別々に参照できるように初期化
        UserLabels labels = new UserLabels();
        for (User person : users) {
            // ユーザーIDにログイン名を関連付け
            labels.usernames.put(person.Id, person.Username);
            // 同じIDに画面表示用の氏名を関連付け
            labels.displayNames.put(person.Id, person.Name);
        }
        // 履歴の表示に使う2種類の名前をまとめて返却
        return labels;
    }

    /**
     * 参照可能な履歴項目と表示ラベル
     * @return ログイン履歴の項目 API 名と実行ユーザーの言語での表示ラベルの対応
     */
    public Map<String, String> getFieldLabels() {
        // 画面の列と照会項目を同じ定義から決定
        Map<String, String> labels = new Map<String, String>();
        // 組織で使用できるログイン履歴項目を走査
        for (
            Schema.SObjectField field : LoginHistory.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED)
                .fields.getMap()
                .values()
        ) {
            // 実行者の言語と参照権限を取得
            Schema.DescribeFieldResult definition = field.getDescribe();
            // 参照権限のない項目を照会対象から除外
            if (definition.isAccessible()) {
                // API名と表示ラベルを対応付ける
                labels.put(definition.getName(), definition.getLabel());
            }
        }
        // 参照可能な項目だけを返却
        return labels;
    }

    /**
     * 参照可能なユーザーのログイン名と氏名
     */
    public class UserLabels {
        public Map<Id, String> usernames = new Map<Id, String>();
        public Map<Id, String> displayNames = new Map<Id, String>();
    }
}