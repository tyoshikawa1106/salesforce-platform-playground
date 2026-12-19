# 取引先一括更新のテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

取引先の検索、ページ移動、一括更新で、取得結果と未保存の変更を区別する。

---

## テストコード一覧

| テストコード                                                                                                                        | 確認内容                                                                                                                                                   |
| ----------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [accountMassUpdate.test.js](../../../../force-app/main/default/lwc/accountMassUpdate/__tests__/accountMassUpdate.test.js)           | 検索が失敗したときは前の検索の0件案内を表示しない。初期表示では検索せず、検索後に編集行をハイライトして取消できる。                                        |
| [accountMassUpdateLogic.test.js](../../../../force-app/main/default/lwc/accountMassUpdate/__tests__/accountMassUpdateLogic.test.js) | 元の値へ戻すと変更行を解除し、クリア要求はnullで保持する。変更項目と元の日時だけを送信する。                                                               |
| [localError.test.js](../../../../force-app/main/default/lwc/accountMassUpdate/__tests__/localError.test.js)                         | 画面固有の処理位置と例外の分類を維持する。                                                                                                                 |
| [lwcDiagnosticUtils.test.js](../../../../force-app/main/default/lwc/lwcDiagnosticUtils/__tests__/lwcDiagnosticUtils.test.js)        | 例外名と Salesforce 応答から種類を判定し、本文や URL を除外してスタック位置を最大8件に絞る。同じ診断の更新を省略し、コンソールに出力しないことを確認する。 |
| [AccountMassUpdateControllerTest.cls](../../../../force-app/main/default/classes/AccountMassUpdateControllerTest.cls)               | 公開メソッドの入力と応答                                                                                                                                   |
| [AccountMassUpdateServiceTest.cls](../../../../force-app/main/default/classes/AccountMassUpdateServiceTest.cls)                     | 業務処理の判定と実行結果                                                                                                                                   |
| [AccountMassUpdateSelectorTest.cls](../../../../force-app/main/default/classes/AccountMassUpdateSelectorTest.cls)                   | 対象レコードの取得条件                                                                                                                                     |
| [AccountMassUpdateWrapperTest.cls](../../../../force-app/main/default/classes/AccountMassUpdateWrapperTest.cls)                     | 応答データの初期値と変換                                                                                                                                   |

---

## 主なテストケース

ページの再取得をキャンセルしたときはエラーを維持し、取得開始時にエラーと診断を解除する。未保存の変更は取得成功まで残ることを確認する。

| 検証内容                                                                                                                           |
| ---------------------------------------------------------------------------------------------------------------------------------- |
| `AccountMassUpdateServiceTest`では内部コンストラクタに件数上限2件を渡し、未保存レコード3件で保存要求とページ表示の境界を確認する。 |
| 通常実行の上限は200件。                                                                                                            |
| 実行者は標準システム管理者とし、プロファイル・権限セット名に依存する権限差異のテストは行わない。                                   |

| 項目                                                                                                              | 内容                                                                                      |
| ----------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------- |
| `accountMassUpdate.test.js`                                                                                       | 画面操作、ハイライト、保存・再取得、移動の取消、アクセシビリティ。                        |
| `accountMassUpdateLogic.test.js`                                                                                  | 差分、クリア、保存件数、表示モデル。                                                      |
| [AccountMassUpdateControllerTest](../../../../force-app/main/default/classes/AccountMassUpdateControllerTest.cls) | 更新上限、行別の値、部分成功、改ざん・競合拒否。                                          |
| [AccountMassUpdateServiceTest](../../../../force-app/main/default/classes/AccountMassUpdateServiceTest.cls)       | 条件と要求の検証、差分生成。                                                              |
| [AccountMassUpdateSelectorTest](../../../../force-app/main/default/classes/AccountMassUpdateSelectorTest.cls)     | ページ境界、個人取引先除外、検索条件。                                                    |
| [AccountMassUpdateWrapperTest](../../../../force-app/main/default/classes/AccountMassUpdateWrapperTest.cls)       | 応答の初期状態と、保存時のエラー理由の重複排除・項目ラベル・DML例外の表示内容を確認する。 |

### 法人取引先の一括更新

| 項目       | 内容                                                                                                                                                                                                  |
| ---------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Apex       | `AccountMassUpdateControllerTest` で上限件数の異なる値の保存、空欄へのクリア、部分成功、競合・不許可項目の拒否を確認する。                                                                            |
| LWC        | LWCのテストでは成功行の解除、失敗行の保持、再取得失敗と保存失敗の区別を確認する。                                                                                                                     |
| 画面テスト | `accountMassUpdate.test.js`と`accountMassUpdateLogic.test.js`で、Masterと独自レコードタイプが混在する一覧の候補分離、レコードタイプが空または未返却の行、Master固有の候補を選んだ保存要求を確認する。 |

### 法人取引先の検索・ページ移動

| 項目       | 内容                                                                                                                                                                                                                |
| ---------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Apex       | `AccountMassUpdateSelectorTest` で同一作成日時のページ分割、保存前のIDを指定した末尾行の再取得、名前のワイルドカード文字、個人取引先除外を確認する。                                                                |
| 対象クラス | `AccountMassUpdateServiceTest` で日付境界と表示上限を確認する。                                                                                                                                                     |
| LWC        | LWCテストでページ移動の取消・失敗、選択肢取得失敗後の再検索による復旧、成功済み選択肢の再利用と再失敗時の停止を確認する。                                                                                           |
| 実画面     | 実画面では、検索結果が1件の場合と複数件の場合の末尾行で、業種・種別・評価の候補が表示され、マウスとキーボードで選択できることを確認する。<br>候補が多い場合のスクロールと、変更取消後に元の値へ戻ることも確認する。 |
