# Salesforce 管理者向けツール

`admin-tools.zip` に7機能をまとめています。対象プロジェクトのルート（`sfdx-project.json` がある場所）でターミナルを開き、次の順に実行します。

1. このリポジトリの `packages` フォルダを対象プロジェクトのルートにコピーします。Finderなどでコピーできます。
2. 下記「デプロイ前の接続設定」に従い、導入先で外部クライアントアプリと外部認証 ID プロバイダーを準備します。
3. ZIPを展開します。`packages/admin-tools` は今回のZIP専用の新しい展開先を使ってください。

```sh
unzip packages/admin-tools.zip -d packages/admin-tools
```

4. `<alias>` を山括弧ごと、Salesforce CLI で認証済みの導入先組織の別名に置き換えます。たとえば別名が `dev-sandbox` なら `--target-org dev-sandbox` と指定します。次のコマンドで7機能を一括デプロイします。

```sh
sf project deploy start --metadata-dir packages/admin-tools --single-package --target-org <alias> --wait 60
```

以下は各機能の接続設定と利用権限です。

## 外部クライアントアプリ認証管理

ローカル外部クライアントアプリの鍵・秘密を更新し、旧認証情報を確認・削除する。

### デプロイ前の接続設定

導入先で、API名 `ExternalClientAppManager` のローカル外部クライアントアプリケーションと同名のExternal Auth Identity Providerを作成します。スコープは `api refresh_token openid` です。OAuth認可コードフローを使い、アプリとプロバイダーの両方でPKCEを有効化し、プロバイダーのクライアント認証を `ClientSecretPost` にします。認可・トークンのURLは導入先のMy Domainにある `/services/oauth2/authorize` と `/services/oauth2/token` です。鍵・秘密をプロバイダーに登録し、プロバイダーが表示するコールバックURLをアプリに登録します。

管理用アプリは更新対象と分け、組織設定で「REST APIを使用した外部クライアントアプリケーションのコンシューマーの秘密へのアクセスを許可」を有効にします。

### タブと利用権限

アプリケーションマネージャーで対象のLightningアプリを編集し、ナビゲーション項目に「外部クライアントアプリ認証管理」を追加します。

- 利用者への設定：`LwcExternalClientAppManager`。
- 利用条件：カスタム権限 `ManageExternalClientAppCredentials`、プリンシパル利用とクライアントの秘密を扱う管理権限を付与。

### 本人認証

1. ［指定ログイン情報］→［外部ログイン情報］で、名前が `ExternalClientAppManager` の定義を開きます。手動作成する場合は認証プロトコルを OAuth 2.0、フローをブラウザーフローにし、同名の外部認証 ID プロバイダーを指定します。スコープは `api refresh_token openid`、プリンシパルの ID 種別はユーザーごと、パラメーター名は `ExternalClientAppManagerUserPrincipal` にします。配布 ZIP にはこの外部ログイン情報とプリンシパルが含まれています。
2. ［指定ログイン情報］で名前が `ExternalClientAppManager` の指定ログイン情報を作成または編集し、URL に導入先の My Domain URL、外部ログイン情報に手順 1 の定義を指定します。［認証ヘッダーを生成］をオンにし、［HTTP 本文の数式を許可］をオフにします。
3. 権限セット `LwcExternalClientAppManager` の［外部ログイン情報プリンシパルアクセス］で `ExternalClientAppManager-ExternalClientAppManagerUserPrincipal` が有効なことを確認し、利用者に権限セットを割り当てます。
4. 利用者本人で［外部クライアントアプリ認証管理］を開き、［認証］が表示されたらクリックしてアクセスを許可します。タブに戻り、管理対象アプリの選択欄が表示されることを確認します。

## OAuth トークン発行

同じ組織のアプリを認可し、発行されたトークンとスコープを確認する。

### タブと利用権限

アプリケーションマネージャーで対象のLightningアプリを編集し、ナビゲーション項目に「OAuth トークン発行」を追加します。

- 利用者への設定：`LwcOAuthTokenIssuance`。
- 利用条件：導入先の対象アプリの利用許可と登録済みコールバックURLを使用。ApexからMy Domainへのトークン交換を許可し、必要に応じてリモートサイト設定に登録。

## オブジェクトエクスプローラー

オブジェクト間の参照関係と項目定義を確認し、データ分類の編集とCSVの入出力を行う。

### デプロイ前の接続設定

