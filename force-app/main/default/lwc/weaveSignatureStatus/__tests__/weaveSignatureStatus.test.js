import { createElement } from 'lwc';
import WeaveSignatureStatus from 'c/weaveSignatureStatus';
import getSignatureRequestRows from '@salesforce/apex/WeaveSignatureAuraController.getSignatureRequestRows';
import cancelSignatureRequest from '@salesforce/apex/WeaveSignatureAuraController.cancelSignatureRequest';
import getInPersonSigningUrl from '@salesforce/apex/WeaveSignatureAuraController.getInPersonSigningUrl';

jest.mock(
    '@salesforce/apex/WeaveSignatureAuraController.getInPersonSigningUrl',
    () => ({ default: jest.fn() }),
    { virtual: true }
);
jest.mock(
    '@salesforce/apex/WeaveSignatureAuraController.getSignatureRequestRows',
    () => ({ default: jest.fn() }),
    { virtual: true }
);
jest.mock(
    '@salesforce/apex/WeaveSignatureAuraController.cancelSignatureRequest',
    () => ({ default: jest.fn() }),
    { virtual: true }
);

const ROWS = [
    {
        id: 'a01000000000001AAA', name: 'SR-0001', status: 'Sent',
        templateId: 'a02000000000001AAA', templateName: 'Proposal',
        expiryDate: '2026-12-30T12:00:00.000Z', canCancel: true
    },
    {
        id: 'a01000000000002AAA', name: 'SR-0002', status: 'Canceled',
        templateId: 'a02000000000001AAA', templateName: 'Proposal',
        canceledDate: '2026-12-01T12:00:00.000Z', cancelReason: 'Wrong version', canCancel: false
    }
];

// eslint-disable-next-line @lwc/lwc/no-async-operation
const flush = () => new Promise((resolve) => setTimeout(resolve, 0));

function mount() {
    const el = createElement('c-weave-signature-status', { is: WeaveSignatureStatus });
    el.recordId = '001000000000001AAA';
    document.body.appendChild(el);
    return el;
}

describe('c-weave-signature-status', () => {
    afterEach(() => {
        while (document.body.firstChild) document.body.removeChild(document.body.firstChild);
        jest.clearAllMocks();
    });

    it('splits open and canceled requests into separate tables', async () => {
        getSignatureRequestRows.mockResolvedValue(ROWS);
        const el = mount();
        await flush();

        const tables = el.shadowRoot.querySelectorAll('table');
        expect(tables.length).toBe(2);
        expect(tables[0].textContent).toContain('SR-0001');
        expect(tables[0].textContent).toContain('EXPIRY DATE');
        expect(tables[1].textContent).toContain('SR-0002');
        expect(tables[1].textContent).toContain('Wrong version');
        expect(tables[1].textContent).toContain('CANCEL REASON');
        expect(el.shadowRoot.querySelectorAll('.btn-cancel-request').length).toBe(1);
    });

    it('cancels with an optional (blank) reason and reloads the list', async () => {
        getSignatureRequestRows.mockResolvedValue(ROWS);
        cancelSignatureRequest.mockResolvedValue();
        const el = mount();
        await flush();

        el.shadowRoot.querySelector('.btn-cancel-request').click();
        await flush();
        const textarea = el.shadowRoot.querySelector('lightning-textarea');
        expect(textarea.required).toBeFalsy();

        el.shadowRoot.querySelector('.btn-confirm-cancel').click();
        await flush();
        await flush();

        expect(cancelSignatureRequest).toHaveBeenCalledWith({
            requestId: 'a01000000000001AAA',
            cancelReason: ''
        });
        expect(getSignatureRequestRows).toHaveBeenCalledTimes(2);
        expect(el.shadowRoot.querySelector('section[role="dialog"]')).toBeNull();
    });

    it('shows the empty state when there are no requests', async () => {
        getSignatureRequestRows.mockResolvedValue([]);
        const el = mount();
        await flush();
        expect(el.shadowRoot.querySelector('.empty-state')).not.toBeNull();
    });

    describe('in-person signing', () => {
        const withSigners = [
            {
                ...ROWS[0],
                signers: [
                    {
                        signerId: 'a03000000000001AAA',
                        name: 'Ada',
                        role: 'Signer',
                        status: 'Sent',
                        deliveryMethod: 'In Person',
                        hostedByName: 'Kris Lugo',
                        canSignInPerson: true
                    },
                    {
                        signerId: 'a03000000000002AAA',
                        name: 'Grace',
                        role: 'Signer',
                        status: 'Pending',
                        deliveryMethod: 'Email',
                        canSignInPerson: false
                    }
                ]
            }
        ];

        it('lists signers with their delivery method and names the host', async () => {
            getSignatureRequestRows.mockResolvedValue(withSigners);
            const el = mount();
            await flush();

            const items = el.shadowRoot.querySelectorAll('.signer-item');
            expect(items).toHaveLength(2);
            const deliveries = [...el.shadowRoot.querySelectorAll('.signer-delivery')].map((n) => n.textContent);
            expect(deliveries).toEqual(['In Person · Kris Lugo', 'Email']);
        });

        it('offers Sign in person only to the signer whose turn it is', async () => {
            getSignatureRequestRows.mockResolvedValue(withSigners);
            const el = mount();
            await flush();
            expect(el.shadowRoot.querySelectorAll('.sign-in-person-link')).toHaveLength(1);
        });

        it('opens the minted signing URL in a new tab and reloads', async () => {
            getSignatureRequestRows.mockResolvedValue(withSigners);
            getInPersonSigningUrl.mockResolvedValue('https://sites.example.com/apex/WeaveSignaturePage?token=abc');
            const open = jest.spyOn(window, 'open').mockImplementation(() => null);

            const el = mount();
            await flush();
            el.shadowRoot.querySelector('.sign-in-person-link').click();
            await flush();
            await flush();

            expect(getInPersonSigningUrl).toHaveBeenCalledWith({ signerId: 'a03000000000001AAA' });
            expect(open).toHaveBeenCalledWith(
                'https://sites.example.com/apex/WeaveSignaturePage?token=abc',
                '_blank',
                'noopener'
            );
            expect(getSignatureRequestRows).toHaveBeenCalledTimes(2);
            open.mockRestore();
        });

        it('surfaces a server refusal instead of opening a tab', async () => {
            getSignatureRequestRows.mockResolvedValue(withSigners);
            getInPersonSigningUrl.mockRejectedValue({ body: { message: 'Signers must sign in order.' } });
            const open = jest.spyOn(window, 'open').mockImplementation(() => null);

            const el = mount();
            await flush();
            el.shadowRoot.querySelector('.sign-in-person-link').click();
            await flush();
            await flush();

            expect(open).not.toHaveBeenCalled();
            expect(el.shadowRoot.querySelector('.error-banner').textContent).toContain('Signers must sign in order.');
            open.mockRestore();
        });
    });
});
