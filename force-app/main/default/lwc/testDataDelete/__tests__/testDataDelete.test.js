import { createElement } from 'lwc';
import TestDataDelete from 'c/testDataDelete';
import LightningConfirm from 'lightning/confirm';
import getView from '@salesforce/apex/TestDataDeleteController.getView';
import getRemaining from '@salesforce/apex/TestDataDeleteController.getRemaining';
import startRun from '@salesforce/apex/TestDataDeleteController.startRun';

jest.mock('@salesforce/apex/TestDataDeleteController.getView', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TestDataDeleteController.getRemaining', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TestDataDeleteController.startRun', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('lightning/confirm', () => ({ __esModule: true, default: { open: jest.fn() } }), { virtual: true });

const initial = {
    objectNames: ['Contact', 'Account'],
    labels: { Contact: '取引先責任者', Account: '取引先' },
    unavailableObjects: [],
    executionState: 'IDLE',
    jobs: [],
    errorMessage: ''
};
/**
 * 非同期処理と画面の更新を待つ
 */
async function flush() {
    await Promise.resolve();
    await Promise.resolve();
    await Promise.resolve();
    await Promise.resolve();
    await Promise.resolve();
    await Promise.resolve();
    await Promise.resolve();
    await Promise.resolve();
}
/**
 * 画面のボタンを取得する
 */
const buttons = (element) => element.shadowRoot.querySelectorAll('lightning-button');
/**
 * コンポーネントを画面に追加して初期表示を待つ
 */
async function mount() {
    const element = createElement('c-test-data-delete', { is: TestDataDelete });
    document.body.appendChild(element);
    await flush();
    return element;
}

describe('削除の確認と受付', () => {
    beforeEach(() => {
        getView.mockResolvedValue(initial);
        getRemaining.mockImplementation(({ objectName }) =>
            Promise.resolve({ objectName, remaining: 1, errorMessage: '' })
        );
        LightningConfirm.open.mockResolvedValue(true);
        startRun.mockResolvedValue({ ...initial, jobId: 'new-job', executionState: 'RUNNING' });
    });
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.resetAllMocks();
    });
    it('残件数の確認中に削除が終了したら終了後の件数で再実行を判定する', async () => {
        const element = await mount();
        buttons(element)[0].click();
        await flush();
        const completed = { ...initial, jobs: [{ Id: 'new-job', Status: 'Completed' }] };
        getView.mockResolvedValueOnce({ ...completed, executionState: 'RUNNING' }).mockResolvedValue(completed);
        getRemaining
            .mockResolvedValueOnce({ objectName: 'Contact', remaining: 0 })
            .mockResolvedValueOnce({ objectName: 'Account', remaining: 1 })
            .mockImplementation(async ({ objectName }) => ({ objectName, remaining: 0 }));
        buttons(element)[1].click();
        await flush();
        await flush();
        expect(element.shadowRoot.textContent).toContain('対象レコードなし（残件数確認済み）');
        expect(buttons(element)[0].disabled).toBe(true);
        expect(startRun).toHaveBeenCalledTimes(1);
    });

    it('終了後の残件数を取得できなければ処理中の件数で再実行を許可しない', async () => {
        getView.mockResolvedValueOnce({ ...initial, executionState: 'RUNNING' });
        getRemaining
            .mockResolvedValueOnce({ objectName: 'Contact', remaining: 0 })
            .mockResolvedValueOnce({ objectName: 'Account', remaining: 1 })
            .mockRejectedValueOnce(new Error('再照会失敗'));
        const element = await mount();
        await flush();
        expect(element.shadowRoot.textContent).toContain('状態を取得できませんでした');
        expect(buttons(element)[0].disabled).toBe(true);
    });

    it('再接続前の確認が成立しても送信せず、新しい確認のロックを維持する', async () => {
        let finishOld;
        let finishNew;
        LightningConfirm.open
            .mockImplementationOnce(
                () =>
                    new Promise((resolve) => {
                        finishOld = resolve;
                    })
            )
            .mockImplementationOnce(
                () =>
                    new Promise((resolve) => {
                        finishNew = resolve;
                    })
            );
        const element = await mount();
        buttons(element)[0].click();
        element.remove();
        document.body.appendChild(element);
        await flush();
        buttons(element)[0].click();
        finishOld(true);
        await flush();
        expect(startRun).not.toHaveBeenCalled();
        expect(buttons(element)[0].disabled).toBe(true);
        finishNew(false);
        await flush();
        expect(buttons(element)[0].disabled).toBe(false);
    });

    it('送信後の再接続では受付結果を待ち、削除を二重に開始しない', async () => {
        let finish;
        LightningConfirm.open.mockResolvedValueOnce(true);
        startRun.mockImplementationOnce(
            () =>
                new Promise((resolve) => {
                    finish = resolve;
                })
        );
        const element = await mount();
        buttons(element)[0].click();
        await flush();
        element.remove();
        document.body.appendChild(element);
        await flush();
        expect(buttons(element)[0].disabled).toBe(true);
        buttons(element)[0].click();
        finish({ ...initial, jobId: 'accepted', executionState: 'RUNNING' });
        await flush();
        expect(startRun).toHaveBeenCalledTimes(1);
        expect(buttons(element)[0].disabled).toBe(true);
    });

    it('順序・残件数を表示しアクセシビリティを満たす', async () => {
        const element = await mount();
        const table = element.shadowRoot.querySelector('lightning-datatable');
        expect(table.data).toHaveLength(2);
        expect(table.columns.map((column) => column.fieldName)).toEqual(['order', 'label', 'name', 'remaining']);
        expect(table.columns.every((column) => !column.wrapText && !column.hideDefaultActions)).toBe(true);
        expect(buttons(element)[0].disabled).toBe(false);
        expect(startRun).not.toHaveBeenCalled();
        await expect(element).toBeAccessible();
    });
    it('権限がなければ件数を照会しない', async () => {
        getView.mockResolvedValue({
            ...initial,
            errorMessage: '「すべてのデータの編集」権限が必要です。システム管理者にお問い合わせください。'
        });
        const element = await mount();
        expect(buttons(element)[0].disabled).toBe(true);
        expect(getRemaining).not.toHaveBeenCalled();
        expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])').textContent).toContain(
            '権限'
        );
    });
    it('確認をキャンセルすると起動しない', async () => {
        LightningConfirm.open.mockResolvedValue(false);
        const element = await mount();
        buttons(element)[0].click();
        await flush();
        expect(startRun).not.toHaveBeenCalled();
        expect(buttons(element)[0].disabled).toBe(false);
    });
    it('受付後は二重起動せず同じジョブを照会する', async () => {
        const element = await mount();
        buttons(element)[0].click();
        buttons(element)[0].click();
        await flush();
        expect(startRun).toHaveBeenCalledTimes(1);
        expect(startRun).toHaveBeenCalledWith({ confirmation: 'DELETE_ALL' });
        expect(buttons(element)[0].disabled).toBe(true);
        buttons(element)[1].click();
        await flush();
        expect(getView).toHaveBeenLastCalledWith({ jobId: 'new-job' });
    });
    it('残件数の取得失敗では古い結果から開始できない', async () => {
        const element = await mount();
        getRemaining.mockRejectedValue(new Error('internal'));
        buttons(element)[1].click();
        await flush();
        expect(buttons(element)[0].disabled).toBe(true);
        expect(element.shadowRoot.textContent).not.toContain('internal');
    });
    it('受付の応答欠落を過去の完了結果で解消しない', async () => {
        const element = await mount();
        startRun.mockRejectedValue(new Error('lost response'));
        buttons(element)[0].click();
        await flush();
        expect(element.shadowRoot.textContent).toContain('受付不明');
        const guidance = '設定のApexジョブで実行状況を確認してから、画面を開き直してください。';
        expect(element.shadowRoot.textContent).toContain(guidance);
        buttons(element)[1].click();
        await flush();
        expect(element.shadowRoot.textContent).toContain(guidance);
        expect(buttons(element)[0].disabled).toBe(true);
        getView.mockRejectedValueOnce(new Error('offline'));
        buttons(element)[1].click();
        await flush();
        expect(element.shadowRoot.textContent).toContain('状態を取得できませんでした');
        expect(element.shadowRoot.textContent).toContain(guidance);
        buttons(element)[1].click();
        await flush();
        expect(buttons(element)[0].disabled).toBe(true);
        expect(startRun).toHaveBeenCalledTimes(1);
    });
    it('後続の権限拒否で件数確認を中止する', async () => {
        getRemaining.mockResolvedValue({ errorMessage: '権限が変更されました。' });
        const element = await mount();
        expect(getRemaining).toHaveBeenCalledTimes(2);
        expect(buttons(element)[0].disabled).toBe(true);
        expect(element.shadowRoot.textContent).toContain('権限が変更されました');
    });
});

describe('処理場所付きエラー表示', () => {
    afterEach(() => {
        document.body.replaceChildren();
        jest.restoreAllMocks();
    });
    it('失敗した取得元を表示し、診断を閉じるボタンを表示しない', async () => {
        const log = jest.spyOn(console, 'error').mockImplementation(() => {});
        getView.mockRejectedValueOnce(new Error('private-value'));
        const element = createElement('c-testDataDelete', { is: TestDataDelete });
        document.body.appendChild(element);
        await Promise.resolve();

        await Array.from({ length: 35 }).reduce((pending) => pending.then(() => Promise.resolve()), Promise.resolve());
        const panel = element.shadowRoot.querySelector('[data-client-error]');
        expect(panel.textContent).toContain('testDataDelete.js / loadView');
        expect(JSON.stringify(log.mock.calls)).not.toContain('private-value');
        expect(panel.querySelector('button, lightning-button, lightning-button-icon')).toBeNull();
        expect(element.shadowRoot.querySelector('[data-client-error-dismiss]')).toBeNull();
        expect(element.isConnected).toBe(true);
        await expect(element).toBeAccessible();
    });
});
