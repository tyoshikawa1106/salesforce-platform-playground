# Salesforce DX Project

## ドキュメント

| 目的                         | 参照先                                                                 |
| ---------------------------- | ---------------------------------------------------------------------- |
| 手順・ルール・機能仕様を探す | [Docs](docs/index.md)                                                  |
| 開発環境を準備する           | [セットアップ](docs/setup/index.md)                                    |
| Admin Toolkit を導入する     | [配布 ZIP](packages/admin-toolkit.zip)・[導入手順](packages/README.md) |

---

## 開発ルール

| 対象               | 形式                     |
| ------------------ | ------------------------ |
| 作業ブランチ       | `feature/...`            |
| Codex 作業ブランチ | `codex/...`              |
| コミットメッセージ | `<type>: <日本語の要約>` |
| PR タイトル        | `<type>: <日本語の要約>` |

### 変更の種類

| type       | 用途                   |
| ---------- | ---------------------- |
| `feat`     | 機能追加               |
| `fix`      | 不具合修正             |
| `docs`     | ドキュメント変更       |
| `test`     | テスト追加、修正       |
| `refactor` | 振る舞いを変えない整理 |
| `style`    | 見た目や整形の変更     |
| `ci`       | CI 設定の変更          |
| `chore`    | その他の保守作業       |
| `revert`   | 変更の取り消し         |

---

## 技術スタック

- Salesforce DX
- Salesforce CLI
- Node.js 24
- Prettier
- ESLint
- SLDS Linter
- LWC Jest
- Salesforce Code Analyzer

---

## 開発環境

| ツール・環境        | 用途                                 |
| ------------------- | ------------------------------------ |
| Salesforce 開発組織 | 動作確認・組織テスト                 |
| Salesforce CLI      | 組織への接続、メタデータの取得・反映 |
| Git                 | ソース管理                           |
| Node.js 24・npm     | 依存関係の管理、開発コマンドの実行   |
| OpenJDK             | Salesforce Code Analyzer の実行      |
| Python 3.10 以上    | Python スクリプトの実行              |
| Skills CLI          | Agent Skills の取得・更新            |

---

## セットアップ手順

| 手順 | 作業                                                                   | コマンド（プロジェクトルートで実行）                              |
| ---- | ---------------------------------------------------------------------- | ----------------------------------------------------------------- |
| 1    | `package-lock.json` の依存関係をインストール                           | `npm ci`                                                          |
| 2    | 開発組織にログインし、既定の接続先に設定。`<alias>` は組織の別名に置換 | `sf org login web --alias <alias> --set-default --browser chrome` |

---

## 開発コマンド

### Salesforce 組織操作

実行前に Default Target Org、組織種別、操作目的を確認。

#### メタデータ操作

| 操作     | コマンド                 | 実行条件                                                                                                       |
| -------- | ------------------------ | -------------------------------------------------------------------------------------------------------------- |
| 取得     | `npm run sf:retrieve`    | 接続先を確認後に取得                                                                                           |
| **削除** | `npm run sf:destructive` | 接続承認後に dry-run。本番・Developer Edition は追加確認あり。**検証成功後、同じ組織と manifest で実際に削除** |

#### Salesforce 組織テスト

| 対象 | コマンド               | 結果                                   |
| ---- | ---------------------- | -------------------------------------- |
| Apex | `npm run sf:test:apex` | 完了まで監視し、結果とカバレッジを取得 |
| Flow | `npm run sf:test:flow` | 完了まで監視し、結果とカバレッジを取得 |

#### 最新レコードのエクスポートと項目定義の確認

| 項目     | 内容                                                                             |
| -------- | -------------------------------------------------------------------------------- |
| 項目定義 | 以下のクエリで取引先の項目ラベル、API 名、型、長さ、精度、小数点以下の桁数を取得 |
| 取得項目 | `scripts/record-export/config/fields.txt` に API 名を出力順に 1 行ずつ記載       |
| 出力先   | 既定は `export-out/`。変更する場合は `--output` を指定                           |

