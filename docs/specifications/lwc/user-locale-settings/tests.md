# ユーザーロケール更新のテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

本人の言語と地域を表示し、編集した設定だけを保存する。

---

## テストコード一覧

| テストコード                                                                                                                           | 確認内容                                                                                                   |
| -------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------- |
| [userLocaleSettings.test.js](../../../../force-app/main/default/lwc/userLocaleSettings/__tests__/userLocaleSettings.test.js)           | 現在の組み合わせを保ち、アクセシビリティに配慮した参照モードで開く。言語に連動した地域を手動で変更できる。 |
| [userLocaleSettingsLogic.test.js](../../../../force-app/main/default/lwc/userLocaleSettings/__tests__/userLocaleSettingsLogic.test.js) | 元データを変えずに日本語と英語を優先する。候補がない場合や一意に決まらない場合は地域を補わない。           |
| [UserLocaleSettingsControllerTest.cls](../../../../force-app/main/default/classes/UserLocaleSettingsControllerTest.cls)                | 公開メソッドの入力と応答                                                                                   |
| [UserLocaleSettingsSelectorTest.cls](../../../../force-app/main/default/classes/UserLocaleSettingsSelectorTest.cls)                    | 対象レコードの取得条件                                                                                     |
| [UserLocaleSettingsServiceTest.cls](../../../../force-app/main/default/classes/UserLocaleSettingsServiceTest.cls)                      | 業務処理の判定と実行結果                                                                                   |
| [UserLocaleSettingsWrapperTest.cls](../../../../force-app/main/default/classes/UserLocaleSettingsWrapperTest.cls)                      | 応答データの初期値と変換                                                                                   |

---

## 主なテストケース

| テストコード                       | 確認内容                                                                                                        |
| ---------------------------------- | --------------------------------------------------------------------------------------------------------------- |
| `UserLocaleSettingsControllerTest` | 本人設定の取得・保存、対象外項目の保持、不正入力時のDML抑止                                                     |
| `UserLocaleSettingsServiceTest`    | 現在値維持、対象なし、候補・権限検証、更新項目とユーザーの限定、保存失敗時の項目ラベル・重複排除・DML例外の表示 |
| `UserLocaleSettingsSelectorTest`   | ログインユーザーだけの取得                                                                                      |
| `UserLocaleSettingsWrapperTest`    | 初期値と未確定の更新対象                                                                                        |
| `userLocaleSettings.test.js`       | 参照・編集、キャンセル、自動連動と手動変更、二重保存防止、失敗時の再試行、再接続、アクセシビリティ              |
| `userLocaleSettingsLogic.test.js`  | 優先順、対応表、地域付き言語コード、一意な候補と曖昧な候補、保存入力の検証                                      |

Chromeでは言語・地域の参照、キーボードでの選択、キャンセル、保存後の標準画面の言語切り替えと地域の保持を確認する。
