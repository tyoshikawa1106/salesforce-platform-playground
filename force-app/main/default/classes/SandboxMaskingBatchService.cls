/**
 * マスキングの置換値・集計・通知
 */
public with sharing class SandboxMaskingBatchService {
    private static final Map<String, String> PREFIXES = new Map<String, String>{
        '' => '03', '北海道' => '011', '青森県' => '017', '岩手県' => '019', '宮城県' => '022', '秋田県' => '018',
        '山形県' => '023', '福島県' => '024', '茨城県' => '029', '栃木県' => '028', '群馬県' => '027',
        '埼玉県' => '048', '千葉県' => '043', '東京都' => '03', '神奈川県' => '045', '新潟県' => '025',
        '富山県' => '076', '石川県' => '076', '福井県' => '0776', '山梨県' => '055', '長野県' => '026',
        '岐阜県' => '058', '静岡県' => '054', '愛知県' => '052', '三重県' => '059', '滋賀県' => '077',
        '京都府' => '075', '大阪府' => '06', '兵庫県' => '078', '奈良県' => '0742', '和歌山県' => '073',
        '鳥取県' => '0857', '島根県' => '0852', '岡山県' => '086', '広島県' => '082', '山口県' => '083',
        '徳島県' => '088', '香川県' => '087', '愛媛県' => '089', '高知県' => '088', '福岡県' => '092',
        '佐賀県' => '0952', '長崎県' => '095', '熊本県' => '096', '大分県' => '097', '宮崎県' => '0985',
        '鹿児島県' => '099', '沖縄県' => '098'
    };
    private static final String FIXED_MASK = '********';
    private static final Set<String> FIXED_METHODS = new Set<String>{'FIRST_NAME', 'STREET', 'DESCRIPTION', 'MANUAL'};
    private static final Set<String> AREA_CODES = new Set<String>(PREFIXES.values());
    @TestVisible private Map<String, Integer> lastSequence = new Map<String, Integer>();

    /** 1スコープで共有する置換方法と、項目の文字数上限に合わせた固定値 */
    private class FieldRule {
        String name;
        String method;
        String fixedValue;

        FieldRule(String name, String method, Schema.SObjectField token) {
            this.name = name;
            this.method = method;
            if (FIXED_METHODS.contains(method)) {
                this.fixedValue = maskForLength(token.getDescribe().getLength());
            }
        }
    }

    /**
     * 項目の最大文字数に収まる固定の置換値
     * @param length 項目の最大文字数
     * @return 項目に格納するアスタリスク列
     */
    @TestVisible
    private static String maskForLength(Integer length) {
        return FIXED_MASK.left(length);
    }

    /**
     * 入力済み項目のマスキング更新レコード
     * @param scope 今回の処理対象レコード
     * @param rules 項目 API 名ごとの置換方法
     * @param objectType 検証済みの対象型
     * @return 同じ ID と更新対象項目を持つレコード
     */
    public List<SObject> buildUpdates(List<SObject> scope, Map<String, String> rules, Schema.SObjectType objectType) {
        List<SObject> updates = new List<SObject>();
        Map<String, Schema.SObjectField> tokens = objectType.getDescribe(SObjectDescribeOptions.DEFERRED).fields.getMap();
        List<FieldRule> fields = new List<FieldRule>();
        for (String name : rules.keySet()) {
            fields.add(new FieldRule(name, rules.get(name), tokens.get(name)));
        }
        for (SObject source : scope) {
            Id recordId = source.Id;
            if (recordId == null || recordId.getSObjectType() != objectType) {
                throw new SandboxMaskingService.MaskingException('対象外のレコードが含まれています。');
            }
            SObject target = maskedFields(source, fields);
            if (target != null) {
                updates.add(target);
            }
        }
        return updates;
    }

    /**
     * マスキング対象の項目値の組み立て
     * @param source 置換元のレコード
     * @param fields スコープ内で共通の項目別の置換ルール
     * @return 変更がある場合は ID と置換後の項目値、変更がない場合は null
     */
    private SObject maskedFields(SObject source, List<FieldRule> fields) {
        SObject target;
        Map<String, Object> populated = source.getPopulatedFieldsAsMap();
        Boolean person = source instanceof Account && (Boolean)populated.get('IsPersonAccount') == true;
        String region = person ? SandboxMaskingService.PERSON_STATE_FIELD : SandboxMaskingService.phoneStateField(source.getSObjectType());
        String prefix = resolvePrefix(region == null ? null : (String)populated.get(region));
        for (FieldRule field : fields) {
            String original = (String)populated.get(field.name);
            if (String.isBlank(original) || (person && field.name == 'Name')) {
                continue;
            }
            String masked = field.fixedValue ?? replacement(field.method, source.Id, prefix);
            if (!masked.equals(original)) {
                if (target == null) {
                    target = source.getSObjectType().newSObject();
                    target.put('Id', source.Id);
                }
                target.put(field.name, masked);
            }
        }
        return target;
    }

    /**
     * 地域に対応する電話番号の市外局番
     * @param state 入力する状態
     * @return 地域に対応する電話番号の市外局番
     */
    private String resolvePrefix(String state) {
        String region = (state ?? '').trim();
        return PREFIXES.get(region) ?? '0X';
    }

    /**
     * 置換方式に対応するマスキング値
     * @param method 実行する処理の種類
     * @param recordId 対象レコードのID
     * @param prefix 使用する接頭辞
     * @return 置換方式に対応するマスキング値
     */
    private String replacement(String method, Id recordId, String prefix) {
        switch on method {
            when 'RECORD_ID' {
                return String.valueOf(recordId);
            }
            when 'COMPANY' {
                return '株式会社' + recordId;
            }
            when 'TEXT' {
                return 'テスト' + String.valueOf(recordId);
            }
            when 'EMAIL' {
                return String.valueOf(recordId).toLowerCase() + '@example.com';
            }
            when 'PHONE' {
                return nextPhone(prefix);
            }
            when else {
                throw new SandboxMaskingService.MaskingException('使用できない置換方法です。');
            }
        }
    }

    /**
     * マスキング後の電話番号の生成
     * @param prefix 使用する接頭辞
     * @return マスキング後の電話番号
     */
    private String nextPhone(String prefix) {
        Integer previous = this.lastSequence.get(prefix);
        Integer sequence = previous == null ? 1 : previous + 1;
        Integer width = 10 - prefix.length();
        String suffix = ('00000000' + String.valueOf(sequence)).right(width);
        // 短い局番の連番が別地域の4桁局番に入ったら、その番号帯をまとめて飛ばす。
        while (prefix.length() == 3 && sequence <= 9999999 && AREA_CODES.contains(prefix + suffix.left(1))) {
            sequence = Integer.valueOf(suffix.left(1) + '999999') + 1;
            suffix = ('00000000' + String.valueOf(sequence)).right(width);
        }
        if (String.valueOf(sequence).length() > width) {
            throw new SandboxMaskingService.MaskingException('この市外局番の電話・FAXの連番を使い切りました。');
        }
        this.lastSequence.put(prefix, sequence);
        return prefix + suffix;
    }

    /**
     * 成否とエラーコード別の件数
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

    /**
     * オブジェクト別の通知本文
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

    /**
     * マスキングの総件数と内訳
     * @param results 完了した対象別の集計値
     * @return 確定した成功・失敗件数と未集計ブロック数
     */
    public String describeRun(Map<String, SandboxMaskingBatchWrapper> results) {
        SandboxMaskingBatchWrapper totals = new SandboxMaskingBatchWrapper();
        List<String> sections = new List<String>();
        for (String name : SandboxMaskingService.runOrder(results.keySet())) {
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

    /**
     * 実行者へのマスキング結果通知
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
