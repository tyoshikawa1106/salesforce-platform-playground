/**
 * Sandboxマスキング画面
 */
public with sharing class SandboxMaskingManualFieldService {

    private SandboxMaskingObjectService objects;
    private SandboxMaskingStandardRules standard;

    /**
     * マスキング対象の判定処理を設定
     * @param objects オブジェクトと項目の判定処理
     * @param standard 自動置換対象の判定に使う共通の標準ルール
     */
    public SandboxMaskingManualFieldService(SandboxMaskingObjectService objects, SandboxMaskingStandardRules standard) {
        // 手動選択の項目を組織の定義と照合するために保持
        this.objects = objects;
        // 自動選択との重複を判定する基準を保持
        this.standard = standard;
    }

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
            // 手動指定を許可するオブジェクトか検証
            Schema.DescribeSObjectResult info = this.objects.describeTarget(objectName);
            String input = inputs.get(objectName);
            try {
                // 区切り文字で分割した入力を更新可能な項目名に変換
                List<String> names = getValidatedNames(info, (input ?? '').split('[,\\r\\n]+'));
                // 手動選択も自動処理もない対象を除外
                if (names.isEmpty() && !shouldIncludeAutomaticTarget(info)) {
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
     * 手動入力を省略しても処理する追加オブジェクトの判定
     * @param info 対象オブジェクト定義
     * @return 自動マスキング項目を持つ追加対象の場合は true
     */
    private Boolean shouldIncludeAutomaticTarget(Schema.DescribeSObjectResult info) {
        // 既定の対象は手動指定がなくても処理されるため追加不要
        if (SandboxMaskingService.getRunOrder().contains(info.getName())) {
            return false;
        }
        // 自動対象がある場合は手動指定がなくても処理対象に含める
        if (!this.standard.getFixedRules(info).isEmpty()) {
            return true;
        }
        // 他の入力エラーと同じ経路で呼び出し元が集約する
        throw new SandboxMaskingService.MaskingException(info.getName() + '：マスキング対象がありません。更新可能なテキスト項目を指定するか、オブジェクトを取り除いてください。');
    }

    /**
     * 手動指定の型・更新可否を照合し重複を除く
     * @param info 対象オブジェクト
     * @param names 入力された項目名
     * @return スキーマに存在する正式な更新対象項目名
     */
    public List<String> getValidatedNames(Schema.DescribeSObjectResult info, List<String> names) {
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
            if (!field.isUnique()) {
                selected.add(field.getName());
            } else {
                errors.add(info.getName() + '.' + name + '：一意制約のない項目を指定してください。');
            }
        }
        Set<String> readOnly = selected.clone();
        // 更新可能な項目を除いて拒否対象だけを残す
        readOnly.removeAll(this.objects.getWritableFieldNames(info, selected));
        for (String name : readOnly) {
            errors.add(info.getName() + '.' + name + '：更新可能な項目を指定してください。');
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

}