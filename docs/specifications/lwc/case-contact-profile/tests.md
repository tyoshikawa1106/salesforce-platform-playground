# ケース取引先責任者プロフィールのテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

ケースに関連する人物と会社を表示し、関連レコードがない場合は Web-to-Case の項目を使う。

---

## テストコード一覧

| テストコード                                                                                                                           | 確認内容                                                                               |
| -------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------- |
| [caseContactProfile.test.js](../../../../force-app/main/default/lwc/caseContactProfile/__tests__/caseContactProfile.test.js)           | ケース切り替え時の表示とリンクの更新                                                   |
| [caseContactProfileLogic.test.js](../../../../force-app/main/default/lwc/caseContactProfile/__tests__/caseContactProfileLogic.test.js) | 人物・会社情報の選択順                                                                 |
| [caseContactProfile/localError.test.js](../../../../force-app/main/default/lwc/caseContactProfile/__tests__/localError.test.js)        | 処理位置と例外の分類                                                                   |
| [lwcDiagnosticUtils.test.js](../../../../force-app/main/default/lwc/lwcDiagnosticUtils/__tests__/lwcDiagnosticUtils.test.js)           | [共通処理](../../screen-and-report-components.md#共通処理のテスト)の診断情報と重複判定 |

---

## 主なテストケース

- 同じケースで別の関連先を外しても診断が残り、取得に失敗した関連先を外すと消えることを確認する。
- ケースと関連件数の再配信で、復旧した取得処理の診断だけを解除する。
- ケース切替直後は旧プロフィールとリンクを表示しない。
- 新しい親レコードの URL を待つ間は古いリンクを消し、取得に失敗しても表示しない。
- 同じ親の再取得後も古い失敗を無視する。片方だけ失敗した場合はもう片方のリンクを残し、再取得成功時にリンク生成の診断を解除する。
- ContactとCase Accountを優先してプロフィールを生成する。
- ContactとAccountがない場合はWeb入力と代替値を使用する。

`caseContactProfile.test.js` で次の項目を確認する。

| 検証内容                                                                            |
| ----------------------------------------------------------------------------------- |
| ContactとCaseのAccountがある場合の全項目、別タブで開くリンク、人物アイコン          |
| 会社名の上に人物情報との区切り罫線があること                                        |
| CaseのAccountをContactのAccountより優先すること                                     |
| CaseにAccountがない場合にContactのAccountを使用すること                             |
| ContactとAccountのCase件数、0件、取得上限の超過表示、取得エラー                     |
| ContactとAccountがない場合にWeb-to-Case項目を使用し、レコードリンクを表示しないこと |
| 取得値がない項目の `-` 表示                                                         |
| 読み込み中と取得エラー                                                              |
| 各主要状態のアクセシビリティ                                                        |
