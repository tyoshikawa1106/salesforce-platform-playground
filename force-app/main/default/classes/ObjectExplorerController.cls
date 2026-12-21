/**
 * オブジェクトエクスプローラー画面
 */
public with sharing class ObjectExplorerController {
    private static ObjectExplorerFieldService fieldService = new ObjectExplorerFieldService();
    private static ObjectExplorerAuthenticationService authenticationService =
        new ObjectExplorerAuthenticationService();
    private static ObjectExplorerService structureService = new ObjectExplorerService();
    private static ObjectExplorerClassifyService classifyService = new ObjectExplorerClassifyService();
    private static ObjectExplorerSelector selector = new ObjectExplorerSelector();
    private static ObjectExplorerOwnerService ownerService = new ObjectExplorerOwnerService();

    private static SalesforceApiClient apiClient = new SalesforceApiClient();
    private static ObjectExplorerOwnerService.CsvOwners csvOwners = new ObjectExplorerOwnerService.CsvOwners();
    private static ObjectExplorerAccessPolicy access = new ObjectExplorerAccessPolicy();
    private static ObjectExplorerAccessPolicy.RequestValidator requests =
        new ObjectExplorerAccessPolicy.RequestValidator();
    private static ObjectExplorerClassifyService.Preparation preparation =
        new ObjectExplorerClassifyService.Preparation();
    private static ObjectExplorerClassifyService.SaveResults saveResults =
        new ObjectExplorerClassifyService.SaveResults();

    /**
     * 実行ユーザーの API 認証状態
     * @return 公開状態と固定案内
     */
    @AuraEnabled
    public static Map<String, Object> getApiAuthentication() {
        // 設定の参照権限がない場合は処理開始前に拒否
        requireScreenAccess();
        try {
            // 本人のPer Userトークンと接続先組織を標準の通信境界で確認
            ConnectApi.CredentialAuthenticationStatus status = apiClient.getAuthenticationStatus();
            // 認証情報を含まない画面用状態へ変換
            Map<String, Object> state = authenticationService.createAuthenticationState(status);
            return state;
        } catch (Exception e) {
            // 明示的な認証拒否だけを再認証へ振り分け、内部例外は公開しない
            Map<String, Object> failure = authenticationService.createAuthenticationFailure(e);
            return failure;
        }
    }

    /**
     * 標準 API 認証 URL
     * @return 現在組織の認証開始URL
     */
    @AuraEnabled
    public static String getApiAuthenticationUrl() {
        // 設定の参照権限がない場合は処理開始前に拒否
        requireScreenAccess();
        // 標準URLの取得順序を公開入口に残す
        String value = apiClient.getAuthenticationUrl();
        // 認証固有の接続先検証を同じServiceに集約
        String authenticationUrl = authenticationService.requireAuthenticationUrl(value);
        return authenticationUrl;
    }

    /**
     * 本人の API 認証の解除
     */
    @AuraEnabled
    public static void revokeApiAuthentication() {
        // 設定の参照権限がない場合は処理開始前に拒否
        requireScreenAccess();
        // 固定したPer User の認証情報だけを通信境界で削除する
        apiClient.revokeAuthentication();
    }

    /**
     * 分類設定と選択候補
     * @param objectName Describeで検証する対象
     * @return 項目API名をキーとする分類情報
     */
    @AuraEnabled
    public static Map<String, Object> getClassifyData(String objectName) {
        // 設定の参照権限がない場合は処理開始前に拒否
        requireScreenAccess();
        // 保存と共通のオブジェクト参照条件を適用
        Schema.SObjectType objectType = access.requireObject(objectName);
        // 正式名で同じオブジェクトの分類を取得
        String canonicalName = objectType.getDescribe(SObjectDescribeOptions.DEFERRED).getName();
        // 一覧はネイティブ項目定義から取得
        List<FieldDefinition> records = selector.selectFields(canonicalName);
        // 所有者は項目単位で取得しない
        Set<Id> ownerIds = fieldService.collectOwnerIds(records);
        // 表示名に必要なユーザーをまとめて取得
        List<User> users = selector.selectOwnerUsers(ownerIds);
        // 公開グループも同じ所有者集合を使用
        List<Group> groups = selector.selectOwnerGroups(ownerIds);
        // 表示ラベルは同じレコードのIDへ対応付け
        Map<Id, String> ownerLabels = ownerService.createOwnerLabels(users, groups);
        // 分類の表示と編集可否を同じ対象から生成
        Map<String, Object> rows = fieldService.createRows(records, objectType, ownerLabels);
        // 選択肢の値とラベルは組織定義を使用
        Map<String, Object> options = access.getOptions();
        // 画面に必要な一覧と候補だけを公開
        return new Map<String, Object>{ 'rows' => rows, 'options' => options };
    }

    /**
     * 分類の一括更新と再取得
     * 保存要求ごとに実行ユーザーを照合し、項目単位での再照合を避ける
     * @param objectName 対象オブジェクト
     * @param changesJson 基準値と編集値を含む変更行
     * @return 成功・失敗・再取得状態
     */
    @AuraEnabled
    public static List<Object> saveClassifyData(String objectName, String changesJson) {
        try {
            // 入力を解釈する前に実効権限を確認
            requireEditAccess();
            // 要求の形式と件数を更新前に確定
            List<Object> changes = requests.parseChanges(changesJson);
            // 表記揺れをDescribeの正式名へ統一
            Schema.SObjectType objectType = access.requireObject(objectName);
            // 全更新対象で同じオブジェクトのDescribeを共用
            Schema.DescribeSObjectResult info = objectType.getDescribe(SObjectDescribeOptions.DEFERRED);
            // API要求には確認済みの正式名だけを使用
            String canonicalName = info.getName();
            // 業務入力の確認は通信開始より前に完了
            List<ObjectExplorerClassifyService.FieldContext> contexts = requests.createFieldContexts(info, changes);
            // 一括問い合わせの対象を同じ項目から生成
            Set<String> names = classifyService.getFieldNames(contexts);
            // 定義はSelectorから未加工で取得
            List<FieldDefinition> definitions = selector.selectFieldsByNames(canonicalName, names);
            // 画面の認証状態に依存せず、一括更新の直前に本人確認を完了
            apiClient.verifyIdentity();
            ClassificationSave operation = new ClassificationSave();
            List<Object> results = operation.saveDefinedFields(changes, contexts, definitions);
            // 確認済みの結果だけを画面へ返却
            return results;
        } catch (Exception e) {
            // 安全な業務理由だけを公開例外へ変換
            throw SalesforceApiProtocol.createPublicException(
                e,
                '保存要求の検証',
                ObjectExplorerAccessPolicy.getErrorPublication(e)
            );
        }
    }

    /**
     * ユーザー・公開グループの所有者候補
     * @param term 所有者の氏名・メールアドレスまたは公開グループ名の前方一致検索語
     * @return 所有者候補の一覧
     */
    @AuraEnabled
    public static List<Object> searchClassifyOwners(String term) {
        // 所有者の検索も分類変更を許可された利用者に限定
        // UIの有効状態に依存せず実効権限を確認
        requireEditAccess();
        // 検索語の前後空白を除き、空欄はSelectorで照会しない
        String searchTerm = ownerService.normalizeSearchTerm(term);
        // 所有者候補は現在の利用者が参照可能な範囲から取得
        List<User> users = selector.selectUsers(searchTerm);
        // 公開グループも同じ検索条件で取得
        List<Group> groups = selector.selectGroups(searchTerm);
        // ユーザーと公開グループの ID・表示名を所有者候補に変換
        List<Object> rows = ownerService.createOwnerChoices(users, groups);
        // 検索結果だけを画面へ返却
        return rows;
    }

    /**
     * CSV 所有者 ID の照合
     * @param idsJson 18桁の所有者ID配列
     * @return 同じIDの候補だけを含む索引
     */
    @AuraEnabled
    public static Map<String, Object> resolveClassifyOwners(String idsJson) {
        // CSV経由でもカスタマイズ権限を必須にする
        requireEditAccess();
        // 表示名や識別名をIDとして検索しない
        Set<Id> ids = csvOwners.parseIds(idsJson);
        // 同じID集合から可視ユーザーを取得
        List<User> users = selector.selectOwnerUsers(ids);
        // 公開グループ以外は候補に含めない
        List<Group> groups = selector.selectOwnerGroups(ids);
        // 返却するID・表示名・有効状態は同じ実レコードから生成
        Map<String, Object> owners = csvOwners.createChoices(users, groups);
        // この入口では分類の更新もMetadata API呼出しも行わない
        return owners;
    }

    /**
     * 分類変更権限の確認
     */
    private static void requireEditAccess() {
        // 現在ユーザーの標準権限を取得してから判定
        List<UserPermissionAccess> permissions = selector.selectCurrentPermissions();
        // 不明な権限を許可として扱わない
        access.requireViewSetup(permissions);
        access.requireClassificationEditAccess(permissions);
    }

    /**
     * ラベル・API 名によるオブジェクト検索
     * @param term 部分一致の検索語
     * @return 候補の一覧
     */
    @AuraEnabled
    public static List<Map<String, Object>> searchObjects(String term) {
        // 設定の参照権限がない場合は処理開始前に拒否
        requireScreenAccess();
        // 検索条件と参照可否を同じServiceで確認
        List<Map<String, Object>> rows = structureService.searchObjects(term);
        // 候補だけを画面へ返却
        return rows;
    }

    /**
     * カスタム項目の作成・更新情報
     * @param objectName 選択中オブジェクトAPI名
     * @return 可視な項目API名ごとの日時とユーザー名
     */
    @AuraEnabled
    public static Map<String, Object> getFieldAudit(String objectName) {
        // 設定の参照権限がない場合は処理開始前に拒否
        requireScreenAccess();
        Map<Id, String> targets;
        try {
            // 日時取得もオブジェクトの参照権限を照会前に確認
            Schema.SObjectType objectType = access.requireObject(objectName);
            // 日時取得でも同じ要求のDescribeを後段へ渡す
            Schema.DescribeSObjectResult info = objectType.getDescribe(SObjectDescribeOptions.DEFERRED);
            // Describeで確認済みの正式名だけを照会に使用
            String canonicalName = info.getName();
            // 項目識別子だけをまとめて取得
            List<FieldDefinition> definitions = selector.selectFieldAuditTargets(canonicalName);
            // 可視なカスタム項目だけをIDへ対応付け
            targets = fieldService.createAuditTargets(info, definitions);
        } catch (Exception e) {
            // 対象確認の失敗は通信開始前の段階として公開する
            throw SalesforceApiProtocol.createPublicException(
                e,
                '対象オブジェクト・項目の確認',
                ObjectExplorerAccessPolicy.getErrorPublication(e)
            );
        }
        return readFieldAudit(targets);
    }

    /**
     * 参照可能な項目 ID の監査情報
     * @param targets 参照可能なカスタム項目のIDと正式名
     * @return 項目ごとの日時とユーザー名
     */
    @TestVisible
    private static Map<String, Object> readFieldAudit(Map<Id, String> targets) {
        String stage = '対象オブジェクト・項目の確認';
        try {
            // URL長と取得件数の上限に合わせて照会を分割
            List<Set<Id>> batches = fieldService.createAuditBatches(targets.keySet());
            // カスタム項目がある場合だけ組織とユーザーを確認
            stage = 'API接続・本人確認';
            if (!batches.isEmpty()) {
                apiClient.verifyIdentity();
            }
            // 全バッチの取得結果を対応付け前に保持
            stage = '項目の作成・更新情報のAPI取得';
            ObjectExplorerApiClient client = new ObjectExplorerApiClient();
            List<Map<String, Object>> records = client.readFieldAuditBatches(batches);
            // Userの参照可否を確認して人物IDをまとめる
            stage = '作成者・更新者の参照と項目の照合';
            Set<Id> userIds = fieldService.collectAuditUserIds(records);
            // 人物名とリンクには実行ユーザーの可視Userだけを使用
            List<User> users = selector.selectAuditUsers(userIds);
            // 同じ項目の日時と可視な人物だけを表示モデルへ変換
            Map<String, Object> result = fieldService.createAuditView(targets, records, users);
            // 検証済みの可視項目だけを返却
            return result;
        } catch (Exception e) {
            // 取得段階と安全な理由だけをLWCへ返す
            throw SalesforceApiProtocol.createPublicException(
                e,
                stage,
                ObjectExplorerAccessPolicy.getErrorPublication(e)
            );
        }
    }

    /**
     * 起点の項目と直接参照の取得
     * @param objectName Describeで検証する起点API名
     * @param mode referenceは関連探索を含め、classify・fieldsは項目のみ取得。nullはreference
     * @return オブジェクト概要・項目・関連のMap
     */
    @AuraEnabled
    public static Map<String, Object> getObjectInfo(String objectName, String mode) {
        // 設定の参照権限がない場合は処理開始前に拒否
        requireScreenAccess();
        // オブジェクトと項目の参照可否をDescribeで検証
        Map<String, Object> data = structureService.getObjectInfo(objectName, mode);
        // 項目ごとの通信を避けて型表記を一括取得
        List<EntityParticle> types = selector.selectFieldTypes((String) data.get('apiName'));
        // API用の型と表示用の表記を分離
        Map<String, Object> result = fieldService.createFieldTypeView(data, types);
        // 表示モデルだけを画面へ返却
        return result;
    }

    /**
     * 認証・参照操作の前に設定参照権限を確認
     */
    private static void requireScreenAccess() {
        // 設定参照の判定に使う実行ユーザーの権限を取得
        List<UserPermissionAccess> permissions = selector.selectCurrentPermissions();
        // 権限を確認できない場合も画面へのアクセスを拒否
        access.requireViewSetup(permissions);
    }

    /** 保存要求内で読み取ったカスタム項目定義を同じ要求の更新・照合まで保持 */
    @TestVisible
    private class ClassificationSave {
        private ObjectExplorerApiClient client = new ObjectExplorerApiClient();

        /**
         * 編集可能な項目の分類更新と照合
         * @param changes 画面の変更要求
         * @param inputContexts Describeで確認した対象と編集内容
         * @param definitions 最新の項目定義
         * @return 入力と同じ順番の保存結果
         */
        public List<Object> saveDefinedFields(
            List<Object> changes,
            List<ObjectExplorerClassifyService.FieldContext> inputContexts,
            List<FieldDefinition> definitions
        ) {
            // 取得した項目 ID と API 名を照合
            List<ObjectExplorerClassifyService.FieldContext> contexts =
                ObjectExplorerController.requests.bindDefinitions(inputContexts, definitions);
            // 項目別失敗にもAPI要求の段階を残す
            String stage = '保存前の分類取得';
            try {
                // 保存開始時の接続確認後、各バッチでは取得済みの分類を照合
                // 同じ項目定義を分類照合へ渡し重複したAPI照会を省略
                Map<String, Map<String, Object>> rows = new ObjectExplorerApiProtocol.RecordReader().createFieldRows(
                    definitions
                );
                // 所有者は現在値と選択値をまとめて取得
                stage = '所有者の参照';
                // 同じ要求の所有者を実行ユーザーの権限で取得
                Map<Id, SObject> owners = readOwners(rows, changes);
                // 項目ごとの事前確認失敗を分離
                stage = '更新前の確認';
                // 現在値と編集基準を照合
                contexts = prepareFields(contexts, rows, owners);
                // 変更するカスタム項目の定義をまとめて照合
                contexts = prepareCustomFields(contexts);
                // 検証済みの変更だけを各通信方式で送信
                stage = '分類の更新';
                // 項目ごとの成功と拒否を保持
                contexts = updateFields(contexts);
                // 確定済みの拒否を維持して保存値を確認
                stage = '保存結果の再取得・照合';
                // 更新の受付だけで成功とせず保存値まで確認
                contexts = verifyFields(contexts[0].objectName, contexts);
            } catch (Exception e) {
                // 通信全体の失敗でも確定した項目別結果を維持
                Exception failure = e;
                // 共通クライアントの固定メッセージだけに段階を付加
                if (e instanceof SalesforceApiClient.IntegrationException) {
                    // 接続エラーの案内に失敗した段階を付加
                    failure = new SalesforceApiClient.IntegrationException(stage + '：' + e.getMessage());
                }
                // 想定外の例外本文はSaveResults側で固定文へ置換
                contexts = ObjectExplorerController.saveResults.failPendingFields(contexts, failure);
            }
            // 結果の順序と確定状態をServiceで確認
            List<Object> results = ObjectExplorerController.saveResults.createSaveResults(contexts);
            // 名前付きの結果から公開契約へ返却
            return results;
        }

        /**
         * 現在と変更後の所有者の一括取得
         * @param rows APIの最新分類
         * @param changes 保存要求、再取得時は空リスト
         * @return 同じ所有者IDの実レコードの索引
         */
        private Map<Id, SObject> readOwners(Map<String, Map<String, Object>> rows, List<Object> changes) {
            // 表示名から逆引きせず要求内のIDだけを使用
            Set<Id> ids = ObjectExplorerController.ownerService.collectRequestedOwnerIds(rows, changes);
            // 取得結果の型を維持してServiceへ渡す
            List<User> users = selector.selectOwnerUsers(ids);
            // 公開グループも同じID集合で取得
            List<Group> groups = selector.selectOwnerGroups(ids);
            // 呼び出し間で所有者の古いキャッシュを共有しない
            Map<Id, SObject> owners = ObjectExplorerController.ownerService.createOwnerIndex(users, groups);
            // 次段には同じIDの索引だけを渡す
            return owners;
        }

        /**
         * 変更対象のカスタム項目定義の照合
         * @param source 入力と競合を確認済みの状態
         * @return 個別の読取・照合結果を反映した状態
         */
        private List<ObjectExplorerClassifyService.FieldContext> prepareCustomFields(
            List<ObjectExplorerClassifyService.FieldContext> source
        ) {
            // 項目ごとの結果を置換しても入力順と呼び出し元の一覧を維持
            List<ObjectExplorerClassifyService.FieldContext> contexts = source.clone();
            Map<String, Integer> indexes = ObjectExplorerController.saveResults.getCustomReadIndexes(contexts);
            if (indexes.isEmpty()) {
                return contexts;
            }
            Map<String, Map<String, Object>> records;
            try {
                records = this.client.readCustomFields(indexes.keySet());
            } catch (Exception e) {
                for (Integer index : indexes.values()) {
                    contexts[index] = ObjectExplorerController.saveResults.failField(contexts[index], e);
                }
                return contexts;
            }
            for (Integer index : indexes.values()) {
                ObjectExplorerClassifyService.FieldContext context = contexts[index];
                try {
                    contexts[index] = ObjectExplorerController.preparation.prepareCustomField(
                        context,
                        records.get(context.objectName + '.' + context.fieldName)
                    );
                } catch (Exception e) {
                    contexts[index] = ObjectExplorerController.saveResults.failField(context, e);
                }
            }
            return contexts;
        }

        /**
         * 標準・カスタム項目の一括更新
         * @param contexts 事前確認結果
         * @return 送信状態と個別拒否を反映した結果
         */
        private List<ObjectExplorerClassifyService.FieldContext> updateFields(
            List<ObjectExplorerClassifyService.FieldContext> contexts
        ) {
            // 送信対象と結果の照合順を確定
            ObjectExplorerClassifyService.UpdateRequest request =
                ObjectExplorerController.saveResults.selectUpdates(contexts);
            // 送信できる変更がない場合は通信を省略
            if (request.fields.isEmpty()) {
                return contexts;
            }
            Set<String> customNames = ObjectExplorerController.saveResults.getCustomReadIndexes(contexts).keySet();
            try {
                Map<String, String> results = this.client.updateFields(request.fields, customNames);
                // 項目別のAPI応答を送信時の状態に反映
                return ObjectExplorerController.saveResults.applyUpdateResults(request.contexts, results);
            } catch (Exception e) {
                // 通信失敗を今回の更新対象に限定して反映
                return ObjectExplorerController.saveResults.failUpdates(request, e);
            }
        }

        /**
         * 保存後の分類値の照合
         * @param objectName 確認済み対象オブジェクト
         * @param source 保存対象
         * @return 保存後の確認結果
         */
        private List<ObjectExplorerClassifyService.FieldContext> verifyFields(
            String objectName,
            List<ObjectExplorerClassifyService.FieldContext> source
        ) {
            // 項目ごとの結果を置換しても入力順と呼び出し元の一覧を維持
            List<ObjectExplorerClassifyService.FieldContext> contexts = source.clone();
            // 個別拒否済みの対象を成功へ戻さない
            Set<String> names = ObjectExplorerController.saveResults.getVerificationNames(contexts);
            // 全項目が失敗確定なら追加通信しない
            if (names.isEmpty()) {
                return contexts;
            }
            // 同一トランザクションのFieldDefinitionは古い値を返すため別APIで最新値を確認
            Map<String, Map<String, Object>> rows = this.client.readClassifyData(objectName, names);
            // 保存後の所有者も新しいID集合で取得
            Map<Id, SObject> owners = readOwners(rows, new List<Object>());
            // 元の入力順で同じ対象だけを確認
            for (Integer index = 0; index < contexts.size(); index++) {
                // 確認済み項目の結果は上書きしない
                ObjectExplorerClassifyService.FieldContext context = contexts[index];
                // 再取得が不要な対象を除外
                if (context.completed) {
                    continue;
                }
                try {
                    // 値と所有者IDの両方が一致する場合だけ成功
                    contexts[index] = ObjectExplorerController.preparation.verifyField(
                        context,
                        rows.get(context.fieldName),
                        owners
                    );
                } catch (Exception e) {
                    // 更新後の不一致を同じ項目の確認不能として保持
                    contexts[index] = ObjectExplorerController.saveResults.failField(context, e);
                }
            }
            // 項目ごとの保存結果を返す
            return contexts;
        }

        /**
         * 事前確認に失敗した項目を分離して入力順を維持
         * @param contexts 検証済みの対象一覧
         * @param rows 最新の分類と所有者ID
         * @param owners 参照できる所有者
         * @return 保存準備または拒否理由が確定した一覧
         */
        private List<ObjectExplorerClassifyService.FieldContext> prepareFields(
            List<ObjectExplorerClassifyService.FieldContext> contexts,
            Map<String, Map<String, Object>> rows,
            Map<Id, SObject> owners
        ) {
            // 入力を上書きせず項目別の状態を保持
            List<ObjectExplorerClassifyService.FieldContext> prepared =
                new List<ObjectExplorerClassifyService.FieldContext>();
            for (ObjectExplorerClassifyService.FieldContext context : contexts) {
                ObjectExplorerClassifyService.FieldContext item;
                try {
                    // 最新の分類と編集基準を照合
                    item = ObjectExplorerController.preparation.prepareField(
                        context,
                        rows.get(context.fieldName),
                        owners
                    );
                } catch (Exception e) {
                    // 競合した項目だけを除外して他の更新を継続
                    item = ObjectExplorerController.saveResults.failField(context, e);
                }
                prepared.add(item);
            }
            return prepared;
        }
    }
}