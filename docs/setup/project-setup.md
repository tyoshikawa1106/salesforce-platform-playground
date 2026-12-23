# プロジェクトのセットアップ

## 概要

開発ツールの導入後に、Salesforce DX プロジェクトの依存関係とローカルの検証環境を整える。

---

## 前提条件

| 項目       | 内容                                            |
| ---------- | ----------------------------------------------- |
| Salesforce | Salesforce CLI が使えること                     |
| Node.js    | Node.js 24.24.0 以上 25 未満 / npm が使えること |
| CLI        | Salesforce 開発組織へログインできること         |

### プロジェクトで採用している値

この文書に記載する version、npm script、formatter の設定は、このリポジトリで現在採用している値。
値を変更する場合は、次の設定ファイルを起点に、参照する docs と CI を同じ変更単位で揃える。

| 対象           | 現在の採用値                                                            | 設定の起点                         | 変更時に揃える範囲                                 |
| -------------- | ----------------------------------------------------------------------- | ---------------------------------- | -------------------------------------------------- |
| Node.js        | `>=24.24.0 <25`（`.node-version` は `24.24.0`）                         | `.node-version`、`package.json`    | CI の `node-version`、README、setup docs           |
| npm scripts    | `package.json` の `scripts` と `lint-staged`                            | `package.json`                     | CI、pre-commit、各 docs に記載したコマンド         |
| Prettier       | 4 spaces、single quote、trailing comma なし、120文字、Apex / XML plugin | `.prettierrc`、`package.json`      | `lint-staged`、整形対象、初回整形差分、setup docs  |
| 参考にした構成 | DreamHouse、E-Bikes、LWC Recipes、Apex Recipes の formatter 関連設定    | `.prettierrc` に採用した現在の設定 | 参考元ではなく、対象プロジェクトで必要な設定を優先 |

---

## セットアップ手順

### 1. 初期セットアップ

npm 依存をインストールする。

```sh
npm ci
```

