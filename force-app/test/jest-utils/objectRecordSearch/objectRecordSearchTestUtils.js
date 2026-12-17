import { createElement } from 'lwc';
import ObjectRecordSearch from 'c/objectRecordSearch';

export const searchResponse = {
    config: {
        metricKey: 'accounts',
        objectApiName: 'Account',
        objectLabel: '取引先',
        nameFieldApiName: 'Name',
        nameFieldLabel: '取引先名',
        deletable: true,
        createable: true,
        updateable: true,
        searchable: true,
        nameFieldCreateable: true,
        nameFieldUpdateable: true,
        displayFields: [
            { apiName: 'Industry', label: '業種', dataType: 'text', sortable: true },
            { apiName: 'Type', label: '種別', dataType: 'text', sortable: true },
            { apiName: 'Website', label: 'Webサイト', dataType: 'url', sortable: true },
            { apiName: 'Phone', label: '電話', dataType: 'phone', sortable: true },
            { apiName: 'BillingState', label: '都道府県', dataType: 'text', sortable: true },
            { apiName: 'BillingCity', label: '市区郡', dataType: 'text', sortable: true }
        ]
    },
    records: [
        {
            id: '001xx000003DGbYAAW',
            name: 'Acme',
            recordUrl: '/lightning/r/Account/001xx000003DGbYAAW/view',
            fieldValues: {
                Industry: 'Technology',
                Type: 'Prospect',
                Website: 'https://example.com',
                Phone: '03-5555-0001',
                BillingState: '東京都',
                BillingCity: '千代田区'
            }
        }
    ],
    pageSize: 50,
    pageNumber: 1,
    hasNextPage: false,
    nextPagePosition: null
};

export function createSearchResponse(configOverrides = {}) {
    return {
        ...searchResponse,
        config: {
            ...searchResponse.config,
            ...configOverrides
        }
    };
}

export function createComponent() {
    const element = createElement('c-object-record-search', {
        is: ObjectRecordSearch
    });
    element.metricKey = 'accounts';
    document.body.appendChild(element);
    return element;
}

export async function flushPromises() {
    await Promise.resolve();
}

export function findButton(element, label) {
    return Array.from(element.shadowRoot.querySelectorAll('lightning-button')).find((button) => button.label === label);
}
