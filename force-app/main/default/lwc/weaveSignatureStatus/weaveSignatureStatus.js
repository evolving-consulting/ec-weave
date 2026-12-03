import { LightningElement, api } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getSignatureRequestRows from '@salesforce/apex/WeaveSignatureAuraController.getSignatureRequestRows';
import cancelSignatureRequest from '@salesforce/apex/WeaveSignatureAuraController.cancelSignatureRequest';
import getInPersonSigningUrl from '@salesforce/apex/WeaveSignatureAuraController.getInPersonSigningUrl';

const STATUS_CLASS = {
    Draft: 'status-pill status-pill_draft',
    Sent: 'status-pill status-pill_sent',
    'In Progress': 'status-pill status-pill_progress',
    Completed: 'status-pill status-pill_active',
    Declined: 'status-pill status-pill_error',
    Canceled: 'status-pill status-pill_inactive',
    Expired: 'status-pill status-pill_inactive'
};

const SIGNER_STATUS_CLASS = {
    Pending: 'status-pill status-pill_draft',
    Sent: 'status-pill status-pill_sent',
    Opened: 'status-pill status-pill_progress',
    Signed: 'status-pill status-pill_active',
    Declined: 'status-pill status-pill_error',
    Canceled: 'status-pill status-pill_inactive'
};

const IN_PERSON = 'In Person';

const recordUrl = (id) => (id ? '/lightning/r/' + id + '/view' : null);

export default class WeaveSignatureStatus extends NavigationMixin(LightningElement) {
    @api recordId;

    rows = [];
    isLoading = true;
    errorMessage = '';

    // Cancel modal state
    showCancelModal = false;
    cancelTarget = null;
    cancelReason = '';
    isCanceling = false;

    connectedCallback() {
        this.loadRequests();
    }

    get openRows() {
        return this.rows.filter((r) => r.status !== 'Canceled');
    }
    get canceledRows() {
        return this.rows.filter((r) => r.status === 'Canceled');
    }
    get hasOpenRows() {
        return this.openRows.length > 0;
    }
    get hasCanceledRows() {
        return this.canceledRows.length > 0;
    }
    get isEmpty() {
        return !this.isLoading && !this.rows.length;
    }
    get cardTitle() {
        return 'Signature Requests (' + this.rows.length + ')';
    }
    get canceledTitle() {
        return 'Canceled (' + this.canceledRows.length + ')';
    }
    get cancelTargetName() {
        return this.cancelTarget ? this.cancelTarget.name : '';
    }

    loadRequests() {
        this.isLoading = true;
        this.errorMessage = '';
        return getSignatureRequestRows({ sourceRecordId: this.recordId || null })
            .then((result) => {
                this.rows = (result || []).map((r) => {
                    const signers = (r.signers || []).map((s) => ({
                        ...s,
                        key: s.signerId,
                        statusClass: SIGNER_STATUS_CLASS[s.status] || 'status-pill status-pill_inactive',
                        deliveryLabel:
                            s.deliveryMethod === IN_PERSON
                                ? s.hostedByName
                                    ? 'In Person · ' + s.hostedByName
                                    : 'In Person'
                                : 'Email'
                    }));
                    return {
                        ...r,
                        signers,
                        signerRowKey: r.id + ':signers',
                        hasSigners: signers.length > 0,
                        hasInPerson: signers.some((s) => s.canSignInPerson),
                        statusClass: STATUS_CLASS[r.status] || 'status-pill status-pill_inactive',
                        url: recordUrl(r.id),
                        templateUrl: recordUrl(r.templateId)
                    };
                });
            })
            .catch((err) => {
                this.rows = [];
                this.errorMessage = err?.body?.message || 'Could not load signature requests.';
            })
            .finally(() => {
                this.isLoading = false;
            });
    }

    handleRefresh() {
        this.loadRequests();
    }

    handleNavigate(evt) {
        const id = evt.currentTarget.dataset.id;
        if (!id) return;
        evt.preventDefault();
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: { recordId: id, actionName: 'view' }
        });
    }

    handleDismissError() {
        this.errorMessage = '';
    }

    // ── In-person signing ────────────────────────────────────────────────────
    // Mints a fresh link each time, so a session resumed after the 10-minute PIN
    // expiry just works — the host clicks again.
    handleSignInPerson(evt) {
        const signerId = evt.currentTarget.dataset.signerId;
        if (!signerId) return;
        this.errorMessage = '';
        getInPersonSigningUrl({ signerId })
            .then((url) => {
                if (url) window.open(url, '_blank', 'noopener');
                return this.loadRequests();
            })
            .catch((err) => {
                this.errorMessage = err?.body?.message || 'Could not open the in-person signing page.';
            });
    }

    // ── Cancel flow ──────────────────────────────────────────────────────────
    handleOpenCancel(evt) {
        const id = evt.currentTarget.dataset.id;
        this.cancelTarget = this.rows.find((r) => r.id === id) || null;
        this.cancelReason = '';
        this.showCancelModal = !!this.cancelTarget;
    }

    handleReasonChange(evt) {
        this.cancelReason = evt.detail.value;
    }

    handleCloseModal() {
        if (this.isCanceling) return;
        this.showCancelModal = false;
        this.cancelTarget = null;
        this.cancelReason = '';
    }

    handleModalKeydown(evt) {
        if (evt.key === 'Escape') this.handleCloseModal();
    }

    handleConfirmCancel() {
        if (!this.cancelTarget) return;
        this.isCanceling = true;
        cancelSignatureRequest({
            requestId: this.cancelTarget.id,
            cancelReason: (this.cancelReason || '').trim()
        })
            .then(() => {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Canceled',
                        message: 'Signature request ' + this.cancelTarget.name + ' was canceled.',
                        variant: 'success'
                    })
                );
                this.isCanceling = false;
                this.handleCloseModal();
                return this.loadRequests();
            })
            .catch((err) => {
                this.isCanceling = false;
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Error',
                        message: err?.body?.message || 'Failed to cancel the request.',
                        variant: 'error'
                    })
                );
            });
    }
}
