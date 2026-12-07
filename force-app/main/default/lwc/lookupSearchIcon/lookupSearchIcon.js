import { api, LightningElement } from 'lwc';

/** ルックアップの検索アイコン */
export default class LookupSearchIcon extends LightningElement {
    // 呼び出し元が指定した検索対象をアイコンの代替テキストに使う。
    @api alternativeText = '';
}
