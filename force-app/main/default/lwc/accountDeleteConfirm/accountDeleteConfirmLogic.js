import { createDiagnosticDetails } from 'c/lwcDiagnosticUtils';
/**
 * 画面のファイル名を固定した診断情報の生成
 */
export const clientErrorDetails = createDiagnosticDetails.bind(null, 'accountDeleteConfirm.js');
