/** Sandboxマスキングの許可条件と項目別ルールの検証 */
public with sharing class SandboxMaskingService {
    public static final String PERSON_STATE_FIELD = 'PersonMailingState';
    private static final Map<Schema.SObjectType, String> STATE_FIELDS = new Map<Schema.SObjectType, String>{
        Account.SObjectType => 'BillingState', Contact.SObjectType => 'MailingState', Lead.SObjectType => 'State'
    };
    private static final Map<String, Schema.SObjectType> OBJECT_TYPES = new Map<String, Schema.SObjectType>{
        'Account' => Account.SObjectType, 'Contact' => Contact.SObjectType, 'Lead' => Lead.SObjectType
    };
    private static final Map<String, String> ACCOUNT_RULES = new Map<String, String>{
        'Name' => 'TEXT', 'Phone' => 'PHONE', 'Fax' => 'PHONE',
        'BillingStreet' => 'STREET', 'ShippingStreet' => 'STREET'
    };
    private static final Map<String, String> PERSON_RULES = new Map<String, String>{
        'LastName' => 'RECORD_ID', 'FirstName' => 'FIRST_NAME', 'PersonEmail' => 'EMAIL',
        'PersonMailingStreet' => 'STREET', 'PersonOtherStreet' => 'STREET'
    };
    private static final Map<String, String> CONTACT_RULES = new Map<String, String>{
        'LastName' => 'RECORD_ID', 'FirstName' => 'FIRST_NAME', 'Phone' => 'PHONE', 'Email' => 'EMAIL'
    };

    /** 画面受付とバッチ連鎖が使用する対象順序
     * @return 処理順のオブジェクト API 名
     */
    public static List<String> runOrder() {
        return new List<String>{'Account', 'Contact', 'Lead'};
    }

    /** 電話・FAXの局番に使う主住所の都道府県を特定する。
     * @param objectType マスキング対象の型。
     * @return 読み取り専用で照会する標準項目名。
     */
    public static String phoneStateField(Schema.SObjectType objectType) {
        return STATE_FIELDS.get(objectType);
    }

    /** 呼び出し元に表示できる検証結果 */
    public class MaskingException extends Exception {}

    /** 現在の組織と実行者の専用権限を確認 */
    public void requireAccess() {
        checkAccess(OrgEnvironment.isSandbox(), FeatureManagement.checkPermission('RunSandboxMasking'));
    }

    @TestVisible
    private void checkAccess(Boolean sandbox, Boolean permitted) {
        if (sandbox != true) {
            throw new MaskingException('スクラッチ組織または Sandbox でのみ実行できます。');
        }
        if (permitted != true) {
            throw new MaskingException('Sandboxマスキングの実行権限が必要です。');
        }
    }

    /** 更新可能な対象オブジェクトの候補を取得
     * @return 更新可能なオブジェクト一覧
     */
    public List<SandboxMaskingWrapper> getObjects() {
        List<SandboxMaskingWrapper> objects = new List<SandboxMaskingWrapper>();
        for (Schema.SObjectType objectType : OBJECT_TYPES.values()) {
            Schema.DescribeSObjectResult info = objectType.getDescribe(SObjectDescribeOptions.DEFERRED);
            if (isSupported(info)) {
                objects.add(new SandboxMaskingWrapper(info.getLabel(), info.getName(), new List<String>()));
            }
        }
        return objects;
    }

    private Boolean isSupported(Schema.DescribeSObjectResult info) {
        return info.isQueryable() && info.isAccessible() && info.isUpdateable();
    }

    /** 選択されたオブジェクトを再検証
     * @param objectName 対象オブジェクト API 名
     * @return 検証したオブジェクト定義
     */
    public Schema.DescribeSObjectResult getObject(String objectName) {
        Schema.SObjectType objectType = OBJECT_TYPES.get(objectName);
        if (objectType != null) {
            Schema.DescribeSObjectResult info = objectType.getDescribe(SObjectDescribeOptions.DEFERRED);
            if (isSupported(info)) {
                return info;
            }
        }
        throw new MaskingException('選択したオブジェクトを更新できません。');
    }

    /** 組織が個人取引先を使用しているか確認
     * @return 個人取引先の種別項目が存在する場合 true
     */
    public Boolean hasPersonAccounts() {
        return Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).fields.getMap().containsKey('IsPersonAccount');
    }

    /** オブジェクトに適用する全ルールをサーバーで確定
     * @param info 対象オブジェクト定義
     * @return 項目 API 名と固定の置換方法
     */
    public Map<String, String> rulesFor(Schema.DescribeSObjectResult info) {
        Map<String, Schema.SObjectField> fields = info.fields.getMap();
        Map<String, String> rules;
        if (info.getSObjectType() == Account.SObjectType) {
            rules = ACCOUNT_RULES.clone();
            if (hasPersonAccounts()) {
                rules.putAll(PERSON_RULES);
            }
        } else {
            rules = CONTACT_RULES.clone();
            if (info.getSObjectType() == Lead.SObjectType) {
                rules.put('Street', 'STREET');
            } else {
                rules.put('MailingStreet', 'STREET');
                rules.put('OtherStreet', 'STREET');
            }
        }
        addCommunicationFields(rules, fields);
        // 固定対象が更新できない場合は全件成功と誤報しないように開始を拒否
        for (String name : rules.keySet()) {
            Schema.DescribeFieldResult field = fields.get(name).getDescribe();
            if (!field.isAccessible() || !field.isUpdateable()) {
                throw new MaskingException('対象項目の参照・更新権限が必要です。');
            }
        }
        return rules;
    }

    private void addCommunicationFields(Map<String, String> rules, Map<String, Schema.SObjectField> fields) {
        for (Schema.SObjectField token : fields.values()) {
            Schema.DescribeFieldResult field = token.getDescribe();
            if (field.isCalculated() || !field.isUpdateable() || !field.isAccessible()) {
                continue;
            }
            if (field.getType() == Schema.DisplayType.Phone) {
                rules.put(field.getName(), 'PHONE');
            } else if (field.getType() == Schema.DisplayType.Email) {
                rules.put(field.getName(), 'EMAIL');
            }
        }
    }

    /** 固定ルールを確認画面用の項目一覧へ変換
     * @param info 対象オブジェクト定義
     * @return 実際に適用する項目と方法
     */
    public List<SandboxMaskingWrapper> getFields(Schema.DescribeSObjectResult info) {
        Map<String, String> rules = rulesFor(info);
        Map<String, Schema.SObjectField> available = info.fields.getMap();
        List<SandboxMaskingWrapper> fields = new List<SandboxMaskingWrapper>();
        for (String name : rules.keySet()) {
            Schema.DescribeFieldResult field = available.get(name).getDescribe();
            SandboxMaskingWrapper option = new SandboxMaskingWrapper(field.getLabel(), name, new List<String>{rules.get(name)});
            option.dataType = String.valueOf(field.getType()).toUpperCase();
            fields.add(option);
        }
        return fields;
    }

    /** 件数とカーソルに共通の抽出条件を提供
     * @param objectName 検証済みの対象オブジェクト
     * @return 個人取引先に対応する Contact を除く条件
     */
    public String recordFilter(String objectName) {
        return objectName == 'Contact' && hasPersonAccounts() ? ' WHERE IsPersonAccount = false' : '';
    }
}
