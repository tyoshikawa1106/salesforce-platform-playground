# ケースメールメッセージ一覧のテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

ケースを切り替えた後は、古い応答で現在のメール一覧や件数を上書きしない。

---

## テストコード一覧

| テストコード                                                                                                                                 | 確認内容                                     |
| -------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------- |
| [caseEmailMessageList.test.js](../../../../force-app/main/default/lwc/caseEmailMessageList/__tests__/caseEmailMessageList.test.js)           | 件数の再配信と一覧取得エラーの保持           |
| [caseEmailMessageListLogic.test.js](../../../../force-app/main/default/lwc/caseEmailMessageList/__tests__/caseEmailMessageListLogic.test.js) | 空のメールアドレスの代替表示                 |
| [caseEmailMessageList/localError.test.js](../../../../force-app/main/default/lwc/caseEmailMessageList/__tests__/localError.test.js)          | 処理位置と例外の分類                         |
| [lwcDiagnosticUtils.test.js](../../../../force-app/main/default/lwc/lwcDiagnosticUtils/__tests__/lwcDiagnosticUtils.test.js)                 | 共通：本文・URL の除外と同じ診断の再表示防止 |
| [salesforceApiUtils.test.js](../../../../force-app/main/default/lwc/salesforceApiUtils/__tests__/salesforceApiUtils.test.js)                 | 共通：Apex と UI API のエラー表示順          |
| [CaseEmailMessageControllerTest.cls](../../../../force-app/main/default/classes/CaseEmailMessageControllerTest.cls)                          | ケース ID に応じた件数と不正な ID の拒否     |
| [CaseEmailMessageServiceTest.cls](../../../../force-app/main/default/classes/CaseEmailMessageServiceTest.cls)                                | ケース ID の検証とページ取得条件の組み立て   |
| [CaseEmailMessageSelectorTest.cls](../../../../force-app/main/default/classes/CaseEmailMessageSelectorTest.cls)                              | ケース別の件数とメール取得のページ境界       |
| [CaseEmailMessageWrapperTest.cls](../../../../force-app/main/default/classes/CaseEmailMessageWrapperTest.cls)                                | 空ページの初期値とメール・継続情報の保持     |

---

## 主なテストケース

- 件数の再配信後も一覧の取得失敗を保持する。
- 件数の取得が回復しても、無効になった初回ページの応答を待ってから読み込む。
- メールを表示行へ変換して初期ページ状態を生成する。
- 追加ページを連結して取得範囲を先頭行へ付加する。
- 例外名と Salesforce 応答から種類を判定し、本文や URL を除外してスタック位置を最大8件に絞る。
- 同じ診断の更新を省略し、コンソールに出力しないことを確認する。
- ApexとUI APIの異なる応答形式を入力順で表示する。
- 応答がない場合の既存メッセージと代替文言の優先順位を維持する。

旧ケースの初期取得が成功または失敗した後、切り替え先の件数が届くまでローディングを維持する。0件の応答後に一覧を一度だけ取得し、旧件数や不一致の案内が残らないことを確認する。

追加取得中のケース切り替え、元のケースへの往復、古い追加取得の成功・失敗を確認し、新しい一覧とカーソル、操作中状態が維持されることを確認する。

メール248件のテストデータを5ページに分けて表示し、順序と件数、最終ページでの追加読み込みボタンの非表示、再読み込みで先頭50件に戻ること、0件のケースへの切り替えで表示が残らないことを確認する。

| 検証内容                                                                                                                                                                                                                                                                                                         |
| ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [CaseEmailMessageControllerTest](../../../../force-app/main/default/classes/CaseEmailMessageControllerTest.cls) で Case ID、null、Case 以外の ID、件数、Cursor直接取得、ページ応答を確認する。                                                                                                                   |
| [CaseEmailMessageServiceTest](../../../../force-app/main/default/classes/CaseEmailMessageServiceTest.cls) で入力検証、初回取得位置、不正な取得位置、空ページ、問い合わせ条件を変更しないことを確認する。                                                                                                         |
| [CaseEmailMessageSelectorTest](../../../../force-app/main/default/classes/CaseEmailMessageSelectorTest.cls) で件数、ページ境界の直前・一致・直後、複数ページの重複防止、送信日時がないメール、Cursor作成後の削除行を確認する。                                                                                   |
| [CaseEmailMessageWrapperTest](../../../../force-app/main/default/classes/CaseEmailMessageWrapperTest.cls) で空ページと次ページ情報を確認する。                                                                                                                                                                   |
| `caseEmailMessageList.test.js` でCOUNT後のCursor直接取得と命令的な初回ページ取得、活動タイムライン構造、曜日表示、送受信別のアイコンと補足文、本文の常時表示、空状態、エラー、ケース切り替え時の診断表示の解除、再読み込み時の新しいCursor取得、下部ボタンからの追加読み込み、追加ページ境界の区切りを確認する。 |
