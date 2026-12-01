/** ユーザー作成時の保存結果を、報告順の修正案内へ変換 */
public with sharing class UserCreateAssistantSaveErrors {
    private final String stage;
    private final Set<String> codes = new Set<String>();
    private final List<String> messages = new List<String>();
    private final Set<String> seen = new Set<String>();

    /** 保存段階に応じた案内を準備
     * @param stage 元ユーザー更新、新規作成、権限割り当ての処理段階
     */
    public UserCreateAssistantSaveErrors(String stage) {
        this.stage = stage;
    }

    /** 入力値を含まない修正案内を追加
     * @param code Salesforce のエラーコード
     * @param fields Salesforce が特定した対象項目
     */
    public void addUserError(String code, List<String> fields) {
        codes.add(code);
        addMessage(new UserSaveFailure(code, fields, stage).getMessage());
    }

    /** 失敗した割り当てと、競合・重複などの理由を対応させる
     * @param grant 失敗行の割り当て
     * @param code Salesforce のエラーコード
     */
    public void addGrantError(PermissionSetAssignment grant, String code) {
        // Salesforce が特定した場合だけ、種類別の解決方法を案内
        String kind = grantKind(grant);
        switch on code {
            when 'UNABLE_TO_LOCK_ROW' { addMessage(kind + ' の更新が競合しました。ほかの更新の完了後に再実行してください。'); }
            when 'DUPLICATE_VALUE' { addMessage(kind + ' の割り当てが重複しています。引き継ぎの選択を確認してください。'); }
            when else { addMessage(grantMessage(grant)); }
        }
    }

    /** 同じ修正方法は最初の出現位置にまとめる
     * @param message 画面に公開可能な案内
     */
    private void addMessage(String message) {
        if (seen.add(message)) {
            messages.add(message);
        }
    }

    /** 操作単位の DML 例外を行ごとに読み取る
     * @param e 保存時に発生した DML 例外
     * @param grants 例外の行番号と照合する割り当て一覧
     * @return 全行の修正方法を含む画面向け例外
     */
    public AuraHandledException fromException(DmlException e, List<PermissionSetAssignment> grants) {
        for (Integer i = 0; i < e.getNumDml(); i++) {
            if (stage == 'grant') {
                Integer row = e.getDmlIndex(i);
                addGrantError(row != null && row >= 0 && row < grants.size() ? grants[row] : null, String.valueOf(e.getDmlType(i)));
            } else {
                addUserError(String.valueOf(e.getDmlType(i)), e.getDmlFieldNames(i));
            }
        }
        return toException();
    }

    /** Salesforce が報告した原因を画面向けにまとめる
     * @return 改行で区切った修正案内
     */
    public AuraHandledException toException() {
        // 行情報を含まない失敗にも操作に対応した確認方法を示す
        if (messages.isEmpty()) {
            addMessage(stage == 'grant' ? grantMessage(null) : new UserSaveFailure(null, null, stage).getMessage());
        }
        // Apex と LWC に同じ案内を返し、画面では各行をリスト項目にする
        String message = String.join(messages, '\n');
        AuraHandledException error = new AuraHandledException(message);
        error.setMessage(message);
        return error;
    }

    /** 重複検証に到達できなかった可能性がある作成拒否かを判断
     * @return 同一組織のユーザー名を追加照合する場合は true
     */
    public Boolean needsUsernameCheck() {
        return stage == 'target' && codes.contains('LICENSE_LIMIT_EXCEEDED') && !codes.contains('DUPLICATE_USERNAME');
    }

    /** 追加済みの案内の有無を確認
     * @return 修正が必要な場合は true
     */
    public Boolean hasMessages() {
        return !messages.isEmpty();
    }

    /** 引き継ぎで失敗した権限の種類を案内
     * @param grant 失敗した割り当て。特定できない場合は null
     * @return 操作を再試行する方法
     */
    public static String grantMessage(PermissionSetAssignment grant) {
        return grantKind(grant) + ' の引き継ぎに失敗しました。必要なライセンスと割り当て権限を確認するか、該当する引き継ぎをオフにしてください。';
    }

    private static String grantKind(PermissionSetAssignment grant) {
        // 不明な行で引き継ぎの種類を断定しない
        if (grant == null) {
            return '権限セットまたは権限セットグループ';
        }
        return grant.PermissionSetGroupId == null ? '権限セット' : '権限セットグループ';
    }

    /** コピー元更新と新規作成の失敗を、入力値を含まない案内にする */
    private class UserSaveFailure {
        private final String action;
        private final String side;
        private final String code;
        private final List<String> names;

        UserSaveFailure(String code, List<String> names, String stage) {
            // 更新と作成で入力を見直すパネルを区別
            side = stage == 'source' ? 'コピー元ユーザー' : '新規ユーザー';
            action = stage == 'source' ? 'コピー元を更新できません。' : '新規ユーザーを作成できません。';
            this.code = code;
            this.names = names;
        }

        String getMessage() {
            // 入力値を公開せず、該当操作と修正方法を示す
            if (code == 'DUPLICATE_USERNAME') {
                return action + 'このユーザー名はすでに使われています。「' + side + '」の「ユーザー名」に別の未使用の値を入力してください。';
            }
            // ライセンスの枠不足は入力値の変更では解消しない
            if (code?.contains('LICENSE') == true) {
                return action + '利用可能なユーザーライセンス数を確認してください。';
            }
            // Describe で現在の利用者が参照できる項目だけを追加
            return action + describeRejectedFields() + getGuidance();
        }

        private String getGuidance() {
            // 制約ごとに再入力または管理者への確認方法を案内
            switch on code {
                when 'DUPLICATE_COMM_NICKNAME' { return 'ニックネームに別の未使用の値を入力してください。'; }
                when 'DUPLICATE_VALUE', 'DUPLICATES_DETECTED' { return '一意である必要がある項目に別の値を入力してください。'; }
                when 'FIELD_CUSTOM_VALIDATION_EXCEPTION' { return '組織の入力規則を確認して入力内容を修正してください。'; }
                when 'STRING_TOO_LONG' { return '入力した文字数を減らしてください。'; }
                when 'REQUIRED_FIELD_MISSING' { return '必須項目を入力してください。'; }
                when 'INVALID_EMAIL_ADDRESS' { return 'メールアドレスの形式を確認してください。'; }
                when 'UNABLE_TO_LOCK_ROW' { return 'ほかの更新が完了してから、もう一度保存してください。'; }
                when else { return '入力内容、ユーザーの管理権限、コピー元の利用条件を確認してください。'; }
            }
        }

        private String describeRejectedFields() {
            // Salesforce が特定した項目名は、画面で確認できる表示名に変換
            List<String> labels = new List<String>();
            for (String name : names ?? new List<String>()) {
                Schema.DescribeFieldResult field = UserCreateAssistantFieldCatalog.getUserField(name);
                if (field?.isAccessible() == true) {
                    labels.add(field.getLabel());
                }
            }
            // 項目を絞れない場合は操作全体への案内を使う
            return labels.isEmpty() ? '' : '対象項目は「' + String.join(labels, '」「') + '」です。';
        }
    }

    /** 画面からの書き込みで返った理由を、入力値や内部 ID を含まない修正案内に変換 */
    public class RecordErrors {
        private final Schema.SObjectType objectType;
        private final String fallback;
        // その画面だけが判断できる理由は、呼び出し元が指定する
        public Map<StatusCode, String> guidance { get; private set; }

        /** 操作固有の案内と参照可能な項目定義を指定
         * @param objectType 対象のオブジェクト。対象項目を表示しない操作では null
         * @param fallback 理由を特定できない場合の利用者向け案内
         */
        public RecordErrors(Schema.SObjectType objectType, String fallback) {
            this.objectType = objectType;
            this.fallback = fallback;
            guidance = new Map<StatusCode, String>{
                StatusCode.UNABLE_TO_LOCK_ROW => 'ほかの更新が完了してから、もう一度実行してください。',
                StatusCode.INSUFFICIENT_ACCESS_OR_READONLY => 'レコードの操作権限を確認してください。',
                StatusCode.INSUFFICIENT_ACCESS_ON_CROSS_REFERENCE_ENTITY => '参照先レコードへのアクセス権を確認してください。',
                StatusCode.REQUIRED_FIELD_MISSING => '必須項目を入力してください。',
                StatusCode.FIELD_CUSTOM_VALIDATION_EXCEPTION => '組織の入力規則を確認して、入力内容を修正してください。',
                StatusCode.DUPLICATE_VALUE => '重複している値を変更してください。',
                StatusCode.DELETE_FAILED => '関連レコードと削除条件を確認してください。',
                StatusCode.INVALID_CROSS_REFERENCE_KEY => '参照先の値とアクセス権を確認してください。',
                StatusCode.INVALID_OR_NULL_FOR_RESTRICTED_PICKLIST => '有効な選択肢を選び直してください。',
                StatusCode.STRING_TOO_LONG => '入力した文字数を減らしてください。'
            };
        }

        /** レコード単位の拒否理由をすべて表示順に返す
         * @param errors 個別の保存・削除結果のエラー
         * @return 異なる修正案内を改行で区切ったメッセージ
         */
        public String describe(List<Database.Error> errors) {
            List<String> messages = new List<String>();
            for (Database.Error error : errors ?? new List<Database.Error>()) {
                addMessage(messages, error.getStatusCode(), error.getFields());
            }
            return messages.isEmpty() ? fallback : String.join(messages, '\n');
        }

        /** 操作全体を拒否された場合も、例外内のすべての行を確認
         * @param e 個別の結果を返す前に発生した DML 例外
         * @return 画面へ返せる修正案内
         */
        public String describe(DmlException e) {
            List<String> messages = new List<String>();
            for (Integer i = 0; i < e.getNumDml(); i++) {
                addMessage(messages, e.getDmlType(i), e.getDmlFieldNames(i));
            }
            return messages.isEmpty() ? fallback : String.join(messages, '\n');
        }

        private void addMessage(List<String> messages, StatusCode code, List<String> names) {
            // Salesforce の例外本文に含まれるレコード値は画面へ持ち出さない
            String reason = guidance.get(code) ?? fallback;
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
            String message = (labels.isEmpty() ? '' : '「' + String.join(labels, '」「') + '」：') + reason + '（' + String.valueOf(code) + '）';
            // 同じ項目に対する同じ修正方法は一度だけ案内
            if (!messages.contains(message)) {
                messages.add(message);
            }
        }
    }
}
