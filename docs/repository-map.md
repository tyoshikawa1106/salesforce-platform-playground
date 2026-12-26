# リポジトリマップ

| パス                  | 用途                                                                 |
| --------------------- | -------------------------------------------------------------------- |
| `.agents/`            | 外部 AI エージェント用の Skills                                      |
| `.cline/`             | Cline 向けの Salesforce スキル参照手順                               |
| `.clineignore`        | Cline の自動読み込み対象から除外するパターン                         |
| `.clinerules/`        | Cline 固有のルール                                                   |
| `.forceignore`        | Salesforce CLI のソース操作対象から除外するパターン                  |
| `.gemini/`            | Gemini CLI の設定                                                    |
| `.gitattributes`      | Git 管理下のテキストファイルの改行設定                               |
| `.github/`            | GitHub Actions、Issue、PR、Dependabot、リリースの設定                |
| `.gitignore`          | Git 管理対象から除外するパターン                                     |
| `.husky/`             | Git フック                                                           |
| `.node-version`       | ローカル開発用の Node.js バージョン                                  |
| `.prettierignore`     | Prettier の整形対象から除外するパターン                              |
| `.prettierrc`         | Prettier の整形ルールとプラグイン設定                                |
| `.vscode/`            | VS Code の推奨拡張機能、デバッグ設定、ワークスペース設定             |
| `config/`             | Scratch Org と Code Analyzer の補助設定                              |
| `docs/`               | セットアップ手順、開発ルール、組織操作手順、機能仕様                 |
| `export-out/`         | Salesforce CLI によるエクスポートの出力先                            |
| `force-app/`          | Salesforce のソースコードとメタデータ                                |
| `logs/`               | Apex、Code Analyzer、Bulk API のローカル出力先                       |
| `manifest/`           | `package.xml` の格納先                                               |
| `scripts/`            | 文書検証、メタデータ操作、Scratch Org、テストデータ用のスクリプト    |
| `AGENTS.md`           | AI エージェント向けのリポジトリ運用ルール                            |
| `CLAUDE.md`           | Claude Code 向けの `AGENTS.md` 読み込み指示                          |
| `README.md`           | プロジェクト概要、セットアップ手順、主要コマンド                     |
| `code-analyzer.yml`   | Salesforce Code Analyzer のエンジンとルールの設定                    |
| `eslint.config.js`    | Aura、LWC、Jest、Node.js スクリプト向けの ESLint 設定                |
| `jest-sa11y-setup.js` | LWC Jest 用のアクセシビリティマッチャーの登録処理                    |
| `jest.config.js`      | LWC Jest のモック、カバレッジ、セットアップファイルの設定            |
| `package-lock.json`   | npm 依存パッケージの確定バージョンと依存関係                         |
| `package.json`        | npm スクリプト、依存パッケージ、lint-staged の設定                   |
| `sfdx-project.json`   | Salesforce DX のパッケージディレクトリ、API バージョン、ログイン URL |
| `skills-lock.json`    | 外部 AI エージェント用 Skills の取得元と内容の識別情報               |
