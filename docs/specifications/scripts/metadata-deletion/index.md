# メタデータ削除スクリプト

## 機能の用途

| 項目       | 内容                                                                                                                                                                                  |
| ---------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 実行方法   | `npm run sf:destructive`を1回実行し、Default Target Orgの確認、dry-run、実削除、完了監視までを連続して行うNode.jsスクリプトです。<br>削除対象はリポジトリ管理のmanifestで指定します。 |
| 対象       | Salesforce組織からmetadataを削除するときに接続先を確認し、Salesforceのdry-runが成功した対象だけを、同じ対象組織とmanifestで実削除するために使用します。                               |
| 本番実行前 | 本番実行前の確認、依存調査、復旧方針は[メタデータ削除ルール](../../../deployment/metadata-deletion-rules.md)に従います。                                                              |

---

## 対象実装

| 種別               | API名・ファイル名                                                                      | 役割                                                   |
| ------------------ | -------------------------------------------------------------------------------------- | ------------------------------------------------------ |
| npm script         | `sf:destructive`                                                                       | 利用者が実行する入口                                   |
| Node.js script     | [destructive.js](../../../../scripts/metadata/destructive/destructive.js)              | manifest検査、接続先確認、承認、deploy順序を制御する   |
| Node.js module     | [deploy-runner.js](../../../../scripts/metadata/destructive/internal/deploy-runner.js) | deployの開始、監視、結果検証、中断処理を行う           |
| manifest           | `manifest/destructivePackage.xml`                                                      | 削除deployに必要な通常manifest                         |
| manifest           | `manifest/destructiveChanges.xml`                                                      | 削除するmetadata typeとfullNameを定義する              |
| 共通Node.js module | [approval.js](../../../../scripts/common/approval.js)                                  | `y`または`Y`だけを承認として扱う                       |
| 共通Node.js module | [target-org.js](../../../../scripts/common/target-org.js)                              | Default Target Orgの情報取得、照合、組織種別判定を行う |
| 共通Node.js module | [run-command.js](../../../../scripts/common/run-command.js)                            | Salesforce CLIをshell経由なしで実行する                |

### 関連コンポーネント

| 構成要素                                                               |
| ---------------------------------------------------------------------- |
| [メタデータ削除ルール](../../../deployment/metadata-deletion-rules.md) |
| [組織操作ルール](../../../deployment/org-operation-rules.md)           |
| [Repository Structure](../../repository-structure.md)                  |
| Salesforce CLIのMetadata API deploy                                    |

---

## 対象ファイル・データ

| ファイル・データ                                                                                  |
| ------------------------------------------------------------------------------------------------- |
| dry-runはSalesforce組織のmetadataを変更しません。                                                 |
| 実削除は`manifest/destructiveChanges.xml`に指定したmetadataをDefault Target Orgから削除します。   |
| スクリプトはローカルのmanifestとsourceを変更しません。                                            |
| 標準出力には接続先、承認、進捗、job ID、完了案内を表示。                                          |
| 標準エラーにはmanifest、Salesforce CLI応答、成功判定のエラーを表示。                              |
| 正常完了と利用者による承認拒否は終了コード`0`、失敗は`1`、Ctrl+Cによる監視中断は`130`を返します。 |

---

## 実行方法・入力

実行コマンドは次のとおりです。追加のコマンドライン引数は受け付けません。

```sh
npm run sf:destructive
```

| 入力条件                                                                           |
| ---------------------------------------------------------------------------------- |
| 接続先にはSalesforce CLIで設定されたDefault Target Orgを使用。                     |
| 削除対象は`manifest/destructiveChanges.xml`にmetadata typeとfullNameで指定します。 |
| 通常manifestには`manifest/destructivePackage.xml`を使用。                          |
| 接続組織と、必要な場合は組織種別について、標準入力から承認を受け付けます。         |

### 権限・実行条件

