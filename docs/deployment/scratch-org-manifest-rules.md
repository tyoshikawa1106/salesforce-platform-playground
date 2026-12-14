# Scratch Org manifest 運用ルール

| 項目     | 内容                                                                                                                                                                                 |
| -------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 目的     | この文書は、AI エージェントが Scratch Org と manifest を使って Salesforce メタデータを取得・反映するときの scope 管理ルールを定義します。                                            |
| 適用範囲 | Salesforce DX で Scratch Org を使う場合、manifest は用途ごとに分けます。<br>同じ XML をすべての retrieve / deploy に使うと、不要な標準メタデータや組織固有設定を混ぜやすくなります。 |

## manifest の役割

| 用途                            | 役割                                                                |
| ------------------------------- | ------------------------------------------------------------------- |
| Scratch Org 初期反映用 manifest | ローカルの metadata を Scratch Org に投入する範囲を固定する         |
| 作業対象 manifest               | Scratch Org で作成、変更する metadata だけを retrieve / deploy する |
| 広い調査用 manifest             | org の状態や取得可否を調べるために一時的に使う                      |

| 項目           | 内容                                                                                                                                                                                                                                     |
| -------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 対象の選定     | 作業開始前に対象を決め、Scratch Org からの取得、反映先での事前検証、deploy に同じ作業対象 manifest を使います。<br>初期反映用 manifest を別組織への反映に流用しません。                                                                  |
| 初期反映と取得 | Scratch Org 初期反映用 manifestは、`scripts/scratch-org/test/manifest.node.js`でGit管理中のローカルsourceと照合します。                                                                                                                  |
| 初期反映と取得 | ファイル単位のmetadataと主要なCustomObject配下metadataについて、manifestへの追加漏れと削除済みmemberの残存を検出します。                                                                                                                 |
| 初期反映と取得 | 初期反映から意図的に除外するmetadataはテスト内で明示し、新しいsourceを暗黙に除外しません。                                                                                                                                               |
| Git管理        | `.gitignore`でGit管理外にしている標準metadataは、ローカルretrieveの有無によってテスト結果を変えません。<br>これらはsourceとの照合対象にせず、metadata typeと個別memberがmanifestへ固定され、重複やワイルドカードがないことを検証します。 |

---

## Scratch Org からの変更の取り込み

| 項目     | 内容                                                                                                                                 |
| -------- | ------------------------------------------------------------------------------------------------------------------------------------ |
| 作業対象 | Scratch Org から別組織へ直接 deploy せず、ローカルで Git 差分を確認してから変更を Git 経由で反映します。                             |
| ソース   | `force-app` 全体の retrieve や、取得差分を機械的に反映対象へ追加する操作は行いません。                                               |
| manifest | 作業対象 manifest には変更するメタデータだけを列挙します。例えば Apex クラスと対応するテストを変更するときは、次のように指定します。 |

```xml
<types>
    <members>MyService</members>
    <members>MyServiceTest</members>
    <name>ApexClass</name>
</types>
```

取得前に既存の変更と上書き範囲を確認。次の例では作業単位のファイル名を `scratch-work.xml` としています。

```sh
sf project retrieve start --manifest manifest/scratch-work.xml --target-org <scratch-org-alias>
git status --short
git diff
```

| 項目         | 内容                                                                                                                          |
| ------------ | ----------------------------------------------------------------------------------------------------------------------------- |
| 対象外       | 対象外の標準メタデータ、組織固有値、意図しない権限変更が含まれる場合は反映を止めます。                                        |
| 作業ツリー   | 取得値と既存の作業を保持し、対象外のメンバーを作業対象 manifest から外します。                                                |
| 同一メンバー | 同じメンバー内に不要な変更が混在している場合は、manifest だけでは分離できないため、差分と対応方針を確認するまで反映しません。 |
| 対象変更     | 対象を変更した場合は変更後の範囲で改めて検証します。                                                                          |

---

## Apex の変更を別組織へ反映する場合

Apex テストは Scratch Org で先に実行します。反映前に、ローカルのソース、Git 差分、反映先、反映先での検証結果が同じ変更に対応することを確認。

```sh
sf apex run test --test-level RunLocalTests --result-format human --target-org <scratch-org-alias> --wait 30
```

### DevOps Center を使う場合

DevOps Center では Pull Request や Work Item の単位で変更を昇格します。

---

## 広い dry-run の位置づけ

`force-app` 全体の dry-run は、Salesforce 組織から大きく retrieve した直後や、Scratch Org 初期反映用 manifest の範囲を見直す場合だけ、失敗範囲の調査に使います。

```sh
sf project deploy start --dry-run --source-dir force-app --target-org <scratch-org-alias> --wait 30
```

広い dry-run で失敗した metadata は、Scratch Org の機能差、標準 namespace、組織固有値、更新不可コンポーネントなどに分けて扱います。
必要なものだけを Scratch Org の設定、作業対象 manifest、または個別 metadata に反映します。
