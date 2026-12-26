# プロジェクトのセットアップ

## 概要

リポジトリを取得したら、ルートディレクトリで開発用の依存パッケージをインストールする。ローカルの動作確認には Salesforce 組織へのログインは不要。

---

## 前提条件

[macOS](macos-homebrew-setup.md) または [Windows](windows-winget-setup.md) の手順で開発ツールを準備し、次のコマンドでバージョンを確認する。

```sh
node --version
npm --version
sf --version
```

Node.js は [package.json](../../package.json) の範囲（24.24.0 以上 25 未満）を使う。ローカルの基準は [.node-version](../../.node-version) を参照する。

---

## セットアップ手順

初回と、依存定義やロックファイルの変更を取り込んだときに実行する。既存の `node_modules` は削除され、[package-lock.json](../../package-lock.json) に固定されたバージョンで再構築される。

```sh
npm ci --include=dev
npm list --depth=0
```

依存パッケージに不足がないことを確認する。Prettier、ESLint、SLDS Linter、LWC Jest とコミット時のチェックもここで準備される。

---

## Salesforce 組織への接続

組織を使う場合は `sf org list` で接続先を確認する。以下は開発組織に新規ログインし、このプロジェクトの既定の接続先に設定する場合だけ実行する。`<alias>` は対象組織の別名に置き換える。

```sh
sf org login web --alias <alias> --set-default --browser chrome
sf config get target-org
```

既存の接続先を明示依頼なしに変更しない。組織への反映、取得、削除、テストの前に[組織操作ルール](../operations/org-operation-rules.md)に従い、対象と目的を確認する。

---

## 動作確認

まず、ファイルを書き換えずに書式、文書、コードを確認する。

```sh
npm run prettier:verify
npm run docs:check
npm run lint -- --no-error-on-unmatched-pattern
npm run lint:slds
npm audit --audit-level=high
```

テストと Code Analyzer は[実行範囲の確認](../development/agent-development-rules.md#テストと解析の実行確認)に従う。全件実行のコマンドと解析結果の保存先は[ローカル検証](../development/repository-rules.md#ローカル検証)を参照する。

### LWC 本体と Visualforce ページの個別整形

通常の書式チェックでは [.prettierignore](../../.prettierignore) に従い、LWC 本体と Visualforce ページを除外する。LWC のテストは対象に含む。[個別整形のルール](../development/repository-rules.md#prettier-の実行管理)に従い、開発で新規作成・変更したファイルだけを `--ignore-path .gitignore` で整形する。この指定では `.prettierignore` が適用されないため、ディレクトリやワイルドカードは指定しない。

```sh
./node_modules/.bin/prettier --ignore-path .gitignore --write force-app/main/default/lwc/accountDelete/accountDelete.js
./node_modules/.bin/prettier --ignore-path .gitignore --write force-app/main/default/pages/AccountPdf.page
```

LWC テンプレートには `lwc` パーサー、Visualforce ページには `html` パーサーを使う。整形後はタグと表示テキストの間の空白を確認する。
デプロイ後の再取得では[メタデータ管理ルール](../development/metadata-rules.md#deploy-と-retrieve-の往復で発生する差分)に従い、取得した書式を維持する。

---

## トラブルシューティング

| 症状                                   | 対応                                                                                                                                                                         |
| -------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 依存定義とロックファイルの不一致で停止 | `git status --short` で両ファイルの変更を確認する。同期目的で `npm install` を実行してロックファイルを書き換えない。                                                         |
| 非推奨の依存パッケージが表示される     | `npm explain <パッケージ名>` で依存元を確認し、[外部パッケージの改変禁止](../development/repository-rules.md#外部パッケージの改変禁止)に従う。                               |
| 監査や解析で指摘が出る                 | [npm 依存の脆弱性対応](../development/agent-development-rules.md#npm-依存の脆弱性対応)と[静的解析の停止条件](../development/agent-development-rules.md#静的解析)を確認する。 |

### 開発ツールの更新時

依存を追加・更新するときは `npm install` で変更をロックファイルに反映し、差分と `npm audit --include=dev` の結果を確認する。Node.js や npm スクリプトを変更したら CI、README、セットアップ手順も揃える。

| 更新対象            | 確認内容                                                                                                                                                                 |
| ------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Prettier            | [.prettierrc](../../.prettierrc) と整形対象を確認し、`npm run prettier:verify` で書式の差分を調べる。                                                                    |
| LWC Jest            | SSR の依存先と `userLocaleSettings` のテストでの `window.location` の差し替え・復元を確認する。                                                                          |
| macOS の `fsevents` | `allowScripts` でインストールスクリプトを無効にしている。`npm install-scripts ls` で未確認のスクリプトを調べ、配布済みバイナリでファイル変更を検知できることを確認する。 |
