/**
 * オブジェクトエクスプローラー画面
 */
public with sharing class ObjectExplorerClassifyService {
    private ObjectExplorerAccessPolicy access = new ObjectExplorerAccessPolicy();

    /**
     * 編集開始時と保存直前の比較に使う分類属性の正規化
     * @param metadata APIから取得した最新定義
     * @return 未設定値を空文字に揃え、コンプライアンス区分の重複と順序差を除いた分類属性
     */
    public Map<String, Object> createSnapshot(Map<String, Object> metadata) {
        // 元の項目定義を変更せずに比較用の値を保持
        Map<String, Object> result = new Map<String, Object>();
        // 比較対象を編集可能な分類属性に限定
        for (
            String key : new List<String>{
                'complianceGroup',
                'securityClassification',
                'businessStatus',
                'businessOwnerUser',
                'businessOwnerGroup'
            }
        ) {
            // 未設定だけを空文字へ揃え、取得済みの値は保持
            result.put(key, metadata.get(key) ?? '');
        }
        // 複数選択の区分を比較用に分解
        String compliance = (String) result.get('complianceGroup');
        // 重複した区分を一つに集約
        List<String> values = new List<String>(new Set<String>(compliance.split(';')));
        // 選択順の違いによる変更判定を防止
        values.sort();
        // APIと同じセミコロン区切りに復元
        result.put('complianceGroup', String.join(values, ';'));
        // 比較用の分類属性だけを返却
        return result;
    }

    /**
     * 編集要求の分類属性の検証
     * @param original 編集開始時の分類
     * @param draft 編集後の分類
     * @param allowed 許可する分類属性
     */
    private void validateEditValues(Map<String, Object> original, Map<String, Object> draft, Set<String> allowed) {
        // nullを含む入力の欠落と許可外属性を同じ契約で拒否
        if (original?.keySet() != allowed || draft?.keySet() != allowed) {
            throw ObjectExplorerAccessPolicy.createException('分類の編集内容が不正です。');
        }
    }

    /**
     * 最新分類との競合確認と変更値の合成
     * @param current APIから取得した最新定義
     * @param original 編集を始めた時点の5属性
     * @param draft 編集した5属性
     * @return 分類以外を変更しない更新定義
     */
    public Map<String, Object> prepareUpdate(
        Map<String, Object> current,
        Map<String, Object> original,
        Map<String, Object> draft
    ) {
        Map<String, Object> baseline = createSnapshot(current);
        validateEditValues(original, draft, baseline.keySet());
        if (baseline != original) {
            throw ObjectExplorerAccessPolicy.createException(
                '編集中に分類が変更されました。対象オブジェクトを選び直し、最新状態を確認してください。'
            );
        }
        Map<String, Object> options = this.access.createValidationOptions(original);
        Map<String, Object> updated = new Map<String, Object>(current);
        for (String key : baseline.keySet()) {
            String value = (String) draft.get(key);
            if (value == String.valueOf(original.get(key))) {
                continue;
            }
            this.access.validateOption(key, value, options);
            updated.put(key, String.isBlank(value) ? null : value);
        }
        if (
            String.isNotBlank((String) updated.get('businessOwnerUser')) &&
            String.isNotBlank((String) updated.get('businessOwnerGroup'))
        ) {
            throw ObjectExplorerAccessPolicy.createException(
                'データ所有者はユーザーまたはグループのどちらか一方を指定してください。'
            );
        }
        return updated;
    }

    /**
     * オブジェクトエクスプローラー画面
     */
    public class FieldContext {
        public String objectName;
        public String fieldName;
        public FieldDefinition definition;
        public Map<String, Object> change;
        public Map<String, Object> metadata;
        public Map<String, Object> original;
        public Map<String, Object> draft;
        public Map<String, Object> expected;
        public String ownerId;
        public String expectedOwnerId;
        public Boolean customField;
        public Boolean sent;
        public Boolean completed;
        public Map<String, Object> result;

        /**
         * 未確定項目の初期化
         */
        public FieldContext() {
            // 対象オブジェクトを保持
            this.objectName = '';
            // 対象項目名を保持
            this.fieldName = '';
            // 編集要求を保持
            this.change = new Map<String, Object>();
            // 送信する定義を保持
            this.metadata = new Map<String, Object>();
            // 保存前の分類を保持
            this.original = new Map<String, Object>();
            // 編集後の分類を保持
            this.draft = new Map<String, Object>();
            // 保存後の期待値を保持
            this.expected = new Map<String, Object>();
            // 最新の所有者IDを保持
            this.ownerId = '';
            // 選択後の所有者IDを保持
            this.expectedOwnerId = '';
            // カスタム項目の通信方式を保持
            this.customField = false;
            // 更新要求の送信状態を保持
            this.sent = false;
            // 項目結果の確定状態を保持
            this.completed = false;
            // 項目別の保存結果を保持
            this.result = new Map<String, Object>();
        }

        /**
         * 分類編集状態のコピー
         * @param source 既定値を初期化済みの状態、コレクションの内容は変更しない
         */
        public FieldContext(FieldContext source) {
            // 対象オブジェクトを保持
            this.objectName = source.objectName;
            // 対象項目名を保持
            this.fieldName = source.fieldName;
            // 完全な項目識別情報を保持
            this.definition = source.definition;
            // 編集要求を保持
            this.change = source.change;
            // 送信する定義を保持
            this.metadata = source.metadata;
            // 保存前の分類を保持
            this.original = source.original;
            // 編集後の分類を保持
            this.draft = source.draft;
            // 保存後の期待値を保持
            this.expected = source.expected;
            // 最新の所有者IDを保持
            this.ownerId = source.ownerId;
            // 選択後の所有者IDを保持
            this.expectedOwnerId = source.expectedOwnerId;
            // カスタム項目の通信方式を保持
            this.customField = source.customField;
            // 更新要求の送信状態を保持
            this.sent = source.sent;
            // 項目結果の確定状態を保持
            this.completed = source.completed;
            // 項目別の保存結果を保持
            this.result = source.result;
        }
    }

    /**
     * オブジェクトエクスプローラー画面
     */
    public class Preparation {
        private ObjectExplorerClassifyService service = new ObjectExplorerClassifyService();
        private ObjectExplorerOwnerService ownerService = new ObjectExplorerOwnerService();
        private ObjectExplorerAccessPolicy.RequestValidator requests =
            new ObjectExplorerAccessPolicy.RequestValidator();

        /**
         * 最新分類と所有者の照合値
         * @param source 検証済みの対象と入力
         * @param row 最新API応答の一項目
         * @param ownerRecords IDで一括取得した所有者
         * @return 現在の所有者と分類を格納した新しい状態
         */
        private FieldContext readNativeContext(
            FieldContext source,
            Map<String, Object> row,
            Map<Id, SObject> ownerRecords
        ) {
            // API名だけではなく完全なIDまで一致させる
            if (
                row?.get('DurableId') != source.definition.DurableId ||
                row.get('QualifiedApiName') != source.fieldName
            ) {
                throw ObjectExplorerAccessPolicy.createException('取得した項目定義が一致しません。');
            }
            // 元の状態に読み取り結果を混在させない
            FieldContext context = new FieldContext(source);
            // APIのネイティブ所有者IDを保持
            context.ownerId = (String) row.get('BusinessOwnerId') ?? '';
            // 同じIDの所有者レコードだけを選択
            List<SObject> owners = this.ownerService.selectCachedOwner(context.ownerId, ownerRecords);
            // 不可視または不一致の所有者を拒否
            this.ownerService.validateOwnerReference(context.ownerId, owners);
            // nullだけを未設定値へ正規化
            Map<String, Object> values = new Map<String, Object>{
                'complianceGroup' => row.get('ComplianceGroup') ?? '',
                'securityClassification' => row.get('SecurityClassification') ?? '',
                'businessStatus' => row.get('BusinessStatus') ?? '',
                'ownerId' => context.ownerId
            };
            // 応答の不正な型を空値へ補完しない
            this.requests.validateOwnerDraft(values);
            // 同じ所有者レコードからAPI参照値を確定
            Map<String, Object> metadata = this.ownerService.createMetadataDraft(values, owners);
            // 取得した分類値を比較用に正規化
            context.original = this.service.createSnapshot(metadata);
            // 入力を変更せず新しい状態を返却
            return context;
        }

        /**
         * 標準項目の分類更新定義
         * @param source 検証済みの対象と編集要求
         * @param row 最新の分類と所有者ID
         * @param ownerRecords 現在と編集後の所有者を含む索引
         * @return 検証済みの新しい状態
         */
        public FieldContext prepareField(FieldContext source, Map<String, Object> row, Map<Id, SObject> ownerRecords) {
            // 別項目の分類や所有者を編集基準へ使わない
            FieldContext context = readNativeContext(source, row, ownerRecords);
            // 形式確認済みの基準値と編集値だけを使用
            Map<String, Object> original = (Map<String, Object>) context.change.get('original');
            // 選択後の値を基準値と分離
            Map<String, Object> values = (Map<String, Object>) context.change.get('draft');
            // 所有者はIDの表記だけを正規化して比較
            String originalId = this.requests.normalizeOwnerId((String) original.get('ownerId'));
            // 編集中に変わった所有者を上書きしない
            if (originalId != context.ownerId) {
                throw ObjectExplorerAccessPolicy.createException(
                    '編集中に所有者が変更されました。最新状態を読み直してください。'
                );
            }
            // 選択後のIDと同じレコードからAPI参照値を生成
            context.expectedOwnerId = this.requests.normalizeOwnerId((String) values.get('ownerId'));
            // 選択IDと同じ実レコードだけを参照
            List<SObject> owners = this.ownerService.selectCachedOwner(context.expectedOwnerId, ownerRecords);
            // 新規指定できない所有者を更新前に拒否
            this.ownerService.validateSelectedOwner(context.expectedOwnerId, owners, context.ownerId);
            // 選択した実レコードからAPI参照値を生成
            context.draft = this.ownerService.createMetadataDraft(values, owners);
            // 変更前の所有者を取得済みレコードから特定
            List<SObject> originalOwners = this.ownerService.selectCachedOwner(context.ownerId, ownerRecords);
            // 変更前の分類を比較用のメタデータ形式に変換
            Map<String, Object> baseline = this.ownerService.createMetadataDraft(original, originalOwners);
            // 複数選択の順序を比較基準へ正規化
            baseline = this.service.createSnapshot(baseline);
            // カスタム項目の追加通信より前に競合を拒否
            if (baseline != context.original) {
                throw ObjectExplorerAccessPolicy.createException(
                    '編集中に分類が変更されました。対象オブジェクトを選び直し、最新状態を確認してください。'
                );
            }
            // 定義取得前に分類の変更要否と入力値を確定
            Map<String, Object> current = new Map<String, Object>(context.original);
            // 完全名を同じ項目へ固定
            current.put('fullName', context.objectName + '.' + context.fieldName);
            // 確認済みの現在値から新しい更新状態を生成
            return prepareMetadata(context, current);
        }

        /**
         * カスタム項目の分類更新定義
         * @param source 所有者と基準値を確認済みの対象
         * @param response 最新定義のAPI応答
         * @return 分類以外を保持した更新状態
         */
        public FieldContext prepareCustomField(FieldContext source, Map<String, Object> response) {
            // パスのIDと定義の完全名の両方を照合
            Map<String, Object> record = requireMetadataRecord(response, source.objectName + '.' + source.fieldName);
            // 分類以外の定義も保持して合成
            Map<String, Object> current = (Map<String, Object>) record.get('Metadata');
            // prepareUpdateで現在の分類と編集基準を再照合
            // 確認済みの現在値から新しい更新状態を生成
            return prepareMetadata(source, current);
        }

        /**
         * 変更された分類属性の抽出
         * @param source 競合確認済みの対象
         * @param current 更新前の最新定義
         * @return 更新要否と照合値を保持した新しい状態
         */
        private FieldContext prepareMetadata(FieldContext source, Map<String, Object> current) {
            // 呼び出し元の状態は変更しない
            FieldContext context = new FieldContext(source);
            // 設定済みの他属性を保持した新しい定義を生成
            context.metadata = this.service.prepareUpdate(current, context.original, context.draft);
            // 保存後確認用の期待値を確定
            context.expected = this.service.createSnapshot(context.metadata);
            // 入力を変更せず新しい状態を返却
            return context;
        }

        /**
         * 保存後の分類値と所有者の照合
         * @param source 保存前の基準と期待値を保持した対象
         * @param row 別API要求で取得した保存後の値
         * @param ownerRecords 保存後のIDで取得した所有者
         * @return 再取得値の一致を確認した新しい状態
         */
        public FieldContext verifyField(FieldContext source, Map<String, Object> row, Map<Id, SObject> ownerRecords) {
            // 保存前の値を上書きせず最新値を照合
            FieldContext context = readNativeContext(source, row, ownerRecords);
            // 分類と所有者IDの両方を照合
            if (context.original != context.expected || context.ownerId != context.expectedOwnerId) {
                throw ObjectExplorerAccessPolicy.createException('更新後の分類または所有者IDが一致しません。');
            }
            // 同じ所有者のIDと表示名を組として返却
            List<SObject> owners = this.ownerService.selectCachedOwner(context.ownerId, ownerRecords);
            // 同じIDから作成した候補だけを結果へ保持
            Map<String, String> owner = this.ownerService.createOwnerChoice(owners);
            // 同じ項目の確定結果を生成
            context.result = new Map<String, Object>{
                'apiName' => context.fieldName,
                'success' => true,
                'latest' => context.original,
                'owner' => owner,
                'message' => ''
            };
            // 後続で上書きしない確定状態へ変更
            context.completed = true;
            // 入力を変更せず新しい状態を返却
            return context;
        }

        /**
         * 単一項目定義の完全名・型の確認
         * @param response APIの項目定義応答
         * @param fullName 期待する完全名
         * @return 同じ項目と照合済みの定義
         */
        private Map<String, Object> requireMetadataRecord(Map<String, Object> response, String fullName) {
            // 単一のCustomField取得だけを受け付け、別項目やクエリ応答を採用しない
            if (response.get('FullName') != fullName || !(response.get('Metadata') instanceof Map<String, Object>)) {
                throw ObjectExplorerAccessPolicy.createException('取得した項目定義が一致しません。');
            }
            // 完全名を照合した定義だけを返却
            return response;
        }
    }

    /**
     * 一括送信する項目定義と送信後の照合に使う入力順の状態
     */
    public class UpdateRequest {
        public Map<String, Map<String, Object>> fields = new Map<String, Map<String, Object>>();
        public List<FieldContext> contexts = new List<FieldContext>();
    }

    /**
     * オブジェクトエクスプローラー画面
     */
    public class SaveResults {
        /**
         * 定義取得が必要なカスタム項目
         * @param contexts 事前検証済みの項目状態
         * @return 未確定かつ変更があるカスタム項目の完全名と位置
         */
        public Map<String, Integer> getCustomReadIndexes(List<FieldContext> contexts) {
            // 入力と同じ順序で通信対象を選択
            Map<String, Integer> indexes = new Map<String, Integer>();
            // 状態の書き換えを行わず更新要否だけを判定
            for (Integer index = 0; index < contexts.size(); index++) {
                // 確定済み・変更なし・標準項目は個別更新から除外
                FieldContext context = contexts[index];
                // カスタム更新が必要な位置だけを返却
                if (!context.completed && context.original != context.expected && context.customField) {
                    indexes.put(context.objectName + '.' + context.fieldName, index);
                }
            }
            // 呼び出し元で通信順を組み立てられる位置一覧を返却
            return indexes;
        }

        /**
         * 一括更新する項目の完全名
         * @param contexts 項目別の検証結果
         * @return 完全名別の送信データと送信対象を記録した状態
         */
        public UpdateRequest selectUpdates(List<FieldContext> contexts) {
            // 更新対象と項目別の処理状況を同じ要求に保持
            UpdateRequest request = new UpdateRequest();
            for (FieldContext context : contexts) {
                // 確定済みと変更のない項目は送信せず、元の位置を維持
                if (context.completed || context.original == context.expected) {
                    // 送信しない項目も結果の並びに保持
                    request.contexts.add(context);
                    continue;
                }
                // 送信前の入力を変更せずに照合用の状態を作成
                FieldContext pending = new FieldContext(context);
                // 送信対象として結果照合の対象に追加
                pending.sent = true;
                // 送信予定の項目を入力順に保持
                request.contexts.add(pending);
                // 完全修飾名に更新内容を対応付け
                request.fields.put(context.objectName + '.' + context.fieldName, context.metadata);
            }
            // 送信項目と照合用の状態をまとめて返却
            return request;
        }

        /**
         * 一括更新失敗の対象項目への反映
         * @param request 送信対象の項目と入力順の状態
         * @param error Controllerで捕捉した一括通信の失敗
         * @return 確定済み・変更なしを保持した入力順の状態
         */
        public List<FieldContext> failUpdates(UpdateRequest request, Exception error) {
            List<FieldContext> updated = new List<FieldContext>();
            // 更新要求の予算切れはHTTP送信前に確定する。再取得時の予算切れは別経路で扱う
            Boolean unsent =
                error instanceof SalesforceApiClient.IntegrationException &&
                error.getMessage().startsWith('[OE-API-BUDGET]');
            // 通信失敗後も入力順に結果を復元
            for (FieldContext context : request.contexts) {
                // 送信対象だけを失敗へ変換し、確定済み・変更なしは保持
                String name = context.objectName + '.' + context.fieldName;
                if (!request.fields.containsKey(name)) {
                    // 他の項目の失敗で既存の結果を上書きしない
                    updated.add(context);
                    continue;
                }
                // 元の要求を変更せず、更新前に中止した項目の送信状態を訂正
                FieldContext failed = new FieldContext(context);
                failed.sent = context.sent && !unsent;
                // 実際の送信段階に応じて失敗理由を付ける
                updated.add(failField(failed, error));
            }
            return updated;
        }

        /**
         * 完全名による保存結果の照合
         * @param contexts 保存対象の状態
         * @param results 接続クライアントで対象を照合済みの結果
         * @return 明示的な拒否だけを失敗へ変更した新しい状態
         */
        public List<FieldContext> applyUpdateResults(List<FieldContext> contexts, Map<String, String> results) {
            // 元の項目状態は変更しない
            List<FieldContext> updated = new List<FieldContext>();
            // 同じ対象ごとの結果を入力順で処理
            for (FieldContext context : contexts) {
                // 同じ完全名の結果だけを採用
                String message = results.get(context.objectName + '.' + context.fieldName);
                // 明示的な拒否は保存後確認不能と区別
                if (String.isNotBlank(message)) {
                    updated.add(failField(context, new SalesforceApiClient.RejectedUpdateException(message)));
                } else {
                    updated.add(context);
                }
            }
            // 確定済みの結果を維持して返却
            return updated;
        }

        /**
         * 結果が未確定の項目の抽出
         * @param contexts 保存対象の状態
         * @return 保存後に確認する項目API名
         */
        public Set<String> getVerificationNames(List<FieldContext> contexts) {
            // 更新拒否済みの項目を成功へ戻さない
            Set<String> names = new Set<String>();
            // 同じ対象ごとの結果を入力順で処理
            for (FieldContext context : contexts) {
                if (!context.completed) {
                    names.add(context.fieldName);
                }
            }
            // 照合済みの項目名集合を返却
            return names;
        }

        /**
         * 項目別の公開エラー
         * @param source 対象と更新送信状態
         * @param error 認証値やAPI応答本文を含めないエラー
         * @return 入力を維持した失敗状態
         */
        public FieldContext failField(FieldContext source, Exception error) {
            // 元の照合値や編集値を変更しない
            FieldContext context = new FieldContext(source);
            // 拒否が明示されていない送信後の失敗は不明として案内
            String prefix =
                context.sent && !(error instanceof SalesforceApiClient.RejectedUpdateException)
                    ? '更新結果を確認できませんでした。最新状態を再取得してください。'
                    : '';
            // 制御済み業務エラーだけを画面へ返す
            ObjectExplorerApiProtocol.SaveState state = new ObjectExplorerApiProtocol.SaveState();
            state.sent = context.sent;
            state.rejected = error instanceof SalesforceApiClient.RejectedUpdateException;
            // 更新の送信状況から利用者に案内する復旧手順を判定
            String stage = ObjectExplorerApiProtocol.getSaveStage(state);
            // 制御済み理由と段階だけを公開する
            String message = stage + '：' + ObjectExplorerApiProtocol.getSafeSaveMessage(error);
            // 同じ項目の確定結果を生成
            context.result = new Map<String, Object>{
                'apiName' => context.fieldName,
                'success' => false,
                'message' => prefix + message
            };
            // 後続で上書きしない確定状態へ変更
            context.completed = true;
            // 入力を変更せず新しい状態を返却
            return context;
        }

        /**
         * 未確定項目への通信エラーの反映
         * @param contexts 保存対象の状態
         * @param error 保存中のエラー
         * @return 確定済みの結果を維持した状態
         */
        public List<FieldContext> failPendingFields(List<FieldContext> contexts, Exception error) {
            // 確認済みの成功や個別拒否を失わない
            List<FieldContext> updated = new List<FieldContext>();
            // 同じ対象ごとの結果を入力順で処理
            for (FieldContext context : contexts) {
                updated.add(context.completed ? context : failField(context, error));
            }
            // 確定済みの結果を維持して返却
            return updated;
        }

        /**
         * 入力順の保存結果の組み立て
         * @param contexts 保存処理を終えた項目
         * @return 成功・失敗・再取得値の一覧
         */
        public List<Object> createSaveResults(List<FieldContext> contexts) {
            // 空の結果を成功や失敗に補完しない
            List<Object> results = new List<Object>();
            // 同じ対象ごとの結果を入力順で処理
            for (FieldContext context : contexts) {
                // 保存結果が不明なまま一覧へ返却しない
                if (!context.completed) {
                    throw new SalesforceApiClient.IntegrationException(
                        '保存結果を確認できませんでした。最新状態を再取得してください。'
                    );
                }
                // 同じ入力順で確定結果を追加
                results.add(context.result);
            }
            // 全項目の確定結果を返却
            return results;
        }
    }

    /**
     * 一括取得する項目の抽出
     * @param contexts 検証済みの保存対象
     * @return 項目API名の集合
     */
    public Set<String> getFieldNames(List<ObjectExplorerClassifyService.FieldContext> contexts) {
        // 検証済みの項目だけを取得要求へ渡す
        Set<String> names = new Set<String>();
        // 同じ対象ごとの結果を入力順で処理
        for (ObjectExplorerClassifyService.FieldContext context : contexts) {
            names.add(context.fieldName);
        }
        // 照合済みの項目名集合を返却
        return names;
    }
}