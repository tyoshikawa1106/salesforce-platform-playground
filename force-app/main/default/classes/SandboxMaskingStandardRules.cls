/**
 * 対象オブジェクトの固定項目・連絡先項目と置換方法
 */
public with sharing class SandboxMaskingStandardRules {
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

    /**
     * 個人取引先の利用判定
     * @return 個人取引先の種別項目が存在する場合 true
     */
    public static Boolean usesPersonAccounts() {
        return Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).fields.getMap().containsKey('IsPersonAccount');
    }

    /**
     * オブジェクト別のマスキングルール
     * @param info 対象オブジェクト定義
     * @return 項目 API 名と固定の置換方法
     */
    public Map<String, String> fixedRules(Schema.DescribeSObjectResult info) {
        Map<String, Schema.SObjectField> fields = info.fields.getMap();
        Boolean activity = info.getSObjectType() == Task.SObjectType || info.getSObjectType() == Event.SObjectType;
        Map<String, String> rules = new Map<String, String>();
        if (activity) {
            rules = new Map<String, String>{'Description' => 'DESCRIPTION'};
        } else if (SandboxMaskingService.runOrder().contains(info.getName())) {
            rules = customerRules(info.getSObjectType(), info.getSObjectType() == Account.SObjectType && usesPersonAccounts());
        }
        validateFixedFields(rules, fields);
        // 活動・追加オブジェクトでも導入先の項目定義から連絡先を抽出する。
        addCommunicationFields(rules, fields);
        return rules;
    }

    /**
     * 固定項目の存在と更新権限を照合する。テストでは利用可能な項目の組み合わせを指定する。
     * @param rules スキーマに合わせて絞り込む置換ルール
     * @param fields 実行者から見た項目定義
     */
    @TestVisible
    private void validateFixedFields(Map<String, String> rules, Map<String, Schema.SObjectField> fields) {
        // 固定対象が更新できない場合は全件成功と誤報しないように開始を拒否
        for (String name : rules.keySet().clone()) {
            Schema.SObjectField token = fields.get(name);
            if (token == null) {
                rules.remove(name);
                continue;
            }
            Schema.DescribeFieldResult field = token.getDescribe();
            if (!field.isAccessible() || !field.isUpdateable()) {
                throw new SandboxMaskingService.MaskingException('対象項目の参照・更新権限が必要です。');
            }
        }
    }

    /**
     * 顧客オブジェクトの固定項目と置換方法
     * テストでは個人取引先の有効・無効を指定する。
     * @param objectType 取引先・取引先責任者・リードの型
     * @param personAccounts 個人取引先の項目を含めるか
     * @return 固定対象の項目 API 名と置換方法
     */
    @TestVisible
    private Map<String, String> customerRules(Schema.SObjectType objectType, Boolean personAccounts) {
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
     * マスキング対象の連絡先項目の追加
     * @param rules 項目ごとのマスキング規則
     * @param fields 処理対象の項目定義
     */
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
}
