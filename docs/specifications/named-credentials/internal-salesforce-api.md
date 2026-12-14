# Salesforce API アクセス（組織内）

オブジェクトエクスプローラーから、ログインユーザーの権限で同一組織の Salesforce API を呼び出す。

## 外部認証 ID プロバイダー

| 項目                                             | 設定値                                                                                  |
| ------------------------------------------------ | --------------------------------------------------------------------------------------- |
| 外部クライアントアプリケーション                 | [Salesforce API アクセス（組織内）](../external-client-apps/internal-salesforce-api.md) |
| 表示ラベル                                       | Salesforce API アクセス（組織内）                                                       |
| 名前                                             | `InternalSalesforceApi`                                                                 |
| 認証プロトコル                                   | OAuth 2.0                                                                               |
| 認証フロー種別                                   | 認証コード (ブラウザーフロー)                                                           |
| クライアント ID                                  | 作成したアプリのコンシューマー鍵                                                        |
| クライアントの秘密                               | 同じアプリのコンシューマーの秘密                                                        |
| リクエストボディでクライアントログイン情報を渡す | オン                                                                                    |
| 承認エンドポイント URL                           | `https://xxxx.my.salesforce.com/services/oauth2/authorize`                              |
| トークンエンドポイント URL                       | `https://xxxx.my.salesforce.com/services/oauth2/token`                                  |
| ユーザー情報エンドポイント URL                   | 空欄                                                                                    |
| Proof Key for Code Exchange (PKCE) 拡張を使用    | オン                                                                                    |
| コールバック URL                                 | `https://xxxx.my.salesforce.com/services/extidp/callback`                               |

---

## 外部ログイン情報

| 項目                           | 設定値                                                       |
| ------------------------------ | ------------------------------------------------------------ |
| 表示ラベル                     | Salesforce API アクセス（組織内）                            |
| 名前                           | `InternalSalesforceApi`                                      |
| 認証プロトコル                 | OAuth 2.0                                                    |
| 認証フロー種別                 | ブラウザーフロー                                             |
| 範囲                           | `api refresh_token openid`                                   |
| ID プロバイダー（種類）        | 外部認証 ID プロバイダー                                     |
| ID プロバイダー（参照先）      | Salesforce API アクセス（組織内）（`InternalSalesforceApi`） |
| トークン更新の追加の状況コード | 空欄                                                         |

---

## プリンシパル

| 項目                 | 設定値                                                                                             |
| -------------------- | -------------------------------------------------------------------------------------------------- |
| パラメーター名       | `InternalSalesforceApiUserPrincipal`                                                               |
| 連番                 | 1                                                                                                  |
| ID 種別              | ユーザーごとのプリンシパル                                                                         |
| 範囲                 | 空欄（外部ログイン情報で指定）                                                                     |
| プリンシパルアクセス | [`ObjectExplorerAccess`](../permission-sets/object-explorer-access.md)、システム管理者プロファイル |

---

## 指定ログイン情報

| 項目                             | 設定値                                                       |
| -------------------------------- | ------------------------------------------------------------ |
| 表示ラベル                       | Salesforce API アクセス（組織内）                            |
| 名前                             | `InternalSalesforceApi`                                      |
| URL                              | `https://xxxx.my.salesforce.com`                             |
| コールアウトに対応               | オン                                                         |
| 外部ログイン情報                 | Salesforce API アクセス（組織内）（`InternalSalesforceApi`） |
| クライアント証明書               | 未選択                                                       |
| 認証ヘッダーを生成               | オン                                                         |
| HTTP ヘッダーの数式を許可        | -                                                            |
| HTTP 本文の数式を許可            | オン                                                         |
| アウトバウンドネットワーク接続   | `--なし--`                                                   |
| コールアウトで許可される名前空間 | 空欄                                                         |
| 種別                             | セキュリティで保護されたエンドポイント（`SecuredEndpoint`）  |
| 呼び出し元の Apex クラス         | `SalesforceApiClient`                                        |

Metadata API の SOAP リクエストでは、`MetadataApiSoapCodec` が本文の `SessionHeader` に `{!$Credential.OAuthToken}` を指定するため、HTTP 本文の数式を許可する。

[接続設定の手順](../../setup/external-client-apps/internal-salesforce-api.md)
