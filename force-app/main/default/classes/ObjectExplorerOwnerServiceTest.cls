/**
 * オブジェクトエクスプローラー画面
 */
@IsTest
private with sharing class ObjectExplorerOwnerServiceTest {

    private static ObjectExplorerOwnerService service = new ObjectExplorerOwnerService();
    private static ObjectExplorerOwnerService.CsvOwners csv = new ObjectExplorerOwnerService.CsvOwners();

    private static User testUser = new User(Id = UserInfo.getUserId());

    /**
     * 候補・API参照値を同じ所有者IDへ対応
     */
    @IsTest
    static void testCreateOwnerIndex() {
        System.runAs(testUser) {
            Test.startTest();
            User owner = createOwnerUser();
            Group groupRecord = createOwnerGroup();
            List<User> users = new List<User>{ owner };
            List<Group> groups = new List<Group>{ groupRecord };
            Map<Id, SObject> index = service.createOwnerIndex(users, groups);
            Assert.areEqual(2, index.size(), 'ユーザーとグループをIDで保持');
            Test.stopTest();
        }
    }

    /**
     * 候補・API参照値を同じ所有者IDへ対応
     */
    @IsTest
    static void testSelectCachedOwner() {
        System.runAs(testUser) {
            Test.startTest();
            User owner = createOwnerUser();
            Group groupRecord = createOwnerGroup();
            List<User> users = new List<User>{ owner };
            List<Group> groups = new List<Group>{ groupRecord };
            Map<Id, SObject> index = service.createOwnerIndex(users, groups);
            Assert.areEqual(
                testUser.Id,
                service.selectCachedOwner(String.valueOf(testUser.Id), index)[0].Id,
                '同じIDを選択'
            );
            Assert.isTrue(service.selectCachedOwner('', index).isEmpty(), '未設定を補完しない');
            Test.stopTest();
        }
    }

    /**
     * 候補・API参照値を同じ所有者IDへ対応
     */
    @IsTest
    static void testCreateOwnerChoices() {
        System.runAs(testUser) {
            Test.startTest();
            User owner = createOwnerUser();
            Group groupRecord = createOwnerGroup();
            List<User> users = new List<User>{ owner };
            List<Group> groups = new List<Group>{ groupRecord };
            Assert.areEqual(2, service.createOwnerChoices(users, groups).size(), '両種の候補を生成');
            Test.stopTest();
        }
    }

    /**
     * 候補・API参照値を同じ所有者IDへ対応
     */
    @IsTest
    static void testCreateOwnerLabels() {
        System.runAs(testUser) {
            Test.startTest();
            User owner = createOwnerUser();
            Group groupRecord = createOwnerGroup();
            List<User> users = new List<User>{ owner };
            List<Group> groups = new List<Group>{ groupRecord };
            Assert.areEqual(
                'Owner Group',
                service.createOwnerLabels(users, groups).get(groupRecord.Id),
                'グループ名を同じIDに対応'
            );
            Test.stopTest();
        }
    }

    /**
     * 候補・API参照値を同じ所有者IDへ対応
     */
    @IsTest
    static void testCreateMetadataDraft() {
        System.runAs(testUser) {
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
                service.createMetadataDraft(values, new List<SObject>{ owner }).get('businessOwnerUser'),
                'ユーザー識別子を採用'
            );
            Assert.areEqual(
                'OwnerGroup',
                service.createMetadataDraft(values, new List<SObject>{ groupRecord }).get('businessOwnerGroup'),
                'グループ識別子を採用'
            );
            Assert.areEqual(
                '',
                service.createMetadataDraft(values, new List<SObject>()).get('businessOwnerUser'),
                '明示解除を保持'
            );
            Test.stopTest();
        }
    }

    /**
     * 候補・API参照値を同じ所有者IDへ対応
     */
    @IsTest
    static void testCreateOwnerChoice() {
        System.runAs(testUser) {
            Test.startTest();
            Assert.areEqual('', service.createOwnerChoice(new List<SObject>()).get('value'), '未設定は空ID');
            Test.stopTest();
        }
    }

    /**
     * 候補・API参照値を同じ所有者IDへ対応
     */
    @IsTest
    static void testCreateChoices() {
        System.runAs(testUser) {
            Test.startTest();
            User owner = createOwnerUser();
            Group groupRecord = createOwnerGroup();
            List<User> users = new List<User>{ owner };
            List<Group> groups = new List<Group>{ groupRecord };
            Assert.areEqual(2, csv.createChoices(users, groups).size(), 'CSVも同じIDの候補');
            Test.stopTest();
        }
    }

    /**
     * 候補・API参照値を同じ所有者IDへ対応
     */
    @IsTest
    static void testParseIds1() {
        System.runAs(testUser) {
            Test.startTest();
            Assert.areEqual(
                new Set<Id>{ testUser.Id },
                csv.parseIds(JSON.serialize(new List<Id>{ testUser.Id, testUser.Id })),
                'IDを重複排除'
            );
            Test.stopTest();
        }
    }

    /**
     * 所有者集約と無効な現在値の保持
     */
    @IsTest
    static void testCollectRequestedOwnerIds() {
        System.runAs(testUser) {
            Test.startTest();
            Map<String, Map<String, Object>> rows = new Map<String, Map<String, Object>>{
                'Name' => new Map<String, Object>{ 'BusinessOwnerId' => String.valueOf(testUser.Id) }
            };
            List<Object> changes = new List<Object>{
                new Map<String, Object>{ 'draft' => new Map<String, Object>{ 'ownerId' => '' } }
            };
            Assert.areEqual(
                new Set<Id>{ testUser.Id },
                service.collectRequestedOwnerIds(rows, changes),
                '現在値と明示解除を区別'
            );
            Test.stopTest();
        }
    }

    /**
     * 所有者集約と無効な現在値の保持
     */
    @IsTest
    static void testValidateSelectedOwner1() {
        System.runAs(testUser) {
            Test.startTest();
            service.validateOwnerReference('', new List<SObject>());
            User owner = new User(Id = testUser.Id, Username = 'owner@example.com', IsActive = false);
            service.validateSelectedOwner(
                String.valueOf(testUser.Id),
                new List<SObject>{ owner },
                String.valueOf(testUser.Id)
            );
            Assert.areEqual(testUser.Id, owner.Id, '現在の無効所有者は保持可能');
            Test.stopTest();
        }
    }

    /**
     * 異なる所有者 ID の照合拒否
     */
    @IsTest
    static void testValidateOwnerReference1() {

        System.runAs(testUser) {
            Test.startTest();
            try {
                service.validateOwnerReference(
                    String.valueOf(testUser.Id),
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
                Assert.fail('別IDを拒否');
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('特定'), 'ID不一致を通知');
            }
            Test.stopTest();
        }
    }

    /**
     * 無効ユーザーの新規指定を拒否
     */
    @IsTest
    static void testValidateSelectedOwner2() {

        System.runAs(testUser) {
            Test.startTest();
            try {
                service.validateSelectedOwner(
                    String.valueOf(testUser.Id),
                    new List<SObject>{
                        new User(Id = testUser.Id, Username = 'owner@example.com', IsActive = false)
                    },
                    ''
                );
                Assert.fail('新規の無効ユーザーを拒否');
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('無効'), '無効を通知');
            }
            Test.stopTest();
        }
    }

    /**
     * 所有者の表示名と API 識別子の区別
     */
    @IsTest
    static void testValidateOwnerReference2() {

        System.runAs(testUser) {
            Test.startTest();
            try {
                service.validateOwnerReference(
                    String.valueOf(testUser.Id),
                    new List<SObject>{ new User(Id = testUser.Id) }
                );
                Assert.fail('識別子なしを拒否');
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('識別子'), '識別子不足を通知');
            }
            Test.stopTest();
        }
    }

    /**
     * 解除値と候補の不整合を拒否
     */
    @IsTest
    static void testValidateOwnerReference3() {

        System.runAs(testUser) {
            Test.startTest();
            try {
                service.validateOwnerReference('', new List<SObject>{ new User(Id = testUser.Id) });
                Assert.fail('解除に別レコードを対応させない');
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('未設定'), '不整合を通知');
            }
            Test.stopTest();
        }
    }

    /**
     * CSV所有者の種別を確認
     */
    @IsTest
    static void testParseIds2() {

        System.runAs(testUser) {
            Test.startTest();
            try {
                csv.parseIds('["001000000000001AAA"]');
                Assert.fail('ユーザー以外のIDを拒否');
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('18桁'), '種別を検証');
            }
            Test.stopTest();
        }
    }

    /**
     * CSV照合の上限を確認
     */
    @IsTest
    static void testParseIds3() {

        System.runAs(testUser) {
            Test.startTest();
            ObjectExplorerOwnerService.CsvOwners limited = new ObjectExplorerOwnerService.CsvOwners(2);
            String ownerId = String.valueOf(testUser.Id);
            Assert.areEqual(new Set<Id>{ testUser.Id }, limited.parseIds(JSON.serialize(new List<String>{ ownerId, ownerId })), '上限ちょうどを受け付け重複排除');
            try {
                limited.parseIds(JSON.serialize(new List<String>{ ownerId, ownerId, ownerId }));
                Assert.fail('件数上限を検証');
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('2件'), '上限を通知');
            }
            Test.stopTest();
        }
    }

    @IsTest
    static void testNormalizeSearchTerm() {
        System.runAs(testUser) {
            Test.startTest();
            // 所有者候補の検索語の前後空白を除去
            String term = service.normalizeSearchTerm('  候補  ');

            Assert.areEqual('候補', term, '検索語の意味を保ち前後空白だけを除く');

            // nullの所有者検索語を空文字へ変換
            term = service.normalizeSearchTerm(null);

            Assert.areEqual('', term, '未指定を空文字へ統一');
            Test.stopTest();
        }
    }

    /**
     * 有効な所有者ユーザー
     * @return 有効な所有者ユーザー
     */
    private static User createOwnerUser() {
        User owner = new User(
            Id = testUser.Id,
            LastName = 'Owner',
            Username = 'owner@example.com',
            IsActive = true
        );
        return owner;
    }

    /**
     * 所有者の候補となるグループ
     * @return 所有者の候補となるグループ
     */
    private static Group createOwnerGroup() {
        Group groupRecord = new Group(
            Id = Id.valueOf(
                Group.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'
            ),
            Name = 'Owner Group',
            DeveloperName = 'OwnerGroup'
        );
        return groupRecord;
    }
}