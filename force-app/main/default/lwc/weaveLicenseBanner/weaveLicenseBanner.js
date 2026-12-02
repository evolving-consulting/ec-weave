import { LightningElement } from 'lwc';
import getLicenseStatus from '@salesforce/apex/WeaveLicenseController.getLicenseStatus';

export default class WeaveLicenseBanner extends LightningElement {
  status;
  message;
  daysLeft;
  readOnly = false;
  dismissed = false;

  connectedCallback() {
    // Non-cacheable and forced on purpose: opening a Weave screen makes a (server-throttled) live
    // license check, so a cancellation or renewal takes effect without waiting for the daily job.
    getLicenseStatus({ forceCheck: true })
      .then((result) => {
        this.status = result.status;
        this.message = result.message;
        this.daysLeft = result.daysLeft;
        this.readOnly = result.readOnly === true;
        this.dispatchEvent(
          new CustomEvent('licensestatus', {
            detail: { status: result.status, readOnly: this.readOnly, daysLeft: result.daysLeft }
          })
        );
      })
      .catch(() => {
        // Informational only; the server enforces the license regardless of what the UI shows.
        this.status = null;
      });
  }

  get isInfo() {
    return !this.readOnly && !!this.message;
  }

  get isVisible() {
    if (!this.message) return false;
    if (this.readOnly) return true;
    return !this.dismissed;
  }

  get canDismiss() {
    return this.isInfo;
  }

  get bannerClass() {
    return this.readOnly ? 'license-banner license-banner_error' : 'license-banner license-banner_info';
  }

  handleDismiss() {
    this.dismissed = true;
  }
}
