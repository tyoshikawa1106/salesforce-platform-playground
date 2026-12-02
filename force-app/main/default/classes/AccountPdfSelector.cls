/**
 * PDF 出力対象の取引先照会
 */
public with sharing class AccountPdfSelector {
    /**
     * 利用者権限での取引先取得
     *
     * @param accountId 取引先 ID
     * @return PDF 出力項目を持つ取引先一覧、不存在または null の場合は空の List
     */
    public List<Account> getById(Id accountId) {
        // 取引先 ID 未指定時は SOQL を実行せず空結果へ短絡
        if (accountId == null) {
            return new List<Account>();
        }

        // 利用者が参照できる PDF 出力対象項目だけを取得
        return [
            SELECT
                 Id
                ,Name
                ,AccountNumber
                ,Type
                ,Industry
                ,Phone
                ,Website
                ,BillingPostalCode
                ,BillingState
                ,BillingCity
                ,BillingStreet
                ,BillingCountry
                ,ShippingPostalCode
                ,ShippingState
                ,ShippingCity
                ,ShippingStreet
                ,ShippingCountry
                ,Description
            FROM
                Account
            WHERE
                Id =: accountId
            WITH USER_MODE
            LIMIT 1
        ];
    }
}