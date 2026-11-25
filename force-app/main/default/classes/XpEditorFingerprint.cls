/**
 * What the IPCBR1 Editor and the IPC1394 Editor (screen flows on the Claim) are about to write, as one fingerprint.
 *
 * A Save in those editors writes back everything the screen loaded when it opened, so a change made elsewhere in the
 * meantime was undone without a word (audit of 20 Nov 2026). The flow takes this fingerprint when the editor opens and
 * again when Save is pressed: different = the claim changed under the editor, nothing is saved.
 *
 * The first version (21 Nov 2026) compared the claim's LastModifiedDate. Two things were wrong with it (audit of
 * 22 Nov 2026): the editor's own "rebuild the PDF" job saves the claim (country codes, missing info), so the second
 * Save in a row was refused; and the rows of UK addresses, UK employers and countries have no effect on the claim's
 * date, so a row corrected in Lived & Worked was still overwritten. The fingerprint is made only of what the editor
 * writes: the claim fields the flow names, and for the IPCBR1 the rows it writes back. Fields a job derives
 * (country and state codes, Country_Type__c) are not in it.
 */
public with sharing class XpEditorFingerprint {

    // What the IPCBR1 Editor writes on each row (flow IPCBR1_Editor: set_Employer, Partner_set_Employer,
    // Set_Address_employer and set_country)
    private static final List<String> COMPANY_FIELDS = new List<String>{
        'Name', 'Country__c', 'Address1__c', 'Address2__c', 'City__c', 'Postcode__c', 'From_Date__c', 'To_Date__c', 'Is_Partner__c', 'Is_Addresses__c'
    };
    private static final List<String> COUNTRY_FIELDS = new List<String>{
        'Name', 'From_date__c', 'To_Date__c', 'Social_Security_Number__c', 'Is_Live_Here_Now__c', 'Is_Partner__c'
    };

    public class FingerprintException extends Exception {}

    public class Request {
        @InvocableVariable(label='Claim Id' required=true)
        public Id claimId;
        @InvocableVariable(label='Claim fields the editor writes, comma separated' required=true)
        public String fields;
        @InvocableVariable(label='Also the UK addresses, UK employers and countries rows (IPCBR1)')
        public Boolean withRows;
    }

    public class Result {
        @InvocableVariable(label='Fingerprint')
        public String fingerprint;
    }

    @InvocableMethod(label='Claim editor: fingerprint of what the editor writes' description='Taken when an editor opens and again on Save; different means the claim changed in between.')
    public static List<Result> take(List<Request> requests) {
        List<Result> results = new List<Result>();
        for (Request request : requests) {
            Result result = new Result();
            result.fingerprint = of(request.claimId, request.fields, request.withRows == true);
            results.add(result);
        }
        return results;
    }

    @TestVisible
    private static String of(Id claimId, String fieldList, Boolean withRows) {
        // Only real fields of the claim, each once, in a fixed order
        Map<String, Schema.SObjectField> known = Schema.SObjectType.Basic__c.fields.getMap();
        Set<String> wanted = new Set<String>();
        for (String name : (fieldList == null ? '' : fieldList).split(',')) {
            name = name.trim();
            if (name == '') {
                continue;
            }
            // A name that is not a field means the flow and the claim are out of step: better no editor than a
            // check that quietly leaves a field out
            if (!known.containsKey(name.toLowerCase())) {
                throw new FingerprintException('"' + name + '" is not a field of the claim: the editor cannot check what it is about to save. Tell tech.');
            }
            wanted.add(known.get(name.toLowerCase()).getDescribe().getName());
        }
        List<String> names = new List<String>(wanted);
        names.sort();
        List<String> parts = new List<String>();
        Id id = claimId;
        for (SObject claim : Database.query('SELECT Id' + (names.isEmpty() ? '' : ', ' + String.join(names, ', ')) + ' FROM Basic__c WHERE Id = :id')) {
            parts.add(line(claim, names));
        }
        if (withRows) {
            parts.add('companies');
            for (SObject row : Database.query('SELECT Id, ' + String.join(COMPANY_FIELDS, ', ') + ' FROM Claimant_Company__c WHERE Basic__c = :id ORDER BY Id')) {
                parts.add(row.Id + ' ' + line(row, COMPANY_FIELDS));
            }
            parts.add('countries');
            for (SObject row : Database.query('SELECT Id, ' + String.join(COUNTRY_FIELDS, ', ') + ' FROM Claimant_Country_lived__c WHERE Basic__c = :id ORDER BY Id')) {
                parts.add(row.Id + ' ' + line(row, COUNTRY_FIELDS));
            }
        }
        return EncodingUtil.convertToHex(Crypto.generateDigest('SHA-256', Blob.valueOf(String.join(parts, '\n'))));
    }

    // Empty and null are the same answer: a text box left empty saves null
    private static String line(SObject record, List<String> names) {
        List<String> values = new List<String>();
        for (String name : names) {
            Object value = record.get(name);
            String text = value == null ? '' : String.valueOf(value).trim();
            values.add(name + '=' + text.length() + ':' + text);
        }
        return String.join(values, '|');
    }
}