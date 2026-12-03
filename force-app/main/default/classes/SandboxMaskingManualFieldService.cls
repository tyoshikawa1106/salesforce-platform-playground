/**
 * 手動マスキングの項目入力と更新条件の検証
 */
public with sharing class SandboxMaskingManualFieldService {
    private SandboxMaskingObjectService objects = new SandboxMaskingObjectService();

    /**
     * 一括実行の手動設定を検証して項目名を確定する
     * @param inputs オブジェクト別のカンマ・改行区切り入力
     * @return 今回のジョブに渡す正式な項目 API 名
     */
    public Map<String, List<String>> parseSelection(Map<String, String> inputs) {
        Map<String, List<String>> selection = new Map<String, List<String>>();
        List<String> errors = new List<String>();
        if (inputs == null) {
            return selection;
        }
        for (String objectName : inputs.keySet()) {
            Schema.DescribeSObjectResult info = objects.describeTarget(objectName);
            String input = inputs.get(objectName);
            try {
                List<String> names = validatedNames(info, (input ?? '').split('[,\\r\\n]+'));
                if (names.isEmpty()) {
                    if (requiresInput(info.getName(), input)) {
                        errors.add(info.getName() + '：項目を指定するか、オブジェクトを取り除いてください。');
                    }
                    continue;
                }
                if (selection.containsKey(info.getName())) {
                    errors.add(info.getName() + '：同じオブジェクトを複数回指定できません。');
                }
                selection.put(info.getName(), names);
            } catch (SandboxMaskingService.MaskingException e) {
                errors.add(e.getMessage());
            }
        }
        if (!errors.isEmpty()) {
            throw new SandboxMaskingService.MaskingException(String.join(errors, '\n'));
        }
        return selection;
    }

    /**
     * 追加ボックスの空欄判定
     * @param name 対象オブジェクト
     * @param input 入力欄の値
     * @return 項目名の指定が必要な場合は true
     */
    private Boolean requiresInput(String name, String input) {
        return !SandboxMaskingService.runOrder().contains(name) && String.isBlank((input ?? '').replace(',', ''));
    }

    /**
     * 手動指定の項目定義・権限を照合し重複を除く
     * @param info 対象オブジェクト
     * @param names 入力された項目名
     * @return スキーマに存在する正式な更新対象項目名
     */
    public List<String> validatedNames(Schema.DescribeSObjectResult info, List<String> names) {
        Map<String, Schema.SObjectField> fields = info.fields.getMap();
        Set<String> selected = new Set<String>();
        List<String> errors = new List<String>();
        for (String raw : names) {
            if (String.isBlank(raw)) {
                continue;
            }
            String name = raw.trim();
            Schema.SObjectField token = fields.get(name);
            if (token == null) {
                errors.add(info.getName() + '.' + name + '：項目が存在しません。');
                continue;
            }
            Schema.DescribeFieldResult field = token.getDescribe();
            if (!isManualText(field)) {
                continue;
            }
            String reason = manualFieldError(field);
            if (reason == null) {
                selected.add(field.getName());
            } else {
                errors.add(info.getName() + '.' + name + '：' + reason);
            }
        }
        if (!errors.isEmpty()) {
            throw new SandboxMaskingService.MaskingException(String.join(errors, '\n'));
        }
        return new List<String>(selected);
    }

    /**
     * 固定文字列で置換できる型の判定
     * @param field 実行対象の項目定義
     * @return 手動置換の対象型である場合は true
     */
    private Boolean isManualText(Schema.DescribeFieldResult field) {
        Schema.DisplayType type = field.getType();
        return (type == Schema.DisplayType.String || type == Schema.DisplayType.TextArea)
            && !field.isHtmlFormatted() && !field.isAutoNumber() && !field.isCalculated();
    }

    /**
     * 固定の8文字を保存できる項目の判定
     * @param field 指定項目の定義
     * @return 使用できない理由、使用できる場合は null
     */
    private String manualFieldError(Schema.DescribeFieldResult field) {
        if (!field.isAccessible() || !field.isUpdateable()) {
            return '参照・更新できる項目を指定してください。';
        }
        if (field.isUnique() || field.getLength() < 8) {
            return '8文字以上を保存でき、一意制約のない項目を指定してください。';
        }
        return null;
    }
}
