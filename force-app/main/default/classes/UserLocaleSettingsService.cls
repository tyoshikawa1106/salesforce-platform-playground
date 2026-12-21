/**
 * 言語・地域設定画面
 */
public with sharing class UserLocaleSettingsService {
    /**
     * 現在値と選択肢の表示データ
     * @param records 本人の設定、nullと空を許容
     * @return 現在値、候補、編集可否または取得失敗の案内
     */
    public UserLocaleSettingsWrapper createSettings(List<User> records) {
        // 現在の項目定義と権限を取得
        UserLocaleSettingsWrapper wrapper = this.createOptions();
        // 本人を取得できなかった場合は編集させない
        if (records == null || records.isEmpty()) {
            // 不完全な状態での保存を禁止
            wrapper.canEdit = false;
            // 取得失敗を画面へ通知
            wrapper.errorMessage = '言語・地域の設定を取得できませんでした。もう一度お試しください。';
            // 不完全な結果として返却
            return wrapper;
        }
        // 空でない取得結果から本人の設定を参照
        User currentUser = records[0];
        // 言語の現在値を保持
        wrapper.language = currentUser.LanguageLocaleKey ?? '';
        // 地域の現在値を保持
        wrapper.locale = currentUser.LocaleSidKey ?? '';
        // 画面表示に必要な値だけを返却
        return wrapper;
    }

    /**
     * 保存要求の項目・権限検証
     * @param language 保存する言語コード
     * @param locale 保存する地域コード
     * @return 本人の更新レコードまたは拒否理由
     */
    public UserLocaleSettingsWrapper prepareSave(String language, String locale) {
        // クライアントから候補や権限を受け取らず再評価
        UserLocaleSettingsWrapper options = this.createOptions();
        // 検証済みの本人更新要求へ変換
        UserLocaleSettingsWrapper wrapper = this.buildUpdate(language, locale, options);
        // 判定結果をControllerへ返却
        return wrapper;
    }

    /**
     * 有効な選択候補と編集可否
     * @return 選択可能な言語・地域と、両項目を編集できるかどうか
     */
    private UserLocaleSettingsWrapper createOptions() {
        // 候補と権限をまとめる結果を用意
        UserLocaleSettingsWrapper wrapper = new UserLocaleSettingsWrapper();
        // 言語項目の定義を取得
        Schema.DescribeFieldResult languageField = User.LanguageLocaleKey.getDescribe();
        // 地域項目の定義を取得
        Schema.DescribeFieldResult localeField = User.LocaleSidKey.getDescribe();
        // 現在のユーザーが更新できるか評価
        wrapper.canEdit =
            User.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).isUpdateable() &&
            languageField.isUpdateable() &&
            localeField.isUpdateable();
        // 有効な言語だけを候補へ追加
        wrapper.languages = this.createChoices(languageField.getPicklistValues());
        // 有効な地域だけを候補へ追加
        wrapper.locales = this.createChoices(localeField.getPicklistValues());
        // サーバーで評価した選択肢を返却
        return wrapper;
    }

    /**
     * 選択リストのコードと表示名
     * @param entries 項目の選択リスト定義
     * @return 有効な選択肢の保存値と表示ラベルの対応
     */
    private Map<String, String> createChoices(List<Schema.PicklistEntry> entries) {
        // 有効な候補の格納先を作成
        Map<String, String> choices = new Map<String, String>();
        // 定義済みの候補を順に検証
        for (Schema.PicklistEntry entry : entries) {
            // 無効化された候補は選択させない
            if (entry.isActive()) {
                // 利用者の言語に対応した表示名を保持
                choices.put(entry.getValue(), entry.getLabel());
            }
        }
        // 画面と保存検証で共通の候補を返却
        return choices;
    }

    /**
     * 本人の設定更新レコード
     * @param language 保存する言語コード、nullを許容
     * @param locale 保存する地域コード、nullを許容
     * @param options サーバーが取得した候補と権限
     * @return 更新対象または拒否理由
     */
    @TestVisible
    private UserLocaleSettingsWrapper buildUpdate(String language, String locale, UserLocaleSettingsWrapper options) {
        // 入力の候補情報を書き換えず結果を生成
        UserLocaleSettingsWrapper wrapper = new UserLocaleSettingsWrapper();
        // 更新権限がない要求を拒否
        if (!options.canEdit) {
            // 権限不足を利用者へ通知
            wrapper.errorMessage = '言語・地域を変更する権限が必要です。システム管理者にお問い合わせください。';
            // 更新対象を生成せず返却
            return wrapper;
        }
        // 未入力または候補外の言語を拒否
        if (String.isBlank(language) || !options.languages.containsKey(language)) {
            // 言語の再選択を案内
            wrapper.errorMessage = '利用可能な言語を選択してください。';
            // 更新対象を生成せず返却
            return wrapper;
        }
        // 未入力または候補外の地域を拒否
        if (String.isBlank(locale) || !options.locales.containsKey(locale)) {
            // 地域の再選択を案内
            wrapper.errorMessage = '利用可能な地域を選択してください。';
            // 更新対象を生成せず返却
            return wrapper;
        }
        // 言語の保存結果を用意
        wrapper.language = language;
        // 地域の保存結果を用意
        wrapper.locale = locale;
        // 本人の許可された2項目だけを更新対象にする
        wrapper.record = new User(Id = UserInfo.getUserId(), LanguageLocaleKey = language, LocaleSidKey = locale);
        // 検証済みの更新対象を返却
        return wrapper;
    }

    /**
     * Salesforce の本文と参照可能な対象項目の表示
     * @param names Salesforce が返した項目名
     * @param message Salesforce のエラー本文
     * @param code 保存拒否のステータスコード
     * @return 本文、対象項目、ステータスコード
     */
    private static String describeLocaleSaveReason(List<String> names, String message, StatusCode code) {
        // 言語と地域の保存で返された参照可能なユーザー項目を表示する。
        String detail = (message ?? '') + '（' + code + '）';
        if (names == null || names.isEmpty()) {
            return detail;
        }
        Map<String, Schema.SObjectField> fields = User.SObjectType.getDescribe(
            SObjectDescribeOptions.DEFERRED
        ).fields.getMap();
        String prefix = '';
        for (String name : names) {
            Schema.DescribeFieldResult field = fields.get(name)?.getDescribe();
            if (field?.isAccessible() == true) {
                prefix += '「' + field.getLabel() + '」';
            }
        }
        return prefix == '' ? detail : prefix + '：' + detail;
    }

    /**
     * 言語と地域の保存の失敗理由の集約
     * @param errors 行別の拒否理由
     * @return 重複を除いた表示用の理由
     */
    public static String describeLocaleSave(List<Database.Error> errors) {
        // Salesforce が返した順序で重複を除く。
        List<String> reasons = new List<String>();
        for (Database.Error failure : errors ?? new List<Database.Error>()) {
            String reason = describeLocaleSaveReason(
                failure.getFields(),
                failure.getMessage(),
                failure.getStatusCode()
            );
            if (!reasons.contains(reason)) {
                reasons.add(reason);
            }
        }
        return reasons.isEmpty()
            ? '言語・地域を保存できませんでした。選択した値とユーザーの更新権限、組織の入力規則を確認してください。'
            : String.join(reasons, '\n');
    }

    /**
     * 言語と地域の保存の失敗理由の集約
     * @param e 操作全体が失敗したときの例外
     * @return 重複を除いた表示用の理由
     */
    public static String describeLocaleSave(DmlException e) {
        // Salesforce が返した順序で重複を除く。
        List<String> reasons = new List<String>();
        for (Integer i = 0; i < e.getNumDml(); i++) {
            String reason = describeLocaleSaveReason(e.getDmlFieldNames(i), e.getDmlMessage(i), e.getDmlType(i));
            if (!reasons.contains(reason)) {
                reasons.add(reason);
            }
        }
        return reasons.isEmpty() ? e.getMessage() : String.join(reasons, '\n');
    }
}