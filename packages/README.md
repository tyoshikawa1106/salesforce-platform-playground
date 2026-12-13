# Salesforce 組織運用ツール

`admin-toolkit.zip` に Lightning アプリ「Admin Toolkit」と9機能をまとめています。対象プロジェクトのルート（`sfdx-project.json` がある場所）でターミナルを開き、次の順に実行します。

1. このリポジトリの `packages` フォルダを対象プロジェクトのルートにコピーします。Finderなどでコピーできます。
2. 下記「デプロイ前の接続設定」に従い、導入先で外部クライアントアプリと外部認証 ID プロバイダーを準備します。
3. ZIPを展開します。`packages/admin-toolkit` は今回のZIP専用の新しい展開先を使ってください。

```sh
unzip packages/admin-toolkit.zip -d packages/admin-toolkit
```

4. システム管理者プロファイルで運用する場合は、下記「システム管理者プロファイルで運用する場合」の手順1・2に従い、展開先から確認用の権限セットと権限セットグループを除外します。準備ができたら、導入先に応じて次のどちらかの手順を実行します。

## Sandbox へのデプロイ

`dev-sandbox` を認証済みの Sandbox の別名に置き換えます。Apex テストを省略してアプリと9機能をデプロイします。

```sh
sf project deploy start --metadata-dir packages/admin-toolkit --target-org dev-sandbox --test-level NoTestRun --wait 60
```

## 本番リリース

このZIPにはApexクラスが含まれるため、本番での `NoTestRun` は使用できません。事前に本番組織でApexテストとカバレッジの検証を済ませると、リリース当日はテストを再実行せずに反映できます。

**事前検証**　`prod` を認証済みの本番組織の別名に置き換え、最終導入用に準備した展開先を指定します。結果が `Succeeded` になったら、出力された検証の `Deploy ID` を控えます。この段階では本番に反映されません。

```sh
sf project deploy validate --metadata-dir packages/admin-toolkit --target-org prod --test-level RunLocalTests --wait 60
```

**リリース当日**　`VALIDATION_ID` を上で控えたIDに置き換え、検証開始から10日以内に同じ本番組織で実行します。検証後に配布内容を変更した場合は、変更後の内容で検証し直して新しいIDを使います。

```sh
sf project deploy quick --job-id VALIDATION_ID --target-org prod --wait 60
```

Quick Deploy の結果が `Succeeded` になればリリース完了です。いずれかのコマンドが60分以内に完了しなかった場合は、`JOB_ID` を**そのコマンドが返したID**に置き換えて完了状態を確認します。

```sh
sf project deploy report --job-id JOB_ID --target-org prod --wait 60
```