| 必要な権限・前提条件                                                                                        |
| ----------------------------------------------------------------------------------------------------------- |
| リポジトリの対応Node.jsバージョンとSalesforce CLIを使用できること                                           |
| Salesforce CLIにDefault Target Orgが設定され、認証済み組織一覧から1件に特定できること                       |
| 実行者が対象metadataをdeployおよび削除できる権限を持つこと                                                  |
| `manifest/destructivePackage.xml`に追加・更新対象が含まれていないこと                                       |
| `manifest/destructiveChanges.xml`に承認済みの削除対象だけが設定されていること                               |
| 本番実行前に、同じ削除対象をSandboxで削除し、Apexテストと対象に応じた画面、Flow、外部連携を確認していること |

---

## エラー判定

### 引数とmanifestのエラー

| 判定と動作                                                                                              |
| ------------------------------------------------------------------------------------------------------- |
| 引数を指定した場合は、引数を受け付けないことと正しいnpmコマンドを表示し、Salesforce CLIを実行しません。 |
| 削除対象が空、不完全、プレースホルダー、ワイルドカードの場合は、組織情報を取得せず終了します。          |

### deploy開始結果が不明な場合

deploy開始コマンドのタイムアウト、JSON解析不能、数値の`status`がない応答など、jobが作成された可能性を否定できない場合は、次の形式で自動再実行を禁止します。

job IDを安全に取得できないため、reportコマンドは組み立てません。

```text
<dry-runまたはdestructive deploy>の開始状況を確認できません。自動で再実行しないでください。
SalesforceのDeployment Statusで実行状況を確認してください。
```

Salesforce CLIから数値の非`0`の`status`を持つ構造化された開始失敗を取得できた場合は、確定した開始失敗としてエラーだけを表示。プロセスの終了コードだけでは開始失敗を断定しません。

### 監視応答を検証できない場合

job IDの取得後にreport応答を解析または検証できない場合は、組織上のdeployが継続している可能性と結果確認コマンドを表示。

```text
<dry-runまたはdestructive deploy>の進捗監視を終了しました。
エラー: <監視エラー>
組織上のdeployは継続している可能性があります。
結果確認: sf project deploy report --job-id 0AfXXXXXXXXXXXXXXX --target-org <確認したusername>
```

### Ctrl+C

| 項目       | 内容                                                                                                                                                                                   |
| ---------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 接続先     | 接続組織の承認と、本番・Developer Editionの追加承認をすべて終えた時点で、確認入力用のreadlineを閉じます。<br>端末のraw入力を解除し、以後のCtrl+CをプロセスのSIGINTとして受け付けます。 |
| 開始       | 開始コマンド、進捗照会、次回pollまでの待機は非同期で実行し、Ctrl+CでローカルCLIと待機を中断します。                                                                                    |
| 中断       | 中断状態はdry-runから実削除への移行まで共有し、終了コード`130`を変更せず返します。                                                                                                     |
| 事前検証   | dry-run中または完了後に中断を受けた場合は実削除を開始しません。                                                                                                                        |
| Salesforce | Salesforce組織上で開始済みのdeployはキャンセルしません。                                                                                                                               |
| 応答       | 開始応答からjob IDを取得できない場合は、開始状況不明としてDeployment Statusの確認を案内します。<br>job IDを取得できた場合は、同じjobの結果確認コマンドを表示。                         |

```text
進捗監視を終了しました。組織上のdeployは継続している可能性があります。
結果確認: sf project deploy report --job-id 0AfXXXXXXXXXXXXXXX --target-org <確認したusername>
```

### 完了結果が成功条件を満たさない場合

最終状態、`success`、`checkOnly`が成功条件を満たさない場合は終了コード`1`を返し、job IDを指定した結果確認コマンドを表示。

dry-runの失敗時は実削除せず、実削除の失敗時は削除完了とApexテストの案内を表示しません。

---

## 処理詳細

現在の処理順序は次のとおりです。

```text
manifest検査
  ↓
Default Target Orgの確認
  ↓
接続組織の承認
  ↓
本番環境／Developer Editionのみ追加確認
  ↓
dry-run開始・監視
  ↓
Salesforce CLIが成功を返したら実削除
  ↓
実削除開始・監視
  ↓
削除完了・Apexテストを案内
```

