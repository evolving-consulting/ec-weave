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

/** Clicks "+ Add Group Level" to add one empty group-level row, scoped to a container. */
async function addGroupLevel(el, container) {
    const root = container || el.shadowRoot;
    const btn = [...root.querySelectorAll('button')].find(
        (b) => b.textContent.trim() === '+ Add Group Level'
    );
    btn.click();
    await Promise.resolve();
}

/** Clicks the panel's Insert button and lets the emitted event settle. */
async function clickInsert(el) {
    const insertBtn = [...el.shadowRoot.querySelectorAll('button')].find(
        (b) => b.textContent.trim() === 'Insert'
    );
    insertBtn.click();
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

    it('inserts no grouping markup by default', async () => {
        const el = build();
        const handler = jest.fn();
        el.addEventListener('componentschanged', handler);

        await openMergePanel(el);
        await enableTableMode(el);
        await clickInsert(el);

        expect(lastEmittedHtml(handler)).not.toContain('data-weave-group');
    });

    it('inserts a group heading row ahead of the data row when a group field is chosen', async () => {
        const el = build();
        const handler = jest.fn();
        el.addEventListener('componentschanged', handler);

        await openMergePanel(el);
        await enableTableMode(el);
        await addGroupLevel(el);
        fireChange(el.shadowRoot.querySelector('.merge-group-select'), 'Total__c');
        await Promise.resolve();
        await clickInsert(el);

        const html = lastEmittedHtml(handler);
        // Heading row sits between the Section tag and the repeating data row, carrying the
        // field list on the data row itself (new multi-level-capable grammar)
        expect(html).toContain('{{Section.Order}}<tr data-weave-group-level="1">');
        expect(html).toContain('colspan="3"');
        expect(html).toContain('<tr data-weave-group="Total__c">');
        // The heading prints the group value through an ordinary child merge tag
        expect(html).toContain('{{Total__c}}');
    });

    it('adds a per-group subtotal row carrying GroupAgg tags for aggregated columns', async () => {
        const el = build();
        const handler = jest.fn();
        el.addEventListener('componentschanged', handler);

        await openMergePanel(el);
        await enableTableMode(el);
        await addGroupLevel(el);
        fireChange(el.shadowRoot.querySelector('.merge-group-select'), 'OrderNumber');
        await Promise.resolve();
        fireChange(el.shadowRoot.querySelector('.col-agg-select[data-field="Total__c"]'), 'SUM');
        await Promise.resolve();

        const subtotal = el.shadowRoot.querySelector('.merge-group-subtotal-input');
        subtotal.checked = true;
        subtotal.dispatchEvent(new CustomEvent('change'));
        await Promise.resolve();
        await clickInsert(el);

        const html = lastEmittedHtml(handler);
        expect(html).toContain('<tr data-weave-group-total data-weave-group-level="1">');
        expect(html).toContain('{{GroupAgg.Order.SUM.Total__c}}');
        // Only the aggregated column gets a subtotal tag
        expect(html).not.toContain('{{GroupAgg.Order.SUM.OrderNumber}}');
        // The grand total is unaffected
        expect(html).toContain('{{Agg.Order.SUM.Total__c}}');
    });

    it('omits the subtotal row when no column is aggregated', async () => {
        const el = build();
        const handler = jest.fn();
        el.addEventListener('componentschanged', handler);

        await openMergePanel(el);
        await enableTableMode(el);
        await addGroupLevel(el);
        fireChange(el.shadowRoot.querySelector('.merge-group-select'), 'OrderNumber');
        await Promise.resolve();

        const subtotal = el.shadowRoot.querySelector('.merge-group-subtotal-input');
        subtotal.checked = true;
        subtotal.dispatchEvent(new CustomEvent('change'));
        await Promise.resolve();
        await clickInsert(el);

        const html = lastEmittedHtml(handler);
        expect(html).not.toContain('data-weave-group-total');
        expect(html).not.toContain('{{GroupAgg.');
    });

    it('warns when subtotals are asked for but no column has a total', async () => {
        const el = build();

        await openMergePanel(el);
        await enableTableMode(el);
        await addGroupLevel(el);
        expect(el.shadowRoot.querySelector('.merge-group-subtotal-warning')).toBeNull();

        fireChange(el.shadowRoot.querySelector('.merge-group-select'), 'OrderNumber');
        await Promise.resolve();
        const subtotal = el.shadowRoot.querySelector('.merge-group-subtotal-input');
        subtotal.checked = true;
        subtotal.dispatchEvent(new CustomEvent('change'));
        await Promise.resolve();

        // Checked, grouped, but every column is still "No total"
        expect(el.shadowRoot.querySelector('.merge-group-subtotal-warning')).not.toBeNull();

        // Picking any total clears it
        fireChange(el.shadowRoot.querySelector('.col-agg-select[data-field="Total__c"]'), 'SUM');
        await Promise.resolve();
        expect(el.shadowRoot.querySelector('.merge-group-subtotal-warning')).toBeNull();
    });

    it('does not warn while subtotals are switched off', async () => {
        const el = build();

        await openMergePanel(el);
        await enableTableMode(el);
        await addGroupLevel(el);
        fireChange(el.shadowRoot.querySelector('.merge-group-select'), 'OrderNumber');
        await Promise.resolve();

        expect(el.shadowRoot.querySelector('.merge-group-subtotal-warning')).toBeNull();
    });

    it('moves the marker onto the data row when the group name is hidden', async () => {
        const el = build();
        const handler = jest.fn();
        el.addEventListener('componentschanged', handler);

        await openMergePanel(el);
        await enableTableMode(el);
        await addGroupLevel(el);
        fireChange(el.shadowRoot.querySelector('.merge-group-select'), 'Total__c');
        await Promise.resolve();

        const showToggle = el.shadowRoot.querySelector('.merge-group-show-input');
        showToggle.checked = false;
        showToggle.dispatchEvent(new CustomEvent('change'));
        await Promise.resolve();
        await clickInsert(el);

        const html = lastEmittedHtml(handler);
        expect(html).toContain('{{Section.Order}}<tr data-weave-group="Total__c">');
        // No heading row: the marked <tr> is the data row itself
        expect(html).toContain('{{OrderNumber}}');
        expect(html).not.toContain('colspan="3"');
    });

    it('supports a second nesting level, closing the inner subtotal before the outer one', async () => {
        const el = build();
        const handler = jest.fn();
        el.addEventListener('componentschanged', handler);

        await openMergePanel(el);
        await enableTableMode(el);
        await addGroupLevel(el);
        fireChange(el.shadowRoot.querySelector('.merge-group-select'), 'Total__c');
        await Promise.resolve();
        await addGroupLevel(el);

        const selects = el.shadowRoot.querySelectorAll('.merge-group-select');
        fireChange(selects[1], 'OrderNumber');
        await Promise.resolve();

        el.shadowRoot.querySelectorAll('.merge-group-subtotal-input').forEach((input) => {
            input.checked = true;
            input.dispatchEvent(new CustomEvent('change'));
        });
        await Promise.resolve();
        fireChange(el.shadowRoot.querySelector('.col-agg-select[data-field="Total__c"]'), 'SUM');
        await Promise.resolve();
        await clickInsert(el);

        const html = lastEmittedHtml(handler);
        // The data row carries the full, ordered field list
        expect(html).toContain('<tr data-weave-group="Total__c|OrderNumber">');
        expect(html).toContain('data-weave-group-level="1"');
        expect(html).toContain('data-weave-group-level="2"');
        // Inner (level 2) subtotal closes before the outer (level 1) subtotal
        const level2Subtotal = html.indexOf('data-weave-group-total data-weave-group-level="2"');
        const level1Subtotal = html.indexOf('data-weave-group-total data-weave-group-level="1"');
        expect(level2Subtotal).toBeGreaterThan(-1);
        expect(level1Subtotal).toBeGreaterThan(level2Subtotal);
    });
});

