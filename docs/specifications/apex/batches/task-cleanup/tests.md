# 保管期限を過ぎた未完了ToDoの削除のテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

期限切れの未完了 ToDo のうち、処理対象に含まれるレコードだけを削除する。

---

## テストコード一覧

| テストコード                                                                                                   | 確認内容                                                                                                                                                                                                                                                                                                              |
| -------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [TaskCleanupBatchTest](../../../../../force-app/main/default/classes/TaskCleanupBatchTest.cls)                 | 対象外組織での直接起動と開始前の削除を拒否。開始後に組織判定が拒否に変わった場合も対象を保持。非同期バッチで対象最終日の23時59分59秒に作成された未完了ToDoがごみ箱に移り、翌日0時のToDoが残ること、候補取得後に完了したToDoが残ること、繰り返しシリーズの古い未完了の回だけがごみ箱に移り、親と完了済みの回が残ること |
| [TaskCleanupBatchSelectorTest](../../../../../force-app/main/default/classes/TaskCleanupBatchSelectorTest.cls) | 対象最終日の0時と23時59分59秒、翌日0時、完了済み、別の処理単位、空の候補、繰り返しシリーズ親の扱い                                                                                                                                                                                                                    |
| [TaskCleanupBatchServiceTest](../../../../../force-app/main/default/classes/TaskCleanupBatchServiceTest.cls)   | うるう日に開始した場合、3暦年前の2月末日を終日含み、現地時刻の3月1日0時が境界になること、削除済みのToDoを再削除したときに例外の理由とステータスコードを「理由（コード）」の形式で返すこと                                                                                                                             |

---

## 主なテストケース

ログインユーザーが所有する期限切れの未完了ToDoを2件作成し、両方が候補に入ることを確認する。1件だけを処理単位に渡し、もう1件が削除されずに残ることを検証する。

### 共有範囲の確認

ログインユーザーだけを使うApexテストでは、別の所有者の非共有ToDoに対するアクセス制限は確認できない。

#### 別の所有者の非共有ToDoを使う確認手順

| 手順 | 操作・確認内容                                                                                                                                                                                                 |
| ---- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1    | 検証用のSandboxまたはスクラッチ組織で、実行者と別の所有者がそれぞれ単発の未完了ToDoを1件ずつ用意する。<br>実行者には全件参照権限がなく、本人のToDoだけを参照できることを事前に確認する。<br>両方のIDを控える。 |
| 2    | 実行者として開発者コンソールを開き、次の2つのIDを置き換えて匿名Apexを実行する。<br>作成直後の検証データを含めるため、テスト用の境界日時には翌日を指定する。<br>再照会時のロックは処理終了時に解放される。      |
| 3    | 候補取得と削除直前の再照会の両方で、本人のToDoだけが返ることを確認する。バッチの起動やレコードの削除は行わない。                                                                                               |

```apex
// 実行者のToDoと別の所有者の非共有ToDoを指定
Id ownId = '実行者のToDoのID';
Id hiddenId = '別の所有者のToDoのID';
Datetime cutoff = System.now().addDays(1);
TaskCleanupBatchSelector selector = new TaskCleanupBatchSelector();

// 開始時の候補から検証用の2件だけを抽出
Database.QueryLocatorIterator candidates = selector.getCandidates(cutoff).iterator();
Set<Id> found = new Set<Id>();
while (candidates.hasNext()) {
    Task candidate = (Task)candidates.next();
    if (candidate.Id == ownId || candidate.Id == hiddenId) {
        found.add(candidate.Id);
    }
}
Assert.areEqual(new Set<Id>{ ownId }, found);

// 非共有のIDが処理単位に混入しても削除直前の再照会で除外
List<Task> scope = new List<Task>{ new Task(Id = ownId), new Task(Id = hiddenId) };
List<Task> visible = selector.getDeletableTasks(scope, cutoff);
Assert.areEqual(new Set<Id>{ ownId }, new Map<Id, Task>(visible).keySet());
```
