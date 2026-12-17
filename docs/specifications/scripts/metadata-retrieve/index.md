# メタデータ取得スクリプト

## 機能の用途

| 項目     | 内容                                                                                                                                                                                                                    |
| -------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 実行方法 | `npm run sf:retrieve`を1回実行し、Default Target Orgから責務別のmanifestを順番に取得するNode.jsスクリプト。                                                                                                             |
| 開始前   | 取得開始前にmanifestと接続組織を確認し、各retrieveの結果、件数、warning、所要時間を表示。                                                                                                                               |
| 取得範囲 | 広いmetadataをMetadata APIの上限へ配慮して分割取得し、ローカルプロジェクトへ反映するときに使用する。<br>取得漏れの可能性があるwarningや上限到達を成功と区別し、確認が必要なmanifestを実行結果から特定できるようにする。 |

---

## 対象実装

| 種別             | パスまたはファイル群                                                            | 役割                                                        |
| ---------------- | ------------------------------------------------------------------------------- | ----------------------------------------------------------- |
| 実行スクリプト   | [retrieve.js](../../../../scripts/metadata/retrieve/retrieve.js)                | manifest検査、組織確認、取得、結果判定、表示を行う          |
| テストスクリプト | [retrieve.node.js](../../../../scripts/metadata/retrieve/test/retrieve.node.js) | manifest計画、CLI引数、結果判定、実行順と停止条件を検証する |
| 取得scope        | `manifest/retrieve-*.xml`                                                       | 責務別のmetadata取得対象を定義する                          |
| 共通処理         | [approval.js](../../../../scripts/common/approval.js)                           | 確認入力と承認判定を提供する                                |
| 共通処理         | [run-command.js](../../../../scripts/common/run-command.js)                     | Salesforce CLIコマンドをOSに応じて組み立てる                |
| 共通処理         | [target-org.js](../../../../scripts/common/target-org.js)                       | Default Target Orgを特定して表示情報を返す                  |

### 関連コンポーネント

| 構成要素                                                       |
| -------------------------------------------------------------- |
| [メタデータ管理ルール](../../../development/metadata-rules.md) |
| `sfdx-project.json`                                            |
| Salesforce CLIの`sf project retrieve start`                    |
| Salesforce Metadata APIのretrieve                              |

---

## 対象ファイル・データ

| ファイル・データ                                                                                                                   |
| ---------------------------------------------------------------------------------------------------------------------------------- |
| `sfdx-project.json`で定義された既定package directory配下のmetadataを、Salesforce CLIのsource形式retrieve結果で作成または更新する。 |
| manifest単位の取得結果、件数、warning、注意、エラー、所要時間を標準出力または標準エラーへ表示する。                                |
| 一時manifestは取得処理の終了時に削除する。スクリプト独自のログファイルと結果JSONは作成しない。                                     |

---

## 実行方法・入力

| 入力条件                                                                                                                                                                                                         |
| ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| コマンドライン引数は受け付けない。                                                                                                                                                                               |
| Salesforce CLIに設定されたDefault Target Orgを使用。                                                                                                                                                             |
| 取得対象と実行順は`scripts/metadata/retrieve/retrieve.js`のmanifest一覧を正とする。                                                                                                                              |
| 各manifestのAPI versionは`sfdx-project.json`の`sourceApiVersion`と一致する必要がある。                                                                                                                           |
| `retrieve-profile.xml`は、Profileの権限設定を取得するため、Profileと関連metadataを同じretrieve要求に含める。                                                                                                     |
| `retrieve-translations.xml`は、翻訳内容を取得するため、`Translations`と関連metadataを同じretrieve要求に含める。                                                                                                  |
| `retrieve-custom-configuration.xml`の`StandardValueSet`は具体名で指定する。<br>選択肢の追加や変更は、同じ名前を指定した次回のretrieveで取得する。                                                                |
| `retrieve-email-notification.xml`の`EmailTemplate`は、`フォルダ名/テンプレート名`の具体名で指定する。<br>フォルダの取得指定だけでは、その中のテンプレートの取得指定にはならない。                                |
| `EmailFolder`と`EmailTemplateFolder`もフォルダの具体名で指定する。<br>これらに`*`を残すと、CLIがMetadata API用の要求へ変換するときに`EmailTemplate`の具体名が`*`へ置き換わり、テンプレートの取得漏れが再発する。 |
| この2種類の対象一覧はmanifestに保持し、通常のretrieveでは組織への一覧探索を行わない。<br>新たに取得する標準選択リストやメールテンプレートは、一覧を確認してmanifestへ追加する。                                  |

