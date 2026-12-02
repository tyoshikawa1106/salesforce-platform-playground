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
        public EventFilter eventFilter;
        public Id nextId;
        public Datetime nextTime;
        public Datetime cutoff;
        public Datetime startAt;
        public Datetime endAt;
        public Boolean analysis;

        /** SOQL で条件に指定できない履歴項目をまとめる。
         * @return 指定された列と完全一致させる値。
         */
        public Map<String, String> historyTerms() {
            return populatedTerms(new Map<String, String>{
                'Status' => status, 'Application' => historyFilter?.application,
                'Browser' => historyFilter?.browser, 'Platform' => historyFilter?.platform
            });
        }

        /** 同じユーザーとIPの候補検索を月内の前後1分に限定
         * @return 検証済みの期間と検索条件。ユーザー・IPの欠落または範囲外の場合は null
         */
        public Criteria applyNearbyWindow() {
            Datetime center = eventFilter.nearTime;
            if (userId == null || String.isBlank(sourceIp) || center < startAt || center > endAt) {
                return null;
            }
            restrictRange(center.addMinutes(-1), center.addMinutes(1));
            return this;
        }
        // 月・日・照合対象の秒と基準時刻の共通部分を使う。
        private void restrictRange(Datetime lower, Datetime upper) {
            startAt = lower > startAt ? lower : startAt;
            endAt = upper < endAt ? upper : endAt;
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
            Datetime instant = historyFilter?.instant ?? eventFilter?.instant;
            if (instant != null) {
                // 表示上同じ秒のレコードをすべて含め、月・日・取得基準時刻の範囲を維持する。
                Datetime second = Datetime.newInstanceGmt(instant.dateGmt(), Time.newInstance(
                    instant.hourGmt(), instant.minuteGmt(), instant.secondGmt(), 0));
                restrictRange(second, second.addSeconds(1));
            }
            return this;
        }
    }

    /** 履歴一覧の追加の表示列条件。 */
    public class HistoryFilter {
        public Datetime instant;
        public String application;
        public String browser;
        public String platform;
    }

    /** イベント照合専用の条件と同時刻内の索引境界 */
    public class EventFilter {
        public Datetime instant;
        public String username;
        public String status;
        public String country;
        public String application;
        public String browser;
        public String platform;
        public String loginKey;
        public String sessionKey;
        public Id loginHistoryId;
        public Datetime nearTime;
        public Datetime eventTime;
        public String eventIdentifier;

        /** 利用者が指定したイベント表のテキスト列。
         * @return 監査キー以外の完全一致条件。
         */
        public Map<String, String> textTerms() {
            return populatedTerms(new Map<String, String>{
                'Username' => username, 'Status' => status, 'Country' => country,
                'Application' => application, 'Browser' => browser, 'Platform' => platform
            });
        }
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
        Criteria monthly = criteria.applyMonth();
        if (monthly != null && monthly.eventFilter?.nearTime != null) {
            return monthly.applyNearbyWindow();
        }
        return monthly;
    }

    /** 月内の索引境界と調査条件を検証
     * @param criteria 期間を確定した検索条件
     * @return イベント照合を開始または再開できるか
     */
    public Boolean canScanEvents(Criteria criteria) {
        // 全期間走査と片側だけのページ境界を受け付けない
        return criteria.startAt != null && criteria.eventFilter != null && (String.isNotBlank(criteria.eventFilter.loginKey) || String.isNotBlank(criteria.eventFilter.sessionKey) || String.isNotBlank(criteria.sourceIp) || criteria.eventFilter.loginHistoryId != null || criteria.eventFilter.instant != null || !criteria.eventFilter.textTerms().isEmpty())
            && (criteria.eventFilter.eventTime == null ? String.isBlank(criteria.eventFilter.eventIdentifier) :
                String.isNotBlank(criteria.eventFilter.eventIdentifier) && criteria.eventFilter.eventTime >= criteria.startAt && criteria.eventFilter.eventTime < criteria.endAt);
    }

    /** 調査条件が同一イベントで完全一致した行を返す
     * @param events 索引順に先読みしたイベント
     * @param criteria ログインキーとセッションキーの条件
     * @param size 先読みを含まない処理件数
     * @return 一致した各イベントと走査の再開位置
     */
    public LoginHistoryExplorerWrapper matchEvents(List<SObject> events, Criteria criteria, Integer size) {
        // 空の検索結果にも走査の基準時刻を返す
        LoginHistoryExplorerWrapper result = new LoginHistoryExplorerWrapper();
        result.events = new List<SObject>();
        result.cutoff = criteria.cutoff;
        // 条件に合わなかった末尾行も次の境界に使用する
        Map<String, String> terms = criteria.eventFilter.textTerms();
        for (Integer i = 0; i < Math.min(size, events.size()); i++) {
            SObject item = events[i];
            // 一方が未指定の場合は、もう一方のキーだけで判定する
            if (matchesEvent(item, criteria) && matchesTerms(item, terms)) {
                result.events.add(item);
            }
        }
        // 続きが実在する場合だけ次ページを案内する
        if (events.size() > size) {
            result.nextTime = (Datetime)events[size - 1].get('EventDate');
            result.eventIdentifier = (String)events[size - 1].get('EventIdentifier');
        }
        return result;
    }

    // 指定されたすべての条件が一つのイベントで成立するかを判定する
    private Boolean matchesEvent(SObject item, Criteria criteria) {
        return (criteria.userId == null || criteria.userId == (Id)item.get('UserId'))
                && (criteria.eventFilter.loginHistoryId == null || criteria.eventFilter.loginHistoryId == (Id)item.get('LoginHistoryId'))
                && (String.isBlank(criteria.sourceIp) || criteria.sourceIp.equalsIgnoreCase((String)item.get('SourceIp')))
                && (String.isBlank(criteria.eventFilter.loginKey) || criteria.eventFilter.loginKey.equals((String)item.get('LoginKey')))
                && (String.isBlank(criteria.eventFilter.sessionKey) || criteria.eventFilter.sessionKey.equals((String)item.get('SessionKey')));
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

    /** 閲覧可能なログイン名を表示行へ対応付ける。
     * @param users ページ内の参照先。
     * @return ユーザー ID とログイン名の対応。
     */
    public Map<Id, String> mapUsernames(List<User> users) {
        Map<Id, String> names = new Map<Id, String>();
        for (User person : users) {
            names.put(person.Id, person.Username);
        }
        return names;
    }

    /** 表示順は画面側で管理し、見出しには標準項目の翻訳を使う。
     * @return API 名と項目ラベルの対応。
     */
    public Map<String, String> getLabels() {
        Map<String, String> labels = new Map<String, String>();
        for (Schema.SObjectField field : new List<Schema.SObjectField>{
            LoginHistory.LoginTime, User.Username, LoginHistory.LoginType, LoginHistory.Status,
            LoginHistory.SourceIp, LoginHistory.Application, LoginHistory.Browser, LoginHistory.Platform
        }) {
            Schema.DescribeFieldResult definition = field.getDescribe();
            labels.put(definition.getName(), definition.getLabel());
        }
        return labels;
    }
}
