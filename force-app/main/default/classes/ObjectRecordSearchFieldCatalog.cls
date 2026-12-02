/**
 * 検索結果の固定表示項目
 */
public with sharing class ObjectRecordSearchFieldCatalog {

    private static final Map<String, List<String>> DISPLAY_FIELDS_BY_OBJECT = new Map<String, List<String>>{
        'Account' => new List<String>{
            'AccountNumber',
            'Industry',
            'Type',
            'Rating',
            'Phone',
            'Website',
            'BillingState',
            'BillingCity'
        },
        'Contact' => new List<String>{
            'Title',
            'Department',
            'Email',
            'Phone',
            'MobilePhone',
            'LeadSource',
            'MailingState',
            'MailingCity',
            'Description'
        },
        'Lead' => new List<String>{
            'Company',
            'Title',
            'Status',
            'Rating',
            'Industry',
            'LeadSource',
            'Email',
            'Phone',
            'Website',
            'State',
            'City',
            'Description'
        },
        'Opportunity' => new List<String>{
            'StageName',
            'Type',
            'LeadSource',
            'CloseDate',
            'Amount',
            'Probability',
            'NextStep',
            'Description'
        },
        'OpportunityLineItem' => new List<String>{
            'Quantity',
            'UnitPrice',
            'ServiceDate',
            'Description'
        },
        'Product2' => new List<String>{
            'ProductCode',
            'Family',
            'QuantityUnitOfMeasure',
            'IsActive',
            'Description'
        },
        'Pricebook2' => new List<String>{ 'IsStandard', 'IsActive' },
        'PricebookEntry' => new List<String>{
            'UnitPrice',
            'IsActive',
            'UseStandardPrice'
        },
        'Asset' => new List<String>{
            'Status',
            'Quantity',
            'Price',
            'PurchaseDate',
            'InstallDate',
            'UsageEndDate',
            'SerialNumber',
            'Description'
        },
        'Campaign' => new List<String>{
            'Type',
            'Status',
            'IsActive',
            'StartDate',
            'EndDate',
            'ExpectedRevenue',
            'BudgetedCost',
            'ActualCost',
            'ExpectedResponse',
            'NumberSent',
            'Description'
        },
        'CampaignMember' => new List<String>{ 'Status' },
        'Case' => new List<String>{
            'Type',
            'Origin',
            'Status',
            'Priority',
            'Reason',
            'SuppliedName',
            'SuppliedEmail',
            'SuppliedPhone',
            'SuppliedCompany',
            'Description'
        },
        'Contract' => new List<String>{
            'Status',
            'StartDate',
            'ContractTerm',
            'CustomerSignedTitle',
            'CustomerSignedDate',
            'OwnerExpirationNotice',
            'BillingState',
            'BillingCity',
            'Description'
        },
        'Order' => new List<String>{
            'Type',
            'Status',
            'EffectiveDate',
            'BillingState',
            'BillingCity',
            'ShippingState',
            'ShippingCity',
            'Description'
        },
        'OrderItem' => new List<String>{
            'Quantity',
            'UnitPrice',
            'ServiceDate',
            'Description'
        },
        'Entitlement' => new List<String>{
            'Type',
            'StartDate',
            'EndDate',
            'Description'
        },
        'ServiceContract' => new List<String>{
            'Status',
            'StartDate',
            'EndDate',
            'Term',
            'BillingState',
            'BillingCity',
            'ShippingState',
            'ShippingCity',
            'ShippingHandling',
            'Tax',
            'Description'
        },
        'ContractLineItem' => new List<String>{
            'Quantity',
            'UnitPrice',
            'Discount',
            'StartDate',
            'EndDate',
            'Description'
        },
        'WorkOrder' => new List<String>{
            'Status',
            'Priority',
            'State',
            'City',
            'Description'
        },
        'WorkOrderLineItem' => new List<String>{
            'Status',
            'Description'
        },
        'Task' => new List<String>{
            'Status',
            'Priority',
            'ActivityDate',
            'Description'
        },
        'Event' => new List<String>{
            'StartDateTime',
            'EndDateTime',
            'Location',
            'ShowAs',
            'Description'
        },
        'EmailMessage' => new List<String>{
            'FromAddress',
            'ToAddress',
            'MessageDate',
            'Incoming',
            'Status',
            'TextBody'
        },
        'ContentDocument' => new List<String>{
            'FileType',
            'FileExtension',
            'ContentSize'
        }
    };
    private static final Map<Schema.DisplayType, String> DATATABLE_TYPES_BY_SCHEMA_TYPE = new Map<Schema.DisplayType, String>{
        Schema.DisplayType.Boolean => 'boolean',
        Schema.DisplayType.Currency => 'number',
        Schema.DisplayType.Date => 'date-local',
        Schema.DisplayType.DateTime => 'date',
        Schema.DisplayType.Double => 'number',
        Schema.DisplayType.Email => 'email',
        Schema.DisplayType.Integer => 'number',
        Schema.DisplayType.Percent => 'number',
        Schema.DisplayType.Phone => 'phone',
        Schema.DisplayType.Url => 'url'
    };

    /**
     * 参照可能な固定表示項目
     *
     * @param objectApiName 対象オブジェクト API 参照名
     * @param objectDescribe 対象オブジェクトの describe 結果
     * @return 一覧に追加表示する固定項目
     */
    public static List<ObjectRecordSearchFieldWrapper> getDisplayFields(String objectApiName, Schema.DescribeSObjectResult objectDescribe) {
        // カタログ定義済み項目から参照可能な項目だけを画面へ返す
        List<ObjectRecordSearchFieldWrapper> displayFields = new List<ObjectRecordSearchFieldWrapper>();
        Map<String, Schema.SObjectField> fieldsByApiName = objectDescribe.fields.getMap();
        List<String> displayFieldApiNames = getDisplayFieldApiNames(
            objectApiName
        );
        for (String fieldApiName : displayFieldApiNames) {
            // 権限がない項目は一覧の追加表示対象から除外
            Schema.SObjectField fieldToken = fieldsByApiName.get(fieldApiName);
            // 現在ユーザーの実際の項目権限を共通判定へ渡す
            Boolean readable = fieldToken?.getDescribe().isAccessible() == true;
            // メタデータの存在と参照可否を同じ順序で確認
            Schema.DescribeFieldResult fieldDescribe = getAccessibleFieldDescribe(fieldsByApiName, fieldApiName, readable);
            if (fieldDescribe == null) {
                continue;
            }
            ObjectRecordSearchFieldWrapper displayField = createDisplayField(
                fieldDescribe
            );
            displayFields.add(displayField);
        }
        return displayFields;
    }

    /**
     * 固定項目の存在と参照権限の確認
     * @param fieldsByApiName 対象の項目定義
     * @param fieldApiName 固定カタログの項目名
     * @param isFieldAccessible 実際の参照権限判定
     * @return 表示可能な定義、存在しないか権限がなければnull
     */
    @TestVisible
    private static Schema.DescribeFieldResult getAccessibleFieldDescribe(Map<String, Schema.SObjectField> fieldsByApiName, String fieldApiName, Boolean isFieldAccessible) {
        // オブジェクトに存在しない項目は表示対象から除外
        Boolean hasFieldApiName = fieldsByApiName.containsKey(fieldApiName);
        if (!hasFieldApiName) {
            return null;
        }
        Schema.SObjectField fieldToken = fieldsByApiName.get(fieldApiName);
        Schema.DescribeFieldResult fieldDescribe = fieldToken.getDescribe();
        // 参照権限がある項目だけを datatable 列にする
        if (!isFieldAccessible) {
            return null;
        }

        return fieldDescribe;
    }

    /**
     * 表示項目の定義を作成
     * @param fieldDescribe 表示項目のメタデータ
     * @return 表示項目の定義を作成
     */
    private static ObjectRecordSearchFieldWrapper createDisplayField(Schema.DescribeFieldResult fieldDescribe) {
        // Salesforce の項目型を lightning-datatable の型へ変換
        Schema.DisplayType fieldType = fieldDescribe.getType();
        String datatableType = getDatatableType(fieldType);

        return new ObjectRecordSearchFieldWrapper(
            fieldDescribe,
            datatableType
        );
    }

    /**
     * 表示対象の項目API名
     * @param objectApiName 対象オブジェクトのAPI名
     * @return 表示対象の項目API名
     */
    private static List<String> getDisplayFieldApiNames(String objectApiName) {
        // 固定項目未定義のオブジェクトは追加表示項目なしで扱う
        Boolean hasDisplayFields = DISPLAY_FIELDS_BY_OBJECT.containsKey(
            objectApiName
        );
        if (!hasDisplayFields) {
            return new List<String>();
        }
        return DISPLAY_FIELDS_BY_OBJECT.get(objectApiName);
    }

    /**
     * 表示項目に対応する表の列型
     * @param fieldType Salesforceの項目型
     * @return 表示項目に対応する表の列型
     */
    private static String getDatatableType(Schema.DisplayType fieldType) {
        // 未定義の型は安全な text 表示へフォールバック
        String datatableType = DATATABLE_TYPES_BY_SCHEMA_TYPE.get(fieldType);
        return datatableType ?? 'text';
    }
}