/** Sandboxマスキングの置換値生成・結果集計・終了通知 */
public with sharing class SandboxMaskingBatchService {
    /** 元の項目値を読み取らず更新用レコードを生成
     * @param scope 今回の処理対象レコード
     * @param rules 項目 API 名ごとの置換方法
     * @param objectType 検証済みの対象型
     * @return 同じ ID と更新対象項目を持つレコード
     */
    public List<SObject> buildUpdates(List<SObject> scope, Map<String, String> rules, Schema.SObjectType objectType) {
        // 個人用項目を法人に渡さず、個人では複合 Name を書き込まない
        Map<String, String> businessRules = rulesForBusiness(rules, objectType);
        Map<String, String> personRules = rules.clone();
        personRules.remove('Name');
        List<SObject> updates = new List<SObject>();
        for (SObject source : scope) {
            Id recordId = source.Id;
            if (recordId == null || recordId.getSObjectType() != objectType) {
                throw new SandboxMaskingService.MaskingException('対象外のレコードが含まれています。');
            }
            SObject target = objectType.newSObject();
            target.put('Id', recordId);
            Map<String, String> recordRules = businessRules;
            if ((Boolean)source.getPopulatedFieldsAsMap().get('IsPersonAccount') == true) {
                recordRules = personRules;
            }
            for (String field : recordRules.keySet()) {
                target.put(field, replacement(recordRules.get(field), recordId, field));
            }
            updates.add(target);
        }
        return updates;
    }

    private Map<String, String> rulesForBusiness(Map<String, String> rules, Schema.SObjectType objectType) {
        if (objectType != Account.SObjectType) {
            return rules;
        }
        Map<String, String> result = new Map<String, String>();
        for (String name : new List<String>{'Name','Phone','Fax','BillingStreet','ShippingStreet'}) {
            if (rules.containsKey(name)) {
                result.put(name, rules.get(name));
            }
        }
        return result;
    }

    private String replacement(String method, Id recordId, String field) {
        switch on method {
            when 'RECORD_ID' { return String.valueOf(recordId); }
            when 'TEXT' { return 'テスト' + String.valueOf(recordId); }
            when 'EMAIL' { return String.valueOf(recordId).toLowerCase() + '@example.com'; }
            when 'PHONE' { return maskedPhone(recordId, field); }
            when 'CLEAR' { return null; }
            when else { throw new SandboxMaskingService.MaskingException('使用できない置換方法です。'); }
        }
    }

    private String maskedPhone(Id recordId, String field) {
        String alphabet = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz';
        String idText = String.valueOf(recordId);
        String numberText = field == 'Fax' ? '0001' : '0000';
        // 15文字のIDを末尾から2桁ずつ符号化し、大文字と小文字の違いも保持する。
        for (Integer i = 14; i >= 0; i--) {
            Integer digitPair = 10 + alphabet.indexOf(idText.substring(i, i + 1));
            numberText += String.valueOf(digitPair);
        }
        return numberText;
    }

    /** 各レコードの成否とコード別の失敗件数を集計
     * @param current 前のスコープまでの集計
     * @param results 個々のレコードの更新結果
     * @return 結果を加えた集計値
     */
    public SandboxMaskingBatchWrapper summarize(SandboxMaskingBatchWrapper current, List<Database.SaveResult> results) {
        SandboxMaskingBatchWrapper wrapper = new SandboxMaskingBatchWrapper();
        wrapper.succeeded = current.succeeded;
        wrapper.failed = current.failed;
        wrapper.errorCounts = current.errorCounts.clone();
        for (Database.SaveResult result : results) {
            if (result.isSuccess()) {
                wrapper.succeeded++;
            } else {
                wrapper.failed++;
                Set<String> codes = new Set<String>();
                for (Database.Error failure : result.getErrors()) {
                    codes.add(String.valueOf(failure.getStatusCode()));
                }
                for (String code : codes) {
                    wrapper.countError(code);
                }
            }
        }
        return wrapper;
    }

    /** オブジェクト別の集計を本文へ変換
     * @param objectName 対象オブジェクト API 名
     * @param wrapper 成功・失敗とエラー別件数
     * @return レコード値を含まない結果
     */
    public String describeResult(String objectName, SandboxMaskingBatchWrapper wrapper) {
        List<String> lines = new List<String>{
            '対象オブジェクト: ' + objectName,
            '成功: ' + wrapper.succeeded + ' 件', 'エラー件数（レコード）: ' + wrapper.failed + ' 件'
        };
        if (wrapper.scopeErrors > 0) {
            lines.add('未集計のバッチ処理エラー: ' + wrapper.scopeErrors + ' ブロック。上記の件数は確定分です。');
        }
        for (String code : wrapper.errorCounts.keySet()) {
            lines.add(code + ': ' + wrapper.errorCounts.get(code) + ' 件');
        }
        return String.join(lines, '\n');
    }

    /** 実行済みの対象から確定した全体件数と内訳を組み立て
     * @param results 完了した対象別の集計値
     * @return 確定した成功・失敗件数と未集計ブロック数
     */
    public String describeRun(Map<String, SandboxMaskingBatchWrapper> results) {
        SandboxMaskingBatchWrapper totals = new SandboxMaskingBatchWrapper();
        List<String> sections = new List<String>();
        for (String name : SandboxMaskingService.runOrder()) {
            SandboxMaskingBatchWrapper result = results.get(name);
            if (result != null) {
                totals.succeeded += result.succeeded;
                totals.failed += result.failed;
                totals.scopeErrors += result.scopeErrors;
                sections.add(describeResult(name, result));
            }
        }
        sections.add(0, describeResult('合計（確定分）', totals));
        return String.join(sections, '\n\n');
    }

    /** 全対象の集計を実行者へ通知
     * @param summary オブジェクト別の結果
     */
    public void notifyUser(String summary) {
        Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
        mail.setTargetObjectId(UserInfo.getUserId());
        mail.setSaveAsActivity(false);
        mail.setSubject('Sandboxマスキング 実行結果');
        mail.setPlainTextBody(summary);
        Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ mail });
    }
}
