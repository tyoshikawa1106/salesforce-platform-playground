/**
 * 取引先トリガー
 */
@IsTest
private with sharing class AccountTriggerServiceTest {

    private static AccountTriggerService service = new AccountTriggerService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    private static final Id ACCOUNT_ID = Id.valueOf(Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001');

    /**
     * 新規取引先の法人格略称を正式名称へ補正
     */
    @IsTest
    static void testNormalizeAccountNamesForInsert1() {
        // 準備
        List<Account> accounts = new List<Account>{
            new Account(Name = '㈱テスト'),
            new Account(Name = '（株）テスト'),
            new Account(Name = '(株)テスト'),
            new Account(Name = '㈲テスト'),
            new Account(Name = '（有）テスト'),
            new Account(Name = '(有)テスト')
        };

        // 実行

        System.runAs(testAdminUser) {
            Test.startTest();

            // 新規レコード一覧の法人格略称を正式名称へ補正
            service.normalizeAccountNamesForInsert(accounts);

            Test.stopTest();
        }

        // 検証
        Assert.areEqual('株式会社テスト', accounts[0].Name);
        Assert.areEqual('株式会社テスト', accounts[1].Name);
        Assert.areEqual('株式会社テスト', accounts[2].Name);
        Assert.areEqual('有限会社テスト', accounts[3].Name);
        Assert.areEqual('有限会社テスト', accounts[4].Name);
        Assert.areEqual('有限会社テスト', accounts[5].Name);
    }

    /**
     * 変更された取引先名の法人格略称だけを補正
     */
    @IsTest
    static void testNormalizeChangedAccountNamesForUpdate1() {
        // 準備
        Account accountRecord = new Account(Id = ACCOUNT_ID, Name = 'テスト取引先');
        // 更新前後の名称差分を発生させる入力値
        Account updatedAccount = new Account(
            Id = accountRecord.Id,
            Name = 'テスト（株）'
        );
        // 更新前レコードを Id で引ける状態にして差分判定を成立
        Map<Id, Account> oldAccountMap = new Map<Id, Account>{
            accountRecord.Id => accountRecord
        };

        // 実行

        System.runAs(testAdminUser) {
            Test.startTest();

            // 変更された名称だけを補正対象にする更新処理を検証
            service.normalizeChangedAccountNamesForUpdate(new List<Account>{ updatedAccount }, oldAccountMap);

            Test.stopTest();
        }

        // 検証
        Assert.areEqual('テスト株式会社', updatedAccount.Name);
    }

    /**
     * 未変更の取引先名は補正処理を行わず保持
     */
    @IsTest
    static void testNormalizeChangedAccountNamesForUpdate2() {
        // 準備
        Account savedAccount = new Account(Id = ACCOUNT_ID, Name = 'テスト取引先');
        Account accountRecord = new Account(
            Id = savedAccount.Id,
            Name = '㈱テスト'
        );
        Account oldAccount = new Account(
            Id = savedAccount.Id,
            Name = '㈱テスト'
        );
        Map<Id, Account> oldAccountMap = new Map<Id, Account>{
            accountRecord.Id => oldAccount
        };

        // 実行

        System.runAs(testAdminUser) {
            Test.startTest();

            service.normalizeChangedAccountNamesForUpdate(new List<Account>{ accountRecord }, oldAccountMap);

            Test.stopTest();
        }

        // 検証
        Assert.areEqual('㈱テスト', accountRecord.Name);
    }

    /**
     * 空の新規取引先一覧は処理せず完了
     */
    @IsTest
    static void testNormalizeAccountNamesForInsert2() {
        // 準備
        List<Account> accounts = new List<Account>();

        // 実行

        System.runAs(testAdminUser) {
            Test.startTest();
            service.normalizeAccountNamesForInsert(accounts);

            Test.stopTest();
        }

        // 検証
        Assert.areEqual(0, accounts.size());
    }

    /**
     * null と空白の取引先名は補正対象外として保持
     */
    @IsTest
    static void testNormalizeAccountNamesForInsert3() {
        // 準備
        List<Account> accounts = new List<Account>{
            null,
            new Account(Name = ' '),
            new Account(Name = '㈱テスト')
        };

        // 実行

        System.runAs(testAdminUser) {
            Test.startTest();
            service.normalizeAccountNamesForInsert(accounts);

            Test.stopTest();
        }

        // 検証
        Assert.isNull(accounts[0]);
        Assert.areEqual(' ', accounts[1].Name);
        Assert.areEqual('株式会社テスト', accounts[2].Name);
    }

    /**
     * 更新前レコードが見つからない場合も新名称を補正
     */
    @IsTest
    static void testNormalizeChangedAccountNamesForUpdate3() {
        // 準備
        Account savedAccount = new Account(Id = ACCOUNT_ID, Name = 'テスト取引先');
        Account updatedAccount = new Account(
            Id = savedAccount.Id,
            Name = '㈱テスト'
        );

        // 実行

        System.runAs(testAdminUser) {
            Test.startTest();

            service.normalizeChangedAccountNamesForUpdate(new List<Account>{ updatedAccount }, new Map<Id, Account>());

            Test.stopTest();
        }

        // 検証
        Assert.areEqual('株式会社テスト', updatedAccount.Name);
    }

    /**
     * 更新前レコードが null の場合も新名称を補正
     */
    @IsTest
    static void testNormalizeChangedAccountNamesForUpdate4() {
        // 準備
        Account savedAccount = new Account(Id = ACCOUNT_ID, Name = 'テスト取引先');
        Account updatedAccount = new Account(
            Id = savedAccount.Id,
            Name = '㈲テスト'
        );

        // 実行

        System.runAs(testAdminUser) {
            Test.startTest();

            service.normalizeChangedAccountNamesForUpdate(new List<Account>{ updatedAccount }, new Map<Id, Account>{ savedAccount.Id => null });

            Test.stopTest();
        }

        // 検証
        Assert.areEqual('有限会社テスト', updatedAccount.Name);
    }

    /**
     * 法人格略称の前後位置を保って正式名称へ補正
     */
    @IsTest
    static void testNormalizeAccountNamesForInsert4() {
        // 準備
        List<Account> accounts = new List<Account>{
            new Account(Name = 'テスト（株）'),
            new Account(Name = 'テスト(有)')
        };

        // 実行

        System.runAs(testAdminUser) {
            Test.startTest();

            // 法人格略称の位置を保ったまま新規名称補正を適用
            service.normalizeAccountNamesForInsert(accounts);

            Test.stopTest();
        }

        // 検証
        Assert.areEqual('テスト株式会社', accounts[0].Name);
        Assert.areEqual('テスト有限会社', accounts[1].Name);
    }

    /**
     * 複数の法人格略称を含む取引先名を正式名称へ補正
     */
    @IsTest
    static void testNormalizeAccountNamesForInsert5() {
        // 準備
        Account accountRecord = new Account(Name = '㈱テスト(有)支店');

        // 実行

        System.runAs(testAdminUser) {
            Test.startTest();

            // 一つの名称に含まれる複数の略称をまとめて補正
            service.normalizeAccountNamesForInsert(new List<Account>{ accountRecord });

            Test.stopTest();
        }

        // 検証
        Assert.areEqual('株式会社テスト有限会社支店', accountRecord.Name);
    }

    /**
     * 正式名称の法人格表記は変更せず保持
     */
    @IsTest
    static void testNormalizeAccountNamesForInsert6() {
        // 準備
        Account accountRecord = new Account(Name = '株式会社テスト');

        // 実行

        System.runAs(testAdminUser) {
            Test.startTest();

            // 既に正式名称の取引先名を変更対象から除外
            service.normalizeAccountNamesForInsert(new List<Account>{ accountRecord });

            Test.stopTest();
        }

        // 検証
        Assert.areEqual('株式会社テスト', accountRecord.Name);
    }

    /**
     * 不完全な法人格略称は補正対象外として保持
     */
    @IsTest
    static void testNormalizeAccountNamesForInsert7() {
        // 準備
        List<Account> accounts = new List<Account>{
            new Account(Name = '株）テスト'),
            new Account(Name = '（株テスト'),
            new Account(Name = '有)テスト'),
            new Account(Name = '(有テスト')
        };

        // 実行

        System.runAs(testAdminUser) {
            Test.startTest();

            // 不完全な略称を補正対象にしない変換処理を検証
            service.normalizeAccountNamesForInsert(accounts);

            Test.stopTest();
        }

        // 検証
        Assert.areEqual('株）テスト', accounts[0].Name);
        Assert.areEqual('（株テスト', accounts[1].Name);
        Assert.areEqual('有)テスト', accounts[2].Name);
        Assert.areEqual('(有テスト', accounts[3].Name);
    }
}