describe('c-weave-canvas-designer query reference modal', () => {
    /** Opens the Queries & Tags modal and returns the reference <pre> text. */
    async function openQueryRef(el) {
        const btn = [...el.shadowRoot.querySelectorAll('button')].find((b) =>
            b.textContent.includes('Queries & Tags')
        );
        btn.click();
        await Promise.resolve();
    }

    function refText(el) {
        return el.shadowRoot.querySelector('.ai-prompt-text').textContent;
    }

    it('lists each query with its SOQL and section tag', async () => {
        const el = build();
        await openQueryRef(el);

        expect(el.shadowRoot.querySelectorAll('.qref-card')).toHaveLength(1);
        expect(el.shadowRoot.querySelector('.qref-soql').textContent).toContain(
            'SELECT Id, OrderNumber, Total__c FROM Order'
        );

        const text = refText(el);
        expect(text).toContain('{{Section.Order}}');
        expect(text).toContain('{{OrderNumber}}');
    });

    it('adds Agg tags to the reference when a column total is chosen', async () => {
        const el = build();
        await openQueryRef(el);

        const aggSelect = [...el.shadowRoot.querySelectorAll('.col-agg-select')].find(
            (c) => c.dataset.field === 'Total__c'
        );
        fireChange(aggSelect, 'SUM');
        await Promise.resolve();

        expect(refText(el)).toContain('{{Agg.Order.SUM.Total__c}}');
    });

    it('documents the group heading row when a group field is chosen', async () => {
        const el = build();
        await openQueryRef(el);
        await addGroupLevel(el);

        fireChange(el.shadowRoot.querySelector('.merge-group-select'), 'OrderNumber');
        await Promise.resolve();

        const text = refText(el);
        expect(text).toContain('data-weave-group="OrderNumber"');
        expect(text).toContain('Grouping: by OrderNumber');
    });

    it('adds GroupAgg subtotal tags when subtotals and a total are both on', async () => {
        const el = build();
        await openQueryRef(el);
        await addGroupLevel(el);

        fireChange(el.shadowRoot.querySelector('.merge-group-select'), 'OrderNumber');
        await Promise.resolve();

        const aggSelect = [...el.shadowRoot.querySelectorAll('.col-agg-select')].find(
            (c) => c.dataset.field === 'Total__c'
        );
        fireChange(aggSelect, 'SUM');
        await Promise.resolve();

        const subtotal = el.shadowRoot.querySelector('.merge-group-subtotal-input');
        subtotal.checked = true;
        subtotal.dispatchEvent(new CustomEvent('change'));
        await Promise.resolve();

        const text = refText(el);
        expect(text).toContain('{{GroupAgg.Order.SUM.Total__c}}');
        expect(text).toContain('data-weave-group-total');
    });

    it('drops a column from the reference when it is unticked', async () => {
        const el = build();
        await openQueryRef(el);

        const toggle = [...el.shadowRoot.querySelectorAll('.col-include-label input')].find(
            (i) => i.dataset.field === 'OrderNumber'
        );
        toggle.checked = false;
        toggle.dispatchEvent(new CustomEvent('change'));
        await Promise.resolve();

        expect(refText(el)).not.toContain('{{OrderNumber}}');
    });

    describe('global tags', () => {
        /** Opens the INSERT > Global Tag panel. */
        async function openGlobalPanel(el) {
            const btn = [...el.shadowRoot.querySelectorAll('button')].find((b) =>
                b.textContent.includes('Global Tag')
            );
            btn.click();
            await Promise.resolve();
            return btn;
        }

        it('offers every global tag group in the insert panel', async () => {
            const el = build();
            await openGlobalPanel(el);

            const labels = [...el.shadowRoot.querySelectorAll('.global-tag-group__label')].map(
                (n) => n.textContent
            );
            expect(labels).toEqual(
                expect.arrayContaining([
                    'Date & Time',
                    'Sender (running user)',
                    'Organization',
                    'Pagination (PDF & documents only)'
                ])
            );
        });

        it('appends the chosen tag to the template HTML', async () => {
            const el = build();
            const changed = jest.fn();
            el.addEventListener('componentschanged', changed);

            await openGlobalPanel(el);
            const chip = [...el.shadowRoot.querySelectorAll('.merge-chip')].find(
                (c) => c.dataset.tag === '{{Today.Long}}'
            );
            chip.click();
            await Promise.resolve();

            expect(changed).toHaveBeenCalled();
            const html = changed.mock.calls.at(-1)[0].detail.components.at(-1).htmlOutput;
            expect(html).toContain('{{Today.Long}}');
        });

        it('offers a page-break tag for PDF pagination', async () => {
            const el = build();
            await openGlobalPanel(el);

            const chip = [...el.shadowRoot.querySelectorAll('.merge-chip')].find(
                (c) => c.dataset.tag === '{{Page.Break}}'
            );
            expect(chip).not.toBeNull();
            const hints = [...el.shadowRoot.querySelectorAll('.global-tag-hint')].map(
                (n) => n.textContent
            );
            expect(hints.join(' ')).toContain('Starts a new page here');
        });

        it('filters the picker by the search box', async () => {
            const el = build();
            await openGlobalPanel(el);

            const search = el.shadowRoot.querySelector('.merge-panel__search');
            search.value = 'page';
            search.dispatchEvent(new CustomEvent('input'));
            await Promise.resolve();

            const tags = [...el.shadowRoot.querySelectorAll('.merge-chip')].map(
                (c) => c.dataset.tag
            );
            expect(tags).toContain('{{Page.Break}}');
            expect(tags).not.toContain('{{Today}}');
        });

        it('lists global tags in the Queries & Tags reference', async () => {
            const el = build();
            await openQueryRef(el);

            const card = el.shadowRoot.querySelector('.qref-global-card');
            expect(card).not.toBeNull();
            expect(card.textContent).toContain('{{Today}}');
            expect(card.textContent).toContain('{{Page.Break}}');
            // The per-query cards are counted separately elsewhere; this must not be one.
            expect(el.shadowRoot.querySelectorAll('.qref-card')).toHaveLength(1);
        });

        it('names ticked global tags in the AI prompt', async () => {
            const el = build();
            const aiBtn = [...el.shadowRoot.querySelectorAll('button')].find((b) =>
                b.textContent.includes('Generate with AI')
            );
            aiBtn.click();
            await Promise.resolve();

            // Step 2 holds the global tag checkboxes.
            const next = [...el.shadowRoot.querySelectorAll('button')].find((b) =>
                b.textContent.includes('Next')
            );
            next.click();
            await Promise.resolve();

            const box = [...el.shadowRoot.querySelectorAll('.ai-field-checkbox-label input')].find(
                (i) => i.dataset.tag === '{{Today.Long}}'
            );
            expect(box).toBeDefined();
            box.checked = true;
            box.dispatchEvent(new CustomEvent('change'));
            await Promise.resolve();
        });
    });
});
