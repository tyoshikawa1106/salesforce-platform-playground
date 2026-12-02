/**
 * 取引先名の法人格補正
 */
public with sharing class AccountTriggerHandler {

    private AccountTriggerService service = new AccountTriggerService();

    /**
     * 登録時の法人格略称の展開
     *
     * @param accounts 新規取引先
     */
    public void normalizeAccountNamesForInsert(List<Account> accounts) {
        // 新規取引先名の法人格略称を正式名称へ補正
        this.service.normalizeAccountNamesForInsert(accounts);
    }

    /**
     * 名称変更時の法人格略称の展開
     *
     * @param accounts 更新後の取引先
     * @param oldAccountMap 更新前の取引先
     */
    public void normalizeChangedAccountNamesForUpdate(List<Account> accounts, Map<Id, Account> oldAccountMap) {
        // 変更された取引先名の法人格略称だけを正式名称へ補正
        this.service.normalizeChangedAccountNamesForUpdate(accounts, oldAccountMap);
    }
}