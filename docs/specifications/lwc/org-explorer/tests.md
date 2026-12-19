# 組織エクスプローラーのテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

組織情報の一覧、検索、階層選択で、現在の条件に対応する結果だけを表示する。

---

## テストコード一覧

| テストコード                                                                                                                                      | 確認内容                                         |
| ------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------ |
| [lwcDiagnosticUtils.test.js](../../../../force-app/main/default/lwc/lwcDiagnosticUtils/__tests__/lwcDiagnosticUtils.test.js)                      | 共通：本文・URL の除外と同じ診断の再表示防止     |
| [orgExplorer/localError.test.js](../../../../force-app/main/default/lwc/orgExplorer/__tests__/localError.test.js)                                 | 処理位置と例外の分類                             |
| [orgExplorer.test.js](../../../../force-app/main/default/lwc/orgExplorer/__tests__/orgExplorer.test.js)                                           | 表示モードとロール選択に応じた階層操作           |
| [orgExplorerLogic.test.js](../../../../force-app/main/default/lwc/orgExplorer/__tests__/orgExplorerLogic.test.js)                                 | 直下の候補の並び順と継続ページの重複排除         |
| [orgExplorerCanvas/localError.test.js](../../../../force-app/main/default/lwc/orgExplorerCanvas/__tests__/localError.test.js)                     | 処理位置と例外の分類                             |
| [orgExplorerCanvas.test.js](../../../../force-app/main/default/lwc/orgExplorerCanvas/__tests__/orgExplorerCanvas.test.js)                         | カード上のスクロールとリサイズ時の表示範囲       |
| [orgExplorerCanvasLogic.test.js](../../../../force-app/main/default/lwc/orgExplorerCanvas/__tests__/orgExplorerCanvasLogic.test.js)               | 拡大表示時の移動範囲と端での停止                 |
| [orgExplorerCard.test.js](../../../../force-app/main/default/lwc/orgExplorerCard/__tests__/orgExplorerCard.test.js)                               | ポインター選択時のフォーカスとクリック通知       |
| [orgExplorerDetails.test.js](../../../../force-app/main/default/lwc/orgExplorerDetails/__tests__/orgExplorerDetails.test.js)                      | ロール未選択時の案内                             |
| [orgExplorerSearch.test.js](../../../../force-app/main/default/lwc/orgExplorerSearch/__tests__/orgExplorerSearch.test.js)                         | 検索候補の表示と選択                             |
| [orgExplorerDatatable.test.js](../../../../force-app/main/default/lwc/orgExplorerDatatable/__tests__/orgExplorerDatatable.test.js)                | 読み取り専用のチェックボックスとメールセル       |
| [orgExplorerHierarchyModal.test.js](../../../../force-app/main/default/lwc/orgExplorerHierarchyModal/__tests__/orgExplorerHierarchyModal.test.js) | 直下のロール表示と選択結果                       |
| [OrgExplorerControllerTest.cls](../../../../force-app/main/default/classes/OrgExplorerControllerTest.cls)                                         | ロール名の照合と候補の検索条件                   |
| [OrgExplorerServiceTest.cls](../../../../force-app/main/default/classes/OrgExplorerServiceTest.cls)                                               | 権限によるカード表示の制限と部下数・継続条件     |
| [OrgExplorerMemberServiceTest.cls](../../../../force-app/main/default/classes/OrgExplorerMemberServiceTest.cls)                                   | 未登録と参照不可の区別、所属一覧の列と値         |
| [OrgExplorerPageResponseTest.cls](../../../../force-app/main/default/classes/OrgExplorerPageResponseTest.cls)                                     | ページの人数、カーソル、継続状態の初期値         |
| [OrgExplorerCursorCodecTest.cls](../../../../force-app/main/default/classes/OrgExplorerCursorCodecTest.cls)                                       | カーソルの期限、用途、閲覧者、境界 ID の照合     |
| [OrgExplorerSelectorTest.cls](../../../../force-app/main/default/classes/OrgExplorerSelectorTest.cls)                                             | 上司の指定に応じた起点の取得と照会の省略         |
| [OrgExplorerAccessPolicyTest.cls](../../../../force-app/main/default/classes/OrgExplorerAccessPolicyTest.cls)                                     | 参照権限に応じた取得項目、表示列と順序           |
| [OrgExplorerCapabilitiesResponseTest.cls](../../../../force-app/main/default/classes/OrgExplorerCapabilitiesResponseTest.cls)                     | 機能の利用可否が未設定の場合の応答               |
| [OrgExplorerPageRequestTest.cls](../../../../force-app/main/default/classes/OrgExplorerPageRequestTest.cls)                                       | ページ要求の初期値                               |
| [OrgExplorerRequestServiceTest.cls](../../../../force-app/main/default/classes/OrgExplorerRequestServiceTest.cls)                                 | ロール検索語の正規化と要求 ID の長さ・文字種     |
| [OrgExplorerSearchRequestTest.cls](../../../../force-app/main/default/classes/OrgExplorerSearchRequestTest.cls)                                   | 検索要求の初期値                                 |
| [TestDataFactoryTest.cls](../../../../force-app/main/default/classes/TestDataFactoryTest.cls)                                                     | 共通のデータ準備：ユーザー取得と取引先の保存有無 |

