/**
 * Is the text kept in a NINO field of a claim a National Insurance number? (audit of 22-23/11/2026,
 * docs/claims-audit-2026-11-22/findings-raw.md, section J)
 *
 * The fields are free text: they hold "AB123456C", "ab 12 34 56 c", "AB-12-34-56-C", and also "NA", "none" or
 * "NOT KNOWN". One rule for every document that prints or reads them (IPCBR1 Q5 / Q24, IPC1394 Q5, the Client Summary's
 * "UK NINO?" and the DWP letter): the text in capitals, with everything that is not a letter or a digit taken out
 * (spaces, non-breaking spaces, dots, dashes), is a NINO when it is two letters, six digits and one letter. A temporary
 * number (TN070355F) counts. Nothing is ever written back to the claim.
 *
 * And one rule for how the documents print the question "ever had a UK NINO?" (owner's decisions of 23-24/11/2026):
 * answerToPrint. The answer is a picklist (Has_Nino__c / Partner_Has_Nino_values__c: Yes, Forgot, Never Had) beside an
 * old tick box (Claimant_hasNino__c / Partner_Has_Nino__c) that the forms set together with it and the Claim page
 * does not. The IPCBR1 (Q5a), the IPC1394 (Q5), the Client Summary and Missing Info all read this rule, so they agree.
 */
public class XpClaimNino {

    private static final Pattern SHAPE = Pattern.compile('[A-Z]{2}[0-9]{6}[A-Z]');

    /** The text in capitals without anything that is not a letter or a digit; '' for null. */
    public static String compact(String stored) {
        return stored == null ? '' : stored.toUpperCase().replaceAll('[^A-Z0-9]', '');
    }

    /** The NINO the text holds, as it is printed ("AB123456C"), or null when the text is not a NINO. */
    public static String asNino(String stored) {
        String text = compact(stored);
        return SHAPE.matcher(text).matches() ? text : null;
    }

    /**
     * "Ever had a UK NINO?" as the documents print it: 'Yes', 'Forgot', 'Never Had', or null when nobody answered.
     *  - "Forgot": Forgot.
     *  - "Yes": Yes, whatever the old tick box says (edited on the Claim page, the tick box stays as it was).
     *  - a real NINO in the field: Yes, with "Never Had" as with no answer. The number is the fact.
     *  - no answer and the old tick box on: Yes (the answer of a form saved before the picklist existed).
     *  - "Never Had" with no real NINO in the field: Never Had.
     *  - no answer, the old tick box off, no real NINO: null. Nobody said "No": no box is ticked, Missing Info asks.
     */
    public static String answerToPrint(String answer, Boolean oldTickBox, String stored) {
        if (answer == 'Forgot' || answer == 'Yes') return answer;
        if (asNino(stored) != null) return 'Yes';
        if (answer == 'Never Had') return answer;
        return oldTickBox == true ? 'Yes' : null;
    }
}