### 権限・実行条件

| 必要な権限・前提条件                                                                             |
| ------------------------------------------------------------------------------------------------ |
| Salesforce CLIを実行できるSalesforce DXプロジェクト内で実行する。                                |
| Default Target Orgが設定され、認証済み組織一覧から一意に確認できる必要がある。                   |
| 接続ユーザーには、manifestに含まれるmetadataを取得できる権限が必要。                             |
| retrieveはローカルファイルを作成または上書きするため、実行前に未コミット差分と上書き影響を確認。 |

---

## エラー判定

| 条件                                    | 動作                                                  |
| --------------------------------------- | ----------------------------------------------------- |
| 引数が指定された                        | CLIを呼び出さず終了コード`1`で停止する                |
| manifest検査に失敗した                  | 組織確認前に終了コード`1`で停止する                   |
| 接続組織を確認できない                  | retrieveを開始せず終了コード`1`で停止する             |
| 接続組織が承認されない                  | retrieveを開始せず終了コード`0`で終了する             |
| CLIまたはJSON結果を成功と確認できない   | 現在のmanifestで停止し終了コード`1`を返す             |
| 取得warningまたは10,000件到達を検出した | 後続を続行し、最後に対象をまとめて終了コード`1`を返す |

---

## 処理詳細

```text
manifest検査
  ↓
Default Target Orgの確認
  ↓
接続組織の承認
  ↓
manifestを定義順に取得
  ↓
manifest単位で結果を判定・表示
  ↓
全体結果を表示
```

### 1. manifestを検査する

組織へ接続する前に、すべての分割manifestについて次を確認。

| 項目         | 内容                                                   |
| ------------ | ------------------------------------------------------ |
| ファイル     | ファイルが存在する                                     |
| バージョン   | `<version>`が1件ある                                   |
| 種別         | `<types>`ごとに`<name>`が1件、`<members>`が1件以上ある |
| 同一manifest | 同じmanifest内でmetadata typeが重複していない          |
| 取得対象     | 取得対象metadata typeが1件以上ある                     |
| API          | API versionが`sfdx-project.json`と一致する             |

検査に成功すると、manifest数、重複を除いたmetadata type数、API versionを表示。

```text
retrieve manifest確認: <manifest数> manifests / <metadata type数> metadata types / API <version>
```

表示される件数は現在のmanifestから計算する。固定された組織全体のmetadata件数ではない。

### 2. Default Target Orgを確認する

Default Target Orgを認証済み組織一覧と照合し、対象組織を表示。

```text
接続組織を確認してください。
・Alias: my-org
・Username: user@example.com
・URL: https://example.my.salesforce.com
・Org Type: Sandbox
```

対象を特定できない場合や組織種別を判定できない場合は、retrieveを開始しない。

### 3. 接続組織を承認する

次の確認へ`y`または`Y`を入力した場合だけ続行する。

```text
この組織からメタデータを取得しますか？ [y/N]:
```

承認されなかった場合は、Salesforce CLIによるretrieveを実行せず正常終了する。

### 4. manifestを順番に取得する

組織確認前に検査したmanifestの内容を実行専用の一時ファイルに書き出し、表示した組織のユーザー名を指定して順番に取得する。

```sh
sf project retrieve start \
  --manifest <一時ディレクトリ>/retrieve-profile.xml \
  --target-org <確認したusername> \
  --wait 120 \
  --json
```

`--wait 120`は1 manifestの完了を最大120分待つ指定。スクリプト全体の制限時間ではない。実行中は30秒ごとに、現在のmanifestを開始してからの経過時間と、表示した時点のローカル日時を表示。

```text
[<実行位置>/<manifest数>] <manifest名> を取得します。
・実行中: <経過秒数>秒経過｜<ローカル日時>
```

### 5. manifest単位で結果を判定する

Salesforce CLIの終了状態とJSON結果から次を確認。

| 項目       | 内容                                                      |
| ---------- | --------------------------------------------------------- |
| CLI        | CLIプロセスとJSONのstatusが成功している                   |
| JSON       | JSONを解析できる                                          |
| 取得結果   | retrieve resultがある                                     |
| ファイル   | `files`または`inboundFiles`で取得ファイル結果を確認できる |
| メタデータ | Metadata APIが明示した失敗または未完了状態ではない        |