Salesforce CLI 公式リファレンスの[事前検証](https://developer.salesforce.com/docs/platform/salesforce-cli-reference/guide/cli_reference_project_deploy_validate.html)と[Quick Deploy](https://developer.salesforce.com/docs/platform/salesforce-cli-reference/guide/cli_reference_project_deploy_quick.html)も参照できます。

## 導入時のアクセス付与

デプロイ後、導入確認を行う管理者に権限セットグループ「Admin Toolkit アクセス」(`AdminToolkitAccess`) を割り当てると、アプリケーションランチャーに Admin Toolkit が表示されます。設定の［権限セットグループ］から対象を開き、［割り当ての管理］で利用者を指定します。このグループは、アプリの表示だけを許可する `AdminToolkitApplication` と9機能の権限セットで構成されています。各機能の権限セットには、配布する全9機能のタブと Apex クラス、カスタム権限、外部ログイン情報のプリンシパルアクセスなどが含まれます。外部接続の準備と利用者本人の OAuth 認証は下記の機能別手順に従います。

Admin Toolkit のナビゲーションは、ホーム、組織、オブジェクト、設定変更履歴、ログイン履歴、Apexバッチの各エクスプローラー、ユーザー作成アシスタント、外部クライアントアプリ認証管理、OAuthトークン発行、Sandboxマスキングの順です。ナビゲーション項目はアプリ側で管理し、利用者による追加・削除・並べ替えを無効にしています。

## システム管理者プロファイルで運用する場合

1. 最終導入用に ZIP を新しいフォルダへ展開します。権限の設定内容を参照できるよう、元の ZIP を手元に残します。
2. 展開先から `permissionsets/` と `permissionsetgroups/` を取り除き、同じ展開先の `package.xml` から `<name>PermissionSet</name>` と `<name>PermissionSetGroup</name>` をそれぞれ持つ `<types>` ブロックを削除します。`CustomPermission` は各機能が使用するため残します。
3. その展開先を指定してデプロイします。導入先のシステム管理者プロファイルで Admin Toolkit を表示可能にし、同梱の権限セット定義を参照して、タブ、Apex クラス、カスタム権限、外部ログイン情報のプリンシパルなどの不足分を付与します。除外だけでプロファイルに権限が移ることはありません。
4. 導入確認と最終運用が同じ組織の場合は、プロファイル設定後に確認用ユーザーの権限セットグループ割り当てを解除し、アプリの表示と必要な機能を確認します。デプロイ対象からの除外では、導入済みの権限セット、グループや割り当ては削除されません。

## 外部クライアントアプリ認証管理

ローカル外部クライアントアプリの鍵・秘密を更新し、旧認証情報を確認・削除する。

### デプロイ前の接続設定

導入先で、API名 `ExternalClientAppManager` のローカル外部クライアントアプリケーションと同名のExternal Auth Identity Providerを作成します。スコープは `api refresh_token openid` です。OAuth認可コードフローを使い、アプリとプロバイダーの両方でPKCEを有効化し、プロバイダーのクライアント認証を `ClientSecretPost` にします。認可・トークンのURLは導入先のMy Domainにある `/services/oauth2/authorize` と `/services/oauth2/token` です。鍵・秘密をプロバイダーに登録し、プロバイダーが表示するコールバックURLをアプリに登録します。

管理用アプリは更新対象と分け、組織設定で「REST APIを使用した外部クライアントアプリケーションのコンシューマーの秘密へのアクセスを許可」を有効にします。

### タブと利用権限

- 利用条件：カスタム権限 `ManageExternalClientAppCredentials`、プリンシパル利用とクライアントの秘密を扱う管理権限を付与。

### 本人認証

1. ［指定ログイン情報］→［外部ログイン情報］で、名前が `ExternalClientAppManager` の定義を開きます。手動作成する場合は認証プロトコルを OAuth 2.0、フローをブラウザーフローにし、同名の外部認証 ID プロバイダーを指定します。スコープは `api refresh_token openid`、プリンシパルの ID 種別はユーザーごと、パラメーター名は `ExternalClientAppManagerUserPrincipal` にします。配布 ZIP にはこの外部ログイン情報とプリンシパルが含まれています。
2. ［指定ログイン情報］で名前が `ExternalClientAppManager` の指定ログイン情報を作成または編集し、URL に導入先の My Domain URL、外部ログイン情報に手順 1 の定義を指定します。［認証ヘッダーを生成］をオンにし、［HTTP 本文の数式を許可］をオフにします。
3. 導入確認時は権限セットグループ `AdminToolkitAccess`、最終運用時はシステム管理者プロファイルの［外部ログイン情報プリンシパルアクセス］で `ExternalClientAppManager-ExternalClientAppManagerUserPrincipal` が有効なことを確認します。
4. 利用者本人で［外部クライアントアプリ認証管理］を開き、［認証］が表示されたらクリックしてアクセスを許可します。タブに戻り、管理対象アプリの選択欄が表示されることを確認します。

## OAuthトークン発行

同じ組織のアプリを認可し、発行されたトークンとスコープを確認する。

### タブと利用権限

- 利用条件：導入先の対象アプリの利用許可と登録済みコールバックURLを使用。ApexからMy Domainへのトークン交換を許可し、必要に応じてリモートサイト設定に登録。

## オブジェクトエクスプローラー

オブジェクト間の参照関係と項目定義を確認し、データ分類の編集とCSVの入出力を行う。

### デプロイ前の接続設定

既存環境では、管理者が `InternalSalesforceApi` の外部クライアントアプリケーションで `openid` を追加し、外部ログイン情報のスコープを `api refresh_token openid` に更新します。利用者ごとにオブジェクトエクスプローラーで再認証し、現在ログインしている組織の同じアカウントで許可します。認証済みの表示が残る場合は、未保存の入力を退避してから本人の接続を解除し、再度認証します。画面を開き直して項目の作成・更新情報を確認してください。

導入先で、API名 `InternalSalesforceApi` のローカル外部クライアントアプリケーションと同名のExternal Auth Identity Providerを作成します。スコープは `api refresh_token openid` です。OAuth認可コードフローを使い、アプリとプロバイダーの両方でPKCEを有効化し、プロバイダーのクライアント認証を `ClientSecretPost` にします。認可・トークンのURLは導入先のMy Domainにある `/services/oauth2/authorize` と `/services/oauth2/token` です。鍵・秘密をプロバイダーに登録し、プロバイダーが表示するコールバックURLをアプリに登録します。

アプリは管理者による事前承認を設定し、必要な利用者を許可します。

### タブと利用権限

- 利用条件：取引先・取引先責任者の参照、APIの有効化、データ分類の変更、プリンシパル利用を付与。個別の項目公開範囲は導入先で設定。

### 本人認証

1. ［指定ログイン情報］→［外部ログイン情報］で、名前が `InternalSalesforceApi` の定義を開きます。手動作成する場合は認証プロトコルを OAuth 2.0、フローをブラウザーフローにし、同名の外部認証 ID プロバイダーを指定します。スコープは `api refresh_token openid`、プリンシパルの ID 種別はユーザーごと、パラメーター名は `InternalSalesforceApiUserPrincipal` にします。配布 ZIP にはこの外部ログイン情報とプリンシパルが含まれています。
2. ［指定ログイン情報］で名前が `InternalSalesforceApi` の指定ログイン情報を作成または編集し、URL に導入先の My Domain URL、外部ログイン情報に手順 1 の定義を指定します。［認証ヘッダーを生成］をオンにし、［HTTP 本文の数式を許可］をオンにします。
3. 導入確認時は権限セットグループ `AdminToolkitAccess`、最終運用時はシステム管理者プロファイルの［外部ログイン情報プリンシパルアクセス］で `InternalSalesforceApi-InternalSalesforceApiUserPrincipal` が有効なことを確認します。
4. 利用者本人で［オブジェクトエクスプローラー］を開き、［認証］が表示されたらクリックしてアクセスを許可します。タブに戻り、オブジェクトの検索欄が表示されることを確認します。
5. アクセストークンの有効期限が切れた後、同じ利用者でオブジェクトエクスプローラーを開き、再ログインせずに項目のデータ分類を取得できることを確認します。

## 組織エクスプローラー

ロール階層・上司階層をたどり、所属ユーザーを確認する。

### タブと利用権限

- 利用条件：実行者が参照できるユーザー・ロール・項目を表示。

## Sandboxマスキング

スクラッチ組織とSandboxで、標準システム管理者が顧客・活動・追加指定したオブジェクトをマスキングします。結果は実行者のChatterフィードに投稿します。Chatter無効時や投稿失敗時は標準のApexジョブで状態を確認してください。

カスタム権限 `RunSandboxMasking` を持つ標準システム管理者が、Admin Toolkit の［Sandboxマスキング］タブから開きます。データ更新は画面からバッチを開始すると実行されます。

## 設定変更履歴エクスプローラー

設定変更履歴を月単位で検索・分析し、CSVに出力する。

### タブと利用権限

設定変更履歴の参照には「設定変更履歴を参照」権限を使用します。

## ユーザー作成アシスタント

既存ユーザーを参照して新規ユーザーを作成し、権限セット・グループの割り当てを引き継ぐ。

### タブと利用権限

Admin Toolkit の［ユーザー作成アシスタント］タブから開きます。

- 利用条件：実行者の「設定・定義を参照」「ユーザーの管理」、Userの参照・作成・編集権限を使用。割り当ての引き継ぎには対応する割り当て権限が必要。

コピー元と新規ユーザーの両列の下にある白いフッターから［ユーザーを作成］を押します。保存画面の選択に応じてコピー元ユーザーの無効化、作成先へのパスワードリセット通知も行います。確認画面で対象と選択内容を照合してください。

## Apexバッチエクスプローラー

「ジョブ予定」「ジョブ履歴」「Batch」「Scheduler」の各タブで予約、実行履歴、クラス定義を確認できます。ヘッダー右端の［更新］で、選択中のタブの一覧を再取得できます。各タブの「CSV出力」から、表示中の列と同じ順序で全件を保存できます。

利用者には「設定・定義を参照」権限が必要です。

## ログイン履歴エクスプローラー

ログイン履歴の検索、集計、CSV 出力には「ログイン履歴の監視」または「ユーザーの管理」権限が必要です。`AdminToolkitAccess` には「ログイン履歴の監視」を含めています。
