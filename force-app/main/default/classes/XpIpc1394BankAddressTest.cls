/**
 * IPC1394 Q12, the bank's address (25/11/2026, docs/claims-audit-2026-11-22/findings-raw.md, section N). With no
 * street the line began with ", " (", Ireland" on six real claims whose bank details were still to come). Only the
 * parts that have a value are joined now, with the same ", ", so a full address prints the same text as before: the
 * old join is rebuilt here and compared character for character.
 * The methods marked "before and after" pass on production's BP_IPC1394_Wrapper of 24/11/2026 03:07 UTC too.
 */
@IsTest
private class XpIpc1394BankAddressTest {

    private static Basic__c bank(String street, String town, String postcode, String country) {
        return new Basic__c(Bank_Address__c = street, Bank_City__c = town, Bank_Post_Code__c = postcode, Bank_Country__c = country);
    }

    private static String q12(Basic__c b) {
        return new BP_IPC1394_Wrapper.ApplicationDataWrapper(b).Q12;
    }

    // The join as production had it (BP_IPC1394_Wrapper of 24/11/2026), before the wrapper's line breaking
    private static String oldJoin(Basic__c app) {
        String line = '';
        if (String.isNotBlank(app.Bank_Address__c)) line = line + app.Bank_Address__c;
        if (String.isNotBlank(app.Bank_City__c)) line = line + ', ' + app.Bank_City__c;
        if (String.isNotBlank(app.Bank_Post_Code__c)) line = line + ', ' + app.Bank_Post_Code__c;
        if (String.isNotBlank(app.Bank_Country__c)) line = line + ', ' + app.Bank_Country__c;
        return line;
    }

    // before and after: a full address, short and long (the wrapper breaks a long one after a ", "), is the same text
    @IsTest
    static void aFullAddressPrintsAsBefore() {
        System.assertEquals('7/12 Dame Street, Dublin 2, D02 KX20, \nIreland', q12(bank('7/12 Dame Street', 'Dublin 2', 'D02 KX20', 'Ireland')));
        System.assertEquals('1 Main St, Cork, T12 X5Y6, Ireland', q12(bank('1 Main St', 'Cork', 'T12 X5Y6', 'Ireland')));
        List<Basic__c> full = new List<Basic__c>{
            bank('26 Marino Mart', 'DUBLIN', 'D03 R928', 'Ireland'),
            bank('12 Lower Castle Street', 'TRALEE', 'V92 W667', 'Ireland'),
            bank('12, 13 Lower O\'Connell Street', 'DUBLIN', 'D01 H302', 'Ireland'),
            bank('7-9, 7-9 Oliver Plunkett Street', 'MULLINGAR', 'N91 KNV6', 'Ireland'),
            bank('219 Crumlin Road', 'Dublin', 'CRUMLIN', 'Ireland'),
            bank('Level 5, 255 Pitt Street, Sydney NSW', 'Sydney', '2000', 'Australia'),
            bank('1 Main St', 'Cork', null, 'Ireland'),
            bank('1 Main St', null, null, 'Ireland'),
            bank('1 Main St', null, null, null)
        };
        for (Basic__c b : full) {
            String before = new BP_IPC1394_Wrapper.ApplicationDataWrapper(new Basic__c(Bank_Address__c = oldJoin(b))).Q12;
            System.assertEquals(before, q12(b), oldJoin(b));
        }
    }

    @IsTest
    static void noStreetNoLeadingComma() {
        System.assertEquals('Ireland', q12(bank(null, null, null, 'Ireland')));
        System.assertEquals('Ireland', q12(bank('   ', '', null, 'Ireland')));
        System.assertEquals('Dublin, Ireland', q12(bank(null, 'Dublin', null, 'Ireland')));
        System.assertEquals('D04 HX07, Ireland', q12(bank(null, null, 'D04 HX07', 'Ireland')));
        System.assertEquals('Dublin, D04 HX07', q12(bank(null, 'Dublin', 'D04 HX07', null)));
        System.assertEquals('Dublin', q12(bank(null, 'Dublin', null, null)));
    }

    // before and after
    @IsTest
    static void streetAndCountryOrNothing() {
        System.assertEquals('1 Main St, Ireland', q12(bank('1 Main St', null, null, 'Ireland')));
        System.assertEquals('', q12(bank(null, null, null, null)));
    }

    // The claim as the documents read it (BP_PortalUtils.getApplication), bank details still to come
    @IsTest
    static void aClaimWithOnlyTheBankCountry() {
        Contact c = new Contact(LastName = 'Kelly', Email = 'xp.q12.' + Crypto.getRandomInteger() + '@example.com');
        insert c;
        Basic__c b = BP_TestDataFactory.createBasic(c.Id, false);
        b.Bank_Address__c = null;
        b.Bank_City__c = null;
        b.Bank_Post_Code__c = null;
        b.Bank_Country__c = 'Ireland';
        insert b;
        System.assertEquals('Ireland', new BP_IPC1394_Wrapper.ApplicationDataWrapper(BP_PortalUtils.getApplication(b.Id)[0]).Q12);
        update new Basic__c(Id = b.Id, Bank_Address__c = '7/12 Dame Street', Bank_City__c = 'Dublin 2', Bank_Post_Code__c = 'D02 KX20');
        System.assertEquals('7/12 Dame Street, Dublin 2, D02 KX20, \nIreland', new BP_IPC1394_Wrapper.ApplicationDataWrapper(BP_PortalUtils.getApplication(b.Id)[0]).Q12);
    }
}