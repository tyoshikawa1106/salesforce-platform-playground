# リポジトリ固有の開発ルール

`salesforce-platform-playground` の開発時に[共通ルール](agent-development-rules.md)と併用する。以下の設定、例外、コマンドはこのプロジェクトに限って適用する。

## 基本方針

### 外部パッケージの改変禁止

- 隔離環境での検証を含め、外部パッケージのソースや配布物を独自に書き換えない。互換パッチの作成・適用、インストール時の書き換え、独自の代替実装を禁止する。この改変禁止に例外は認めない。
- 依存更新には公式リリースを使い、親パッケージの対応範囲を超えるバージョンを強制しない。互換性のある修正版がない場合は、影響する機能、残るリスク、上流の対応状況を報告する。
- 既存のパッチや依存固定を外す場合も、先に隔離環境で機能と監査結果を比較する。脆弱性の再発や機能への影響があれば、内容を説明し、ユーザーの明示承認を得るまで作業環境に反映しない。

### 作業別の参照先

| 作業内容                                                                                                                                                              | 詳細ルール                                                                                     |
| --------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------- |
| Issue、PR、マージ、依存更新、Project、Milestone、Release、CI                                                                                                          | [リポジトリ固有 GitHub 運用ルール](github-repository-rules.md)                                 |
| Salesforce 組織への接続、画面確認・CSV 出力などの読み取り操作、実装・metadata 変更時の組織検証要否判断、push 前の組織検証、validate・deploy・retrieve・組織上のテスト | [組織操作ルール](../deployment/org-operation-rules.md)                                         |
| metadata の削除                                                                                                                                                       | [メタデータ削除ルール](../deployment/metadata-deletion-rules.md)                               |
| Scratch Org の作成、再現、削除                                                                                                                                        | [Scratch Org 再現ルール](../deployment/scratch-org-rebuild-rules.md)                           |
| Scratch Org のパッケージ、alias、作成時の前提の確認                                                                                                                   | [Scratch Org 再現の前提と設定](../deployment/scratch-org-rebuild-reference.md)                 |
| Scratch Org の features・settings の選定                                                                                                                              | [Scratch Org definition feature ルール](../deployment/scratch-org-definition-feature-rules.md) |
| Scratch Org の初期反映、変更の取得、別組織への反映に使う manifest の選定                                                                                              | [Scratch Org manifest 運用ルール](../deployment/scratch-org-manifest-rules.md)                 |
| テストデータ投入、seed の追加・変更                                                                                                                                   | [テストデータ投入手順](../deployment/test-data-import.md)                                      |
| テストデータの一括削除                                                                                                                                                | [テストデータ一括削除手順](../deployment/test-data-delete.md)                                  |

