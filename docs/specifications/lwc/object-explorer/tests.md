# オブジェクトエクスプローラーのテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

組織とユーザーを確認し、対象が一致した場合だけ設定を保存する。

起点取得失敗後のモード変更、同じ項目の所有者候補の再検索（0件）、同じモーダルでのCSV再出力、別ファイルの再取込で古い診断が消えることを確認する。編集破棄と認証解除の確認表示に失敗した後、再確認で取り消した場合も前回の診断が残らず、入力や認証が維持されることを確認する。

---

## テストコード一覧

| テストコード                                                                                                                          | 確認内容                                                                               |
| ------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------- |
| [lwcDiagnosticUtils.test.js](../../../../force-app/main/default/lwc/lwcDiagnosticUtils/__tests__/lwcDiagnosticUtils.test.js)          | [共通処理](../../screen-and-report-components.md#共通処理のテスト)の診断情報と重複判定 |
| [localDiagnostic.test.js](../../../../force-app/main/default/lwc/objectExplorer/__tests__/localDiagnostic.test.js)                    | 診断情報の処理位置と例外分類                                                           |
| [objectExplorer.test.js](../../../../force-app/main/default/lwc/objectExplorer/__tests__/objectExplorer.test.js)                      | 未選択時の照会抑止と選択後の表示                                                       |
| [objectExplorerLogic.test.js](../../../../force-app/main/default/lwc/objectExplorer/__tests__/objectExplorerLogic.test.js)            | 構造・分類 CSV のファイル名と出力日時                                                  |
| [objectExplorerReadOnly.test.js](../../../../force-app/main/default/lwc/objectExplorer/__tests__/objectExplorerReadOnly.test.js)      | 分類の編集権限がない場合の表示制限                                                     |
| [objectExplorerLookup.test.js](../../../../force-app/main/default/lwc/objectExplorerLookup/__tests__/objectExplorerLookup.test.js)    | 親への検索語と選択値の通知                                                             |
| [csvExportModalLogic.test.js](../../../../force-app/main/default/lwc/csvExportModal/__tests__/csvExportModalLogic.test.js)            | 件数の取得中と 0 件の区別                                                              |
| [ObjectExplorerAuthenticationServiceTest.cls](../../../../force-app/main/default/classes/ObjectExplorerAuthenticationServiceTest.cls) | 認証状態の表示、再認証の判定、認証先の制限                                             |
| [ObjectExplorerAccessPolicyTest.cls](../../../../force-app/main/default/classes/ObjectExplorerAccessPolicyTest.cls)                   | 公開する診断情報の選別と入力件数・形式の検証                                           |
| [ObjectExplorerClassifyServiceTest.cls](../../../../force-app/main/default/classes/ObjectExplorerClassifyServiceTest.cls)             | 更新の送信と保存確定の区別、拒否理由と再確認対象                                       |
| [ObjectExplorerControllerTest.cls](../../../../force-app/main/default/classes/ObjectExplorerControllerTest.cls)                       | 不正な要求の拒否と通信失敗時の確定済み結果の保持                                       |
| [ObjectExplorerFieldServiceTest.cls](../../../../force-app/main/default/classes/ObjectExplorerFieldServiceTest.cls)                   | 項目 ID の抽出と型・説明・所有者の対応付け                                             |
| [ObjectExplorerOwnerServiceTest.cls](../../../../force-app/main/default/classes/ObjectExplorerOwnerServiceTest.cls)                   | ユーザーとグループの所有者索引と候補の絞り込み                                         |
| [ObjectExplorerSelectorTest.cls](../../../../force-app/main/default/classes/ObjectExplorerSelectorTest.cls)                           | 空の検索語でのユーザー・グループ候補の除外                                             |
| [ObjectExplorerServiceTest.cls](../../../../force-app/main/default/classes/ObjectExplorerServiceTest.cls)                             | 表示モード別の項目取得と未対応モードの拒否                                             |
| [SalesforceApiClientTest.cls](../../../../force-app/main/default/classes/SalesforceApiClientTest.cls)                                 | 共通：接続失敗と応答エラーの区別、詳細情報の非公開                                     |
| [SalesforceApiProtocolTest.cls](../../../../force-app/main/default/classes/SalesforceApiProtocolTest.cls)                             | 共通：認証先の制限と処理段階別のエラー表示                                             |
| [MetadataApiSoapCodecTest.cls](../../../../force-app/main/default/classes/MetadataApiSoapCodecTest.cls)                               | 共通：分類属性の XML 生成と SOAP 更新結果の対応付け                                    |
| [ObjectExplorerApiClientTest.cls](../../../../force-app/main/default/classes/ObjectExplorerApiClientTest.cls)                         | 監査対象 ID の検証と分割した取得要求                                                   |
| [ObjectExplorerApiProtocolTest.cls](../../../../force-app/main/default/classes/ObjectExplorerApiProtocolTest.cls)                     | 分類応答の未完了、属性欠落、重複の検出                                                 |
| [TestDataFactoryTest.cls](../../../../force-app/main/default/classes/TestDataFactoryTest.cls)                                         | 共通のデータ準備：ユーザー取得と取引先の保存有無                                       |

---

## 主なテストケース

- CSVの引用符不正では該当レコード番号と理由、拡張子不正では番号なしの理由を表示し、どちらも入力を保持する。
- 項目監査と分類保存の本人照合で、Apexの不一致コードがエラーコード欄にも表示されることを確認する。
- 認証開始URLの取得が時間切れになっても、先に判明したHTTP 403の案内が残ることを確認する。
- APIの待ち時間上限に達した場合、更新要求の送信前と、送信後に結果を再取得する段階で表示が異なることを確認する。
- データ分類設定での選択解除と、関連カードの取得失敗後の参照元の種類変更で、以前の診断が消えることを確認する。
- 未選択の初期表示では照会せず、候補選択後に同じ対象を表示する。
- 古い検索応答で最新の候補を上書きしない。
- 構造と分類のCSV名に利用者のタイムゾーンで出力日時を付ける。
- 項目の絞り込みと再利用で入力を変更しない。
- 設定参照権限がなければ認証前に停止する。
- 分類編集権限がなければ構造だけを表示し、分類設定への切り替えを拒否する。
- 検索と候補選択を値だけのイベントで親へ通知する。
- IME変換中は確定せず、キー移動にはDOMの座標だけを通知する。

| 項目           | 内容                                                                                                                                                                                                                                                      |
| -------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 組織とユーザー | 組織とユーザーが一致する場合、各IDが単独で異なる場合、応答の欠落・不正、本人確認失敗時の保存中止を検証する。<br>Jestでは数式開始文字、先頭の引用符、改行を含む分類値が出力と再入力で一致することを確認する。                                              |
| Apex           | ApexではCSV所有者数と項目監査の分割件数の境界を内部引数で2件に設定し、3件以内の未保存データで検証する。<br>通常入口の上限はそれぞれ2,000件・200件。<br>更新前の接続失敗、定義取得失敗、定義の競合はHTTPモックで再現し、更新要求を送らないことを確認する。 |
| テスト条件     | Apex テストはシステム管理者プロファイルの現在ユーザーで実行する。<br>テストのための権限セット割り当てや権限不足ユーザー作成は行わない。<br>標準権限の分岐はメモリ上の実効権限レコードで確認する。                                                         |
| テスト対象     | Apexは本体ごとの対応するテストクラスを恒久的に管理し、組織へ本体とともに反映する。<br>HTTPモックで指定ログイン情報`SalesforceApi`への接続先を検証し、認証情報には依存しない。                                                                             |
| テスト対象     | HTTPモックによる標準・カスタム項目の保存、所有者ID照合、競合・部分失敗・権限を確認し、組織の限定scopeでコンパイル・テストを実行する。<br>カバレッジは本体ごとに対応するテストクラスの実行結果で確認する。                                                 |
| テスト対象     | LWCはLogic単体とコンポーネントの操作・表示・アクセシビリティを確認する。                                                                                                                                                                                  |

| 検証内容                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 起点・モード・種別の変更、カード選択、関連検索、項目フィルター、ページをまたぐ編集保持。                                                                                                                                                                                                                                                                                                                                                                                                                        |
| 構造一覧の標準・カスタムの単独選択、両方選択、両方解除、履歴との併用を確認する。オブジェクト構造では「カスタム」の右隣に項目変更履歴を表示し、チェックのある行だけに絞り込めること。<br>構造CSVの対象・対象外・未取得が true、false、空欄になること。<br>その右に項目定義の説明とヘルプテキストを順に表示し、未設定のセルに「—」を表示すること。<br>Chromeで説明とヘルプが初期状態で折り返され、改行を維持して6行目以降をセル内でスクロールできること、片方を切り詰めて戻しても他方に影響しないことを確認する。 |
| 構造一覧と構造CSVでは、作成日の直前に保存済みの分類4列が並び、作成者・最終更新者が各日時の直後に独立して表示されること。<br>構造CSVの説明・ヘルプテキストに含まれる改行・引用符・カンマの保持と、未設定値の空欄出力。                                                                                                                                                                                                                                                                                           |
| CSVの出力と読取の往復、引用符・BOM・空行、列ずれ・重複・別対象・空欄による解除。                                                                                                                                                                                                                                                                                                                                                                                                                                |
| CSVの件数・ファイルサイズ境界、分割した所有者ID照合、無効・不明・異なるIDの拒否、未保存入力と遅延応答の保持。                                                                                                                                                                                                                                                                                                                                                                                                   |
| 分類非対応の標準項目を一覧・CSV・保存入口で除外し、分類更新可能な日時項目を維持する判定。                                                                                                                                                                                                                                                                                                                                                                                                                       |
| 標準・カスタム混在の保存、保存前の重複通信の省略、分割処理をまたぐCSV保存と失敗項目だけの再操作。                                                                                                                                                                                                                                                                                                                                                                                                               |
| 保存確認中・キャンセル時のヘッダー直下の進捗通知非表示と、保存中の表示、成功・拒否・例外時の解除。                                                                                                                                                                                                                                                                                                                                                                                                              |
| 確認待ち・分割保存中の離脱で後続を止め、再接続後の操作を古い応答で変更しないこと。送信済みの保存を待ってから再選択した対象を取得すること。候補と構造の取得中に離脱した場合も、古い応答を反映しないこと。                                                                                                                                                                                                                                                                                                        |
| 関連図の中央にスピナーを表示し、項目の追加情報を待たずに参照元と参照先を検索できること。取得完了までカード選択とCSV出力を止め、離脱後に古い応答を反映しないこと。再接続後に旧要求の分類取得失敗・監査取得失敗・監査応答の形式異常を表示しないこと。                                                                                                                                                                                                                                                             |
| 選択リスト順での分類表示と、廃止済み値の保持、表示順変更による誤った変更判定の防止。                                                                                                                                                                                                                                                                                                                                                                                                                            |
| ChromeでCSV操作の配置・表示名・ヘルプを確認する。実際の分類更新は検証対象と復元方法を限定した場合だけ実施。                                                                                                                                                                                                                                                                                                                                                                                                     |
