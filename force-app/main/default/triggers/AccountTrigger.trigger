// 取引先名の法人格補正
trigger AccountTrigger on Account (before insert, before update) {

    AccountTriggerHandler handler = new AccountTriggerHandler();

    if (Trigger.isInsert) {
        // 新規取引先の法人格略称を正式名称に展開
        handler.normalizeAccountNamesForInsert(Trigger.new);
    } else if (Trigger.isUpdate) {
        // 更新前と名前が異なる取引先だけを補正
        handler.normalizeChangedAccountNamesForUpdate(Trigger.new, Trigger.oldMap);
    }
}