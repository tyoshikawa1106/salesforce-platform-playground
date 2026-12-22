/**
 * ユーザー作成アシスタント画面
 */
public with sharing class UserCreateAssistantController {
    private static UserCreateAssistantService service = new UserCreateAssistantService();
    private static UserCreateAssistantSelector selector = new UserCreateAssistantSelector();

    /**
     * 社内ユーザー検索用のプロファイル
     * @return レコードピッカーの検索に使うプロファイル ID
     */
    @AuraEnabled
    public static List<Id> getSourceProfileIds() {
        try {
            checkCurrentUserAccess();
            // 表示時と保存時で同じ社内ユーザー条件を適用
            List<Profile> profiles = selector.selectSourceProfiles();
            // 検索候補の制限に必要なIDだけを画面へ返却
            List<Id> profileIds = service.getSourceProfileIds(profiles);
            // コピー元の選択条件を画面に返却
            return profileIds;
        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw new AuraHandledException(
                'コピー元ユーザーの検索条件を取得できませんでした。もう一度お試しください。'
            );
        }
    }

    /**
     * 実行ユーザーの操作権限の確認
     */
    private static void checkCurrentUserAccess() {
        List<UserPermissionAccess> permissions;
        try {
            // 本人の実効権限に限定して取得
            permissions = selector.getPermissions();
        } catch (QueryException e) {
            // 照会不能の場合は未確認として操作を拒否
            permissions = new List<UserPermissionAccess>();
        }
        service.requireAccess(permissions);
    }

    /**
     * コピー元の現在値とフォーム入力条件
     * @param sourceId コピー元に選択したユーザーの ID
     * @return 標準項目とカスタム項目の定義・値・表示名
     */
    @AuraEnabled
    public static UserCreateAssistantWrapper getForm(Id sourceId) {
        // 選択元の情報を取得できない場合は画面向けの案内にする
        try {
            checkCurrentUserAccess();
            // 利用者権限から表示項目を確定
            UserCreateAssistantFieldCatalog catalog = new UserCreateAssistantFieldCatalog();
            // 表示順と各項目の区分を同時に確定
            Map<String, String> groups = catalog.getFieldGroups();
            // 読み取り可能な参照先の表示名も照会
            List<String> columns = service.getQueryFields(catalog.orderedNames);
            // 選択した本人だけの情報を取得
            List<User> sources = selector.getUsers(sourceId, columns);
            // 型ごとの入力条件と表示値を生成
            UserCreateAssistantWrapper wrapper = service.createForm(groups, catalog.orderedNames, sources);
            // 完成したフォームを返す
            return wrapper;
        } catch (AuraHandledException e) {
            // 入力を修正できる案内は保持
            throw e;
        } catch (Exception e) {
            // SOQL や個人情報を利用者に表示しない
            throw new AuraHandledException('ユーザー情報を取得できません。参照権限を確認して選び直してください。');
        }
    }

    /**
     * コピー元の更新・新規作成・権限付与の一括保存
     * @param request コピー元と操作別のチェック状態、変更項目の JSON
     * @return 保存に成功した新規ユーザー ID
     */
    @AuraEnabled
    public static Id saveUser(UserCreateAssistantWrapper request) {
        // コピー元の変更も含め全操作を一括で取り消せる境界を確保
        Savepoint beforeSave;
        // 入力・作成・権限割り当てのどの段階で修正が必要かを識別
        String stage = 'input';
        // 選択したどの種類の権限が失敗したかをエラー行で判定
        List<PermissionSetAssignment> grants = new List<PermissionSetAssignment>();
        // 保存に失敗した場合は元ユーザーを含む全件を戻す
        try {
            checkCurrentUserAccess();
            // 未指定の操作は保存開始前に拒否
            if (request == null) {
                throw new AuraHandledException('保存するユーザー情報を指定してください。');
            }
            // 割り当てを選択した場合だけ設定オブジェクトを参照
            Boolean assignAccess = request.shouldCopyAccess();
            beforeSave = Database.setSavepoint();
            // 元ユーザーの最新の固定項目を取得
            List<User> sources = selector.getSourceForSave(request.sourceId);
            // 固定値と入力された値を持つ新規ユーザーを生成
            User target = prepareActiveTarget(sources, request.targetValuesJson);
            // 作成には常に再取得値を使い、確認した固定項目が変わっていれば更新前に中止
            if (target.ProfileId != request.originalProfileId || target.UserRoleId != request.originalRoleId) {
                String message =
                    'コピー元のプロファイルまたはロールが変更されています。コピー元を選択し直してください。';
                AuraHandledException conflict = new AuraHandledException(message);
                conflict.setMessage(message);
                throw conflict;
            }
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
                User original = service.prepareUser(
                    sources,
                    request.sourceValuesJson,
                    UserCreateAssistantFieldInput.Side.SOURCE
                );
                // 元のユーザー名や利用枠を空けてからユーザーを作成
                Database.SaveResult updated = Database.update(original, false, AccessLevel.USER_MODE);
                checkUserResult(updated, stage, original);
            } else {
                // 参照専用時は元ユーザーの更新要求を拒否
                new UserCreateAssistantFieldInput().checkSourceUnchanged(request.sourceValuesJson);
            }
            // ライセンスと必須入力を Salesforce 側でも確認
            stage = 'target';
            // 固定値を含むユーザーを実行者権限で作成
            Database.SaveResult created = Database.insert(target, false, AccessLevel.USER_MODE);
            checkUserResult(created, stage, target);
            // 引き継げる割り当てが存在する場合だけ新規ユーザーの自動付与と照合
            if (!assignments.isEmpty()) {
                stage = 'grant';
                // 自動付与等による重複を検出
                List<PermissionSetAssignment> existing = selector.getAssignments(target.Id);
                // 権限セットとグループの期限付き割り当てを用意
                UserCreateAssistantWrapper grantsRequest = request.createGrantRequest(target.Id);
                grants = service.createAssignments(grantsRequest, assignments, existing);
                // いずれかに失敗すると全処理を取り消す
                List<Database.SaveResult> assigned = Database.insert(grants, false, AccessLevel.USER_MODE);
                UserCreateAssistantWrapper.checkGrantResults(assigned, grants);
            }
            // 権限付与まで成功した新規ユーザーだけに標準のリセット通知を要求
            stage = 'email';
            sendResetEmailIfRequested(target.Id, request.sendResetEmail);
            // すべての設定が成功したユーザーだけを通知
            return target.Id;
        } catch (Exception e) {
            // 設定ライセンス不足の場合も元ユーザーを確実に復元
            if (beforeSave != null) {
                Database.rollback(beforeSave);
            }
            // エラー対象を特定できる範囲で利用者向けに変換
            throw getSaveError(e, stage, grants);
        }
    }

    /**
     * 有効な作成先ユーザーの準備
     * @param sources コピー元のユーザー候補
     * @param targetValuesJson 作成先の項目値を格納したJSON
     * @return 有効な作成先ユーザー
     */
    private static User prepareActiveTarget(List<User> sources, String targetValuesJson) {
        User target = service.prepareUser(sources, targetValuesJson, UserCreateAssistantFieldInput.Side.TARGET);
        // 無効での作成を要求する旧画面からは、元ユーザーに変更を加える前に戻す
        if (target.IsActive != true) {
            throw new AuraHandledException('新規ユーザーは有効で作成します。画面を開き直してください。');
        }
        return target;
    }

    /**
     * 指定時のパスワード再設定メール送信
     * @param createdUserId 作成したユーザーのID
     * @param requested メール送信を要求しているか
     */
    private static void sendResetEmailIfRequested(Id createdUserId, Boolean requested) {
        // 作成要求に通知の指定がない場合も通常どおり完了する
        if (requested == true) {
            System.resetPassword(createdUserId, true);
        }
    }

    /**
     * ユーザー保存失敗の判定
     * @param e 保存時に発生した例外
     * @param stage 処理が失敗した段階
     * @param grants 対象の権限割り当て一覧
     * @return ユーザー保存失敗の判定結果
     */
    private static AuraHandledException getSaveError(Exception e, String stage, List<PermissionSetAssignment> grants) {
        // 安全な検証メッセージはそのまま返却
        if (e instanceof AuraHandledException) {
            return (AuraHandledException) e;
        }
        // 操作全体が拒否された場合も、例外に含まれる行情報をすべて確認
        if (e instanceof DmlException) {
            // 保存段階と割り当て行に対応するエラーだけを画面へ返却
            return new UserCreateAssistantWrapper.SaveContext(stage).createSaveException((DmlException) e, grants);
        }
        // 通知の失敗はユーザー本体の入力エラーと区別
        if (stage == 'email') {
            return new AuraHandledException(
                'パスワードリセットメールの送信を要求できませんでした。送信権限・組織のメール設定を確認してください。ユーザー作成は取り消しました。'
            );
        }
        // 割り当ての取得時など、個別結果がない場合は両方の種類を案内
        if (stage == 'grant') {
            // 割り当て先を特定できない場合は共通の引き継ぎエラーを通知
            return new AuraHandledException(UserCreateAssistantWrapper.getGrantMessage(null));
        }
        // 入力の型違いと権限による拒否から復帰できる案内
        return new AuraHandledException('保存できません。項目の入力形式とユーザーの管理権限を確認してください。');
    }

    /**
     * ユーザー保存段階別のエラー通知
     * @param result Salesforce が返した個別の保存結果
     * @param stage コピー元の更新または新規ユーザーの作成
     * @param record 実際に保存を試みたユーザー
     */
    @TestVisible
    private static void checkUserResult(Database.SaveResult result, String stage, User record) {
        // 正常時は追加の照会を行わない
        if (result.isSuccess()) {
            return;
        }
        // 同じユーザーの保存で返された全項目のエラーを取り出す
        UserCreateAssistantWrapper.SaveContext issues = new UserCreateAssistantWrapper.SaveContext(stage);
        for (Database.Error failure : result.getErrors()) {
            issues.addUserError(failure);
        }
        // ライセンス枠で検証が打ち切られた場合に限り、コピー元の更新後の名前を照合
        if (issues.needsUsernameCheck()) {
            try {
                // 保存対象のユーザー名を現在の利用者権限で照合
                Boolean inUse = selector.isUsernameInUse(record.Username);
                // 確認できた重複だけを保存エラーに追加
                if (inUse) {
                    issues.addConfirmedUsernameConflict();
                }
            } catch (QueryException e) {
                // 補足の照会が拒否されても、確定済みの保存理由を失わない
                throw issues.createException();
            }
        }
        // 保存済みのコピー元変更も含めて呼び出し元で取り消す
        throw issues.createException();
    }
}