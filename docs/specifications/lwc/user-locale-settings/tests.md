# ユーザーロケール更新のテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

本人の言語と地域を表示し、編集した設定だけを保存する。

---

## テストコード一覧

| テストコード                                                                                                                           | 確認内容                                         |
| -------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------ |
| [userLocaleSettings.test.js](../../../../force-app/main/default/lwc/userLocaleSettings/__tests__/userLocaleSettings.test.js)           | 参照モードの初期表示と言語変更に伴う地域の選択   |
| [userLocaleSettingsLogic.test.js](../../../../force-app/main/default/lwc/userLocaleSettings/__tests__/userLocaleSettingsLogic.test.js) | 言語の優先順と地域候補の曖昧さの判定             |
| [UserLocaleSettingsControllerTest.cls](../../../../force-app/main/default/classes/UserLocaleSettingsControllerTest.cls)                | 本人の設定・選択肢の取得と不正な保存要求の拒否   |
| [UserLocaleSettingsSelectorTest.cls](../../../../force-app/main/default/classes/UserLocaleSettingsSelectorTest.cls)                    | ログインユーザーに限定した取得                   |
| [UserLocaleSettingsServiceTest.cls](../../../../force-app/main/default/classes/UserLocaleSettingsServiceTest.cls)                      | 現在の設定の保持と更新するユーザー・項目の限定   |
| [UserLocaleSettingsWrapperTest.cls](../../../../force-app/main/default/classes/UserLocaleSettingsWrapperTest.cls)                      | 初期状態の編集可否、空の選択肢、未確定の更新対象 |

---

## 主なテストケース

| 確認項目   | 条件                                                   | 期待結果                                                                 |
| ---------- | ------------------------------------------------------ | ------------------------------------------------------------------------ |
| 初期状態   | 応答データを生成する                                   | 編集不可で、言語・地域・エラー・候補は空、更新対象の ID は未設定になる。 |
| 取得       | 本人の設定を取得する                                   | 本人だけを参照し、現在の言語と地域の組み合わせを維持する。               |
| 候補の表示 | 言語の候補を並べ替える                                 | 元の配列を変更せず、日本語と英語を優先する。                             |
| 地域の補完 | 地域付きの言語コードや対応表から地域を求める           | 候補が一つに決まる場合だけ補完し、手動で変更できる。                     |
| 編集       | 参照画面から編集し、キャンセルする                     | 変更を破棄して参照画面に戻る。                                           |
| 入力検証   | 対象がない、編集権限がない、または候補外の値を指定する | 更新処理を実行しない。                                                   |
| 保存       | 保存ボタンを続けて押す                                 | 本人の対象項目だけを一度更新し、他の項目は保持する。                     |
| 再接続     | 再接続前の取得結果が遅れて届く                         | 古い応答を破棄し、最新の接続で取得した設定を維持する。                   |
| 保存失敗   | 項目エラーが重複する、または DML 例外が発生する        | 項目ラベルを使って重複を除いたエラーや例外の内容を表示し、再試行できる。 |

手動確認では、Chrome で言語・地域の参照、キーボードでの選択、キャンセル、保存後の標準画面の言語切り替えと地域の保持を確認する。