組織に接続する検証や配布後の追加操作には上記の組織操作ルールを適用し、既存の検証結果の再利用は[push 前の検証](../deployment/org-operation-rules.md#push-前の検証)に従う。

---

## 個別ルール

### 実装とテスト

| 項目                    | 内容                                                                                                                                                                                                                                                                                                       |
| ----------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 配置                    | デプロイ対象のメタデータ定義は `force-app/main/default` 配下に置く。運用スクリプトの確認対象は `scripts/` 配下とする。                                                                                                                                                                                     |
| Node.js                 | バージョンの確認には `.node-version` を使う。                                                                                                                                                                                                                                                              |
| Apex テスト実行ユーザー | 標準システム管理者としてログインした状態で実行する。[実行ブロック](apex-rules.md#実行ブロック)で使う共通フィールドは原則として `private static User testAdminUser = new User(Id = UserInfo.getUserId());` と宣言する。管理者であることは実行環境の前提とし、この宣言ではログインユーザーの ID を取得する。 |
| テストデータ            | 既存の `TestDataFactory` の呼び出しは `TestDataFactoryTest` に限る。                                                                                                                                                                                                                                       |
| アクセシビリティ        | 重要な LWC テストでは対象 DOM に対して `toBeAccessible()` で検証する。                                                                                                                                                                                                                                     |

### データテーブル

[共通の開発ルール](agent-development-rules.md#データテーブル)と[一覧の共通仕様](../specifications/lwc/index.md#データテーブル)を適用する。表の種類に応じて `salesforceApiUtils` を次のように使う。

| 種類               | 実装                                                                                                            |
| ------------------ | --------------------------------------------------------------------------------------------------------------- |
| 標準データテーブル | 検索やページ移動で表を再生成する場合は、`DatatablePreferences` で列操作と手動の幅変更を復元する。               |
| SLDS の表          | 列設定、ドラッグ、キーボード操作には `TableColumnsMixin` を再利用し、画面離脱時に `cancelColumnDrag()` を呼ぶ。 |

### アプリケーションと権限

| 項目                   | 内容                                                                                                                                                                                                                      |
| ---------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 既定のアプリ           | アプリケーションは自作の`Salesforce`を表示し、デフォルトにする。                                                                                                                                                          |
| 標準システム管理者     | 標準システム管理者プロファイルでは`AdminToolkit`も表示する。                                                                                                                                                              |
| その他のプロファイル   | その他のプロファイルでは`Salesforce`だけを表示する。                                                                                                                                                                      |
| ライセンスの制約       | カスタムアプリを利用できないライセンスではこの設定を強制せず、プラットフォームが許可する設定を維持する。                                                                                                                  |
| 命名の例外             | 標準オブジェクトの参照権限なども含む `SalesforceApplication` とデプロイ用の `ScratchOrgMetadataDeployer` は[権限セットと権限セットグループの命名](metadata-rules.md#権限セットと権限セットグループの命名)の対象外とする。 |
| 外部クライアントアプリ | 組織内の共用 API アクセスには表示名 `Salesforce API`、API 参照名 `SalesforceApi` を使う。                                                                                                                                 |

### メタデータの一括取得

| 項目             | 内容                                                                                                                                                                                                   |
| ---------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 関連メタデータ   | [取得対象](metadata-rules.md#取得対象)に従い、Profile の権限は `manifest/retrieve-profile.xml`、翻訳は `manifest/retrieve-translations.xml` で取得する。                                               |
| 取得単位         | applicationとorganizationのメタデータは、1回のretrieveが10,000ファイルを超えないよう、責務別のretrieve用manifestに分ける。                                                                             |
| 取得定義と実行順 | 分割manifestを取得定義の正本とし、実行順は`scripts/metadata/retrieve/retrieve.js`を基準にする。                                                                                                        |
| コマンド         | `npm run sf:retrieve` は、orgへ接続する前に、すべての分割manifestが存在して取得対象を持ち、API versionが`sfdx-project.json`と一致することをローカルで確認する。                                        |
| 取得定義         | `manifest/package.xml` は、Apex、Aura、LWC、静的リソース、Flow を手動で取得する作業用 manifest として扱う。                                                                                            |
| 取得範囲         | retrieve 対象の指定がない場合は、`npm run sf:retrieve`を使い、Salesforce CLI に設定されているDefault Target Orgから`scripts/metadata/retrieve/retrieve.js`に定義したretrieve用manifestを順に取得する。 |
| 一括取得         | 通常の一括retrieveではorg API 呼び出しを追加せず、既存の責務別manifestを1回ずつ取得する。<br>org全体のmetadata typeやcomponent一覧との棚卸しは、必要性と負荷を確認した別タスクとして扱う。             |
| 一括取得時の注意 | 一括取得では、スクリプトが表示するdefault target orgのユーザー名、URL、種別を確認してから続行する。                                                                                                    |

#### 実行結果と停止条件

| 項目       | 内容                                                                                                                                                                                                                                 |
| ---------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| コマンド   | `npm run sf:retrieve` は各manifestを`--wait 120 --json`で実行し、取得component数、source形式の取得ファイル数、Metadata API の取得ファイル数、metadata type別の API ファイル数、所要時間をmanifest単位で表示する。                    |
| コマンド   | 取得に時間がかかる場合は、30 秒ごとに経過時間を表示する。                                                                                                                                                                            |
| Salesforce | Salesforce CLI や Metadata API の警告を表示し、次の manifest の取得に進む。                                                                                                                                                          |
| Salesforce | 取得warningがあるmanifestと、Metadata API の取得ファイル数が1回の上限10,000件に達したmanifestは要確認として最後にまとめ、全manifest実行後に非0で終了する。                                                                           |
| Salesforce | 未完了status、非0の終了状態、解析できない応答など、retrieveを継続できない失敗はそのmanifestで停止する。<br>自動retryや確認目的の再retrieveは行わない。                                                                               |
| 取得定義   | manifest ごとに独立して retrieve を実行し、ローカルファイルを順次更新する。<br>一括トランザクションではないため、途中で失敗しても、それ以前に完了したmanifestの取得結果はローカルに残る。<br>失敗後は再実行前に Git 差分を確認する。 |

---

## 確認事項

### Admin Toolkit の配布 ZIP

[`packages/admin-toolkit.zip`](../../packages/admin-toolkit.zip) は、[配布資材の確認](agent-development-rules.md#配布資材の確認)に従って管理する。
各構成の `package.xml` と実際の収録ファイルを確認する。同じ資材を複数の構成に収録している場合は、該当する構成をすべて同じ PR で更新する。

| 構成                                    | 確認内容                                                                                                   |
| --------------------------------------- | ---------------------------------------------------------------------------------------------------------- |
| `admin-toolkit-all`                     | Sandbox マスキングを含む全機能と共通資材を確認する。                                                       |
| `admin-toolkit-without-sandbox-masking` | Sandbox マスキングのタブと権限セットがアプリケーションと権限セットグループに混入していないことを確認する。 |
| `admin-toolkit-sandbox-masking-only`    | 単体版の収録内容と、README に記載した導入先に必要な共通資材を照合する。                                    |

Apex と LWC の収録ファイルは、末尾改行を含めて `force-app/main/default` の対応ファイルとバイト単位で照合する。
LWC はバンドル内の補助モジュールも確認し、`__tests__` は収録しない。
Metadata API 形式に変換する資材は、構成固有の差分を考慮して確認する。

### Prettier の実行管理

- AI エージェントは開発中の編集を終えたら、検証・デプロイの前に、今回の作業で新規作成・変更した整形対象ファイルをパスで指定して `prettier --write` を実行する。開発依頼に整形を含め、個別の指示や追加承認は求めない。
- LWC 本体と Visualforce ページも開発時に[個別整形](../setup/project-setup.md#lwc-本体と-visualforce-ページの個別整形)する。デプロイ後の再取得を含め、組織から取得した内容は再整形しない。
- 作業前からある他の変更や未編集のファイルを整形対象に加えない。リポジトリ全体の整形は全体を対象とする指示がある場合に限る。
- 整形後の差分を確認し、整形済みの内容で関連する検証を行う。書式チェックは個別・全件ともに自動実行できる。コミット前には通常の整形対象に含まれる変更ファイルを `prettier --check` で確認する。
- コミットや PR 作成の依頼だけで整形を実行しない。コミットフックや取得処理に自動整形を組み込まない。

### 静的解析

| 項目         | 内容                                                                                                                                                                                                                                 |
| ------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| ESLint       | [静的解析](agent-development-rules.md#静的解析)の JavaScript 検査には `npm run lint` を使う。運用スクリプトの対象は `scripts/**/*.js` とする。                                                                                       |
| 個別解析     | Apex・LWC を新規作成または変更した場合は、整形後に対象を限定して Code Analyzer を必ず実行する。個別解析に追加の承認は不要とする。                                                                                                    |
| 実行条件     | `sf code-analyzer run` の `--target` に対象の Apex ファイルと LWC バンドルを明示する。CI と同じ `--rule-selector Recommended --severity-threshold 5` を指定する。                                                                    |
| 完了条件     | 初回デプロイ前に解析の成功と指摘 0 件を確認する。追加修正した対象は再解析し、再デプロイ前にも同じ条件を満たす。デプロイしない場合も実装完了の報告前に最終差分で確認する。                                                            |
| 全件解析     | ローカルの全件解析は[テストと解析の実行確認](agent-development-rules.md#テストと解析の実行確認)に従い、ユーザーの承認を得てから実行する。`npm run code-analyzer` または `npm run code-analyzer:ci` で `force-app` 全体を対象にする。 |
| 結果とログ   | [個別実行](../../logs/code-analyzer/code-analyzer-guide.md#対象を限定した確認)では、`--output-file` の解析結果と `tee` の実行ログをどちらも `logs/code-analyzer/` 配下へ保存する。                                                   |
| 出力先の制限 | リポジトリ直下へ `code-analyzer-results-*` を出力しない。                                                                                                                                                                            |
| SLDS Linter  | ローカルと CI の両方で `npm run lint:slds` を使う。対象は `force-app/main/default/lwc` とする。                                                                                                                                      |

`logs/code-analyzer/` 配下の解析結果ファイルは生成物なので Git 管理しない。

#### PMD の設定

`code-analyzer.yml` の設定と照合する。

| 項目       | 内容                                                                                                                                                                                                                                                                                                                                                       |
| ---------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| ApexDoc    | PMD 標準 `ApexDoc` は `reportProperty=true` がこのリポジトリのプロパティコメント規約と衝突するため、`Recommended` タグを外し、`reportProperty=false` の `ApexDocWithoutProperties` へ置き換える。                                                                                                                                                          |
| Trigger    | PMD 標準 `AvoidLogicInTrigger` は Trigger context 分岐も違反にするため、`Recommended` タグを外し、context 分岐と handler 呼び出しだけを許可する [`TriggerDelegatesToHandler`](../../config/code-analyzer/pmd-ruleset.xml) へ置き換える。Trigger 本体では型名の末尾を `Handler`、変数名を `handler` とし、`handler.` から始まるメソッド呼び出しで委譲する。 |
| 標準ルール | 置換前の標準ルールは無効化せず、明示的な rule selector で比較・再確認できる状態を保つ。                                                                                                                                                                                                                                                                    |

### ローカル検証

[テストと解析の実行確認](agent-development-rules.md#テストと解析の実行確認)と[定期品質チェックと同等のローカルチェック](agent-development-rules.md#定期品質チェックと同等のローカルチェック)に従う。

#### 必須のチェック

Markdown の変更時には文書検証に `npm run docs:check` を使う。

```sh
npm audit --audit-level=high
npm run prettier:verify
npm run docs:check
npm run lint -- --no-error-on-unmatched-pattern
npm run lint:slds
```

`npm run docs:check` は見出しの構造、ローカルリンク、索引からの到達性を確認する。コードフェンスの閉じ忘れや、コードブロック内の `setx PATH` も検出する。仕様と実装の一致は[機能仕様書ルール](specification-rules.md)に従って確認する。

#### 承認された全件実行

次のうち選択されたものだけを実行する。Code Analyzer はローカルでは `npm run code-analyzer`、CI と同じ出力先を使う場合は次の CI 用コマンドを使う。

```sh
npm run code-analyzer:ci
npm run test:scripts
npm run test:unit -- -- --runInBand --passWithNoTests
```
