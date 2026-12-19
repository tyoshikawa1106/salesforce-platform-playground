# データボードのテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

定義に従って件数カードを表示し、再取得に失敗しても再試行できる。

---

## テストコード一覧

| テストコード                                                                                                                                    | 確認内容                                           |
| ----------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------- |
| [lwcDiagnosticUtils.test.js](../../../../force-app/main/default/lwc/lwcDiagnosticUtils/__tests__/lwcDiagnosticUtils.test.js)                    | 共通：本文・URL の除外と同じ診断の再表示防止       |
| [objectMetricsOverview/localError.test.js](../../../../force-app/main/default/lwc/objectMetricsOverview/__tests__/localError.test.js)           | 処理位置と例外の分類                               |
| [objectMetricsOverview.test.js](../../../../force-app/main/default/lwc/objectMetricsOverview/__tests__/objectMetricsOverview.test.js)           | カードの先行表示と件数の反映                       |
| [objectMetricsOverviewLogic.test.js](../../../../force-app/main/default/lwc/objectMetricsOverview/__tests__/objectMetricsOverviewLogic.test.js) | カードの順序・名称・アイコンと定義の照合           |
| [localBusinessError.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/localBusinessError.test.js)                    | エラー通知の改行と代替文言                         |
| [objectRecordSearch/localError.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/localError.test.js)                 | 処理位置と例外の分類                               |
| [objectRecordSearch.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearch.test.js)                    | 検索結果のリンクと選択行の削除                     |
| [objectRecordSearchDisplay.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearchDisplay.test.js)      | 説明・メール本文の折り返し                         |
| [objectRecordSearchForm.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearchForm.test.js)            | オブジェクトとモードに応じたレイアウト選択         |
| [objectRecordSearchFormFlow.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearchFormFlow.test.js)    | 接続状態に応じた作成画面の起動                     |
| [objectRecordSearchLogic.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearchLogic.test.js)          | 画面の条件から検索要求への変換                     |
| [objectRecordSearchPaging.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearchPaging.test.js)        | 検索失敗後の再試行条件                             |
| [objectRecordSearchState.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearchState.test.js)          | ページと並び順の初期化・更新                       |
| [salesforceApiUtils.test.js](../../../../force-app/main/default/lwc/salesforceApiUtils/__tests__/salesforceApiUtils.test.js)                    | 共通：Apex と UI API のエラー表示順                |
| [ObjectMetricCatalogTest.cls](../../../../force-app/main/default/classes/ObjectMetricCatalogTest.cls)                                           | 共通：表示キーと定義の対応、定義順と返却値の独立性 |
| [ObjectMetricsOverviewControllerTest.cls](../../../../force-app/main/default/classes/ObjectMetricsOverviewControllerTest.cls)                   | 画面に返すオブジェクト別の集計結果                 |
| [ObjectMetricsOverviewQueryRunnerTest.cls](../../../../force-app/main/default/classes/ObjectMetricsOverviewQueryRunnerTest.cls)                 | 件数取得計画の実行順と未設定時の照会抑止           |
| [ObjectMetricsOverviewServiceTest.cls](../../../../force-app/main/default/classes/ObjectMetricsOverviewServiceTest.cls)                         | 参照できない対象の除外と件数未取得時の表示         |
| [ObjectMetricsOverviewSelectorTest.cls](../../../../force-app/main/default/classes/ObjectMetricsOverviewSelectorTest.cls)                       | 利用者権限での件数照会と未指定・失敗の区別         |
| [ObjectMetricsOverviewItemWrapperTest.cls](../../../../force-app/main/default/classes/ObjectMetricsOverviewItemWrapperTest.cls)                 | 定義と件数の有無に応じたカードの表示内容           |
| [ObjectMetricsOverviewSummaryWrapperTest.cls](../../../../force-app/main/default/classes/ObjectMetricsOverviewSummaryWrapperTest.cls)           | 集計項目の保持と未設定時の一覧                     |

---

## 主なテストケース

- 例外名と Salesforce 応答から種類を判定し、本文や URL を除外してスタック位置を最大8件に絞る。
- 同じ診断の更新を省略し、コンソールに出力しないことを確認する。
- 初回描画からカード名とアイコンを表示し、件数応答を同じカードへ反映する。
- 空結果の再取得中もカードを先行表示し、完了したら応答に従う。
- 先行表示の全カードがApexカタログの順序・キー・名前・アイコンに一致する。
- Apex応答を画面管理用の件数項目へ正規化する。
- 日時列に時分を表示し、日付列には時刻を加えない。
- ソート可否が明示された列だけソート操作を表示する。
- オブジェクトごとにフォームの機能を返し、対象とモードに合う UI API のレイアウトを選ぶ。
- isConnectedが公開されない環境でも接続中は作成モーダルを開く。
- 作成可能項目がなくても更新可能なレコードを編集できる。
- 画面状態からApex検索要求を生成する。
- Apex検索成功応答を一覧とページング状態へ変換する。
- ApexとUI APIの異なる応答形式を入力順で表示する。
- 応答がない場合の既存メッセージと代替文言の優先順位を維持する。

件数の再取得が失敗した後に再試行すると、応答を待つ間にエラーと診断が消えることを確認する。

[ObjectMetricCatalogTest](../../../../force-app/main/default/classes/ObjectMetricCatalogTest.cls)で、カード定義の順序、キーとオブジェクトの対応、許可対象、返却一覧の独立性を確認すること

| 検証内容                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [ObjectMetricsOverviewControllerTest](../../../../force-app/main/default/classes/ObjectMetricsOverviewControllerTest.cls)、[ObjectMetricsOverviewQueryRunnerTest](../../../../force-app/main/default/classes/ObjectMetricsOverviewQueryRunnerTest.cls)、[ObjectMetricsOverviewServiceTest](../../../../force-app/main/default/classes/ObjectMetricsOverviewServiceTest.cls)、[ObjectMetricsOverviewSelectorTest](../../../../force-app/main/default/classes/ObjectMetricsOverviewSelectorTest.cls) で、カタログ順、主要オブジェクトの実件数、0件、不明なAPI名、例外、クエリ数、集計上限の境界を確認すること |
| `objectMetricsOverview.test.js` で、初期表示、読込中、件数表示、上限表示、エラー、再読み込み、カード選択、検索画面からの復帰を確認すること                                                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| ホームページ上でカードの表示順、ラベル、アイコン、レスポンシブ表示を確認する。                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| Apexではメタデータの存在・参照可否と残りSOQL数を内部引数で指定し、未取得と正常な0件を区別する。<br>件数取得計画の上限は内部コンストラクタへ2を渡し、2件の受付と3件の拒否を検証する。<br>通常の上限は50件。                                                                                                                                                                                                                                                                                                                                                                                                  |
