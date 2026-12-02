import { createElement } from 'lwc';
import WeaveLicenseBanner from 'c/weaveLicenseBanner';
import getLicenseStatus from '@salesforce/apex/WeaveLicenseController.getLicenseStatus';

jest.mock(
  '@salesforce/apex/WeaveLicenseController.getLicenseStatus',
  () => ({ default: jest.fn() }),
  { virtual: true }
);

const flush = () => Promise.resolve();

async function mount(result) {
  if (result instanceof Error) {
    getLicenseStatus.mockRejectedValue(result);
  } else {
    getLicenseStatus.mockResolvedValue(result);
  }
  const el = createElement('c-weave-license-banner', { is: WeaveLicenseBanner });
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

  it('renders nothing for Active', async () => {
    const el = await mount({ status: 'Active', message: '' });
    expect(el.shadowRoot.querySelector('.license-banner')).toBeNull();
  });

  it('shows a dismissable info banner for Trial', async () => {
    const el = await mount({ status: 'Trial', message: 'Weave is in trial mode.' });
    const banner = el.shadowRoot.querySelector('.license-banner_info');
    expect(banner).not.toBeNull();
    el.shadowRoot.querySelector('.license-banner__close').click();
    await flush();
    expect(el.shadowRoot.querySelector('.license-banner')).toBeNull();
  });

  it.each(['Expired', 'Revoked'])('shows a non-dismissable error banner for %s', async (status) => {
    const el = await mount({ status, message: 'Restricted.' });
    expect(el.shadowRoot.querySelector('.license-banner_error')).not.toBeNull();
    expect(el.shadowRoot.querySelector('.license-banner__close')).toBeNull();
  });

  it('stays silent when the status call fails', async () => {
    const el = await mount(new Error('boom'));
    expect(el.shadowRoot.querySelector('.license-banner')).toBeNull();
  });
});