---

## 主なテストケース

- 例外名と Salesforce 応答から種類を判定し、本文や URL を除外してスタック位置を最大8件に絞る。
- 同じ診断の更新を省略し、コンソールに出力しないことを確認する。
- ロール未選択では階層ボタンを無効にし、上司モードには表示しない。
- 再接続前のモーダル終了で新しいロール選択を解除しない。
- ロール階層の選択候補には選択起点の直下だけを名称順で含める。
- 構造の継続ページで重複を統合し、旧カード上限で上司を切り捨てない。
- 拡大と縮小の後も等倍操作で正確に100%へ戻す。
- 初期表示は100%で、全体表示は手動だけにしスクロールで切り替えない。
- 大きな図でも拡大縮小の注目点が移動制限でずれない。
- 不正な注目点では直前の有限な位置を維持する。
- カードのポインタ選択はスクロールせずフォーカスし、クリックを一度だけ通知する。
- 右クリックと副ポインタではフォーカスを移動しない。
- 未選択ではロール名と表を出さず案内する。
- 見出しにロール名を括弧付きで表示し、切り替えで更新する。
- 候補を標準ルックアップのドロップダウンに表示してクリックで選択する。
- 上下キーとEnterで候補を一度だけ確定する。

[orgExplorerDatatable.test.js](../../../../force-app/main/default/lwc/orgExplorerDatatable/__tests__/orgExplorerDatatable.test.js) では、操作不能なチェックボックスが有効状態の変更に追従することと、メールセルの値やキーボード操作を確認する。

[階層選択モーダルの Jest](../../../../force-app/main/default/lwc/orgExplorerHierarchyModal/__tests__/orgExplorerHierarchyModal.test.js) では、ロール名と直下の行、末端ロールの空表示、閉じた場合に選択結果を返さないことを確認する。

