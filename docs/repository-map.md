# リポジトリマップ

## ルート

| パス                  | 用途                                                                                     |
| --------------------- | ---------------------------------------------------------------------------------------- |
| `.agents/`            | Git管理する外部AIエージェントSkillsを格納する。                                          |
| `.cline/`             | Cline向けのSalesforceスキルの参照手順を管理する。                                        |
| `.clinerules/`        | Cline固有のルールを管理する。                                                            |
| `.gemini/`            | Gemini CLIの設定を管理する。                                                             |
| `.github/`            | GitHub Actions、Issue、PR、Dependabot、Releaseの設定を管理する。                         |
| `.husky/`             | Git hookを管理する。                                                                     |
| `.vscode/`            | VS Codeの推奨拡張機能、debug、workspace設定を管理する。                                  |
| `config/`             | Scratch Org とCode Analyzerの補助設定を管理する。                                        |
| `docs/`               | セットアップ、開発ルール、組織操作、仕様を管理する。                                     |
| `export-out/`         | Salesforce CLIのexport結果をローカルに出力する。                                         |
| `force-app/`          | Salesforce メタデータとLWCテスト支援コードを管理する。                                   |
| `logs/`               | Apex、Code Analyzer、Bulk APIのローカル出力先を管理する。                                |
| `manifest/`           | メタデータのretrieve、Scratch Org 再現、削除scopeを管理する。                            |
| `packages/`           | Admin Toolkit の配布用 ZIP を管理する。                                                  |
| `scripts/`            | 文書検証、メタデータ操作、Scratch Org、テストデータを支援する。                          |
| `.clineignore`        | Clineの自動読み込みの除外パターンを定義する。                                            |
| `.forceignore`        | Salesforce source操作で無視するファイルを定義する。                                      |
| `.gitattributes`      | Gitで共有するテキストファイルの改行コードを定義する。                                    |
| `.gitignore`          | Git管理から除外するローカル状態、生成物、秘密情報系ファイルを定義する。                  |
| `.node-version`       | ローカル開発用の Node.js のバージョンを指定する。CI は各 workflow で許容範囲を指定する。 |
| `.prettierignore`     | Prettierの整形対象から生成物やretrieve後のメタデータを除外する。                         |
| `.prettierrc`         | Prettierの整形ルールとpluginを定義する。                                                 |
| `AGENTS.md`           | AIエージェントが常に守るリポジトリ運用ルールを定義する。                                 |
| `CLAUDE.md`           | Claude Codeで`AGENTS.md`を読み込む。                                                     |
| `README.md`           | プロジェクト概要、セットアップ、主要コマンドへの入口を示す。                             |
| `code-analyzer.yml`   | Salesforce Code Analyzerのengineとruleを定義する。                                       |
| `eslint.config.js`    | Aura、LWC、Jest、Node.jsスクリプト向けのESLint設定を定義する。                           |
| `jest-sa11y-setup.js` | LWC Jestにアクセシビリティmatcherを登録する。                                            |
| `jest.config.js`      | LWC Jestのmock、coverage、setup fileを定義する。                                         |
| `package-lock.json`   | npm依存関係の解決結果を固定する。                                                        |
| `package.json`        | npm script、依存関係、lint-stagedを定義する。                                            |
| `sfdx-project.json`   | Salesforce DXのpackage directory、API version、login URLを定義する。                     |
| `skills-lock.json`    | 外部AIエージェントSkillsの取得元と内容の識別情報を管理する。                             |

---

## AIエージェント・エディタ

