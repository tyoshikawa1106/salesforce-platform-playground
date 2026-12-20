/**
 * 取引先トリガー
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
        Map<Integer, String> names = this.service.getNormalizedNames(accounts, null);
        // 補正された名称だけを保存前のレコードに反映
        applyNames(accounts, names);
    }

    /**
     * 名称変更時の法人格略称の展開
     *
     * @param accounts 更新後の取引先
     * @param oldAccountMap 更新前の取引先
     */
    public void normalizeChangedAccountNamesForUpdate(List<Account> accounts, Map<Id, Account> oldAccountMap) {
        // 変更された取引先名の法人格略称だけを正式名称へ補正
        Map<Integer, String> names = this.service.getNormalizedNames(accounts, oldAccountMap);
        // 補正された名称だけを保存前のレコードに反映
        applyNames(accounts, names);
    }

    /**
     * 正規化された名称の反映
     * @param accounts 保存前の取引先一覧
     * @param names 元の一覧での添字と補正後の名称
     */
    private void applyNames(List<Account> accounts, Map<Integer, String> names) {
        for (Integer index : names.keySet()) {
            accounts[index].Name = names.get(index);
        }
    }
}