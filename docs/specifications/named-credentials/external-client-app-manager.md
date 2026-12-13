# 外部クライアントアプリ認証管理

外部クライアントアプリ認証管理画面から、ログインユーザーの権限で同一組織の外部クライアントアプリのコンシューマー鍵・秘密を管理する。

## 指定ログイン情報

| 項目                      | 設定値                                                      |
| ------------------------- | ----------------------------------------------------------- |
| 表示ラベル                | 外部クライアントアプリ認証管理                              |
| API 参照名                | `ExternalClientAppManager`                                  |
| 種別                      | セキュリティで保護されたエンドポイント（`SecuredEndpoint`） |
| URL                       | 接続先となる同一組織の My Domain URL                        |
| コールアウト              | 有効                                                        |
| 外部ログイン情報          | `ExternalClientAppManager`                                  |
| 認証ヘッダーを生成        | オン                                                        |
| HTTP ヘッダーの数式を許可 | オフ                                                        |
| HTTP 本文の数式を許可     | オフ                                                        |
| 呼び出し元の Apex クラス  | `ExternalClientAppManagerApiClient`                         |

Tooling API で対象アプリを検索し、Salesforce REST API で資格情報を取得・更新する。

## 外部ログイン情報とプリンシパル

| 項目                             | 設定値                                                                                                                   |
| -------------------------------- | ------------------------------------------------------------------------------------------------------------------------ |
| 外部ログイン情報の API 参照名    | `ExternalClientAppManager`                                                                                               |
| 認証プロトコル／フロー           | OAuth 2.0／ブラウザーフロー                                                                                              |
| 外部認証 ID プロバイダー         | `ExternalClientAppManager`                                                                                               |
| 外部クライアントアプリケーション | [外部クライアントアプリ認証管理](../external-client-apps/external-client-app-manager.md)                                 |
| スコープ                         | `api refresh_token openid`                                                                                               |
| プリンシパルの ID 種別           | ユーザーごと（`PerUserPrincipal`）                                                                                       |
| パラメーター名                   | `ExternalClientAppManagerUserPrincipal`                                                                                  |
| シーケンス番号                   | 1                                                                                                                        |
| プリンシパルアクセス             | [`ExternalClientAppManagerAccess`](../permission-sets/external-client-app-manager-access.md)、システム管理者プロファイル |

[接続設定の手順](../../setup/external-client-apps/external-client-app-manager.md)
