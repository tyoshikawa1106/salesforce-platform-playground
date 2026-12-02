# ログイン履歴エクスプローラー

## 機能の用途

Salesforce アプリの「ログイン履歴エクスプローラー」で、組織のログイン試行を利用者のタイムゾーンに合わせて月単位で調査します。

### 権限

標準の「ログイン履歴の監視」または「ユーザーの管理」が必要です。Apex は一覧・件数・分析・CSV の各要求で実効権限を確認し、ユーザーモードで照会します。Salesforce Application User 権限セットはタブとコントローラーへのアクセスを提供します。履歴の保持期間と必要なシステム権限は [Salesforce ヘルプ](https://help.salesforce.com/s/articleView?id=users_login_history.htm&type=5) を参照してください。

## 対象メタデータ

`LoginHistoryExplorer` タブから `loginHistoryExplorer.js` を開きます。画面操作とページ取得はこのファイル、日時・CSV・分析の変換は `loginHistoryExplorerLogic.js` が担当します。設定変更履歴と共通の `setupAuditTrailChart.js` はグラフを描き、棒に対応する条件を返します。CSV の確認・進捗・キャンセルは設定変更履歴と共通の `setupAuditTrailExportModal.js` を使います。ログイン履歴側で出力条件と件数を確定し、CSV を生成・保存します。月変更・画面離脱・権限失効時には進行中の出力を中断し、確認モーダルを閉じます。

| Apex                           | 役割                                     | 対応するテスト                     |
| ------------------------------ | ---------------------------------------- | ---------------------------------- |
| LoginHistoryExplorerController | 公開操作ごとの権限確認と取得の制御       | LoginHistoryExplorerControllerTest |
| LoginHistoryExplorerService    | 期間の確定・表示列の照合・応答の組み立て | LoginHistoryExplorerServiceTest    |
| LoginHistoryExplorerSelector   | 権限・明細・件数・ユーザーの照会         | LoginHistoryExplorerSelectorTest   |
| LoginHistoryExplorerWrapper    | 明細、ページ境界、ユーザー名の受け渡し   | LoginHistoryExplorerWrapperTest    |

## アクセスするデータ・項目

履歴の一覧と月別・全期間・検索結果の CSV は、実行ユーザーが参照できる LoginHistory 自身の全項目を同じ順序で表示・出力します。列見出しには組織の項目ラベルを使います。ユーザー列には UserId の値を出力します。検索のユーザー候補とユーザー別集計には従来どおり User.Username を使います。

明細照会の例を示します。対象日・ユーザー・種別を指定した場合は対応する条件を追加します。全期間出力では開始日時の下限を外します。続きはログイン日時が前ページ末尾より前、または同時刻で ID が小さい履歴です。分析時は日時・ユーザー・種別・状況・ID だけを取得します。

```sql
SELECT Id, LoginTime, UserId, LoginType, Status, SourceIp, Application, Browser, Platform,
       ForwardedForIp, CountryIso, LoginUrl, LoginSubType, AuthMethodReference, AuthContextClassRef,
       TlsProtocol, CipherSuite, ApiType, ApiVersion, ClientVersion, OptionsIsGet, OptionsIsPost,
       AuthenticationServiceId, LoginGeoId
FROM LoginHistory
WHERE LoginTime >= :startAt AND LoginTime < :endAt
WITH USER_MODE
ORDER BY LoginTime DESC, Id DESC
LIMIT 1001
```

`Status`、`Application`、`Browser`、`Platform` は SOQL の WHERE 句に指定できないため、Apex でページごとに照合します。これらの列を指定した件数確認と検索結果 CSV にも同じ照合を使います。[Salesforce オブジェクトリファレンス](https://developer.salesforce.com/docs/platform/object-reference/references/standard-objects/object-loginhistory.html)

## 操作

### 履歴と分析

月見出しに対象月のログイン履歴総件数を表示します。前月・次月ボタンで月を切り替えます。日付は「すべて」または対象月の日を選択します。対象日は利用者のタイムゾーンで判定します。0件の場合は対象月・条件の変更を案内します。ユーザー・種別・状況・IP・アプリケーション・ブラウザー・プラットフォームは、対象月の全ページに記録された値から選びます。入力文字で候補を絞り、候補を選択してから検索します。複数選ぶと、すべての条件に一致する履歴を表示します。検索結果はログイン日時と ID の降順で 1,000 件ずつ取得し、表は 50 行ずつ追加表示します。検索の基準時刻を固定し、次ページは前ページの最終レコードから取得します。

分析タブを開くと対象月全体を分割取得し、日別・ユーザー別・ログイン種別・状況別の件数を表示します。集計中は完了した件数、完了後は基準時刻を表示します。棒を選ぶと該当する条件で同じ時点の履歴を開きます。

### イベント調査

対象月の LoginEvent を日付・ユーザー名・状況・IPアドレス・ログインキー・セッションキー・国・アプリケーション・ブラウザー・OSで検索できます。複数指定時は同一イベントで全条件の完全一致が必要です。日付は履歴と同じ選択肢から選べます。特定の日付だけでも検索できます。検索条件が空のまま［イベントを検索］を押すと、ヘッダー直下に条件の指定を促すエラーを表示します。キーの大文字・小文字を区別し、未記録のキーは表示上も空欄です。履歴の行メニュー［このログインを調査］からは、その履歴の ID に紐づくイベントを表示します。直接紐づくイベントがない場合は、同じユーザーと IP で対象月内の前後 1 分に発生したイベントを候補として別に検索できます。イベント参照には対応する契約と利用者の権限が必要です。

イベント日時の降順・同時刻内はイベント識別子の昇順で月内を走査します。該当イベントが見つかったページを表示し、［続きを表示］で後続分を読みます。0件と取得失敗を区別し、失敗はヘッダー直下で案内します。CSV出力は履歴を対象とします。

### CSV 出力

ヘッダーの［CSV出力］で対象月、隣のメニューで全期間を選べます。対象月全体・取得可能な全期間・適用済みの検索結果を選べます。月別と全期間は確認画面で初めて出力を押した時刻を基準とし、同じ確認画面での再試行にも使用します。検索結果には表示しているページ以外の一致行も含みます。確認画面で出力を開始し、進捗を確認したりキャンセルしたりできます。検索結果は確認時と取得完了時の件数が一致した場合に保存します。

ファイルは BOM 付き UTF-8 で、項目内の引用符を二重化します。ファイル名の末尾は実行ユーザーのタイムゾーンの出力日時（ミリ秒まで）です。

## エラー判定

監視権限の不足や確認失敗時は画面を閉じ、進行中の出力を中断します。画面エラーはヘッダー直下の SLDS 通知1枠に表示し、複数の理由は重複を除いた先頭5件と総件数を案内します。一覧の取得失敗時は同じページを再試行、分析の取得失敗時は再取得できます。CSV のページ取得に失敗した場合はモーダルから同じ条件で再試行できます。

## 処理詳細

月を開いた時点でサーバー時刻と項目ラベルを取得します。手動検索では検索時の時刻、グラフからの検索ではその集計の時刻を基準にします。1,001 件目を先読みし、Apex で照合する列を指定した場合は別ページも照合して表示する 1,000 件の境界を確定します。月を移動した後に返った古い応答は破棄します。

[テスト仕様](tests.md)