| パス                                       | 用途                                                          |
| ------------------------------------------ | ------------------------------------------------------------- |
| `.cline/skills/`                           | Clineから利用するskill routerを格納する。                     |
| `.agents/skills/`                          | `forcedotcom/sf-skills`由来のSkills本体を管理する。           |
| `.cline/skills/salesforce-skills/SKILL.md` | Git管理された`.agents/skills/`を参照するようClineへ案内する。 |
| `.clinerules/repository.md`                | Clineの除外対象の扱いとスキルの参照手順を示す。               |
| `.gemini/settings.json`                    | Gemini CLIが読み込むcontext fileを定義する。                  |
| `.husky/pre-commit`                        | commit前に`npm run precommit`を実行する。                     |
| `.vscode/extensions.json`                  | VS Codeの推奨拡張機能を定義する。                             |
| `.vscode/launch.json`                      | Apex Replay Debuggerなどのdebug設定を定義する。               |
| `.vscode/settings.json`                    | VS Codeのworkspace設定を定義する。                            |

---

## GitHub

| パス                                        | 用途                                                                                                      |
| ------------------------------------------- | --------------------------------------------------------------------------------------------------------- |
| `.github/ISSUE_TEMPLATE/`                   | IssueフォームとIssue作成画面の設定を格納する。                                                            |
| `.github/ISSUE_TEMPLATE/01_improvement.yml` | 改善Issueの入力項目と初期ラベルを定義する。                                                               |
| `.github/ISSUE_TEMPLATE/02_bug_report.yml`  | 不具合Issueの入力項目と初期ラベルを定義する。                                                             |
| `.github/ISSUE_TEMPLATE/config.yml`         | Issueテンプレート全体の挙動を定義する。                                                                   |
| `.github/workflows/`                        | GitHub Actions workflowを格納する。                                                                       |
| `.github/workflows/ci.yml`                  | 定期・手動品質チェックと障害検知Issue管理を定義する。                                                     |
| `.github/workflows/code-analyzer.yml`       | main 向け PR で Salesforce Code Analyzer を実行                                                           |
| `.github/workflows/agent-skills.yml`        | [Agent Skills の更新確認](development/agent-skills-maintenance.md)。差分があれば Issue と下書き PR を作成 |
| `.github/copilot-instructions.md`           | GitHub Copilotにリポジトリルールの参照順を示す。                                                          |
| `.github/dependabot.yml`                    | npm依存とGitHub Actionsの定期更新を定義する。                                                             |
| `.github/pull_request_template.md`          | PR本文のIssue、変更内容、確認結果、レビュー観点を定義する。                                               |
| `.github/release.yml`                       | GitHub Releaseの自動生成カテゴリを定義する。                                                              |

---

## config

| パス                                   | 用途                                                       |
| -------------------------------------- | ---------------------------------------------------------- |
| `config/code-analyzer/`                | Code Analyzerの追加設定を格納する。                        |
| `config/code-analyzer/pmd-ruleset.xml` | ApexDocとTrigger構造を検査するカスタムPMD ruleを定義する。 |
| `config/project-scratch-def.json`      | Scratch Org のedition、feature、settingを定義する。        |

---

## docs

| パス                     | 用途                                                                           |
| ------------------------ | ------------------------------------------------------------------------------ |
| `docs/deployment/`       | Salesforce組織のvalidate、deploy、retrieve、削除、Scratch Org 手順を管理する。 |
| `docs/development/`      | 開発、GitHub、メタデータ、Apex、文書の運用ルールを管理する。                   |
| `docs/setup/`            | 開発環境を初めて準備するときの手順を管理する。                                 |
| `docs/specifications/`   | 独自開発機能の現行仕様を管理する。                                             |
| `docs/_config.yml`       | GitHub PagesのJekyll設定を定義する。                                           |
| `docs/index.md`          | ドキュメント全体の索引を提供する。                                             |
| `docs/repository-map.md` | リポジトリのフォルダとファイルの用途をまとめる。                               |
| `docs/*/index.md`        | 各docsカテゴリの索引を提供する。                                               |

---

## ローカル出力先

