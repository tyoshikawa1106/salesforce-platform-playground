/**
 * Sandboxマスキングバッチ
 */
public with sharing class SandboxMaskingBatchService {
    private static final String FIXED_MASK = '********';
    private static final Set<String> FIXED_METHODS = new Set<String>{ 'FIRST_NAME', 'STREET', 'DESCRIPTION', 'MANUAL' };

    /**
     * 終了通知に使用する実行ジョブの確認
     * @param jobs 実行中のジョブIDに対する照会結果
     * @return 集計と通知に使用するジョブ
     * @throws SandboxMaskingService.MaskingException ジョブを取得できない場合
     */
    public AsyncApexJob requireJob(List<AsyncApexJob> jobs) {
        // 実行者とエラー件数が不明なまま完了扱いにしない
        if (jobs == null || jobs.isEmpty()) {
            // 後続バッチの登録前に失敗理由を記録
            throw new SandboxMaskingService.MaskingException('マスキングの実行ジョブを取得できませんでした。');
        }
        // ジョブIDで特定した実行結果を返却
        return jobs[0];
    }

    /**
     * マスキング項目ごとの置換方式と固定値
     */
    private class FieldRule {
        String name;
        String method;
        String fixedValue;

        /**
         * 項目の文字数に合わせた置換ルールの初期化
         * @param name 対象項目のAPI名
         * @param method 項目に適用する置換方式
         * @param token 最大文字数を参照する項目定義
         */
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
     * @param scope 今回の処理対象レコードと電話・FAXの開始番号
     * @param rules 項目 API 名ごとの置換方法
     * @param objectType 検証済みの対象型
     * @return 更新対象レコードと次のスコープの開始番号
     */
    public ScopeUpdates buildUpdates(
        SandboxMaskingBatchWrapper.ScopeInput scope,
        Map<String, String> rules,
        Schema.SObjectType objectType
    ) {
        // 開始番号を基準に今回の更新対象を初期化
        ScopeUpdates updates = new ScopeUpdates(scope.firstSequence);
        Map<String, Schema.SObjectField> tokens = objectType.getDescribe(
            SObjectDescribeOptions.DEFERRED
        ).fields.getMap();
        List<FieldRule> fields = new List<FieldRule>();
        for (String name : rules.keySet()) {
            fields.add(new FieldRule(name, rules.get(name), tokens.get(name)));
        }
        // 抽出された順にレコードの置換要否を判定
        for (SObject source : scope.records) {
            Id recordId = source.Id;
            if (recordId == null || recordId.getSObjectType() != objectType) {
                throw new SandboxMaskingService.MaskingException('対象外のレコードが含まれています。');
            }
            // 元の値と置換結果が異なる項目だけを更新候補に含める
            updates.addMaskedRecord(source, fields);
        }
        return updates;
    }

    /**
     * 1スコープの更新内容と次の電話・FAX番号
     */
    public class ScopeUpdates {
        public List<SObject> records { get; private set; }
        public Integer nextSequence { get; private set; }

        /**
         * スコープの更新結果の初期化
         * @param nextSequence バッチから引き継いだ開始番号
         */
        public ScopeUpdates(Integer nextSequence) {
            // 変更のあるレコードだけを格納する一覧を初期化
            this.records = new List<SObject>();
            // 最初の電話番号に割り当てる連番を保持
            this.nextSequence = nextSequence;
        }

        /**
         * マスキング対象の項目値の組み立て
         * @param source 置換元のレコード
         * @param fields スコープ内で共通の項目別の置換ルール
         */
        private void addMaskedRecord(SObject source, List<FieldRule> fields) {
            SObject target;
            Map<String, Object> populated = source.getPopulatedFieldsAsMap();
            // 個人取引先で編集できない名称を識別
            Boolean person = source instanceof Account && (Boolean) populated.get('IsPersonAccount') == true;
            // 対象項目ごとに置換規則を適用
            for (FieldRule field : fields) {
                // 照会済みの項目から元の文字列を取得
                String original = (String) populated.get(field.name);
                // 空欄と個人取引先の自動生成名を除外
                if (String.isBlank(original) || (person && field.name == 'Name')) {
                    continue;
                }
                // 固定値を優先し、未指定の項目だけ置換方式に従って生成
                String masked = field.fixedValue ?? createReplacement(field.method, source.Id);
                // 元の文字列と異なる項目だけを更新
                if (!masked.equals(original)) {
                    // 最初の変更が見つかった時点で更新行を作成
                    if (target == null) {
                        // 元と同じオブジェクト型で変更項目だけを保持
                        target = source.getSObjectType().newSObject();
                        // 元レコードのIDで更新先を指定
                        target.put('Id', source.Id);
                    }
                    // 変更した項目に置換後の値を設定
                    target.put(field.name, masked);
                }
            }
            // 変更のあるレコードだけを採用
            if (target != null) {
                // 複数項目の変更を1行の更新にまとめる
                this.records.add(target);
            }
        }

        /**
         * 固定値のない項目に適用する代替値の生成
         * @param method 項目ルールで指定した置換方式
         * @param recordId 対象レコードのID
         * @return 置換方式に対応するマスキング値
         */
        private String createReplacement(String method, Id recordId) {
            switch on method {
                when 'RECORD_ID' {
                    // 元レコードを識別できるID文字列に置換
                    return String.valueOf(recordId);
                }
                when 'COMPANY' {
                    // 取引先名をID付きの架空の社名に置換
                    return '株式会社' + recordId;
                }
                when 'TEXT' {
                    // 氏名をID付きのテスト名に置換
                    return 'テスト' + String.valueOf(recordId);
                }
                when 'EMAIL' {
                    // 小文字のIDから送信先を固定したメールアドレスを生成
                    return String.valueOf(recordId).toLowerCase() + '@example.com';
                }
                when 'PHONE' {
                    // 電話とFAXの共通連番から次の番号を割り当て
                    return generateNextPhone();
                }
                when else {
                    // 定義にない置換規則での更新を拒否
                    throw new SandboxMaskingService.MaskingException('使用できない置換方法です。');
                }
            }
        }

        /**
         * マスキング後の電話番号の生成
         * @return マスキング後の電話番号
         */
        private String generateNextPhone() {
            // 次の割り当てが連番の範囲を超えるか確認
            if (this.nextSequence > 9999999) {
                // 番号の重複を防ぐため上限到達を通知
                throw new SandboxMaskingService.MaskingException('電話・FAXの連番を使い切りました。');
            }
            // 入力済みの電話・FAXごとに共通の番号を1つ消費
            Integer sequence = this.nextSequence++;
            // 先頭をゼロで補って電話番号の桁数を統一
            return String.valueOf(sequence).leftPad(10, '0');
        }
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
            '成功: ' + wrapper.succeeded + '件',
            'エラー件数（レコード）: ' + wrapper.failed + '件'
        };
        if (wrapper.scopeErrors > 0) {
            lines.add('未集計のバッチ処理エラー: ' + wrapper.scopeErrors + ' ブロック。上記の件数は確定分です。');
        }
        for (String code : wrapper.errorCounts.keySet()) {
            lines.add(code + ': ' + wrapper.errorCounts.get(code) + '件');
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
        // 対象別の結果を実行順に集計
        List<String> order = SandboxMaskingService.getRunOrder(results.keySet());
        // 後続ジョブを含む実行結果を順に確認
        for (String name : order) {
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
     * マスキング対象の更新で拒否された行の集計
     * @param e 処理対象の DML 例外
     * @return 標準ジョブに記録する重複のない理由
     */
    public static String describeFailure(DmlException e) {
        // Salesforce が返した行別の本文とステータスを重複なく記録する
        Set<String> reasons = new Set<String>();
        for (Integer row = 0; row < e.getNumDml(); row++) {
            reasons.add((e.getDmlMessage(row) ?? '') + '（' + e.getDmlType(row) + '）');
        }
        return reasons.isEmpty() ? e.getMessage() : String.join(reasons, '\n');
    }
}