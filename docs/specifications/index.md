# 機能仕様

| 確認する内容                         | 参照先・基準                                                                 |
| ------------------------------------ | ---------------------------------------------------------------------------- |
| 実装・入出力・起動条件・失敗時の動作 | 各機能の `index.md`                                                          |
| 自動テスト・組織での確認手順         | 各機能の `tests.md`                                                          |
| 現行仕様                             | リポジトリの実装を正とする。承認済みの要求・業務ルール・外部契約は維持する。 |
| 要求と実装の差異                     | 推測で補わず、各仕様書の「既知の差異・確認事項」に記録する。                 |
| 追加・更新・分割                     | [機能仕様書ルール](../development/specification-rules.md)                    |

## カテゴリ一覧

| タイトル                                                          | 概要                                        |
| ----------------------------------------------------------------- | ------------------------------------------- |
| [Repository Structure](repository-structure.md)                   | リポジトリのフォルダとファイルの用途        |
| [画面・帳票の構成一覧](screen-and-report-components.md)           | 機能別の LWC、Apex、対応テスト              |
| [Lightning Web Components](lwc/index.md)                          | Lightning Web Components で実装した画面機能 |
| [Visualforce](visualforce/index.md)                               | Visualforce で実装した帳票機能              |
| [Apex](apex/index.md)                                             | Apex で実装したトリガーや非同期処理         |
| [Flow](flows/index.md)                                            | Flow で実装した自動化機能                   |
| [Scripts](scripts/index.md)                                       | Node.jsで実装したリポジトリ運用自動化       |
| [権限セット](permission-sets/index.md)                            | 権限セットごとの付与内容                    |
| [外部クライアントアプリケーション](external-client-apps/index.md) | 用途別の OAuth 設定と未設定項目             |
| [指定ログイン情報](named-credentials/index.md)                    | 接続先、認証設定、プリンシパルの利用権限    |

現在、Aura、独立した API / 連携、イベント処理の対象実装はない。
