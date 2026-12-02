/** 検索期間の確定と、ログイン履歴のページ境界・表示名の組み立てを担当する。 */
public with sharing class LoginHistoryExplorerService {
    /** 月別検索・全期間出力の条件。startAt と endAt はサーバーで確定する。 */
    public class Criteria {
        public Date monthStart;
        public Date day;
        public HistoryFilter historyFilter;
        public Boolean allHistory;
        public Id userId;
        public String loginType;
        public String status;
        public String sourceIp;
        public Id nextId;
        public Datetime nextTime;
        public Datetime cutoff;
        public Datetime startAt;
        public Datetime endAt;
        public Boolean analysis;
        public Boolean includeUserLabels;

        /** SOQL で条件に指定できない履歴項目をまとめる。
         * @return 指定された列と完全一致させる値。
         */
        public Map<String, String> historyTerms() {
            return populatedTerms(new Map<String, String>{
                'Status' => status, 'Application' => historyFilter?.application,
                'Browser' => historyFilter?.browser, 'Platform' => historyFilter?.platform,
                'LoginUrl' => historyFilter?.loginUrl, 'LoginSubType' => historyFilter?.loginSubType,
                'TlsProtocol' => historyFilter?.tlsProtocol
            });
        }

        /** 日付を検証して月または日の範囲に絞る。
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

    /** 履歴一覧の追加の表示列条件。 */
    public class HistoryFilter {
        public String application;
        public String browser;
        public String platform;
        public String loginUrl;
        public String loginSubType;
        public String tlsProtocol;
    }

    private static Map<String, String> populatedTerms(Map<String, String> values) {
        Map<String, String> terms = new Map<String, String>();
        for (String column : values.keySet()) {
            if (String.isNotBlank(values.get(column))) {
                terms.put(column, values.get(column).trim());
            }
        }
        return terms;
    }

    private static Boolean matchesTerms(SObject row, Map<String, String> terms) {
        for (String column : terms.keySet()) {
            if (!terms.get(column).equalsIgnoreCase((String)row.get(column))) {
                return false;
            }
        }
        return true;
    }

    /** 実行ユーザーの実効権限を判定する。
     * @param permissions 現在のセッションの権限。
     * @return 組織のログイン履歴を監視できるか。
     */
    public Boolean canMonitor(List<UserPermissionAccess> permissions) {
        return !permissions.isEmpty() && (permissions[0].PermissionsMonitorLoginHistory || permissions[0].PermissionsManageUsers);
    }

    /** 外部入力を検証し、利用者のタイムゾーンで半開区間を決める。
     * @param request JSON 化した条件。
     * @return 不正な条件は null、それ以外は検証済みの条件。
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

    /** 一括でログイン名を照会するため対象 ID をまとめる。
     * @param records 取得ページ。
     * @return 重複を除いたユーザー ID。
     */
    public Set<Id> collectUserIds(List<LoginHistory> records) {
        Set<Id> ids = new Set<Id>();
        for (LoginHistory record : records) {
            ids.add(record.UserId);
        }
        return ids;
    }

    /** 表示可能なレコードと次回の開始位置を返す。
     * @param records 上限より1件多く取得した履歴。
     * @param size 1ページの上限。
     * @param terms 表示列の完全一致条件。空なら全行。
     * @return 次回要求用の境界を含むページ。
     */
    public LoginHistoryExplorerWrapper buildPage(List<LoginHistory> records, Integer size, Map<String, String> terms) {
        LoginHistoryExplorerWrapper wrapper = new LoginHistoryExplorerWrapper();
        for (Integer index = 0; index < Math.min(records.size(), size); index++) {
            LoginHistory row = records[index];
            // 一覧・件数・CSV で同一の表示列を照合する。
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

    /** ユーザーの氏名とログイン名を同じ参照 ID に対応付ける。
     * @param users 閲覧できるユーザー。
     * @param page ルックアップとグラフに返すページ。
     */
    public void setUserLabels(List<User> users, LoginHistoryExplorerWrapper page) {
        for (User person : users) {
            page.usernames.put(person.Id, person.Username);
            page.displayNames.put(person.Id, person.Name);
        }
    }
}
