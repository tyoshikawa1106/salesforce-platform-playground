# Scratch Org 再現の前提と設定

## 概要

Scratch Org 再現時に確認する Installed Package、alias、Scratch definition の参照情報。実行手順は [Scratch Org 再現ルール](scratch-org-rebuild-rules.md) を参照する。

---

## Installed Package の確認

| 確認項目                                                                                                                                                                                                     |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Salesforce 組織の installed package は Scratch Org に自動では引き継がれない。<br>必要な package がある場合は、Scratch Org 作成後、metadata deploy より前に `sf package install` で明示的にインストールする。 |
| 比較元の Salesforce 組織の package は Tooling API で確認する。                                                                                                                                               |

```sh
sf data query \
    --use-tooling-api \
    --query "SELECT SubscriberPackage.Name, SubscriberPackage.NamespacePrefix, SubscriberPackageVersion.Name FROM InstalledSubscriberPackage" \
    --target-org <source-org-alias>
```

Package License が残っていないかも確認する。

```sh
sf data query \
    --query "SELECT NamespacePrefix, Status, AllowedLicenses, UsedLicenses FROM PackageLicense" \
    --target-org <source-org-alias>
```

package が必要な場合は、`04t...` の Package Version Id を確認し、次の順序で反映する。

```sh
sf package install --package 04tXXXXXXXXXXXXXXX --target-org <scratch-org-alias> --wait 30 --publish-wait 30
```

```text
1. Scratch Org 作成
2. 必要 package install
3. 反映実行者用 Permission Set deploy / assign
4. manifest/rebuild-scratch-org.xml deploy
5. 外部クライアントアプリ、OAuth 設定、接続定義、関連する権限セットの反映
6. Scratch Org ユーザー用 Permission Set assign
7. Apex test
```

| 確認項目                                                                                                                                                                          |
| --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `node scripts/scratch-org/steps/deploy.js --alias <scratch-org-alias>`は、Scratch Orgであることを確認して反映実行者の権限を準備してから、manifestを反映する。                     |
| [通常構築](scratch-org-rebuild-rules.md#oauth-設定を含む通常構築)では、手順 5 で `deploy-external-client-apps.js` を実行し、成功後に手順 6 に進む。                               |
| [アプリの枠だけを作成する場合](scratch-org-rebuild-rules.md#ai-エージェントによる初期構築)は、手順 4 の初期反映に `--shells-only` を指定し、手順 5 ではアプリ本体だけを反映する。 |
| 権限の範囲、割り当てが残ること、失敗時の停止条件は[Scratch Org管理スクリプト](../specifications/scripts/scratch-org-management/index.md)を参照する。                              |

---

## alias ルール

Scratch Org の alias は、個人名や用途が固定された値ではなく、通常は `scratch-org` にする。

```text
scratch-org
```

同じ日に複数の Scratch Org を作成する場合は、作成前にユーザーへ alias を確認する。
確認した alias は `--alias` で明示する。

```sh
node scripts/scratch-org/setup.js --alias <scratch-org-alias>
```

作成後の deploy、retrieve、Permission Set assign、test data import、削除では、作成時に使った alias を `<scratch-org-alias>` として明示する。
報告にもこの alias を書き、ユーザー名や org 固有 URL は書かない。

---

## Scratch definition の扱い

| 項目         | 内容                                                                                                                                                                                                       |
| ------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 定義ファイル | `config/project-scratch-def.json` の `features` は、通常時は Scratch Org 作成に必要な最小限だけを指定する。<br>主要な標準オブジェクトの再現性を上げる追加 feature は、必要になった時点で目的別に追加する。 |
| 定義ファイル | ただし、Scratch Org 作成時に Dev Hub 側で許可されているものだけが使える。                                                                                                                                  |
| 定義ファイル | Commerce、Industry、Loyalty、Einstein、Health Cloud、Financial Services Cloud など、契約や追加 package に強く依存する feature は、必要になった時点で個別に追加する。                                       |
| 定義ファイル | 数量付きfeatureの設定値と採用するfeatureは `config/project-scratch-def.json` を正とする。<br>CLI schemaに候補があっても、対象Dev Hubで利用できるとは限らない。                                             |
| 定義ファイル | 数量や利用可否はDev Hub、edition、Salesforce release、CLI schemaに依存するため、definition fileまたはDev Hubを変更するときに再確認する。<br>実行結果は対象変更のPRとログへ記録する。                       |
| 個人取引先   | 個人取引先を含む機能を検証するため、Scratch definitionで`PersonAccounts`を有効にする。<br>法人・個人取引先の混在を、既存のAccountオブジェクトで確認する。                                                  |