### 1. manifest検査

| 項目   | 内容                                                                                               |
| ------ | -------------------------------------------------------------------------------------------------- |
| 接続   | 組織へ接続する前に両方のmanifestの内容を読み込み、削除対象について次を確認。                       |
| 承認後 | 承認後、その内容を実行ごとの一時ディレクトリに書き出し、dry-runと実削除に同じ2ファイルを渡します。 |
| 終了   | 処理の終了時に一時ディレクトリを削除。                                                             |

| 項目     | 内容                                                         |
| -------- | ------------------------------------------------------------ |
| パス     | `REPLACE_WITH_`で始まるプレースホルダーが残っていないこと    |
| 種別     | `<types>`が1件以上あり、開始タグと終了タグの数が一致すること |
| 定義     | 各`<types>`に空でない`<name>`が1件だけあること               |
| メンバー | 各`<types>`に空でない`<members>`が1件以上あること            |
| 対象名   | `<members>`にワイルドカード`*`がないこと                     |

条件を満たさない場合は、Default Target Orgを取得せず終了します。

### 2. Default Target Orgの確認

| 確認項目                                                                                             |
| ---------------------------------------------------------------------------------------------------- |
| Salesforce CLIのDefault Target Orgを認証済み組織一覧と照合し、aliasまたはusernameで1件に特定します。 |
| Scratch Org、Sandbox、Developer Edition、本番環境のいずれかへ分類し、次の形式で表示します。          |

```text
接続組織を確認してください。
・Alias: <alias>
・Username: <username>
・URL: <instance-url>
・Org Type: <組織種別>
```

| 確認項目                                                                                                                   |
| -------------------------------------------------------------------------------------------------------------------------- |
| 開始と進捗照会には、確認画面に表示したusernameを使用。                                                                     |
| Default Target Orgが未設定、対象を一意に特定できない、または組織種別を判定できない場合は、承認入力とdeployを開始しません。 |

### 3. 接続組織の承認

すべての組織で次を表示。

```text
この接続組織で続行しますか？ [y/N]:
```

`y`または`Y`の場合だけ続行します。それ以外の場合は次を表示して正常終了します。

```text
メタデータ削除を中止しました。
```

本番環境とDeveloper Editionでは、dry-run前に次の追加確認を行う。

```text
<組織種別>です。メタデータ削除を実行してよろしいですか？ [y/N]:
```

SandboxとScratch Orgでは、この追加確認を行いません。これらの承認はdry-runとその成功後の実削除までを対象とし、dry-run成功後に再確認は行いません。

### 4. dry-runの開始

次を表示。

```text
dry-runによるメタデータ削除の検証を開始します。
```

次のコマンドに相当する引数でSalesforce CLIを非同期実行します。

```sh
sf project deploy start \
    --manifest <一時ディレクトリ>/destructivePackage.xml \
    --post-destructive-changes <一時ディレクトリ>/destructiveChanges.xml \
    --target-org <確認したusername> \
    --dry-run \
    --async \
    --json
```

`--test-level`と`--ignore-errors`は指定しません。テストレベルとdeployの成否は、対象組織とmetadataに応じたSalesforce標準の判定に従います。

### 5. deployの監視

dry-runと実削除の開始結果からjob IDを取得し、次を表示。

```text
deploy job ID: 0AfXXXXXXXXXXXXXXX
```

開始時のjob IDを指定し、5秒ごとに次のコマンドに相当する処理で状態を取得。

```sh
sf project deploy report \
    --job-id 0AfXXXXXXXXXXXXXXX \
    --target-org <確認したusername> \
    --json
```

進捗は次の形式で表示します。TTYでは同じ行を更新し、TTY以外では行単位で出力します。

```text
進捗: metadata <完了件数> / <対象件数>件（InProgress）
```

監視全体には時間上限を設けません。deploy開始と個々のreport呼び出しには、それぞれ2分の実行時間上限と50MBのJSON出力上限を設定。

