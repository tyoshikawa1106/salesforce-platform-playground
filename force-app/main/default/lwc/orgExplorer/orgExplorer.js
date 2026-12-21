import { getApexMessage, errorNoticePreview } from 'c/salesforceApiUtils';
import { shouldUpdateDiagnostic } from 'c/lwcDiagnosticUtils';
import { clientErrorDetails, safeClientDiagnostic } from './orgExplorerLogic';
import { LightningElement, api } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import OrgExplorerHierarchyModal from 'c/orgExplorerHierarchyModal';
import getCapabilities from '@salesforce/apex/OrgExplorerController.getCapabilities';
import getPage from '@salesforce/apex/OrgExplorerController.getPage';
import searchRoles from '@salesforce/apex/OrgExplorerController.searchRoles';
import searchManagers from '@salesforce/apex/OrgExplorerController.searchManagers';
import {
    createGraph,
    createStructureGraph,
    structurePageNodes,
    managerBrowseCandidates,
    lookupCandidate,
    roleHierarchyView,
    buildView,
    selectView,
    memberView,
    memberSelectionLabel,
    memberColumns,
    memberProfileIds,
    userProfileReference,
    memberPageLabel
} from './orgExplorerLogic';

/**
 * 組織エクスプローラー
 */
export default class OrgExplorer extends NavigationMixin(LightningElement) {
    /**
     * 組織図エラーの要約
     */
    get errorPreview() {
        // 階層の取得エラーを画面向けに要約
        return errorNoticePreview(this.error);
    }

    // 直近の画面エラー
    clientError;

    /**
     * 画面エラーの記録
     */
    reportClientError(error, operation, phase, diagnosticCode) {
        // 例外から処理箇所とエラー種別を取得
        const details = {
            ...clientErrorDetails(error, operation, phase),
            ...(diagnosticCode ? safeClientDiagnostic(diagnosticCode) : {})
        };
        // 直前と同じ診断なら表示を維持
        if (!shouldUpdateDiagnostic(this.clientError, details))
            // 同一診断の再描画を省略
            return;
        // 今回のエラーを画面に反映
        this.clientError = { ...details, operation };
    }

    /**
     * 子コンポーネントのエラー通知
     */
    errorCallback(error) {
        // 子コンポーネントの例外を画面に記録
        this.reportClientError(error, 'errorCallback', 'child-component');
    }

    // [初期値設定] 初期ロールのAPI名。空文字なら未選択で全ロールを表示する。
    @api defaultRootRoleApiName = 'SampleCompany';
    // [初期値設定] 無効ユーザー表示の初期状態。trueでON、falseでOFFにする。
    includeInactive = false;
    highlight = false;

    // 検索を実行済みの起点を表示条件として保持
    rootTarget = null;
    // ルックアップで確定した選択値を表示部品へ渡す。
    candidateTarget = null;
    // 開いている間だけ直下ロールの表示モデルを保持
    roleHierarchy = null;
    // 起点配下へ絞る前の参照可能なロール索引を上位移動に使用
    _roleHierarchyNodes = {};
    // 初期値の適用後は、利用者が選んだ表示範囲を維持
    _rootInitialized = false;
    // 候補上限を超える場合は追加の絞り込みを促す。
    lookupHasMore = false;
    // 未入力候補だけを全上司構造から保持し、追加照会を避ける。
    _managerBrowse = null;
    // 初期化中に開いた候補は、同じ表示条件の取得完了を待つ。
    _initialization = null;
    // ロール階層を初期表示にする。
    mode = 'ROLE';
    // モードごとの起点を別々に保持
    _modeSelections = {};
    // 表示情報は画面メモリだけに保持
    graph = createGraph();
    // 重い配置計算は入力の変更時だけ実行する。
    model = buildView(this.graph, this.mode);
    // 列の参照権限は所属一覧の応答ごとに更新
    memberColumns = [];
    // 取得失敗とゼロ件を区別
    memberError = '';
    // 所属ユーザーは選択ロールの一ページだけを保持
    memberRows = [];
    // 現在ページの未描画分とリンク生成の状態
    remainingMembers = [];
    // メンバー追加中の連打を抑止
    addingMembers = false;
    // ユーザー一覧で選択したロールまたは上司を保持
    memberTarget = null;
    // 前ページへの移動には取得位置だけを保持
    memberPositions = [0];
    // 現在のユーザーページを保持
    memberIndex = 0;
    // 続きの取得位置は成功した応答だけから確定
    memberNextIndex = 0;
    // ユーザー一覧だけの標準カーソルを保持
    memberPaginationCursor = null;
    // 一覧と同じ標準カーソルの件数だけをページ表示へ使用
    memberTotalCount = null;
    // 標準カーソルの取得上限を案内する。
    memberNotice = '';
    // 同じ一覧への重複したページ操作を止める。
    memberLoading = false;
    // 古いページ取得の完了で読み込み状態を解除しない。
    _memberToken = null;
    // 権限を取得するまで操作を開始しない。
    capabilities = null;
    // 固定メッセージだけを表示
    error = '';
    // 候補検索の復旧で構造取得の失敗を消さないよう、表示元を区別
    _errorSource = '';
    // 検索入力は画面遷移後も保持
    term = '';
    // 可視検索結果だけを画面メモリに保持
    results = [];
    // 初期状態と検索結果なしを区別
    searched = false;
    // 検索要求の状態を部品へ通知
    searching = false;
    // モード変更後の古い応答を無効にする。
    _generation = 0;
    // 同じ範囲の要求順序を管理する。
    _sequences = new Map();
    // 実際のネットワーク並列数を制限
    _active = 0;
    // 実行待ちの要求を保持
    _queue = [];
    // 要求の相関キーを画面内で一意にする。
    _serial = 0;
    // 新しい検索入力が来た場合に旧候補の反映を止める。
    _lookupToken = null;
    // 入力確定前の検索をまとめる。
    _searchTimer;
    // 構造の一括取得と取り消しを要求単位で管理する。
    _structureToken = null;
    // 画面終了後に状態を書き戻さない。
    _disposed = false;

    /**
     * 一覧の高さから差し引く本文上部の領域を計測
     */
    fitTableViewport = () => {
        // 案内の移動先を取得
        const main = this.template.querySelector('main');
        // 非表示の領域への移動を防止
        if (!main?.getClientRects().length)
            // 非表示の表では余白を再計算しない
            return;
        // スクロールによる移動量を除き、組織図や検索条件の高さには依存させない。
        const inset = Math.max(0, Math.ceil(main.getBoundingClientRect().top + window.scrollY));
        // ページ上部の占有分を表の高さ計算に反映
        main.style.setProperty('--c-table-page-inset', inset + 'px');
    };

    /**
     * 組織図とメンバー一覧の描画後に表示領域を調整
     */
    renderedCallback() {
        // 画面内の残り高さに合わせて表の表示領域を調整
        this.fitTableViewport();
    }