数値文字参照やCDATAを含む指定も空白だけなら取得開始前に拒否する。

成功したファイルからcomponent数とsource形式のファイル数を集計する。`fileProperties`がある場合は、Metadata API形式のファイル数とmetadata type別の件数も集計する。

```text
・結果: 成功
・取得component: <component数>件
・取得ファイル: <source形式のファイル数>件
・API取得ファイル: <Metadata API形式のファイル数>件
・APIファイル種別: <metadata type> <ファイル数>件
・所要時間: <経過秒数>秒
```

### 6. warningと失敗を処理する

| 項目       | 内容                                                                                                                                                                                                             |
| ---------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Salesforce | Salesforce CLI自体の案内warningは表示するが、取得の完全性を要確認にはしない。                                                                                                                                    |
| メタデータ | Metadata APIの取得warningまたは失敗状態のファイルがある場合は要確認とし、後続manifestを続行する。失敗の詳細がなければ種別とAPI名、または対象不明と表示する。識別できない取得結果やnullの要素は集計せず停止する。 |
| 取得時     | Metadata API形式のファイル数が10,000件以上の場合は要確認とし、後続manifestを続行する。                                                                                                                           |
| CLI        | CLIの非0終了、解析不能なJSON、未知の成功応答、未完了状態などは失敗とし、そのmanifestで停止する。                                                                                                                 |
| 自動取得   | 自動retryや確認目的の再retrieveは行わない。                                                                                                                                                                      |

warningとmetadata type別件数は、それぞれ表示上限まで出力し、超過分は省略件数を表示。

### 7. 全体結果を表示する

すべて成功した場合は、次を表示して終了コード`0`を返す。

```text
すべてのメタデータ取得が完了しました。
```

要確認結果がある場合は、すべてのmanifestを実行した後に対象manifestと理由をまとめ、終了コード`1`を返す。

```text
すべてのmanifestを実行しましたが、要確認の取得結果があります。
・<manifest名>: 取得warning <warning数>件を記録しました。
```

hard failureの場合は、発生したmanifestの結果を表示し、後続manifestを実行せず終了コード`1`を返す。

### 制約・注意事項

| 制約・注意点                                                                                                                                              |
| --------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 各manifestは独立したretrieve。複数manifestの取得をまたぐ一括トランザクションや同一時点の組織snapshotではない。                                            |
| 途中で失敗しても、それ以前に完了したmanifestのローカル変更はロールバックされない。                                                                        |
| `--wait 120`を超過すると現在のmanifestを失敗として停止する。retrieveにはCLIのresumeまたはreportコマンドを使用しない。                                     |
| 1回のMetadata API retrieveには10,000ファイルと圧縮ZIPサイズの上限がある。10,000件未満でもサイズ上限などで失敗する可能性がある。                           |
| manifestのmetadata type一覧は組織上の全metadata componentを保証しない。                                                                                   |
| 具体名を列挙する対象は、新しいcomponentが組織へ追加されても自動では取得対象にならない。別の組織では、列挙されたcomponentが存在しない場合もある。          |
| Profileの権限設定とTranslationsの翻訳内容は、同じretrieve要求に含めた関連metadataに依存する。<br>manifest一覧上の先頭または末尾であることには依存しない。 |
| 取得後はGit差分を確認し、Salesforce側の並び替えや既定値補完と実際の設定差分を区別する。                                                                   |

### 既知の差異・確認事項

| 項目       | 内容                                                                                                                                                                                          |
| ---------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 確認状況   | 状態: 未確認（承認済み要求または外部契約との比較元を特定していない）                                                                                                                          |
| Node.js    | Node.jsテストでは、manifest計画、CLI引数、模擬JSONによる結果判定を確認している。                                                                                                              |
| CLI        | CLIの成功とwarningなしは、取得対象の網羅性を保証しない。<br>`StandardValueSet`と`EmailTemplate`は、ワイルドカード指定で取得されない場合があるため、manifestの具体名と取得ファイルを照合する。 |
| 名称       | 具体名の一覧は各manifestを正とする。CLIによる標準選択リスト一覧の生成は既知の候補名に基づくため、候補一覧に含まれない対象の網羅性は保証しない。                                               |
| メタデータ | Metadata APIのファイル数上限に近い取得や待機時間を超える長時間retrieveでは、manifest単位の結果とGit差分を確認。<br>対象組織・CLI・API versionごとの実行結果はPRとログへ記録する。             |

### テストコードと確認内容

[テストコードと確認内容](tests.md)