監視応答では次を確認。

| 項目 | 内容                                                                       |
| ---- | -------------------------------------------------------------------------- |
| 応答 | reportのjob IDが開始時のjob IDと一致すること                               |
| 完了 | `done`が真偽値であること                                                   |
| 状態 | `status`がMetadata API deployの既知の状態であること                        |
| 件数 | `numberComponentsDeployed`と`numberComponentsTotal`が0以上の整数であること |

### 6. dry-runの成功判定

`done: true`になった結果について、次を確認。

| 項目 | 内容                                       |
| ---- | ------------------------------------------ |
| 状態 | `status: Succeeded`                        |
| 成功 | `success: true`                            |
| 検証 | dry-runとして開始したため`checkOnly: true` |

条件を満たさない場合は終了コード`1`で終了し、実削除を開始しません。

### 7. 実削除の開始

dry-runが成功すると、次を表示。

```text
dry-runによるメタデータ削除の検証が成功しました。
メタデータの実削除を開始します。
```

dry-runと同じTarget Orgとmanifestを使用し、`--dry-run`を外して次のコマンドに相当する処理を開始します。

```sh
sf project deploy start \
    --manifest <一時ディレクトリ>/destructivePackage.xml \
    --post-destructive-changes <一時ディレクトリ>/destructiveChanges.xml \
    --target-org <確認したusername> \
    --async \
    --json
```

Quick Deployや、利用者が後からjob IDを入力する操作はありません。

### 8. 実削除の成功判定

dry-runと同じ方法で完了まで監視し、次を確認。

| 項目   | 内容                                       |
| ------ | ------------------------------------------ |
| 開始時 | 開始時と同じjob ID                         |
| 完了   | `done: true`                               |
| 状態   | `status: Succeeded`                        |
| 成功   | `success: true`                            |
| 実削除 | 実削除として開始したため`checkOnly: false` |

個々のmetadata typeとfullNameはdeploy結果と独自照合せず、削除処理と対象ごとの結果判定はSalesforce CLIとMetadata APIへ委ねます。

### 9. 削除完了

実削除が成功すると次を表示。

```text
メタデータの削除が完了しました。
削除後の確認としてApexテストの実行を推奨します: npm run sf:test:apex
```

Apexテストは自動実行しません。

### 制約・注意事項

| 制約・注意点                                                                                                            |
| ----------------------------------------------------------------------------------------------------------------------- |
| dry-runと実削除ではテストレベルを明示しません。削除後のApexテストは別コマンドとして案内するだけで、自動実行しません。   |
| ApexテストだけではVisualforce、画面描画、Flow、外部連携を保証できないため、削除対象に応じた確認が別途必要です。         |
| 監視全体には時間上限がないため、Salesforceが処理中の状態を返し続ける間は監視を継続します。                              |
| Ctrl+Cとローカルの監視エラーは、Salesforce組織上のdeployをキャンセルしません。                                          |
| 個々の削除componentはdeploy結果と独自照合しません。必要な場合はTooling APIまたはretrieveで追加確認します。              |
| component件数、componentエラー、`rollbackOnError`、Apexテスト結果は、スクリプト独自の成功条件として重ねて判定しません。 |
| Quick Deployは使用しない。                                                                                              |

### 既知の差異・確認事項

| 項目           | 内容                                                                                                                                                                                |
| -------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 確認状況       | 状態: 未確認                                                                                                                                                                        |
| 現行仕様       | 現行仕様は`destructive.js`、`deploy-runner.js`と対応するNode.jsテストから確認しています。                                                                                           |
| Node.js        | Node.jsテストのSalesforce CLI応答はすべてモックです。<br>実際のdry-runと実削除で返るJSON形式、進捗、削除結果の出方は、承認済みの削除対象を使ったSandboxリハーサルで確認が必要です。 |
| 承認済みの要件 | 承認済み要求の管理元をリポジトリ内で確認できないため、要求との差異は判定していません。                                                                                              |

### テストコードと確認内容

[テストコードと確認内容](tests.md)
