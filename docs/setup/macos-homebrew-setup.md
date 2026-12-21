# macOS 開発環境のセットアップ

## 概要

Apple Silicon Mac に標準の Homebrew（`/opt/homebrew`）で Salesforce DX 開発ツールを導入する。
Node.js / npm はプロジェクトごとに要求バージョンが変わりやすいため、Volta で管理する。

---

## 前提条件

Apple Silicon Mac で、Homebrew の標準の導入先 `/opt/homebrew` を使う。

### 管理対象ツール

このリポジトリで使う主なツールは次のとおり。

| ツール           | 役割                                                                 | 管理方法 |
| ---------------- | -------------------------------------------------------------------- | -------- |
| Git              | ソースコードのバージョン管理                                         | Homebrew |
| GitHub CLI       | GitHub 認証、Issue、Pull Request、CI 状態確認                        | Homebrew |
| Salesforce CLI   | Salesforce 開発、組織操作、メタデータ操作                            | Homebrew |
| Node.js / npm    | npm scripts、ESLint、SLDS Linter、Prettier、LWC Jest、開発依存の実行 | Volta    |
| Java JDK         | Salesforce Code Analyzer の PMD / CPD / SFGE engine で利用           | Homebrew |
| Python 3.10 以降 | Salesforce Code Analyzer の Flow engine で利用                       | Homebrew |

---

## セットアップ手順

### 1. Homebrew のインストール

