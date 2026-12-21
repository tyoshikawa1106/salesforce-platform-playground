/**
 * オブジェクトエクスプローラー画面
 */
public with sharing class ObjectExplorerApiClient {
    private ObjectExplorerFieldService fieldService = new ObjectExplorerFieldService();

    private SalesforceApiClient client = new SalesforceApiClient();
    private Map<String, Dom.XmlNode> customDefinitions = new Map<String, Dom.XmlNode>();

    /**
     * カスタム項目の作成・更新情報
     * @param fieldIds 同じ組織で確認した項目ID、1～200件
     * @return 対応付け前のクエリ応答
     */
    public Map<String, Object> readFieldAudit(Set<Id> fieldIds) {
        if (fieldIds == null || fieldIds.isEmpty() || fieldIds.size() > 200) {
            throw new SalesforceApiClient.IntegrationException('項目情報の取得は1～200件で指定してください。');
        }
        for (Id fieldId : fieldIds) {
            if (!String.valueOf(fieldId).startsWith('00N')) {
                throw new SalesforceApiClient.IntegrationException('カスタム項目のIDが不正です。');
            }
        }
        // 検証済みのカスタム項目IDだけで監査情報の照会を構成
        String query = this.fieldService.createAuditQuery(fieldIds);
        return this.client.request('tooling/query/?q=' + EncodingUtil.urlEncode(query, 'UTF-8'), 'GET', null);
    }

    /**
     * 全ページ取得後の監査レコード
     * @param batches 可視性と件数を確認した項目IDの集合
     * @return 応答の完了を確認済みの監査レコード
     */
    public List<Map<String, Object>> readFieldAuditBatches(List<Set<Id>> batches) {
        List<Map<String, Object>> records = new List<Map<String, Object>>();
        // URLの長さに合わせて分割したID集合を順に照会
        for (Set<Id> batch : batches) {
            // 現在のID集合に対するTooling APIの応答を取得
            Map<String, Object> response = readFieldAudit(batch);
            // 応答が完結している場合だけ監査行を採用
            List<Map<String, Object>> rows = this.fieldService.readAuditRecords(response);
            // 各照会の明細を元のバッチ順に連結
            records.addAll(rows);
        }
        return records;
    }

    /**
     * カスタム項目の最新定義と分類
     * @param fullNames FieldDefinitionで確認した完全名、1～10件
     * @return 完全名をキーとする分類応答
     */
    public Map<String, Map<String, Object>> readCustomFields(Set<String> fullNames) {
        // 失敗した読取の前に保持していた定義を再利用しない
        this.customDefinitions.clear();
        ObjectExplorerApiProtocol.CustomFieldCodec codec = new ObjectExplorerApiProtocol.CustomFieldCodec();
        HttpResponse response = this.client.sendMetadataUpdate(codec.createReadRequest(fullNames));
        this.customDefinitions = codec.readCustomDefinitions(response, fullNames);
        Map<String, Map<String, Object>> records = new Map<String, Map<String, Object>>();
        for (String fullName : this.customDefinitions.keySet()) {
            Map<String, Object> metadata = new Map<String, Object>();
            for (
                String key : new List<String>{
                    'businessOwnerUser',
                    'businessOwnerGroup',
                    'businessStatus',
                    'complianceGroup',
                    'securityClassification'
                }
            ) {
                metadata.put(
                    key,
                    this.customDefinitions.get(fullName)
                        .getChildElement(key, 'http://soap.sforce.com/2006/04/metadata')
                        ?.getText()
                );
            }
            records.put(fullName, new Map<String, Object>{ 'FullName' => fullName, 'Metadata' => metadata });
        }
        return records;
    }

    /**
     * 分類属性と所有者 ID の一括取得
     * @param objectName 検証済みオブジェクト名
     * @param fieldNames 検証済み項目名、最大10件
     * @return 項目API名で一意に照合した応答
     */
    public Map<String, Map<String, Object>> readClassifyData(String objectName, Set<String> fieldNames) {
        if (String.isBlank(objectName) || fieldNames == null || fieldNames.isEmpty() || fieldNames.size() > 10) {
            throw new SalesforceApiClient.IntegrationException('分類の取得は1～10項目で指定してください。');
        }
        List<String> names = new List<String>();
        for (String name : fieldNames) {
            if (String.isBlank(name)) {
                throw new SalesforceApiClient.IntegrationException('項目識別子が不正です。');
            }
            // 結合後の完全名も照会前に検証
            requireFullName(objectName + '.' + name);
            names.add('\'' + name + '\'');
        }
        String query =
            'SELECT' +
            ' DurableId' +
            ', QualifiedApiName' +
            ', ComplianceGroup' +
            ', SecurityClassification' +
            ', BusinessStatus' +
            ', BusinessOwnerId ' +
            'FROM' +
            ' FieldDefinition ' +
            'WHERE' +
            ' EntityDefinition.QualifiedApiName = \'' +
            String.escapeSingleQuotes(objectName) +
            '\' AND QualifiedApiName IN (' +
            String.join(names, ',') +
            ')';
        Map<String, Object> response = this.client.request(
            'query/?q=' + EncodingUtil.urlEncode(query, 'UTF-8'),
            'GET',
            null
        );
        // 件数・属性・項目名の照合を通信処理から分離
        return new ObjectExplorerApiProtocol.RecordReader().readClassifyData(response, fieldNames);
    }

    /**
     * 項目完全名の形式検証
     * @param fullName オブジェクト名と項目名
     */
    private static void requireFullName(String fullName) {
        // 項目名に使用できる識別子だけを許可
        if (String.isBlank(fullName) || !Pattern.matches('[A-Za-z0-9_]+\\.[A-Za-z0-9_]+', fullName)) {
            throw new SalesforceApiClient.IntegrationException('項目識別子が不正です。');
        }
    }

    /**
     * 標準・カスタム項目の分類一括更新
     * @param fields 完全名をキーとする検証済み分類属性、1～10件
     * @param customNames 同じ要求に含むカスタム項目の完全名
     * @return 完全名別の成功または安全な拒否理由
     */
    public Map<String, String> updateFields(Map<String, Map<String, Object>> fields, Set<String> customNames) {
        if (fields == null || customNames == null || !fields.keySet().containsAll(customNames)) {
            throw new SalesforceApiClient.IntegrationException('更新する項目定義が一致しません。');
        }
        Map<String, Dom.XmlNode> definitions = new Map<String, Dom.XmlNode>();
        for (String fullName : customNames) {
            definitions.put(fullName, this.customDefinitions.remove(fullName));
        }
        MetadataApiSoapCodec codec = new MetadataApiSoapCodec();
        String body = new ObjectExplorerApiProtocol.CustomFieldCodec().createUpdateRequest(fields, definitions);
        HttpResponse response = this.client.sendMetadataUpdate(body);
        if (new Set<Integer>{ 401, 403, 429 }.contains(response.getStatusCode())) {
            // 更新が拒否されたことを送信結果不明のエラーと区別
            throw new SalesforceApiClient.RejectedUpdateException(SalesforceApiProtocol.getHttpMessage(response));
        }
        return codec.readUpdateResults(response, fields.keySet());
    }
}