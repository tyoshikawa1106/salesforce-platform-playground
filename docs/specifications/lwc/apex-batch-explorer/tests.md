# Apexバッチエクスプローラーのテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

タブごとの検索結果を表示し、画面で省略する予約情報も CSV に残す。

---

## テストコード一覧

| テストコード                                                                                                                        | 確認内容                                                                                                 |
| ----------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------- |
| [ApexBatchExplorerControllerTest.cls](../../../../force-app/main/default/classes/ApexBatchExplorerControllerTest.cls)               | タブ別の列・予約情報と未対応タブの拒否                                                                   |
| [ApexBatchExplorerSelectorTest.cls](../../../../force-app/main/default/classes/ApexBatchExplorerSelectorTest.cls)                   | 空の検索条件での照会抑止、クラス一覧のページ境界、英字の大小を区別しない完全一致とワイルドカードの無効化 |
| [ApexBatchExplorerServiceTest.cls](../../../../force-app/main/default/classes/ApexBatchExplorerServiceTest.cls)                     | ジョブ履歴の種別、継続位置、閲覧権限                                                                     |
| [ApexBatchExplorerWrapperTest.cls](../../../../force-app/main/default/classes/ApexBatchExplorerWrapperTest.cls)                     | 一覧、カーソル、基準日時の初期値                                                                         |
| [apexBatchExplorer.test.js](../../../../force-app/main/default/lwc/apexBatchExplorer/__tests__/apexBatchExplorer.test.js)           | タブの切り替え、一覧の表示、CSV 出力                                                                     |
| [apexBatchExplorerLogic.test.js](../../../../force-app/main/default/lwc/apexBatchExplorer/__tests__/apexBatchExplorerLogic.test.js) | 単発予約と定期実行の区別、予約日時の変換                                                                 |

---

## 主なテストケース

- 4 つのタブを指定して検索し、対象外のタブは拒否する。履歴には BatchApex だけを含める。
- ID 未指定時は照会しない。クラス一覧の項目とページ境界、履歴の複合境界、空ページの初期値を確認する。
- タブ切り替え後に古い応答が届いても、選択中のタブを維持する。再試行、全4タブの前後移動と表示範囲、条件変更後の先頭復帰、未表示ページを含む CSV 保存とアクセシビリティも確認する。
- 予約の起動先が不明な場合の表示と、実行タイミングの表記を確認する。複雑な Cron 式も原文を保ち、単発予約では空欄にする。
- CSV の Cron 式と予約タイムゾーンの列位置・見出しを確認する。現地時刻が同じ予約もタイムゾーンで区別できる。
- CSV では引用符と改行をエスケープし、空白に続く半角・全角の数式開始文字を保護する。数値型の負数は維持する。

組織上では、初期表示・更新・タブ切り替え時に「検索」の仮表示がないこと、ジョブ予定の一覧に予約タイムゾーンと種別がなくCSVには両列が残ることを確認する。登録名・CSVのタイムゾーン・次回実行予定を設定画面と突き合わせる。すべてのタブで表示件数とダウンロードしたCSVの明細数を照合する。
