# Salesforce API

Salesforce API を使用するための認証設定

## 外部認証 ID プロバイダー

| 項目                                             | 設定値                                                      |
| ------------------------------------------------ | ----------------------------------------------------------- |
| 外部クライアントアプリケーション                 | [Salesforce API](../external-client-apps/salesforce-api.md) |
| 表示ラベル                                       | Salesforce API                                              |
| 名前                                             | SalesforceApi                                               |
| 説明                                             | Salesforce API を使用するための認証設定                     |
| 認証プロトコル                                   | OAuth 2.0                                                   |
| 認証フロー種別                                   | 認証コード (ブラウザーフロー)                               |
| クライアント ID                                  | 作成したアプリのコンシューマー鍵                            |
| クライアントの秘密                               | 同じアプリのコンシューマーの秘密                            |
| リクエストボディでクライアントログイン情報を渡す | チェック                                                    |
| 承認エンドポイント URL                           | https://xxxx.my.salesforce.com/services/oauth2/authorize    |
| トークンエンドポイント URL                       | https://xxxx.my.salesforce.com/services/oauth2/token        |
| ユーザー情報エンドポイント URL                   | -                                                           |
| Proof Key for Code Exchange (PKCE) 拡張を使用    | チェック                                                    |
| コールバック URL                                 | https://xxxx.my.salesforce.com/services/extidp/callback     |

---

## 外部ログイン情報

| 項目                           | 設定値                                  |
| ------------------------------ | --------------------------------------- |
| 表示ラベル                     | Salesforce API                          |
| 名前                           | SalesforceApi                           |
| 説明                           | Salesforce API を使用するための認証設定 |
| 認証プロトコル                 | OAuth 2.0                               |
| 認証フロー種別                 | ブラウザーフロー                        |
| 範囲                           | api refresh_token openid                |
| ID プロバイダー（種類）        | 外部認証 ID プロバイダー                |
| ID プロバイダー（参照先）      | Salesforce API                          |
| トークン更新の追加の状況コード | -                                       |

---

## プリンシパル

| 項目                 | 設定値                                                                                                              |
| -------------------- | ------------------------------------------------------------------------------------------------------------------- |
| パラメーター名       | SalesforceApiUserPrincipal                                                                                          |
| 連番                 | 1                                                                                                                   |
| ID 種別              | ユーザーごとのプリンシパル                                                                                          |
| 範囲                 | -（外部ログイン情報で指定）                                                                                         |
| プリンシパルアクセス | Salesforce API を使う各機能の権限セット（例：[ObjectExplorerAccess](../permission-sets/object-explorer-access.md)） |

---

## 指定ログイン情報

| 項目                             | 設定値                                                    |
| -------------------------------- | --------------------------------------------------------- |
| 表示ラベル                       | Salesforce API                                            |
| 名前                             | SalesforceApi                                             |
| 説明                             | Salesforce API を使用するための認証設定                   |
| URL                              | https://xxxx.my.salesforce.com                            |
| コールアウトに対応               | チェック                                                  |
| 外部ログイン情報                 | Salesforce API                                            |
| クライアント証明書               | -                                                         |
| 認証ヘッダーを生成               | チェック                                                  |
| HTTP ヘッダーの数式を許可        | -                                                         |
| HTTP 本文の数式を許可            | チェック                                                  |
| アウトバウンドネットワーク接続   | -                                                         |
| コールアウトで許可される名前空間 | -                                                         |
| 種別                             | セキュリティで保護されたエンドポイント（SecuredEndpoint） |
| 呼び出し元の Apex クラス         | SalesforceApiClient                                       |

Metadata API の SOAP リクエストでは、MetadataApiSoapCodec が本文の SessionHeader に {!$Credential.OAuthToken} を指定するため、HTTP 本文の数式を許可する。

[接続設定の手順](../../setup/external-client-apps/salesforce-api.md)
