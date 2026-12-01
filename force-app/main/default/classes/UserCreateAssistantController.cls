/** 元ユーザーの無効化、新規作成、選択した権限付与を一括で行う画面の入口 */
public with sharing class UserCreateAssistantController {
    // 役割と項目に応じたコピー条件を共通化
    private static UserCreateAssistantService service = new UserCreateAssistantService();
    // 取得はすべて実行者の参照権限に限定
    private static UserCreateAssistantSelector selector = new UserCreateAssistantSelector();

    /**
     * コピー元の検索候補を社内ユーザーに限定するプロファイルを取得
     * @return レコードピッカーの検索に使うプロファイル ID
     */
    @AuraEnabled
    public static List<Id> getSourceProfileIds() {
        checkCurrentUserAccess();
        Set<Id> profileIds = selector.getSourceProfileIds();
        return new List<Id>(profileIds);
    }

    private static void checkCurrentUserAccess() {
        List<UserPermissionAccess> permissions = selector.getPermissions();
        service.requireAccess(permissions);
    }

    /**
     * コピー元の現在値と画面で利用可能な入力条件を取得
     * @param sourceId 選択したコピー元ユーザー
     * @return 標準項目とカスタム項目の定義・値・表示名
     */
    @AuraEnabled
    public static UserCreateAssistantWrapper getForm(Id sourceId) {
        checkCurrentUserAccess();
        // 選択元の情報を取得できない場合は画面向けの案内にする
        try {
            // 利用者権限から表示項目を確定
            UserCreateAssistantFieldCatalog catalog = new UserCreateAssistantFieldCatalog();
            // 表示順と各項目の区分を同時に確定
            Map<String,String> groups = catalog.getFieldGroups();
            // 読み取り可能な参照先の表示名も照会
            List<String> columns = service.getQueryFields(catalog.orderedNames);
            // 選択した本人だけの情報を取得
            List<User> sources = selector.getUsers(sourceId, columns);
            // 型ごとの入力条件と表示値を生成
            UserCreateAssistantWrapper form = service.createForm(groups, catalog.orderedNames, sources);
            // 完成したフォームを返す
            return form;
        } catch (AuraHandledException e) {
            // 入力を修正できる案内は保持
            throw e;
        } catch (Exception e) {
            // SOQL や個人情報を利用者に表示しない
            throw new AuraHandledException('ユーザー情報を取得できません。参照権限を確認して選び直してください。');
        }
    }

    /**
     * コピー元の編集・無効化、新規ユーザー作成と任意の権限割り当てをまとめて保存
     * @param request コピー元と操作別のチェック状態、変更項目の JSON
     * @return 保存に成功した新規ユーザー ID
     */
    @AuraEnabled
    public static Id saveUser(UserCreateAssistantWrapper request) {
        checkCurrentUserAccess();
        // 未指定の操作は保存開始前に拒否
        if (request == null) {
            throw new AuraHandledException('保存するユーザー情報を指定してください。');
        }
        // コピー元の変更も含め全操作を一括で取り消せる境界を確保
        Savepoint beforeSave = Database.setSavepoint();
        // 入力・作成・権限割り当てのどの段階で修正が必要かを識別
        String stage = 'input';
        // 割り当てを選択した場合だけ設定オブジェクトを参照
        Boolean assignAccess = request.copyPermissionSets == true || request.copyPermissionSetGroups == true;
        // 選択したどの種類の権限が失敗したかをエラー行で判定
        List<PermissionSetAssignment> grants = new List<PermissionSetAssignment>();
        // 保存に失敗した場合は元ユーザーを含む全件を戻す
        try {
            // 元ユーザーの最新の固定項目を取得
            List<User> sources = selector.getSourceForSave(request.sourceId);
            // 固定値と入力された値を持つ新規ユーザーを生成
            User target = prepareActiveTarget(sources, request.targetValuesJson);
            // 無効化前に割り当ての状態を保存
            List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>();
            // 引き継ぎを選択した場合だけ元ユーザーの割り当てを取得
            if (assignAccess) {
                stage = 'grant';
                assignments = selector.getAssignments(request.sourceId);
            }
            // 明示的に選択した場合にのみコピー元を変更
            if (request.deactivateSource == true) {
                // コピー元の入力と権限を再確認してから無効化
                stage = 'source';
                // 元ユーザーの他の値は更新対象に含めない
                User original = service.prepareUser(sources, request.sourceValuesJson, UserCreateAssistantFieldInput.Side.SOURCE);
                // 元のユーザー名や利用枠を空けてからユーザーを作成
                update as user original;
            } else {
                // 参照専用時は元ユーザーの更新要求を拒否
                new UserCreateAssistantFieldInput().checkSourceUnchanged(request.sourceValuesJson);
            }
            // ライセンスと必須入力を Salesforce 側でも確認
            stage = 'target';
            // 固定値を含むユーザーを実行者権限で作成
            insert as user target;
            // 引き継げる割り当てが存在する場合だけ新規ユーザーの自動付与と照合
            if (!assignments.isEmpty()) {
                stage = 'grant';
                // 自動付与等による重複を検出
                List<PermissionSetAssignment> existing = selector.getAssignments(target.Id);
                // 権限セットとグループの期限付き割り当てを用意
                request.targetId = target.Id;
                // 期限と二重割り当てを確認
                grants = service.createAssignments(request, assignments, existing);
                // いずれかに失敗すると全処理を取り消す
                insert as user grants;
            }
            // 権限付与まで成功した新規ユーザーだけに標準のリセット通知を要求
            stage = 'email';
            sendResetEmailIfRequested(target.Id, request.sendResetEmail);
            // すべての設定が成功したユーザーだけを通知
            return target.Id;
        } catch (Exception e) {
            // 設定ライセンス不足の場合も元ユーザーを確実に復元
            Database.rollback(beforeSave);
            // エラー対象を特定できる範囲で利用者向けに変換
            throw getSaveError(e, stage, grants);
        }
    }

    private static User prepareActiveTarget(List<User> sources, String targetValuesJson) {
        User target = service.prepareUser(sources, targetValuesJson, UserCreateAssistantFieldInput.Side.TARGET);
        // 無効での作成を要求する旧画面からは、元ユーザーに変更を加える前に戻す
        if (target.IsActive != true) {
            throw new AuraHandledException('新規ユーザーは有効で作成します。画面を開き直してください。');
        }
        return target;
    }

    private static void sendResetEmailIfRequested(Id createdUserId, Boolean requested) {
        // 作成要求に通知の指定がない場合も通常どおり完了する
        if (requested == true) {
            System.resetPassword(createdUserId, true);
        }
    }

    private static AuraHandledException getSaveError(Exception e, String stage, List<PermissionSetAssignment> grants) {
        // 安全な検証メッセージはそのまま返却
        if (e instanceof AuraHandledException) {
            return (AuraHandledException)e;
        }
        // 通知と権限付与の失敗は、操作に応じた再試行方法を案内
        switch on stage {
            when 'email' {
                return new AuraHandledException('パスワードリセットメールの送信を要求できませんでした。送信権限・組織のメール設定を確認してください。ユーザー作成は取り消しました。');
            }
            when 'grant' {
                String kind = getGrantKind(e, grants);
                return new AuraHandledException(kind + ' の引き継ぎに失敗しました。必要なライセンスと割り当て権限を確認するか、該当する引き継ぎをオフにしてください。');
            }
        }
        // Salesforce の内部メッセージを公開せず原因を分類
        if (e instanceof DmlException) {
            String message = new UserSaveFailure((DmlException)e, stage).getMessage();
            // Apex と画面に同じ案内を伝える
            AuraHandledException error = new AuraHandledException(message);
            error.setMessage(message);
            return error;
        }
        // 入力の型違いと権限による拒否から復帰できる案内
        return new AuraHandledException('保存できません。項目の入力形式とユーザーの管理権限を確認してください。');
    }

    private static String getGrantKind(Exception e, List<PermissionSetAssignment> grants) {
        // 特定の行を識別できない取得・権限エラー
        if (!(e instanceof DmlException) || ((DmlException)e).getNumDml() == 0) {
            return '権限セットまたは権限セットグループ';
        }
        // エラー情報に対応する割り当てを確認
        Integer index = ((DmlException)e).getDmlIndex(0);
        // 不明な行を誤認しない
        if (index < 0 || index >= grants.size() || index == null) {
            return '権限セットまたは権限セットグループ';
        }
        // 個人情報を含めず権限の種類のみを返却
        return grants[index].PermissionSetGroupId == null ? '権限セット' : '権限セットグループ';
    }

    /** コピー元更新と新規作成の失敗を、入力値を含まない案内にする */
    private class UserSaveFailure {
        private final String action;
        private final String side;
        private final String code;
        private final List<String> names;

        UserSaveFailure(DmlException e, String stage) {
            // 更新と作成で入力を見直すパネルを区別
            side = stage == 'source' ? 'コピー元ユーザー' : '新規ユーザー';
            action = stage == 'source' ? 'コピー元を更新できません。' : '新規ユーザーを作成できません。';
            // 行情報がない拒否でも、例外の変換中に別の例外を発生させない
            if (e.getNumDml() > 0) {
                code = String.valueOf(e.getDmlType(0));
                names = e.getDmlFieldNames(0);
            }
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
}
