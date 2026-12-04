# Sandboxマスキングバッチのテストコード

[機能仕様に戻る](index.md)

## テストコードと確認内容

| テスト                                                                                                               | 再現条件と確認内容                                                                                                                                                                                                                                 |
| -------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [SandboxMaskingBatchTest](../../../../../force-app/main/default/classes/SandboxMaskingBatchTest.cls)                 | 連絡先・リードを更新後に再照会し、氏名・会社名・電話・住所を照合する。個人取引先を利用できる組織では法人・個人の住所を分け、地域情報の保持と対応するContactの除外を確認する。対象外環境からの直接実行は拒否する。                                  |
| [SandboxMaskingBatchServiceTest](../../../../../force-app/main/default/classes/SandboxMaskingBatchServiceTest.cls)   | 空欄・置換済み・入力済みを同じスコープに渡し、差分だけを更新対象にする。項目の文字数上限による置換値の切り詰めと、取引先の説明を保存・再取得した後の再実行を確認する。電話は都道府県別の局番、空欄・未対応地域、採番上限と枯渇時の例外を検証する。 |
| [SandboxMaskingBatchSelectorTest](../../../../../force-app/main/default/classes/SandboxMaskingBatchSelectorTest.cls) | 作成した取引先のIDをユーザーモードのQueryLocatorで取得する。                                                                                                                                                                                       |
| [SandboxMaskingBatchWrapperTest](../../../../../force-app/main/default/classes/SandboxMaskingBatchWrapperTest.cls)   | 同じエラーコードを2件加算し、集計値が2になることを確認する。                                                                                                                                                                                       |
| [SandboxMaskingControllerTest](../../../../../force-app/main/default/classes/SandboxMaskingControllerTest.cls)       | 取引先から行動までのチェーンと追加対象の更新をテストレコードで確認し、レコードを再照会して指定項目の値を検証する。                                                                                                                                 |

Apexテストで作成したレコードはテスト終了時にロールバックされます。通常運用ではユーザーモードで更新し、結果メールの成功・失敗件数をオブジェクト別に確認します。