| 項目               | 内容                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| ------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 一覧要求           | 一覧要求の`pageSize`は1〜1,000件を指定でき、省略時は1,000件。<br>画面は50行ずつ追加表示し、同一ページ内では再照会しない。<br>Apexテストでは小さいページ件数と必要最小限のユーザーで、同名境界・最終ページ・重複と欠落・先頭復帰を確認する。                                                                                                                                                                                                                                                                     |
| 構造と候補         | 構造と候補の境界は、[OrgExplorerService](../../../../force-app/main/default/classes/OrgExplorerService.cls)のテスト用内部コンストラクタで小さい上限を指定し、先読み除外・継続・上限ちょうどでの終了を検証する。<br>通常の構造取得上限と候補上限は変更しない。                                                                                                                                                                                                                                                   |
| 構造と候補         | 変換は未保存レコードを優先し、DB照会・集計・標準ページングだけ必要最小限の保存データで確認する。                                                                                                                                                                                                                                                                                                                                                                                                                |
| 同名テスト         | 本体と同名の`<クラス名>Test`を1対1で配置する。<br>公開APIの結合テストは[OrgExplorerControllerTest](../../../../force-app/main/default/classes/OrgExplorerControllerTest.cls)、Service・Selector・権限判定・カーソル変換は対応クラスのテストから直接確認する。                                                                                                                                                                                                                                                   |
| 同名テスト         | DTOは初期状態と独自処理を確認し、標準JSON変換だけの重複テストは設けない。カバレッジは対応するテストクラスとの組み合わせで確認する。                                                                                                                                                                                                                                                                                                                                                                             |
| 入口と構造         | [入口テスト](../../../../force-app/main/default/classes/OrgExplorerControllerTest.cls)、[構造の整形テスト](../../../../force-app/main/default/classes/OrgExplorerServiceTest.cls)、[メンバーの整形テスト](../../../../force-app/main/default/classes/OrgExplorerMemberServiceTest.cls)で、構造の取得境界、標準カーソルのJSON往復・氏名順の全ページ取得・先頭への復帰、不正な取得位置、無効条件、検索制御文字、型違い、期限、不可視な親、人数集計、廃止scopeの拒否、応答生成前後の入力データの不変性を確認する。 |
| テスト専用処理     | テスト専用のSelector差し替えは設けず、公開APIの入出力とServiceの単体テストで確認する。旧経路取得・個別詳細APIと専用DTOは提供しない。                                                                                                                                                                                                                                                                                                                                                                            |
| 公開API            | 公開APIでは構造要求へのユーザー一覧取得位置の流用、可視な親に対する負の取得位置、長すぎるロール検索語、未発行の構造カーソルを拒否することも確認する。                                                                                                                                                                                                                                                                                                                                                           |
| Canvas             | CanvasのJestでは、2枚のカードを広い座標範囲に配置し、初期位置からの小さなドラッグ、25%表示での右下末端への到達、広い図でのズーム注目位置、不正座標での位置維持を検証する。                                                                                                                                                                                                                                                                                                                                      |
| Canvas             | スクロールでは、小さい表示枠で拡大した図の四辺に到達できること、枠に収まる軸の位置維持、行・ページ単位とShift付き入力を検証する。<br>カード上からの入力、表示枠の縮小後の下端、端でのページスクロール抑止はコンポーネントで確認する。                                                                                                                                                                                                                                                                           |
| Controller         | Controllerの想定外例外・標準カーソルの失効を捕捉する経路は、通常入力では発生せず、標準APIの障害や失効時刻を単体テストから確実に再現できないため未カバー。<br>上司構造では、通常のService生成時に取得上限を1,000件に固定する。                                                                                                                                                                                                                                                                                   |
| Controller         | テストでは`@TestVisible`の内部コンストラクタへ境界件数を渡し、新規User2件から得た実際の2上司の集計で、上限超過時の継続、上限ちょうどでの終了、可視な境界がない場合の参照拒否を検証する。<br>公開APIから取得上限を変更することはできない。                                                                                                                                                                                                                                                                       |
| Controller         | 大量のUser作成、`Test.isRunningTest()`による処理分岐、テスト専用のSelector差し替えは使用しない。                                                                                                                                                                                                                                                                                                                                                                                                                |
| ロール階層         | ロール階層のJestでは、最上位2件とその配下9件（最大5階層）を使い、最初の子と親が同じ高さにあること、次の兄弟が先の枝の最終行より下に来ること、親子の列間隔、接続線の両端と分岐位置、隣のツリーとの間隔、描画領域の寸法を確認する。                                                                                                                                                                                                                                                                               |
| ロール階層         | 最上位ロールの枠は、2本部を持つ会社と配下のない会社を使い、各社のカードと全配下を囲む上下左右24pxの余白、枠同士の32pxの間隔、表示起点の絞り込み、カード選択時の再利用、接続線の背面への描画を確認する。                                                                                                                                                                                                                                                                                                         |
| 上司階層           | 上司階層でも親子を横に並べ、兄弟を同じ列に配置することと、接続線がカードの左右の辺を結ぶことを確認する。<br>階層は明示的なスタックで走査する。<br>Jestでは3000段の連続階層の描画モデルを検証する。<br>これは10万ユーザー規模の実測保証を意味しない。                                                                                                                                                                                                                                                            |
| Jest               | LWCのJestで構造ページの統合・部分木・配置・選択・権限状態の変換と、テンプレート接続・アクセシビリティ・遅延応答・同時送信数・再接続後の再取得・ドラッグ途中の切断後に図が勝手に動かないことを確認する。                                                                                                                                                                                                                                                                                                         |
| Jest               | 組織上では、タブからの起動、初期起点と別枝の除外、ロール候補の選択、候補確定と解除による表示範囲の自動切り替え、カード選択と所属一覧の同期、無効ユーザーの切り替え、等倍への復帰、上司階層への切り替え、所属一覧のページ操作を確認する。                                                                                                                                                                                                                                                                        |
| 上司階層のテスト   | `OrgExplorerControllerTest.cls`、`OrgExplorerServiceTest.cls`、`OrgExplorerMemberServiceTest.cls`、`OrgExplorerSelectorTest.cls` と `orgExplorer.test.js`                                                                                                                                                                                                                                                                                                                                                       |
| 上司階層の確認内容 | 上司だけの構造、直属人数、カードの所属情報と参照不足時の非表示、最上位・氏名前方一致の候補、直属メンバーの標準ページ取得と条件変更時の拒否、構造カーソルの閲覧者・表示条件・期限・対象型の検証、構造の継続、未指定対象の照会短絡、モード切り替えを確認する。                                                                                                                                                                                                                                                    |
| 上司の取得         | 複数の上司と部下をまとめて作成し、構造・人数・親・所属ロールをユーザーごとの追加照会なしで取得できることも確認する。                                                                                                                                                                                                                                                                                                                                                                                            |
| 表示ノード         | 表示ノードは `OrgExplorerPageResponse.Node` の内部クラスにまとめ、応答の `nodes` プロパティで返す。<br>ノードの初期値テストも [OrgExplorerPageResponseTest](../../../../force-app/main/default/classes/OrgExplorerPageResponseTest.cls) で確認する。                                                                                                                                                                                                                                                            |
| 継続情報           | 構造の継続情報は `OrgExplorerCursorCodec.Cursor` の内部クラスに定義し、初期値・JSON変換・期限・閲覧者の検証を [OrgExplorerCursorCodecTest](../../../../force-app/main/default/classes/OrgExplorerCursorCodecTest.cls) でまとめて確認する。                                                                                                                                                                                                                                                                      |
| 継続情報           | 画面とは符号化した文字列で受け渡し、内部クラスを公開APIの引数や戻り値には使わない。                                                                                                                                                                                                                                                                                                                                                                                                                             |

### DTO自動setterの解析注釈

| 項目       | 内容                                                                                                                                                                                     |
| ---------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 公開DTO    | 公開DTOのBooleanプロパティはLWCとの入出力契約を保つため、自動getter・setterを維持している。                                                                                              |
| PMD        | PMDの`AvoidBooleanMethodParameters`が自動setterの引数も検出するため、現実装では下記のプロパティに限って理由付きの`@SuppressWarnings('PMD.AvoidBooleanMethodParameters')`を指定している。 |
| クラス全体 | クラス全体や解析設定での除外は行っていない。                                                                                                                                             |

| 対象ファイル                                                                                                          | 対象プロパティ                                                |
| --------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------- |
| [OrgExplorerPageRequest.cls](../../../../force-app/main/default/classes/OrgExplorerPageRequest.cls)                   | `includeInactive`                                             |
| [OrgExplorerPageResponse.cls](../../../../force-app/main/default/classes/OrgExplorerPageResponse.cls)                 | `hasMore`, 内部Nodeの`isActive`                               |
| [OrgExplorerCapabilitiesResponse.cls](../../../../force-app/main/default/classes/OrgExplorerCapabilitiesResponse.cls) | `managerModeEnabled`, `roleModeEnabled`, `roleMembersEnabled` |
