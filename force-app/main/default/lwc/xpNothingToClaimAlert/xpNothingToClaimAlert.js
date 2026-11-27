import { LightningElement, api, wire } from 'lwc';
import { getRecord, getFieldValue } from 'lightning/uiRecordApi';
import STATUS from '@salesforce/schema/Basic__c.Status__c';
import ESTIMATE from '@salesforce/schema/Basic__c.Estimate__c';
import ESTIMATE_NOTE from '@salesforce/schema/Basic__c.Estimate_Note__c';
import { showBanner, bannerText } from './nothingToClaim';

// Red banner at the top of the Claim page when the estimate with the claim's details gives nothing (QC call of
// 26/11/2026, John: "we need some big flag for this guy in red... Maria and Fiona should never see this").
// The validation rule Basic__c.Nothing_To_Claim_Not_To_QC stops the claim going to Agent Check / QC Approved.
// Estimate fields are optional: someone without read access to them simply gets no banner.
export default class XpNothingToClaimAlert extends LightningElement {
    @api recordId;
    status;
    estimate;
    note;

    @wire(getRecord, { recordId: '$recordId', fields: [STATUS], optionalFields: [ESTIMATE, ESTIMATE_NOTE] })
    wiredClaim({ data }) {
        if (!data) return;
        this.status = getFieldValue(data, STATUS);
        this.estimate = getFieldValue(data, ESTIMATE);
        this.note = getFieldValue(data, ESTIMATE_NOTE);
    }

    get show() {
        return showBanner(this.status, this.estimate);
    }

    get text() {
        return bannerText(this.estimate, this.note);
    }
}