/**
 * Sandboxマスキング画面
 */
public with sharing class SandboxMaskingController {

    private static SandboxMaskingSelector selector = new SandboxMaskingSelector();

    // 手動設定の初期値。キーはオブジェクトAPI名、値は画面に表示する項目API名。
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
            List<UserPermissionAccess> permissions = SandboxMaskingSelector.selectPermissions();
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
            List<UserPermissionAccess> permissions = SandboxMaskingSelector.selectPermissions();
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
            List<UserPermissionAccess> permissions = SandboxMaskingSelector.selectPermissions();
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
            List<UserPermissionAccess> permissions = SandboxMaskingSelector.selectPermissions();
            service.requireAccess(permissions);
            SandboxMaskingService.PreviewBuilder builder = new SandboxMaskingService.PreviewBuilder(service);
            List<SandboxMaskingService.TargetCount> rows = new List<SandboxMaskingService.TargetCount>();
            // 既定対象と追加項目を実行順に整列
            List<String> displayOrder = SandboxMaskingService.getRunOrder(INITIAL_MANUAL_FIELDS.keySet());
            for (String name : displayOrder) {
                Schema.DescribeSObjectResult info = service.getObject(name);
                // 実際の実行条件でプレビュー件数を算出
                String recordFilter = service.getRecordFilter(name);
                // 実行時と同じ条件で対象件数を取得
                Integer recordCount = selector.countRecords(info.getName(), recordFilter);
                rows.add(new SandboxMaskingService.TargetCount(info, recordCount));
            }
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
            List<UserPermissionAccess> permissions = SandboxMaskingSelector.selectPermissions();
            service.requireAccess(permissions);
            SandboxMaskingService.PreviewBuilder builder = new SandboxMaskingService.PreviewBuilder(service);
            Set<String> requestedNames = builder.validatePreviewNames(objectNames);
            List<SandboxMaskingService.TargetCount> rows = new List<SandboxMaskingService.TargetCount>();
            for (String requested : requestedNames) {
                // 権限確認済みの追加対象だけを照会
                Schema.DescribeSObjectResult info = service.getAdditionalObject(requested);
                Integer recordCount = selector.countRecords(info.getName(), '');
                rows.add(new SandboxMaskingService.TargetCount(info, recordCount));
            }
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
            List<UserPermissionAccess> permissions = SandboxMaskingSelector.selectPermissions();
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
        SandboxMaskingObjectService objects = createObjectService();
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
            return SandboxMaskingController.selector.selectRecordObjectDefinitions();
        }

        /**
         * 更新可能な項目の取得
         * @param objectName オブジェクトAPI名
         * @param names 更新可否の確認が必要な項目API名
         * @return 更新可能な項目定義
         */
        public List<EntityParticle> getWritableFields(String objectName, Set<String> names) {
            return SandboxMaskingController.selector.selectWritableFields(objectName, names);
        }
    }

    /**
     * 画面とバッチで共通の対象判定処理を生成
     * @return 必要に応じて定義を照会する対象判定処理
     */
    public static SandboxMaskingObjectService createObjectService() {
        TargetMetadata provider = new TargetMetadata();
        return new SandboxMaskingObjectService(provider);
    }
}