Homebrew が未インストールの場合は、[Homebrew公式サイト](https://brew.sh/)のインストールスクリプトを実行する。

```sh
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

Homebrewを現在のshellと以後のzsh login shellで使えるようにする。

```sh
eval "$(/opt/homebrew/bin/brew shellenv)"
brew --version

homebrewShellenvLine='eval "$(/opt/homebrew/bin/brew shellenv)"'
grep -Fqx "$homebrewShellenvLine" ~/.zprofile 2>/dev/null || printf '\n%s\n' "$homebrewShellenvLine" >> ~/.zprofile
```

同じ行がある場合は追記しない。この設定は現在のユーザーのzsh login shellへ永続的に適用される。設定を戻す場合は、`.zprofile`からこの `eval` 行だけを削除し、新しいshellを開く。

### 2. 基本ツールのインストール

Git:

[Homebrewのgit formula](https://formulae.brew.sh/formula/git)を使用する。

```sh
brew install git
```

GitHub CLI:

[Homebrewのgh formula](https://formulae.brew.sh/formula/gh)を使用する。

```sh
brew install gh
```

GitHub にログインする場合:

```sh
gh auth login
```

Salesforce CLI:

[Homebrewのsf formula](https://formulae.brew.sh/formula/sf)を使用する。

```sh
brew install sf
```

### 3. Java JDK

Salesforce Code Analyzer の PMD / CPD / SFGE engine では Java が必要。

この手順では Homebrew の OpenJDK 25 を使う。

[Homebrewのopenjdk@25 formula](https://formulae.brew.sh/formula/openjdk@25)を使用する。

```sh
brew install openjdk@25
```

| 項目     | 内容                                                                |
| -------- | ------------------------------------------------------------------- |
| macOS    | macOS の Java ランチャーから使えるように登録する。                  |
| 対象     | この手順の対象であるApple Silicon MacのHomebrew標準配置を使用する。 |
| 登録済み | 既存の登録先を強制置換せず、未登録の場合だけsymlinkを作成する。     |

```sh
javaTarget="/opt/homebrew/opt/openjdk@25/libexec/openjdk.jdk"
javaLink="/Library/Java/JavaVirtualMachines/openjdk-25.jdk"

if [ -e "$javaLink" ] || [ -L "$javaLink" ]; then
    ls -ld "$javaLink"
else
    sudo ln -s "$javaTarget" "$javaLink"
fi
```

既存の登録先が表示された場合は、自動で置き換えず、期待するJDKを指しているか確認する。

新しく作成した登録を戻す場合も、対象がこの手順で作成したsymlinkであることを確認してから、そのsymlinkだけを削除する。

登録後に新しいターミナルを開き、Homebrew OpenJDK 25がmacOSのJavaランチャーから認識されることを確認する。

```sh
java --version
/usr/libexec/java_home -V
```

### 4. Node.js / npm

| 項目           | 内容                                                                                                                                                                                  |
| -------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 使用バージョン | このリポジトリの npm scripts と CI は Node.js 24.22.1 以上 25 未満を使用する。                                                                                                        |
| Node.js        | Node.js / npm は Salesforce CLI と独立して Volta で管理する。Homebrew の `node` は使わない。                                                                                          |
| Volta          | Volta を Homebrew でインストールする。<br>[Homebrewのvolta formula](https://formulae.brew.sh/formula/volta)と[Volta公式手順](https://docs.volta.sh/guide/getting-started)を参照する。 |

```sh
brew install volta
```

Volta の shim を PATH の前方に追加する。

```sh
grep -Fqx 'export VOLTA_HOME="$HOME/.volta"' ~/.zprofile 2>/dev/null || printf '\nexport VOLTA_HOME="$HOME/.volta"\n' >> ~/.zprofile
grep -Fqx 'export PATH="$VOLTA_HOME/bin:$PATH"' ~/.zprofile 2>/dev/null || printf 'export PATH="$VOLTA_HOME/bin:$PATH"\n' >> ~/.zprofile
export VOLTA_HOME="$HOME/.volta"
export PATH="$VOLTA_HOME/bin:$PATH"
```

同じ行がある場合は追記しない。

この設定は現在のユーザーのzsh login shellへ永続的に適用される。

設定を戻す場合は、`.zprofile`から上記2行だけを削除し、新しいshellを開く。

`.node-version` に合わせて Node.js 24.22.1 をインストールする。

```sh
volta install node@24.22.1
```

確認:

```sh
which node
node --version
which npm
npm --version
volta list
```

`node --version` で `v24.22.1` と表示されることを確認する。

### 5. Python 3.13

Salesforce Code Analyzer の Flow engine は Python 3.10 以降を必要とする。

#### インストール

Homebrew で Python 3.13 を入れる。
[Homebrewのpython@3.13 formula](https://formulae.brew.sh/formula/python@3.13)を使用する。

```sh
brew install python@3.13
```

Homebrew の versioned Python は `python3.13` を提供する。

```sh
python3.13 --version
```

#### PATH 設定

ただし、Code Analyzer は環境から `python3` または `python` を探す。

macOS では、Homebrew の Python 3.13 が入っていても、`python3` が macOS 標準の古い Python を指すことがある。

```sh
python3 --version
# Python 3.9.6

python3.13 --version
# Python 3.13.x
```

この状態では、Code Analyzer の Flow engine が次のようなエラーで失敗する。

```text
Could not locate a Python v3.10.0+ install using any of the following:
["python3","python"].
```

Homebrew Python 3.13 の `python3` / `python` は `libexec/bin` にある。

```text
/opt/homebrew/opt/python@3.13/libexec/bin/python3
/opt/homebrew/opt/python@3.13/libexec/bin/python
```

zsh で Homebrew Python 3.13 を優先する。

```sh
pythonPathLine='export PATH="/opt/homebrew/opt/python@3.13/libexec/bin:$PATH"'
grep -Fqx "$pythonPathLine" ~/.zprofile 2>/dev/null || printf '\n%s\n' "$pythonPathLine" >> ~/.zprofile
export PATH="/opt/homebrew/opt/python@3.13/libexec/bin:$PATH"
```

| 項目         | 内容                                                                                                                                                    |
| ------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 重複確認     | 同じ行がある場合は追記しない。                                                                                                                          |
| 適用範囲     | この設定は現在のユーザーのzsh login shellへ永続的に適用される。                                                                                         |
| 元に戻す場合 | 設定を戻す場合は、`.zprofile`からこの `export PATH` 行だけを削除し、新しいshellを開く。                                                                 |
| 旧設定       | 以前の手順で同じ `export` 行を `.zshrc` に追加している場合は、新しいlogin shellで各ツールの確認が完了してから、該当する行だけを `.zshrc` から削除する。 |

#### 確認

確認:

```sh
which python3
python3 --version
```

`python3 --version` が `Python 3.10.x` 以上であれば、Code Analyzer の Flow engine も Python を検出できる。

### 6. Salesforce Code Analyzer plugin

Salesforce CLI に Code Analyzer plugin が入っていることを確認する。

```sh
sf plugins --core
```

`code-analyzer` が表示されれば OK。

入っていない場合:

```sh
sf plugins install code-analyzer
sf code-analyzer rules
```

Code AnalyzerはJIT pluginのため、最初の`sf code-analyzer`コマンドで自動導入することもできる。前提と手動導入方法はSalesforceの[Code Analyzer公式手順](https://developer.salesforce.com/docs/platform/salesforce-code-analyzer/guide/analyze.html)を参照する。

---

## 動作確認

### 7. インストール確認

#### Homebrew パッケージ

Homebrew で直接管理しているトップレベルパッケージを確認する。

```sh
brew leaves
```

このリポジトリ向けには、少なくとも次が含まれていれば十分。

```text
gh
git
openjdk@25
python@3.13
sf
volta
```

#### バージョン

各ツールのバージョンを確認する。

```sh
git --version
gh --version
java --version
python3 --version
python3.13 --version
sf --version
node --version
npm --version
volta --version
```

#### コマンド参照先

コマンドの参照先を確認する。

```sh
which git
which gh
which java
which python3
which python3.13
which sf
which node
which npm
which volta
```

#### Salesforce CLI plugin

Salesforce CLI の plugin を確認する。

```sh
sf plugins --core
```

### 8. プロジェクト依存のセットアップ

[プロジェクトのセットアップ](project-setup.md)に従って、npm 依存の再現とローカルチェックを実行する。

`npm ci` は、監査済みの互換依存を含む `package-lock.json` の解決結果をそのまま再現する。

---

## トラブルシューティング

Python の初期化エラーが出る場合は、`python3 --version` と `which python3` を再確認する。

---

## 定期メンテナンス

Homebrew で管理しているツールは、更新対象と削除対象を確認してから変更する。
各コマンドの影響と`--dry-run`は、Homebrewの[公式マニュアル](https://docs.brew.sh/Manpage)を参照する。

| コマンド                    | 役割                                         |
| --------------------------- | -------------------------------------------- |
| `brew update`               | Homebrew とパッケージ情報を最新化する。      |
| `brew upgrade <formula>`    | 指定したパッケージを最新バージョンにする。   |
| `brew autoremove --dry-run` | 削除対象になる依存パッケージを確認する。     |
| `brew cleanup --dry-run`    | 削除対象になる古いバージョンなどを確認する。 |
| `brew outdated`             | 更新可能なパッケージを一覧表示する。         |
| `brew leaves`               | トップレベルパッケージを表示する。           |
| `brew tap`                  | 追加されている Tap を表示する。              |

更新対象の確認:

```sh
brew update
brew outdated
```

このリポジトリで使用するパッケージだけを更新する例:

```sh
brew upgrade git gh sf openjdk@25 python@3.13 volta
```

削除対象の確認:

```sh
brew autoremove --dry-run
brew cleanup --dry-run
```

表示された対象を確認した場合だけ、`--dry-run`を外して実行する。

引数なしの`brew upgrade`はHomebrew管理対象全体を更新するため、標準手順にはしない。

Homebrew 管理対象の確認:

```sh
brew leaves
```

Tap の確認:

```sh
brew tap
```