| パス                                           | 用途                                      |
| ---------------------------------------------- | ----------------------------------------- |
| `export-out/export-out-guide.md`               | `export-out/`の利用方法を示す。           |
| `logs/apex/`                                   | Apex debug logのローカル出力先。          |
| `logs/apex/apex-log-guide.md`                  | Apex debug logの出力方法を示す。          |
| `logs/code-analyzer/`                          | Code Analyzer結果のローカル出力先。       |
| `logs/code-analyzer/code-analyzer-guide.md`    | Code Analyzer結果の出力方法を示す。       |
| `logs/data-bulk-results/`                      | Bulk API 2.0 ingest結果のローカル出力先。 |
| `logs/data-bulk-results/bulk-results-guide.md` | Bulk API結果の出力方法を示す。            |

---

## force-app

### パッケージ構成

| パス                      | 用途                                             |
| ------------------------- | ------------------------------------------------ |
| `force-app/main/`         | Salesforceへ反映するsource packageを格納する。   |
| `force-app/main/default/` | メタデータ型ごとのSalesforce sourceを格納する。  |
| `force-app/test/`         | LWC Jestで共有するmockとtest utilityを格納する。 |

### main/defaultのmetadataフォルダ

| パス                                                       | 用途                                                   |
| ---------------------------------------------------------- | ------------------------------------------------------ |
| `force-app/main/default/apexEmailNotifications/`           | Apex例外メールの通知設定を管理する。                   |
| `force-app/main/default/appMenus/`                         | App Launcherとモバイルのアプリメニューを管理する。     |
| `force-app/main/default/applications/`                     | Lightningアプリと標準アプリの定義を管理する。          |
| `force-app/main/default/assignmentRules/`                  | LeadとCaseの割り当てルールを管理する。                 |
| `force-app/main/default/autoResponseRules/`                | LeadとCaseの自動返信ルールを管理する。                 |
| `force-app/main/default/classes/`                          | Apex classを管理する。                                 |
| `force-app/main/default/cleanDataServices/`                | データクレンジングサービスの設定を管理する。           |
| `force-app/main/default/communities/`                      | Experience CloudのCommunity設定を管理する。            |
| `force-app/main/default/duplicateRules/`                   | 重複ルールを管理する。                                 |
| `force-app/main/default/email/`                            | メールテンプレートを管理する。                         |
| `force-app/main/default/entitlementProcesses/`             | Entitlement Processを管理する。                        |
| `force-app/main/default/escalationRules/`                  | Caseのエスカレーションルールを管理する。               |
| `force-app/main/default/externalClientApps/`               | External Client Appの定義を管理する。                  |
| `force-app/main/default/externalCredentials/`              | 外部ログイン情報とプリンシパルを管理する。             |
| `force-app/main/default/extlClntAppGlobalOauthSets/`       | External Client Appのglobal OAuth設定を管理する。      |
| `force-app/main/default/extlClntAppOauthPolicies/`         | External Client AppのOAuth policyを管理する。          |
| `force-app/main/default/extlClntAppOauthSecuritySettings/` | External Client AppのOAuth security設定を管理する。    |
| `force-app/main/default/extlClntAppOauthSettings/`         | External Client AppのOAuth設定を管理する。             |
| `force-app/main/default/extlClntAppPolicies/`              | External Client Appのpolicyを管理する。                |
| `force-app/main/default/flexipages/`                       | Lightning Record Page、Home Page、App Pageを管理する。 |
| `force-app/main/default/flowDefinitions/`                  | Flowの有効version情報を管理する。                      |
| `force-app/main/default/flows/`                            | Flowの処理定義を管理する。                             |
| `force-app/main/default/homePageLayouts/`                  | Salesforce ClassicのHome Page Layoutを管理する。       |
| `force-app/main/default/iframeWhiteListUrlSettings/`       | iframeで許可するURL設定を管理する。                    |
| `force-app/main/default/layouts/`                          | ObjectのPage Layoutを管理する。                        |
| `force-app/main/default/lwc/`                              | Lightning Web Componentsを管理する。                   |
| `force-app/main/default/managedContentTypes/`              | Salesforce CMSのcontent typeを管理する。               |
| `force-app/main/default/matchingRules/`                    | 重複判定に使用するmatching ruleを管理する。            |
| `force-app/main/default/milestoneTypes/`                   | Entitlement Managementのmilestone typeを管理する。     |
| `force-app/main/default/notificationTypeConfig/`           | Salesforce通知typeの有効化設定を管理する。             |
| `force-app/main/default/objects/`                          | Object、Field、Record Typeなどのメタデータを管理する。 |
| `force-app/main/default/objectTranslations/`               | ObjectとFieldの翻訳メタデータを管理する。              |
| `force-app/main/default/pages/`                            | Visualforce Pageを管理する。                           |
| `force-app/main/default/permissionsetgroups/`              | Permission Set Groupを管理する。                       |
| `force-app/main/default/permissionsets/`                   | Permission Setを管理する。                             |
| `force-app/main/default/profilePasswordPolicies/`          | Profileごとのpassword policyを管理する。               |
| `force-app/main/default/profileSessionSettings/`           | Profileごとのsession設定を管理する。                   |
| `force-app/main/default/profiles/`                         | Profileと権限設定を管理する。                          |
| `force-app/main/default/quickActions/`                     | Global ActionとObject Actionを管理する。               |
| `force-app/main/default/remoteSiteSettings/`               | Apex用リモートサイト設定（Git管理外）。                |
| `force-app/main/default/reportTypes/`                      | Custom Report Typeを管理する。                         |
| `force-app/main/default/roles/`                            | Role hierarchyを管理する。                             |
| `force-app/main/default/samlssoconfigs/`                   | SAML Single Sign-On設定を管理する。                    |
| `force-app/main/default/settings/`                         | Salesforce組織機能の有効化設定を管理する。             |
| `force-app/main/default/sharingRules/`                     | Owner-basedとcriteria-basedのsharing ruleを管理する。  |
| `force-app/main/default/standardValueSets/`                | 標準選択リストの値セットを管理する。                   |
| `force-app/main/default/tabs/`                             | カスタムタブを管理する。                               |
| `force-app/main/default/topicsForObjects/`                 | Objectで利用できるTopic設定を管理する。                |
| `force-app/main/default/transactionSecurityPolicies/`      | Transaction Security Policyを管理する。                |
| `force-app/main/default/translations/`                     | Custom Labelやメタデータの翻訳を管理する。             |
| `force-app/main/default/triggers/`                         | Apex Triggerを管理する。                               |
| `force-app/main/default/workflows/`                        | Workflow Rule、Field Updateなどを管理する。            |

