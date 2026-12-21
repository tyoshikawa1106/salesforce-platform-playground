/**
 * Sandboxマスキング画面
 */
public with sharing class SandboxMaskingSelector implements SandboxMaskingObjectService.MetadataProvider {
    /**
     * 一般のレコード画面を持つ標準オブジェクト候補のメタデータ
     * @return カスタマイズ・照会・更新可能なオブジェクト定義
     */
    public List<EntityDefinition> selectRecordObjectDefinitions() {
        return [
            SELECT QualifiedApiName
            FROM EntityDefinition
            WHERE
                IsCustomizable = TRUE
                AND IsLayoutable = TRUE
                AND IsQueryable = TRUE
                AND IsEverUpdatable = TRUE
                AND IsDeprecatedAndHidden = FALSE
                AND IsCustomSetting = FALSE
            WITH SYSTEM_MODE
        ];
    }

    /**
     * スキーマ上で更新可能な候補項目の取得
     * @param objectNames 対象オブジェクトAPI名
     * @param names 定義を確認する候補項目名
     * @return 更新可能な項目定義
     */
    public List<EntityParticle> selectWritableFields(Set<String> objectNames, Set<String> names) {
        if (objectNames == null || objectNames.isEmpty() || names == null || names.isEmpty()) {
            return new List<EntityParticle>();
        }
        return [
            SELECT EntityDefinition.QualifiedApiName, QualifiedApiName
            FROM EntityParticle
            WHERE
                EntityDefinition.QualifiedApiName IN :objectNames
                AND QualifiedApiName IN :names
                AND IsUpdatable = TRUE
            WITH SYSTEM_MODE
        ];
    }

    /**
     * 参照可能な対象レコードの件数
     * @param objectName 検証済み API 名
     * @param recordFilter 固定ルールの抽出条件
     * @return 対象レコード数
     */
    public Integer countRecords(String objectName, String recordFilter) {
        // 対象名がない場合は動的な照会を組み立てない
        if (String.isBlank(objectName)) {
            // 対象未指定の件数はゼロ
            return 0;
        }
        // 検証済みのオブジェクトと固定条件に該当する件数を取得
        return Database.countQueryWithBinds(
            'SELECT' + ' COUNT() ' + 'FROM ' + objectName + recordFilter,
            new Map<String, Object>(),
            AccessLevel.SYSTEM_MODE
        );
    }

    /**
     * 利用者の共有範囲にかかわらず組織内のジョブを確認
     */
    public without sharing class MaskingJobs {
        /**
         * 初回受付時の重複確認
         * @return 後続バッチを含む待機中・実行中のジョブがあればtrue
         */
        public Boolean hasActiveJob() {
            List<AsyncApexJob> jobs = [
                SELECT Id
                FROM AsyncApexJob
                WHERE
                    ApexClass.Name = 'SandboxMaskingBatch'
                    AND ApexClass.NamespacePrefix = NULL
                    AND JobType = 'BatchApex'
                    AND Status IN ('Holding', 'Queued', 'Preparing', 'Processing')
                WITH SYSTEM_MODE
                LIMIT 1
            ];
            return !jobs.isEmpty();
        }
    }

    /**
     * マスキング実行権限の照会
     * @return 実行ユーザーの実効権限、取得できなければ空の一覧
     */
    public List<UserPermissionAccess> selectPermissions() {
        // 画面とバッチの実行者本人の権限に限定
        return [
            SELECT PermissionsModifyAllData
            FROM UserPermissionAccess
            WITH SYSTEM_MODE
            LIMIT 1
        ];
    }
}