import { LightningElement, api } from 'lwc';
import { CloseActionScreenEvent } from 'lightning/actions';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import cancelSignatureRequest from '@salesforce/apex/WeaveSignatureAuraController.cancelSignatureRequest';

export default class WeaveCancelSignatureAction extends LightningElement {
    @api recordId;

    reason = '';
    isLoading = false;
    errorMessage = '';

    handleReasonChange(evt) {
        this.reason = evt.detail.value;
    }

    handleClose() {
        this.dispatchEvent(new CloseActionScreenEvent());
    }

    handleCancelRequest() {
        const input = this.template.querySelector('lightning-textarea');
        if (!input.reportValidity()) {
            return;
        }
        this.errorMessage = '';
        this.isLoading = true;
        cancelSignatureRequest({ requestId: this.recordId, cancelReason: this.reason })
            .then(() => {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Canceled',
                        message: 'Signature request canceled.',
                        variant: 'success'
                    })
                );
                notifyRecordUpdateAvailable([{ recordId: this.recordId }]);
                this.dispatchEvent(new CloseActionScreenEvent());
            })
            .catch((err) => {
                this.errorMessage = err?.body?.message || 'Failed to cancel the request.';
            })
            .finally(() => {
                this.isLoading = false;
            });
    }
}