導入先で、API名 `InternalSalesforceApi` のローカル外部クライアントアプリケーションと同名のExternal Auth Identity Providerを作成します。スコープは `api refresh_token` です。OAuth認可コードフローを使い、アプリとプロバイダーの両方でPKCEを有効化し、プロバイダーのクライアント認証を `ClientSecretPost` にします。認可・トークンのURLは導入先のMy Domainにある `/services/oauth2/authorize` と `/services/oauth2/token` です。鍵・秘密をプロバイダーに登録し、プロバイダーが表示するコールバックURLをアプリに登録します。

アプリは管理者による事前承認を設定し、必要な利用者を許可します。

### タブと利用権限

アプリケーションマネージャーで対象のLightningアプリを編集し、ナビゲーション項目に「オブジェクトエクスプローラー」を追加します。

- 利用者への設定：`LwcObjectExplorer`。
- 利用条件：取引先・取引先責任者の参照、APIの有効化、データ分類の変更、プリンシパル利用を付与。個別の項目公開範囲は導入先で設定。

### 本人認証

1. ［指定ログイン情報］→［外部ログイン情報］で、名前が `InternalSalesforceApi` の定義を開きます。手動作成する場合は認証プロトコルを OAuth 2.0、フローをブラウザーフローにし、同名の外部認証 ID プロバイダーを指定します。スコープは `api refresh_token`、プリンシパルの ID 種別はユーザーごと、パラメーター名は `InternalSalesforceApiUserPrincipal` にします。配布 ZIP にはこの外部ログイン情報とプリンシパルが含まれています。
2. ［指定ログイン情報］で名前が `InternalSalesforceApi` の指定ログイン情報を作成または編集し、URL に導入先の My Domain URL、外部ログイン情報に手順 1 の定義を指定します。［認証ヘッダーを生成］をオンにし、［HTTP 本文の数式を許可］をオンにします。
3. 権限セット `LwcObjectExplorer` の［外部ログイン情報プリンシパルアクセス］で `InternalSalesforceApi-InternalSalesforceApiUserPrincipal` が有効なことを確認し、利用者に権限セットを割り当てます。
4. 利用者本人で［オブジェクトエクスプローラー］を開き、［認証］が表示されたらクリックしてアクセスを許可します。タブに戻り、オブジェクトの検索欄が表示されることを確認します。
5. アクセストークンの有効期限が切れた後、同じ利用者でオブジェクトエクスプローラーを開き、再ログインせずに項目のデータ分類を取得できることを確認します。

## 組織エクスプローラー

ロール階層・上司階層をたどり、所属ユーザーを確認する。

### タブと利用権限

アプリケーションマネージャーで対象のLightningアプリを編集し、ナビゲーション項目に「組織エクスプローラー」を追加します。

- 利用者への設定：`LwcOrgExplorer`。
- 利用条件：実行者が参照できるユーザー・ロール・項目を表示。

## Sandboxマスキング

スクラッチ組織とSandboxで、取引先・取引先責任者・リードを順番にマスキングします。完了時に実行ユーザーへ処理結果をメールで通知します。

利用者に権限セット LwcSandboxMasking を割り当て、利用するLightningアプリのナビゲーション項目に「Sandboxマスキング」を追加してください。データ更新は画面からバッチを開始すると実行されます。

## 設定変更履歴エクスプローラー

設定変更履歴を月単位で検索・分析し、CSVに出力する。

### タブと利用権限

アプリケーションマネージャーで対象のLightningアプリを編集し、ナビゲーション項目に「設定変更履歴エクスプローラー」を追加します。

- 利用者への設定：導入先の権限セット等で `SetupAuditTrailExplorer` タブを表示し、`SetupAuditTrailExplorerController` の実行を許可。
- 利用条件：「設定変更履歴の参照」（`ViewSetupAuditTrail`）も必要。

## ユーザー作成アシスタント

既存ユーザーを参照して新規ユーザーを作成し、権限セット・グループの割り当てを引き継ぐ。

### タブと利用権限

アプリケーションマネージャーで対象のLightningアプリを編集し、ナビゲーション項目に「ユーザー作成アシスタント」を追加します。

- 利用者への設定：`LwcUserCreateAssistant`。
- 利用条件：実行者の「設定・定義を参照」「ユーザーの管理」、Userの参照・作成・編集権限を使用。割り当ての引き継ぎには対応する割り当て権限が必要。

保存画面の選択に応じてコピー元ユーザーの無効化、作成先へのパスワードリセット通知も行います。確認画面で対象と選択内容を照合してください。
