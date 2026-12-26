# Scratch Org 再現ルール

## 概要

Scratch Org の構築手順と再現確認の完了条件は、このリポジトリ固有のルールとする。

### 目的別の参照先

| 目的                                          | 参照先                                                           |
| --------------------------------------------- | ---------------------------------------------------------------- |
| 標準構成をまとめて作成する                    | [一括実行](#一括実行)                                            |
| 作成または失敗後の処理を個別実行する          | [作成](#作成)、[反映](#反映)                                     |
| package、alias、Scratch definitionを確認      | [Scratch Org 再現の前提と設定](scratch-org-rebuild-reference.md) |
| 変更の取り込み、manifest の選定、広い dry-run | [Scratch Org manifest 運用ルール](scratch-org-manifest-rules.md) |
| 再現結果を検証する                            | [確認](#確認)                                                    |
| Scratch Org を削除する                        | [削除](#削除)                                                    |

---

## 前提条件

### 実行ルール

Scratch Org は一時環境として扱う。

| 項目        | 内容                                                                                                                              |
| ----------- | --------------------------------------------------------------------------------------------------------------------------------- |
| 作成定義    | `config/project-scratch-def.json` は Scratch Org 作成用の設定として扱う。                                                         |
| CLI         | Salesforce 組織への deploy 先設定とは分けて考える。                                                                               |
| Scratch Org | Scratch Org で再現できない前提が見つかった場合は、設定または docs に残す。                                                        |
| 個人環境    | 個人環境の alias や認証情報をコミットしない。                                                                                     |
| 組織の管理  | Scratch Org 作成、package install、メタデータの反映、Permission Set assign、test data import のどこで失敗したかを分けて報告する。 |
| 再現        | Scratch Org の成功を接続中の Salesforce 組織への deploy 成功として扱わない。                                                      |

### 前提

Scratch Org の作成には Dev Hub が必要。

```sh
sf org list
```

Dev Hub が未設定の場合は、利用する Dev Hub を確認してからログインまたは指定する。
このリポジトリの通常開発で使う Salesforce 組織とは別の前提として扱う。

---

## 実行前の確認

作成前に次を確認する。

| 確認項目                                                                   |
| -------------------------------------------------------------------------- |
| `sfdx-project.json` の package directory と API version                    |
| `config/project-scratch-def.json` の edition、features、settings           |
| Salesforce 組織との差分として明示すべき前提                                |
| Scratch Org に投入するメタデータが `force-app/main/default` に揃っているか |
| 作成に使う alias と duration                                               |
| 再現に必要なパッケージの有無とバージョン                                   |

一括実行または OAuth 設定を含む個別実行では、[外部クライアントアプリ用の manifest](../../manifest/rebuild-scratch-org-external-client-apps.xml) に含まれる Git 管理対象外の定義を、[Scratch Org 管理スクリプトの仕様](../specifications/scripts/scratch-org-management/index.md#処理詳細)に従って実行前にローカルへ用意する。

---

## 実行手順

### AI エージェントによる初期構築

外部クライアントアプリの枠を作る場合は、作成済み Scratch Org で次の順に実行する。

| 手順 | 内容                                                                                                                                                                                                                                 |
| ---- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 1    | 初期反映に `node scripts/scratch-org/steps/deploy.js --alias <scratch-org-alias> --shells-only` を使う。<br>アプリ認証管理とオブジェクトエクスプローラーの権限セットは、外部認証情報のプリンシパルへのアクセスを除いて初期反映する。 |
| 2    | [External Client App の手順](#external-client-app-の扱い)で枠を作成する。                                                                                                                                                            |
| 3    | 同じ alias で `assign-permission-set.js`、`run-apex-tests.js`、`import-test-data.js` のうち承認済みの工程を順に実行する。テストの扱いは[確認](#確認)に従う。                                                                         |

| 項目             | 内容                                                                                                                      |
| ---------------- | ------------------------------------------------------------------------------------------------------------------------- |
| 一括実行         | 一括実行は ECA の OAuth 設定まで反映する別の経路。                                                                        |
| アプリ           | `SalesforceApi` と `ExternalClientAppManager` の一時パッケージでは、本人確認用に `Api, RefreshToken, OpenID` を許可する。 |
| 外部ログイン情報 | 対応する外部ログイン情報のスコープが `api refresh_token openid` と一致しない場合は反映を中止する。                        |

### 一括実行

通常の Scratch Org 準備は、固定の `sf` コマンドとテストデータ投入コマンドを順に実行するスクリプトで行う。

一括実行では、テストデータ投入の確認より前に Apex の `RunLocalTests` が自動で開始される。[テストと解析の実行確認](../development/agent-development-rules.md#テストと解析の実行確認)に従い、開始前に作成予定の Scratch Org と Apex テストの全件実行が承認範囲に含まれることを確認する。テストが未承認または省略の場合は、一括実行を使わず、承認済みの工程だけを個別に実行する。

| 手順 | 内容                                                 |
| ---- | ---------------------------------------------------- |
| 1    | Scratch Org を作成する。                             |
| 2    | manifest を`NoTestRun`で deploy する。               |
| 3    | 設定に含まれる外部クライアントアプリを反映する。     |
| 4    | Scratch Org ユーザー用 Permission Set を割り当てる。 |
| 5    | Apex の `RunLocalTests` を実行し、完了を確認する。   |
| 6    | 標準オブジェクトのテストデータを投入する。           |

| 項目         | 内容                                                                                                                                      |
| ------------ | ----------------------------------------------------------------------------------------------------------------------------------------- |
| 設定         | alias、duration、manifest、Permission Set、import plan は `scripts/scratch-org/scratch-org.json` で定義する。                             |
| テストデータ | 最後のテストデータ投入では、作成済み Scratch Org の接続情報と組織種別を表示し、次の承認入力を待つ。`y`または`Y`の場合だけ投入を開始する。 |

```text
この接続組織で続行しますか？ [y/N]:
```

承認しなかった場合はテストデータを投入せず、一括実行を正常終了する。作成、メタデータ反映、Permission Set割り当てまでの結果は自動で取り消さない。

```sh
node scripts/scratch-org/setup.js
```

| 項目     | 内容                                                                                                                                                                                                 |
| -------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| alias    | `--alias` は作成する Scratch Org の別名を指定する。省略時は `scratch-org.json` の `alias` を使う。                                                                                                   |
| 失敗時   | 一括実行を停止する。再開手順は[エラー時の対応](#エラー時の対応)を参照する。                                                                                                                          |
| 各段階   | 一括実行の各ステップは `scripts/scratch-org/steps/` で管理し、`setup.js` は作成結果のユーザー名を各ステップの `--alias` に渡す。ユーザー名を取得できない場合は、作成時の別名で再解決せずに停止する。 |
| 実行方法 | `setup.js` は引数なし、または`--alias <alias>`を指定して実行する。<br>`--help`または`-h`は使用方法だけを表示し、未知の引数がある場合はSalesforce CLIを呼び出さずエラー終了する。                     |
| 接続先   | alias、Dev Hub、package install、途中確認などを変える場合は、`scratch-org.json`、`--alias`、または次の手順の個別 `sf` コマンドを確認する。                                                           |

### 作成

Scratch Org を作成する。

```sh
sf org create scratch --definition-file config/project-scratch-def.json --alias <scratch-org-alias> --duration-days 7
```

スクリプト実行時の alias 生成ルールは `scripts/scratch-org/scratch-org.json` と `scripts/scratch-org/internal/context.js` で扱う。
Dev Hub を明示する必要がある場合は、確認済みの Dev Hub を `--target-dev-hub` で指定する。

```sh
sf org list
```

alias、状態、有効期限は `sf org list` で確認する。
追加情報が必要な場合だけ `sf org display --target-org <scratch-org-alias>` を使い、報告には実ユーザー名や org 固有 URL を書かない。

### 反映

外部クライアントアプリの枠だけを作成する場合は、[枠だけを作成する手順](#ai-エージェントによる初期構築)に従い、初期反映時に `--shells-only` を指定する。

#### OAuth 設定を含む通常構築

| 項目     | 内容                                                                                                                                                 |
| -------- | ---------------------------------------------------------------------------------------------------------------------------------------------------- |
| 初期反映 | 初期反映には専用のスクリプトを使う。<br>manifest を直接 `sf project deploy start` に渡すと、反映実行者の権限準備と一時パッケージの補正が行われない。 |
| manifest | `manifest/rebuild-scratch-org.xml` を `NoTestRun` で反映する。                                                                                       |

```sh
node scripts/scratch-org/steps/deploy.js --alias <scratch-org-alias>
```

実行先の取引先に `IsPersonAccount` 項目がある場合、取引先の参照を付与する権限セットには、取引先責任者の参照も一時パッケージで補う。完全な OAuth 構築では後段で反映する権限セットにも同じ条件を適用する。

初期反映が成功したら、同じ Scratch Org に外部クライアントアプリ、OAuth 設定、接続定義と、関連する権限セット `ExternalClientAppManagerAccess`、`ObjectExplorerAccess` を反映する。

```sh
node scripts/scratch-org/steps/deploy-external-client-apps.js --alias <scratch-org-alias>
```

OAuth ログイン情報の登録まで成功したら、[Permission Set 割り当て](#permission-set-割り当て)に進む。失敗した場合は割り当てに進まず、[エラー時の対応](#エラー時の対応)に従う。

#### 反映範囲

| 項目         | 内容                                                                                                     |
| ------------ | -------------------------------------------------------------------------------------------------------- |
| 対象         | 初期反映の対象は `manifest/rebuild-scratch-org.xml` の各 `types` にある `name` と `members` で確定する。 |
| 一覧の範囲   | 次の表は `force-app/main/default` 配下のソースの場所を示す。                                             |
| ディレクトリ | 各ディレクトリのうち、manifest で指定されたメンバーだけを反映する。                                      |

| 用途                                                   | ソースディレクトリ                                                                                       |
| ------------------------------------------------------ | -------------------------------------------------------------------------------------------------------- |
| Apex、トリガー、Visualforce、LWC                       | `classes`、`triggers`、`pages`、`lwc`                                                                    |
| カスタムアプリケーション、カスタムタブ、画面構成       | `applications`、`tabs`、`flexipages`、`homePageLayouts`、`layouts`、`quickActions`                       |
| オブジェクト、項目、リストビュー、入力規則、Web リンク | `objects`                                                                                                |
| 権限セット、ロール                                     | `permissionsets`、`roles`                                                                                |
| 自動化、通知、サービス                                 | `flows`、`workflows`、`apexEmailNotifications`、`assignmentRules`、`autoResponseRules`、`milestoneTypes` |
| データ管理、レポート、トピック                         | `cleanDataServices`、`matchingRules`、`reportTypes`、`topicsForObjects`                                  |
| 接続先、セキュリティ                                   | `iframeWhiteListUrlSettings`、`remoteSiteSettings`、`transactionSecurityPolicies`                        |

#### Scratch Org 専用 source を作らない方針

Scratch Org 専用 source directory は作らない。
初期反映の基準は `force-app/main/default` と `manifest/rebuild-scratch-org.xml` に寄せ、Scratch Org の機能有効化は `config/project-scratch-def.json` で扱う。
Settings や DuplicateRule を Scratch Org 専用に別管理して個別補正すると二重管理になりやすいため、必要な場合は対象のメタデータごとに manifest、scratch definition、または手順 docs で扱う。

#### External Client App の扱い

以下は `--shells-only` で初期反映した場合に、アプリの枠だけを作成する手順。通常構築ではこの手順を省略する。

| 項目       | 内容                                                                                                                                                                              |
| ---------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| アプリの枠 | アプリの枠を再現する場合は、[既存の ECA 用 manifest](../../manifest/rebuild-scratch-org-external-client-apps.xml) の `ExternalClientApplication` に列挙されたアプリを対象にする。 |
| OAuth      | ECA 本体と OAuth 定義は Git 管理対象外。                                                                                                                                          |
| 定義の取得 | 必要な本体の定義が手元にない場合は、認証済み Dev 組織から該当する `ExternalClientApplication` だけを取得する。                                                                    |
| 開発組織   | Dev に存在しないアプリは取得できないため、反映対象と入手元を確認する。                                                                                                            |
| 自動操作   | AI エージェントは次の順に進める。                                                                                                                                                 |

| 手順 | 内容                                                                                                                                                                                                                                                       |
| ---- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1    | CLI の組織一覧で接続先が対象の Scratch Org であることを確認し、アプリ一覧から未作成の API 名を特定する。                                                                                                                                                   |
| 2    | 未作成のアプリだけを `--metadata` に指定し、既存のメタデータに対して `--dry-run` を実行する。<br>複数件は `--metadata` を繰り返す。<br>成功した範囲を同じ指定で実デプロイする。                                                                            |
| 3    | 本体の反映が失敗した場合は、エラーをアプリごとに確認する。<br>既存の CLI 認証で対象 Scratch Org を開き、設定画面に作成機能がある場合は未作成のアプリだけを元の定義に従って設定する。<br>対象組織で作成機能が使えない場合は、失敗した項目と理由を報告する。 |
| 4    | 組織のアプリ一覧で API 名と表示名を確認する。枠の作成はここで完了とする。OAuth 設定、ポリシー、認証情報の登録、疎通確認が必要な場合は別に扱う。                                                                                                            |

```sh
sf org list metadata --metadata-type ExternalClientApplication --target-org <scratch-org-alias>
sf project deploy start --metadata 'ExternalClientApplication:<api-name>' --target-org <scratch-org-alias> --dry-run --wait 30
sf project deploy start --metadata 'ExternalClientApplication:<api-name>' --target-org <scratch-org-alias> --wait 30
```

| 項目     | 内容                                                                                                                                 |
| -------- | ------------------------------------------------------------------------------------------------------------------------------------ |
| 既存環境 | この手順では既存のソースを Salesforce CLI に直接渡す。                                                                               |
| コピー   | メタデータのコピーや加工、ZIP の作成、スクリプトの変更は行わない。                                                                   |
| OAuth    | OAuth 設定とポリシーを含む manifest 全体では、コールバック URL、実行ユーザー、プロファイルなどの組織間差分により失敗することがある。 |
| 認証情報 | Dev の認証情報、組織固有値、取得ファイルは公開リポジトリへ保存しない。                                                               |

#### Permission Set 割り当て

Scratch Org の作成ユーザーには、次のPermission Setを割り当てる。

| 項目                                       | 内容                                                                                                            |
| ------------------------------------------ | --------------------------------------------------------------------------------------------------------------- |
| `SalesforceApplication`                    | Salesforce アプリとタブの表示、標準オブジェクトの参照、Apex クラスの実行                                        |
| `AccountDataQualityScanAccess`             | 取引先データ品質スキャンの状態取得と実行                                                                        |
| `AccountDeleteAccess`                      | 取引先一括削除のApex実行権限と取引先の参照・編集・削除権限                                                      |
| `AccountMassUpdateAccess`                  | 取引先一括更新タブの表示とApex入口の実行                                                                        |
| `AccountPdfExportAccess`                   | 取引先PDF出力のApex入口とVisualforceページ                                                                      |
| `CaseEmailMessageListAccess`               | ケースメール一覧のApex入口                                                                                      |
| `ExternalClientAppManagerAccess`           | 外部クライアントアプリ認証管理のApex入口・タブ、アプリの事前承認とプリンシパルアクセス（API管理権限は別途管理） |
| `HerokuPlaygroundIntegrationAccess`        | Herokuプレイグラウンド連携の事前承認                                                                            |
| `HerokuPlaygroundIntegrationPerUserAccess` | Herokuプレイグラウンド連携（本人認証）の事前承認                                                                |
| `SampleIntegrationAccess`                  | サンプル連携の事前承認                                                                                          |
| `SampleIntegrationPerUserAccess`           | サンプル連携（本人認証）の事前承認                                                                              |
| `ObjectExplorerAccess`                     | 構造参照・分類参照編集のApex入口とタブ、Salesforce API の事前承認とプリンシパルアクセス                         |
| `ObjectMetricsOverviewAccess`              | 件数サマリーと配下のレコード検索のApex入口                                                                      |
| `ObjectRecordSearchAccess`                 | レコード検索のApex入口                                                                                          |
| `OrgExplorerAccess`                        | 組織エクスプローラーのApex入口とタブ                                                                            |
| `OAuthTokenIssuanceAccess`                 | OAuthトークン発行のApex入口とタブ                                                                               |
| `TestDataDeleteAccess`                     | テストデータ一括削除のApex入口とタブ                                                                            |
| `UserCreateAssistantAccess`                | ユーザー作成アシスタントのApex入口とタブ                                                                        |
| `UserLocaleSettingsAccess`                 | 「ユーザーロケール更新」の Apex クラス実行権限                                                                  |

| 項目     | 内容                                                                                                                                                                           |
| -------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 割り当て | 自動割り当ての対象は `scripts/scratch-org/scratch-org.json` の `permissionSets` で管理し、スクリプトはメタデータの反映後に有効な直接割り当てを照合し、不足分だけを割り当てる。 |
| 失敗時   | 一部でも失敗した場合は後続のテストデータ投入へ進まない。                                                                                                                       |
| 手動実行 | 手動で個別実行する場合も同じ権限セットを割り当てる。                                                                                                                           |

```sh
node scripts/scratch-org/steps/assign-permission-set.js --alias <scratch-org-alias>
```

割り当て結果の成功を確認する。取引先一括削除・一括更新のデータ権限は既存の設定に従い、権限セットの割り当てだけで更新・削除処理は開始しない。

#### 反映しない metadata

この manifest で反映しない主なメタデータ:

| 反映対象外のメタデータ                                                                                                     |
| -------------------------------------------------------------------------------------------------------------------------- |
| 標準 Profile                                                                                                               |
| 組織固有または機能前提が強い Settings                                                                                      |
| 標準 namespace の CustomApplication / AppMenu                                                                              |
| 空の SharingRules                                                                                                          |
| Translations                                                                                                               |
| ManagedContentType                                                                                                         |
| External Client App OAuth 系メタデータのうち、OAuth link や配信状態に依存するもの                                          |
| Settings のうち、未有効化機能、証明書、EmailTemplate、Data Cloud、Territory などの前提で Scratch Org deploy に失敗するもの |
| SAML SSO など組織固有の認証設定                                                                                            |
| Salesforce 組織から取得したままの DuplicateRule                                                                            |
| Scratch Org で有効化できない標準オブジェクトの Topics for Objects                                                          |

これらは Salesforce 組織から取得できても、Scratch Org では標準アプリ参照、未有効化機能、更新不可コンポーネント、実行ユーザーや証明書などの組織固有前提により dry-run で失敗することがある。
必要な機能だけを作成時の設定や個別の操作で有効にし、反映範囲は manifest で絞る。

---

## 実行結果の確認

### 確認

依頼された工程の完了と、Scratch Org の再現確認の完了を分けて判定する。一括実行と個別実行の両方に適用する。

| 権限セット割り当て後の `RunLocalTests` | 判定                                                                                                                                                                     |
| -------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 成功                                   | 以下の確認項目をすべて満たした場合に、再現確認を完了とする。                                                                                                             |
| ユーザーが明示的に省略                 | テストは「未実行（省略）」と記録する。承認済みの工程がすべて成功したら「依頼範囲は完了、Scratch Org の再現確認は未完了」と報告する。同じ依頼で再承認や再実行を求めない。 |
| 承認待ち                               | テストを開始せず、再現確認は保留とする。未回答を省略と扱わない。                                                                                                         |
| 失敗・結果不明                         | テストデータの投入へ進まず、再現確認は未完了とする。失敗や結果不明を省略に変更しない。                                                                                   |

再現確認のために `RunLocalTests` だけを実行する場合は、[Scratch Org での全件実行](org-operation-rules.md#scratch-org-での全件実行)に従う。

再現確認では、初期反映対象を変更した場合も含めて次の項目を確認する。

| 確認項目                                                                   |
| -------------------------------------------------------------------------- |
| `manifest/rebuild-scratch-org.xml` の deploy が成功すること                |
| Scratch Org ユーザーに必要な Permission Set が割り当てられていること       |
| テストデータ投入を依頼された場合は、投入 script と確認 SOQL が成功すること |

通常は `node scripts/scratch-org/setup.js` の実行結果、またはこのページの個別 `sf` コマンドの実行結果で準備内容をまとめる。

組織をブラウザで確認する場合:

```sh
sf org open --target-org <scratch-org-alias> -b chrome
```

### 報告ルール

一部の工程だけを実施した場合も、[確認](#確認)の判定に従って次の該当項目を報告する。

| 報告項目                                              |
| ----------------------------------------------------- |
| 作成に使った scratch definition                       |
| Scratch Org の alias                                  |
| 依頼範囲の完了状況と Scratch Org の再現確認の完了状況 |
| deploy とテストの実行結果、未実行の工程と理由         |
| 再現できなかったメタデータや組織設定                  |
| docs またはメタデータに反映すべき差分                 |

---

## エラー時の対応

作成時に表示された alias と完了済みの工程を確認し、失敗した工程から個別に再開する。

---

## 削除

| 項目  | 内容                                                                                                                                               |
| ----- | -------------------------------------------------------------------------------------------------------------------------------------------------- |
| 対象  | Scratch Org の削除は、ユーザーの明示依頼がある場合だけ実行する。<br>削除前に、必要なメタデータや確認結果がリポジトリ側に反映されているか確認する。 |
| alias | 対象の alias、状態、有効期限を確認する。                                                                                                           |

```sh
sf org list
```

対話確認付きで削除する。

```sh
sf org delete scratch --target-org <scratch-org-alias>
```

同じ確認付き削除はスクリプトでも実行できる。
削除対象の取り違えを避けるため、削除スクリプトでは `--alias` を必ず指定する。

```sh
node scripts/scratch-org/delete.js --alias <scratch-org-alias>
```

自動化や明示的に削除対象を確認済みの場合は、確認プロンプトを省略できる。

```sh
sf org delete scratch --target-org <scratch-org-alias> --no-prompt
```

削除後に一覧から消えたことを確認する。

```sh
sf org list
```

削除対象の alias は個人環境の値。
複数の Scratch Org がある場合は、`sf org list` で `Type`、`Alias`、`Username`、`Expires` を見て、削除対象を取り違えないようにする。
