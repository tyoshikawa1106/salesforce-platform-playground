/**
 * ログイン履歴の期間・ページ境界・表示値
 */
public with sharing class LoginHistoryExplorerService {
    private static final List<String> MATCH_COLUMNS = new List<String>{
        'Application', 'Browser', 'Platform', 'LoginUrl', 'LoginSubType', 'TlsProtocol',
        'ForwardedForIp', 'CountryIso', 'AuthMethodReference', 'AuthContextClassRef', 'CipherSuite',
        'ApiType', 'ApiVersion', 'ClientVersion', 'OptionsIsGet', 'OptionsIsPost', 'AuthenticationServiceId', 'LoginGeoId'
    };

    /**
     * 月別検索・全期間出力の期間条件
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
        public Map<String, String> historyTerms() {
            Map<String, String> terms = new Map<String, String>();
            if (String.isNotBlank(status)) {
                terms.put('Status', status.trim());
            }
            if (historyFilter != null) {
                for (String column : MATCH_COLUMNS) {
                    String key = column.substring(0, 1).toLowerCase() + column.substring(1);
                    String value = historyFilter.get(key);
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
            Date month = monthStart;
            if (month == null || month.day() != 1 || (day != null && day.toStartOfMonth() != month)) {
                return null;
            }
            Date start = day == null ? month : day;
            Date finish = day == null ? month.addMonths(1) : day.addDays(1);
            Time midnight = Time.newInstance(0, 0, 0, 0);
            startAt = Datetime.newInstance(start, midnight);
            Datetime periodEnd = Datetime.newInstance(finish, midnight);
            if (periodEnd < endAt) {
                endAt = periodEnd;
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
        return !permissions.isEmpty() && (permissions[0].PermissionsMonitorLoginHistory || permissions[0].PermissionsManageUsers);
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
     * @param page ユーザー ID 別の氏名とログイン名を書き込むページ
     */
    public void setUserLabels(List<User> users, LoginHistoryExplorerWrapper page) {
        for (User person : users) {
            page.usernames.put(person.Id, person.Username);
            page.displayNames.put(person.Id, person.Name);
        }
    }
}
