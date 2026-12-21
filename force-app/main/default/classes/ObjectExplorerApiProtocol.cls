/**
 * オブジェクトエクスプローラー画面
 */
public with sharing class ObjectExplorerApiProtocol {
    /**
     * オブジェクトエクスプローラー画面
     */
    public class SaveState {
        public Boolean sent = false;
        public Boolean rejected = false;
    }

    /**
     * 未送信・拒否・結果不明の区分
     * @param state 更新要求の送信・拒否状態
     * @return 項目値を含まない固定の保存段階
     */
    public static String getSaveStage(SaveState state) {
        if (state.rejected) {
            return '[OE-SAVE-REJECTED] APIによる更新拒否';
        }
        return state.sent ? '[OE-SAVE-UNCONFIRMED] 更新送信後の確認' : '[OE-SAVE-PRECHECK] 更新前の確認';
    }

    /**
     * 画面公開用の業務エラー
     * @param error 保存中の例外
     * @return 利用者へ返せる固定形式のメッセージ
     */
    public static String getSafeSaveMessage(Exception error) {
        return error instanceof AuraHandledException ||
            error instanceof SalesforceApiClient.IntegrationException ||
            error instanceof SalesforceApiClient.RejectedUpdateException
            ? error.getMessage()
            : '項目の保存に失敗しました。編集内容と権限を確認してください。';
    }

    /**
     * オブジェクトエクスプローラー画面
     */
    public class RecordReader {
        /**
         * 保存前の分類索引
         * @param definitions 対象名と識別子を確認済みのネイティブ項目定義
         * @return 同じ項目の分類と所有者ID
         */
        public Map<String, Map<String, Object>> createFieldRows(List<FieldDefinition> definitions) {
            // 取得済みの定義を再通信せず照合へ渡す
            Map<String, Map<String, Object>> rows = new Map<String, Map<String, Object>>();
            // 対象を照合済みのレコードだけを同じAPI名へ対応付け
            for (FieldDefinition definition : definitions) {
                // 未設定の分類もnullのまま保持
                rows.put(definition.QualifiedApiName, new Map<String, Object>{
                    'QualifiedApiName' => definition.QualifiedApiName,
                    'DurableId' => definition.DurableId,
                    'ComplianceGroup' => definition.ComplianceGroup,
                    'SecurityClassification' => definition.SecurityClassification,
                    'BusinessStatus' => definition.BusinessStatus,
                    'BusinessOwnerId' => (String) definition.BusinessOwnerId
                });
            }
            // 分類照合と所有者取得で同じ索引を共用
            return rows;
        }

        /**
         * 取得済み分類の項目名別索引
         * @param response 分類API応答
         * @param fieldNames 取得を要求した項目API名
         * @return 件数・属性・項目名を確認した分類
         */
        public Map<String, Map<String, Object>> readClassifyData(Map<String, Object> response, Set<String> fieldNames) {
            // 外部応答と照合条件がない場合は件数比較へ進めない
            if (fieldNames == null || !(response?.get('records') instanceof List<Object>)) {
                throw new SalesforceApiClient.IntegrationException('分類の取得結果に不足があります。');
            }
            List<Object> records = (List<Object>) response.get('records');
            if (records?.size() != fieldNames.size() || response.get('done') != true) {
                throw new SalesforceApiClient.IntegrationException('分類の取得結果に不足があります。');
            }
            return indexClassifyData(records, fieldNames);
        }

        /**
         * 分類属性と項目名の検証
         * @param records 完全件数を取得済みのAPI応答
         * @param fieldNames 期待する項目名
         * @return 項目API名の索引
         */
        private Map<String, Map<String, Object>> indexClassifyData(List<Object> records, Set<String> fieldNames) {
            Map<String, Map<String, Object>> rows = new Map<String, Map<String, Object>>();
            Set<String> required = new Set<String>{
                'DurableId',
                'QualifiedApiName',
                'ComplianceGroup',
                'SecurityClassification',
                'BusinessStatus',
                'BusinessOwnerId'
            };
            for (Object item : records) {
                // 任意の分類nullを維持し、必須識別子だけを検証
                Boolean valid = SalesforceApiProtocol.hasRequiredText(item, new Set<String>{
                    'QualifiedApiName',
                    'DurableId'
                });
                if (!valid) {
                    throw new SalesforceApiClient.IntegrationException('分類の取得対象または属性が一致しません。');
                }
                Map<String, Object> row = (Map<String, Object>) item;
                String name = (String) row.get('QualifiedApiName');
                if (!fieldNames.contains(name) || rows.containsKey(name) || !row.keySet().containsAll(required)) {
                    throw new SalesforceApiClient.IntegrationException('分類の取得対象または属性が一致しません。');
                }
                rows.put(name, row);
            }
            return rows;
        }
    }

    /**
     * オブジェクトエクスプローラー画面
     */
    public class CustomFieldCodec {
        private final String metadataNamespace = 'http://soap.sforce.com/2006/04/metadata';
        private MetadataApiSoapCodec soap = new MetadataApiSoapCodec();

        /**
         * 分類一括更新の SOAP 本文
         * @param fields 検証済み完全名と分類5属性の対応
         * @param definitions 最新のカスタム定義、標準項目は含めない
         * @return 認証差し込み箇所を限定したSOAP本文
         */
        public String createUpdateRequest(
            Map<String, Map<String, Object>> fields,
            Map<String, Dom.XmlNode> definitions
        ) {
            // 未取得の定義を空の更新要求へ置き換えない
            if (fields == null || definitions == null) {
                throw new SalesforceApiClient.IntegrationException('更新する項目定義を確認できません。');
            }
            requireBatch(fields.keySet());
            // 項目更新用のSOAP文書を初期化
            Dom.Document doc = this.soap.createRequestDocument('updateMetadata');
            // 一項目の拒否で他項目の成功を取り消さない
            doc.getRootElement()
                .getChildElement('Header', 'http://schemas.xmlsoap.org/soap/envelope/')
                .addChildElement('AllOrNoneHeader', this.metadataNamespace, 'met')
                .addChildElement('allOrNone', this.metadataNamespace, 'met')
                .addTextNode('false');
            // 更新対象を格納する操作要素を取得
            Dom.XmlNode operation = doc.getRootElement()
                .getChildElement('Body', 'http://schemas.xmlsoap.org/soap/envelope/')
                .getChildElement('updateMetadata', this.metadataNamespace);
            for (String fullName : fields.keySet()) {
                // 同じ項目の完全名と属性を一つの単位でXMLへ追加
                if (fields.get(fullName) == null) {
                    throw new SalesforceApiClient.IntegrationException('更新する項目定義を確認できません。');
                }
                if (definitions.containsKey(fullName)) {
                    Map<String, Object> classification = new Map<String, Object>(fields.get(fullName));
                    classification.put('fullName', fullName);
                    appendCustomDefinition(operation, definitions.get(fullName), classification);
                } else {
                    // 取得済みの定義がない場合は指定された属性から更新要素を構成
                    this.soap.appendMetadataField(operation, fullName, fields.get(fullName));
                }
            }
            // 送信用の更新XMLを返却
            return this.soap.serializeRequest(doc);
        }

        /**
         * カスタム項目取得の SOAP 要求
         * @param fullNames 検証済みの項目完全名、1～10件
         * @return 認証欄だけに差し込みを許可した本文
         */
        public String createReadRequest(Set<String> fullNames) {
            requireBatch(fullNames);
            // 項目定義を読み取るSOAP文書を初期化
            Dom.Document doc = this.soap.createRequestDocument('readMetadata');
            // 取得条件を格納する操作要素を取得
            Dom.XmlNode operation = doc.getRootElement()
                .getChildElement('Body', 'http://schemas.xmlsoap.org/soap/envelope/')
                .getChildElement('readMetadata', this.metadataNamespace);
            // 取得対象のメタデータ型を項目に限定
            operation.addChildElement('type', this.metadataNamespace, 'met').addTextNode('CustomField');
            for (String fullName : fullNames) {
                // オブジェクトと項目の完全名を検証
                this.soap.requireFullName(fullName);
                // 検証した完全名を読み取り対象に追加
                operation.addChildElement('fullNames', this.metadataNamespace, 'met').addTextNode(fullName);
            }
            // 送信用の照会XMLを返却
            return this.soap.serializeRequest(doc);
        }

        /**
         * 完全名と型による最新定義の照合
         * @param response Metadata APIの読取応答
         * @param fullNames 要求した同じ項目完全名
         * @return 完全名で照合し分類以外も保持するXML定義
         */
        public Map<String, Dom.XmlNode> readCustomDefinitions(HttpResponse response, Set<String> fullNames) {
            requireBatch(fullNames);
            Map<String, Dom.XmlNode> definitions = new Map<String, Dom.XmlNode>();
            List<Dom.XmlNode> records = readDefinitionRecords(response);
            for (Dom.XmlNode record : records) {
                // 応答の項目と要求した項目を照合する完全名を取得
                String fullName = record.getChildElement('fullName', this.metadataNamespace)?.getText();
                requireDefinition(record, fullNames);
                if (definitions.containsKey(fullName)) {
                    throw new SalesforceApiClient.IntegrationException('取得したカスタム項目定義が一致しません。');
                }
                definitions.put(fullName, record);
            }
            if (definitions.keySet() != fullNames) {
                throw new SalesforceApiClient.IntegrationException('Metadata APIの項目定義に不足があります。');
            }
            return definitions;
        }

        /**
         * SOAP 応答の項目定義一覧
         * @param response 未検証のSOAP応答
         * @return 定義要素の一覧
         */
        private List<Dom.XmlNode> readDefinitionRecords(HttpResponse response) {
            // 項目照会の応答形式と処理結果を検証
            Dom.XmlNode operation = this.soap.readOperation(
                response,
                'readMetadataResponse',
                'Metadata APIの項目定義を取得できませんでした。最新状態を再取得してください。'
            );
            // 応答の結果要素から項目定義を抽出
            List<Dom.XmlNode> records = operation.getChildElement('result', this.metadataNamespace)?.getChildElements();
            if (records == null) {
                throw new SalesforceApiClient.IntegrationException('Metadata APIの項目定義を確認できませんでした。');
            }
            return records;
        }

        /**
         * 完全名と型による対象項目の特定
         * @param record 読取応答の一要素
         * @param names 要求した完全名
         */
        private void requireDefinition(Dom.XmlNode record, Set<String> names) {
            // 要求対象外の定義や想定外の要素を拒否
            if (
                record.getName() != 'records' ||
                !names.contains(record.getChildElement('fullName', this.metadataNamespace)?.getText()) ||
                record.getChildElement('type', this.metadataNamespace) == null
            ) {
                throw new SalesforceApiClient.IntegrationException('取得したカスタム項目定義が一致しません。');
            }
        }

        /**
         * 項目定義の取得件数の検証
         * @param fullNames 取得対象の完全名
         */
        private void requireBatch(Set<String> fullNames) {
            if (fullNames == null || fullNames.isEmpty() || fullNames.size() > 10) {
                throw new SalesforceApiClient.IntegrationException('項目の一括処理は1～10件で指定してください。');
            }
        }

        /**
         * 既存定義の分類属性の置換
         * @param operation 一括更新の操作要素
         * @param definition 取得済みの完全なXML定義
         * @param classification 検証済みの分類5属性
         */
        public void appendCustomDefinition(
            Dom.XmlNode operation,
            Dom.XmlNode definition,
            Map<String, Object> classification
        ) {
            // XML生成前に操作先と分類定義の存在を確認
            this.soap.requireUpdateTarget(operation, classification);
            String fullName = (String) classification.get('fullName');
            // 書き込み対象を完全名で識別できることを確認
            this.soap.requireFullName(fullName);
            // 取得時と異なる項目への上書きを防止
            if (definition?.getChildElement('fullName', this.metadataNamespace)?.getText() != fullName) {
                throw new SalesforceApiClient.IntegrationException('保存するカスタム項目定義が一致しません。');
            }
            // 現在の定義を引き継ぐ更新要素を作成
            Dom.XmlNode field = operation.addChildElement('metadata', this.metadataNamespace, 'met');
            field.setAttribute('xsi:type', 'met:CustomField');
            // CustomFieldの属性順序を維持して未設定の分類属性も追加
            List<String> keys = new List<String>{
                'businessOwnerGroup',
                'businessOwnerUser',
                'businessStatus',
                'complianceGroup',
                'securityClassification'
            };
            Integer index = 0;
            for (Dom.XmlNode child : definition.getChildElements()) {
                String name = child.getName();
                while (index < keys.size() && name != 'fullName' && keys[index].compareTo(name) <= 0) {
                    String key = keys[index++];
                    // 編集対象の属性だけを指定値に置換
                    field.addChildElement(key, this.metadataNamespace, 'met').addTextNode(
                        (String) classification.get(key) ?? ''
                    );
                }
                if (!keys.contains(name)) {
                    // 編集対象外の定義を元の階層のまま保持
                    this.soap.copyDefinitionElement(child, field);
                }
            }
        }
    }
}