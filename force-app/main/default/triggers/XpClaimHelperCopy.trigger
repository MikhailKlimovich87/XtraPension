/** An e-mail of ours to a claim's client that leaves the helper out: the helper is sent a copy (XpClaimHelperCopy). */
trigger XpClaimHelperCopy on EmailMessage (after insert, after update) {
    XpClaimHelperCopy.onEmails(Trigger.new, Trigger.isUpdate ? Trigger.oldMap : null);
}