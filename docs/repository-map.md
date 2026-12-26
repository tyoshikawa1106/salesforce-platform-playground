# リポジトリマップ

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
