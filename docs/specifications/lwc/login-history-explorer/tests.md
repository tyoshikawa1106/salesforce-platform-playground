# ログイン履歴エクスプローラーのテスト

[機能仕様](index.md)

| 対象                                                                                                                    | 主な確認内容                                                                                                                |
| ----------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------- |
| [LoginHistoryExplorerControllerTest](../../../../force-app/main/default/classes/LoginHistoryExplorerControllerTest.cls) | 実効権限の確認、件数と明細の基準時刻、破損した検索条件の拒否                                                                |
| [LoginHistoryExplorerSelectorTest](../../../../force-app/main/default/classes/LoginHistoryExplorerSelectorTest.cls)     | 月・ユーザー・種別を指定した明細と件数の照会                                                                                |
| [LoginHistoryExplorerServiceTest](../../../../force-app/main/default/classes/LoginHistoryExplorerServiceTest.cls)       | 月外の日付と不完全なページ境界の拒否、うるう日、状況不一致ページの境界、権限を確認できない場合                              |
| [LoginHistoryExplorerWrapperTest](../../../../force-app/main/default/classes/LoginHistoryExplorerWrapperTest.cls)       | 空ページの初期値                                                                                                            |
| LWC Jest                                                                                                                | 月切替時の応答逆転、権限エラー、ヘッダー直下の単一通知と5件上限、同一ページの再試行、分析からの検索、CSV の件数とデータ変換 |

画面操作は [コンポーネントのテスト](../../../../force-app/main/default/lwc/loginHistoryExplorer/__tests__/loginHistoryExplorer.test.js)、日付境界・集計・CSV 形式は [表示ロジックのテスト](../../../../force-app/main/default/lwc/loginHistoryExplorer/__tests__/loginHistoryExplorerLogic.test.js) で検証します。

イベント調査は日付と9つのテキスト項目それぞれの単独検索、同時指定時の完全一致、索引境界、履歴からの関連イベント照会、直接一致がない場合の前後1分の候補検索、別ユーザーの除外、権限エラーと0件表示の区別を確認します。全期間CSVはヘッダーのメニューから選択します。

履歴は対象月の日付と7つの項目の月内候補を使用し、指定日での絞り込みと複数列の同時指定を確認します。候補選択は後続ページだけにある値、候補にない入力、月切替時の更新を検証します。表示は 50 行単位とし、件数照会の失敗後も明細を保持すること、月別 CSV の再試行で基準時刻が変わらないことを確認します。

履歴の一覧と CSV は同じ項目定義と列順を使い、空欄、偽値、改行、引用符を保持することを確認します。
