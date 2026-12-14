# セットアップ

開発環境を初めて準備するときに参照する手順をまとめています。

| タイトル                                                  | 概要                                                            |
| --------------------------------------------------------- | --------------------------------------------------------------- |
| [macOS 開発環境のセットアップ](macos-homebrew-setup.md)   | Homebrew を使った開発ツールの導入                               |
| [Windows 開発環境のセットアップ](windows-winget-setup.md) | wingetと提供元の公式インストーラーを使った開発ツールの導入      |
| [Windows PATHの確認と復旧](windows-path-recovery.md)      | PATH変更後にコマンドが動かない場合の確認と復旧                  |
| [プロジェクトのセットアップ](project-setup.md)            | npm 依存、監査済み互換依存、品質チェック、Salesforce CLI の準備 |
| [AI エージェントスキル](agent-skills.md)                  | Salesforce 関連スキルの導入と扱い                               |

## 外部クライアントアプリケーションと指定ログイン情報の手動設定

| タイトル                                                                                                 | 概要                                                                         |
| -------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------- |
| [Salesforce API アクセス（組織内）](external-client-apps/internal-salesforce-api.md)                     | オブジェクトエクスプローラーから利用者本人の権限で Salesforce API に接続する |
| [外部クライアントアプリ認証管理](external-client-apps/external-client-app-manager.md)                    | 利用者本人の権限で外部クライアントアプリのコンシューマー鍵と秘密を管理する   |
| [Herokuプレイグラウンド連携](external-client-apps/heroku-playground-integration.md)                      | Heroku から専用の連携ユーザーで Salesforce API に接続する                    |
| [Herokuプレイグラウンド連携（本人認証）](external-client-apps/heroku-playground-integration-per-user.md) | Heroku から利用者本人の認証で Salesforce API に接続する                      |
| [サンプル連携](external-client-apps/sample-integration.md)                                               | サンプルから専用の連携ユーザーで Salesforce API に接続する                   |
| [サンプル連携（本人認証）](external-client-apps/sample-integration-per-user.md)                          | サンプルから利用者本人の認証で Salesforce API に接続する                     |
