/**
 * オブジェクトエクスプローラー画面
 */
@IsTest
private with sharing class ObjectExplorerSelectorTest {
    private static ObjectExplorerSelector selector = new ObjectExplorerSelector();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * ユーザー検索語が未指定の場合は候補を返さない
     */
    @IsTest
    static void testSelectUsers1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.isTrue(selector.selectUsers(null).isEmpty());
            Test.stopTest();
        }
    }

    /**
     * 空白だけの検索語ではグループ候補を返さない
     */
    @IsTest
    static void testSelectGroups1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.isTrue(selector.selectGroups('  ').isEmpty());
            Test.stopTest();
        }
    }

    /**
     * 対象がある場合だけ項目の分類を照会
     */
    @IsTest
    static void testSelectFields() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 必須条件の欠落時の照会省略
            Assert.isTrue(selector.selectFields(null).isEmpty());

            // 対象定義とユーザーIDを限定して照会
            Assert.isFalse(selector.selectFields('Account').isEmpty());
            Test.stopTest();
        }
    }

    /**
     * 対象がある場合だけ項目の型を照会
     */
    @IsTest
    static void testSelectFieldTypes() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 必須条件の欠落時の照会省略
            Assert.isTrue(selector.selectFieldTypes('').isEmpty());

            // 対象定義とユーザーIDを限定して照会
            Assert.isFalse(selector.selectFieldTypes('Account').isEmpty());
            Test.stopTest();
        }
    }

    /**
     * 空白の対象を除外し、項目の監査情報に必要な識別子を取得
     */
    @IsTest
    static void testSelectFieldAuditTargets() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 必須条件の欠落時の照会省略
            Assert.isTrue(selector.selectFieldAuditTargets(' ').isEmpty());

            // 対象定義とユーザーIDを限定して照会
            Assert.isFalse(selector.selectFieldAuditTargets('Account').isEmpty());
            Test.stopTest();
        }
    }

    /**
     * 指定した項目の完全識別子だけを取得
     */
    @IsTest
    static void testSelectFieldsByNames() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 必須条件の欠落時の照会省略
            Assert.isTrue(selector.selectFieldsByNames('Account', new Set<String>()).isEmpty());
            Assert.isTrue(selector.selectFieldsByNames(null, new Set<String>{ 'Name' }).isEmpty());

            // 対象定義とユーザーIDを限定して照会
            List<FieldDefinition> records = selector.selectFieldsByNames(
                'Account',
                new Set<String>{ 'Name', 'AccountNumber' }
            );
            Set<String> names = new Set<String>();
            for (FieldDefinition record : records) {
                names.add(record.QualifiedApiName);
                Assert.isTrue(String.isNotBlank(record.DurableId));
                record.get('ComplianceGroup');
                record.get('SecurityClassification');
                record.get('BusinessStatus');
                record.get('BusinessOwnerId');
            }
            Assert.areEqual(new Set<String>{ 'Name', 'AccountNumber' }, names);
            Test.stopTest();
        }
    }

    /**
     * 指定した所有者IDに一致するユーザーだけを取得
     */
    @IsTest
    static void testSelectOwnerUsers() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 必須条件の欠落時の照会省略
            Assert.isTrue(selector.selectOwnerUsers(null).isEmpty());

            // 対象定義とユーザーIDを限定して照会
            Assert.areEqual(1, selector.selectOwnerUsers(new Set<Id>{ testAdminUser.Id }).size());
            Test.stopTest();
        }
    }

    /**
     * 所有者IDが空の場合はグループを取得しない
     */
    @IsTest
    static void testSelectOwnerGroups1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.isTrue(selector.selectOwnerGroups(new Set<Id>()).isEmpty());
            Test.stopTest();
        }
    }

    /**
     * 監査ユーザーIDが空の場合はクエリを発行しない
     */
    @IsTest
    static void testSelectAuditUsers1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Integer beforeQueries = Limits.getQueries();
            Assert.isTrue(selector.selectAuditUsers(new Set<Id>()).isEmpty());
            Assert.areEqual(beforeQueries, Limits.getQueries());
            Test.stopTest();
        }
    }

    /**
     * 指定した監査ユーザーを1件取得
     */
    @IsTest
    static void testSelectAuditUsers2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.areEqual(1, selector.selectAuditUsers(new Set<Id>{ testAdminUser.Id }).size());
            Test.stopTest();
        }
    }

    /**
     * 実行ユーザーの権限情報を1件取得
     */
    @IsTest
    static void testSelectCurrentPermissions() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.areEqual(1, selector.selectCurrentPermissions().size());
            Test.stopTest();
        }
    }

    /**
     * 指定IDに一致する所有者グループを取得
     */
    @IsTest
    static void testSelectOwnerGroups2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Group groupRecord = new Group(
                Name = 'Explorer Public Group',
                DeveloperName = 'ExplorerPublicGroup',
                Type = 'Regular'
            );
            Group queue = new Group(Name = 'Explorer Queue', DeveloperName = 'ExplorerQueue', Type = 'Queue');
            insert new List<Group>{ groupRecord, queue };
            List<Group> groups = selector.selectOwnerGroups(new Set<Id>{ groupRecord.Id, queue.Id });
            Assert.areEqual(1, groups.size());
            Assert.areEqual(groupRecord.Id, groups[0].Id);
            Test.stopTest();
        }
    }

    /**
     * 公開グループを検索語で絞り込む
     */
    @IsTest
    static void testSelectGroups2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Group groupRecord = new Group(
                Name = 'Explorer Public Group',
                DeveloperName = 'ExplorerPublicGroup',
                Type = 'Regular'
            );
            Group queue = new Group(Name = 'Explorer Queue', DeveloperName = 'ExplorerQueue', Type = 'Queue');
            insert new List<Group>{ groupRecord, queue };
            Assert.areEqual(1, selector.selectGroups('Explorer Public').size());
            Assert.isTrue(selector.selectGroups('Public Group').isEmpty());
            Test.stopTest();
        }
    }

    /**
     * 該当するユーザーがいない場合は空の検索結果を返す
     */
    @IsTest
    static void testSelectUsers2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Group groupRecord = new Group(
                Name = 'Explorer Public Group',
                DeveloperName = 'ExplorerPublicGroup',
                Type = 'Regular'
            );
            Group queue = new Group(Name = 'Explorer Queue', DeveloperName = 'ExplorerQueue', Type = 'Queue');
            insert new List<Group>{ groupRecord, queue };
            Assert.isTrue(selector.selectUsers('NoSuchExplorerUserXYZ').isEmpty());
            Test.stopTest();
        }
    }

    /**
     * 氏名とメールを前方一致で検索し、途中一致やワイルドカードを除外
     */
    @IsTest
    static void testSelectUsers3() {
        User owner = new User(Id = UserInfo.getUserId(), FirstName = null, LastName = 'ExplorerPrefixUser', Email = 'explorer.prefix@example.com');
        update owner;
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.isTrue(new Map<Id, User>(selector.selectUsers('ExplorerPrefix')).containsKey(owner.Id));
            Assert.isTrue(new Map<Id, User>(selector.selectUsers('explorer.prefix@')).containsKey(owner.Id));
            Assert.isFalse(new Map<Id, User>(selector.selectUsers('PrefixUser')).containsKey(owner.Id));
            Assert.isFalse(new Map<Id, User>(selector.selectUsers('prefix@example')).containsKey(owner.Id));
            Assert.isTrue(selector.selectUsers('%').isEmpty());
            Assert.isTrue(selector.selectUsers('_').isEmpty());
            Test.stopTest();
        }
    }
}