```sh
# テーブル形式表示
sf data query --use-tooling-api --query "SELECT Label, QualifiedApiName, DataType, Length, Precision, Scale FROM FieldDefinition WHERE EntityDefinition.QualifiedApiName = 'Account' ORDER BY QualifiedApiName"
# CSV形式表示
sf data query --use-tooling-api --query "SELECT Label, QualifiedApiName, DataType, Length, Precision, Scale FROM FieldDefinition WHERE EntityDefinition.QualifiedApiName = 'Account' ORDER BY QualifiedApiName" --result-format csv
# CSV形式表示 (対象組織を指定)
sf data query --use-tooling-api --query "SELECT Label, QualifiedApiName, DataType, Length, Precision, Scale FROM FieldDefinition WHERE EntityDefinition.QualifiedApiName = 'Account' ORDER BY QualifiedApiName" --result-format csv --target-org <alias>
# CSVファイルエクスポート
sf data query --use-tooling-api --query "SELECT Label, QualifiedApiName, DataType, Length, Precision, Scale FROM FieldDefinition WHERE EntityDefinition.QualifiedApiName = 'Account' ORDER BY QualifiedApiName" --result-format csv --output-file export-out/account-fields.csv
```

**取得項目の記入例**

```text
Id
Name
CreatedDate
```

| CSV              | 取得内容                                                                                                 | 途中保存（`.partial.csv`） |
| ---------------- | -------------------------------------------------------------------------------------------------------- | -------------------------- |
| 縦型・プレビュー | メール・電話・FAX・選択リスト・住所・位置情報はサンプル生成。ほかは最新 200 件から探し、空欄のみ個別検索 | 取得・補完のまとまりごと   |
| 横型・実レコード | 直近 2,000 件を項目順に出力。空欄はそのまま                                                              | 全項目が揃ったレコードごと |

```sh
# 項目の登録値をプレビュー用途で取得
npm run sf:export:record-fields-preview -- --object Account
```

```sh
npm run sf:export:records -- --object Account --record-limit 2000
```

**作成日の指定**（日本時間で指定日より前。当日を除き、未指定時は最新から取得）

```sh
npm run sf:export:record-fields-preview -- --object Account --created-before 2026-10-01
npm run sf:export:records -- --object Account --record-limit 2000 --created-before 2026-10-01
```

**レコードタイプの指定**（`<ID>` を個人取引先など対象の ID に置換し、取得・補完を限定）

```sh
# 項目登録値のプレビュー用1レコード取得
npm run sf:export:record-fields-preview -- --object Account --record-type-id <ID>
# 直近レコードを取得
npm run sf:export:records -- --object Account --record-limit 2000 --record-type-id <ID>
```

**出力先の指定と中断後の再開**

```sh
# 出力先を指定して実行
npm run sf:export:record-fields-preview -- --object Account --output export-out/account-preview.csv
npm run sf:export:records -- --object Account --record-limit 2000 --output export-out/account-records.csv
# 中断時は表示された再開コマンドを実行
npm run sf:export:record-fields-preview -- --object Account --output export-out/account-preview.csv --resume
npm run sf:export:records -- --object Account --record-limit 2000 --output export-out/account-records.csv --resume
```

#### テストデータ操作

| 目的                    | コマンド                                         | 注意点                                                                                                 |
| ----------------------- | ------------------------------------------------ | ------------------------------------------------------------------------------------------------------ |
| 投入計画の確認          | `npm run setup:data:dry-run`                     | 組織操作なし                                                                                           |
| テストデータ投入        | `npm run setup:data`                             | 既定の組織と種別を確認後に投入                                                                         |
| Bulk API 2.0 の結果取得 | `npm run data:bulk:results -- --job-id <job-id>` | 完了したジョブの ID を指定。`--` 以降は Salesforce CLI に渡し、結果は `logs/data-bulk-results/` に保存 |

### ローカルテスト

| 目的                                      | コマンド                     |
| ----------------------------------------- | ---------------------------- |
| スクリプト → LWC の順に実行               | `npm test`                   |
| スクリプトの Node.js テスト               | `npm run test:scripts`       |
| LWC の単体テスト                          | `npm run test:unit`          |
| 変更を監視し、関連する LWC テストを再実行 | `npm run test:unit:watch`    |
| Node.js デバッガ用に LWC テストを直列実行 | `npm run test:unit:debug`    |
| LWC テストとカバレッジ出力                | `npm run test:unit:coverage` |

### コードとドキュメントの検査

| 目的                                                  | コマンド                  |
| ----------------------------------------------------- | ------------------------- |
| ESLint（Aura・LWC・運用スクリプト）                   | `npm run lint`            |
| SLDS Linter（LWC）                                    | `npm run lint:slds`       |
| Markdown の構造・リンク・索引・危険なコマンド例を検査 | `npm run docs:check`      |
| 書き換えずに書式を確認                                | `npm run prettier:verify` |
| 対象ファイルを一括整形（全体の整形が必要な場合のみ）  | `npm run prettier`        |

