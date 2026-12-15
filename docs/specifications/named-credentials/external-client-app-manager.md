# 外部クライアントアプリ認証管理

外部クライアントアプリ認証管理画面から、ログインユーザーの権限で同一組織の外部クライアントアプリのコンシューマー鍵・秘密を管理する。

## 外部認証 ID プロバイダー

| 項目                                             | 設定値                                                                                   |
| ------------------------------------------------ | ---------------------------------------------------------------------------------------- |
| 外部クライアントアプリケーション                 | [外部クライアントアプリ認証管理](../external-client-apps/external-client-app-manager.md) |
| 表示ラベル                                       | 外部クライアントアプリ認証管理                                                           |
| 名前                                             | `ExternalClientAppManager`                                                               |
| 説明                                             | コンシューマ鍵と秘密を更新するためのAPI認証設定                                          |
| 認証プロトコル                                   | OAuth 2.0                                                                                |
| 認証フロー種別                                   | 認証コード (ブラウザーフロー)                                                            |
| クライアント ID                                  | 作成したアプリのコンシューマー鍵                                                         |
| クライアントの秘密                               | 同じアプリのコンシューマーの秘密                                                         |
| リクエストボディでクライアントログイン情報を渡す | チェック                                                                                 |
| 承認エンドポイント URL                           | `https://xxxx.my.salesforce.com/services/oauth2/authorize`                               |
| トークンエンドポイント URL                       | `https://xxxx.my.salesforce.com/services/oauth2/token`                                   |
| ユーザー情報エンドポイント URL                   | -                                                                                        |
| Proof Key for Code Exchange (PKCE) 拡張を使用    | チェック                                                                                 |
| コールバック URL                                 | `https://xxxx.my.salesforce.com/services/extidp/callback`                                |

---

## 外部ログイン情報

| 項目                           | 設定値                                                       |
| ------------------------------ | ------------------------------------------------------------ |
| 表示ラベル                     | 外部クライアントアプリ認証管理                               |
| 名前                           | `ExternalClientAppManager`                                   |
| 説明                           | コンシューマ鍵と秘密を更新するためのAPI認証設定              |
| 認証プロトコル                 | OAuth 2.0                                                    |
| 認証フロー種別                 | ブラウザーフロー                                             |
| 範囲                           | `api refresh_token openid`                                   |
| ID プロバイダー（種類）        | 外部認証 ID プロバイダー                                     |
| ID プロバイダー（参照先）      | 外部クライアントアプリ認証管理（`ExternalClientAppManager`） |
| トークン更新の追加の状況コード | -                                                            |

---

## プリンシパル

| 項目                 | 設定値                                                                                                                   |
| -------------------- | ------------------------------------------------------------------------------------------------------------------------ |
| パラメーター名       | `ExternalClientAppManagerUserPrincipal`                                                                                  |
| 連番                 | 1                                                                                                                        |
| ID 種別              | ユーザーごとのプリンシパル                                                                                               |
| 範囲                 | -（外部ログイン情報で指定）                                                                                              |
| プリンシパルアクセス | [`ExternalClientAppManagerAccess`](../permission-sets/external-client-app-manager-access.md)、システム管理者プロファイル |

---

## 指定ログイン情報

| 項目                             | 設定値                                                       |
| -------------------------------- | ------------------------------------------------------------ |
| 表示ラベル                       | 外部クライアントアプリ認証管理                               |
| 名前                             | `ExternalClientAppManager`                                   |
| 説明                             | コンシューマ鍵と秘密を更新するためのAPI認証設定              |
| URL                              | `https://xxxx.my.salesforce.com`                             |
| コールアウトに対応               | チェック                                                     |
| 外部ログイン情報                 | 外部クライアントアプリ認証管理（`ExternalClientAppManager`） |
| クライアント証明書               | 未選択                                                       |
| 認証ヘッダーを生成               | チェック                                                     |
| HTTP ヘッダーの数式を許可        | -                                                            |
| HTTP 本文の数式を許可            | -                                                            |
| アウトバウンドネットワーク接続   | `--なし--`                                                   |
| コールアウトで許可される名前空間 | -                                                            |
| 種別                             | セキュリティで保護されたエンドポイント（`SecuredEndpoint`）  |
| 呼び出し元の Apex クラス         | `ExternalClientAppManagerApiClient`                          |

Tooling API で対象アプリを検索し、Salesforce REST API で資格情報を取得・更新する。

[接続設定の手順](../../setup/external-client-apps/external-client-app-manager.md)
