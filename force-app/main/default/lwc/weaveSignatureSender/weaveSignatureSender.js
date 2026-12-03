import { LightningElement, api, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import createSignatureRequest from '@salesforce/apex/WeaveSignatureAuraController.createSignatureRequest';
import getTemplateSignerRoles from '@salesforce/apex/WeaveSignatureAuraController.getTemplateSignerRoles';
import getTemplateDefaultDelivery from '@salesforce/apex/WeaveSignatureAuraController.getTemplateDefaultDelivery';
import getSignatureRequests from '@salesforce/apex/WeaveSignatureAuraController.getSignatureRequests';
import getInPersonSigningUrl from '@salesforce/apex/WeaveSignatureAuraController.getInPersonSigningUrl';

const SIGNING_MODE_OPTIONS = [
    { label: 'Parallel (all at once)', value: 'Parallel' },
    { label: 'Sequential (one at a time)', value: 'Sequential' }
];

const DELIVERY_EMAIL = 'Email';
const DELIVERY_IN_PERSON = 'In Person';

const DELIVERY_OPTIONS = [
    { label: 'Email', value: DELIVERY_EMAIL },
    { label: 'In Person', value: DELIVERY_IN_PERSON }
];

export default class WeaveSignatureSender extends LightningElement {
    @api templateId;
    @api sourceRecordId;
    @api contentVersionId;

    @track isOpen = false;
    @track signers = [];
    @track signingMode = 'Parallel';
    @track expiryDays = 30;
    @track isLoading = false;
    @track errorMessage = '';

    // In-person hand-off, shown in place of the form once the request has been created.
    @track handoffSigners = [];
    @track isHandoff = false;

    signingModeOptions = SIGNING_MODE_OPTIONS;
    deliveryOptions = DELIVERY_OPTIONS;
    _keyCounter = 0;
    _defaultDelivery = DELIVERY_EMAIL;

    get isSequential() { return this.signingMode === 'Sequential'; }
    get hasHandoff() { return this.isHandoff && this.handoffSigners.length > 0; }

    @api open() {
        this.isOpen = true;
        this.errorMessage = '';
        this._keyCounter = 0;
        this.signers = [];
        this.handoffSigners = [];
        this.isHandoff = false;
        this._defaultDelivery = DELIVERY_EMAIL;

        if (this.templateId) {
            getTemplateDefaultDelivery({ templateId: this.templateId })
                .then(d => { this._defaultDelivery = d === DELIVERY_IN_PERSON ? DELIVERY_IN_PERSON : DELIVERY_EMAIL; })
                .catch(() => { this._defaultDelivery = DELIVERY_EMAIL; })
                .finally(() => {
                    getTemplateSignerRoles({ templateId: this.templateId })
                        .then(rolesJson => { this._applySignerRoles(rolesJson); })
                        .catch(() => { this.addSigner(); });
                });
        } else {
            this.addSigner();
        }
    }

    _applySignerRoles(rolesJson) {
        try {
            const roles = rolesJson ? JSON.parse(rolesJson) : [];
            if (Array.isArray(roles) && roles.length) {
                const sorted = [...roles].sort((a, b) => (a.order || 1) - (b.order || 1));
                this.signers = sorted.map((r, i) => {
                    this._keyCounter++;
                    return {
                        key: this._keyCounter,
                        name: '',
                        email: '',
                        role: r.role || '',
                        signOrder: r.order || (i + 1),
                        displayOrder: i + 1,
                        deliveryMethod: this._defaultDelivery
                    };
                });
                if (sorted.length > 1) this.signingMode = 'Sequential';
                return;
            }
        } catch { /* fall through */ }
        this.addSigner();
    }

    addSigner() {
        this._keyCounter++;
        this.signers = [...this.signers, {
            key: this._keyCounter,
            name: '', email: '', role: '',
            signOrder: this.signers.length + 1,
            displayOrder: this.signers.length + 1,
            deliveryMethod: this._defaultDelivery
        }];
    }

    removeSigner(evt) {
        const idx = parseInt(evt.currentTarget.dataset.index, 10);
        const updated = this.signers.filter((_, i) => i !== idx);
        this.signers = updated.map((s, i) => ({ ...s, signOrder: i + 1, displayOrder: i + 1 }));
    }

    handleModeChange(evt)  { this.signingMode = evt.detail.value; }
    handleInputChange(evt) { this[evt.currentTarget.dataset.field] = evt.detail.value; }

    handleSignerChange(evt) {
        const idx   = parseInt(evt.currentTarget.dataset.index, 10);
        const field = evt.currentTarget.dataset.field;
        const value = field === 'signOrder' ? parseInt(evt.detail.value, 10) : evt.detail.value;
        this.signers = this.signers.map((s, i) => {
            return i === idx ? { ...s, [field]: value } : s;
        });
    }

    handleClose() {
        this.isOpen = false;
        this.isHandoff = false;
        this.handoffSigners = [];
    }

    clearError() { this.errorMessage = ''; }

    handleSend() {
        if (!this.validate()) return;
        this.isLoading = true;
        this.errorMessage = '';

        const signerInputs = this.signers.map(s => ({
            name: s.name,
            email: s.email,
            role: s.role,
            signOrder: s.signOrder,
            deliveryMethod: s.deliveryMethod || DELIVERY_EMAIL
        }));
        const emailCount = signerInputs.filter(s => s.deliveryMethod !== DELIVERY_IN_PERSON).length;
        const inPersonCount = signerInputs.length - emailCount;

        createSignatureRequest({
            templateId: this.templateId,
            sourceRecordId: this.sourceRecordId,
            contentVersionId: this.contentVersionId || null,
            signingMode: this.signingMode,
            expiryDays: parseInt(this.expiryDays, 10),
            signerInputsJson: JSON.stringify(signerInputs)
        })
        .then(requestId => {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Sent',
                message: this._sentMessage(emailCount, inPersonCount),
                variant: 'success'
            }));
            this.dispatchEvent(new CustomEvent('sent'));
            if (inPersonCount > 0 && requestId) {
                return this._loadHandoff(requestId);
            }
            this.isOpen = false;
            return null;
        })
        .catch(err => {
            this.errorMessage = err?.body?.message || 'Failed to send signature request.';
        })
        .finally(() => { this.isLoading = false; });
    }

    _sentMessage(emailCount, inPersonCount) {
        if (inPersonCount === 0) return 'Signature request sent to all signers.';
        if (emailCount === 0) return 'Request created. Hand your device to the signer to sign in person.';
        return `Invites emailed to ${emailCount} signer(s). ${inPersonCount} will sign in person.`;
    }

    // Reads the created request back so the hand-off list carries real signer Ids and the server's
    // view of whose turn it is, rather than anything guessed from the form.
    _loadHandoff(requestId) {
        return getSignatureRequests({ sourceRecordId: null, signatureRequestId: requestId })
            .then(result => {
                const req = Array.isArray(result) ? result[0] : null;
                const rows = this._extractSigners(req);
                const sequential = this._field(req, 'Signing_Mode__c') === 'Sequential';
                let turnTaken = false;
                this.handoffSigners = rows
                    .map(s => {
                        const open = ['Pending', 'Sent', 'Opened'].includes(this._field(s, 'Status__c'));
                        const isTurn = open && (!sequential || !turnTaken);
                        if (open && sequential) turnTaken = true;
                        return {
                            signerId: this._field(s, 'Id'),
                            name: this._field(s, 'Name'),
                            role: this._field(s, 'Role__c'),
                            delivery: this._field(s, 'Delivery_Method__c'),
                            ready: isTurn
                        };
                    })
                    .filter(s => s.delivery === DELIVERY_IN_PERSON)
                    .map(s => ({
                        ...s,
                        buttonLabel: s.ready ? 'Sign now' : 'Waiting for earlier signer',
                        disabled: !s.ready,
                        buttonClass: s.ready ? 'btn-dark' : 'btn-ghost'
                    }));
                this.isHandoff = this.handoffSigners.length > 0;
                if (!this.isHandoff) this.isOpen = false;
            })
            .catch(() => {
                // The request itself was created; only the convenience panel failed.
                this.errorMessage = 'Request created, but the in-person hand-off list could not be loaded. Open it from the Signature Requests card on this record.';
            });
    }

    // Subscriber orgs return namespaced keys (atlazweave__Status__c); accept either spelling.
    _field(obj, name) {
        if (!obj) return undefined;
        if (obj[name] !== undefined) return obj[name];
        const key = Object.keys(obj).find(k => k === name || k.endsWith(`__${name}`) || k.split('__').slice(1).join('__') === name);
        return key ? obj[key] : undefined;
    }

    _extractSigners(req) {
        if (!req) return [];
        const rel = this._field(req, 'Signers__r');
        if (!rel) return [];
        return Array.isArray(rel) ? rel : (rel.records || []);
    }

    handleSignInPerson(evt) {
        const signerId = evt.currentTarget.dataset.signerId;
        if (!signerId) return;
        this.isLoading = true;
        this.errorMessage = '';
        getInPersonSigningUrl({ signerId })
            .then(url => {
                if (url) window.open(url, '_blank', 'noopener');
            })
            .catch(err => {
                this.errorMessage = err?.body?.message || 'Could not open the in-person signing page.';
            })
            .finally(() => { this.isLoading = false; });
    }

    handleHandoffDone() {
        this.isOpen = false;
        this.isHandoff = false;
        this.handoffSigners = [];
    }

    validate() {
        if (!this.signers.length) { this.errorMessage = 'Add at least one signer.'; return false; }
        for (const s of this.signers) {
            if (!s.name?.trim())  { this.errorMessage = 'All signers need a name.'; return false; }
            if (!s.email?.trim()) { this.errorMessage = 'All signers need an email.'; return false; }
            if (!s.role?.trim())  { this.errorMessage = 'All signers need a role (must match a {{@Role}} tag in the template).'; return false; }
        }
        return true;
    }
}