### テスト支援

| パス                                                | 用途                                                    |
| --------------------------------------------------- | ------------------------------------------------------- |
| `force-app/test/jest-mocks/`                        | LWC Jestで共有するmodule mockを格納する。               |
| `force-app/test/jest-mocks/lightning/`              | `lightning/*` moduleのmockを格納する。                  |
| `force-app/test/jest-mocks/lightning/*.js`          | Lightning Data Service関連のJest mockを提供する。       |
| `force-app/test/jest-utils/`                        | LWC Jestで共有するtest utilityを格納する。              |
| `force-app/test/jest-utils/objectRecordSearch/`     | `objectRecordSearch`向けのmockとtest helperを格納する。 |
| `force-app/test/jest-utils/objectRecordSearch/*.js` | Apex mockとtest helperを提供する。                      |

---

## manifest

| パス                                                    | 用途                                                                                   |
| ------------------------------------------------------- | -------------------------------------------------------------------------------------- |
| `manifest/destructiveChanges.xml`                       | Salesforce組織から削除するメタデータを定義する。                                       |
| `manifest/destructivePackage.xml`                       | destructive deployに必要な通常manifestを定義する。                                     |
| `manifest/package.xml`                                  | Apex、Aura、LWC、静的リソース、Flowを手動取得するscopeを定義する。                     |
| `manifest/rebuild-scratch-org.xml`                      | Scratch Org 作成後に初期反映するメタデータを定義する。                                 |
| `manifest/rebuild-scratch-org-external-client-apps.xml` | Scratch Org に外部クライアントアプリ、認証設定、指定ログイン情報、関連権限を反映する。 |
| `manifest/retrieve-*.xml`                               | 取得対象メタデータ型の全体catalogと、責務別に分割したretrieve scopeを定義する。        |

