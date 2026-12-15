# Salesforce 組織運用ツール

## Admin Toolkit の導入手順

| 項目     | 内容                                                                                  |
| -------- | ------------------------------------------------------------------------------------- |
| 配布物   | [admin-toolkit.zip](admin-toolkit.zip)・[リリース対象資材一覧](#リリース対象資材一覧) |
| 作業場所 | 対象プロジェクトのルート（`sfdx-project.json` がある場所）でターミナルを開く          |

| 手順 | 作業                                                                                                                                                                                             |
| ---- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 1    | このリポジトリの `packages` フォルダを対象プロジェクトのルートへコピー                                                                                                                           |
| 2    | [外部クライアントアプリ認証管理](#外部クライアントアプリ認証管理)と[オブジェクトエクスプローラー](#オブジェクトエクスプローラー)の接続設定に従い、導入先でアプリと外部認証 ID プロバイダーを準備 |
| 3    | 下のコマンドで、新しい専用フォルダ `packages/admin-toolkit` に展開                                                                                                                               |
| 4    | 更新時のみ、[旧メタデータの削除](#旧メタデータの削除)の「更新前」を実施                                                                                                                          |
| 5    | [Sandbox](#sandbox-へのデプロイ) または [本番](#本番リリース) にデプロイし、[アクセスを付与](#導入時のアクセス付与)                                                                              |

```sh
unzip packages/admin-toolkit.zip -x 'cleanup/*' 'README.md' -d packages/admin-toolkit
```

### 手動設定一覧

| 時期       | 対象                             | 設定内容                                                                            |
| ---------- | -------------------------------- | ----------------------------------------------------------------------------------- |
| デプロイ前 | 外部クライアントアプリケーション | Salesforce API、外部クライアントアプリ認証管理                                      |
| デプロイ前 | 外部認証 ID プロバイダー         | 各アプリと同じ API 参照名で作成し、対応するコンシューマー鍵と秘密を登録             |
| デプロイ後 | 指定ログイン情報                 | 各アプリと同じ API 参照名で作成し、導入先の URL と ZIP 同梱の外部ログイン情報を指定 |
| デプロイ後 | アプリの事前承認                 | ［ポリシー］→［選択済みの権限セット］で各機能の権限セットを指定                     |
| 利用開始前 | 権限付与・本人認証               | 利用者に権限セットまたは権限セットグループを割り当て、本人が認証                    |

### Salesforce API の旧設定からの移行

旧 API 参照名 InternalSalesforceApi を使用中の組織が対象。Sandbox では接続先とコールバック URL に対象 Sandbox のドメインを使用。

| 手順 | 作業                                                                                                                                       |
| ---- | ------------------------------------------------------------------------------------------------------------------------------------------ |
| 1    | 旧設定を残し、外部クライアントアプリケーションと外部認証 ID プロバイダーを SalesforceApi で新規作成。OAuth 範囲は api refresh_token openid |
| 2    | ZIP をデプロイし、外部ログイン情報 Salesforce API とプリンシパル SalesforceApiUserPrincipal を確認                                         |
| 3    | 指定ログイン情報 SalesforceApi を作成し、外部ログイン情報 Salesforce API を選択                                                            |
| 4    | アプリの事前承認とプリンシパルアクセスを機能別の権限セットで確認。オブジェクトエクスプローラーは ObjectExplorerAccess                      |
| 5    | 利用者に権限セットまたは権限セットグループを割り当てる                                                                                     |
| 6    | 画面右上のユーザーアイコン →［設定］→［私の個人情報］→［外部ログイン情報］→ Salesforce API の［アクセスを許可］→ 本人のアカウントで認証    |
| 7    | ［設定済み］とオブジェクトエクスプローラーでの項目情報の取得を確認                                                                         |
| 8    | 旧設定を参照する処理や利用者が残っていないことを確認し、旧接続の認証を解除し、権限セット・プロファイルから旧プリンシパルへのアクセスを削除 |
| 9    | 旧指定ログイン情報 → 旧外部ログイン情報 → 旧外部認証 ID プロバイダー → 旧外部クライアントアプリケーションの順に削除                        |

削除前に API 参照名が InternalSalesforceApi であることを確認。ZIP のデプロイでは旧設定は削除されない。

---

## 旧メタデータの削除

| 項目     | 内容                                                                                                         |
| -------- | ------------------------------------------------------------------------------------------------------------ |
| 新規導入 | 削除作業は不要                                                                                               |
| 更新     | 通常のデプロイ先と分け、新しい `packages/cleanup/` に展開。ZIP 直下の `README.md` の「削除の詳細手順」に従う |
| 対象外   | 新グループと Admin Toolkit 以外の機能。削除用 XML は通常のリリース対象資材に含めない                         |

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

---

## Sandbox へのデプロイ

| 項目          | 内容                             |
| ------------- | -------------------------------- |
| `dev-sandbox` | 認証済み Sandbox の別名に置換    |
| テスト        | `NoTestRun` で Apex テストを省略 |

```sh
sf project deploy start --metadata-dir packages/admin-toolkit --target-org dev-sandbox --test-level NoTestRun --wait 60
```

---

## 本番リリース

| 項目        | 条件                                                          |
| ----------- | ------------------------------------------------------------- |
| Apex テスト | ZIP に Apex クラスを含むため、本番では `NoTestRun` を使用不可 |
| `prod`      | 認証済みの本番組織の別名に置換                                |
| 展開先      | 最終導入用に準備したフォルダを指定                            |

### 1. 事前検証

```sh
sf project deploy validate --metadata-dir packages/admin-toolkit --target-org prod --test-level RunLocalTests --wait 60
```

| 確認項目 | 内容                                                    |
| -------- | ------------------------------------------------------- |
| 検証対象 | Apex テストとカバレッジ。この時点では本番に反映されない |
| 結果     | `Succeeded` になったら検証の `Deploy ID` を控える       |

### 2. リリース当日

| 項目            | 内容                                                                     |
| --------------- | ------------------------------------------------------------------------ |
| 実行条件        | 検証開始から 10 日以内に同じ本番組織で実行。テストの再実行は不要         |
| `VALIDATION_ID` | 事前検証の ID に置換。配布内容を変更した場合は再検証して新しい ID を使用 |
| 完了条件        | Quick Deploy の結果が `Succeeded`                                        |

```sh
sf project deploy quick --job-id VALIDATION_ID --target-org prod --wait 60
```

### 3. 60 分以内に完了しない場合

`JOB_ID` を**完了待ちのコマンドが返した ID** に置き換えて確認。

```sh
sf project deploy report --job-id JOB_ID --target-org prod --wait 60
```

Salesforce CLI 公式リファレンスの[事前検証](https://developer.salesforce.com/docs/platform/salesforce-cli-reference/guide/cli_reference_project_deploy_validate.html)と[Quick Deploy](https://developer.salesforce.com/docs/platform/salesforce-cli-reference/guide/cli_reference_project_deploy_quick.html)を参照。

---

## 導入時のアクセス付与

| 項目                      | 内容                                                                                                            |
| ------------------------- | --------------------------------------------------------------------------------------------------------------- |
| 割り当て                  | デプロイ後、［設定］→［権限セットグループ］→［Admin Toolkit アクセス］→［割り当ての管理］で確認用の管理者を指定 |
| `AdminToolkitAccess`      | アプリ用と各機能の権限セットを含むグループ                                                                      |
| `AdminToolkitApplication` | アプリの表示のみ。アプリケーションランチャーで Admin Toolkit を確認                                             |
| 各機能の権限セット        | タブ・Apex クラスへのアクセス。機能によってカスタム権限や外部ログイン情報のプリンシパルアクセスも付与           |
| 外部接続                  | 機能別の手順で接続設定と利用者本人の OAuth 認証を実施                                                           |

### ナビゲーション

| 表示順 | 項目                                                                                                |
| ------ | --------------------------------------------------------------------------------------------------- |
| 1      | ホーム                                                                                              |
| 2〜6   | 組織 → オブジェクト → 設定変更履歴 → ログイン履歴 → Apex バッチの各エクスプローラー                 |
| 7〜10  | ユーザー作成アシスタント → 外部クライアントアプリ認証管理 → OAuth トークン発行 → Sandbox マスキング |

アプリ側で管理し、利用者による追加・削除・並べ替えは無効。

---

## 外部クライアントアプリ認証管理

| 項目         | 内容                                                                                                   |
| ------------ | ------------------------------------------------------------------------------------------------------ |
| 用途         | ローカル外部クライアントアプリの鍵・秘密を更新し、旧認証情報を確認・削除                               |
| 管理用アプリ | 更新対象と分ける                                                                                       |
| 組織設定     | 「REST APIを使用した外部クライアントアプリケーションのコンシューマーの秘密へのアクセスを許可」を有効化 |

### デプロイ前の接続設定

[画面別の設定手順](../docs/setup/external-client-apps/external-client-app-manager.md)の順に、アプリ作成 → 外部認証 ID プロバイダー作成。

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

### タブと利用権限

| 項目         | 必要な権限                                           |
| ------------ | ---------------------------------------------------- |
| カスタム権限 | `ManageExternalClientAppCredentials`                 |
| 認証情報     | プリンシパルの利用とクライアントの秘密を扱う管理権限 |

### 本人認証

| 手順 | 設定箇所                                  | 入力・確認内容                                                                         |
| ---- | ----------------------------------------- | -------------------------------------------------------------------------------------- |
| 1    | ［指定ログイン情報］→［外部ログイン情報］ | ZIP 同梱の `ExternalClientAppManager` とプリンシパルを確認。手動作成時も以下の値を使用 |
| 2    | 認証プロトコル・フロー                    | OAuth 2.0・ブラウザーフロー                                                            |
| 3    | 外部認証 ID プロバイダー                  | `ExternalClientAppManager`                                                             |
| 4    | スコープ                                  | `api refresh_token openid`                                                             |
| 5    | ID 種別                                   | ユーザーごとのプリンシパル                                                             |
| 6    | パラメーター名                            | `ExternalClientAppManagerUserPrincipal`                                                |
| 7    | ［指定ログイン情報］                      | `ExternalClientAppManager` を作成または編集                                            |
| 8    | URL・外部ログイン情報                     | `https://xxxx.my.salesforce.com`・手順 1 の定義                                        |
| 9    | 認証ヘッダーを生成                        | オン                                                                                   |
| 10   | HTTP 本文の数式を許可                     | **オフ**                                                                               |

| 確認項目             | 内容                                                                                                                      |
| -------------------- | ------------------------------------------------------------------------------------------------------------------------- |
| デプロイ後の事前承認 | アプリの［ポリシー］→［選択済みの権限セット］で ExternalClientAppManagerAccess を指定。［選択済みプロファイル］は選択なし |
| プリンシパルアクセス | `ExternalClientAppManager-ExternalClientAppManagerUserPrincipal` を有効化                                                 |
| 導入確認時           | 権限セットグループ `AdminToolkitAccess` で確認                                                                            |
| 利用者本人の操作     | ［外部クライアントアプリ認証管理］を開き、［認証］が表示されたらアクセスを許可                                            |
| 認証後               | タブに戻り、管理対象アプリの選択欄が表示されることを確認                                                                  |

---

## OAuthトークン発行

### タブと利用権限

| 項目 | 内容                                                                             |
| ---- | -------------------------------------------------------------------------------- |
| 用途 | 同じ組織のアプリを認可し、トークンとスコープを確認                               |
| 前提 | 対象アプリの利用許可と登録済みのコールバック URL                                 |
| 接続 | Apex から My Domain へのトークン交換を許可。必要に応じてリモートサイト設定に登録 |

---

## オブジェクトエクスプローラー

オブジェクトの参照関係・項目定義を確認し、データ分類を編集。CSV の入出力に対応。

### デプロイ前の接続設定

| 対象                    | 作業                                                                                                                      |
| ----------------------- | ------------------------------------------------------------------------------------------------------------------------- |
| 新規導入                | [画面別の設定手順](../docs/setup/external-client-apps/salesforce-api.md)の順に、アプリ作成 → 外部認証 ID プロバイダー作成 |
| 旧 API 参照名からの更新 | [Salesforce API の旧設定からの移行](#salesforce-api-の旧設定からの移行)                                                   |
| SalesforceApi を使用中  | OAuth 範囲に openid がなければ追加し、デプロイ後に利用者本人が再認証                                                      |

| 項目                                                | 入力・選択する値                                           |
| --------------------------------------------------- | ---------------------------------------------------------- |
| アプリの API 参照名と外部認証 ID プロバイダーの名前 | `SalesforceApi`                                            |
| コールバック URL                                    | `https://xxxx.my.salesforce.com/services/extidp/callback`  |
| OAuth 範囲                                          | `api refresh_token openid`                                 |
| PKCE                                                | アプリとプロバイダーの両方でオン                           |
| クライアント ID とクライアントの秘密                | 作成したアプリのコンシューマー鍵と秘密                     |
| リクエストボディでクライアントログイン情報を渡す    | オン                                                       |
| 承認エンドポイント URL                              | `https://xxxx.my.salesforce.com/services/oauth2/authorize` |
| トークンエンドポイント URL                          | `https://xxxx.my.salesforce.com/services/oauth2/token`     |

### タブと利用権限

| 対象   | 必要な設定                                             |
| ------ | ------------------------------------------------------ |
| データ | 取引先・取引先責任者の参照。項目公開範囲は導入先で設定 |
| 操作   | API の有効化、データ分類の変更、プリンシパルの利用     |

### 本人認証

| 手順 | 設定箇所                                  | 入力・確認内容                                                              |
| ---- | ----------------------------------------- | --------------------------------------------------------------------------- |
| 1    | ［指定ログイン情報］→［外部ログイン情報］ | ZIP 同梱の `SalesforceApi` とプリンシパルを確認。手動作成時も以下の値を使用 |
| 2    | 認証プロトコル・フロー                    | OAuth 2.0・ブラウザーフロー                                                 |
| 3    | 外部認証 ID プロバイダー                  | `SalesforceApi`                                                             |
| 4    | スコープ                                  | `api refresh_token openid`                                                  |
| 5    | ID 種別                                   | ユーザーごとのプリンシパル                                                  |
| 6    | パラメーター名                            | `SalesforceApiUserPrincipal`                                                |
| 7    | ［指定ログイン情報］                      | `SalesforceApi` を作成または編集                                            |
| 8    | URL・外部ログイン情報                     | `https://xxxx.my.salesforce.com`・手順 1 の定義                             |
| 9    | 認証ヘッダーを生成                        | オン                                                                        |
| 10   | HTTP 本文の数式を許可                     | **オン**                                                                    |

| 確認項目             | 内容                                                                                                            |
| -------------------- | --------------------------------------------------------------------------------------------------------------- |
| デプロイ後の事前承認 | アプリの［ポリシー］→［選択済みの権限セット］で ObjectExplorerAccess を指定。［選択済みプロファイル］は選択なし |
| プリンシパルアクセス | `SalesforceApi-SalesforceApiUserPrincipal` を有効化                                                             |
| 導入確認時           | 権限セットグループ `AdminToolkitAccess` で確認                                                                  |
| 利用者本人の操作     | ［オブジェクトエクスプローラー］を開き、［認証］が表示されたらアクセスを許可                                    |
| 認証後               | タブに戻り、オブジェクトの検索欄が表示されることを確認                                                          |
| トークン失効後       | 同じ利用者が再ログインせずに項目のデータ分類を取得できることを確認                                              |

---

## 組織エクスプローラー

### タブと利用権限

| 項目     | 内容                                         |
| -------- | -------------------------------------------- |
| 用途     | ロール階層・上司階層から所属ユーザーを確認   |
| 表示範囲 | 実行者が参照できるユーザー・ロール・項目のみ |

---

## Sandboxマスキング

| 項目     | 内容                                                                                                            |
| -------- | --------------------------------------------------------------------------------------------------------------- |
| 対象環境 | スクラッチ組織・Sandbox                                                                                         |
| 実行者   | カスタム権限 `RunSandboxMasking` を持つ標準システム管理者                                                       |
| 操作     | Admin Toolkit の［Sandboxマスキング］からバッチを開始すると、顧客・活動・追加指定したオブジェクトのデータを更新 |
| 結果     | 実行者の Chatter フィードに投稿。Chatter 無効時・投稿失敗時は標準の Apex ジョブで確認                           |

---

## 設定変更履歴エクスプローラー

### タブと利用権限

| 項目       | 内容                                           |
| ---------- | ---------------------------------------------- |
| 用途       | 設定変更履歴を月単位で検索・分析し、CSV に出力 |
| 必要な権限 | 「設定変更履歴を参照」                         |

---

## ユーザー作成アシスタント

### タブと利用権限

| 項目         | 内容                                                                                                    |
| ------------ | ------------------------------------------------------------------------------------------------------- |
| 入口         | Admin Toolkit の［ユーザー作成アシスタント］タブ                                                        |
| 用途         | 既存ユーザーを参照して新規作成。権限セット・グループの割り当てを引き継ぎ可能                            |
| 必要な権限   | 「設定・定義を参照」「ユーザーの管理」、User の参照・作成・編集。引き継ぎには対応する割り当て権限も必要 |
| 作成         | 両列の下の白いフッターで［ユーザーを作成］を押し、確認画面で対象と選択内容を照合                        |
| 保存時の選択 | コピー元の無効化、作成先へのパスワードリセット通知                                                      |

---

## Apexバッチエクスプローラー

| 項目             | 内容                                               |
| ---------------- | -------------------------------------------------- |
| 必要な権限       | 「設定・定義を参照」                               |
| ジョブ予定       | 予約、Cron 式、予約タイムゾーンを一覧と CSV で確認 |
| ジョブ履歴       | 実行履歴を確認                                     |
| Batch・Scheduler | クラス定義を確認                                   |
| 更新             | ヘッダー右端の［更新］で選択中の一覧を再取得       |
| CSV 出力         | 各タブで表示列と同じ順序で全件を保存               |

---

## ログイン履歴エクスプローラー

| 項目                 | 内容                                           |
| -------------------- | ---------------------------------------------- |
| 用途                 | ログイン履歴の検索・集計・CSV 出力             |
| 必要な権限           | 「ログイン履歴の監視」または「ユーザーの管理」 |
| `AdminToolkitAccess` | 「ログイン履歴の監視」を含む                   |

---

## リリース対象資材一覧

`admin-toolkit.zip` の `package.xml`（API 68.0）に準拠。LWC はバンドル単位で集計し、Apex テストも含む。「—」は独立した表示名のない資材。

| 種別                     |    件数 |
| ------------------------ | ------: |
| CustomApplication        |       1 |
| CustomTab                |       9 |
| LightningComponentBundle |      23 |
| ApexClass                |     122 |
| CustomPermission         |       2 |
| ExternalCredential       |       2 |
| PermissionSet            |      10 |
| PermissionSetGroup       |       1 |
| **合計**                 | **170** |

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
| —                              | `csvExportModal`                   | LightningComponentBundle | 共通                           | CSV出力の確認・進捗      |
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
| —      | `OAuthTokenIssuanceResultTest`            | ApexClass | OAuthトークン発行              | `OAuthTokenIssuanceResult` のテスト            |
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
| —      | `SandboxMaskingManualFieldServiceTest`    | ApexClass | Sandboxマスキング              | `SandboxMaskingManualFieldService` のテスト    |
| —      | `SandboxMaskingObjectService`             | ApexClass | Sandboxマスキング              | 対象オブジェクトを扱う                         |
| —      | `SandboxMaskingObjectServiceTest`         | ApexClass | Sandboxマスキング              | `SandboxMaskingObjectService` のテスト         |
| —      | `SandboxMaskingPreviewWrapper`            | ApexClass | Sandboxマスキング              | 入出力データを保持する                         |
| —      | `SandboxMaskingPreviewWrapperTest`        | ApexClass | Sandboxマスキング              | `SandboxMaskingPreviewWrapper` のテスト        |
| —      | `SandboxMaskingSelector`                  | ApexClass | Sandboxマスキング              | データを照会する                               |
| —      | `SandboxMaskingSelectorTest`              | ApexClass | Sandboxマスキング              | `SandboxMaskingSelector` のテスト              |
| —      | `SandboxMaskingService`                   | ApexClass | Sandboxマスキング              | 機能の処理を実行する                           |
| —      | `SandboxMaskingServiceTest`               | ApexClass | Sandboxマスキング              | `SandboxMaskingService` のテスト               |
| —      | `SandboxMaskingStandardRules`             | ApexClass | Sandboxマスキング              | 標準のマスキングルール                         |
| —      | `SandboxMaskingStandardRulesTest`         | ApexClass | Sandboxマスキング              | `SandboxMaskingStandardRules` のテスト         |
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

| ラベル                         | API名                      | 種別               | 対象機能                       | 備考                     |
| ------------------------------ | -------------------------- | ------------------ | ------------------------------ | ------------------------ |
| 外部クライアントアプリ認証管理 | `ExternalClientAppManager` | ExternalCredential | 外部クライアントアプリ認証管理 | 接続設定は導入手順を参照 |
| Salesforce API                 | `SalesforceApi`            | ExternalCredential | オブジェクトエクスプローラー   | 接続設定は導入手順を参照 |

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
