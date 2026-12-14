/**
 * オブジェクトエクスプローラー画面
 */
@IsTest
private with sharing class ObjectExplorerOwnerServiceTest {

    private static ObjectExplorerOwnerService service = new ObjectExplorerOwnerService();
    private static ObjectExplorerOwnerService.CsvOwners csv = new ObjectExplorerOwnerService.CsvOwners();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * ユーザーとグループの所有者索引を作成
     */
    @IsTest
    static void testCreateOwnerIndex() {
        System.runAs(testAdminUser) {
            Test.startTest();
            User owner = createOwnerUser();
            Group groupRecord = createOwnerGroup();
            List<User> users = new List<User>{ owner };
            List<Group> groups = new List<Group>{ groupRecord };
            Map<Id, SObject> index = service.createOwnerIndex(users, groups);
            Assert.areEqual(2, index.size());
            Test.stopTest();
        }
    }

    /**
     * 所有者の指定が空ならキャッシュから候補を返さない
     */
    @IsTest
    static void testSelectCachedOwner() {
        System.runAs(testAdminUser) {
            Test.startTest();
            User owner = createOwnerUser();
            Group groupRecord = createOwnerGroup();
            List<User> users = new List<User>{ owner };
            List<Group> groups = new List<Group>{ groupRecord };
            Map<Id, SObject> index = service.createOwnerIndex(users, groups);
            Assert.areEqual(
                testAdminUser.Id,
                service.selectCachedOwner(String.valueOf(testAdminUser.Id), index)[0].Id
            );
            Assert.isTrue(service.selectCachedOwner('', index).isEmpty());
            Test.stopTest();
        }
    }

    /**
     * ユーザーとグループを所有者の選択候補に変換
     */
    @IsTest
    static void testCreateOwnerChoices() {
        System.runAs(testAdminUser) {
            Test.startTest();
            User owner = createOwnerUser();
            Group groupRecord = createOwnerGroup();
            List<User> users = new List<User>{ owner };
            List<Group> groups = new List<Group>{ groupRecord };
            Assert.areEqual(2, service.createOwnerChoices(users, groups).size());
            Test.stopTest();
        }
    }

    /**
     * グループIDに対応する所有者表示名を設定
     */
    @IsTest
    static void testCreateOwnerLabels() {
        System.runAs(testAdminUser) {
            Test.startTest();
            User owner = createOwnerUser();
            Group groupRecord = createOwnerGroup();
            List<User> users = new List<User>{ owner };
            List<Group> groups = new List<Group>{ groupRecord };
            Assert.areEqual('Owner Group', service.createOwnerLabels(users, groups).get(groupRecord.Id));
            Test.stopTest();
        }
    }

    /**
     * 所有者グループのAPI参照名を設定し、未指定時のユーザー名は空にする
     */
    @IsTest
    static void testCreateMetadataDraft() {
        System.runAs(testAdminUser) {
            Test.startTest();
            User owner = createOwnerUser();
            Group groupRecord = createOwnerGroup();
            Map<String, Object> values = new Map<String, Object>{
                'complianceGroup' => 'PII',
                'securityClassification' => '',
                'businessStatus' => ''
            };
            Assert.areEqual(
                'owner@example.com',
                service.createMetadataDraft(values, new List<SObject>{ owner }).get('businessOwnerUser')
            );
            Assert.areEqual(
                'OwnerGroup',
                service.createMetadataDraft(values, new List<SObject>{ groupRecord }).get('businessOwnerGroup')
            );
            Assert.areEqual('', service.createMetadataDraft(values, new List<SObject>()).get('businessOwnerUser'));
            Test.stopTest();
        }
    }

    /**
     * 所有者レコードがない場合は選択値を空にする
     */
    @IsTest
    static void testCreateOwnerChoice() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.areEqual('', service.createOwnerChoice(new List<SObject>()).get('value'));
            Test.stopTest();
        }
    }

    /**
     * CSV照合用の候補にユーザーとグループを含める
     */
    @IsTest
    static void testCreateChoices() {
        System.runAs(testAdminUser) {
            Test.startTest();
            User owner = createOwnerUser();
            Group groupRecord = createOwnerGroup();
            List<User> users = new List<User>{ owner };
            List<Group> groups = new List<Group>{ groupRecord };
            Assert.areEqual(2, csv.createChoices(users, groups).size());
            Test.stopTest();
        }
    }

    /**
     * JSON配列から所有者のユーザーIDを抽出
     */
    @IsTest
    static void testParseIds1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.areEqual(
                new Set<Id>{ testAdminUser.Id },
                csv.parseIds(JSON.serialize(new List<Id>{ testAdminUser.Id, testAdminUser.Id }))
            );
            Test.stopTest();
        }
    }

    /**
     * 要求に含まれる所有者IDを集約
     */
    @IsTest
    static void testCollectRequestedOwnerIds() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Map<String, Map<String, Object>> rows = new Map<String, Map<String, Object>>{
                'Name' => new Map<String, Object>{ 'BusinessOwnerId' => String.valueOf(testAdminUser.Id) }
            };
            List<Object> changes = new List<Object>{
                new Map<String, Object>{ 'draft' => new Map<String, Object>{ 'ownerId' => '' } }
            };
            Assert.areEqual(new Set<Id>{ testAdminUser.Id }, service.collectRequestedOwnerIds(rows, changes));
            Test.stopTest();
        }
    }

    /**
     * 既存の所有者を変更しない場合は無効なユーザーでも許可
     */
    @IsTest
    static void testValidateSelectedOwner1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            service.validateOwnerReference('', new List<SObject>());
            User owner = new User(Id = testAdminUser.Id, Username = 'owner@example.com', IsActive = false);
            service.validateSelectedOwner(
                String.valueOf(testAdminUser.Id),
                new List<SObject>{ owner },
                String.valueOf(testAdminUser.Id)
            );
            Assert.areEqual(testAdminUser.Id, owner.Id);
            Test.stopTest();
        }
    }

    /**
     * 異なる所有者 ID の照合拒否
     */
    @IsTest
    static void testValidateOwnerReference1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                service.validateOwnerReference(
                    String.valueOf(testAdminUser.Id),
                    new List<SObject>{
                        new User(
                            Id = Id.valueOf(
                                User.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() +
                                '000000000001'
                            ),
                            Username = 'other@example.com'
                        )
                    }
                );
                Assert.fail();
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('特定'));
            }
            Test.stopTest();
        }
    }

    /**
     * 無効ユーザーの新規指定を拒否
     */
    @IsTest
    static void testValidateSelectedOwner2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                service.validateSelectedOwner(
                    String.valueOf(testAdminUser.Id),
                    new List<SObject>{
                        new User(Id = testAdminUser.Id, Username = 'owner@example.com', IsActive = false)
                    },
                    ''
                );
                Assert.fail();
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('無効'));
            }
            Test.stopTest();
        }
    }

    /**
     * 所有者の表示名と API 識別子の区別
     */
    @IsTest
    static void testValidateOwnerReference2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                service.validateOwnerReference(
                    String.valueOf(testAdminUser.Id),
                    new List<SObject>{ new User(Id = testAdminUser.Id) }
                );
                Assert.fail();
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('識別子'));
            }
            Test.stopTest();
        }
    }

    /**
     * 解除値と候補の不整合を拒否
     */
    @IsTest
    static void testValidateOwnerReference3() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                service.validateOwnerReference('', new List<SObject>{ new User(Id = testAdminUser.Id) });
                Assert.fail();
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('未設定'));
            }
            Test.stopTest();
        }
    }

    /**
     * CSV所有者の種別を確認
     */
    @IsTest
    static void testParseIds2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                csv.parseIds('["001000000000001AAA"]');
                Assert.fail();
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('18桁'));
            }
            Test.stopTest();
        }
    }

    /**
     * CSV照合の上限を確認
     */
    @IsTest
    static void testParseIds3() {
        System.runAs(testAdminUser) {
            Test.startTest();
            ObjectExplorerOwnerService.CsvOwners limited = new ObjectExplorerOwnerService.CsvOwners(2);
            String ownerId = String.valueOf(testAdminUser.Id);
            Assert.areEqual(new Set<Id>{ testAdminUser.Id }, limited.parseIds(JSON.serialize(new List<String>{ ownerId, ownerId })));
            try {
                limited.parseIds(JSON.serialize(new List<String>{ ownerId, ownerId, ownerId }));
                Assert.fail();
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('2件'));
            }
            Test.stopTest();
        }
    }

    /**
     * 所有者の検索語の前後空白を除き、未指定は空文字にする
     */
    @IsTest
    static void testNormalizeSearchTerm() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 所有者候補の検索語の前後空白を除去
            String term = service.normalizeSearchTerm('  候補  ');

            Assert.areEqual('候補', term);

            // nullの所有者検索語を空文字へ変換
            term = service.normalizeSearchTerm(null);

            Assert.areEqual('', term);
            Test.stopTest();
        }
    }

    /**
     * 有効な所有者ユーザー
     * @return 有効な所有者ユーザー
     */
    private static User createOwnerUser() {
        User owner = new User();
        owner.Id = testAdminUser.Id;
        owner.LastName = 'Owner';
        owner.Username = 'owner@example.com';
        owner.IsActive = true;
        return owner;
    }

    /**
     * 所有者の候補となるグループ
     * @return 所有者の候補となるグループ
     */
    private static Group createOwnerGroup() {
        Group groupRecord = new Group();
        groupRecord.Id = Id.valueOf(
                Group.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'
            );
        groupRecord.Name = 'Owner Group';
        groupRecord.DeveloperName = 'OwnerGroup';
        return groupRecord;
    }
}