---

## scripts

| パス                                                     | 用途                                                                        |
| -------------------------------------------------------- | --------------------------------------------------------------------------- |
| `scripts/apex/`                                          | ローカルから実行するanonymous Apexを格納する。                              |
| `scripts/apex/batch/`                                    | Sandbox・Scratch Org での未完了 ToDo 削除バッチの手動実行と日次登録         |
| `scripts/apex/test-data/`                                | 合成テストデータの作成処理を格納する。                                      |
| `scripts/apex/test-data/seed-standard-preamble.apexpart` | 標準Object seedに実行時合成する共通変数と関数の断片を定義する。             |
| `scripts/apex/test-data/seed-standard-*.apexpart`        | 標準Object seedに実行時合成するobject固有処理の断片を定義する。             |
| `scripts/apex/test-data/*.apex`                          | 標準Objectと対象機能の合成テストデータを操作する。                          |
| `scripts/ci/`                                            | 定期品質チェックの障害検知Issue管理scriptとNode.js testを格納する。         |
| `scripts/ci/report-quality-check.js`                     | チェック失敗時のIssue作成・更新と復旧時のクローズを実行する。               |
| `scripts/document-checker/`                              | Markdownの検証scriptを格納する。                                            |
| `scripts/document-checker/document-checker.js`           | Markdown構造、索引、内部リンクを検証する。                                  |
| `scripts/document-checker/internal/`                     | docs検証scriptから読み込む内部処理を格納する。                              |
| `scripts/document-checker/internal/validate-markdown.js` | 単一Markdownの構造、ファイル名、危険なコマンド例を検証する。                |
| `scripts/document-checker/internal/validate-docs.js`     | 文書間リンクとdocs索引からの到達性を検証する。                              |
| `scripts/document-checker/internal/markdown-files.js`    | 検証対象のMarkdownファイルを列挙する。                                      |
| `scripts/document-checker/test/`                         | docs検証scriptのNode.js testを格納する。                                    |
| `scripts/document-checker/test/*.node.js`                | docs検証scriptの振る舞いを確認する。                                        |
| `scripts/metadata/`                                      | Salesforce メタデータ操作scriptを格納する。                                 |
| `scripts/common/`                                        | 複数領域のscriptから読み込む共通処理を格納する。                            |
| `scripts/common/approval.js`                             | ターミナルの確認入力作成と承認判定を共通化する。                            |
| `scripts/common/run-command.js`                          | macOSとWindowsから外部CLIを実行する共通処理を提供する。                     |
| `scripts/common/target-org.js`                           | 対象組織を認証済み組織一覧と照合し、安全確認用の情報と種別を返す。          |
| `scripts/common/test/`                                   | scripts全体で共有する処理のNode.js testを格納する。                         |
| `scripts/common/test/*.node.js`                          | 承認判定、外部CLI実行、対象組織判定の振る舞いを確認する。                   |
| `scripts/metadata/destructive/`                          | メタデータ削除scriptを格納する。                                            |
| `scripts/metadata/destructive/destructive.js`            | 接続組織を確認し、dry-run成功後にメタデータを削除する。                     |
| `scripts/metadata/destructive/internal/deploy-runner.js` | deployを監視し、実行方法別にjob完了結果を検証する。                         |
| `scripts/metadata/destructive/test/`                     | メタデータ削除scriptとdeploy監視処理のNode.js testを格納する。              |
| `scripts/metadata/retrieve/`                             | メタデータ retrieve scriptを格納する。                                      |
| `scripts/metadata/retrieve/retrieve.js`                  | 責務別manifestを順に使用してメタデータを取得する。                          |
| `scripts/org-tests/`                                     | 接続組織の Apex テストと Flow テストを実行するscriptを格納する。            |
| `scripts/org-tests/run-apex-tests.js`                    | 接続先を確認してローカル Apex テストを全件開始する。                        |
| `scripts/org-tests/run-flow-tests.js`                    | 接続先を確認してローカル Flow テストを全件開始する。                        |
| `scripts/org-tests/internal/`                            | 組織テストの非同期開始、進捗監視、結果取得処理を格納する。                  |
| `scripts/org-tests/internal/run-org-test.js`             | ApexとFlowに共通する接続先確認とテスト開始処理を提供する。                  |
| `scripts/org-tests/internal/test-progress.js`            | 組織テストの進捗取得、終了判定、表示処理を提供する。                        |
| `scripts/org-tests/internal/test-runner.js`              | Apex テストと Flow テストの開始、監視、結果取得を共通化する。               |
| `scripts/org-tests/test/`                                | 組織テスト実行scriptのNode.js testを格納する。                              |
| `scripts/scratch-org/`                                   | Scratch Org の作成、初期化、削除処理を格納する。                            |
| `scripts/scratch-org/setup.js`                           | Scratch Org 作成からメタデータ反映、権限、データ投入までを実行する。        |
| `scripts/scratch-org/delete.js`                          | `--alias`で指定された Scratch Org を削除する。                              |
| `scripts/scratch-org/scratch-org.json`                   | Scratch Org scriptのalias、期間、manifest、Permission Set、waitを定義する。 |
| `scripts/scratch-org/internal/`                          | Scratch Org scriptから読み込む共通処理を格納する。                          |
| `scripts/scratch-org/steps/`                             | setupから子プロセスとして実行する各手順を格納する。                         |
| `scripts/scratch-org/steps/deploy.js`                    | Scratch Org 初期メタデータをRunLocalTests付きで反映する。                   |
| `scripts/scratch-org/test/`                              | Scratch Org scriptのNode.js testを格納する。                                |
| `scripts/scratch-org/test/*.node.js`                     | Scratch Org scriptのcommand生成と実行制御を確認する。                       |
| `scripts/setup/`                                         | テストデータ投入のplanと実行scriptを格納する。                              |
| `scripts/setup/plans/`                                   | テストデータ投入の実行計画を格納する。                                      |
| `scripts/setup/plans/import-test-data-plan.json`         | anonymous Apexの実行順序と反復回数を定義する。                              |
| `scripts/setup/import-test-data.js`                      | import planに従って合成テストデータを投入する。                             |
| `scripts/setup/internal/`                                | テストデータ投入scriptから読み込む内部処理を格納する。                      |
| `scripts/setup/internal/import-test-data-core.js`        | import plan、CLI引数、Apex合成の検証可能なcoreを提供する。                  |
| `scripts/setup/internal/import-test-data-runner.js`      | 準備済みentryのCLI実行、表示、一時ファイルの後始末を提供する。              |
| `scripts/record-export/`                                 | 最新レコードの縦型・横型CSV出力入口、共通処理、Node.js testを格納する。     |
| `scripts/soql/`                                          | 調査とテストデータ確認に使用するSOQLを格納する。                            |
| `scripts/soql/object-queries/`                           | Object別の調査用SOQLを格納する。                                            |
| `scripts/soql/object-queries/**/*.soql`                  | Account、Case、Opportunityの調査queryを提供する。                           |
| `scripts/soql/test-data-check-queries/`                  | 合成テストデータの確認用SOQLを格納する。                                    |
| `scripts/soql/test-data-check-queries/*.soql`            | Objectごとの投入結果を確認する。                                            |
| `scripts/scripts-guide.md`                               | scripts配下の用途と実行方法を案内する。                                     |
| `scripts/permissionset-conversion/`                      | ProfileからPermission Setを生成・検証する。                                 |
| `scripts/permissionset-conversion/internal/`             | Profile解決、権限変換、検証、設定検査を行う。                               |
