import { createElement } from 'lwc';
import WeaveLicenseBanner from 'c/weaveLicenseBanner';
import getLicenseStatus from '@salesforce/apex/WeaveLicenseController.getLicenseStatus';

jest.mock(
  '@salesforce/apex/WeaveLicenseController.getLicenseStatus',
  () => ({ default: jest.fn() }),
  { virtual: true }
);

const flush = () => Promise.resolve();

async function mount(result, onStatus) {
  if (result instanceof Error) {
    getLicenseStatus.mockRejectedValue(result);
  } else {
    getLicenseStatus.mockResolvedValue(result);
  }
  const el = createElement('c-weave-license-banner', { is: WeaveLicenseBanner });
  if (onStatus) el.addEventListener('licensestatus', onStatus);
  document.body.appendChild(el);
  await flush();
  await flush();
  return el;
}

describe('c-weave-license-banner', () => {
  afterEach(() => {
    while (document.body.firstChild) document.body.removeChild(document.body.firstChild);
    jest.clearAllMocks();
  });

  it('forces a license check on load', async () => {
    await mount({ status: 'Active', message: '', readOnly: false });
    expect(getLicenseStatus).toHaveBeenCalledWith({ forceCheck: true });
  });

  it('renders nothing for a healthy Active license', async () => {
    const el = await mount({ status: 'Active', message: '', readOnly: false });
    expect(el.shadowRoot.querySelector('.license-banner')).toBeNull();
  });

  it('shows the trial days left in a dismissable info banner', async () => {
    const el = await mount({ status: 'Trial', message: 'Weave trial: 9 days left.', daysLeft: 9, readOnly: false });
    const banner = el.shadowRoot.querySelector('.license-banner_info');
    expect(banner.textContent).toContain('Weave trial: 9 days left.');
    el.shadowRoot.querySelector('.license-banner__close').click();
    await flush();
    expect(el.shadowRoot.querySelector('.license-banner')).toBeNull();
  });

  it.each(['Expired', 'Revoked', 'Unverified'])(
    'shows a non-dismissable error banner for %s and reports read-only',
    async (status) => {
      const handler = jest.fn();
      const el = await mount({ status, message: 'Weave is read-only. Contact Atlaz.', readOnly: true }, handler);
      expect(el.shadowRoot.querySelector('.license-banner_error')).not.toBeNull();
      expect(el.shadowRoot.querySelector('.license-banner__close')).toBeNull();
      expect(handler).toHaveBeenCalledTimes(1);
      expect(handler.mock.calls[0][0].detail.readOnly).toBe(true);
    }
  );

  it('reports not read-only for a licensed org', async () => {
    const handler = jest.fn();
    await mount({ status: 'Active', message: '', readOnly: false }, handler);
    expect(handler.mock.calls[0][0].detail.readOnly).toBe(false);
  });

  it('stays silent when the status call fails', async () => {
    const el = await mount(new Error('boom'));
    expect(el.shadowRoot.querySelector('.license-banner')).toBeNull();
  });
});