| 項目             | 内容                                                                                                                                                                                                                             |
| ---------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| npm依存          | `npm ci` は、`package-lock.json` に固定された npm 依存を再現する。<br>Husky、lint-staged、Prettier、ESLint、SLDS Linter、LWC Jest など、コミット前チェックや LWC 開発に必要な依存もここで入る。                                  |
| ロックファイル   | `package-lock.json` は npm 依存の再現性を保つために管理対象とする。<br>依存更新時は `npm audit --include=dev` で全重大度を確認し、[npm 依存の脆弱性対応](../development/agent-development-rules.md#npm-依存の脆弱性対応)に従う。 |
| プロジェクト設定 | このリポジトリの npm scripts と CI は、上記の Node.js version を前提にする。                                                                                                                                                     |

#### npm インストール時の非推奨通知とスクリプトの扱い

| 項目       | 内容                                                                                                                                                                                                                                                |
| ---------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 間接依存   | 開発ツールが指定する依存範囲を維持する。非推奨通知が出た場合は `npm explain <パッケージ名>` で依存元を確認し、[外部パッケージの改変禁止](../development/repository-rules.md#外部パッケージの改変禁止)に従う。                                       |
| 再読み込み | LWC Jest の更新時は、`userLocaleSettings` のテストで `window.location` の差し替えと復元ができることを確認する。                                                                                                                                     |
| LWC Jest   | Salesforce 公式の LWC Jest が依存する `@lwc/engine-server` は、npm のインストール時に通知がなくても配布元の README では非推奨。<br>LWC Jest の更新時に SSR の依存先を確認する。                                                                     |
| macOS      | macOS の `fsevents` は配布済みのバイナリでファイル監視ができるため、`allowScripts` でインストールスクリプトの実行を拒否している。<br>更新時は `npm install-scripts ls` で未確認のスクリプトを調べ、macOS でファイルの変更通知が届くことを確認する。 |

### 2. Prettier

| 項目             | 内容                                                                                                                                                      |
| ---------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 参考元           | Salesforce 開発では Apex、metadata、LWC を 4 spaces で扱う。                                                                                              |
| プロジェクト設定 | このプロジェクトの Prettier 設定は、Salesforce のサンプルギャラリーで使われている DreamHouse、E-Bikes、LWC Recipes、Apex Recipes の構成を参考にしている。 |
| 適用範囲         | 参考元の設定そのものではなく、`.prettierrc` と `package.json` に採用した現在の設定をこのプロジェクトの基準とする。                                        |

Apex クラス（`.cls`）とトリガー（`.trigger`）は、共通の `printWidth: 120` を折り返しの目安にする。
この 2 種類に限り `apexInsertFinalNewline: false` を指定し、Salesforce から取得したソースに合わせて末尾改行なしで整形する。
匿名 Apex（`.apex`）は `apex-anonymous` パーサーで末尾改行ありで整形する。
Salesforce から取得した書式を保つため、LWC 本体の JavaScript・HTML・CSS、Visualforce ページ（`.page`）、付随するメタデータ XML は `.prettierignore` で通常の整形と書式チェックから除外する。
LWC の `__tests__` 配下は引き続き対象とする。ESLint、SLDS Linter、Jest の対象は変わらない。

#### LWC 本体と Visualforce ページの個別整形

開発で新規作成・変更したファイルは、次の例のように `--ignore-path .gitignore` と対象ファイルのパスを指定して整形する。この指定では `.prettierignore` が適用されないため、ディレクトリやワイルドカードは指定しない。

```sh
./node_modules/.bin/prettier --ignore-path .gitignore --write force-app/main/default/lwc/accountDelete/accountDelete.js
./node_modules/.bin/prettier --ignore-path .gitignore --write force-app/main/default/pages/AccountPdf.page
```

LWC テンプレートには `lwc` パーサー、Visualforce ページには `html` パーサーを使う。整形後はタグと表示テキストの間の空白を確認する。
デプロイ後の再取得では[メタデータ管理ルール](../development/metadata-rules.md#deploy-と-retrieve-の往復で発生する差分)に従い、取得した書式を維持する。

#### Prettier 関連ファイル

| ファイル                      | 目的                                                                                        |
| ----------------------------- | ------------------------------------------------------------------------------------------- |
| `.prettierrc`                 | Salesforce 開発を 4 spaces で整形するための Prettier 設定                                   |
| `.prettierignore`             | static resources、外部取得物、ローカル生成物、接続情報などを整形対象から外す設定            |
| `package.json`                | `prettier` / `prettier:verify` / `precommit` scripts、`lint-staged`、devDependencies の設定 |
| `package-lock.json`           | npm 依存の固定。`package.json` を変えた場合に更新される                                     |
| `docs/setup/project-setup.md` | そのプロジェクトで採用した準備手順                                                          |

#### 導入手順

| 手順 | 操作・確認内容                                                                    |
| ---- | --------------------------------------------------------------------------------- |
| 1    | `.prettierrc` に 4 spaces 前提の Prettier 設定を入れる。                          |
| 2    | `.prettierignore` で整形対象外を確認する。                                        |
| 3    | `package.json` に scripts、`lint-staged`、必要な devDependencies を揃える。       |
| 4    | `npm install` で `package-lock.json` を更新する。                                 |
| 5    | `npm run prettier` を実行し、初回整形差分を確認する。                             |
| 6    | `npm run prettier:verify` を実行する。                                            |
| 7    | Apex を含む場合は、必要に応じて `npm run code-analyzer` と Apex test を実行する。 |
| 8    | このドキュメントと同じ粒度で、対象プロジェクトの setup docs に採用内容を残す。    |

#### 確認コマンド

```sh
npm install
npm run prettier
npm run prettier:verify
git diff
```

このプロジェクトでは、必要に応じて次のコマンドで確認する。全件解析と組織テストは[テストと解析の実行確認](../development/agent-development-rules.md#テストと解析の実行確認)に従う。

```sh
npm run code-analyzer
sf apex run test --test-level RunLocalTests --code-coverage --wait 30 --target-org <alias>
```

| 確認項目                                                  |
| --------------------------------------------------------- |
| `.prettierrc` で `tabWidth: 4` を明示する。               |
| `singleQuote: true` と `trailingComma: none` を使う。     |
| `prettier-plugin-apex` と `@prettier/plugin-xml` を使う。 |
| `npm run prettier` は手動の整形コマンドとして用意する。   |
| `npm run prettier:verify` は整形確認用として使う。        |
| `lint-staged` では Prettier を実行しない。                |

`prettier --write` は対象ファイルを書き換えるため、Apex や Salesforce metadata を含む変更では実行後に `git diff` を確認する。

#### Prettier が動くタイミング

AI エージェントは [Prettier の実行管理](../development/repository-rules.md#prettier-の実行管理)に従い、開発で新規作成・変更したファイルを検証前に整形する。

対象全体を手動で整形する場合は、次のコマンドを使う。ファイルを限定する場合は `./node_modules/.bin/prettier --write <ファイルパス>` を使う。

```sh
npm run prettier
```

書き換えずに対象全体の書式を確認する場合は、次のコマンドを使う。

```sh
npm run prettier:verify
```

#### コミット時のチェック

コミット時は、`git add` された staged files だけに対して `lint-staged` が動く。
`lint-staged` は `--concurrent false` で並列実行を無効にし、`package.json` の設定順に処理する。
各処理は対象ファイルがある場合だけ実行する。ESLint が失敗した場合は Jest を実行しない。

```text
git add
git commit
Husky pre-commit hook
npm run precommit
lint-staged --concurrent false
ESLint（Aura・LWC の JavaScript、続いて scripts の JavaScript）
LWC Jest（変更ファイルに関連するテスト）
commit
```

編集済みでも `git add` していないファイルは、commit 時の `lint-staged` 対象にはならない。
`.prettierignore` は Prettier の整形対象だけを制御する。

### 3. Salesforce CLI

CLI の動作確認:

```sh
sf --version
```

Salesforce 開発組織へログインする場合:

```sh
sf org login web --alias <alias> --set-default --browser chrome
```

| 項目          | 内容                                                                                                                                                                                                                                              |
| ------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| CLIオプション | `--set-default`と`--browser`の動作は、Salesforce CLIの[plugin-auth公式リファレンス](https://github.com/salesforcecli/plugin-auth)を参照する。                                                                                                     |
| 組織操作      | 接続済みの Salesforce 組織に対する deploy、delete、retrieve、test などの操作は、実行前に対象と目的を確認する。<br>開発タスクで deploy や Apex test を行う場合は、現在接続されている組織だけを対象にし、明示依頼なしに target org を切り替えない。 |

---

## ローカル開発環境のメンテナンス

Dependabot の更新 PR などを `git pull` で取り込んでも、ローカルの `node_modules` は更新されない。
ブランチを切り替えた場合も、依存関係の変更に合わせてリポジトリのルートで同期する。

| 条件                                                                                             | 操作                                                                                                        |
| ------------------------------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------- |
| 取り込んだ変更に `package.json` の依存定義、`package-lock.json`、`patches/` のいずれかが含まれる | `npm ci --include=dev` で既存の `node_modules` を削除し、開発用の依存を含めて固定バージョンから再構築する。 |
| 自分で依存を追加・更新する                                                                       | `npm install` で依存の変更を `package-lock.json` に反映し、差分を確認する。                                 |

### 同期と確認

1. `npm ci --include=dev` を実行する。
2. `npm list --depth=0` で直接依存を一覧表示し、更新対象のバージョンを `package-lock.json` と照合する。
3. 更新したツールに応じて[動作確認](#動作確認)のコマンドを選ぶ。

Prettier と Apex プラグインの更新後は、次のコマンドでバージョンと整形状態を確認する。

```sh
npm list prettier prettier-plugin-apex --depth=0
npm run prettier:verify
```

定期品質チェックでは `npm run prettier:verify` で Apex クラス、トリガー、匿名 Apex、LWC の Jest テストを含む通常の整形対象全体を検査する。ファイルは書き換えない。

### 同期に失敗した場合

| 症状                                       | 確認内容                                                                                                                                                           |
| ------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 依存定義とロックファイルの不一致で停止する | `git status --short` でローカルの変更を確認する。両ファイルが同じ更新内容を反映しているか確認し、同期目的で `npm install` を実行してロックファイルを書き換えない。 |

---

## 動作確認

主要なローカルチェックを実行する。

```sh
npm run prettier:verify
npm run docs:check
npm run lint -- --no-error-on-unmatched-pattern
npm run lint:slds
npm run test:unit -- -- --runInBand --passWithNoTests
npm audit --audit-level=high
npm run code-analyzer:ci
```

| 項目     | 内容                                                                                                                                     |
| -------- | ---------------------------------------------------------------------------------------------------------------------------------------- |
| コマンド | `npm run lint:slds` が SLDS 違反0件または実際の違反一覧を出力すれば、lockfile に固定された SLDS Linter をローカルで実行できている。      |
| 実行結果 | `npm run code-analyzer:ci` が解析結果を出力すれば、Salesforce Code Analyzerは実行できている。                                            |
| 指摘時   | 指摘がある場合はコマンドが失敗する。                                                                                                     |
| 確認範囲 | 実行できたことと品質確認の成功を区別し、停止条件は[AIエージェント開発ルール](../development/agent-development-rules.md#静的解析)に従う。 |

---

## トラブルシューティング

解析で指摘が出た場合は、[静的解析の停止条件](../development/agent-development-rules.md#静的解析)に従う。
