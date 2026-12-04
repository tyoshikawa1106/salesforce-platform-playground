/**
 * 資格情報管理の入力・状態検証と公開情報の選別
 */
@IsTest
private with sharing class ExternalClientAppManagerServiceTest {

    private static ValidationFailures failures = new ValidationFailures();
    private static ExternalClientAppManagerService service = new ExternalClientAppManagerService();
    private static ExternalClientAppManagerService.Stages stages = new ExternalClientAppManagerService.Stages();
    private static ExternalClientAppManagerService.View view = new ExternalClientAppManagerService.View();
    private static User testUser = new User(Id = UserInfo.getUserId());
    private static final String APP_ID = '0xI' + '0'.repeat(11) + '1';
    private static final String CONSUMER_ID = '888' + '0'.repeat(11) + '1';
    private static final String STAGE_ID = '0ug' + '0'.repeat(11) + '1';

    /**
     * 不正な操作・ID・確認値を処理前に拒否
     */
    @IsTest
    static void testRequireApplication1() {
        System.runAs(testUser) {
            Test.startTest();
            Assert.isTrue(failures.applicationError(new List<Object>(), new Map<String, String>{ 'appId' => '../secret' }).contains('形式'), 'ID形式を検証');
            Test.stopTest();
        }
    }

    /**
     * 不正な操作・ID・確認値を処理前に拒否
     */
    @IsTest
    static void testRequireRequest() {
        System.runAs(testUser) {
            Test.startTest();
            service.requireRequest(new Map<String, String>{ 'action' => 'apply', 'stageId' => STAGE_ID, 'stageState' => 'active' });
            for (Map<String, String> invalid : new List<Map<String, String>>{
                null, new Map<String, String>{ 'action' => 'deleteStage', 'stageId' => STAGE_ID },
                new Map<String, String>{ 'action' => 'apply', 'stageId' => STAGE_ID, 'stageState' => 'unknown' }
            }) {
                try {
                    service.requireRequest(invalid);
                    Assert.fail('不正値を拒否');
                }
                catch (ExternalClientAppManagerService.ValidationException e) {
                    Assert.isTrue(e.getMessage().contains('操作'), '欠落・不正値の理由を通知');
                }
            }
            Test.stopTest();
        }
    }

    @IsTest
    static void testRequireRetiredStage() {
        System.runAs(testUser) {
            Test.startTest();
            // 未適用だけを適用対象とし、適用後のID・状態・件数を照合
            Assert.isTrue(failures.retiredStageError(rows('rotated'), '0ug' + '0'.repeat(11) + '2').contains('変更'), '並行変更を案内');

            Assert.isTrue(failures.retiredStageError(new List<Object>(), STAGE_ID).contains('一意'), '適用結果の対象不明を案内');

            // 残存ステージを拒否し、生成・適用した同じIDと状態を確認
            List<Object> generatedAndRetiredStages = rows('rotated');
            ((Map<String, Object>) generatedAndRetiredStages[0]).put('id', '0ug' + '0'.repeat(11) + '2');
            generatedAndRetiredStages.addAll(rows('rotated'));
            stages.requireRetiredStage(generatedAndRetiredStages, STAGE_ID);
            Assert.areEqual(2, generatedAndRetiredStages.size(), '旧資格情報を保持');

            List<Object> duplicateStages = rows('active');
            duplicateStages.addAll(rows('active'));
            Assert.isTrue(failures.retiredStageError(duplicateStages, STAGE_ID).contains('一意'), '適用確認の重複を案内');
            Test.stopTest();
        }
    }

    /**
     * 未適用だけを適用対象とし、適用後のID・状態・件数を照合
     */
    @IsTest
    static void testRequireApplicable() {
        System.runAs(testUser) {
            Test.startTest();
            stages.requireApplicable(rows('active'), new Map<String, String>{ 'stageId' => STAGE_ID });

            try {
                stages.requireApplicable(rows('expired'), new Map<String, String>{ 'stageId' => STAGE_ID });
                Assert.fail('未適用以外を拒否');
            } catch (ExternalClientAppManagerService.ValidationException inapplicableStateError) {
                Assert.isTrue(inapplicableStateError.getMessage().contains('未適用'), '適用条件を案内');
            }
            Test.stopTest();
        }
    }

    /**
     * 未適用だけを適用対象とし、適用後のID・状態・件数を照合
     */
    @IsTest
    static void testRequireRotated() {
        System.runAs(testUser) {
            Test.startTest();
            for (Map<String, Object> response : new List<Map<String, Object>>{ null, new Map<String, Object>{ 'state' => 'active' }, new Map<String, Object>(), new Map<String, Object>{ 'state' => '   ' } }) {
                try {
                    stages.requireRotated(response);
                    Assert.fail('必須値の欠落を拒否');
                } catch (ExternalClientAppManagerService.ValidationException e) {
                    Assert.isTrue(e.getMessage().contains('適用'), '欠落を明示したエラーで拒否');
                }
            }
            Test.stopTest();
        }
    }

    /**
     * 残存ステージを拒否し、生成・適用した同じIDと状態を確認
     */
    @IsTest
    static void testRequireEmptyStages() {
        System.runAs(testUser) {
            Test.startTest();
            stages.requireEmptyStages(new List<Object>());

                try {
                    stages.requireEmptyStages(new List<Object>{ new Map<String, Object>{ 'state' => 'active' } });
                    Assert.fail('資格情報が残った生成を拒否');
                } catch (ExternalClientAppManagerService.ValidationException remainingStageError) {
                    Assert.isTrue(remainingStageError.getMessage().contains('手動で削除'), '手動整理を案内');
                }
            Test.stopTest();
        }
    }

    /**
     * 残存ステージを拒否し、生成・適用した同じIDと状態を確認
     */
    @IsTest
    static void testGeneratedStageId() {
        System.runAs(testUser) {
            Test.startTest();
            List<Object> generatedAndRetiredStages = rows('rotated');
            ((Map<String, Object>) generatedAndRetiredStages[0]).put('id', '0ug' + '0'.repeat(11) + '2');
            generatedAndRetiredStages.addAll(rows('ACTIVE'));
            Assert.areEqual(STAGE_ID, stages.generatedStageId(generatedAndRetiredStages), '今回の未適用だけを特定');

            Assert.isTrue(failures.generatedStageError(new List<Object>()).contains('一意'), '生成結果不明を案内');

            Assert.isTrue(failures.generatedStageError(rows('expired')).contains('状態'), '生成状態を検証');

            List<Object> duplicateStages = rows('active');
            duplicateStages.addAll(rows('active'));
            Assert.isTrue(failures.generatedStageError(duplicateStages).contains('一意'), '重複を案内');
            Test.stopTest();
        }
    }

    /**
     * 部分応答からも管理対象の公開属性だけを返し、一覧欠落は拒否
     */
    @IsTest
    static void testStages1() {
        System.runAs(testUser) {
            Test.startTest();
            List<Object> publishedStages = view.stages(
                new Map<String, Object>{
                    'stagedCredentials' => new List<Object>{
                        new Map<String, Object>{
                            'id' => STAGE_ID,
                            'state' => 'active',
                            'key' => 'PRIVATE',
                            'secret' => 'PRIVATE',
                            'expirationDate' => '2026-12-01T00:00:00Z'
                        }
                    }
                }
            );
            Assert.areEqual(1, publishedStages.size(), 'ステージの公開情報');
            Assert.areEqual(
                new Set<String>{ 'id', 'state', 'expirationDate' },
                ((Map<String, Object>) publishedStages[0]).keySet(),
                '許可項目だけを公開'
            );
            Assert.isFalse(JSON.serialize(publishedStages).contains('PRIVATE'), '鍵・秘密を返さない');

            List<Object> valid = view.stages(new Map<String, Object>{ 'stagedCredentials' => new List<Object>{ new Map<String, Object>{ 'id' => STAGE_ID, 'state' => 'active', 'expirationDate' => null } } });
            Assert.isNull(((Map<String, Object>)valid[0]).get('expirationDate'), '任意の期限なしを維持');
            Test.stopTest();
        }
    }

    /**
     * 部分応答からも管理対象の公開属性だけを返し、一覧欠落は拒否
     */
    @IsTest
    static void testApplications1() {
        System.runAs(testUser) {
            Test.startTest();
            List<Object> eligibleApplications = view.applications(
                new Map<String, Object>{
                    'done' => false,
                    'totalSize' => 201,
                    'records' => new List<Object>{
                        new Map<String, Object>{
                            'Id' => APP_ID,
                            'DeveloperName' => 'ExternalClientAppManager',
                            'DistributionState' => 'Local'
                        },
                        new Map<String, Object>{
                            'Id' => APP_ID,
                            'DeveloperName' => 'Package',
                            'DistributionState' => 'Packaged'
                        },
                        new Map<String, Object>{
                            'Id' => APP_ID,
                            'DeveloperName' => 'Target',
                            'MasterLabel' => '対象',
                            'DistributionState' => 'Local'
                        }
                    }
                }
            );
            Assert.areEqual(1, eligibleApplications.size(), '全体が200件を超える部分応答でも、取得済みの管理対象を返す');
            Assert.areEqual(
                'Target',
                ((Map<String, Object>) eligibleApplications[0]).get('name'),
                '管理用認証元を除外'
            );
            Test.stopTest();
        }
    }

    /**
     * 15桁と18桁の同一IDを許可し、不一致を拒否
     */
    @IsTest
    static void testRequireApplication2() {
        System.runAs(testUser) {
            List<Object> apps = new List<Object>{ new Map<String, Object>{ 'id' => APP_ID, 'name' => 'Target' } };
            Map<String, String> input = new Map<String, String>{
                'appId' => APP_ID,
                'confirmation' => 'Target',
                'confirmationId' => String.valueOf((Id) APP_ID)
            };
            Test.startTest();
            Assert.isNotNull(service.requireApplication(apps, input), '18桁の同じIDを許可');
            input.put('confirmationId', APP_ID);
            Assert.isNotNull(service.requireApplication(apps, input), '15桁の同じIDを許可');
            for (String invalidId : new List<String>{ '0xI' + '0'.repeat(11) + '2', '', '../secret' }) {
                input.put('confirmationId', invalidId);
                Assert.isTrue(
                        new Set<String>{
                                '識別子の形式が不正です。',
                                '選択したアプリと入力したIDが一致しません。IDを確認してください。'
                            }
                            .contains(failures.applicationError(apps, input)),
                        '不一致または不正IDの理由を案内'
                    );
            }

            List<Object> unmatchedApps = new List<Object>{ new Map<String, Object>{ 'id' => APP_ID, 'name' => 'Target' } };
            Map<String, String> unmatchedInput = new Map<String, String>{
                'appId' => APP_ID,
                'confirmationId' => APP_ID,
                'confirmation' => 'Other'
            };

            Assert.isTrue(failures.applicationError(unmatchedApps, unmatchedInput).contains('対象名'), '対象確認を案内');
            Test.stopTest();
        }
    }

    /**
     * 応答URLに依存せず対象IDから固定パスを構築
     */
    @IsTest
    static void testStagePath() {
        System.runAs(testUser) {
            Test.startTest();
            String path = service.stagePath(
                APP_ID,
                view.consumers(
                    new Map<String, Object>{
                        'consumers' => new List<Object>{
                            new Map<String, Object>{ 'id' => CONSUMER_ID, 'key' => 'PRIVATE' }
                        }
                    }
                )
            );
            Assert.areEqual(
                '/services/data/v68.0/apps/oauth/credentials/' + APP_ID + '/' + CONSUMER_ID + '/staged',
                path,
                'URL欠落時も識別子で構築'
            );

            Assert.isTrue(failures.stagePathError(APP_ID, new List<Object>()).contains('一意'), 'コンシューマー不明を案内');

            Assert.isTrue(failures.stagePathError(
                    APP_ID,
                    new List<Object>{
                        new Map<String, Object>{ 'id' => CONSUMER_ID },
                        new Map<String, Object>{ 'id' => CONSUMER_ID }
                    }
                ).contains('一意'), '候補の確認を案内');
            Test.stopTest();
        }
    }

    /**
     * アプリの状態に対応するテスト行
     * @param state 入力する状態
     * @return アプリの状態に対応するテスト行
     */
    private static List<Object> rows(String state) {
        return new List<Object>{ new Map<String, Object>{ 'id' => STAGE_ID, 'state' => state } };
    }

    /**
     * 権限の判定値と現在の公開入口を照合
     */
    @IsTest
    static void testRequireFeatureAccess() {
        System.runAs(testUser) {
            Test.startTest();
            service.requireFeatureAccess(true);
            try {
                service.requireFeatureAccess(false);
                Assert.fail('権限なしの判定を拒否');
            } catch (ExternalClientAppManagerService.ValidationException e) {
                Assert.isTrue(e.getMessage().contains('更新権限'), '必要な権限を案内');
            }
            Test.stopTest();
        }
    }

    /**
     * 権限の判定値と現在の公開入口を照合
     */
    @IsTest
    static void testRequireAccess() {
        System.runAs(testUser) {
            Boolean currentAccess = FeatureManagement.checkPermission('ManageExternalClientAppCredentials');
            Test.startTest();
            try {
                service.requireAccess();
                Assert.isTrue(currentAccess, '公開入口は実際の権限に従う');
            } catch (ExternalClientAppManagerService.ValidationException e) {
                Assert.isFalse(currentAccess, '権限がない場合だけ拒否');
            }
            Test.stopTest();
        }
    }

    /**
     * 画面で確認したステージと操作後の同一IDを検証
     */
    @IsTest
    static void testRequireOperationResult() {
        System.runAs(testUser) {
            Map<String, Object> row = new Map<String, Object>{ 'id' => STAGE_ID, 'state' => 'active' };
            List<Object> rows = new List<Object>{ row };
            Test.startTest();
            stages.requireOperationResult('generate', rows, STAGE_ID);
            try {
                stages.requireOperationResult('generate', rows, '0ug' + '0'.repeat(11) + '2');
                Assert.fail('別IDの生成結果を拒否');
            } catch (ExternalClientAppManagerService.ValidationException e) {
                Assert.isTrue(e.getMessage().contains('確認できません'), '同じIDの生成が必要');
            }
            row.put('state', 'rotated');
            stages.requireOperationResult('apply', rows, STAGE_ID);
            stages.requireOperationResult('deleteStage', new List<Object>(), STAGE_ID);
            Test.stopTest();
        }
    }

    /**
     * 画面で確認したステージと操作後の同一IDを検証
     */
    @IsTest
    static void testRequireStage() {
        System.runAs(testUser) {
            Map<String, Object> row = new Map<String, Object>{ 'id' => STAGE_ID, 'state' => 'active' };
            List<Object> rows = new List<Object>{ row };
            Map<String, String> input = new Map<String, String>{ 'action' => 'apply', 'stageId' => STAGE_ID, 'stageState' => 'active' };
            Test.startTest();
            stages.requireStage(rows, input);
            row.put('state', 'rotated');
            try {
                stages.requireStage(rows, input);
                Assert.fail('確認後に変化した状態を拒否');
            } catch (ExternalClientAppManagerService.ValidationException e) {
                Assert.isTrue(e.getMessage().contains('変更'), '再取得を案内');
            }
            Test.stopTest();
        }
    }

    /**
     * 画面で確認したステージと操作後の同一IDを検証
     */
    @IsTest
    static void testRequireDeleted() {
        System.runAs(testUser) {
            Test.startTest();
            List<Object> present = rows('active');
            try {
                stages.requireDeleted(present, STAGE_ID);
                Assert.fail('残っているステージを削除完了にしない');
            } catch (ExternalClientAppManagerService.ValidationException error) {
                Assert.isTrue(error.getMessage().contains('削除完了'), '再取得を案内');
            }
            Test.stopTest();
        }
    }

    /**
     * 不正なアプリ一覧の応答を拒否
     */
    @IsTest
    static void testApplications2() {
        System.runAs(testUser) {
            Test.startTest();
            for (Map<String, Object> invalid : failures.invalidResponses()) {
                try {
                    view.applications(invalid);
                    Assert.fail('不正な一覧を拒否');
                } catch (ExternalClientAppManagerService.ValidationException e) {
                    Assert.isTrue(e.getMessage().contains('API応答'), '欠落・不正値の理由を通知');
                }
            }
            Test.stopTest();
        }
    }

    /**
     * 不正なコンシューマー一覧の応答を拒否
     */
    @IsTest
    static void testConsumers() {
        System.runAs(testUser) {
            Test.startTest();
            for (Map<String, Object> invalid : failures.invalidResponses()) {
                try {
                    view.consumers(invalid);
                    Assert.fail('不正な一覧を拒否');
                } catch (ExternalClientAppManagerService.ValidationException e) {
                    Assert.isTrue(e.getMessage().contains('API応答'), '欠落・不正値の理由を通知');
                }
            }
            Test.stopTest();
        }
    }

    /**
     * 不正なステージ一覧の応答を拒否
     */
    @IsTest
    static void testStages2() {
        System.runAs(testUser) {
            Test.startTest();
            for (Map<String, Object> invalid : failures.invalidResponses()) {
                try {
                    view.stages(invalid);
                    Assert.fail('不正な一覧を拒否');
                } catch (ExternalClientAppManagerService.ValidationException e) {
                    Assert.isTrue(e.getMessage().contains('API応答'), '欠落・不正値の理由を通知');
                }
            }
            Test.stopTest();
        }
    }

    /**
     * ステージとアプリの検証で返された拒否理由
     */
    private class ValidationFailures {

        /**
         * 一覧の応答形式を検証する入力
         * @return 一覧の欠落、型の不一致、要素の欠落を表す応答
         */
        private List<Map<String, Object>> invalidResponses() {
            return new List<Map<String, Object>>{
                null,
                new Map<String, Object>{ 'records' => 'invalid', 'consumers' => 'invalid', 'stagedCredentials' => 'invalid' },
                new Map<String, Object>{ 'records' => new List<Object>{ null }, 'consumers' => new List<Object>{ null }, 'stagedCredentials' => new List<Object>{ null } },
                new Map<String, Object>{ 'records' => new List<Object>{ new Map<String, Object>() }, 'consumers' => new List<Object>{ new Map<String, Object>() }, 'stagedCredentials' => new List<Object>{ new Map<String, Object>{ 'id' => STAGE_ID, 'state' => '   ' } } }
            };
        }

        /**
         * 生成したステージの拒否理由
         * @param records 検証するステージ一覧
         * @return generatedStageId が返す検証エラーのメッセージ
         */
        private String generatedStageError(List<Object> records) {
            try {
                stages.generatedStageId(records);
                Assert.fail('不正な値を拒否');
            } catch (ExternalClientAppManagerService.ValidationException error) {
                return error.getMessage();
            }
            return null;
        }

        /**
         * 適用後のステージの拒否理由
         * @param records 検証するステージ一覧
         * @param stageId 選択したステージID
         * @return requireRetiredStage が返す検証エラーのメッセージ
         */
        private String retiredStageError(List<Object> records, String stageId) {
            try {
                stages.requireRetiredStage(records, stageId);
                Assert.fail('不正な値を拒否');
            } catch (ExternalClientAppManagerService.ValidationException error) {
                return error.getMessage();
            }
            return null;
        }

        /**
         * コンシューマーパスの拒否理由
         * @param appId 対象アプリID
         * @param consumers コンシューマー一覧
         * @return stagePath が返す検証エラーのメッセージ
         */
        private String stagePathError(String appId, List<Object> consumers) {
            try {
                service.stagePath(appId, consumers);
                Assert.fail('不正な値を拒否');
            } catch (ExternalClientAppManagerService.ValidationException error) {
                return error.getMessage();
            }
            return null;
        }

        /**
         * アプリ確認の拒否理由
         * @param apps 候補アプリ一覧
         * @param input 確認入力
         * @return requireApplication が返す検証エラーのメッセージ
         */
        private String applicationError(List<Object> apps, Map<String, String> input) {
            try {
                service.requireApplication(apps, input);
                Assert.fail('不正な値を拒否');
            } catch (ExternalClientAppManagerService.ValidationException error) {
                return error.getMessage();
            }
            return null;
        }
    }
}