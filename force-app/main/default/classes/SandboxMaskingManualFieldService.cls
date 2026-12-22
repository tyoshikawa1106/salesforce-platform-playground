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
        Map<Schema.SObjectType, Set<String>> candidates = new Map<Schema.SObjectType, Set<String>>();
        List<String> defaults = SandboxMaskingService.getRunOrder();
        Map<String, List<String>> requested = new Map<String, List<String>>();
        for (String objectName : inputs.keySet()) {
            // 正式名で照合して大文字小文字だけが異なる重複を防ぐ
            Schema.DescribeSObjectResult info = this.objects.describeTarget(objectName);
            String name = info.getName();
            String input = inputs.get(objectName) ?? '';
            FieldSelection checked = validateNames(info, input.split('[,\\r\\n]+'));
            errors.addAll(checked.errors);
            if (!checked.needsValidation(name, defaults)) {
                continue;
            }
            if (requested.containsKey(name)) {
                errors.add(name + '：同じオブジェクトを複数回指定できません。');
                continue;
            }
            // 自動項目は受付可否の確認だけに使い、ジョブには手動項目だけを渡す
            if (checked.shouldInclude(name, defaults)) {
                selection.put(name, new List<String>(checked.names));
            }
            // 明示された電話・メールも一括で更新可否を確認する
            Set<String> fields = checked.names.clone();
            fields.addAll(checked.automatic);
            requested.put(name, new List<String>(fields));
            candidates.put(
                info.getSObjectType(),
                fields.isEmpty() ? this.standard.getCandidateRules(info).keySet() : fields
            );
        }
        errors.addAll(validateWritableFields(candidates, requested));
        if (!errors.isEmpty()) {
            throw new SandboxMaskingService.MaskingException(String.join(errors, '\n'));
        }
        return selection;
    }

    /** 更新可否を全対象分まとめて取得し、明示指定した項目を照合する。
     * @param candidates 自動候補を含む照会対象
     * @param requested オブジェクト別の明示指定
     * @return 登録前に解消する入力エラー
     */
    private List<String> validateWritableFields(
        Map<Schema.SObjectType, Set<String>> candidates,
        Map<String, List<String>> requested
    ) {
        List<String> errors = new List<String>();
        // 対象が増えても更新可否のメタデータ照会は最大一回
        Map<String, Set<String>> writable = this.objects.getWritableFieldsByObject(candidates);
        for (String name : requested.keySet()) {
            errors.addAll(getSelectionErrors(name, requested.get(name), writable.get(name)));
        }
        return errors;
    }

    /** 一対象の正式な項目名と受付前に解消が必要な入力エラー */
    private class FieldSelection {
        public Set<String> automatic = new Set<String>();
        public Set<String> names = new Set<String>();
        public List<String> errors = new List<String>();

        /** 追加対象と手動項目がある既定対象をバッチへ渡す。
         * @param objectName 検証済みのオブジェクト API 名
         * @param defaults 常に実行する既定の対象
         * @return 実行時に明示的な指定が必要な場合に true
         */
        public Boolean shouldInclude(String objectName, List<String> defaults) {
            return !defaults.contains(objectName) || !names.isEmpty();
        }

        /**
         * 手動項目がなければ、入力不備のない追加対象だけを自動選択の判定に回す
         * @param objectName 検証済みのオブジェクト API 名
         * @param defaults 常に実行する既定の対象
         * @return 項目の更新可否の判定が必要な場合に true
         */
        public Boolean needsValidation(String objectName, List<String> defaults) {
            return !automatic.isEmpty() || !names.isEmpty() || (!defaults.contains(objectName) && errors.isEmpty());
        }
    }

    /**
     * 手動指定の型・更新可否を照合し重複を除く
     * @param info 対象オブジェクト
     * @param names 入力された項目名
     * @return スキーマに存在する正式な更新対象項目名
     */
    public List<String> getValidatedNames(Schema.DescribeSObjectResult info, List<String> names) {
        // 単一対象の実行時には不備が一つでもあれば更新しない
        FieldSelection checked = validateNames(info, names);
        List<String> manual = new List<String>(checked.names);
        // 自動項目はバッチ側で別途確定するため、ここでは手動指定がある場合だけ照合
        if (!manual.isEmpty()) {
            Set<String> writable = this.objects.getWritableFieldNames(info, checked.names);
            checked.errors.addAll(getSelectionErrors(info.getName(), manual, writable));
        }
        if (!checked.errors.isEmpty()) {
            throw new SandboxMaskingService.MaskingException(String.join(checked.errors, '\n'));
        }
        return manual;
    }

    /**
     * 項目の存在、型、一意制約を確認して正式名に統一
     * @param info 選択済みオブジェクトの定義
     * @param names 手動入力された項目名
     * @return 重複を除いた項目名と対象別の不備
     */
    private FieldSelection validateNames(Schema.DescribeSObjectResult info, List<String> names) {
        // 一括受付と実行時の再検証に同じ判定を使用
        FieldSelection checked = new FieldSelection();
        Map<String, Schema.SObjectField> fields = info.fields.getMap();
        for (String raw : names) {
            if (String.isBlank(raw)) {
                continue;
            }
            String name = raw.trim();
            Schema.SObjectField token = fields.get(name);
            if (token == null) {
                checked.errors.add(info.getName() + '.' + name + '：項目が存在しません。');
                continue;
            }
            Schema.DescribeFieldResult field = token.getDescribe();
            if (field.getType() == Schema.DisplayType.Phone || field.getType() == Schema.DisplayType.Email) {
                checked.automatic.add(field.getName());
            } else if (!isManualText(field)) {
                checked.errors.add(info.getName() + '.' + field.getName() + '：手動設定の対象外の項目型です。');
            } else if (!field.isUnique()) {
                checked.names.add(field.getName());
            } else {
                checked.errors.add(info.getName() + '.' + name + '：一意制約のない項目を指定してください。');
            }
        }
        return checked;
    }

    /**
     * 固定文字列で置換できる型の判定
     * @param field 実行対象の項目定義
     * @return 手動置換の対象型である場合は true
     */
    private Boolean isManualText(Schema.DescribeFieldResult field) {
        Schema.DisplayType type = field.getType();
        return (
            (type == Schema.DisplayType.String || type == Schema.DisplayType.TextArea) &&
            !field.isHtmlFormatted() &&
            !field.isAutoNumber() &&
            !field.isCalculated()
        );
    }

    /**
     * 手動指定の全項目が更新可能か検証。手動指定のない追加対象は自動項目が一つでも更新できれば受け付ける
     * @param objectName 対象オブジェクトの正式名
     * @param manual 型と一意制約を確認した手動項目名
     * @param writable 同じ対象で更新可能な項目名
     * @return 実行前に解消が必要な不備
     */
    private List<String> getSelectionErrors(String objectName, List<String> manual, Set<String> writable) {
        if (manual.isEmpty() && writable.isEmpty()) {
            return new List<String>{
                objectName +
                    '：マスキング対象がありません。更新可能なテキスト項目を指定するか、オブジェクトを取り除いてください。'
            };
        }
        List<String> errors = new List<String>();
        for (String name : manual) {
            if (!writable.contains(name)) {
                errors.add(objectName + '.' + name + '：更新可能な項目を指定してください。');
            }
        }
        return errors;
    }
}