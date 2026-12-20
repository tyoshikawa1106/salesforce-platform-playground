# 取引先一括削除画面のテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

権限を確認できない場合や削除ジョブが実行中の場合は、新たな削除を受け付けない。

---

## テストコード一覧

| テストコード                                                                                                                        | 確認内容                                                                               |
| ----------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------- |
| [accountDelete.test.js](../../../../force-app/main/default/lwc/accountDelete/__tests__/accountDelete.test.js)                       | 再接続時の確認状態と削除要求の二重送信防止                                             |
| [accountDeleteLogic.test.js](../../../../force-app/main/default/lwc/accountDelete/__tests__/accountDeleteLogic.test.js)             | ジョブの状態に応じた再実行の可否                                                       |
| [accountDelete/localError.test.js](../../../../force-app/main/default/lwc/accountDelete/__tests__/localError.test.js)               | 処理位置と例外の分類                                                                   |
| [accountDeleteConfirm.test.js](../../../../force-app/main/default/lwc/accountDeleteConfirm/__tests__/accountDeleteConfirm.test.js)  | 確認画面を閉じられない場合のエラー表示                                                 |
| [accountDeleteConfirm/localError.test.js](../../../../force-app/main/default/lwc/accountDeleteConfirm/__tests__/localError.test.js) | 処理位置と例外の分類                                                                   |
| [lwcDiagnosticUtils.test.js](../../../../force-app/main/default/lwc/lwcDiagnosticUtils/__tests__/lwcDiagnosticUtils.test.js)        | [共通処理](../../screen-and-report-components.md#共通処理のテスト)の診断情報と重複判定 |
| [AccountDeleteBatchTest.cls](../../../../force-app/main/default/classes/AccountDeleteBatchTest.cls)                                 | 起動制限と処理単位をまたぐ削除件数の保持                                               |
| [AccountDeleteBatchSelectorTest.cls](../../../../force-app/main/default/classes/AccountDeleteBatchSelectorTest.cls)                 | 削除候補の抽出と受付拒否時の空カーソル                                                 |
| [AccountDeleteBatchServiceTest.cls](../../../../force-app/main/default/classes/AccountDeleteBatchServiceTest.cls)                   | 環境・権限による開始判定と失敗理由の集計                                               |
| [AccountDeleteBatchWrapperTest.cls](../../../../force-app/main/default/classes/AccountDeleteBatchWrapperTest.cls)                   | 件数・エラーの初期値とコピー後の独立性                                                 |
| [AccountDeleteControllerTest.cls](../../../../force-app/main/default/classes/AccountDeleteControllerTest.cls)                       | 環境ごとの受付結果とジョブ ID の返却条件                                               |
| [AccountDeleteSelectorTest.cls](../../../../force-app/main/default/classes/AccountDeleteSelectorTest.cls)                           | 実行者の最新ジョブと指定したジョブの取得                                               |
| [AccountDeleteServiceTest.cls](../../../../force-app/main/default/classes/AccountDeleteServiceTest.cls)                             | 権限情報の欠落と実行中ジョブによる開始拒否                                             |
| [AccountDeleteWrapperTest.cls](../../../../force-app/main/default/classes/AccountDeleteWrapperTest.cls)                             | 未受付時のジョブ情報の初期値                                                           |
| [OrgEnvironmentTest.cls](../../../../force-app/main/default/classes/OrgEnvironmentTest.cls)                                         | 共通：同一トランザクションでの Sandbox 判定の再利用                                    |

---

## 主なテストケース

- 標準の完了・失敗・中断だけを終端状態とし、未知の状態では再実行を許可しない。
- 再接続前の確認が成立しても送信せず、新しい確認のロックを維持する。
- 送信後の再接続では受付結果を待ち、削除を二重に開始しない。
- 保留中・待機中・準備中・進行中・不明の各状態で再実行を禁止する。
- 別ジョブの完了応答では受付済み状態を維持し、受付したジョブの完了後は再実行を許可する。

権限照会の結果が空または未取得なら開始を拒否する。ロック前後の確認を残し、実行中ジョブの二重受付を防ぐ。

| 項目                 | 内容                                                                                                                                                                                                                                                |
| -------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 結果メール           | 削除結果のメールについて、コード別の件数を集計し取引先の情報やエラー本文を含めないことを確認する。<br>実行者は標準システム管理者とし、プロファイル差異による権限拒否はテスト対象に含めない。                                                        |
| 対象データと実行権限 | 管理者の実効権限、取引先の有無によるロック取得、取引先がない場合の受付と、取引先がある場合の重複拒否を確認する。<br>環境・すべてのデータの編集・取引先の参照と削除の両方の権限による許可・拒否は、内部メソッドに3つの判定値を引数で渡して確認する。 |
| 対象データと実行権限 | 環境、すべてのデータの編集、CRUDの順で拒否理由を決定することも検証し、権限差異のあるユーザーは準備しない。<br>拒否側は未保存の取引先3件を使い、開始拒否、削除直前の拒否、全件の失敗集計、拒否コード別の件数を検証する。                             |
| 対象データと実行権限 | 画面から呼び出すApexメソッドは呼び出し時の実際の組織環境・権限で判定し、実際の判定結果と照合する。組織区分を切り替えたテストでも拒否時のジョブ未登録と許可時の受付を確認する。                                                                      |
| 対象データと実行権限 | Batchの対象取得は拒否理由を引数で渡し、取引先1件が存在しても拒否時は空のQueryLocatorを返し、許可時はその1件を取得することを対応するテストクラスで検証する。                                                                                         |
| 画面操作             | `accountDelete.test.js`で確認・キャンセル・連打・権限拒否・通信失敗・前回の完了履歴による再実行の防止・再取得、`accountDeleteLogic.test.js`で状態判定、`accountDeleteConfirm.test.js`で親への確認結果を検証する。                                   |
| 画面操作             | DOMのアクセシビリティを明示チェックする。標準モーダルの実ブラウザ挙動はChromeで別途確認する。                                                                                                                                                       |
