/**
 * 取引先トリガー
 */
@IsTest
private with sharing class AccountTriggerServiceTest {

    private static AccountTriggerService service = new AccountTriggerService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    private static final Id ACCOUNT_ID = Id.valueOf(Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001');

    /**
     * 新規取引先の法人格略称を補正し、空欄は保持
     */
    @IsTest
    static void testGetNormalizedNames1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 新規取引先の法人格略称を正式名称へ補正
            List<Account> standardAccounts = new List<Account>{
                new Account(Name = '㈱テスト'),
                new Account(Name = '（株）テスト'),
                new Account(Name = '(株)テスト'),
                new Account(Name = '㈲テスト'),
                new Account(Name = '（有）テスト'),
                new Account(Name = '(有)テスト')
            };

            // 新規レコード一覧の法人格略称を正式名称へ補正
            Map<Integer, String> names = service.getNormalizedNames(standardAccounts, null);

            Assert.areEqual('㈱テスト', standardAccounts[0].Name);
            Assert.areEqual('株式会社テスト', names.get(0));
            Assert.areEqual('株式会社テスト', names.get(1));
            Assert.areEqual('株式会社テスト', names.get(2));
            Assert.areEqual('有限会社テスト', names.get(3));
            Assert.areEqual('有限会社テスト', names.get(4));
            Assert.areEqual('有限会社テスト', names.get(5));

            // 一覧が渡されないときも補正対象はない
            names = service.getNormalizedNames(null, null);
            Assert.isTrue(names.isEmpty());

            // 空の新規取引先一覧は処理せず完了
            List<Account> emptyAccounts = new List<Account>();

            names = service.getNormalizedNames(emptyAccounts, null);

            Assert.isTrue(names.isEmpty());

            // null と空白の取引先名は補正対象外として保持
            List<Account> blankAccounts = new List<Account>{
                null,
                new Account(Name = ' '),
                new Account(Name = '㈱テスト')
            };

            names = service.getNormalizedNames(blankAccounts, null);

            Assert.isNull(blankAccounts[0]);
            Assert.areEqual(' ', blankAccounts[1].Name);
            Assert.areEqual('㈱テスト', blankAccounts[2].Name);
            Assert.areEqual(1, names.size());
            Assert.areEqual('株式会社テスト', names.get(2));

            // 法人格略称の前後位置を保って正式名称へ補正
            List<Account> suffixAccounts = new List<Account>{
                new Account(Name = 'テスト（株）'),
                new Account(Name = 'テスト(有)')
            };

            // 法人格略称の位置を保ったまま新規名称補正を適用
            names = service.getNormalizedNames(suffixAccounts, null);

            Assert.areEqual('テスト株式会社', names.get(0));
            Assert.areEqual('テスト有限会社', names.get(1));

            // 複数の法人格略称を含む取引先名を正式名称へ補正
            Account multipleAccountRecord = new Account(Name = '㈱テスト(有)支店');

            // 一つの名称に含まれる複数の略称をまとめて補正
            names = service.getNormalizedNames(new List<Account>{ multipleAccountRecord }, null);

            Assert.areEqual('株式会社テスト有限会社支店', names.get(0));

            Test.stopTest();
        }
    }

    /**
     * 正式名称と不完全な略称は補正対象として返さない
     */
    @IsTest
    static void testGetNormalizedNames2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 正式名称の法人格表記は変更せず保持
            Account formalAccountRecord = new Account(Name = '株式会社テスト');

            // 既に正式名称の取引先名を変更対象から除外
            Map<Integer, String> names = service.getNormalizedNames(new List<Account>{ formalAccountRecord }, null);

            Assert.isTrue(names.isEmpty());
            Assert.areEqual('株式会社テスト', formalAccountRecord.Name);

            // 不完全な法人格略称は補正対象外として保持
            List<Account> incompleteAccounts = new List<Account>{
                new Account(Name = '株）テスト'),
                new Account(Name = '（株テスト'),
                new Account(Name = '有)テスト'),
                new Account(Name = '(有テスト')
            };

            // 不完全な略称を補正対象にしない変換処理を検証
            names = service.getNormalizedNames(incompleteAccounts, null);

            Assert.isTrue(names.isEmpty());
            Assert.areEqual('株）テスト', incompleteAccounts[0].Name);
            Assert.areEqual('（株テスト', incompleteAccounts[1].Name);
            Assert.areEqual('有)テスト', incompleteAccounts[2].Name);
            Assert.areEqual('(有テスト', incompleteAccounts[3].Name);
            Test.stopTest();
        }
    }

    /**
     * 変更された取引先名と更新前レコードがない取引先名だけを補正
     */
    @IsTest
    static void testGetNormalizedNames3() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 変更された取引先名の法人格略称だけを補正
            Account changedAccountRecord = new Account(Id = ACCOUNT_ID, Name = 'テスト取引先');
            // 更新前後の名称差分を発生させる入力値
            Account changedUpdatedAccount = new Account(
                Id = changedAccountRecord.Id,
                Name = 'テスト（株）'
            );
            // 更新前レコードを Id で引ける状態にして差分判定を成立
            Map<Id, Account> changedOldAccountMap = new Map<Id, Account>{
                changedAccountRecord.Id => changedAccountRecord
            };

            // 変更された名称だけを補正対象にする更新処理を検証
            Map<Integer, String> names = service.getNormalizedNames(new List<Account>{ changedUpdatedAccount }, changedOldAccountMap);

            Assert.areEqual('テスト株式会社', names.get(0));

            // 大文字と小文字だけの変更でも既存の略称を補正
            Account caseChangedAccount = new Account(Id = ACCOUNT_ID, Name = '㈱abc');
            names = service.getNormalizedNames(
                new List<Account>{ caseChangedAccount },
                new Map<Id, Account>{ ACCOUNT_ID => new Account(Id = ACCOUNT_ID, Name = '㈱ABC') }
            );
            Assert.areEqual('㈱abc', caseChangedAccount.Name);
            Assert.areEqual('株式会社abc', names.get(0));

            // 未変更の取引先名は補正処理を行わず保持
            Account unchangedSavedAccount = new Account(Id = ACCOUNT_ID, Name = 'テスト取引先');
            Account unchangedAccountRecord = new Account(
                Id = unchangedSavedAccount.Id,
                Name = '㈱テスト'
            );
            Account oldAccount = new Account(
                Id = unchangedSavedAccount.Id,
                Name = '㈱テスト'
            );
            Map<Id, Account> unchangedOldAccountMap = new Map<Id, Account>{
                unchangedAccountRecord.Id => oldAccount
            };

            names = service.getNormalizedNames(new List<Account>{ unchangedAccountRecord }, unchangedOldAccountMap);

            Assert.isTrue(names.isEmpty());
            Assert.areEqual('㈱テスト', unchangedAccountRecord.Name);

            // 更新前レコードが見つからない場合も新名称を補正
            Account absentSavedAccount = new Account(Id = ACCOUNT_ID, Name = 'テスト取引先');
            Account absentUpdatedAccount = new Account(
                Id = absentSavedAccount.Id,
                Name = '㈱テスト'
            );

            names = service.getNormalizedNames(new List<Account>{ absentUpdatedAccount }, new Map<Id, Account>());

            Assert.areEqual('株式会社テスト', names.get(0));

            // 更新前レコードが null の場合も新名称を補正
            Account missingSavedAccount = new Account(Id = ACCOUNT_ID, Name = 'テスト取引先');
            Account missingUpdatedAccount = new Account(
                Id = missingSavedAccount.Id,
                Name = '㈲テスト'
            );

            names = service.getNormalizedNames(new List<Account>{ missingUpdatedAccount }, new Map<Id, Account>{ missingSavedAccount.Id => null });

            Assert.areEqual('有限会社テスト', names.get(0));
            Test.stopTest();
        }
    }
}