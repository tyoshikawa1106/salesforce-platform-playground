# Salesforce 組織運用ツール

`admin-toolkit.zip` に Lightning アプリ「Admin Toolkit」と9機能をまとめています。同梱内容は[リリース対象資材一覧](#リリース対象資材一覧)で確認できます。対象プロジェクトのルート（`sfdx-project.json` がある場所）でターミナルを開き、次の順に実行します。

1. このリポジトリの `packages` フォルダを対象プロジェクトのルートにコピーします。Finderなどでコピーできます。
2. 下記「デプロイ前の接続設定」に従い、導入先で外部クライアントアプリと外部認証 ID プロバイダーを準備します。
3. ZIPを展開します。`packages/admin-toolkit` は今回のZIP専用の新しい展開先を使ってください。

```sh
unzip packages/admin-toolkit.zip -x 'cleanup/*' -d packages/admin-toolkit
```

4. 旧版から更新する場合は、[旧メタデータの削除](#旧メタデータの削除)で更新前の作業を確認します。
5. システム管理者プロファイルで運用する場合は、下記「システム管理者プロファイルで運用する場合」の手順1・2に従い、展開先から確認用の権限セットと権限セットグループを除外します。準備ができたら、導入先に応じて次のどちらかの手順を実行します。

## 旧メタデータの削除

新規導入時は不要です。更新時は ZIP 内の削除手順と XML を通常のデプロイ先とは別に展開し、`packages/cleanup/README.md` に従います。展開先には新しいフォルダを使用します。

```sh
unzip packages/admin-toolkit.zip 'cleanup/*' -d packages
```

| 時期   | 対象                                                | 作業                                                                                           |
| ------ | --------------------------------------------------- | ---------------------------------------------------------------------------------------------- |
| 更新前 | 旧権限セット `AdminToolkitAccess`                   | 同名の新グループと競合するため、設定と割り当てを退避して旧セットだけを削除                     |
| 更新時 | 権限セットグループ `AdminToolkitAccess`             | 新版の反映後に対象者へ割り当て、利用を確認                                                     |
| 更新後 | 旧 `Lwc` 権限セット8件のうち個別導入したもの        | 対応する新セットへ割り当てを移行し、旧セットを1件ずつ削除                                      |
| 更新後 | Apexバッチエクスプローラーの旧カスタム表示ラベル6件 | 新版の一覧と CSV を確認し、参照が残っていないものだけを `cleanup/labels/` の XML で1件ずつ削除 |
| 更新後 | 旧 Apex クラスとテストの2件                         | ZIP 外の機能も更新し、参照が残っていない場合のみ `cleanup/apex/retired.xml` で削除             |

削除用 XML は通常のリリース対象資材一覧には含みません。新グループや Admin Toolkit 以外の機能は削除対象外です。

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

デプロイ後、導入確認を行う管理者に権限セットグループ「Admin Toolkit アクセス」(`AdminToolkitAccess`) を割り当てると、アプリケーションランチャーに Admin Toolkit が表示されます。設定の［権限セットグループ］から対象を開き、［割り当ての管理］で利用者を指定します。このグループは、アプリの表示だけを許可する `AdminToolkitApplication` と9機能の権限セットで構成されています。各機能の権限セットは、その機能のタブと Apex クラスへのアクセスを付与します。機能によってはカスタム権限や外部ログイン情報のプリンシパルアクセスも含みます。外部接続の準備と利用者本人の OAuth 認証は下記の機能別手順に従います。

Admin Toolkit のナビゲーションは、ホーム、組織、オブジェクト、設定変更履歴、ログイン履歴、Apexバッチの各エクスプローラー、ユーザー作成アシスタント、外部クライアントアプリ認証管理、OAuthトークン発行、Sandboxマスキングの順です。ナビゲーション項目はアプリ側で管理し、利用者による追加・削除・並べ替えを無効にしています。

## システム管理者プロファイルで運用する場合

マスキングの Apex テストは、実行ユーザーがカスタム権限 `RunSandboxMasking` を持たない場合に `SandboxMaskingAccess` をテスト内で割り当てます。権限セットを除外する場合は、テスト実行ユーザーの権限を事前に確認してください。

1. 最終導入用に ZIP を新しいフォルダへ展開します。権限の設定内容を参照できるよう、元の ZIP を手元に残します。
2. 展開先から `permissionsets/` と `permissionsetgroups/` を取り除き、同じ展開先の `package.xml` から `<name>PermissionSet</name>` と `<name>PermissionSetGroup</name>` をそれぞれ持つ `<types>` ブロックを削除します。`CustomPermission` は各機能が使用するため残します。
3. その展開先を指定してデプロイします。導入先のシステム管理者プロファイルで Admin Toolkit を表示可能にし、同梱の権限セット定義を参照して、タブ、Apex クラス、カスタム権限、外部ログイン情報のプリンシパルなどの不足分を付与します。除外だけでプロファイルに権限が移ることはありません。
4. 導入確認と最終運用が同じ組織の場合は、プロファイル設定後に確認用ユーザーの権限セットグループ割り当てを解除し、アプリの表示と必要な機能を確認します。デプロイ対象からの除外では、導入済みの権限セット、グループや割り当ては削除されません。

## 外部クライアントアプリ認証管理

ローカル外部クライアントアプリの鍵・秘密を更新し、旧認証情報を確認・削除する。

### デプロイ前の接続設定

[画面別の設定手順](../docs/setup/external-client-apps/external-client-app-manager.md)に従い、外部クライアントアプリケーションを作成し、ポリシーを設定してから外部認証 ID プロバイダーを作成します。

| 項目                                                | 入力・選択する値                                           |
| --------------------------------------------------- | ---------------------------------------------------------- |
| アプリの API 参照名と外部認証 ID プロバイダーの名前 | `ExternalClientAppManager`                                 |
| コールバック URL                                    | `https://xxxx.my.salesforce.com/services/extidp/callback`  |
| OAuth 範囲                                          | `api refresh_token openid`                                 |
| PKCE                                                | アプリとプロバイダーの両方でオン                           |
| クライアント ID とクライアントの秘密                | 作成したアプリのコンシューマー鍵と秘密                     |
| リクエストボディでクライアントログイン情報を渡す    | オン                                                       |
| 承認エンドポイント URL                              | `https://xxxx.my.salesforce.com/services/oauth2/authorize` |
| トークンエンドポイント URL                          | `https://xxxx.my.salesforce.com/services/oauth2/token`     |

管理用アプリは更新対象と分け、組織設定で「REST APIを使用した外部クライアントアプリケーションのコンシューマーの秘密へのアクセスを許可」を有効にします。

### タブと利用権限

- 利用条件：カスタム権限 `ManageExternalClientAppCredentials`、プリンシパル利用とクライアントの秘密を扱う管理権限を付与。

### 本人認証

1. ［指定ログイン情報］→［外部ログイン情報］で、名前が `ExternalClientAppManager` の定義を開きます。手動作成する場合は認証プロトコルを OAuth 2.0、フローをブラウザーフローにし、同名の外部認証 ID プロバイダーを指定します。スコープは `api refresh_token openid`、プリンシパルの ID 種別は［ユーザーごとのプリンシパル］、パラメーター名は `ExternalClientAppManagerUserPrincipal` にします。配布 ZIP にはこの外部ログイン情報とプリンシパルが含まれています。
2. ［指定ログイン情報］で名前が `ExternalClientAppManager` の指定ログイン情報を作成または編集し、URL に `https://xxxx.my.salesforce.com`、外部ログイン情報に手順 1 の定義を指定します。［認証ヘッダーを生成］をオンにし、［HTTP 本文の数式を許可］をオフにします。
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

[画面別の設定手順](../docs/setup/external-client-apps/internal-salesforce-api.md)に従い、外部クライアントアプリケーションを作成し、ポリシーを設定してから外部認証 ID プロバイダーを作成します。

| 項目                                                | 入力・選択する値                                           |
| --------------------------------------------------- | ---------------------------------------------------------- |
| アプリの API 参照名と外部認証 ID プロバイダーの名前 | `InternalSalesforceApi`                                    |
| コールバック URL                                    | `https://xxxx.my.salesforce.com/services/extidp/callback`  |
| OAuth 範囲                                          | `api refresh_token openid`                                 |
| PKCE                                                | アプリとプロバイダーの両方でオン                           |
| クライアント ID とクライアントの秘密                | 作成したアプリのコンシューマー鍵と秘密                     |
| リクエストボディでクライアントログイン情報を渡す    | オン                                                       |
| 承認エンドポイント URL                              | `https://xxxx.my.salesforce.com/services/oauth2/authorize` |
| トークンエンドポイント URL                          | `https://xxxx.my.salesforce.com/services/oauth2/token`     |

アプリは管理者による事前承認を設定し、必要な利用者を許可します。

### タブと利用権限

- 利用条件：取引先・取引先責任者の参照、APIの有効化、データ分類の変更、プリンシパル利用を付与。個別の項目公開範囲は導入先で設定。

### 本人認証

1. ［指定ログイン情報］→［外部ログイン情報］で、名前が `InternalSalesforceApi` の定義を開きます。手動作成する場合は認証プロトコルを OAuth 2.0、フローをブラウザーフローにし、同名の外部認証 ID プロバイダーを指定します。スコープは `api refresh_token openid`、プリンシパルの ID 種別は［ユーザーごとのプリンシパル］、パラメーター名は `InternalSalesforceApiUserPrincipal` にします。配布 ZIP にはこの外部ログイン情報とプリンシパルが含まれています。
2. ［指定ログイン情報］で名前が `InternalSalesforceApi` の指定ログイン情報を作成または編集し、URL に `https://xxxx.my.salesforce.com`、外部ログイン情報に手順 1 の定義を指定します。［認証ヘッダーを生成］をオンにし、［HTTP 本文の数式を許可］をオンにします。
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

「ジョブ予定」「ジョブ履歴」「Batch」「Scheduler」の各タブで予約、実行履歴、クラス定義を確認できます。「ジョブ予定」の一覧と CSV には Cron式と予約タイムゾーンも含まれます。ヘッダー右端の［更新］で、選択中のタブの一覧を再取得できます。各タブの「CSV出力」から、表示中の列と同じ順序で全件を保存できます。

利用者には「設定・定義を参照」権限が必要です。

## ログイン履歴エクスプローラー

ログイン履歴の検索、集計、CSV 出力には「ログイン履歴の監視」または「ユーザーの管理」権限が必要です。`AdminToolkitAccess` には「ログイン履歴の監視」を含めています。

## リリース対象資材一覧

`admin-toolkit.zip` 内の `package.xml`（API 68.0）に記載されたメタデータを1件ずつ掲載しています。LWC はバンドル単位で数え、Apex テストクラスも含めます。ラベルの「—」は独立した表示名がない資材です。

| 種別                     |    件数 |
| ------------------------ | ------: |
| CustomApplication        |       1 |
| CustomTab                |       9 |
| LightningComponentBundle |      25 |
| ApexClass                |     117 |
| CustomPermission         |       2 |
| ExternalCredential       |       2 |
| PermissionSet            |      10 |
| PermissionSetGroup       |       1 |
| **合計**                 | **167** |

### アプリケーション

| ラベル        | API名          | 種別              | 対象機能 | 備考                             |
| ------------- | -------------- | ----------------- | -------- | -------------------------------- |
| Admin Toolkit | `AdminToolkit` | CustomApplication | 共通     | 9機能をまとめた Lightning アプリ |

### カスタムタブ

| ラベル                         | API名                      | 種別      | 対象機能                       | 備考           |
| ------------------------------ | -------------------------- | --------- | ------------------------------ | -------------- |
| Apexバッチエクスプローラー     | `ApexBatchExplorer`        | CustomTab | Apexバッチエクスプローラー     | 画面を開くタブ |
| 外部クライアントアプリ認証管理 | `ExternalClientAppManager` | CustomTab | 外部クライアントアプリ認証管理 | 画面を開くタブ |
| ログイン履歴エクスプローラー   | `LoginHistoryExplorer`     | CustomTab | ログイン履歴エクスプローラー   | 画面を開くタブ |
| OAuthトークン発行              | `OAuthTokenIssuance`       | CustomTab | OAuthトークン発行              | 画面を開くタブ |
| オブジェクトエクスプローラー   | `ObjectExplorer`           | CustomTab | オブジェクトエクスプローラー   | 画面を開くタブ |
| 組織エクスプローラー           | `OrgExplorer`              | CustomTab | 組織エクスプローラー           | 画面を開くタブ |
| Sandboxマスキング              | `SandboxMasking`           | CustomTab | Sandboxマスキング              | 画面を開くタブ |
| 設定変更履歴エクスプローラー   | `SetupAuditTrailExplorer`  | CustomTab | 設定変更履歴エクスプローラー   | 画面を開くタブ |
| ユーザー作成アシスタント       | `UserCreateAssistant`      | CustomTab | ユーザー作成アシスタント       | 画面を開くタブ |

### Lightning Web コンポーネント

| ラベル                         | API名                              | 種別                     | 対象機能                       | 備考                     |
| ------------------------------ | ---------------------------------- | ------------------------ | ------------------------------ | ------------------------ |
| Apexバッチエクスプローラー     | `apexBatchExplorer`                | LightningComponentBundle | Apexバッチエクスプローラー     | タブの画面               |
| —                              | `externalClientAppCredentialModal` | LightningComponentBundle | 外部クライアントアプリ認証管理 | 資格情報の操作ダイアログ |
| 外部クライアントアプリ認証管理 | `externalClientAppManager`         | LightningComponentBundle | 外部クライアントアプリ認証管理 | タブの画面               |
| —                              | `loginHistoryChart`                | LightningComponentBundle | ログイン履歴エクスプローラー   | 集計グラフ               |
| ログイン履歴エクスプローラー   | `loginHistoryExplorer`             | LightningComponentBundle | ログイン履歴エクスプローラー   | タブの画面               |
| —                              | `lookupObjectIcon`                 | LightningComponentBundle | 共通                           | オブジェクトアイコン     |
| —                              | `lookupSearchIcon`                 | LightningComponentBundle | 共通                           | 検索アイコン             |
| —                              | `lwcLoggerUtils`                   | LightningComponentBundle | 共通                           | ログ出力                 |
| OAuthトークン発行              | `oauthTokenIssuance`               | LightningComponentBundle | OAuthトークン発行              | タブの画面               |
| オブジェクトエクスプローラー   | `objectExplorer`                   | LightningComponentBundle | オブジェクトエクスプローラー   | タブの画面               |
| —                              | `objectExplorerLookup`             | LightningComponentBundle | オブジェクトエクスプローラー   | 検索候補の選択           |
| 組織エクスプローラー           | `orgExplorer`                      | LightningComponentBundle | 組織エクスプローラー           | タブの画面               |
| —                              | `orgExplorerCanvas`                | LightningComponentBundle | 組織エクスプローラー           | 組織図の描画             |
| —                              | `orgExplorerCard`                  | LightningComponentBundle | 組織エクスプローラー           | 組織図のカード           |
| —                              | `orgExplorerDatatable`             | LightningComponentBundle | 組織エクスプローラー           | 一覧テーブル             |
| —                              | `orgExplorerDetails`               | LightningComponentBundle | 組織エクスプローラー           | 詳細表示                 |
| —                              | `orgExplorerHierarchyModal`        | LightningComponentBundle | 組織エクスプローラー           | 階層表示ダイアログ       |
| —                              | `orgExplorerSearch`                | LightningComponentBundle | 組織エクスプローラー           | 検索操作                 |
| —                              | `salesforceApiUtils`               | LightningComponentBundle | 共通                           | Salesforce API の処理    |
| Sandboxマスキング              | `sandboxMasking`                   | LightningComponentBundle | Sandboxマスキング              | タブの画面               |
| —                              | `setupAuditTrailChart`             | LightningComponentBundle | 設定変更履歴エクスプローラー   | 集計グラフ               |
| 設定変更履歴エクスプローラー   | `setupAuditTrailExplorer`          | LightningComponentBundle | 設定変更履歴エクスプローラー   | タブの画面               |
| —                              | `setupAuditTrailExportModal`       | LightningComponentBundle | 設定変更履歴エクスプローラー   | エクスポート設定         |
| —                              | `statusNotice`                     | LightningComponentBundle | 共通                           | 状態の通知               |
| ユーザー作成アシスタント       | `userCreateAssistant`              | LightningComponentBundle | ユーザー作成アシスタント       | タブの画面               |

### Apex クラス

| ラベル | API名                                     | 種別      | 対象機能                       | 備考                                           |
| ------ | ----------------------------------------- | --------- | ------------------------------ | ---------------------------------------------- |
| —      | `ApexBatchExplorerController`             | ApexClass | Apexバッチエクスプローラー     | 画面からの要求を受け付ける                     |
| —      | `ApexBatchExplorerControllerTest`         | ApexClass | Apexバッチエクスプローラー     | `ApexBatchExplorerController` のテスト         |
| —      | `ApexBatchExplorerSelector`               | ApexClass | Apexバッチエクスプローラー     | データを照会する                               |
| —      | `ApexBatchExplorerSelectorTest`           | ApexClass | Apexバッチエクスプローラー     | `ApexBatchExplorerSelector` のテスト           |
| —      | `ApexBatchExplorerService`                | ApexClass | Apexバッチエクスプローラー     | 機能の処理を実行する                           |
| —      | `ApexBatchExplorerServiceTest`            | ApexClass | Apexバッチエクスプローラー     | `ApexBatchExplorerService` のテスト            |
| —      | `ApexBatchExplorerWrapper`                | ApexClass | Apexバッチエクスプローラー     | 入出力データを保持する                         |
| —      | `ApexBatchExplorerWrapperTest`            | ApexClass | Apexバッチエクスプローラー     | `ApexBatchExplorerWrapper` のテスト            |
| —      | `ExternalClientAppManagerApiClient`       | ApexClass | 外部クライアントアプリ認証管理 | API を呼び出す                                 |
| —      | `ExternalClientAppManagerApiClientTest`   | ApexClass | 外部クライアントアプリ認証管理 | `ExternalClientAppManagerApiClient` のテスト   |
| —      | `ExternalClientAppManagerController`      | ApexClass | 外部クライアントアプリ認証管理 | 画面からの要求を受け付ける                     |
| —      | `ExternalClientAppManagerControllerTest`  | ApexClass | 外部クライアントアプリ認証管理 | `ExternalClientAppManagerController` のテスト  |
| —      | `ExternalClientAppManagerService`         | ApexClass | 外部クライアントアプリ認証管理 | 機能の処理を実行する                           |
| —      | `ExternalClientAppManagerServiceTest`     | ApexClass | 外部クライアントアプリ認証管理 | `ExternalClientAppManagerService` のテスト     |
| —      | `LoginHistoryExplorerController`          | ApexClass | ログイン履歴エクスプローラー   | 画面からの要求を受け付ける                     |
| —      | `LoginHistoryExplorerControllerTest`      | ApexClass | ログイン履歴エクスプローラー   | `LoginHistoryExplorerController` のテスト      |
| —      | `LoginHistoryExplorerSelector`            | ApexClass | ログイン履歴エクスプローラー   | データを照会する                               |
| —      | `LoginHistoryExplorerSelectorTest`        | ApexClass | ログイン履歴エクスプローラー   | `LoginHistoryExplorerSelector` のテスト        |
| —      | `LoginHistoryExplorerService`             | ApexClass | ログイン履歴エクスプローラー   | 機能の処理を実行する                           |
| —      | `LoginHistoryExplorerServiceTest`         | ApexClass | ログイン履歴エクスプローラー   | `LoginHistoryExplorerService` のテスト         |
| —      | `LoginHistoryExplorerWrapper`             | ApexClass | ログイン履歴エクスプローラー   | 入出力データを保持する                         |
| —      | `LoginHistoryExplorerWrapperTest`         | ApexClass | ログイン履歴エクスプローラー   | `LoginHistoryExplorerWrapper` のテスト         |
| —      | `MetadataApiSoapCodec`                    | ApexClass | 共通                           | Metadata API の SOAP メッセージ変換            |
| —      | `MetadataApiSoapCodecTest`                | ApexClass | 共通                           | `MetadataApiSoapCodec` のテスト                |
| —      | `OAuthTokenIssuanceController`            | ApexClass | OAuthトークン発行              | 画面からの要求を受け付ける                     |
| —      | `OAuthTokenIssuanceControllerTest`        | ApexClass | OAuthトークン発行              | `OAuthTokenIssuanceController` のテスト        |
| —      | `OAuthTokenIssuanceResult`                | ApexClass | OAuthトークン発行              | 発行結果を保持する                             |
| —      | `OAuthTokenIssuanceService`               | ApexClass | OAuthトークン発行              | 機能の処理を実行する                           |
| —      | `OAuthTokenIssuanceServiceTest`           | ApexClass | OAuthトークン発行              | `OAuthTokenIssuanceService` のテスト           |
| —      | `ObjectExplorerAccessPolicy`              | ApexClass | オブジェクトエクスプローラー   | アクセス権を判定する                           |
| —      | `ObjectExplorerAccessPolicyTest`          | ApexClass | オブジェクトエクスプローラー   | `ObjectExplorerAccessPolicy` のテスト          |
| —      | `ObjectExplorerApiClient`                 | ApexClass | オブジェクトエクスプローラー   | API を呼び出す                                 |
| —      | `ObjectExplorerApiClientTest`             | ApexClass | オブジェクトエクスプローラー   | `ObjectExplorerApiClient` のテスト             |
| —      | `ObjectExplorerApiProtocol`               | ApexClass | オブジェクトエクスプローラー   | API の応答を解析する                           |
| —      | `ObjectExplorerApiProtocolTest`           | ApexClass | オブジェクトエクスプローラー   | `ObjectExplorerApiProtocol` のテスト           |
| —      | `ObjectExplorerAuthenticationService`     | ApexClass | オブジェクトエクスプローラー   | API の認証処理                                 |
| —      | `ObjectExplorerAuthenticationServiceTest` | ApexClass | オブジェクトエクスプローラー   | `ObjectExplorerAuthenticationService` のテスト |
| —      | `ObjectExplorerClassifyService`           | ApexClass | オブジェクトエクスプローラー   | データ分類を扱う                               |
| —      | `ObjectExplorerClassifyServiceTest`       | ApexClass | オブジェクトエクスプローラー   | `ObjectExplorerClassifyService` のテスト       |
| —      | `ObjectExplorerController`                | ApexClass | オブジェクトエクスプローラー   | 画面からの要求を受け付ける                     |
| —      | `ObjectExplorerControllerTest`            | ApexClass | オブジェクトエクスプローラー   | `ObjectExplorerController` のテスト            |
| —      | `ObjectExplorerFieldService`              | ApexClass | オブジェクトエクスプローラー   | 項目情報を扱う                                 |
| —      | `ObjectExplorerFieldServiceTest`          | ApexClass | オブジェクトエクスプローラー   | `ObjectExplorerFieldService` のテスト          |
| —      | `ObjectExplorerOwnerService`              | ApexClass | オブジェクトエクスプローラー   | 所有者情報を扱う                               |
| —      | `ObjectExplorerOwnerServiceTest`          | ApexClass | オブジェクトエクスプローラー   | `ObjectExplorerOwnerService` のテスト          |
| —      | `ObjectExplorerSelector`                  | ApexClass | オブジェクトエクスプローラー   | データを照会する                               |
| —      | `ObjectExplorerSelectorTest`              | ApexClass | オブジェクトエクスプローラー   | `ObjectExplorerSelector` のテスト              |
| —      | `ObjectExplorerService`                   | ApexClass | オブジェクトエクスプローラー   | 機能の処理を実行する                           |
| —      | `ObjectExplorerServiceTest`               | ApexClass | オブジェクトエクスプローラー   | `ObjectExplorerService` のテスト               |
| —      | `OrgEnvironment`                          | ApexClass | 共通                           | 組織の環境を判定する                           |
| —      | `OrgEnvironmentTest`                      | ApexClass | 共通                           | `OrgEnvironment` のテスト                      |
| —      | `OrgExplorerAccessPolicy`                 | ApexClass | 組織エクスプローラー           | アクセス権を判定する                           |
| —      | `OrgExplorerAccessPolicyTest`             | ApexClass | 組織エクスプローラー           | `OrgExplorerAccessPolicy` のテスト             |
| —      | `OrgExplorerCapabilitiesResponse`         | ApexClass | 組織エクスプローラー           | 利用可能な機能の情報                           |
| —      | `OrgExplorerCapabilitiesResponseTest`     | ApexClass | 組織エクスプローラー           | `OrgExplorerCapabilitiesResponse` のテスト     |
| —      | `OrgExplorerController`                   | ApexClass | 組織エクスプローラー           | 画面からの要求を受け付ける                     |
| —      | `OrgExplorerControllerTest`               | ApexClass | 組織エクスプローラー           | `OrgExplorerController` のテスト               |
| —      | `OrgExplorerCursorCodec`                  | ApexClass | 組織エクスプローラー           | ページ移動用カーソルの変換                     |
| —      | `OrgExplorerCursorCodecTest`              | ApexClass | 組織エクスプローラー           | `OrgExplorerCursorCodec` のテスト              |
| —      | `OrgExplorerMemberService`                | ApexClass | 組織エクスプローラー           | メンバー情報を扱う                             |
| —      | `OrgExplorerMemberServiceTest`            | ApexClass | 組織エクスプローラー           | `OrgExplorerMemberService` のテスト            |
| —      | `OrgExplorerPageRequest`                  | ApexClass | 組織エクスプローラー           | ページの取得条件                               |
| —      | `OrgExplorerPageRequestTest`              | ApexClass | 組織エクスプローラー           | `OrgExplorerPageRequest` のテスト              |
| —      | `OrgExplorerPageResponse`                 | ApexClass | 組織エクスプローラー           | ページの取得結果                               |
| —      | `OrgExplorerPageResponseTest`             | ApexClass | 組織エクスプローラー           | `OrgExplorerPageResponse` のテスト             |
| —      | `OrgExplorerRequestService`               | ApexClass | 組織エクスプローラー           | 要求を処理する                                 |
| —      | `OrgExplorerRequestServiceTest`           | ApexClass | 組織エクスプローラー           | `OrgExplorerRequestService` のテスト           |
| —      | `OrgExplorerSearchRequest`                | ApexClass | 組織エクスプローラー           | 検索条件                                       |
| —      | `OrgExplorerSearchRequestTest`            | ApexClass | 組織エクスプローラー           | `OrgExplorerSearchRequest` のテスト            |
| —      | `OrgExplorerSelector`                     | ApexClass | 組織エクスプローラー           | データを照会する                               |
| —      | `OrgExplorerSelectorTest`                 | ApexClass | 組織エクスプローラー           | `OrgExplorerSelector` のテスト                 |
| —      | `OrgExplorerService`                      | ApexClass | 組織エクスプローラー           | 機能の処理を実行する                           |
| —      | `OrgExplorerServiceTest`                  | ApexClass | 組織エクスプローラー           | `OrgExplorerService` のテスト                  |
| —      | `SalesforceApiClient`                     | ApexClass | 共通                           | API を呼び出す                                 |
| —      | `SalesforceApiClientTest`                 | ApexClass | 共通                           | `SalesforceApiClient` のテスト                 |
| —      | `SalesforceApiProtocol`                   | ApexClass | 共通                           | API の応答を解析する                           |
| —      | `SalesforceApiProtocolTest`               | ApexClass | 共通                           | `SalesforceApiProtocol` のテスト               |
| —      | `SandboxMaskingBatch`                     | ApexClass | Sandboxマスキング              | マスキングを非同期で実行する                   |
| —      | `SandboxMaskingBatchSelector`             | ApexClass | Sandboxマスキング              | データを照会する                               |
| —      | `SandboxMaskingBatchSelectorTest`         | ApexClass | Sandboxマスキング              | `SandboxMaskingBatchSelector` のテスト         |
| —      | `SandboxMaskingBatchService`              | ApexClass | Sandboxマスキング              | 機能の処理を実行する                           |
| —      | `SandboxMaskingBatchServiceTest`          | ApexClass | Sandboxマスキング              | `SandboxMaskingBatchService` のテスト          |
| —      | `SandboxMaskingBatchTest`                 | ApexClass | Sandboxマスキング              | `SandboxMaskingBatch` のテスト                 |
| —      | `SandboxMaskingBatchWrapper`              | ApexClass | Sandboxマスキング              | 入出力データを保持する                         |
| —      | `SandboxMaskingBatchWrapperTest`          | ApexClass | Sandboxマスキング              | `SandboxMaskingBatchWrapper` のテスト          |
| —      | `SandboxMaskingController`                | ApexClass | Sandboxマスキング              | 画面からの要求を受け付ける                     |
| —      | `SandboxMaskingControllerTest`            | ApexClass | Sandboxマスキング              | `SandboxMaskingController` のテスト            |
| —      | `SandboxMaskingManualFieldService`        | ApexClass | Sandboxマスキング              | 手動指定の項目を扱う                           |
| —      | `SandboxMaskingObjectService`             | ApexClass | Sandboxマスキング              | 対象オブジェクトを扱う                         |
| —      | `SandboxMaskingPreviewWrapper`            | ApexClass | Sandboxマスキング              | 入出力データを保持する                         |
| —      | `SandboxMaskingSelector`                  | ApexClass | Sandboxマスキング              | データを照会する                               |
| —      | `SandboxMaskingSelectorTest`              | ApexClass | Sandboxマスキング              | `SandboxMaskingSelector` のテスト              |
| —      | `SandboxMaskingService`                   | ApexClass | Sandboxマスキング              | 機能の処理を実行する                           |
| —      | `SandboxMaskingServiceTest`               | ApexClass | Sandboxマスキング              | `SandboxMaskingService` のテスト               |
| —      | `SandboxMaskingStandardRules`             | ApexClass | Sandboxマスキング              | 標準のマスキングルール                         |
| —      | `SandboxMaskingWrapper`                   | ApexClass | Sandboxマスキング              | 入出力データを保持する                         |
| —      | `SandboxMaskingWrapperTest`               | ApexClass | Sandboxマスキング              | `SandboxMaskingWrapper` のテスト               |
| —      | `SetupAuditTrailExplorerController`       | ApexClass | 設定変更履歴エクスプローラー   | 画面からの要求を受け付ける                     |
| —      | `SetupAuditTrailExplorerControllerTest`   | ApexClass | 設定変更履歴エクスプローラー   | `SetupAuditTrailExplorerController` のテスト   |
| —      | `SetupAuditTrailExplorerSelector`         | ApexClass | 設定変更履歴エクスプローラー   | データを照会する                               |
| —      | `SetupAuditTrailExplorerSelectorTest`     | ApexClass | 設定変更履歴エクスプローラー   | `SetupAuditTrailExplorerSelector` のテスト     |
| —      | `SetupAuditTrailExplorerService`          | ApexClass | 設定変更履歴エクスプローラー   | 機能の処理を実行する                           |
| —      | `SetupAuditTrailExplorerServiceTest`      | ApexClass | 設定変更履歴エクスプローラー   | `SetupAuditTrailExplorerService` のテスト      |
| —      | `SetupAuditTrailExplorerWrapper`          | ApexClass | 設定変更履歴エクスプローラー   | 入出力データを保持する                         |
| —      | `SetupAuditTrailExplorerWrapperTest`      | ApexClass | 設定変更履歴エクスプローラー   | `SetupAuditTrailExplorerWrapper` のテスト      |
| —      | `UserCreateAssistantController`           | ApexClass | ユーザー作成アシスタント       | 画面からの要求を受け付ける                     |
| —      | `UserCreateAssistantControllerTest`       | ApexClass | ユーザー作成アシスタント       | `UserCreateAssistantController` のテスト       |
| —      | `UserCreateAssistantFieldCatalog`         | ApexClass | ユーザー作成アシスタント       | ユーザー項目の定義                             |
| —      | `UserCreateAssistantFieldCatalogTest`     | ApexClass | ユーザー作成アシスタント       | `UserCreateAssistantFieldCatalog` のテスト     |
| —      | `UserCreateAssistantFieldInput`           | ApexClass | ユーザー作成アシスタント       | 項目の入力値を扱う                             |
| —      | `UserCreateAssistantFieldInputTest`       | ApexClass | ユーザー作成アシスタント       | `UserCreateAssistantFieldInput` のテスト       |
| —      | `UserCreateAssistantSelector`             | ApexClass | ユーザー作成アシスタント       | データを照会する                               |
| —      | `UserCreateAssistantSelectorTest`         | ApexClass | ユーザー作成アシスタント       | `UserCreateAssistantSelector` のテスト         |
| —      | `UserCreateAssistantService`              | ApexClass | ユーザー作成アシスタント       | 機能の処理を実行する                           |
| —      | `UserCreateAssistantServiceTest`          | ApexClass | ユーザー作成アシスタント       | `UserCreateAssistantService` のテスト          |
| —      | `UserCreateAssistantWrapper`              | ApexClass | ユーザー作成アシスタント       | 入出力データを保持する                         |
| —      | `UserCreateAssistantWrapperTest`          | ApexClass | ユーザー作成アシスタント       | `UserCreateAssistantWrapper` のテスト          |

### カスタム権限

| ラベル                         | API名                                | 種別             | 対象機能                       | 備考           |
| ------------------------------ | ------------------------------------ | ---------------- | ------------------------------ | -------------- |
| 外部クライアントアプリ認証管理 | `ManageExternalClientAppCredentials` | CustomPermission | 外部クライアントアプリ認証管理 | 実行可否の判定 |
| Sandboxマスキングを実行        | `RunSandboxMasking`                  | CustomPermission | Sandboxマスキング              | 実行可否の判定 |

### 外部ログイン情報

| ラベル                            | API名                      | 種別               | 対象機能                       | 備考                     |
| --------------------------------- | -------------------------- | ------------------ | ------------------------------ | ------------------------ |
| 外部クライアントアプリ認証管理    | `ExternalClientAppManager` | ExternalCredential | 外部クライアントアプリ認証管理 | 接続設定は導入手順を参照 |
| Salesforce API アクセス（組織内） | `InternalSalesforceApi`    | ExternalCredential | オブジェクトエクスプローラー   | 接続設定は導入手順を参照 |

### 権限セット

| ラベル                                 | API名                            | 種別          | 対象機能                       | 備考                                                     |
| -------------------------------------- | -------------------------------- | ------------- | ------------------------------ | -------------------------------------------------------- |
| Admin Toolkit アプリケーション         | `AdminToolkitApplication`        | PermissionSet | 共通                           | アプリの表示のみ。タブ権限なし                           |
| Apexバッチエクスプローラーアクセス     | `ApexBatchExplorerAccess`        | PermissionSet | Apexバッチエクスプローラー     | タブ、Apex                                               |
| 外部クライアントアプリ認証管理アクセス | `ExternalClientAppManagerAccess` | PermissionSet | 外部クライアントアプリ認証管理 | タブ、Apex、カスタム権限、プリンシパル、システム権限     |
| ログイン履歴エクスプローラーアクセス   | `LoginHistoryExplorerAccess`     | PermissionSet | ログイン履歴エクスプローラー   | タブ、Apex、システム権限                                 |
| OAuth トークン発行アクセス             | `OAuthTokenIssuanceAccess`       | PermissionSet | OAuthトークン発行              | タブ、Apex                                               |
| オブジェクトエクスプローラーアクセス   | `ObjectExplorerAccess`           | PermissionSet | オブジェクトエクスプローラー   | タブ、Apex、オブジェクト参照、プリンシパル、システム権限 |
| 組織エクスプローラーアクセス           | `OrgExplorerAccess`              | PermissionSet | 組織エクスプローラー           | タブ、Apex                                               |
| Sandboxマスキングアクセス              | `SandboxMaskingAccess`           | PermissionSet | Sandboxマスキング              | タブ、Apex、カスタム権限                                 |
| 設定変更履歴エクスプローラーアクセス   | `SetupAuditTrailExplorerAccess`  | PermissionSet | 設定変更履歴エクスプローラー   | タブ、Apex、システム権限                                 |
| ユーザー作成アシスタントアクセス       | `UserCreateAssistantAccess`      | PermissionSet | ユーザー作成アシスタント       | タブ、Apex                                               |

### 権限セットグループ

| ラベル                 | API名                | 種別               | 対象機能 | 備考                             |
| ---------------------- | -------------------- | ------------------ | -------- | -------------------------------- |
| Admin Toolkit アクセス | `AdminToolkitAccess` | PermissionSetGroup | 共通     | アプリ表示用1件と機能別9件を集約 |