### Salesforce Code Analyzer

| 解析対象                                                                              | コマンド                   | 出力先          |
| ------------------------------------------------------------------------------------- | -------------------------- | --------------- |
| `force-app`（推奨ルール）                                                             | `npm run code-analyzer`    | ローカル確認用  |
| `force-app`（[解析の停止条件](docs/development/agent-development-rules.md#静的解析)） | `npm run code-analyzer:ci` | CI と同じ出力先 |

### ローカル生成ログの削除

| 項目       | 内容                                                                          |
| ---------- | ----------------------------------------------------------------------------- |
| 削除対象   | `logs/` 配下の Git 除外ファイルのみ。`-X` により Git 管理中のログガイドは保持 |
| **実行前** | **削除後は復元不可。必要なログを別の場所に退避**                              |

```sh
git clean -fdX logs
```

### ProfileからPermission Setへの変換

| 目的                                               | コマンド                     |
| -------------------------------------------------- | ---------------------------- |
| プロファイルを権限セットへ変換するメタデータの生成 | `npm run sf:convert:profile` |

---

## AI エージェントスキル

| 項目       | 内容                                                                                        |
| ---------- | ------------------------------------------------------------------------------------------- |
| 配布元     | Salesforce の `forcedotcom/sf-skills`。Apex、Flow、メタデータ、SOQL、テストの参考情報       |
| Git 管理   | 本体は `.agents/skills/`、取得元と識別情報は `skills-lock.json`。通常は追加インストール不要 |
| 適用ルール | 判断・実行条件は `AGENTS.md` と `docs/` を優先                                              |
| 更新       | [自動チェックと手動更新](docs/development/agent-skills-maintenance.md)                      |

### スキルのインストール

| 手順 | 操作                                                                                |
| ---- | ----------------------------------------------------------------------------------- |
| 1    | 必要な場合のみプロジェクトルートで `npx skills add forcedotcom/sf-skills` を実行    |
| 2    | `Need to install` が表示されたら版を確認。`y` で Skills CLI を npm キャッシュに取得 |
| 3    | スキルとエージェントを選び、インストール先にプロジェクトを指定                      |

### Skills CLI

| 目的                                | コマンド               |
| ----------------------------------- | ---------------------- |
| `npx` が使う CLI のバージョンを確認 | `npx skills --version` |

---

## 参考サイト

| サイト                   | リンク                                                                                                              |
| ------------------------ | ------------------------------------------------------------------------------------------------------------------- |
| Salesforce DX            | [Salesforce DX Developer Guide](https://developer.salesforce.com/docs/atlas.ja-jp.sfdx_dev.meta/sfdx_dev)           |
| Salesforce CLI           | [Salesforce CLI](https://developer.salesforce.com/tools/salesforcecli)                                              |
| Lightning Web Components | [Lightning Web Components Developer Guide](https://developer.salesforce.com/docs/platform/lwc/guide)                |
| Lightning Component      | [Lightning Component Reference](https://developer.salesforce.com/docs/platform/lightning-component-reference/guide) |
| Lightning Design System  | [Lightning Design System](https://www.lightningdesignsystem.com/)                                                   |
| Apex                     | [Apex Developer Guide](https://developer.salesforce.com/docs/atlas.ja-jp.apexcode.meta/apexcode)                    |
| SOQL and SOSL            | [SOQL and SOSL Reference](https://developer.salesforce.com/docs/atlas.ja-jp.soql_sosl.meta/soql_sosl)               |
| Metadata API             | [Metadata API Developer Guide](https://developer.salesforce.com/docs/atlas.ja-jp.api_meta.meta/api_meta)            |
| Salesforce Code Analyzer | [Salesforce Code Analyzer](https://developer.salesforce.com/docs/platform/salesforce-code-analyzer/guide)           |
| Data Loader              | [Data Loader Guide](https://developer.salesforce.com/docs/atlas.ja-jp.260.0.dataLoader.meta/dataLoader/)            |
| Salesforce Sample Apps   | [Salesforce Developers Sample Apps](https://github.com/trailheadapps)                                               |
| Agent Skills             | [forcedotcom/sf-skills](https://github.com/forcedotcom/sf-skills)                                                   |