    /**
     * 組織図の初期表示
     */
    connectedCallback() {
        // 組織図の初期表示中の例外を捕捉
        try {
            // 同じ要素の再接続でも新しい要求を受け付ける。
            this._disposed = false;
            // ブラウザのサイズ変更に合わせて表の高さを調整
            window.addEventListener('resize', this.fitTableViewport);
            // 既存の認証状態で初期表示を読み込む。
            this.initialize();
        } catch (boundaryError) {
            // 組織図の初期表示で発生したエラーを記録
            this.reportClientError(boundaryError, 'connectedCallback', 'lifecycle');
        }
    }
    /**
     * 画面離脱時の要求の無効化
     */
    disconnectedCallback() {
        // 画面離脱時の要求の無効化中の例外を捕捉
        try {
            // 遅延処理を停止する。
            clearTimeout(this._searchTimer);
            // 実行済み要求の応答を無効にする。
            this._disposed = true;
            // 離脱後に表の高さを再計算しないよう監視を解除
            window.removeEventListener('resize', this.fitTableViewport);
            // すべての範囲を古い世代にする。
            this._generation += 1;
            // 未送信の要求を解放
            this.pump();
        } catch (boundaryError) {
            // 画面離脱時の要求の無効化で発生したエラーを記録
            this.reportClientError(boundaryError, 'disconnectedCallback', 'lifecycle');
        }
    }
    /**
     * 要求 ID の採番
     */
    requestId() {
        // 単調増加の番号で衝突を避ける。
        this._serial += 1;
        // サーバーの許可文字だけを使用
        return `oe-${Date.now()}-${this._serial}`;
    }
    /**
     * 表示条件とカーソルの初期化
     */
    resetContext() {
        // モード・起点・表示条件の変更で旧階層の選択を無効にする。
        this.roleHierarchy = null;
        // 別条件で参照できたロールを上位移動に再利用しない。
        this._roleHierarchyNodes = {};
        // 未完了の応答を表示から切り離す。
        this._generation += 1;
        // 前の条件で始めた構造の取得を止める。
        this._structureToken = null;
        // 表示条件が異なる古い上司候補を再利用しない。
        this._managerBrowse = null;
        // 表示条件を切り替えるとメンバー一覧も初期化
        this.resetMembers();
        // 前回の失敗表示を消す。
        this.error = '';
        // 前回の処理の診断を解除
        this.clientError = undefined;
        // 表示条件の変更では前のエラー元も破棄
        this._errorSource = '';
        // 空の可視集合へ切り替える。
        this.applyGraph(createGraph());
    }
    /**
     * 組織情報の取得要求
     */
    request(scope, action, payload) {
        // この範囲の最新要求番号を確定
        const sequence = (this._sequences.get(scope) || 0) + 1;
        // 後から来た要求を優先する。
        this._sequences.set(scope, sequence);
        // 要求を作成した表示条件を固定
        const generation = this._generation;
        // 待機中にも呼び出し元が結果を待てるようにする。
        return new Promise((resolve, reject) => {
            // リクエスト全体を待機列へ登録
            this._queue.push({ scope, action, payload, sequence, generation, resolve, reject });
            // 空きがある要求だけを送信
            this.pump();
        });
    }
    /**
     * 取得要求の同時実行制御
     */
    pump() {
        // モード変更後も送信済み要求の完了を待つ。
        while (this._active < 2 && this._queue.length) {
            // 順序を保って未送信の要求を取り出す。
            const task = this._queue.shift();
            // 古い検索やモードの要求を送らない。
            if (
                this._disposed ||
                task.generation !== this._generation ||
                task.sequence !== this._sequences.get(task.scope)
            ) {
                // 呼び出し元の待機を安全に終える。
                task.resolve(null);
                // 次の要求を確認
                continue;
            }
            // 送信から完了まで同時実行枠を保持
            this._active += 1;
            // APIの失敗も同じ完了処理へ流す。
            Promise.resolve()
                .then(() => task.action({ request: task.payload }))
                .then(
                    (response) => {
                        // 古い応答を呼び出し元へ渡さない。
                        task.resolve(this.isCurrentRequest(task) ? response : null);
                    },
                    (error) => {
                        // Apexの公開例外は現在の要求だけに通知
                        if (this.isCurrentRequest(task))
                            // 最新の要求だけを失敗として呼び出し元に通知
                            task.reject(error);
                        // 失効した要求は表示を変更しない空応答で完了
                        else task.resolve(null);
                    }
                )
                .finally(() => {
                    // 世代変更では送信枠を早期解放しない。
                    this._active -= 1;
                    // 次に待機している要求を送る。
                    this.pump();
                });
        }
    }
    /**
     * 取得要求の有効判定
     */
    isCurrentRequest(task) {
        // 終了・世代変更・同じ用途の後続要求がない応答だけを採用する。
        return (
            !this._disposed && task.generation === this._generation && task.sequence === this._sequences.get(task.scope)
        );
    }
    /**
     * 取得エラーの表示
     */
    showRequestError(error, source = 'structure') {
        // 候補検索の失敗で構造取得の失敗を上書きしない。
        if (source === 'lookup' && this.error && this._errorSource !== 'lookup')
            // 候補検索よりも画面本体のエラー表示を優先
            return;
        // 別用途の成功でこの失敗を消さないよう出所を保持
        this._errorSource = source;
        // 内部例外の構造を持ち出さず再取得の操作を案内する。
        this.error = `${getApexMessage(error, '通信に失敗しました。更新してお試しください。')} 表示条件を切り替えて再取得してください。`;
    }
    /**
     * 最新応答の受け入れ判定
     */
    accepted(response, source = 'structure') {
        // 取り消された応答から表示状態を更新しない。
        if (!response)
            // 結果がない場合は採用を見送る
            return false;
        // 成功した用途に属する失敗だけを解除
        if (this._errorSource === source) {
            // 復旧した要求の案内を表示から外す。
            this.error = '';
            // 復旧済みのエラー出所を解放
            this._errorSource = '';
        }
        // 呼び出し元へ有効な応答であることを通知
        return true;
    }
    /**
     * 組織図の初期化
     */
    initialize() {
        // 旧入力のタイマー・要求・候補を同時に破棄
        this.resetLookup();
        // モードとフィルターに属する状態を初期化
        this.resetContext();
        // 候補検索が構造取得の完了を同じ要求で確認できるよう共有
        this._initialization = this.loadContext();
        // 接続時と条件変更時で同じ準備完了を返す。
        return this._initialization;
    }
    /**
     * 階層の表示条件の取得
     */
    async loadContext() {
        // 開始時の表示条件と応答時の表示条件を照合
        const generation = this._generation;
        // 権限と初期起点の取得失敗を画面内で扱う。
        try {
            // 相関キーだけを送り、各モードの利用可否を取得
            const response = await this.request('capabilities', getCapabilities, this.requestId());
            // 読み取り権限を確認できた場合だけ表示を進める。
            if (!this.accepted(response))
                // 採用できない応答では表示状態を維持
                return;
            // 現在の権限を画面操作へ反映
            this.capabilities = response;
            // 選択中のモードを利用できない場合は構造取得へ進めない。
            if (this.mode === 'ROLE' ? !response.roleModeEnabled : !response.managerModeEnabled) {
                // 別のモードへ自動で切り替えて権限不足を隠さない。
                this.error =
                    this.mode === 'ROLE'
                        ? 'ロールを表示するための参照権限が必要です。システム管理者にお問い合わせください。'
                        : '上司階層を表示するための参照権限が必要です。システム管理者にお問い合わせください。';
                // 許可のない構造照会を行わない。
                return;
            }
            // 初期値の解決に失敗した場合は、構造取得へ進まない。
            if (this.mode === 'ROLE' && !this._rootInitialized && !(await this.initializeDefaultRole()))
                // 起点ロールを確定できない場合は階層取得を中止
                return;
            // 選択済みの起点だけを再検証して表示
            await this.loadStructure();
        } catch (error) {
            // 旧条件や終了後の失敗を新しい画面へ持ち込まない。
            if (generation === this._generation && !this._disposed) {
                // 現在の要求の失敗だけを診断表示
                this.reportClientError(error, 'loadContext', 'processing');
                // 再取得できる固定の案内へ変換
                this.showRequestError(error);
            }
        }
    }
    /**
     * 初期ロールの選択
     */
    async initializeDefaultRole() {
        // 初期値の有無はこの設定だけで切り替える。
        const developerName = this.defaultRootRoleApiName?.trim() || '';
        // 空欄なら照会を省き、未選択の表示範囲へ揃える。
        let role = null;
        // 未設定なら全体表示を維持し、設定済みの場合だけ照会する。
        if (developerName) {
            // 組織間で変わるIDではなくAPI名の完全一致で解決する。
            const response = await this.request('role-default', searchRoles, {
                requestId: this.requestId(),
                term: '',
                developerName
            });
            // 通信失敗と古い応答を、初期値なしとして確定しない。
            if (!this.accepted(response))
                // 起点の取得に失敗した場合は階層表示を中止
                return false;
            // 存在しない・参照できない場合は空欄を維持
            role = response.nodes.length === 1 ? lookupCandidate(response.nodes[0]) : null;
        }
        // 表示範囲とルックアップを同じ初期選択へ揃える。
        this.rootTarget = role;
        // ルックアップと組織図の起点を同じ候補へ揃える。
        this.candidateTarget = role;
        // 初期選択の表示名を入力欄へ同期
        this.term = role?.label || '';
        // 切り替えや再取得で初期値を繰り返し適用しない。
        this._rootInitialized = true;
        // 初期値の解決を再取得時に繰り返さない。
        return true;
    }
    /**
     * 組織図の反映
     */
    applyGraph(graph) {
        // 元の表示状態を確定
        this.graph = graph;
        // 取得済みの親子関係から組織図を配置する。
        this.model = buildView(graph, this.mode, this.capabilities?.cardFieldLabels);
    }
    /**
     * 階層データの取得
     */
    async loadStructure() {
        // 全取得が完了するまで部分的な構造を描画しない。
        const token = Symbol('structure');
        // 現在の構造取得だけを完了処理の対象にする。
        this._structureToken = token;
        // ページ間の索引と継続位置を要求内に閉じ込める。
        const state = { token, generation: this._generation, nodes: {}, cursors: new Set() };
        // 全ページの取得失敗を同じ境界で受け止める。
        try {
            // 深さや末端数によらず件数単位で取得
            await this.loadStructurePage(state, '');
        } catch (error) {
            // 現在の表示条件に属する失敗だけを表示
            if (this._structureToken === token && state.generation === this._generation && !this._disposed) {
                // 現在の要求の失敗だけを診断表示
                this.reportClientError(error, 'loadStructure', 'processing');
                // 未完了の構造を成功として公開せず再取得を案内する。
                this.showRequestError(error);
            }
        } finally {
            // 古い要求から新しいスピナーを解除しない。
            if (this._structureToken === token)
                // 完了した構成取得の識別子を解除
                this._structureToken = null;
        }
    }
    /**
     * 階層データのページ取得
     */
    async loadStructurePage(state, cursor) {
        // 起点・表示条件が変わった後は継続しない。
        if (state.generation !== this._generation || this._structureToken !== state.token || this._disposed)
            // 旧世代や破棄済みの構成を反映しない
            return;
        // 現在のモードと起点を含めた一ページだけを要求する。
        const response = await this.request('structure', getPage, {
            requestId: this.requestId(),
            mode: this.mode,
            scope: this.mode === 'ROLE' ? 'ROLE_STRUCTURE' : 'MANAGER_STRUCTURE',
            parentId: this.rootTarget?.targetId || null,
            includeInactive: this.includeInactive,
            cursor
        });
        // 古い応答や取得失敗を部分木へ統合しない。
        if (!this.accepted(response) || this._structureToken !== state.token)
            // 再取得前の構成による上書きを防止
            return;
        // 表示モデルへ公開していない取得中の索引だけにページ分を追加
        // ロールの継続は可視行を先読みしているため、空なら構造を公開する前に中止する。
        if (cursor && this.mode === 'ROLE' && !response.nodes.length) {
            // ロールの続きが取得できない場合の復旧方法を表示
            this.error = '続きのロールを取得できませんでした。表示条件を切り替えて再取得してください。';
            // 未取得の階層を描画せず終了
            return;
        }
        // ページごとのノードをキーで統合
        Object.assign(state.nodes, structurePageNodes(response));
        // 続きがある間は部分的な組織図を公開しない。
        if (response.hasMore) {
            // 不正な継続値で同じページを無限取得しない。
            if (!response.nextCursor || state.cursors.has(response.nextCursor)) {
                // 同じ継続位置の反復を停止して復旧を案内する。
                this.error = '階層構造の続きの取得位置が不正です。表示条件を切り替えて再取得してください。';
                // 不正な継続値では追加照会を行わない。
                return;
            }
            // 次の要求前に使用済みの位置を記録
            state.cursors.add(response.nextCursor);
            // 同じ要求状態へ次ページを順次統合する。
            await this.loadStructurePage(state, response.nextCursor);
            // 全ページ完了まで部分木を構築しない。
            return;
        }
        // 表示用の部分木へ絞る前に全階層の上位候補だけを確定
        if (this.mode === 'MANAGER')
            // 統合した構成から上司選択用の候補を生成
            this._managerBrowse = managerBrowseCandidates(state.nodes);
        // 部分木の外にいる直属の親も現在の可視性で選択できるようにする。
        if (this.mode === 'ROLE')
            // 階層選択にも同じロール情報を使用
            this._roleHierarchyNodes = state.nodes;
        // 指定時は配下、未指定時は全ロールの親子を接続する。
        const graph = createStructureGraph(
            state.nodes,
            this.rootTarget?.targetId,
            this.mode === 'ROLE' ? 'ROLE' : 'USER'
        );
        // 起点の削除や可視性変更を空の階層と混同しない。
        if (!graph) {
            // 現在のモードに応じて対象の再選択を案内する。
            this.error =
                this.mode === 'ROLE'
                    ? '指定したロールを表示できません。表示対象を選択し直してください。'
                    : '指定した上司を表示できません。表示対象を選択し直してください。';
            // 非表示の起点を別のロールへ置き換えない。
            return;
        }
        // 表示条件の変更で選択を解除した新しい構造を適用
        this.applyGraph(graph);
    }
    /**
     * 組織図カードの選択
     */
    handleSelect(event) {
        // 組織図カードの選択中の例外を捕捉
        try {
            // 選択キーを表示集合から確認
            const key = event.detail.key;
            // イベントから未知のノードを追加しない。
            if (!this.graph.nodes[key])
                // 既に表示対象から外れたノードの操作を中止
                return;
            // 同じ対象の再クリックではページ位置を維持し、失敗時だけ再試行を許可
            if (this.graph.selectedKey === key && this.memberTarget?.key === key && !this.memberError)
                // 選択中のメンバー一覧を再利用
                return;
            // 選択だけでは構造の配置をやり直さず、表示中の座標と線を維持
            this.graph = { ...this.graph, selectedKey: key };
            // 新旧の選択カードのハイライトと読み上げ情報だけを更新
            this.model = selectView(this.model, key);
            // 前の対象に属する一覧と未完了の応答を破棄
            this.resetMembers();
            // ユーザー一覧の起点を選択したロールへ切り替える。
            this.memberTarget =
                this.graph.nodes[key].kind === 'ROLE' ||
                (this.mode === 'MANAGER' && this.graph.nodes[key].kind === 'USER')
                    ? this.graph.nodes[key]
                    : null;
            // 権限不足をユーザーなしと誤認させない。
            this.memberError = this.membersEnabled
                ? ''
                : 'ユーザー一覧を参照する権限が必要です。システム管理者にお問い合わせください。';
            // ユーザー参照が可能な場合だけ所属一覧を照会する。
            if (this.memberTarget && this.membersEnabled)
                // 選択中のロールのメンバーを先頭から取得
                this.loadMemberPage(0, 0);
        } catch (boundaryError) {
            // 組織図カードの選択で発生したエラーを記録
            this.reportClientError(boundaryError, 'handleSelect', 'ui-event');
        }
    }
    /**
     * メンバー一覧の初期化
     */
    resetMembers() {
        // 古い応答の適用と読み込み状態の書き戻しを止める。
        this._memberToken = null;
        // 次の要求が始まるまでは読み込み状態を解除
        this.memberLoading = false;
        // 前の対象に対するページ操作を止める。
        this.memberTarget = null;
        // 別の対象のメンバーを表示し続けない。
        this.memberRows = [];
        // 以前の対象の未表示メンバーを破棄
        this.remainingMembers = [];
        // 追加表示の処理状態を解除
        this.addingMembers = false;
        // 列の参照権限は次の応答で確定
        this.memberColumns = [];
        // 前の対象の取得失敗を引き継がない。
        this.memberError = '';
        // 条件が異なる標準カーソルを再利用しない。
        this.memberPaginationCursor = null;
        // 新しい結果集合は必ず先頭から取得
        this.memberPositions = [0];
        // ページ番号も先頭へ戻す。
        this.memberIndex = 0;
        // 前の対象の次ページ位置を破棄
        this.memberNextIndex = 0;
        // 件数は次の応答で確定
        this.memberTotalCount = null;
        // 前の一覧の上限案内を残さない。
        this.memberNotice = '';
    }
    /**
     * メンバー一覧のページ取得
     */
    async loadMemberPage(startIndex, index) {
        // 対象ロールがない操作や重複クリックを送らない。
        if (!this.memberTarget || this.memberLoading)
            // 対象未選択時と取得中の重複照会を抑止
            return;
        // ページ取得中に別のロールへ切り替わる場合へ備える。
        const role = this.memberTarget;
        // 要求単位で読み込み中の状態を識別
        const token = Symbol('members');
        // 最新のページ取得を記録
        this._memberToken = token;
        // 取得中は前後ページの操作を止める。
        this.memberLoading = true;
        // メンバー再取得時は一覧に関する診断のみ解除
        if (['loadMemberPage', 'showMoreMembers'].includes(this.clientError?.operation)) {
            this.clientError = undefined;
        }
        // 再試行時に前の失敗を消す。
        this.memberError = '';
        // 再取得中に旧権限の項目を表示しない。
        this.memberRows = [];
        // 選択変更前のメンバーを破棄
        this.remainingMembers = [];
        // 新しい対象での追加表示を許可
        this.addingMembers = false;
        // 応答で列権限を再確定
        this.memberColumns = [];
        // 失敗や読み込み中に前の上限案内を残さない。
        this.memberNotice = '';
        // 失敗した場合も現在の要求だけを終了
        let response;
        // 取得とナビゲーション生成の失敗を同じ一覧内で扱う。
        try {
            // サーバーはロールと利用者権限を毎回確認
            response = await this.request('members', getPage, {
                requestId: this.requestId(),
                mode: this.mode,
                scope: this.mode === 'ROLE' ? 'ROLE_MEMBERS' : 'MANAGER_MEMBERS',
                parentId: role.recordId,
                includeInactive: this.includeInactive,
                paginationCursor: this.memberPaginationCursor,
                startIndex
            });
            // 別ロールや旧ページの応答を一覧へ混ぜない。
            if (this._memberToken !== token || this.memberTarget?.key !== role.key)
                // 選択し直す前のロールの応答を破棄
                return;
            // 失敗をゼロ件として表示しない。
            if (!response)
                // 取得結果がない場合は既存表示を維持
                return;
            // 可視確認済みのIDだけから標準URLを生成
            const initial = response.nodes.slice(0, 50);
            // 初期表示するメンバーのリンクを生成
            const urls = await this.createMemberUrls(initial);
            // URL生成中のロール変更や画面終了後の応答を適用しない。
            if (this._memberToken !== token || this.memberTarget?.key !== role.key || this._disposed)
                // 離脱後や別ロールの選択後に一覧を変更しない
                return;
            // サーバーが許可した列だけを表示
            this.memberColumns = memberColumns(response.memberColumns, response.memberColumnLabels);
            // 一覧は追加でなく一ページ分へ置換する。
            this.remainingMembers = response.nodes.slice(50);
            // リンク付きのメンバー行を表示
            this.memberRows = memberView(initial, urls);
            // 成功してからページ位置を進める。
            this.memberIndex = index;
            // 戻る操作には各ページの開始位置だけを保存
            this.memberPositions = [...this.memberPositions.slice(0, index), startIndex];
            // 初回応答の標準カーソルを前後ページで共有
            this.memberPaginationCursor = response.paginationCursor;
            // 構造取得後の人数変更も一覧の結果集合に合わせる。
            this.memberTotalCount = response.memberTotalCount;
            // 取得上限の案内は成功した応答だけから反映
            this.memberNotice = response.memberNotice || '';
            // 続きがある場合だけ次へ操作を可能にする。
            this.memberNextIndex = response.hasMore ? response.nextIndex : 0;
        } catch (error) {
            // 旧ロールの失敗を新しい一覧へ表示しない。
            if (this._memberToken === token && !this._disposed) {
                // メンバー一覧のページ取得で発生したエラーを記録
                this.reportClientError(error, 'loadMemberPage', 'processing');
                // 生のナビゲーションエラーを公開しない。
                this.memberError = getApexMessage(
                    error,
                    response
                        ? 'メンバーのリンクを生成できませんでした。対象を選択し直してください。'
                        : '所属ユーザーを取得できませんでした。通信状態を確認してから、もう一度お試しください。'
                );
                // 前のページ境界を再利用しない。
                this.memberNextIndex = 0;
            }
        } finally {
            // 旧応答から新しい取得中表示を解除しない。
            if (this._memberToken === token)
                // 取得完了後にメンバーの操作を再開
                this.memberLoading = false;
        }
    }
    /**
     * メンバー一覧の追加表示
     */
    async showMoreMembers() {
        // 取得中や残りがない場合は追加を省略
        if (this.addingMembers || !this.remainingMembers.length || this.memberLoading)
            // 追加できるメンバーが確定するまで操作を保留
            return;
        // 追加開始時の選択対象を記録
        const token = this._memberToken;
        // 行の重複追加を防止
        this.addingMembers = true;
        // 追加表示に必要なリンクの生成失敗を処理
        try {
            // 表示直前の行だけリンクを生成
            const nodes = this.remainingMembers.slice(0, 50);
            // 追加分のユーザーリンクだけを生成
            const urls = await this.createMemberUrls(nodes);
            // 選択変更前や離脱後の応答を無視
            if (this._memberToken !== token || this._disposed)
                // 古い取得結果をメンバーに追加しない
                return;
            // 表示済みのメンバーを残りから除外
            this.remainingMembers = this.remainingMembers.slice(nodes.length);
            // 現在の一覧の末尾に追加分を連結
            this.memberRows = [...this.memberRows, ...memberView(nodes, urls)];
        } catch (error) {
            // 選択中のメンバーだけにエラーを反映
            if (this._memberToken === token && !this._disposed) {
                // 追加したメンバーの表示失敗を診断欄に記録
                this.reportClientError(error, 'showMoreMembers', 'processing');
                // リンク生成の再試行方法を案内
                this.memberError = 'メンバーのリンクを生成できませんでした。対象を選択し直してください。';
            }
        } finally {
            // 同じ対象の場合だけ操作制限を解除
            if (this._memberToken === token)
                // 次のメンバー追加を許可
                this.addingMembers = false;
        }
    }
    /**
     * メンバーのプロフィール URL 生成
     */
    async createMemberUrls(nodes) {
        // 重複する関連先は同じURLを共有
        const entries = await Promise.all(
            memberProfileIds(nodes).map(async (id) => {
                // URLの生成は標準のナビゲーションAPIへ委ねる。
                const url = await this[NavigationMixin.GenerateUrl](userProfileReference(id));
                // 行ごとの対応を保持して返却する。
                return [id, url];
            })
        );
        // 生成結果は現在のページだけで利用し永続保存しない。
        return Object.fromEntries(entries);
    }
    /**
     * メンバー一覧のページ移動
     */
    handleMemberPage(event) {
        // メンバー一覧のページ移動中の例外を捕捉
        try {
            // 固定された方向だけを受け付ける。
            const next = event.currentTarget.dataset.direction === 'next';
            // 取得前の画面番号は変更しない。
            const index = this.memberIndex + (next ? 1 : -1);
            // 初回より前や続きなしの操作を送らない。
            if (index < 0 || (next && !this.memberNextIndex))
                // 一覧の先頭と末尾を越える移動を防止
                return;
            // 戻る際も一覧情報を再取得
            this.loadMemberPage(next ? this.memberNextIndex : this.memberPositions[index], index);
        } catch (boundaryError) {
            // メンバー一覧のページ移動で発生したエラーを記録
            this.reportClientError(boundaryError, 'handleMemberPage', 'ui-event');
        }
    }
    /**
     * 所属ロールへの移動可否
     */
    get canCenterMemberRole() {
        // 上司モードへロール専用操作を持ち込まない。
        return this.mode === 'ROLE' && this.memberTarget?.kind === 'ROLE';
    }
    /**
     * 所属ロールへの移動ボタンの無効判定
     */
    get centerMemberRoleDisabled() {
        // 組織図の起点とメンバー一覧の対象を照合
        return this.busy || this.rootTarget?.targetId === this.memberTarget?.recordId;
    }
    /**
     * 所属ロールを起点とする表示
     */
    handleCenterMemberRole() {
        // 画面操作の失敗を組織図全体へ伝播させない。
        try {
            // 無効な対象や取得中の操作を受け付けない。
            if (!this.canCenterMemberRole || this.centerMemberRoleDisabled)
                // 移動できない場合は現在の表示位置を維持
                return;
            // 現在表示できるロールだけを候補形式へ変換
            this.candidateTarget = lookupCandidate(this.graph.nodes[this.memberTarget.key]);
            // ロール名の入力表示と表示起点を同期
            this.term = this.candidateTarget.label;
            // 可視性確認と構造の再取得は通常選択の処理を共用する。
            this.applyTargetSelection();
        } catch (error) {
            // 入力値を含めず操作箇所を報告する。
            this.reportClientError(error, 'handleCenterMemberRole', 'ui-event');
        }
    }
    /**
     * 選択中のメンバー一覧の見出し
     */
    get memberTargetLabel() {
        // ロール名は維持し、上司の場合だけ役職を補足する。
        return memberSelectionLabel(this.memberTarget, this.mode);
    }
    /**
     * メンバー一覧のページ切り替え表示
     */
    get showMemberPagination() {
        // 標準カーソルが示す位置と取得済みのページ位置を使う。
        return this.memberRows.length > 0 || this.memberIndex > 0 || Boolean(this.memberNextIndex);
    }
    /**
     * 前ページの有無
     */
    get hasPreviousMembers() {
        // メンバーの前ページの有無を判定
        return this.memberIndex > 0;
    }
    /**
     * メンバーの前ページへの移動可否
     */
    get memberPreviousDisabled() {
        // 最初のページより前へ移動させない。
        return this.memberLoading || Boolean(this.memberError) || this.memberIndex === 0;
    }
    /**
     * メンバーの次ページへの移動可否
     */
    get memberNextDisabled() {
        // 件数の集計なしで継続値から判定
        return this.memberLoading || Boolean(this.memberError) || !this.memberNextIndex;
    }
    /**
     * メンバー一覧の開始行番号
     */
    get memberRowNumberOffset() {
        // 前後移動でも同じ行へ同じ通し番号を付ける。
        return this.memberPositions[this.memberIndex] ?? 0;
    }
    /**
     * メンバー一覧のページ表示
     */
    get memberPageLabel() {
        // 一覧の応答件数を使い、構造の取得時点との差を持ち込まない。
        return memberPageLabel(this.memberIndex, this.memberTotalCount, Boolean(this.memberNextIndex));
    }
    /**
     * 検索候補の初期化
     */
    resetLookup() {
        // 未送信のデバウンスを破棄
        clearTimeout(this._searchTimer);
        // 待機中・送信済みの旧候補を表示へ反映させない。
        this._lookupToken = null;
        // 同じ世代で入力だけ変わる場合も旧要求を無効にする。
        this._sequences.set('lookup', (this._sequences.get('lookup') || 0) + 1);
        // 古い入力の結果を次の候補操作へ持ち越さない。
        this.results = [];
        // 上限案内と空結果表示を未検索へ戻す。
        this.lookupHasMore = false;
        // 次の応答が届くまで候補なしと確定しない。
        this.searched = false;
        // 取り消した要求の読み込み状態を終了
        this.searching = false;
    }
    /**
     * 検索語の変更
     */
    handleSearchChange(event) {
        // 検索語の変更中の例外を捕捉
        try {
            // 未確定の入力を適用済みの起点から分離する。
            this.term = event.detail.value;
            // 手入力した名称だけでは起点として扱わない。
            this.candidateTarget = null;
            // 入力変更後に旧起点の階層から選択させない。
            this.roleHierarchy = null;
            // 空欄への変更は表示条件の初期化と一緒に候補を取り消す。
            if (!this.term.trim()) {
                // 未選択の全体表示へ既存の切り替え経路で戻す。
                this.applyTargetSelection();
                // 解除した入力を検索語として再利用しない。
                return;
            }
            // 同じ表示範囲でも旧入力に属する要求と結果を破棄
            this.resetLookup();
            // 入力が確定するまで候補検索をまとめる。
            // eslint-disable-next-line @lwc/lwc/no-async-operation -- 入力確定を300ms待ち、入力変更・破棄時に解除する
            this._searchTimer = setTimeout(() => this.lookupTargets(), 300);
        } catch (boundaryError) {
            // 検索語の変更で発生したエラーを記録
            this.reportClientError(boundaryError, 'handleSearchChange', 'ui-event');
        }
    }
    /**
     * 検索候補の展開
     */
    handleLookupOpen(event) {
        // 検索候補の展開中の例外を捕捉
        try {
            // 選択解除時のデバウンスとフォーカス要求を重複させない。
            clearTimeout(this._searchTimer);
            // 同じ候補を取得中は二重送信しない。
            if (!this.searching)
                // 一覧表示は空の検索語、手入力は前後の空白を除いて照会
                this.lookupTargets(event.detail?.browse ? '' : this.term.trim());
        } catch (boundaryError) {
            // 検索候補の展開で発生したエラーを記録
            this.reportClientError(boundaryError, 'handleLookupOpen', 'ui-event');
        }
    }
    /**
     * 表示起点の検索
     */
    async lookupTargets(searchTerm = this.term) {
        // 前後空白を検索条件から除く。
        const term = searchTerm.trim();
        // 過長な名称と権限未確認の要求を送らない。
        if (
            term.length > 80 ||
            !(this.mode === 'ROLE' ? this.capabilities?.roleModeEnabled : this.capabilities?.managerModeEnabled)
        )
            // 不正な条件では候補要求を発行しない。
            return;
        // 旧世代の応答を表示しないため記録
        const generation = this._generation;
        // 同じ入力で再度開いた場合も一つの探索だけを有効にする。
        const token = Symbol('lookup');
        // 最新の論理要求を記録
        this._lookupToken = token;
        // 候補要求全体の間は読み込み中と通知
        this.searching = true;
        // 階層取得の失敗は候補の再検索で消さない
        if (this._errorSource === 'lookup') {
            this.error = '';
            this._errorSource = '';
        }
        if (this.clientError?.operation === 'lookupTargets') {
            this.clientError = undefined;
        }
        // 中断や失敗でも最新要求だけが読み込み表示を解除
        try {
            // 空欄は最上位だけ、入力時は全階層の名称候補を一回で取得
            await this.loadLookupCandidates({ term, generation, token });
        } catch (error) {
            // 最新の入力に属する検索失敗だけを処理
            if (generation === this._generation && this._lookupToken === token && !this._disposed) {
                // 表示起点の検索で発生したエラーを記録
                this.reportClientError(error, 'lookupTargets', 'processing');
                // 候補照会の復旧操作を利用者へ案内する。
                this.showRequestError(error, 'lookup');
                // 失敗した候補を選択できない状態へ戻す。
                this.resetLookup();
            }
        } finally {
            // 古い探索で新しい要求のスピナーを解除しない。
            if (this._lookupToken === token)
                // 候補の取得完了後に検索操作を再開
                this.searching = false;
        }
    }
    /**
     * 検索候補の取得
     */
    async loadLookupCandidates(state) {
        // 一つの論理要求の条件を引き継ぐ。
        const { term, generation, token } = state;
        // 未入力の上司候補は現在の権限・有効条件で取得済みの構造を使う。
        if (this.mode === 'MANAGER' && !term) {
            // 読み込み中を候補なしと確定せず、全ページの取得完了を待つ。
            await this._initialization;
            // 待機中に変更・解除された条件や失敗した構造の候補を公開しない。
            if (
                generation !== this._generation ||
                this._lookupToken !== token ||
                this._disposed ||
                !this._managerBrowse
            )
                // 待機中に変わった条件へ古い候補を反映しない。
                return;
            // 上位からの候補を追加の通信なしで表示
            this.results = this._managerBrowse.results;
            // 続きは氏名による絞り込みを促す。
            this.lookupHasMore = this._managerBrowse.hasMore;
            // 空集合も取得済みの候補として扱う。
            this.searched = true;
            // 取得済みの上司構造を使い、重複照会を発行しない。
            return;
        }
        // ロールの空欄候補と氏名の前方一致はサーバーで検索
        const response = await this.request(
            'lookup',
            this.mode === 'ROLE' ? searchRoles : searchManagers,
            this.mode === 'ROLE'
                ? { requestId: this.requestId(), term, developerName: '' }
                : { requestId: this.requestId(), term, activityFilter: this.includeInactive ? 'ALL' : 'ACTIVE' }
        );
        // 入力変更・モード変更・後続要求後の結果を使用しない。
        if (generation !== this._generation || this._lookupToken !== token || !response)
            // 新しい候補を古い検索結果で置き換えない
            return;
        // 復旧した候補検索の失敗表示だけを解除
        this.accepted(response, 'lookup');
        // 空欄時の子階層探索を行わず、一回の応答をそのまま候補にする。
        this.results = response.nodes.map(lookupCandidate);
        // 候補が上限を超えた場合は名前の入力を促す。
        this.lookupHasMore = response.hasMore;
        // 空候補も取得完了として区別
        this.searched = true;
    }
    /**
     * 表示起点の選択
     */
    handleTargetPick(event) {
        // 表示起点の選択中の例外を捕捉
        try {
            // 可視な候補以外のIDを受け付けない。
            const target = this.results.find((item) => item.targetId === event.detail.targetId);
            // 古い候補の操作を捨てる。
            if (!target)
                // 移動先がなければ現在の表示を維持
                return;
            // 選択したIDと名称を保持
            this.candidateTarget = target;
            // 確定した名称を入力へ表示
            this.term = target.label;
            // 選択された値をそのまま表示範囲へ適用
            this.applyTargetSelection();
        } catch (boundaryError) {
            // 表示起点の選択で発生したエラーを記録
            this.reportClientError(boundaryError, 'handleTargetPick', 'ui-event');
        }
    }
    /**
     * 選択した起点の反映
     */
    applyTargetSelection() {
        // 表示条件として適用する起点を確定
        this.rootTarget = this.candidateTarget;
        // 初期設定へ戻さず明示選択を維持
        this._rootInitialized = true;

        // 古い描画と応答を破棄して再取得
        this.initialize();
    }
    /**
     * 階層一覧の開閉
     */
    async handleHierarchyToggle(event) {
        // 表示や選択の失敗を組織図全体へ伝播させない。
        const generation = this._generation;
        // 閉じるまで同じ表示条件の選択として扱う。
        try {
            // 未選択・取得中・二重起動ではモーダルを開かない。
            if (this.hierarchyDisabled || this.roleHierarchy)
                // 利用不可または取得済みの階層は再照会しない
                return;
            // 現在参照できる直下ロールだけを一覧へ渡す。
            this.roleHierarchy = roleHierarchyView(
                this._roleHierarchyNodes,
                this.candidateTarget.targetId,
                event.currentTarget.dataset.hierarchyDirection || 'children'
            );
            // 選択名を件名にし、標準のフォーカス・閉じる操作を利用する。
            const key = await OrgExplorerHierarchyModal.open({
                size: 'small',
                label: this.roleHierarchy.rootLabel,
                hierarchy: this.roleHierarchy
            });
            // キャンセル結果では表示対象を変更しない。
            if (key && generation === this._generation)
                // 選んだ階層を新しい表示対象に反映
                this.handleHierarchySelect(key);
        } catch (error) {
            // 入力値を含めず操作箇所を報告する。
            if (generation === this._generation)
                // 階層切り替えの失敗箇所を記録
                this.reportClientError(error, 'handleHierarchyToggle', 'ui-event');
        } finally {
            // モーダル終了後に次の起動を許可
            if (generation === this._generation)
                // 閉じた階層の選択状態を破棄
                this.roleHierarchy = null;
        }
    }
    /**
     * 階層一覧からの選択
     */
    handleHierarchySelect(key) {
        // 画面イベントの失敗を組織図全体へ伝播させない。
        try {
            // 読み込み中の旧候補を選択させない。
            if (this.hierarchyDisabled)
                // 階層を操作できる状態になるまで待機
                return;
            // 任意のキーをイベントから追加しない。
            if (!this.roleHierarchy?.children.some((child) => child.key === key))
                // 表示中の子ロール以外への移動を拒否
                return;
            // 既存のルックアップと同じ選択値の形式へ変換
            this.candidateTarget = lookupCandidate(this._roleHierarchyNodes[key]);
            // 選択名と組織図の起点を同時に切り替える。
            this.term = this.candidateTarget.label;
            // 通常の選択と同じ可視性確認・構造再取得を使用
            this.applyTargetSelection();
        } catch (error) {
            // 入力値を含めず操作箇所を報告する。
            this.reportClientError(error, 'handleHierarchySelect', 'ui-event');
        }
    }
    /**
     * 階層一覧の利用可否
     */
    get hierarchyDisabled() {
        // 選択済みでも取得中や非表示のロールは操作させない。
        return (
            this.mode !== 'ROLE' ||
            this.busy ||
            !this.candidateTarget?.targetId ||
            !this.graph.nodes[`ROLE:${this.candidateTarget.targetId}`]
        );
    }
    /**
     * 階層モードの切り替え
     */
    handleMode(event) {
        // 階層モードの切り替え中の例外を捕捉
        try {
            // 固定された二つのモードだけを受け付ける。
            const mode = event.currentTarget.dataset.mode;
            // 選択済みのモードへ重複照会しない。
            if (mode === this.mode || !['ROLE', 'MANAGER'].includes(mode))
                // 未対応の表示方法や同一表示への切り替えを省略
                return;
            // 現在の選択をモードごとに退避する。
            this._modeSelections[this.mode] = {
                rootTarget: this.rootTarget,
                candidateTarget: this.candidateTarget,
                term: this.term,
                initialized: this._rootInitialized
            };
            // 新しいモードの初期値はログインユーザーに固定しない。
            const saved = this._modeSelections[mode];
            // 全体の表示条件を切り替える。
            this.mode = mode;
            // 前モードの候補を起点として使用しない。
            this.rootTarget = saved?.rootTarget || null;
            // 選択済みのルックアップ表示を復元
            this.candidateTarget = saved?.candidateTarget || null;
            // 名称入力もモードごとに維持
            this.term = saved?.term || '';
            // 上司階層には初期ロールの解決処理を適用しない。
            this._rootInitialized = mode === 'MANAGER' || Boolean(saved?.initialized);
            // 取得と描画を新しい世代で開始
            this.initialize();
        } catch (boundaryError) {
            // 階層モードの切り替えで発生したエラーを記録
            this.reportClientError(boundaryError, 'handleMode', 'ui-event');
        }
    }
    /**
     * メンバー一覧の表示可否
     */
    get membersEnabled() {
        // 上司階層にはロール所属の参照権限を要求しない。
        return this.mode === 'ROLE' ? this.capabilities?.roleMembersEnabled : this.capabilities?.managerModeEnabled;
    }
    /**
     * メンバー一覧の見出し
     */
    get memberListLabel() {
        // 両モードで共通の一覧名称を使う。
        return 'メンバー';
    }
    /**
     * メンバー一覧のページ操作ラベル
     */
    get memberPagingLabel() {
        // 一覧の対象名称を共用する。
        return `${this.memberListLabel}のページ操作`;
    }
    /**
     * 検索欄の見出し
     */
    get lookupSectionLabel() {
        // ロール選択と上司選択を混同させない。
        return this.mode === 'ROLE' ? '表示ロールを指定' : '表示上司を指定';
    }
    /**
     * 上司階層の選択状態
     */
    get managerSelected() {
        // 取得モードとボタン表示を一致させる。
        return this.mode === 'MANAGER';
    }
    /**
     * 上司階層ボタンの CSS クラス
     */
    get managerButtonClass() {
        // 権限による無効化はbuttonのdisabled属性へ委ねる。
        return this.managerSelected ? 'slds-button slds-button_brand' : 'slds-button slds-button_neutral';
    }
    /**
     * 上司階層への切り替え可否
     */
    get managerDisabled() {
        // ロールの参照権限とは独立して評価する。
        return !this.capabilities?.managerModeEnabled;
    }
    /**
     * メンバーのいるカードの背景色を切り替える。
     */
    handleHighlight(event) {
        // 人数や選択状態は維持し、キャンバス内の配色だけを更新する。
        this.highlight = event.target.checked;
    }
    /**
     * 無効ユーザーの表示切り替え
     */
    handleInactive(event) {
        // 無効ユーザーの表示切り替え中の例外を捕捉
        try {
            // 標準トグルの選択状態を表示条件へ反映
            this.includeInactive = event.target.checked;
            // 同じ起点で構造と所属一覧を再取得可能にする。
            this.initialize();
        } catch (boundaryError) {
            // 無効ユーザーの表示切り替えで発生したエラーを記録
            this.reportClientError(boundaryError, 'handleInactive', 'ui-event');
        }
    }
    /**
     * 表示領域の変更
     */
    handleViewport(event) {
        // 表示領域の変更中の例外を捕捉
        try {
            // DOM操作をLogicへ渡さない。
            const canvas = this.template.querySelector('c-org-explorer-canvas');
            // 描画されてから操作する。
            if (!canvas)
                // 描画先が用意されるまで更新を保留
                return;
            // 固定された操作だけを受け付ける。
            const action = event.currentTarget.dataset.action;
            // 中央を保って倍率を上げる。
            if (action === 'in')
                // 図の倍率を一段階上げる
                canvas.adjustZoom(0.15);
            // 中央を保って倍率を下げる。
            else if (action === 'out')
                // 図の倍率を一段階下げる
                canvas.adjustZoom(-0.15);
            // 可視集合全体を表示枠へ収める。
            else if (action === 'fit')
                // 全体が表示領域に収まる倍率に調整
                canvas.fit();
            // 最上位ロールを上部中央へ配置して等倍へ戻す。
            else if (action === 'reset')
                // 図を標準の拡大率へ戻す
                canvas.resetZoom();
        } catch (boundaryError) {
            // 表示領域の変更で発生したエラーを記録
            this.reportClientError(boundaryError, 'handleViewport', 'ui-event');
        }
    }
    /**
     * 組織情報の取得状態
     */
    get busy() {
        // 保留中の操作でも画面を全面ロックしない。
        return this._active > 0 || this._structureToken !== null;
    }
    /**
     * ロール階層の選択状態
     */
    get roleSelected() {
        // ロール構造を上司関係と混同しない。
        return this.mode === 'ROLE';
    }
    /**
     * ロール階層ボタンの CSS クラス
     */
    get roleButtonClass() {
        // 選択中のモードをaria-pressedと同じ条件で強調する。
        return this.roleSelected ? 'slds-button slds-button_brand' : 'slds-button slds-button_neutral';
    }
    /**
     * ロール階層への切り替え可否
     */
    get roleDisabled() {
        // User参照だけではロールモードを有効化しない。
        return !this.capabilities?.roleModeEnabled;
    }
    /**
     * 組織図の描画エラー通知
     */
    handleCanvasError(event) {
        // DOMイベントの内容をそのまま記録せず、固定処理名で再構成
        try {
            // 位置情報は共通処理で再抽出して本文やURLの混入を防ぐ
            const error = { name: event.detail?.errorType, stack: `Error\n${(event.detail?.frames || []).join('\n')}` };
            // 子の処理名は既知の操作だけを受け付け、値や本文を混入させない
            const locations = {
                'orgExplorerCanvas.js / renderedCallback / model-validation': ['描画データの検証', 'model-validation'],
                'orgExplorerCanvas.js / handlePointerDown / pointer-capture': ['ドラッグ開始', 'pointer-capture'],
                'orgExplorerCanvas.js / handlePointerDown / pointer-event': ['ドラッグ開始', 'pointer-event'],
                'orgExplorerCanvas.js / handlePointerMove / animation-request': ['移動描画の予約', 'animation-request'],
                'orgExplorerCanvas.js / handlePointerMove / animation-frame': ['移動描画', 'animation-frame'],
                'orgExplorerCanvas.js / handlePointerMove / pointer-event': ['ドラッグ移動', 'pointer-event'],
                'orgExplorerCanvas.js / cancelPendingFrame / animation-cancel': ['移動描画の取消', 'animation-cancel'],
                'orgExplorerCanvas.js / handlePointerLeave / pointer-capture': ['ドラッグ終了', 'pointer-capture'],
                'orgExplorerCanvas.js / handleWheel / pointer-event': ['ホイール拡大・縮小', 'pointer-event']
            };
            // 旧版の子部品は従来の非同期描画エラーとして扱う
            const [operation, phase] = locations[event.detail?.location] || [
                'orgExplorerCanvas.handlePointerMove',
                'animation-frame'
            ];
            // 圧縮後の行番号ではなく失敗した操作を特定できるよう表示
            const code = new Set(['ORG-JS-DOM-TARGET', 'ORG-JS-MODEL', 'ORG-JS-UNEXPECTED']).has(event.detail?.code)
                ? event.detail.code
                : 'ORG-JS-UNEXPECTED';
            // 子から渡された自由文ではなく固定コードの理由だけを表示
            this.reportClientError(error, operation, phase, code);
        } catch (boundaryError) {
            // 不正な通知形式も画面内で捕捉
            this.reportClientError(boundaryError, 'handleCanvasError', 'child-component');
        }
    }

    /** 画面内の処理中表示 */
    get showSpinner() {
        // 同時に動いている処理がすべて終了したら非表示にする。
        return this.busy || this.searching || this.memberLoading;
    }
}
