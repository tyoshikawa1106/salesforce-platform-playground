# ユーザー作成アシスタントのテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

ユーザー作成時の入力と編集可否を制御し、保存に失敗した場合は再試行できる。

---

## テストコード一覧

| テストコード                                                                                                                              | 確認内容                                           |
| ----------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------- |
| [userCreateAssistant.test.js](../../../../force-app/main/default/lwc/userCreateAssistant/__tests__/userCreateAssistant.test.js)           | コピー元と編集側の値の一致表示                     |
| [userCreateAssistantLogic.test.js](../../../../force-app/main/default/lwc/userCreateAssistant/__tests__/userCreateAssistantLogic.test.js) | カスタム項目の表示順と初期値                       |
| [UserCreateAssistantWrapperTest.cls](../../../../force-app/main/default/classes/UserCreateAssistantWrapperTest.cls)                       | ユーザー未取得時の表示と登録エラー別の再確認条件   |
| [UserCreateAssistantControllerTest.cls](../../../../force-app/main/default/classes/UserCreateAssistantControllerTest.cls)                 | コピー元の項目取得と対象未指定時の拒否             |
| [UserCreateAssistantFieldCatalogTest.cls](../../../../force-app/main/default/classes/UserCreateAssistantFieldCatalogTest.cls)             | 入力項目の区分、表示順、参照項目の形式             |
| [UserCreateAssistantFieldInputTest.cls](../../../../force-app/main/default/classes/UserCreateAssistantFieldInputTest.cls)                 | 必須項目と編集可能な値の検証、参照中の変更拒否     |
| [UserCreateAssistantSelectorTest.cls](../../../../force-app/main/default/classes/UserCreateAssistantSelectorTest.cls)                     | 管理権限の照会と社外ライセンスの扱い               |
| [UserCreateAssistantServiceTest.cls](../../../../force-app/main/default/classes/UserCreateAssistantServiceTest.cls)                       | 権限不足時の拒否、フォームの項目順とコピー元の制限 |

---

## 主なテストケース

- 選択後にロールが変更された場合はコピー元を無効化せずに保存を拒否する。
- コピー元の未変更項目は更新に含めず、変更した項目と新規側は検証する。
- 確認で対象と各設定を示し、キャンセルとユーザー名の重複では保存しない。
- カスタム項目は日本語順で両側に揃え、編集項目は元の値、固定値は元側と同じ表示にする。
- 無効化中は元側の編集可能項目だけを開き、編集中の多値選択を復元する。

| 検証内容                                                                                                                                                                                                                                                                     |
| ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Jest は初期値、項目順、左右の編集可否、無効化解除、取得の競合、保存失敗時の再試行、送信中の再接続を確認する。                                                                                                                                                                |
| Apex テストは作成、元ユーザーの保持・無効化、固定項目、割り当ての種類・期限、失敗時の取り消しを確認する。                                                                                                                                                                    |
| ユーザー登録の応答では、応答の初期値、ユーザー名の再確認要否、ユーザー登録・権限割り当てのエラー内容を確認する。                                                                                                                                                             |
| 一意項目の強調は、コピー直後、無効化を選択したときの両側の強調、左右の編集、空欄への変更、コピー元の無効化の取り消しで確認する。<br>大文字・小文字の区別は項目定義に従う。<br>必須欄が空の場合と一意項目が一致する場合に保存要求を止め、修正すると送信できることを検証する。 |
| Jest は保存エラー本文中の改行タグを単一・複数理由の両方で再現し、理由の件数、表示上限、改行以外の本文が保たれることを確認する。                                                                                                                                              |
| 保存拒否は、Salesforce が返した行別の本文と画面向けの本文を照合する。<br>同じ `DUPLICATE_VALUE` でも原文に異なる項目名がある場合は両方を保持し、想定外の内部例外は操作別の案内で表示することを確認する。                                                                     |
| Scratch Org の実画面では、別のユーザーをコピー元にして4つの作成オプションを切り替え、確認画面の選択値が Apex の保存要求に届くことを確認する。<br>本人に切り替えたときは、無効化がオフに戻り、コピー元の項目が参照専用になることを確認する。                                  |
