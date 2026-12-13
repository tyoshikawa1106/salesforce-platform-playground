# Salesforce API アクセス（組織内）

オブジェクトエクスプローラーから、ログインユーザーの権限で同一組織の Salesforce API を呼び出す。

## 指定ログイン情報

| 項目                      | 設定値                                                      |
| ------------------------- | ----------------------------------------------------------- |
| 表示ラベル                | Salesforce API アクセス（組織内）                           |
| API 参照名                | `InternalSalesforceApi`                                     |
| 種別                      | セキュリティで保護されたエンドポイント（`SecuredEndpoint`） |
| URL                       | 接続先となる同一組織の My Domain URL                        |
| コールアウト              | 有効                                                        |
| 外部ログイン情報          | `InternalSalesforceApi`                                     |
| 認証ヘッダーを生成        | オン                                                        |
| HTTP ヘッダーの数式を許可 | オフ                                                        |
| HTTP 本文の数式を許可     | オン                                                        |
| 呼び出し元の Apex クラス  | `SalesforceApiClient`                                       |

Metadata API の SOAP リクエストでは、`MetadataApiSoapCodec` が本文の `SessionHeader` に `{!$Credential.OAuthToken}` を指定するため、HTTP 本文の数式を許可する。

## 外部ログイン情報とプリンシパル

| 項目                             | 設定値                                                                                             |
| -------------------------------- | -------------------------------------------------------------------------------------------------- |
| 外部ログイン情報の API 参照名    | `InternalSalesforceApi`                                                                            |
| 認証プロトコル／フロー           | OAuth 2.0／ブラウザーフロー                                                                        |
| 外部認証 ID プロバイダー         | `InternalSalesforceApi`                                                                            |
| 外部クライアントアプリケーション | [Salesforce API アクセス（組織内）](../external-client-apps/internal-salesforce-api.md)            |
| スコープ                         | `api refresh_token openid`                                                                         |
| プリンシパルの ID 種別           | ユーザーごと（`PerUserPrincipal`）                                                                 |
| パラメーター名                   | `InternalSalesforceApiUserPrincipal`                                                               |
| シーケンス番号                   | 1                                                                                                  |
| プリンシパルアクセス             | [`ObjectExplorerAccess`](../permission-sets/object-explorer-access.md)、システム管理者プロファイル |

[接続設定の手順](../../setup/external-client-apps/internal-salesforce-api.md)
