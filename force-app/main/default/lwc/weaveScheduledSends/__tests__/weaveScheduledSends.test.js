import { createElement } from 'lwc';
import WeaveScheduledSends from 'c/weaveScheduledSends';
import getScheduledSendRows from '@salesforce/apex/WeaveEmailTemplateController.getScheduledSendRows';
import cancelScheduledSend from '@salesforce/apex/WeaveEmailTemplateController.cancelScheduledSend';

jest.mock(
    '@salesforce/apex/WeaveEmailTemplateController.getScheduledSendRows',
    () => ({ default: jest.fn() }),
    { virtual: true }
);
jest.mock(
    '@salesforce/apex/WeaveEmailTemplateController.cancelScheduledSend',
    () => ({ default: jest.fn() }),
    { virtual: true }
);

const ROWS = [
    {
        id: 'a05000000000001AAA', name: 'WSS-0001', subject: 'Renewal reminder', recipients: 'a@example.com',
        status: 'Pending', sendType: 'Individual', scheduledAt: '2026-12-30T12:00:00.000Z',
        templateId: 'a02000000000001AAA', templateName: 'Renewal', scheduledBy: 'John', canCancel: true
    },
    {
        id: 'a05000000000002AAA', name: 'WSS-0002', subject: 'Old one', status: 'Cancelled',
        sendType: 'Individual', templateId: 'a02000000000001AAA', templateName: 'Renewal', canCancel: false
    }
];

// eslint-disable-next-line @lwc/lwc/no-async-operation
const flush = () => new Promise((resolve) => setTimeout(resolve, 0));

function mount() {
    const el = createElement('c-weave-scheduled-sends', { is: WeaveScheduledSends });
    el.recordId = '001000000000001AAA';
    document.body.appendChild(el);
    return el;
}

describe('c-weave-scheduled-sends', () => {
    afterEach(() => {
        while (document.body.firstChild) document.body.removeChild(document.body.firstChild);
        jest.clearAllMocks();
    });

    it('splits upcoming and history, with Cancel only on cancellable rows', async () => {
        getScheduledSendRows.mockResolvedValue(ROWS);
        const el = mount();
        await flush();
        expect(getScheduledSendRows).toHaveBeenCalledWith({ recordId: '001000000000001AAA' });
        expect(el.shadowRoot.querySelectorAll('.upcoming-table tbody tr').length).toBe(1);
        expect(el.shadowRoot.querySelectorAll('.history-table tbody tr').length).toBe(1);
        expect(el.shadowRoot.querySelectorAll('.btn-cancel-send').length).toBe(1);
        expect(el.shadowRoot.querySelector('.related-title-text').textContent).toBe('Scheduled Emails (2)');
    });

    it('cancels and reloads the list', async () => {
        getScheduledSendRows.mockResolvedValue(ROWS);
        cancelScheduledSend.mockResolvedValue();
        const el = mount();
        await flush();
        el.shadowRoot.querySelector('.btn-cancel-send').click();
        await flush();
        el.shadowRoot.querySelector('.btn-confirm-cancel').click();
        await flush();
        expect(cancelScheduledSend).toHaveBeenCalledWith({ scheduledSendId: 'a05000000000001AAA' });
        expect(getScheduledSendRows).toHaveBeenCalledTimes(2);
    });

    it('shows the empty state', async () => {
        getScheduledSendRows.mockResolvedValue([]);
        const el = mount();
        await flush();
        expect(el.shadowRoot.querySelector('.empty-title').textContent).toBe('No scheduled emails');
    });
});
