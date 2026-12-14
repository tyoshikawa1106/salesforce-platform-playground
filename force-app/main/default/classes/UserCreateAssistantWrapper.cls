/**
 * ユーザー作成アシスタント画面
 */
public with sharing class UserCreateAssistantWrapper {
    // 参照権限のある標準・カスタム項目の値と入力条件
    @AuraEnabled
    public List<Map<String, Object>> fields { get; set; }

    // サーバーで読み直すコピー元
    @AuraEnabled
    public Id sourceId { get; set; }
    // コピー元の更新・無効化を要求
    // LWC の入力値を受け取る自動 setter に限り、Boolean 引数の警告を抑止する。
    @SuppressWarnings('PMD.AvoidBooleanMethodParameters')
    @AuraEnabled
    public Boolean deactivateSource { get; set; }
    // 権限セットの直接割り当てを引き継ぐ
    // LWC の入力値を受け取る自動 setter に限り、Boolean 引数の警告を抑止する。
    @SuppressWarnings('PMD.AvoidBooleanMethodParameters')
    @AuraEnabled
    public Boolean copyPermissionSets { get; set; }
    // グループ単位の割り当てを引き継ぐ
    // LWC の入力値を受け取る自動 setter に限り、Boolean 引数の警告を抑止する。
    @SuppressWarnings('PMD.AvoidBooleanMethodParameters')
    @AuraEnabled
    public Boolean copyPermissionSetGroups { get; set; }
    // 作成したユーザーだけにパスワードリセットメールを送信
    // LWC の入力値を受け取る自動 setter に限り、Boolean 引数の警告を抑止する。
    @SuppressWarnings('PMD.AvoidBooleanMethodParameters')
    @AuraEnabled
    public Boolean sendResetEmail { get; set; }
    // コピー元の変更項目だけを受け取る
    @AuraEnabled
    public String sourceValuesJson { get; set; }
    // 新規ユーザーに明示的に入力した値を受け取る
    @AuraEnabled
    public String targetValuesJson { get; set; }
    // 作成に成功したサーバー内部の割り当て先
    public Id targetId { get; set; }

    /**
     * フォーム項目の初期化
     */
    public UserCreateAssistantWrapper() {
        // 未取得時も空の一覧を返却
        fields = new List<Map<String, Object>>();
        // コピー元は既定で参照のみ
        deactivateSource = false;
        sendResetEmail = false;
        // 直接の割り当ては既定で引き継ぐ
        copyPermissionSets = true;
        // グループの割り当ても既定で引き継ぐ
        copyPermissionSetGroups = true;
    }

    /**
     * ユーザーの保存段階ごとに重複確認と割り当て結果を管理
     */
    public class SaveContext {
        private final String stage;
        private final Schema.SObjectType fieldType;
        private final Set<String> codes = new Set<String>();
        private final List<String> messages = new List<String>();
        private final Set<String> seen = new Set<String>();

        /**
         * 保存段階別の案内の初期化
         * @param stage 元ユーザー更新、新規作成、権限割り当ての処理段階
         */
        public SaveContext(String stage) {
            this.stage = stage;
            fieldType = stage == 'grant' ? PermissionSetAssignment.SObjectType : User.SObjectType;
        }

        /**
         * 保存結果に含まれるユーザーの拒否理由
         * @param failure Salesforce が返した行別エラー
         */
        public void addUserError(Database.Error failure) {
            codes.add(String.valueOf(failure.getStatusCode()));
            addMessage(userContext() + formatSaveReason(failure.getFields(), failure.getMessage(), failure.getStatusCode()));
        }

        /**
         * 組織内の照合で追加確認できた重複
         */
        public void addConfirmedUsernameConflict() {
            addMessage('同じ組織で「新規ユーザー」の「ユーザー名」がすでに使われています。');
        }

        /**
         * 権限割り当ての行別エラー
         * @param grant 対象の割り当て
         * @param failure Salesforce が返した行別エラー
         */
        public void addGrantError(PermissionSetAssignment grant, Database.Error failure) {
            addMessage(grantKind(grant) + '：' + formatSaveReason(failure.getFields(), failure.getMessage(), failure.getStatusCode()));
        }

        /**
         * 保存に失敗した操作
         * @return 画面上の操作名
         */
        private String userContext() {
            return stage == 'source' ? 'コピー元を更新できません。' : '新規ユーザーを作成できません。';
        }

        /**
         * 修正案内の重複除去
         * @param message 画面に公開可能な案内
         */
        private void addMessage(String message) {
            if (seen.add(message)) {
                messages.add(message);
            }
        }

        /**
         * DML 例外の行別エラー
         * @param e 保存時に発生した DML 例外
         * @param grants 例外の行番号と照合する割り当て一覧
         * @return 全行の修正方法を含む画面向け例外
         */
        public AuraHandledException fromException(DmlException e, List<PermissionSetAssignment> grants) {
            for (Integer i = 0; i < e.getNumDml(); i++) {
                String reason = e.getDmlMessage(i);
                if (stage == 'grant') {
                    Integer row = e.getDmlIndex(i);
                    PermissionSetAssignment grant = row != null && row >= 0 && row < grants.size() ? grants[row] : null;
                    addMessage(grantKind(grant) + '：' + formatSaveReason(e.getDmlFieldNames(i), reason, e.getDmlType(i)));
                } else {
                    addMessage(userContext() + formatSaveReason(e.getDmlFieldNames(i), reason, e.getDmlType(i)));
                }
            }
            // 行別情報を持たない DML 例外にも Salesforce の例外本文を使う
            if (messages.isEmpty() && String.isNotBlank(e.getMessage())) {
                addMessage(e.getMessage());
            }
            return toException();
        }

        /**
         * Salesforce の保存エラーの画面表示
         * @return 改行で区切った修正案内
         */
        public AuraHandledException toException() {
            // 行情報を含まない失敗にも操作に対応した確認方法を示す
            if (messages.isEmpty()) {
                addMessage(stage == 'grant' ? grantMessage(null) : userContext());
            }
            // Apex と LWC に同じ案内を返し、画面では各行をリスト項目にする
            String message = String.join(messages, '\n');
            AuraHandledException error = new AuraHandledException(message);
            error.setMessage(message);
            return error;
        }

        /**
         * 作成拒否後の重複確認の要否
         * @return 同一組織のユーザー名を追加照合する場合は true
         */
        public Boolean needsUsernameCheck() {
            return stage == 'target' && codes.contains('LICENSE_LIMIT_EXCEEDED') && !codes.contains('DUPLICATE_USERNAME');
        }

        /**
         * 修正案内の有無
         * @return 修正が必要な場合は true
         */
        public Boolean hasMessages() {
            return !messages.isEmpty();
        }

        /**
         * Salesforce の本文と参照可能な対象項目の表示
         * @param names Salesforce が返した項目名
         * @param message Salesforce のエラー本文
         * @param code 保存拒否のステータスコード
         * @return 本文、対象項目、ステータスコード
         */
        private String formatSaveReason(List<String> names, String message, StatusCode code) {
            List<String> labels = new List<String>();
            if (names?.isEmpty() == false) {
                Map<String, Schema.SObjectField> fields = fieldType.getDescribe(SObjectDescribeOptions.DEFERRED).fields.getMap();
                for (String name : names) {
                    Schema.DescribeFieldResult field = fields.get(name)?.getDescribe();
                    if (field?.isAccessible() == true) {
                        labels.add(field.getLabel());
                    }
                }
            }
            String prefix = labels.isEmpty() ? '' : '「' + String.join(labels, '」「') + '」：';
            return prefix + (String.isBlank(message) ? '' : message) + '（' + String.valueOf(code) + '）';
        }
    }

    /**
     * 引き継ぎに失敗した権限の案内
     * @param grant 失敗した割り当て。特定できない場合は null
     * @return 操作を再試行する方法
     */
    public static String grantMessage(PermissionSetAssignment grant) {
        return grantKind(grant) + ' の引き継ぎに失敗しました。必要なライセンスと割り当て権限を確認するか、該当する引き継ぎをオフにしてください。';
    }

    /**
     * 割り当てる権限の種類
     * @param grant 対象の権限割り当て
     * @return 割り当てる権限の種類
     */
    private static String grantKind(PermissionSetAssignment grant) {
        // 不明な行で引き継ぎの種類を断定しない
        if (grant == null) {
            return '権限セットまたは権限セットグループ';
        }
        return grant.PermissionSetGroupId == null ? '権限セット' : '権限セットグループ';
    }

    /**
     * 権限割り当て結果の確認
     * @param results 処理結果の一覧
     * @param grants 対象の権限割り当て一覧
     */
    public static void checkGrantResults(List<Database.SaveResult> results, List<PermissionSetAssignment> grants) {
        // 部分成功した割り当ても含め、1件でも失敗したら全操作を取り消す
        SaveContext issues = new SaveContext('grant');
        for (Integer i = 0; i < results.size(); i++) {
            // 成功行のエラー一覧は空。失敗行は Salesforce が返した全理由を確認
            for (Database.Error failure : results[i].getErrors()) {
                issues.addGrantError(grants[i], failure);
            }
        }
        if (issues.hasMessages()) {
            throw issues.toException();
        }
    }
}
