/**
 * Sandboxマスキングの対象オブジェクト
 */
@IsTest
public with sharing class SandboxMaskingObjectServiceTest {
    private static SandboxMaskingObjectService service = new SandboxMaskingObjectService(new SandboxMaskingSelector());

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 定義の照会は対象判定が必要になるまで開始しない
     */
    @IsTest
    static void testSandboxMaskingObjectService() {
        System.runAs(testAdminUser) {
            Test.startTest();
            SandboxMaskingObjectService objects = new SandboxMaskingObjectService(new SandboxMaskingSelector());
            Assert.areEqual(0, Limits.getQueries());
            Test.stopTest();
            Assert.isNotNull(objects);
        }
    }

    /** 組織の項目権限に依存せず、更新可能な定義と対象外の組み合わせを返す */
    private class FieldDefinitions implements SandboxMaskingObjectService.MetadataProvider {
        public Integer calls = 0;

        /**
         * 項目照合中の対象外の照会を検出
         * @return 呼び出し時はテストを失敗させる
         */
        public List<EntityDefinition> selectRecordObjectDefinitions() {
            Assert.fail();
            return new List<EntityDefinition>();
        }

        /**
         * 複数対象の候補に対する一括照合の再現
         * @param objectNames 判定対象のオブジェクト名
         * @param names Describeで確定しなかった項目名
         * @return 同名項目を含む照合結果
         */
        public List<EntityParticle> selectWritableFields(Set<String> objectNames, Set<String> names) {
            calls++;
            Assert.areEqual(new Set<String>{ 'Task', 'Contact' }, objectNames);
            Assert.areEqual(new Set<String>{ 'AccountId', 'CreatedDate' }, names);
            // Task側だけで要求された項目と、同じ名前を持つContact側の項目を返す
            return (List<EntityParticle>) JSON.deserialize(
                '[{"QualifiedApiName":"AccountId","EntityDefinition":{"QualifiedApiName":"Task"}},' +
                    '{"QualifiedApiName":"AccountId","EntityDefinition":{"QualifiedApiName":"Contact"}}]',
                List<EntityParticle>.class
            );
        }
    }

    /** 照合で確定した項目だけを元のオブジェクトの候補へ追加 */
    @IsTest
    static void testGetWritableFieldsByObject2() {
        System.runAs(testAdminUser) {
            FieldDefinitions provider = new FieldDefinitions();
            SandboxMaskingObjectService target = new SandboxMaskingObjectService(provider);
            Map<Schema.SObjectType, Set<String>> candidates = new Map<Schema.SObjectType, Set<String>>{
                Task.SObjectType => new Set<String>{ 'Description', 'AccountId' },
                Contact.SObjectType => new Set<String>{ 'LastName', 'CreatedDate' }
            };
            Test.startTest();
            Map<String, Set<String>> result = target.getWritableFieldsByObject(candidates);
            Test.stopTest();
            Assert.areEqual(1, provider.calls);
            Assert.areEqual(new Set<String>{ 'Description', 'AccountId' }, result.get('Task'));
            Assert.areEqual(new Set<String>{ 'LastName' }, result.get('Contact'));
        }
    }

    /**
     * 追加候補には商品を含め、既定対象とユーザーを除外
     */
    @IsTest
    static void testListAdditional() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<SandboxMaskingWrapper> options = service.listAdditional();
            Test.stopTest();
            Set<String> names = new Set<String>();
            for (SandboxMaskingWrapper option : options) {
                names.add(option.value);
            }
            Assert.isTrue(names.contains('Product2'));
            Assert.isFalse(names.contains('Account'));
            Assert.isFalse(names.contains('User'));
        }
    }

    /**
     * 既定対象と追加対象を解決し、ユーザーを拒否
     */
    @IsTest
    static void testDescribeTarget() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.areEqual(Account.SObjectType, service.describeTarget('Account').getSObjectType());
            Assert.areEqual(Product2.SObjectType, service.describeTarget('Product2').getSObjectType());
            try {
                service.describeTarget('User');
                Assert.fail();
            } catch (SandboxMaskingService.MaskingException e) {
                Assert.areEqual('選択したオブジェクトを更新できません。', e.getMessage());
            }
            Test.stopTest();
        }
    }

    /**
     * 自動採番、読み取り専用、未定義項目を除いて更新可能な項目を返す
     */
    @IsTest
    static void testGetWritableFieldNames() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Set<String> names = service.getWritableFieldNames(
                Case.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED),
                new Set<String>{ 'Subject', 'CaseNumber', 'CreatedDate', 'MissingFieldForMasking' }
            );
            Test.stopTest();
            Assert.areEqual(new Set<String>{ 'Subject' }, names);
        }
    }

    /**
     * Describeで確定した場合は照会せず、複数対象の未確定項目は一回で照合する
     */
    @IsTest
    static void testGetWritableFieldsByObject1() {
        System.runAs(testAdminUser) {
            Map<Schema.SObjectType, Set<String>> candidates = new Map<Schema.SObjectType, Set<String>>{
                Task.SObjectType => new Set<String>{ 'Description' },
                Contact.SObjectType => new Set<String>{ 'LastName' }
            };
            Test.startTest();
            Integer before = Limits.getQueries();
            Map<String, Set<String>> first = service.getWritableFieldsByObject(candidates);
            Assert.areEqual(before, Limits.getQueries());
            // Task.AccountId は参照専用。照会で返る Contact.AccountId は手動指定に含まれない
            candidates.get(Task.SObjectType).add('AccountId');
            candidates.get(Contact.SObjectType).add('CreatedDate');
            Map<String, Set<String>> second = service.getWritableFieldsByObject(candidates);
            Assert.areEqual(before + 1, Limits.getQueries());
            Test.stopTest();
            Assert.areEqual(new Set<String>{ 'LastName' }, first.get('Contact'));
            Assert.areEqual(new Set<String>{ 'Description' }, first.get('Task'));
            Assert.areEqual(first, second);
            Assert.areEqual(new Set<String>{ 'LastName', 'CreatedDate' }, candidates.get(Contact.SObjectType));
        }
    }
}