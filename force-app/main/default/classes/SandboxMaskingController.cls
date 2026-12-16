/**
 * Sandboxマスキング画面
 */
public with sharing class SandboxMaskingController {

    private static SandboxMaskingSelector selector = new SandboxMaskingSelector();

    // 手動設定の初期値。キーはオブジェクトAPI名、値は画面に表示する項目API名
    // 例：'Account' => new List<String>{'Description'}, 'Product2' => new List<String>{'Name'}
    @TestVisible
    private static final Map<String, List<String>> INITIAL_MANUAL_FIELDS = new Map<String, List<String>>{};

    /**
     * 手動設定用に追加できるオブジェクトの一覧
     * @return 追加候補のラベルと API 名
     */
    @AuraEnabled
    public static List<SandboxMaskingWrapper> getAdditionalObjects() {
        try {
            // 実行時点の実効権限と組織区分を確認
            SandboxMaskingService service = createMaskingService();
            // 実行ユーザーの有効な権限を取得
            List<UserPermissionAccess> permissions = SandboxMaskingSelector.selectPermissions();
            // 組織区分と権限を確認して対象外の操作を拒否
            service.requireAccess(permissions);
            // 権限確認済みの追加候補を画面へ返却
            return service.listAdditionalObjects();
        } catch (SandboxMaskingService.MaskingException e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    /**
     * 追加するオブジェクトの対象件数
     * @param objectName 選択したオブジェクトの API 名
     * @return 実行者が参照できるレコード数
     */
    @AuraEnabled
    public static Integer getAdditionalCount(String objectName) {
        try {
            // 実行時点の実効権限と組織区分を確認
            SandboxMaskingService service = createMaskingService();
            // 実行ユーザーの有効な権限を取得
            List<UserPermissionAccess> permissions = SandboxMaskingSelector.selectPermissions();
            // 組織区分と権限を確認して対象外の操作を拒否
            service.requireAccess(permissions);
            // 既定の対象を除いた有効なAPI名を確認
            Schema.DescribeSObjectResult info = service.getAdditionalObject(objectName);
            // 追加先は全レコードを集計対象にする
            return selector.countRecords(info.getName(), '');
        } catch (SandboxMaskingService.MaskingException e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    /**
     * 選択したオブジェクトの対応項目
     * @param objectName 対象オブジェクト API 名
     * @return 選択可能な項目と方法
     */
    @AuraEnabled
    public static List<SandboxMaskingWrapper> getFields(String objectName) {
        try {
            // 実行時点の実効権限と組織区分を確認
            SandboxMaskingService service = createMaskingService();
            // 実行ユーザーの有効な権限を取得
            List<UserPermissionAccess> permissions = SandboxMaskingSelector.selectPermissions();
            // 組織区分と権限を確認して対象外の操作を拒否
            service.requireAccess(permissions);
            // 選択されたオブジェクトの対応可否を確認
            Schema.DescribeSObjectResult info = service.getObject(objectName);
            // 各対象項目と置換方法を決定
            return service.getFields(info);
        } catch (SandboxMaskingService.MaskingException e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    /**
     * マスキング確認画面の一括取得
     * @return 対象オブジェクト API 名別の件数と適用項目
     */
    @AuraEnabled
    public static Map<String, SandboxMaskingPreviewWrapper> getPreview() {
        try {
            // 実行時点の実効権限と組織区分を確認
            SandboxMaskingService service = createMaskingService();
            // 実行ユーザーの有効な権限を取得
            List<UserPermissionAccess> permissions = SandboxMaskingSelector.selectPermissions();
            // 組織区分と権限を確認して対象外の操作を拒否
            service.requireAccess(permissions);
            // 設定済みの項目をプレビューへ反映する準備
            SandboxMaskingService.PreviewBuilder builder = new SandboxMaskingService.PreviewBuilder(service);
            // 対象の定義と件数を実行順に保持
            List<SandboxMaskingService.TargetCount> rows = new List<SandboxMaskingService.TargetCount>();
            // 既定対象と追加項目を実行順に整列
            List<String> displayOrder = SandboxMaskingService.getRunOrder(INITIAL_MANUAL_FIELDS.keySet());
            for (String name : displayOrder) {
                Schema.DescribeSObjectResult info = service.getObject(name);
                // 実際の実行条件でプレビュー件数を算出
                String recordFilter = service.getRecordFilter(name);
                // 実行時と同じ条件で対象件数を取得
                Integer recordCount = selector.countRecords(info.getName(), recordFilter);
                // 抽出条件に一致した件数を対象に関連付け
                rows.add(new SandboxMaskingService.TargetCount(info, recordCount));
            }
            // 設定済みの対象と初期選択項目を画面に返却
            return builder.buildPreview(rows, INITIAL_MANUAL_FIELDS, SandboxMaskingService.PreviewMode.CONFIGURED);
        } catch (SandboxMaskingService.MaskingException e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    /**
     * 参照できるレコードと自動マスキング項目がある追加候補の初期表示
     * @param objectNames 初期件数を照会する追加候補
     * @return データのある候補の正規API名別プレビュー
     */
    @AuraEnabled
    public static Map<String, SandboxMaskingPreviewWrapper> getPopulatedPreview(List<String> objectNames) {
        try {
            // 実行時点の実効権限と組織区分を確認
            SandboxMaskingService service = createMaskingService();
            // 実行ユーザーの有効な権限を取得
            List<UserPermissionAccess> permissions = SandboxMaskingSelector.selectPermissions();
            // 組織区分と権限を確認して対象外の操作を拒否
            service.requireAccess(permissions);
            // 追加候補に自動選択の規則を適用する準備
            SandboxMaskingService.PreviewBuilder builder = new SandboxMaskingService.PreviewBuilder(service);
            // 取得可能な候補名に限定して重複を除去
            Set<String> requestedNames = builder.validatePreviewNames(objectNames);
            // 追加候補の定義と件数を格納
            List<SandboxMaskingService.TargetCount> rows = new List<SandboxMaskingService.TargetCount>();
            // 指定された候補ごとにデータの有無を確認
            for (String requested : requestedNames) {
                // 権限確認済みの追加対象だけを照会
                Schema.DescribeSObjectResult info = service.getAdditionalObject(requested);
                // 追加条件なしで対象全体の件数を照会
                Integer recordCount = selector.countRecords(info.getName(), '');
                // 候補の定義に実際の件数を関連付け
                rows.add(new SandboxMaskingService.TargetCount(info, recordCount));
            }
            // 自動選択できる項目がある候補だけを返却
            return builder.buildPreview(rows, INITIAL_MANUAL_FIELDS, SandboxMaskingService.PreviewMode.AUTOMATIC_ONLY);
        } catch (SandboxMaskingService.MaskingException e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    /**
     * 手動指定を含む全対象の検証と一括受付
     * @param fieldsByObject この実行に追加する項目の入力
     * @return 最初のバッチジョブ ID
     */
    @AuraEnabled
    public static Id startRunWithFields(Map<String, String> fieldsByObject) {
        try {
            // 実行時点の実効権限と組織区分を確認
            SandboxMaskingService service = createMaskingService();
            // 実行ユーザーの有効な権限を取得
            List<UserPermissionAccess> permissions = SandboxMaskingSelector.selectPermissions();
            // 組織区分と権限を確認して対象外の操作を拒否
            service.requireAccess(permissions);
            // 一括実行に含める既定の対象を確定
            List<String> order = SandboxMaskingService.getRunOrder();
            // バッチと同じ順序で対象を検証
            for (String name : order) {
                Schema.DescribeSObjectResult info = service.getObject(name);
                // ジョブの登録前に各対象の置換方法を検証
                service.getRulesFor(info);
            }
            Map<String, List<String>> selection = service.resolveManualFields(fieldsByObject);
            // 最初の取引先バッチの処理単位を手動指定に合わせて調整
            Integer size = service.calculateScopeSize('Account', selection.get('Account'));
            // 選択内容と処理単位を指定し先頭ジョブのIDを返却
            return SandboxMaskingBatch.enqueue(selection, size);
        } catch (SandboxMaskingService.MaskingException e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    /**
     * マスキング処理の生成
     * @return 今回の要求で使用するマスキング処理
     */
    private static SandboxMaskingService createMaskingService() {
        // 置換対象の項目定義を参照できるように設定
        SandboxMaskingObjectService objects = createObjectService();
        // 標準規則と手動設定で同じ定義を使用
        return new SandboxMaskingService(objects);
    }

    /**
     * 対象判定で必要になった定義だけを照会する
     */
    private class TargetMetadata implements SandboxMaskingObjectService.MetadataProvider {

        /**
         * 対象オブジェクト定義の取得
         * @return レコードを保持するオブジェクト定義
         */
        public List<EntityDefinition> getRecordObjectDefinitions() {
            // レコードを持つ対象の定義を取得
            return SandboxMaskingController.selector.selectRecordObjectDefinitions();
        }

        /**
         * 更新可能な項目の取得
         * @param objectName オブジェクトAPI名
         * @param names 更新可否の確認が必要な項目API名
         * @return 更新可能な項目定義
         */
        public List<EntityParticle> getWritableFields(String objectName, Set<String> names) {
            // 対象の書き込み可能な項目を取得
            return SandboxMaskingController.selector.selectWritableFields(objectName, names);
        }
    }

    /**
     * 画面とバッチで共通の対象判定処理を生成
     * @return 必要に応じて定義を照会する対象判定処理
     */
    public static SandboxMaskingObjectService createObjectService() {
        // 組織の定義を参照する窓口を設定
        TargetMetadata provider = new TargetMetadata();
        // 組織の定義を使って対象を解決
        return new SandboxMaskingObjectService(provider);
    }
}