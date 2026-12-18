import LightningDatatable from 'lightning/datatable';
import checkboxTemplate from './readOnlyCheckbox.html';
import emailTemplate from './readOnlyEmail.html';

/**
 * 組織メンバー一覧とレコード検索で使う読み取り専用セル
 */
export default class OrgExplorerDatatable extends LightningDatatable {
    // 編集を提供せず、標準セルの配置と読み上げを引き継ぐ。
    static customTypes = {
        multilineText: {
            template: emailTemplate,
            standardCellLayout: true,
            typeAttributes: ['cellStyle']
        },
        readOnlyEmail: {
            template: emailTemplate,
            standardCellLayout: true
        },
        readOnlyCheckbox: {
            template: checkboxTemplate,
            standardCellLayout: true,
            typeAttributes: ['label']
        }
    };
}
