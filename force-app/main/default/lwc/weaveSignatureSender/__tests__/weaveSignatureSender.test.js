import { createElement } from 'lwc';
import WeaveSignatureSender from 'c/weaveSignatureSender';
import createSignatureRequest from '@salesforce/apex/WeaveSignatureAuraController.createSignatureRequest';
import getTemplateSignerRoles from '@salesforce/apex/WeaveSignatureAuraController.getTemplateSignerRoles';
import getTemplateDefaultDelivery from '@salesforce/apex/WeaveSignatureAuraController.getTemplateDefaultDelivery';
import getSignatureRequests from '@salesforce/apex/WeaveSignatureAuraController.getSignatureRequests';
import getInPersonSigningUrl from '@salesforce/apex/WeaveSignatureAuraController.getInPersonSigningUrl';

jest.mock(
    '@salesforce/apex/WeaveSignatureAuraController.createSignatureRequest',
    () => ({ default: jest.fn() }),
    { virtual: true }
);
jest.mock(
    '@salesforce/apex/WeaveSignatureAuraController.getTemplateSignerRoles',
    () => ({ default: jest.fn() }),
    { virtual: true }
);
jest.mock(
    '@salesforce/apex/WeaveSignatureAuraController.getTemplateDefaultDelivery',
    () => ({ default: jest.fn() }),
    { virtual: true }
);
jest.mock(
    '@salesforce/apex/WeaveSignatureAuraController.getSignatureRequests',
    () => ({ default: jest.fn() }),
    { virtual: true }
);
jest.mock(
    '@salesforce/apex/WeaveSignatureAuraController.getInPersonSigningUrl',
    () => ({ default: jest.fn() }),
    { virtual: true }
);

// eslint-disable-next-line @lwc/lwc/no-async-operation
const flush = () => new Promise((resolve) => setTimeout(resolve, 0));

const TEMPLATE_ID = 'a02000000000001AAA';
const REQUEST_ID = 'a01000000000001AAA';
const SIGNER_ID = 'a03000000000001AAA';

function mount() {
    const el = createElement('c-weave-signature-sender', { is: WeaveSignatureSender });
    el.templateId = TEMPLATE_ID;
    el.sourceRecordId = '001000000000001AAA';
    document.body.appendChild(el);
    return el;
}

async function openSender() {
    const el = mount();
    el.open();
    await flush();
    await flush();
    await flush();
    return el;
}

function fillSigner(el, { name = 'Ada', email = 'ada@example.com', role = 'Signer' } = {}) {
    const set = (field, value) => {
        const input = el.shadowRoot.querySelector(`lightning-input[data-field="${field}"]`);
        input.dispatchEvent(new CustomEvent('change', { detail: { value } }));
    };
    set('name', name);
    set('email', email);
    set('role', role);
}

