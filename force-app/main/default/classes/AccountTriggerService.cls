/**
 * 取引先トリガー
 */
public with sharing class AccountTriggerService {

    private static final String STOCK_COMPANY_SYMBOL = '㈱';
    private static final String STOCK_COMPANY_FULL_WIDTH = '（株）';
    private static final String STOCK_COMPANY_HALF_WIDTH = '(株)';
    private static final String STOCK_COMPANY_FORMAL = '株式会社';
    private static final String LIMITED_COMPANY_SYMBOL = '㈲';
    private static final String LIMITED_COMPANY_FULL_WIDTH = '（有）';
    private static final String LIMITED_COMPANY_HALF_WIDTH = '(有)';
    private static final String LIMITED_COMPANY_FORMAL = '有限会社';

    /**
     * 取引先名の補正結果
     * @param accounts 登録・更新前の取引先一覧。入力レコードは変更しない
     * @param oldAccountMap 更新前の取引先。登録時は null
     * @return 登録前は ID がないため、入力順の添字をキーに変更が必要な名称だけを返す
     */
    public Map<Integer, String> getNormalizedNames(List<Account> accounts, Map<Id, Account> oldAccountMap) {
        Map<Integer, String> names = new Map<Integer, String>();
        if (accounts == null) {
            return names;
        }

        for (Integer index = 0; index < accounts.size(); index++) {
            Account accountRecord = accounts[index];
            // 旧値から変更された名称と新規の名称だけを補正
            if (!shouldNormalizeName(accountRecord, oldAccountMap)) {
                continue;
            }

            // 略称がない場合は反映対象に含めない
            String normalized = normalizeName(accountRecord.Name);
            if (!normalized.equals(accountRecord.Name)) {
                names.put(index, normalized);
            }
        }
        return names;
    }

    /**
     * 取引先名の正規化要否の判定
     * @param accountRecord 判定対象の取引先
     * @param oldAccountMap 更新前の取引先をIDで引けるマップ
     * @return 取引先名の正規化要否の判定結果
     */
    private Boolean shouldNormalizeName(Account accountRecord, Map<Id, Account> oldAccountMap) {
        Boolean hasAccountName = accountRecord != null &&
            String.isNotBlank(accountRecord.Name);
        if (!hasAccountName) {
            return false;
        }
        // 更新時は旧値がある場合だけ名称差分を比較
        Boolean hasOldAccount = oldAccountMap != null &&
            accountRecord.Id != null &&
            oldAccountMap.containsKey(accountRecord.Id);
        if (!hasOldAccount) {
            return true;
        }
        // 旧値が削除済み扱いの場合は補正対象として扱う
        Account oldAccount = oldAccountMap.get(accountRecord.Id);
        return oldAccount == null || !accountRecord.Name.equals(oldAccount.Name);
    }

    /**
     * 取引先名の正規化
     * @param accountName 取引先名
     * @return 取引先名の正規化
     */
    private String normalizeName(String accountName) {
        // 入力位置を保ったまま法人格略称だけを正式名称へ置換
        return accountName.replace(STOCK_COMPANY_SYMBOL, STOCK_COMPANY_FORMAL)
            .replace(STOCK_COMPANY_FULL_WIDTH, STOCK_COMPANY_FORMAL)
            .replace(STOCK_COMPANY_HALF_WIDTH, STOCK_COMPANY_FORMAL)
            .replace(LIMITED_COMPANY_SYMBOL, LIMITED_COMPANY_FORMAL)
            .replace(LIMITED_COMPANY_FULL_WIDTH, LIMITED_COMPANY_FORMAL)
            .replace(LIMITED_COMPANY_HALF_WIDTH, LIMITED_COMPANY_FORMAL);
    }
}