# Windows 開発環境のセットアップ

## 概要

Windows で Salesforce DX 開発に必要なツールを導入する。

winget にパッケージがあるツールは winget で管理する。それ以外は提供元の公式インストーラーを使う。

Node.js / npm はプロジェクトごとに要求バージョンが変わりやすいため、Volta で管理する。

この文書のコマンド例は、PowerShellとコマンドプロンプトのどちらでも実行できる。

---

## 前提条件

PowerShell またはコマンドプロンプトを開き、winget の利用可否を確認する。

### 管理対象ツール

このリポジトリで使う主なツールは次のとおり。

| ツール           | 役割                                                                 | 管理方法 |
| ---------------- | -------------------------------------------------------------------- | -------- |
| Git              | ソースコードのバージョン管理                                         | winget   |
| GitHub CLI       | GitHub 認証、Issue、Pull Request、CI 状態確認                        | winget   |
| Salesforce CLI   | Salesforce 開発、組織操作、メタデータ操作                            | 公式EXE  |
| Node.js / npm    | npm scripts、ESLint、SLDS Linter、Prettier、LWC Jest、開発依存の実行 | Volta    |
| Java JDK         | Salesforce Code Analyzer の PMD / CPD / SFGE engine で利用           | winget   |
| Python 3.10 以降 | Salesforce Code Analyzer の Flow engine で利用                       | winget   |

---

## セットアップ手順

### 1. winget の確認

winget が使えることを確認する。

```text
winget --version
```

