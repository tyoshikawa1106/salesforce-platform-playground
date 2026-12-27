/**
 * 取引先トリガー
 */
@IsTest
private with sharing class AccountTriggerHandlerTest {
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 新規取引先の法人格略称を正式名称へ補正
     */
    @IsTest
    static void testNormalizeAccountNamesForInsert1() {
        // 準備
        List<Account> accounts = new List<Account>{ new Account(Name = '㈱テスト'), new Account(Name = '㈲テスト') };

        // 実行
        System.runAs(testAdminUser) {
            Test.startTest();

            // 挿入時トリガーで法人格略称を正式名称へ補正
            insert accounts;

            Test.stopTest();
        }
        // 検証
        Map<Id, Account> accountsById = getAccountsById(accounts);
        Assert.areEqual('株式会社テスト', accountsById.get(accounts[0].Id).Name);
        Assert.areEqual('有限会社テスト', accountsById.get(accounts[1].Id).Name);
    }

    /**
     * 名称変更時の法人格略称を正式名称へ補正
     */
    @IsTest
    static void testNormalizeChangedAccountNamesForUpdate() {
        // 準備
        Account accountRecord = new Account(Name = 'テスト取引先');
        insert accountRecord;
        accountRecord.Name = 'テスト（株）';

        // 実行
        System.runAs(testAdminUser) {
            Test.startTest();

            // 更新時トリガーで変更後の法人格略称を補正
            update accountRecord;

            Test.stopTest();
        }
        // 検証
        Account updatedAccount = getAccount(accountRecord);
        Assert.areEqual('テスト株式会社', updatedAccount.Name);
    }

    /**
     * テスト対象の取引先の再取得
     * @param accountRecord 判定対象の取引先
     * @return テスト対象の取引先の再取得
     */
    private static Account getAccount(Account accountRecord) {
        return getAccountsById(new List<Account>{ accountRecord }).get(accountRecord.Id);
    }

    /**
     * ID別の取引先取得
     * @param accounts 対象の取引先一覧
     * @return ID別の取引先取得
     */
    private static Map<Id, Account> getAccountsById(List<Account> accounts) {
        List<Account> insertedAccounts = getAccounts(accounts);
        return new Map<Id, Account>(insertedAccounts);
    }

    /**
     * テスト対象の取引先一覧の取得
     * @param accounts 対象の取引先一覧
     * @return テスト対象の取引先一覧
     */
    private static List<Account> getAccounts(List<Account> accounts) {
        Set<Id> accountIds = getAccountIds(accounts);
        return [
            SELECT Name
            FROM Account
            WHERE Id IN :accountIds
        ];
    }

    /**
     * テスト対象の取引先IDの取得
     * @param accounts 対象の取引先一覧
     * @return テスト対象の取引先ID
     */
    private static Set<Id> getAccountIds(List<Account> accounts) {
        Set<Id> accountIds = new Set<Id>();
        for (Account accountRecord : accounts) {
            accountIds.add(accountRecord.Id);
        }

        return accountIds;
    }

    /**
     * 法人格展開後に上限を超える行だけ保存を拒否
     */
    @IsTest
    static void testNormalizeAccountNamesForInsert2() {
        System.runAs(testAdminUser) {
            String suffix = 'A'.repeat(Account.Name.getDescribe().getLength() - 4);
            List<Account> accounts = new List<Account>{
                new Account(Name = '㈱' + suffix),
                new Account(Name = '㈲' + suffix + 'B')
            };
            Test.startTest();
            List<Database.SaveResult> results = Database.insert(accounts, false, AccessLevel.USER_MODE);
            Test.stopTest();
            Assert.isTrue(results[0].isSuccess());
            Assert.isFalse(results[1].isSuccess());
            Assert.isTrue(results[1].getErrors()[0].getMessage().contains('1文字以上短くしてください'));
        }
    }
}