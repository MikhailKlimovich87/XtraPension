// When the "Nothing to claim" banner shows and what it says. Separate from the component so it can be tested outside
// Salesforce (salesforce/claims-qc-call-2611-page/tests/nothingToClaim.test.mjs).
// Estimate__c is written every 10 minutes by the automation claims-claim-size: "Nothing to claim" (sometimes with
// " (New State Pension)") or "No claim: <reason>" when the calculator gives nothing with the details on the claim.

// The claim is over: no banner
export const CLOSED = ['Deposit Refund', 'Closed'];

export function saysNothing(estimate) {
    const t = String(estimate || '').trim().toLowerCase();
    return t.startsWith('nothing to claim') || t.startsWith('no claim');
}

export function showBanner(status, estimate) {
    return saysNothing(estimate) && !CLOSED.includes(status);
}

/** The words in brackets: the reason a "No claim: ..." estimate carries, then the Estimate Note. */
export function why(estimate, note) {
    const parts = [];
    const e = String(estimate || '').trim();
    if (/^no claim/i.test(e)) parts.push(e.replace(/[.\s]+$/, ''));
    const n = String(note || '').trim();
    if (n) parts.push(n.replace(/[.\s]+$/, ''));
    return parts.join('. ');
}

export function bannerText(estimate, note) {
    const w = why(estimate, note);
    return `With the details on this claim the estimate gives nothing${w ? ` (${w})` : ''}. Do not send it to Agent Check: check it with the client, the sales agent and John, and refund the deposit if confirmed.`;
}