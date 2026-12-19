# Sandboxマスキング画面のテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

対象のオブジェクトと項目を選び、件数とプレビューを確認してからマスキングを開始する。

---

## テストコード一覧

| テストコード                                                                                                                    | 確認内容                                       |
| ------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------- |
| [lookupObjectIcon.test.js](../../../../force-app/main/default/lwc/lookupObjectIcon/__tests__/lookupObjectIcon.test.js)          | 共通：画像取得失敗時と選択切り替え時の代替表示 |
| [sandboxMasking.test.js](../../../../force-app/main/default/lwc/sandboxMasking/__tests__/sandboxMasking.test.js)                | 表ごとの列幅と折り返しの独立性                 |
| [SandboxMaskingControllerTest.cls](../../../../force-app/main/default/classes/SandboxMaskingControllerTest.cls)                 | プレビューと実行の許可条件、後続処理の更新結果 |
| [SandboxMaskingServiceTest.cls](../../../../force-app/main/default/classes/SandboxMaskingServiceTest.cls)                       | 対象外の組織とユーザーオブジェクトの拒否       |
| [SandboxMaskingManualFieldServiceTest.cls](../../../../force-app/main/default/classes/SandboxMaskingManualFieldServiceTest.cls) | 手動指定の正規化と重複・未定義項目の判定       |
| [SandboxMaskingObjectServiceTest.cls](../../../../force-app/main/default/classes/SandboxMaskingObjectServiceTest.cls)           | 追加候補の選別と定義取得のタイミング           |
| [SandboxMaskingStandardRulesTest.cls](../../../../force-app/main/default/classes/SandboxMaskingStandardRulesTest.cls)           | 個人取引先と法人取引先の置換規則の区別         |
| [SandboxMaskingPreviewWrapperTest.cls](../../../../force-app/main/default/classes/SandboxMaskingPreviewWrapperTest.cls)         | プレビューの対象件数・項目と未設定のラベル     |
| [SandboxMaskingSelectorTest.cls](../../../../force-app/main/default/classes/SandboxMaskingSelectorTest.cls)                     | 設定の取得と欠落した任意項目・管理項目の除外   |
| [SandboxMaskingWrapperTest.cls](../../../../force-app/main/default/classes/SandboxMaskingWrapperTest.cls)                       | 置換方法と対象項目の初期値                     |

---

## 主なテストケース

- 共通アイコンの [lookupObjectIcon.test.js](../../../../force-app/main/default/lwc/lookupObjectIcon/__tests__/lookupObjectIcon.test.js) では、組織の画像と色、選択変更後の古い定義、取得エラーや画像を読めない場合の代替表示を確認する。
- Apex応答を模擬して5対象と追加ボックスを描画。
- 6行目でのスクロール切替、手動入力の編集・削除、入力初期値、キャンセル・連打・確認中の再接続、送信後に復帰した場合の受付成功と拒否、エラーとアクセシビリティを検証する。
- 電話番号の範囲と受付後のChatter案内を確認する。
- 高さ監視は編集で再登録されず、離脱時に解除される。
- 件数と初期値を取得し、対象外の型を除外する。
- 商品と対象項目を利用できる環境で標準テキスト・説明とチェックボックスを混在させ、受付からバッチ終了後の再照会までを検証する。
- 未知の項目ではジョブ登録前に拒否する。
- 初回受付後に別の入口から再実行し、ジョブが1件のまま後続処理まで進むことを確認する。
- ユーザーなど対象外オブジェクトを拒否し、既定候補、取引先・取引先責任者の置換方法、手動指定した項目の受付条件を確認する。
- 長文項目の宣言長で処理単位を制限し、短い項目は通常の上限を維持する。
- 既定と追加の候補、ユーザーの拒否、更新可能な項目の選別を確認する。
- Describe で確定すれば照会は 0 回、複数対象で未確定なら 1 回であることと、照合が成功した候補だけを追加して他の対象の同名項目が混入しないことを検証する。
- 個人取引先の有無、顧客と活動の置換規則、更新不可項目の除外を確認する。
- 受付時の電話・メール項目の候補抽出だけでは照会しない。
- 取引先を1件作成し、システムモードで集計した件数が1であることと、存在しない項目・システム管理項目が除外されることを確認する。

| 項目           | 内容                                                                                                                                                                                                                                      |
| -------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 対象           | SandboxMaskingServiceTest では、追加対象の手動欄が空または日時項目だけの場合に自動項目の有無で受付を判定し、取引先責任者の姓を手動指定してもレコードIDで置換することを確認する。                                                          |
| 初期表示       | 初期取得中もヘッダーと無効な操作ボタンが表示されることを検証する。                                                                                                                                                                        |
| 初期表示       | ヘッダーから開くモーダルでのラベル・API 名検索、クリック・Enter での1件ずつの選択、カンマを含む入力も一つの検索語として扱うこと、ピル解除、OK での一括追加・解除、キャンセルと Esc での破棄、失敗時の選択保持と再試行を確認する。         |
| 初期表示       | モーダルを開き直したときのピルとフォームの並び順、再選択後の手動入力の保持、ピルの全解除、フォーム右上の × からの解除も検証する。<br>確定前の選択と追加済みのオブジェクトを重複して追加できず、ユーザーが候補に含まれないことを検証する。 |
| 初期表示       | 活動と追加オブジェクトの電話型・メール型を表示し、追加オブジェクトの手動欄が空でも実行要求にそのAPI名が残ることを検証する。                                                                                                               |
| Apex           | Apex テストでは組織区分を指定し、Dev でも Sandbox としての受付・プレビュー・後続バッチの更新と、対象外組織・実効権限の不足・権限取得不能時の拒否を検証する。<br>システムモードの参照・更新には実際の処理を使う。                          |
| Apex           | 画面の実際の行高と列幅はChromeで、6項目以上ある連絡先項目の表を開いて確認する。                                                                                                                                                           |
| データと自動化 | データと自動対象のメール型または電話型項目がある追加候補だけが初期選択され、複数ページの結果が同じフォームとピルへ反映されること、解除後に再選択されないことを確認する。                                                                  |
