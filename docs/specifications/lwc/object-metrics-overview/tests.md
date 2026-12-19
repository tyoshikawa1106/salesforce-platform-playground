# データボードのテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

定義に従って件数カードを表示し、再取得に失敗しても再試行できる。

---

## テストコード一覧

| テストコード                                                                                                                                    | 確認内容                                                                                                                                                   |
| ----------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [lwcDiagnosticUtils.test.js](../../../../force-app/main/default/lwc/lwcDiagnosticUtils/__tests__/lwcDiagnosticUtils.test.js)                    | 例外名と Salesforce 応答から種類を判定し、本文や URL を除外してスタック位置を最大8件に絞る。同じ診断の更新を省略し、コンソールに出力しないことを確認する。 |
| [localError.test.js](../../../../force-app/main/default/lwc/objectMetricsOverview/__tests__/localError.test.js)                                 | 画面固有の処理位置と例外の分類を維持する。                                                                                                                 |
| [objectMetricsOverview.test.js](../../../../force-app/main/default/lwc/objectMetricsOverview/__tests__/objectMetricsOverview.test.js)           | 初回描画からカード名とアイコンを表示し、件数応答を同じカードへ反映する。空結果の再取得中もカードを先行表示し、完了したら応答に従う。                       |
| [objectMetricsOverviewLogic.test.js](../../../../force-app/main/default/lwc/objectMetricsOverview/__tests__/objectMetricsOverviewLogic.test.js) | 先行表示の全カードがApexカタログの順序・キー・名前・アイコンに一致する。Apex応答を画面管理用の件数項目へ正規化する。                                       |
| [localBusinessError.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/localBusinessError.test.js)                    | トーストの空要素を除き改行と代替文言を維持する。                                                                                                           |
| [localError.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/localError.test.js)                                    | 画面固有の処理位置と例外の分類を維持する。                                                                                                                 |
| [objectRecordSearch.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearch.test.js)                    | 検索結果に標準のレコード URL を表示し、選択した行を Apex で削除する。                                                                                      |
| [objectRecordSearchDisplay.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearchDisplay.test.js)      | 日時列に時分を表示し、日付列には時刻を加えない。ソート可否が明示された列だけソート操作を表示する。                                                         |
| [objectRecordSearchForm.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearchForm.test.js)            | オブジェクトごとにフォームの機能を返し、対象とモードに合う UI API のレイアウトを選ぶ。                                                                     |
| [objectRecordSearchFormFlow.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearchFormFlow.test.js)    | isConnectedが公開されない環境でも接続中は作成モーダルを開く。作成可能項目がなくても更新可能なレコードを編集できる。                                        |
| [objectRecordSearchLogic.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearchLogic.test.js)          | 画面状態からApex検索要求を生成する。Apex検索成功応答を一覧とページング状態へ変換する。                                                                     |
| [objectRecordSearchPaging.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearchPaging.test.js)        | 再試行には直前に失敗した検索条件を使う。後続ページの再取得に失敗しても再試行できる。                                                                       |
| [objectRecordSearchState.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearchState.test.js)          | ページと並び順の初期値を生成し、応答とページ移動に応じて表示状態を更新する。                                                                               |
| [salesforceApiUtils.test.js](../../../../force-app/main/default/lwc/salesforceApiUtils/__tests__/salesforceApiUtils.test.js)                    | ApexとUI APIの異なる応答形式を入力順で表示する。応答がない場合の既存メッセージと代替文言の優先順位を維持する。                                             |
| [ObjectMetricCatalogTest.cls](../../../../force-app/main/default/classes/ObjectMetricCatalogTest.cls)                                           | 一覧の定義と表示順                                                                                                                                         |
| [ObjectMetricsOverviewControllerTest.cls](../../../../force-app/main/default/classes/ObjectMetricsOverviewControllerTest.cls)                   | 公開メソッドの入力と応答                                                                                                                                   |
| [ObjectMetricsOverviewQueryRunnerTest.cls](../../../../force-app/main/default/classes/ObjectMetricsOverviewQueryRunnerTest.cls)                 | 集計クエリの実行                                                                                                                                           |
| [ObjectMetricsOverviewServiceTest.cls](../../../../force-app/main/default/classes/ObjectMetricsOverviewServiceTest.cls)                         | 業務処理の判定と実行結果                                                                                                                                   |
| [ObjectMetricsOverviewSelectorTest.cls](../../../../force-app/main/default/classes/ObjectMetricsOverviewSelectorTest.cls)                       | 対象レコードの取得条件                                                                                                                                     |

---

## 主なテストケース

件数の再取得が失敗した後に再試行すると、応答を待つ間にエラーと診断が消えることを確認する。

[ObjectMetricCatalogTest](../../../../force-app/main/default/classes/ObjectMetricCatalogTest.cls)で、カード定義の順序、キーとオブジェクトの対応、許可対象、返却一覧の独立性を確認すること

| 検証内容                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [ObjectMetricsOverviewControllerTest](../../../../force-app/main/default/classes/ObjectMetricsOverviewControllerTest.cls)、[ObjectMetricsOverviewQueryRunnerTest](../../../../force-app/main/default/classes/ObjectMetricsOverviewQueryRunnerTest.cls)、[ObjectMetricsOverviewServiceTest](../../../../force-app/main/default/classes/ObjectMetricsOverviewServiceTest.cls)、[ObjectMetricsOverviewSelectorTest](../../../../force-app/main/default/classes/ObjectMetricsOverviewSelectorTest.cls) で、カタログ順、主要オブジェクトの実件数、0件、不明なAPI名、例外、クエリ数、集計上限の境界を確認すること |
| `objectMetricsOverview.test.js` で、初期表示、読込中、件数表示、上限表示、エラー、再読み込み、カード選択、検索画面からの復帰を確認すること                                                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| ホームページ上でカードの表示順、ラベル、アイコン、レスポンシブ表示を確認する。                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| Apexではメタデータの存在・参照可否と残りSOQL数を内部引数で指定し、未取得と正常な0件を区別する。<br>件数取得計画の上限は内部コンストラクタへ2を渡し、2件の受付と3件の拒否を検証する。<br>通常の上限は50件。                                                                                                                                                                                                                                                                                                                                                                                                  |
