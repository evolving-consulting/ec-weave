import { LightningElement, api } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getScheduledSendRows from '@salesforce/apex/WeaveEmailTemplateController.getScheduledSendRows';
import cancelScheduledSend from '@salesforce/apex/WeaveEmailTemplateController.cancelScheduledSend';

const STATUS_CLASS = {
    Pending: 'status-pill status-pill_draft',
    Running: 'status-pill status-pill_progress',
    Sent: 'status-pill status-pill_active',
    Complete: 'status-pill status-pill_active',
    Partial: 'status-pill status-pill_sent',
    Failed: 'status-pill status-pill_error',
    Cancelled: 'status-pill status-pill_inactive'
};

const recordUrl = (id) => (id ? '/lightning/r/' + id + '/view' : null);

export default class WeaveScheduledSends extends NavigationMixin(LightningElement) {
    @api recordId;

    rows = [];
    isLoading = true;
    errorMessage = '';

    showCancelModal = false;
    cancelTarget = null;
    isCanceling = false;

    connectedCallback() {
        this.loadSends();
    }

    get upcomingRows() {
        return this.rows.filter((r) => r.canCancel || r.status === 'Running');
    }
    get historyRows() {
        return this.rows.filter((r) => !(r.canCancel || r.status === 'Running'));
    }
    get hasUpcomingRows() {
        return this.upcomingRows.length > 0;
    }
    get hasHistoryRows() {
        return this.historyRows.length > 0;
    }
    get isEmpty() {
        return !this.isLoading && !this.rows.length;
    }
    get cardTitle() {
        return 'Scheduled Emails (' + this.rows.length + ')';
    }
    get historyTitle() {
        return 'History (' + this.historyRows.length + ')';
    }
    get cancelTargetLabel() {
        if (!this.cancelTarget) return '';
        return this.cancelTarget.subject || this.cancelTarget.name;
    }
    get cancelModalText() {
        return this.cancelTarget && this.cancelTarget.sendType === 'Recurring'
            ? 'This stops all future sends of this recurring email. This cannot be undone.'
            : 'The email will not be sent. This cannot be undone.';
    }

    loadSends() {
        this.isLoading = true;
        this.errorMessage = '';
        return getScheduledSendRows({ recordId: this.recordId || null })
            .then((result) => {
                this.rows = (result || []).map((r) => ({
                    ...r,
                    url: recordUrl(r.id),
                    templateUrl: recordUrl(r.templateId),
                    displaySubject: r.subject || r.name,
                    statusClass: STATUS_CLASS[r.status] || 'status-pill status-pill_inactive',
                    isRecurring: r.sendType === 'Recurring'
                }));
            })
            .catch((err) => {
                this.rows = [];
                this.errorMessage = err?.body?.message || 'Could not load scheduled emails.';
            })
            .finally(() => {
                this.isLoading = false;
            });
    }

    handleRefresh() {
        this.loadSends();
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

    handleOpenCancel(evt) {
        const id = evt.currentTarget.dataset.id;
        this.cancelTarget = this.rows.find((r) => r.id === id) || null;
        this.showCancelModal = !!this.cancelTarget;
    }

    handleCloseModal() {
        if (this.isCanceling) return;
        this.showCancelModal = false;
        this.cancelTarget = null;
    }

    handleModalKeydown(evt) {
        if (evt.key === 'Escape') this.handleCloseModal();
    }

    handleConfirmCancel() {
        if (!this.cancelTarget) return;
        this.isCanceling = true;
        const label = this.cancelTargetLabel;
        cancelScheduledSend({ scheduledSendId: this.cancelTarget.id })
            .then(() => {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Cancelled',
                        message: 'Scheduled email "' + label + '" was cancelled.',
                        variant: 'success'
                    })
                );
                this.isCanceling = false;
                this.handleCloseModal();
                return this.loadSends();
            })
            .catch((err) => {
                this.isCanceling = false;
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Error',
                        message: err?.body?.message || 'Failed to cancel the scheduled email.',
                        variant: 'error'
                    })
                );
            });
    }
}
