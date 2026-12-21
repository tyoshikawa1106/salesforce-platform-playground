/**
 * Sandboxマスキング画面
 */
public with sharing class SandboxMaskingStandardRules {
    private SandboxMaskingObjectService objects;

    private static final Map<String, String> ACCOUNT_RULES = new Map<String, String>{
        'Name' => 'TEXT',
        'Phone' => 'PHONE',
        'Fax' => 'PHONE',
        'BillingStreet' => 'STREET',
        'ShippingStreet' => 'STREET'
    };
    private static final Map<String, String> PERSON_RULES = new Map<String, String>{
        'LastName' => 'RECORD_ID',
        'FirstName' => 'FIRST_NAME',
        'PersonEmail' => 'EMAIL',
        'PersonMailingStreet' => 'STREET',
        'PersonOtherStreet' => 'STREET'
    };
    private static final Map<String, String> CONTACT_RULES = new Map<String, String>{
        'LastName' => 'RECORD_ID',
        'FirstName' => 'FIRST_NAME',
        'Phone' => 'PHONE',
        'Email' => 'EMAIL'
    };

    /**
     * マスキング対象の判定処理を設定
     * @param objects オブジェクトと項目の判定処理
     */
    public SandboxMaskingStandardRules(SandboxMaskingObjectService objects) {
        // 標準規則が参照する組織の項目定義を保持
        this.objects = objects;
    }

    /**
     * 個人取引先の利用判定
     * @return 個人取引先の種別項目が存在する場合 true
     */
    public static Boolean usesPersonAccounts() {
        return Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED)
            .fields.getMap()
            .containsKey('IsPersonAccount');
    }

    /**
     * オブジェクト別のマスキングルール
     * @param info 対象オブジェクト定義
     * @return 項目 API 名と固定の置換方法
     */
    public Map<String, String> getFixedRules(Schema.DescribeSObjectResult info) {
        // プレビューとバッチでは更新できる項目だけに置換方法を適用
        Map<String, String> rules = getCandidateRules(info);
        Set<String> writable = this.objects.getWritableFieldNames(info, rules.keySet());
        for (String name : rules.keySet().clone()) {
            if (!writable.contains(name)) {
                rules.remove(name);
            }
        }
        return rules;
    }

    /**
     * 受付時に複数対象の更新可否をまとめて確認するための固定・自動項目
     * @param info 対象オブジェクト定義
     * @return 更新可否を照合する前の項目 API 名と置換方法
     */
    public Map<String, String> getCandidateRules(Schema.DescribeSObjectResult info) {
        Map<String, Schema.SObjectField> fields = info.fields.getMap();
        Boolean activity = info.getSObjectType() == Task.SObjectType || info.getSObjectType() == Event.SObjectType;
        Map<String, String> rules = new Map<String, String>();
        if (activity) {
            rules = new Map<String, String>{ 'Description' => 'DESCRIPTION' };
        } else {
            // 活動以外で既定の置換規則が必要な対象を取得
            List<String> defaults = SandboxMaskingService.getRunOrder();
            // 追加オブジェクトには顧客専用の置換規則を適用しない
            if (defaults.contains(info.getName())) {
                // 個人取引先の利用状況に合わせて顧客情報の置換方法を選択
                rules = getCustomerRules(
                    info.getSObjectType(),
                    info.getSObjectType() == Account.SObjectType && usesPersonAccounts()
                );
            }
        }
        // 活動・追加オブジェクトでも導入先の項目定義から連絡先を抽出する
        rules.putAll(getCommunicationFields(fields));
        return rules;
    }

    /**
     * 顧客オブジェクトの固定項目と置換方法
     * @param objectType 取引先・取引先責任者・リードの型
     * @param personAccounts 個人取引先の項目を含めるか
     * @return 固定対象の項目 API 名と置換方法
     */
    @TestVisible
    private Map<String, String> getCustomerRules(Schema.SObjectType objectType, Boolean personAccounts) {
        Map<String, String> rules;
        if (objectType == Account.SObjectType) {
            rules = ACCOUNT_RULES.clone();
            if (personAccounts) {
                rules.putAll(PERSON_RULES);
            }
        } else {
            rules = CONTACT_RULES.clone();
            if (objectType == Lead.SObjectType) {
                rules.put('Company', 'COMPANY');
                rules.put('Street', 'STREET');
            } else {
                rules.put('MailingStreet', 'STREET');
                rules.put('OtherStreet', 'STREET');
            }
        }
        return rules;
    }

    /**
     * 組織に追加された連絡先項目の規則
     * @param fields 処理対象の項目定義
     * @return 電話・メール項目に適用する置換方法
     */
    private Map<String, String> getCommunicationFields(Map<String, Schema.SObjectField> fields) {
        // 固定規則を変更せず、電話とメールの項目だけを集める
        Map<String, String> rules = new Map<String, String>();
        for (Schema.SObjectField token : fields.values()) {
            Schema.DescribeFieldResult field = token.getDescribe();
            if (field.getType() == Schema.DisplayType.Phone) {
                rules.put(field.getName(), 'PHONE');
            } else if (field.getType() == Schema.DisplayType.Email) {
                rules.put(field.getName(), 'EMAIL');
            }
        }
        return rules;
    }
}