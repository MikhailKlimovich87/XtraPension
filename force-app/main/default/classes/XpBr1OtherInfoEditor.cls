/**
 * IPCBR1 Editor: ONE box for the whole of "Other information" (page 13), as John asked on the QC training call of
 * 23/11/2026 ("have that as one text field, and then everything is populated one on top of the other").
 *
 * The text of that box is built from the claim (ten fixed notes, then a block per question that overflowed:
 * BP_BR1_Wrapper). The editor shows it whole and lets the QC agent change it:
 *   mode "read"  before the screen: the text that will print (the one typed earlier, else the automatic one);
 *   mode "save"  after the claim is updated: stores what was typed in Basic__c.BR1_Other_Information__c, which the
 *                IPCBR1 then prints as it is.
 * Nothing is stored when the box was left as it opened (the automatic text keeps following the claim), when it was
 * emptied, or when it reads the same as the automatic text.
 */
public with sharing class XpBr1OtherInfoEditor {

    public class Request {
        @InvocableVariable(required=true)
        public Id recordId;

        @InvocableVariable(required=true description='read or save')
        public String mode;

        @InvocableVariable(description='save: the text in the box now')
        public String text;

        @InvocableVariable(description='save: the text the box opened with')
        public String shown;
    }

    public class Result {
        @InvocableVariable
        public String text;

        @InvocableVariable(description='true when the text was typed in the editor, false when it is the automatic one')
        public Boolean typed;
    }

    @InvocableMethod(label='IPCBR1 Editor: Other information (read / save)')
    public static List<Result> run(List<Request> requests) {
        List<Result> results = new List<Result>();
        for (Request request : requests) {
            results.add(request.mode == 'save' ? save(request.recordId, request.text, request.shown) : read(request.recordId));
        }
        return results;
    }

    /** What the IPCBR1 prints in Other information now. */
    public static Result read(Id claimId) {
        Result result = new Result();
        String typedText = typedText(claimId);
        result.typed = String.isNotBlank(typedText);
        result.text = result.typed ? typedText : automatic(claimId);
        return result;
    }

    public static Result save(Id claimId, String text, String shown) {
        String now = clean(text);
        // Left as it opened: nothing to do. A text typed earlier stays; with none, the automatic text keeps following
        // the claim (what was changed in the other boxes of the editor is already in it).
        if (now == clean(shown)) return read(claimId);
        String store = String.isBlank(now) || now == clean(automatic(claimId)) ? null : now;
        if (store != typedText(claimId)) {
            update new Basic__c(Id = claimId, BR1_Other_Information__c = store);
        }
        return read(claimId);
    }

    /** Other information as the claim's data makes it, whatever was typed in the editor. */
    public static String automatic(Id claimId) {
        List<Basic__c> claims = BP_PortalUtils.getApplication(claimId);
        if (claims.isEmpty()) return '';
        return new BP_BR1_Wrapper.ApplicationDataWrapper(claims[0]).q64Automatic;
    }

    private static String typedText(Id claimId) {
        List<Basic__c> rows = [SELECT BR1_Other_Information__c FROM Basic__c WHERE Id = :claimId LIMIT 1];
        return rows.isEmpty() ? null : rows[0].BR1_Other_Information__c;
    }

    // The same text with Windows line ends, or spaces at the end of a line, is the same text
    @TestVisible
    private static String clean(String value) {
        if (value == null) return '';
        return value.replace('\r\n', '\n').replace('\r', '\n').replaceAll('[ \\t]+\\n', '\n').trim();
    }
}