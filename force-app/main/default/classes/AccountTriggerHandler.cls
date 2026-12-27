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
        // 法人格の展開で増えた文字数を含め、保存先の上限を適用
        Integer maxLength = Account.Name.getDescribe().getLength();
        for (Integer index : names.keySet()) {
            String normalizedName = names.get(index);
            Integer excess = normalizedName.length() - maxLength;
            // 正式名称を切り捨てず、超過した行に必要な短縮文字数を表示
            if (excess > 0) {
                accounts[index].Name.addError(
                    '法人格の展開後に取引先名が上限を超えます。' + excess + '文字以上短くしてください。'
                );
                continue;
            }
            accounts[index].Name = normalizedName;
        }
    }
}