# テストデータ投入手順

## 概要

画面、Flow、トリガーの動作確認に使う合成データを投入する。Apex テスト用のデータは各テストクラス内で作成する。

| 目的                                       | 実行方法                                      |
| ------------------------------------------ | --------------------------------------------- |
| 主要標準オブジェクトのデータをまとめて作成 | [標準データ](#標準データ)                     |
| 取引先やケース画面のデータだけを作成       | [対象を限定する場合](#対象を限定する場合)     |
| Scratch Org にロールとユーザーを追加       | [組織エクスプローラー](#組織エクスプローラー) |

---

## 前提条件

通常の投入先は Salesforce CLI の既定の組織。`sf config get target-org` で対象を確認する。投入コマンドの引数で別の組織は指定できない。

- 標準データは Sandbox、Scratch Org、Developer Edition に限る。本番環境や対象・種別を判定できない組織には投入しない。
- [Scratch Org セットアップ](scratch-org-setup.md)では作成した組織を引き継ぐ。既定の組織を変更したり、通常の投入コマンドを重ねて実行したりしない。

---

## 実行前の確認

[投入計画](../../scripts/setup/plans/import-test-data-plan.json)で作成順と対象を確認する。**一括投入にも以下の更新・削除が含まれる。** 同じ接頭辞を持つ既存データがないか、実行前に確認する。

| 対象                                                                             | 再実行時の影響                                                                                                                             |
| -------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------ |
| 商品と標準価格                                                                   | 既存のテスト商品と標準価格を更新する。商品コードの重複やテスト用でない同一コードの商品がある場合は処理を停止する。                         |
| [ケースのメール](../../scripts/apex/test-data/seed-case-email-message-list.apex) | 基準ケースに紐づき、件名が `[TEST-LWC-BULK]` で始まるメールを削除して作り直す。                                                            |
| [関連ケース](../../scripts/apex/test-data/seed-case-related-case-list.apex)      | 件名が `[TEST-LWC-RELATED]` で始まるケースを最大 10,000 件削除して作り直す。削除対象は基準ケースと同じ取引先や取引先責任者に限定されない。 |

dry-run はローカルのファイルと実行予定を確認する。組織に接続しないため、権限や入力規則、削除対象の実レコードは確認できない。

---

## 実行手順

### 標準データ

1. `npm run setup:data:dry-run` で投入順と対象を確認する。
2. `npm run setup:data` を実行する。
3. 表示された別名、ユーザー名、URL、組織種別が想定どおりの場合だけ `y` または `Y` を入力する。

商品の標準価格を設定する際に標準価格表を有効化する。標準データには Knowledge、レポート、ダッシュボード、ユーザーを含めない。実行条件と処理の詳細は[テストデータ投入スクリプト仕様](../specifications/scripts/test-data-import/index.md)を参照する。

### 対象を限定する場合

一括投入の代わりに、投入計画の `label` を `--only` で指定する。依存する親レコードは事前に用意する。以下は取引先だけを投入する例。dry-run と実投入で同じ値を使い、実投入時に接続先を確認する。

```sh
npm run setup:data:dry-run -- --only standard-objects-accounts
npm run setup:data -- --only standard-objects-accounts
```

ケース画面用のデータは、件名が「[TEST] ノートPCの初期設定方法を確認したい」のケースを基準にする。

| label                     | 確認する画面                                                                                                                          |
| ------------------------- | ------------------------------------------------------------------------------------------------------------------------------------- |
| `case-email-message-list` | [ケースメールメッセージ一覧](../specifications/lwc/case-email-message-list/index.md)の追加読み込み、長文・短文の表示                  |
| `case-related-case-list`  | [最近の問い合わせ](../specifications/lwc/case-related-case-list/index.md)の顧客・会社タブ。基準ケースには取引先と取引先責任者が必要。 |

### 組織エクスプローラー

Scratch Org 専用。通常の `setup:data` には含まれない。Scratch Org セットアップでは標準データの投入成功後に追加確認があるため、別途実行する必要はない。

1. `npm run setup:org-explorer -- --dry-run` で[データ定義](../../scripts/setup/plans/org-explorer-demo.json)を確認する。
2. `npm run setup:org-explorer` で対象組織を確認し、作成を承認する。
3. `npm run setup:org-explorer -- --verify` で結果を照合する。

ユーザーは無効な状態で作成する。再実行時は不足分だけを作成し、既存の所属や上司は更新しない。後始末は[デモデータ作成スクリプト仕様](../specifications/scripts/org-explorer-demo/index.md)を参照する。

---

## 実行結果の確認

実行キーごとに作成・削除・スキップ件数を確認する。`<alias>` は投入先の別名に置き換える。報告には別名を使い、実ユーザー名や組織固有の URL は記載しない。

```sh
sf data query --file scripts/soql/test-data-check-queries/accounts.soql --target-org <alias>
sf data query --file scripts/soql/test-data-check-queries/opportunities.soql --target-org <alias>
sf data query --file scripts/soql/test-data-check-queries/cases.soql --target-org <alias>
```

---

## エラー時の対応

途中で失敗しても、完了した処理の変更は残る。出力から失敗した実行キーを特定し、投入済みのデータと再実行時の削除範囲を確認する。件数を取得できない場合も確認せずに再投入しない。標準データの投入を中止した場合や失敗した場合は追加投入に進まない。

---

## データ追加時の注意

| 項目       | 内容                                                                                          |
| ---------- | --------------------------------------------------------------------------------------------- |
| 個人情報   | 実在の個人情報、顧客情報、秘密情報を入れない。                                                |
| 組織固有値 | org 固有の ID を固定しない。                                                                  |
| 検証       | validation rule、required field、picklist 値を describe で確認する。                          |
| 投入順     | 親子関係のあるデータは親から投入する。                                                        |
| 自動処理   | Trigger / Flow の bulk 動作を見たい場合は、200 件境界を超える件数を用意する。                 |
| 投入方法   | データ投入はメタデータの反映ではないため、投入したレコードを Git 差分や manifest に含めない。 |
