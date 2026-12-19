# ケース取引先責任者プロフィールのテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

ケースに関連する人物と会社を表示し、関連レコードがない場合は Web-to-Case の項目を使う。

---

## テストコード一覧

| テストコード                                                                                                                           | 確認内容                                                                                                                                                   |
| -------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [caseContactProfile.test.js](../../../../force-app/main/default/lwc/caseContactProfile/__tests__/caseContactProfile.test.js)           | ケース切替直後は旧プロフィールとリンクを表示しない。新しい親レコードの URL を待つ間は古いリンクを消し、取得に失敗しても表示しない。                        |
| [caseContactProfileLogic.test.js](../../../../force-app/main/default/lwc/caseContactProfile/__tests__/caseContactProfileLogic.test.js) | ContactとCase Accountを優先してプロフィールを生成する。ContactとAccountがない場合はWeb入力と代替値を使用する。                                             |
| [localError.test.js](../../../../force-app/main/default/lwc/caseContactProfile/__tests__/localError.test.js)                           | 画面固有の処理位置と例外の分類を維持する。                                                                                                                 |
| [lwcDiagnosticUtils.test.js](../../../../force-app/main/default/lwc/lwcDiagnosticUtils/__tests__/lwcDiagnosticUtils.test.js)           | 例外名と Salesforce 応答から種類を判定し、本文や URL を除外してスタック位置を最大8件に絞る。同じ診断の更新を省略し、コンソールに出力しないことを確認する。 |

---

## 主なテストケース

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
