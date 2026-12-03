import { createElement } from 'lwc';
import WeaveCanvasDesigner from 'c/weaveCanvasDesigner';

jest.mock(
    '@salesforce/apex/WeaveTemplateBuilderController.getTemplateFiles',
    () => ({ default: jest.fn(() => Promise.resolve([])) }),
    { virtual: true }
);
jest.mock(
    '@salesforce/apex/WeaveTemplateBuilderController.createPublicImageLink',
    () => ({ default: jest.fn(() => Promise.resolve('')) }),
    { virtual: true }
);

const DRAFT = {
    id: 'a00000000000001',
    parentObjectApiName: 'Account',
    components: [],
    queries: [
        {
            name: 'Order',
            queryApiName: 'Order',
            relationshipType: 'down',
            soqlObject: 'Order',
            soqlQuery: 'SELECT Id, OrderNumber, Total__c FROM Order'
        }
    ]
};

function build() {
    const el = createElement('c-weave-canvas-designer', { is: WeaveCanvasDesigner });
    el.draftTemplate = DRAFT;
    document.body.appendChild(el);
    return el;
}

function fireChange(node, value) {
    node.dispatchEvent(new CustomEvent('change', { detail: { value } }));
}

/** Opens the Merge Tag panel and selects the Order query. */
async function openMergePanel(el) {
    const buttons = [...el.shadowRoot.querySelectorAll('button')];
    const mergeBtn = buttons.find((b) => b.textContent.includes('Merge Tag'));
    mergeBtn.click();
    await Promise.resolve();

    const queryCombo = el.shadowRoot.querySelector('lightning-combobox');
    fireChange(queryCombo, 'Order');
    await Promise.resolve();
}

/** Ticks "Insert as table" and waits for the column rows to render. */
async function enableTableMode(el) {
    const toggle = el.shadowRoot.querySelector('.merge-table-toggle-input');
    toggle.checked = true;
    toggle.dispatchEvent(new CustomEvent('change'));
    await Promise.resolve();
}

function lastEmittedHtml(handler) {
    const components = handler.mock.calls.at(-1)[0].detail.components;
    return components.find((c) => c.componentType === 'HTML Block').htmlOutput;
}

afterEach(() => {
    while (document.body.firstChild) document.body.removeChild(document.body.firstChild);
    jest.clearAllMocks();
});

describe('c-weave-canvas-designer table insert', () => {
    it('inserts a Section tag with a repeating row template and no tfoot by default', async () => {
        const el = build();
        const handler = jest.fn();
        el.addEventListener('componentschanged', handler);

        await openMergePanel(el);
        await enableTableMode(el);

        const insertBtn = [...el.shadowRoot.querySelectorAll('button')].find(
            (b) => b.textContent.trim() === 'Insert'
        );
        insertBtn.click();
        await Promise.resolve();

        const html = lastEmittedHtml(handler);
        expect(html).toContain('{{Section.Order}}');
        // The renderer repeats the <tr> that follows the Section tag
        expect(html).toContain('{{Section.Order}}<tr>');
        expect(html).toContain('{{OrderNumber}}');
        expect(html).not.toContain('<tfoot>');
        expect(html).not.toContain('{{Agg.');
    });

    it('adds a tfoot totals row carrying an Agg tag for each aggregated column', async () => {
        const el = build();
        const handler = jest.fn();
        el.addEventListener('componentschanged', handler);

        await openMergePanel(el);
        await enableTableMode(el);

        const aggSelect = el.shadowRoot.querySelector('.col-agg-select[data-field="Total__c"]');
        fireChange(aggSelect, 'SUM');
        await Promise.resolve();

        const insertBtn = [...el.shadowRoot.querySelectorAll('button')].find(
            (b) => b.textContent.trim() === 'Insert'
        );
        insertBtn.click();
        await Promise.resolve();

        const html = lastEmittedHtml(handler);
        expect(html).toContain('<tfoot>');
        expect(html).toContain('{{Agg.Order.SUM.Total__c}}');
        // Only the aggregated column gets a tag; the others keep an empty cell
        expect(html).not.toContain('{{Agg.Order.SUM.OrderNumber}}');
    });
});
