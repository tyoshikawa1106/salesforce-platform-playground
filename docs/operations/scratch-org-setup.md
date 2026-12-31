# Scratch Org セットアップ

## 概要

通常は[一括実行](#一括実行)で Scratch Org を作成し、OAuth 設定、権限セットの割り当て、Apex 全件テストまで進める。テストデータの投入は任意。

[パッケージの追加](#パッケージの追加)、アプリの枠だけの作成、テストの省略、失敗後の再開には[個別実行](#個別実行)を使う。

---

## 前提条件

1. リポジトリのルートで `sf org list` を実行し、使用する Dev Hub と既存の alias を確認する。スクリプトは既定の Dev Hub を使う。
2. [作成定義](../../config/project-scratch-def.json)と[実行設定](../../scripts/scratch-org/scratch-org.json)で機能、alias、有効日数を確認する。個人環境の alias や認証情報はコミットしない。既定の alias は `scratch-org`。同じ日に複数作成する場合はユーザーに確認した別名を `--alias` で指定する。
3. [初期反映用 manifest](../../manifest/rebuild-scratch-org.xml) の対象をローカルに揃える。OAuth 設定を含める場合は、[外部クライアントアプリ用 manifest](../../manifest/rebuild-scratch-org-external-client-apps.xml) の Git 管理外の定義も必要になる。[管理スクリプトの仕様](../specifications/scripts/scratch-org-management/index.md#処理詳細)で取得範囲を確認する。
4. [組織操作ルール](operation-rules.md)と[テストと解析の実行確認](../development/agent-development-rules.md#テストと解析の実行確認)に従い、対象組織と承認済みの工程を確認する。

作成定義や Dev Hub を変更するときは[機能と設定の選定](scratch-org-definition-feature-rules.md)、反映範囲の変更や取得には[manifest 運用ルール](scratch-org-manifest-rules.md)を参照する。個人取引先を検証する場合は `PersonAccounts` を有効にする。定義や Dev Hub の変更時は作成結果を PR とログに残す。Scratch Org 専用のソースディレクトリは作らない。

---

## セットアップ

### 一括実行

**データ投入の確認より前に `RunLocalTests` が自動で始まる。** 全件テストが未承認または省略の場合は個別実行を選ぶ。

```sh
node scripts/scratch-org/setup.js
```

テスト成功後、表示された接続先を確認する。標準データと[ロール・ユーザーの追加](test-data-import.md#組織エクスプローラー)は別々に確認される。依頼された投入だけ `y` または `Y` で承認する。投入を見送っても作成済みの組織と設定は残る。

### 個別実行

`<scratch-org-alias>` を作成時の別名に置き換え、承認された工程を順に実行する。各工程の成功を確認してから次に進む。

| 手順 | 操作                                                                                                                   | コマンド                                                                                                         |
| ---- | ---------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------- |
| 1    | 組織を作成                                                                                                             | `node scripts/scratch-org/steps/create.js --alias <scratch-org-alias>`                                           |
| 2    | 必要な場合のみ[パッケージを追加](#パッケージの追加)                                                                    | `sf package install --package <package-version-id> --target-org <scratch-org-alias> --wait 30 --publish-wait 30` |
| 3    | 初期反映。枠だけの場合は末尾に `--shells-only` を追加                                                                  | `node scripts/scratch-org/steps/deploy.js --alias <scratch-org-alias>`                                           |
| 4    | 外部クライアントアプリと OAuth 設定を反映。枠だけの場合はこのコマンドを省き、[アプリ本体のみ作成](#アプリ本体のみ作成) | `node scripts/scratch-org/steps/deploy-external-client-apps.js --alias <scratch-org-alias>`                      |
| 5    | 権限セットと権限セットグループを割り当て                                                                               | `node scripts/scratch-org/steps/assign-permission-set.js --alias <scratch-org-alias>`                            |
| 6    | [Apex 全件テスト](operation-rules.md#scratch-org-での全件実行)                                                         | `node scripts/scratch-org/steps/run-apex-tests.js --alias <scratch-org-alias>`                                   |
| 7    | 依頼がある場合のみテストデータを投入                                                                                   | `node scripts/scratch-org/steps/import-test-data.js --alias <scratch-org-alias>`                                 |

手順 3 は反映実行者の権限も準備するため、manifest の直接デプロイで代替しない。

手順 5 に進む条件は、アプリの作成方法によって異なる。

- **OAuth 設定を含む場合**は、手順 4 で `ExternalClientAppManagerAccess` と `ObjectExplorerAccess` の反映、OAuth ログイン情報の登録まで成功したことを確認する。
- **アプリ本体のみの場合**は、[アプリ本体のみ作成](#アプリ本体のみ作成)で API 名と表示名を確認する。OAuth ログイン情報の登録は不要。

一括実行と手順 5 では、作成ユーザーに権限セットグループ `AdminToolkitAccess` を割り当てる。既存の Scratch Org で Admin Toolkit が表示されない場合は、手順 5 を再実行して不足分を付与する。

#### パッケージの追加

パッケージは自動で引き継がれない。作成前に比較元の組織でインストール済みのパッケージとライセンスを確認し、必要なバージョンの ID（`04t` で始まる値）を控える。手順 2 のインストール先には作成した Scratch Org を指定する。

```sh
sf package installed list --target-org <source-org-alias>
sf data query \
    --query "SELECT NamespacePrefix, Status, AllowedLicenses, UsedLicenses FROM PackageLicense" \
    --target-org <source-org-alias>
```

#### アプリ本体のみ作成

手順 3 で `--shells-only` を指定すると、`ExternalClientAppManagerAccess` と `ObjectExplorerAccess` から外部認証のプリンシパルへのアクセスを除いて反映する。手順 4 では以下を実施する。

1. 外部クライアントアプリ用 manifest の `ExternalClientApplication` と対象組織の一覧を比較する。ローカルにない定義は認証済みの Dev 組織から必要な本体だけを取得する。取得ファイルや認証情報、組織固有値はコミットしない。

```sh
sf org list metadata --metadata-type ExternalClientApplication --target-org <scratch-org-alias>
```

2. 未作成のアプリだけを指定する。複数の場合は `--metadata` を繰り返す。既存のソースを使い、dry-run が成功した範囲だけを同じ指定で反映する。

```sh
sf project deploy start --metadata 'ExternalClientApplication:<api-name>' --target-org <scratch-org-alias> --dry-run --wait 30
sf project deploy start --metadata 'ExternalClientApplication:<api-name>' --target-org <scratch-org-alias> --wait 30
```

3. 対象組織で API 名と表示名を確認する。OAuth 設定、ポリシー、認証情報の登録、疎通確認はこの手順に含めない。

---

## 動作確認

次の条件をすべて満たしたら再現確認を完了とする。

- 初期反映と権限の割り当てが成功し、作成ユーザーのアプリケーションランチャーに Admin Toolkit が表示される。
- 割り当て後の `RunLocalTests` が成功した。
- データ投入を依頼された場合は、[投入結果と確認用 SOQL](test-data-import.md#実行結果の確認) で依頼されたデータを確認した。

画面確認には `sf org open --target-org <scratch-org-alias> --browser chrome` を使う。

テストが承認待ちの場合は再現確認を保留する。明示的に省略した場合は再承認を求めず、承認済み工程の結果と「テスト未実行（省略）、再現確認未完了」を分けて報告する。

報告には作成定義、alias、反映・テスト結果、未実行の工程と理由、再現できなかった設定や文書・メタデータに反映すべき差分を記載する。実ユーザー名や組織固有 URL は記載しない。Scratch Org の成功は他組織への反映結果と区別する。

---

## 削除

削除は明示依頼がある場合だけ行う。必要な変更を保存し、`sf org list` で種別、alias、ユーザー名、有効期限を照合してから実行する。

```sh
node scripts/scratch-org/delete.js --alias <scratch-org-alias>
```

削除後に `sf org list` で対象が一覧から消えたことを確認する。

---

## トラブルシューティング

| 状況                     | 対応                                                                                                                                                                              |
| ------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 作成後に途中で停止       | 一括実行は新規作成から始まる。作成済みの alias と完了した工程を確認し、原因を解消して[個別実行](#個別実行)で再開する。テスト結果が不明な場合は下記の手順を優先する。              |
| 枠のみの作成で反映に失敗 | アプリごとに原因を確認する。対象組織の設定画面で作成できる場合は未作成の本体だけを元の定義に沿って作成し、作成できない場合は対象と理由を報告する。                                |
| テスト失敗・結果不明     | データ投入に進まず、再現確認は未完了とする。ID があれば[同じテストランの結果を確認](operation-rules.md#scratch-org-での全件実行)する。ID がなければ、組織上の実行状況を確認する。 |