| 確認項目                                                                                                                                                                                                                                |
| --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| wingetはWindows 11と現在サポートされているWindows 10の「アプリ インストーラー」に含まれる。<br>利用できない場合は、Microsoftの[wingetのインストール手順](https://learn.microsoft.com/windows/package-manager/winget/)に従って確認する。 |
| 既定の winget source で Package ID を確認する。<br>`winget show` で該当なし、または Publisher・Installer URL が公式情報と異なる場合は導入中止。                                                                                         |

```text
winget show --id Git.Git -e --source winget
```

### 2. 基本ツールのインストール

Git:

[Git公式Windowsインストール手順](https://git-scm.com/install/windows)で案内されているPackage IDを使用する。

```text
winget install --id Git.Git -e --source winget
```

GitHub CLI:

[GitHub CLI公式Windowsインストール手順](https://github.com/cli/cli/blob/trunk/docs/install_windows.md)で案内されているPackage IDを使用する。

```text
winget install --id GitHub.cli -e --source winget
```

GitHub にログインする場合:

```text
gh auth login
```

Salesforce CLI:

Salesforce CLIには、既定のwinget sourceで利用できる現行パッケージがない。

Salesforceの[Salesforce CLIダウンロードページ](https://developer.salesforce.com/tools/salesforcecli/)から、Windows x64またはWindows ARM64のEXEを選択して実行する。

インストーラーが完了したら、新しいターミナルを開いて確認する。

```text
sf --version
```

### 3. Java JDK

Salesforce Code Analyzer の PMD / CPD / SFGE engine では Java が必要。

この手順では Temurin 21 JDK を使う。

wingetのパッケージ情報で、Eclipse Adoptiumが公開するインストーラーを参照していることを確認してから導入する。

インストーラー自体の動作は、Eclipse Adoptiumの[Windows MSIインストール手順](https://adoptium.net/installation/windows/)を参照する。

```text
winget show --id EclipseAdoptium.Temurin.21.JDK -e --source winget
winget install --id EclipseAdoptium.Temurin.21.JDK -e --source winget
```

確認:

```text
java --version
where.exe java
```

### 4. Node.js / npm

| 項目           | 内容                                                                                                                                                                  |
| -------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 使用バージョン | このリポジトリの npm scripts と CI は Node.js 24.24.0 以上 25 未満を使用する。                                                                                        |
| Node.js        | Node.js / npm は Salesforce CLI と独立して Volta で管理する。winget の `OpenJS.NodeJS` は使わない。                                                                   |
| Volta          | Volta を winget でインストールする。<br>[Volta公式手順](https://docs.volta.sh/guide/getting-started)では、Windowsの推奨インストール方法としてwingetが案内されている。 |

```text
winget install --id Volta.Volta -e --source winget
```

ターミナルを開き直し、Volta が使えることを確認する。

```text
volta --version
where.exe volta
```

`.node-version` に合わせて Node.js 24.24.0 をインストールする。

```text
volta install node@24.24.0
```

確認:

```text
where.exe node
node --version
where.exe npm
npm --version
volta list
```

`node --version` で `v24.24.0` と表示されることを確認する。

### 5. Python 3.13

Salesforce Code Analyzer の Flow engine は Python 3.10 以降を必要とする。

#### インストール

wingetのパッケージ情報で、Python Software Foundationが公開するインストーラーを参照していることを確認し、Python 3.13をユーザーscopeへ入れる。
インストーラーがPATHを設定するため、通常手順ではPATHを直接編集しない。
Python自体のWindowsでの動作とLauncherは、Pythonの[WindowsでPythonを使う](https://docs.python.org/3.13/using/windows.html)も参照する。

```text
winget show --id Python.Python.3.13 -e --source winget
winget install --id Python.Python.3.13 -e --scope user --source winget
```

インストール後にターミナルを開き直し、WindowsのPython Launcherと`python`コマンドを確認する。

```text
py -3.13 --version
python --version
```

`py -3.13`は成功するが`python`が見つからない場合や別バージョンを指す場合は、PATHを手動追加せず、Windowsの「インストールされているアプリ」からPythonを修復するか、wingetで再インストールする。

### 6. Salesforce Code Analyzer plugin

Salesforce CLI に Code Analyzer plugin が入っていることを確認する。

```text
sf plugins --core
```

`code-analyzer` が表示されれば OK。

入っていない場合:

```text
sf plugins install code-analyzer
sf code-analyzer rules
```

Code AnalyzerはJIT pluginのため、最初の`sf code-analyzer`コマンドで自動導入することもできる。前提と手動導入方法はSalesforceの[Code Analyzer公式手順](https://developer.salesforce.com/docs/platform/salesforce-code-analyzer/guide/analyze.html)を参照する。

---

## 動作確認

### 7. インストール確認

#### winget パッケージ

winget で管理しているパッケージを確認する。

```text
winget list
```

このリポジトリ向けには、少なくとも次が含まれていれば十分。

```text
Git
GitHub CLI
Temurin 21 JDK
Python 3.13
Volta
```

Salesforce CLIはwinget管理ではないため、この一覧には含まれない。

#### バージョン

各ツールのバージョンを確認する。

```text
git --version
gh --version
java --version
python --version
py -3.13 --version
sf --version
node --version
npm --version
volta --version
```

#### コマンド参照先

コマンドの参照先を確認する。

```text
where.exe git
where.exe gh
where.exe java
where.exe python
where.exe sf
where.exe node
where.exe npm
where.exe volta
```

#### Salesforce CLI plugin

Salesforce CLI の plugin を確認する。

```text
sf plugins --core
```

### 8. プロジェクト依存のセットアップ

| 項目             | 内容                                                                                                                                                                                             |
| ---------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| プロジェクト設定 | [プロジェクトのセットアップ](project-setup.md)に従って、npm 依存の再現とローカルチェックを実行する。<br>`npm ci` は、監査済みの互換依存を含む `package-lock.json` の解決結果をそのまま再現する。 |

---

## トラブルシューティング

| 項目   | 内容                                                                                                         |
| ------ | ------------------------------------------------------------------------------------------------------------ |
| Python | Python の初期化エラーが出る場合は、`python --version`、`py -3.13 --version`、`where.exe python` を確認する。 |
| PATH   | PATHへ固定パスを追加せず、Pythonの修復または再インストールで直す。                                           |

---

## 定期メンテナンス

winget で管理しているツールは、更新対象を確認してから個別に更新する。
更新コマンドの動作は、Microsoftの[winget upgrade公式手順](https://learn.microsoft.com/windows/package-manager/winget/upgrade)を参照する。

| コマンド                             | 役割                                       |
| ------------------------------------ | ------------------------------------------ |
| `winget upgrade`                     | 更新可能なパッケージを一覧表示する。       |
| `winget upgrade --id <PackageId> -e` | 指定したパッケージを更新する。             |
| `winget list`                        | インストール済みパッケージを一覧表示する。 |
| `winget source update`               | winget のソース情報を更新する。            |

ソース情報を更新し、更新可能なパッケージを確認する。

```text
winget source update
winget upgrade
```

確認後、このリポジトリで使用するパッケージだけを個別に更新する。

```text
winget upgrade --id Git.Git -e --source winget
winget upgrade --id GitHub.cli -e --source winget
winget upgrade --id Volta.Volta -e --source winget
winget upgrade --id EclipseAdoptium.Temurin.21.JDK -e --source winget
winget upgrade --id Python.Python.3.13 -e --source winget
```

Salesforce CLIの更新は、公式手順に従う。

`winget upgrade --all`はこのリポジトリ以外のアプリケーションも更新するため、標準手順にはしない。

管理対象の確認:

```text
winget list
```
