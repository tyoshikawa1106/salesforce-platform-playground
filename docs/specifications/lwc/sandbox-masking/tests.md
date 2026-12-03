# Sandboxマスキング画面のテストコード

[機能仕様に戻る](index.md)

## テストコードと確認内容

| テスト                                                                                                           | 再現条件と確認内容                                                                                                                                                                                                       |
| ---------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| [sandboxMasking.test.js](../../../../force-app/main/default/lwc/sandboxMasking/__tests__/sandboxMasking.test.js) | Apex応答を模擬して5対象と追加ボックスを描画。6行目でのスクロール切替、手動入力の編集・削除、入力初期値、キャンセル・連打・再接続、エラーとアクセシビリティを検証する。高さ監視は編集で再登録されず、離脱時に解除される。 |
| [SandboxMaskingControllerTest](../../../../force-app/main/default/classes/SandboxMaskingControllerTest.cls)      | 件数と初期値を取得し、対象外の型を除外する。商品に標準テキスト・説明とチェックボックスを混在させ、受付からバッチ終了後の再照会までを検証する。未知の項目ではジョブ登録前に拒否する。                                     |
| [SandboxMaskingServiceTest](../../../../force-app/main/default/classes/SandboxMaskingServiceTest.cls)            | ユーザーなど対象外オブジェクトを拒否し、既定5件の名称・住所・メール・電話の置換方法を定義と照合する。                                                                                                                    |
| [SandboxMaskingSelectorTest](../../../../force-app/main/default/classes/SandboxMaskingSelectorTest.cls)          | 取引先を1件作成し、ユーザー権限で集計した件数が1であることを確認する。                                                                                                                                                   |
| [SandboxMaskingWrapperTest](../../../../force-app/main/default/classes/SandboxMaskingWrapperTest.cls)            | 入力した項目API名と置換方法が画面用のデータに保持される。                                                                                                                                                                |

マスキングの実行を許可するケースはスクラッチ組織またはSandboxで確認します。Dev環境では環境判定による拒否を確認します。画面の実際の行高と列幅はChromeで、6項目以上ある連絡先項目の表を開いて確認します。
