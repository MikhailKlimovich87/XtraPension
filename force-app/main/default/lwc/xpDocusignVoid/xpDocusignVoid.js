import { LightningElement, api } from 'lwc';
import { CloseActionScreenEvent } from 'lightning/actions';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import { RefreshEvent } from 'lightning/refresh';
import LOCALE from '@salesforce/i18n/locale';
import TIME_ZONE from '@salesforce/i18n/timeZone';
import load from '@salesforce/apex/XpDocuSignVoid.load';
import voidOne from '@salesforce/apex/XpDocuSignVoid.voidOne';
import finish from '@salesforce/apex/XpDocuSignVoid.finish';

// "Void DocuSign" on the Claim (24/11/2026): cancels the envelope out for signature, to correct and send a new one.
const DEFAULT_REASON = 'We need to correct a detail in your documents. A new version will follow shortly.';
const MAX = 200;

export default class XpDocusignVoid extends LightningElement {
    _recordId;
    loading = true;
    working = false;
    state;
    loadError;
    reason = DEFAULT_REASON;
    afterStatus;
    failed = [];

    // Claim: QC Approved / Pending Client. Application: where it was before sending / Pending Client (XpDocuSignVoid)
    get afterOptions() {
        return (this.state?.afterOptions ?? []).map((o) => ({ label: o.label, value: o.value }));
    }

    @api
    get recordId() {
        return this._recordId;
    }
    set recordId(value) {
        const first = !this._recordId && value;
        this._recordId = value;
        if (first) this.refresh();
    }

    async refresh() {
        this.loading = true;
        this.loadError = undefined;
        try {
            this.state = await load({ claimId: this._recordId });
            if (!this.afterStatus) this.afterStatus = this.state?.defaultAfter;
        } catch (e) {
            this.loadError = message(e);
        } finally {
            this.loading = false;
        }
    }

    get envelopes() {
        return (this.state?.envelopes ?? []).map((e) => ({
            ...e,
            when: e.sent ? new Intl.DateTimeFormat(LOCALE, { dateStyle: 'medium', timeStyle: 'short', timeZone: TIME_ZONE }).format(new Date(e.sent)) : 'date unknown',
            who: e.senderName || 'unknown sender'
        }));
    }

    get hasEnvelopes() {
        return this.envelopes.length > 0;
    }

    get nothingWaiting() {
        return !this.loading && !this.loadError && !this.hasEnvelopes;
    }

    get intro() {
        const which = this.envelopes.length > 1 ? 'These envelopes are' : 'This envelope is';
        return `${which} waiting for the client's signature. Voiding cancels it in DocuSign: the client can no longer sign it and gets an e-mail from DocuSign with the reason below.`;
    }

    get notOut() {
        return this.state && this.state.claimStatus !== 'Sent for eSignature';
    }

    get left() {
        return MAX - (this.reason ?? '').length;
    }

    get voidDisabled() {
        const r = (this.reason ?? '').trim();
        return this.working || !this.hasEnvelopes || !r || r.length > MAX;
    }

    get hasFailed() {
        return this.failed.length > 0;
    }

    handleReason(event) {
        this.reason = event.target.value;
    }

    handleAfter(event) {
        this.afterStatus = event.detail.value;
    }

    close() {
        this.dispatchEvent(new CloseActionScreenEvent());
    }

    // One envelope per call (the DocuSign package saves its own records inside each void), then finish reads from
    // DocuSign what is really voided and saves the record, the envelope rows and the Task.
    async handleVoid() {
        this.working = true;
        this.failed = [];
        const said = {};
        try {
            const tried = this.envelopes;
            for (const e of tried) {
                said[e.docuSignId] = await voidOne({ claimId: this._recordId, docuSignId: e.docuSignId, reason: this.reason });
            }
            const r = await finish({
                claimId: this._recordId,
                docuSignIds: tried.map((e) => e.docuSignId),
                reason: this.reason,
                afterStatus: this.afterStatus,
                startStatus: this.state?.claimStatus
            });
            await notifyRecordUpdateAvailable([{ recordId: this._recordId }]);
            this.dispatchEvent(new RefreshEvent());
            const voided = new Set(r.voidedIds || []);
            const notVoided = tried.filter((e) => !voided.has(e.docuSignId));
            if (!notVoided.length && !(r.stillWaiting || []).length) {
                this.toast('success', 'DocuSign voided', `The client gets DocuSign's void notice. Status now: ${r.claimStatus}.`);
                this.close();
                return;
            }
            this.failed = notVoided.map((e) => ({ ...e, key: e.docuSignId, error: said[e.docuSignId] || 'DocuSign still shows it waiting.' }));
            if (r.note) this.failed.push({ key: 'note', subject: 'DocuSign', error: r.note });
            this.toast(r.voided ? 'warning' : 'error', `${r.voided || 0} of ${tried.length} envelope(s) voided`, `Status: ${r.claimStatus}. See the dialog.`);
            await this.refresh();
        } catch (e) {
            this.toast('error', 'Not voided', message(e));
        } finally {
            this.working = false;
        }
    }

    toast(variant, title, text) {
        this.dispatchEvent(new ShowToastEvent({ variant, title, message: text }));
    }
}

function message(e) {
    return e?.body?.message || e?.message || 'Something went wrong.';
}