describe('c-weave-signature-sender', () => {
    beforeEach(() => {
        getTemplateSignerRoles.mockResolvedValue(null);
        getTemplateDefaultDelivery.mockResolvedValue('Email');
        createSignatureRequest.mockResolvedValue(REQUEST_ID);
        getSignatureRequests.mockResolvedValue([]);
        getInPersonSigningUrl.mockResolvedValue(null);
    });

    afterEach(() => {
        while (document.body.firstChild) document.body.removeChild(document.body.firstChild);
        jest.clearAllMocks();
    });

    it('offers a Delivery picker on each signer', async () => {
        const el = await openSender();
        const combo = el.shadowRoot.querySelector('lightning-combobox[data-field="deliveryMethod"]');
        expect(combo).not.toBeNull();
        expect(combo.options.map((o) => o.value)).toEqual(['Email', 'In Person']);
        expect(combo.value).toBe('Email');
    });

    it("pre-fills Delivery from the template's default", async () => {
        getTemplateDefaultDelivery.mockResolvedValue('In Person');
        const el = await openSender();
        expect(el.shadowRoot.querySelector('lightning-combobox[data-field="deliveryMethod"]').value).toBe('In Person');
    });

    it('sends the chosen delivery method to Apex', async () => {
        const el = await openSender();
        fillSigner(el);
        el.shadowRoot
            .querySelector('lightning-combobox[data-field="deliveryMethod"]')
            .dispatchEvent(new CustomEvent('change', { detail: { value: 'In Person' } }));
        await flush();

        el.shadowRoot.querySelector('.btn-primary').click();
        await flush();

        const sent = JSON.parse(createSignatureRequest.mock.calls[0][0].signerInputsJson);
        expect(sent[0].deliveryMethod).toBe('In Person');
    });

    it('shows the in-person hand-off panel after sending', async () => {
        getTemplateDefaultDelivery.mockResolvedValue('In Person');
        getSignatureRequests.mockResolvedValue([
            {
                Id: REQUEST_ID,
                Signing_Mode__c: 'Parallel',
                Signers__r: [
                    { Id: SIGNER_ID, Name: 'Ada', Role__c: 'Signer', Status__c: 'Sent', Delivery_Method__c: 'In Person' }
                ]
            }
        ]);

        const el = await openSender();
        fillSigner(el);
        el.shadowRoot.querySelector('.btn-primary').click();
        await flush();
        await flush();
        await flush();

        const rows = el.shadowRoot.querySelectorAll('.handoff-row');
        expect(rows).toHaveLength(1);
        expect(el.shadowRoot.querySelector('.handoff-name').textContent).toBe('Ada');
        expect(el.shadowRoot.querySelector('.btn-dark').textContent).toBe('Sign now');
    });

    it('closes without a hand-off panel when every signer is emailed', async () => {
        const el = await openSender();
        fillSigner(el);
        el.shadowRoot.querySelector('.btn-primary').click();
        await flush();
        await flush();

        expect(getSignatureRequests).not.toHaveBeenCalled();
        expect(el.shadowRoot.querySelector('.handoff-row')).toBeNull();
    });

    it('opens the minted link in a new tab', async () => {
        getTemplateDefaultDelivery.mockResolvedValue('In Person');
        getSignatureRequests.mockResolvedValue([
            {
                Id: REQUEST_ID,
                Signing_Mode__c: 'Parallel',
                Signers__r: [
                    { Id: SIGNER_ID, Name: 'Ada', Role__c: 'Signer', Status__c: 'Sent', Delivery_Method__c: 'In Person' }
                ]
            }
        ]);
        getInPersonSigningUrl.mockResolvedValue('https://sites.example.com/apex/WeaveSignaturePage?token=abc');
        const open = jest.spyOn(window, 'open').mockImplementation(() => null);

        const el = await openSender();
        fillSigner(el);
        el.shadowRoot.querySelector('.btn-primary').click();
        await flush();
        await flush();
        await flush();

        el.shadowRoot.querySelector('.btn-dark').click();
        await flush();
        await flush();

        expect(getInPersonSigningUrl).toHaveBeenCalledWith({ signerId: SIGNER_ID });
        expect(open).toHaveBeenCalledWith(
            'https://sites.example.com/apex/WeaveSignaturePage?token=abc',
            '_blank',
            'noopener'
        );
        open.mockRestore();
    });

    it('disables Sign now for a signer who is not up yet in a sequential request', async () => {
        getTemplateDefaultDelivery.mockResolvedValue('In Person');
        getSignatureRequests.mockResolvedValue([
            {
                Id: REQUEST_ID,
                Signing_Mode__c: 'Sequential',
                Signers__r: [
                    { Id: SIGNER_ID, Name: 'Ada', Role__c: 'Signer', Status__c: 'Sent', Delivery_Method__c: 'In Person' },
                    { Id: 'a03000000000002AAA', Name: 'Grace', Role__c: 'Signer', Status__c: 'Pending', Delivery_Method__c: 'In Person' }
                ]
            }
        ]);

        const el = await openSender();
        fillSigner(el);
        el.shadowRoot.querySelector('.btn-primary').click();
        await flush();
        await flush();
        await flush();

        const buttons = el.shadowRoot.querySelectorAll('.handoff-row button');
        expect(buttons).toHaveLength(2);
        expect(buttons[0].disabled).toBe(false);
        expect(buttons[1].disabled).toBe(true);
        expect(buttons[1].textContent).toBe('Waiting for earlier signer');
    });

    it('reads namespaced signer fields from a subscriber org', async () => {
        getTemplateDefaultDelivery.mockResolvedValue('In Person');
        getSignatureRequests.mockResolvedValue([
            {
                Id: REQUEST_ID,
                atlazweave__Signing_Mode__c: 'Parallel',
                atlazweave__Signers__r: [
                    {
                        Id: SIGNER_ID,
                        Name: 'Ada',
                        atlazweave__Role__c: 'Signer',
                        atlazweave__Status__c: 'Sent',
                        atlazweave__Delivery_Method__c: 'In Person'
                    }
                ]
            }
        ]);

        const el = await openSender();
        fillSigner(el);
        el.shadowRoot.querySelector('.btn-primary').click();
        await flush();
        await flush();
        await flush();

        expect(el.shadowRoot.querySelectorAll('.handoff-row')).toHaveLength(1);
        expect(el.shadowRoot.querySelector('.handoff-name').textContent).toBe('Ada');
    });
});
