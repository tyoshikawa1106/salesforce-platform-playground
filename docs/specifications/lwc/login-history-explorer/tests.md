# ログイン履歴エクスプローラーのテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

履歴と集計を同じ基準時刻で取得し、検索条件と表示結果を一致させる。

---

## テストコード一覧

| テストコード                                                                                                                                 | 確認内容                                                                                       |
| -------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------- |
| [LoginHistoryExplorerControllerTest](../../../../force-app/main/default/classes/LoginHistoryExplorerControllerTest.cls)                      | 実効権限の確認、件数と明細の基準時刻、破損した検索条件の拒否                                   |
| [LoginHistoryExplorerSelectorTest](../../../../force-app/main/default/classes/LoginHistoryExplorerSelectorTest.cls)                          | 月・ユーザー・種別を指定した明細と件数の照会                                                   |
| [LoginHistoryExplorerServiceTest](../../../../force-app/main/default/classes/LoginHistoryExplorerServiceTest.cls)                            | 月外の日付と不完全なページ境界の拒否、うるう日、状況不一致ページの境界、権限を確認できない場合 |
| [LoginHistoryExplorerWrapperTest](../../../../force-app/main/default/classes/LoginHistoryExplorerWrapperTest.cls)                            | 空ページの初期値                                                                               |
| [loginHistoryExplorer.test.js](../../../../force-app/main/default/lwc/loginHistoryExplorer/__tests__/loginHistoryExplorer.test.js)           | 履歴の検索と画面操作                                                                           |
| [loginHistoryExplorerLogic.test.js](../../../../force-app/main/default/lwc/loginHistoryExplorer/__tests__/loginHistoryExplorerLogic.test.js) | 履歴表示と集計のロジック                                                                       |
| [loginHistoryChart.test.js](../../../../force-app/main/default/lwc/loginHistoryChart/__tests__/loginHistoryChart.test.js)                    | 履歴の仮想スクロールと棒の選択                                                                 |

---

## 主なテストケース

| 項目       | 内容                                                                                                                                                                                                                                                                                                             |
| ---------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| LWC Jest   | 月切替時の応答逆転、日付指定で再検索したときの月間総件数、権限エラー、ヘッダー直下の単一通知と5件上限、同一ページの再試行、続きが消えた場合の先頭ページ再取得、分析からの検索、CSV の件数とデータ変換                                                                                                            |
| 画面操作   | 画面操作は [コンポーネントのテスト](../../../../force-app/main/default/lwc/loginHistoryExplorer/__tests__/loginHistoryExplorer.test.js)、日付境界・集計・CSV 形式は [表示ロジックのテスト](../../../../force-app/main/default/lwc/loginHistoryExplorer/__tests__/loginHistoryExplorerLogic.test.js) で検証する。 |
| 全期間CSV  | 全期間CSVはヘッダーのメニューから選択する。                                                                                                                                                                                                                                                                      |
| 対象月     | 履歴は対象月の日付と残りの参照可能な全項目の月内候補を使用し、指定日での絞り込みと複数列の同時指定を確認する。<br>候補選択は後続ページだけにある値、候補にない入力、月切替時の更新を検証する。                                                                                                                   |
| 対象月     | 表示は 50 行単位とし、件数照会の失敗後も明細を保持すること、検索結果が0件でも案内を残して月間件数だけ再取得できること、月別 CSV の再試行で基準時刻が変わらないことを確認する。                                                                                                                                   |
| 一覧と分析 | 履歴の一覧と CSV で列順が一致することを確認する。<br>一覧のユーザー列には氏名（取得できない場合は ID）、CSV には元の UserId が入ることを確認する。<br>CSV では空欄、偽値、改行、引用符も検証する。                                                                                                               |
| LWC        | `loginHistoryChart.test.js` では多数の行を仮想スクロールし、末尾の棒から正しい条件を選択できることを検証する。<br>CSVでは数式開始文字と負の数値を区別する。                                                                                                                                                      |
| 分析の確認 | 追加した分析項目は棒の選択から対応条件・基準時刻が履歴に渡ることを確認する。<br>ユーザー候補の氏名とログイン名、確定後のアイコンと読み取り専用表示、キーボードと解除ボタンによる選択解除を検証する。                                                                                                             |
