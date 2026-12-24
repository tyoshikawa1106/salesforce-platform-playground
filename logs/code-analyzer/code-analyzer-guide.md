# Code Analyzer ログガイド

`logs/code-analyzer/` は、Salesforce Code Analyzer のローカル解析結果の出力先です。

`sf code-analyzer run --output-file` で生成した解析結果ファイルは Git 管理しません。このガイドだけを Git 管理し、Code Analyzer の出力先フォルダ名を固定します。

このリポジトリの npm scripts は `--target force-app` で解析対象を Salesforce ソースに限定し、`--output-file` で `logs/code-analyzer/` 配下を指定しています。そのため、以下のコマンドを実行すると `force-app` の解析結果が同ディレクトリに生成されます。Aura、LWC、`scripts/**/*.js` の JavaScript は `npm run lint` で解析します。

## 使いどころ

Salesforce Code Analyzer のローカル実行結果を残すときに使います。通常の確認は `local.json`、CI 相当の確認は `ci.json` に出力します。

## ローカル確認

```sh
npm run code-analyzer
```

出力先:

```text
logs/code-analyzer/local.json
```

`local.json` は手元で内容を確認するための解析結果です。

## CI 相当の確認

```sh
npm run code-analyzer:ci
```

出力先:

```text
logs/code-analyzer/ci.json
```

`ci.json` はCIと同じ出力先で確認するときに使います。ローカルとCIの停止条件は[AIエージェント開発ルール](../../docs/development/agent-development-rules.md#静的解析)を参照してください。

## 対象を限定した確認

変更ファイルだけを解析するなど、`sf code-analyzer run` を直接実行する場合は、解析対象を `--target` で明示し、解析結果と実行ログの両方を `logs/code-analyzer/` 配下へ保存します。

次の例は Bash または Zsh で実行します。severity 1〜5 の指摘を失敗とし、解析が失敗したときは `tee` が成功しても終了コードが非ゼロになるようにします。

```bash
(
  set -o pipefail
  sf code-analyzer run \
    --rule-selector Recommended \
    --target force-app/main/default/classes/Example.cls \
    --severity-threshold 5 \
    --output-file logs/code-analyzer/scoped.json \
    --include-fixes \
    2>&1 | tee logs/code-analyzer/scoped.log
)
```

外部 Skills を参照した場合も、個別解析には上の例を使い、`--target` を実際の変更対象に合わせます。解析範囲と実行条件は[リポジトリ固有の静的解析ルール](../../docs/development/repository-rules.md#静的解析)に従います。

`--output-file` の拡張子を変えると、HTML、CSV、XML、SARIF などの形式でも出力できます。

## ローカル解析結果の削除

削除対象を事前確認する:

```sh
git clean -ndX logs/code-analyzer
```

生成済みの Code Analyzer 解析結果を削除する:

```sh
git clean -fdX logs/code-analyzer
```

`git clean -fdX` は ignore 対象だけを削除するため、このガイドは残ります。
