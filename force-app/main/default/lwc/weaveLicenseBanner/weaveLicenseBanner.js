import { LightningElement } from 'lwc';
import getLicenseStatus from '@salesforce/apex/WeaveLicenseController.getLicenseStatus';

export default class WeaveLicenseBanner extends LightningElement {
  status;
  message;
  dismissed = false;

  connectedCallback() {
    // Non-cacheable on purpose: license status changes without user action.
    getLicenseStatus()
      .then((result) => {
        this.status = result.status;
        this.message = result.message;
      })
      .catch(() => {
        // The banner is informational; never block the host component on a failure here.
        this.status = null;
      });
  }

  get isTrial() {
    return this.status === 'Trial';
  }

  get isRestricted() {
    return this.status === 'Expired' || this.status === 'Revoked';
  }

  get isVisible() {
    if (!this.message) return false;
    if (this.isRestricted) return true;
    return this.isTrial && !this.dismissed;
  }

  get canDismiss() {
    return this.isTrial;
  }

  get bannerClass() {
    return this.isRestricted ? 'license-banner license-banner_error' : 'license-banner license-banner_info';
  }

  handleDismiss() {
    this.dismissed = true;
  }
}
