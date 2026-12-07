/**
 * ユーザー作成アシスタント画面
 */
public with sharing class UserCreateAssistantSaveErrors {
    private final String stage;
    private final RecordErrors fieldErrors;
    private final Set<String> codes = new Set<String>();
    private final List<String> messages = new List<String>();
    private final Set<String> seen = new Set<String>();

    /**
     * 保存段階別の案内の初期化
     * @param stage 元ユーザー更新、新規作成、権限割り当ての処理段階
     */
    public UserCreateAssistantSaveErrors(String stage) {
        this.stage = stage;
        fieldErrors = new RecordErrors(stage == 'grant' ? PermissionSetAssignment.SObjectType : User.SObjectType, '保存結果を確認してください。');
    }

    /**
     * 保存結果に含まれるユーザーの拒否理由
     * @param failure Salesforce が返した行別エラー
     */
    public void addUserError(Database.Error failure) {
        codes.add(String.valueOf(failure.getStatusCode()));
        addMessage(userContext() + fieldErrors.formatReason(failure.getFields(), failure.getMessage(), failure.getStatusCode()));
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
        addMessage(grantKind(grant) + '：' + fieldErrors.formatReason(failure.getFields(), failure.getMessage(), failure.getStatusCode()));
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
                addMessage(grantKind(grant) + '：' + fieldErrors.formatReason(e.getDmlFieldNames(i), reason, e.getDmlType(i)));
            } else {
                addMessage(userContext() + fieldErrors.formatReason(e.getDmlFieldNames(i), reason, e.getDmlType(i)));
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
        UserCreateAssistantSaveErrors issues = new UserCreateAssistantSaveErrors('grant');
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

    /**
     * 非同期ジョブの処理名と Salesforce の DML 原文を標準ジョブに記録する例外
     * @param operation 失敗した処理
     * @param e Salesforce の DML 例外
     * @return ロールバックと失敗件数の記録をプラットフォームへ委ねる例外
     */
    public static AsyncException jobFailure(String operation, DmlException e) {
        String reasons = new RecordErrors(null, operation).describe(e);
        return new AsyncException(operation + '：' + reasons, e);
    }

    /**
     * ユーザー作成アシスタント画面
     */
    public class RecordErrors {
        private final Schema.SObjectType objectType;
        private final String fallback;
        /**
         * 操作名と参照可能な項目定義の設定
         * @param objectType 対象のオブジェクト。対象項目を表示しない操作では null
         * @param fallback 理由を特定できない場合の利用者向け案内
         */
        public RecordErrors(Schema.SObjectType objectType, String fallback) {
            this.objectType = objectType;
            this.fallback = fallback;
        }

        /**
         * レコード別の拒否理由一覧
         * @param errors 個別の保存・削除結果のエラー
         * @return 異なる修正案内を改行で区切ったメッセージ
         */
        public String describe(List<Database.Error> errors) {
            List<String> messages = new List<String>();
            for (Database.Error error : errors ?? new List<Database.Error>()) {
                String reason = formatReason(error.getFields(), error.getMessage(), error.getStatusCode());
                if (!messages.contains(reason)) {
                    messages.add(reason);
                }
            }
            return messages.isEmpty() ? fallback : String.join(messages, '\n');
        }

        /**
         * 操作全体の DML 例外の行別集計
         * @param e 個別の結果を返す前に発生した DML 例外
         * @return 画面へ返せる修正案内
         */
        public String describe(DmlException e) {
            List<String> messages = new List<String>();
            for (Integer i = 0; i < e.getNumDml(); i++) {
                String reason = formatReason(e.getDmlFieldNames(i), e.getDmlMessage(i), e.getDmlType(i));
                if (!messages.contains(reason)) {
                    messages.add(reason);
                }
            }
            return messages.isEmpty() ? e.getMessage() : String.join(messages, '\n');
        }

        /**
         * Salesforce の本文と参照可能な対象項目の表示
         * @param names Salesforce が返した項目名
         * @param message Salesforce のエラー本文
         * @param code 保存拒否のステータスコード
         * @return 本文、対象項目、ステータスコード
         */
        public String formatReason(List<String> names, String message, StatusCode code) {
            List<String> labels = new List<String>();
            if (objectType != null && names != null && !names.isEmpty()) {
                Map<String, Schema.SObjectField> fields = objectType.getDescribe(SObjectDescribeOptions.DEFERRED).fields.getMap();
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
}