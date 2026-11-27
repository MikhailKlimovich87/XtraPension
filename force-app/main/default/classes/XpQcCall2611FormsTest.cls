/**
 * QC training call of 26/11/2026 (salesforce/claims-qc-call-2611-forms/README.md): what changed on the IPCBR1, the
 * IPC1394 and the Client Summary. The case of the call was C05519; the rows below copy its shape.
 */
@IsTest
private class XpQcCall2611FormsTest {

    private static Basic__c newClaim(Map<String, Object> fields) {
        Contact c = new Contact(LastName = 'Testclaim', Email = 'xp.qc2611.' + Crypto.getRandomInteger() + '@example.com');
        insert c;
        Basic__c b = BP_TestDataFactory.createBasic(c.Id, false);
        b.Email__c = c.Email;
        b.First_Name__c = 'Ann';
        b.Claimant_Middle_Name__c = 'Rose';
        b.Last_Name__c = 'Testclaim';
        b.Claimant_title__c = 'Mrs';
        b.Claimant_dob__c = Date.newInstance(1944, 3, 10);
        b.Claimant_address1__c = 'Main Street';
        b.Claimant_address2__c = 'Oranmore';
        b.Claimant_City__c = 'Galway';
        b.Current_Address_Abroad_State_Name__c = 'Galway';
        b.Current_Address_Abroad_Country_Name__c = 'Ireland';
        b.Eircode__c = 'H91 AB12';
        b.Claimant_marital_Status__c = 'Married';
        b.Partner_Title__c = 'Mr';
        b.Partner_First_Name__c = 'Peter';
        b.Partner_Surname__c = 'Testclaim';
        b.Claimant_ever_Lived_UK__c = true;
        b.Claimant_Ever_Worked_UK__c = true;
        for (String f : fields.keySet()) b.put(f, fields.get(f));
        insert b;
        return b;
    }

    private static BP_BR1_Wrapper.ApplicationDataWrapper br1(Id claimId) {
        return new BP_BR1_Wrapper.ApplicationDataWrapper(BP_PortalUtils.getApplication(claimId)[0]);
    }

    private static BP_ClientSummaryPdfController summary(Id claimId) {
        Test.setCurrentPage(Page.BP_Client_Summary);
        ApexPages.currentPage().getParameters().put('id', claimId);
        return new BP_ClientSummaryPdfController();
    }

    private static Claimant_Company__c row(Id claimId, Boolean address, String name, String line1, String line2, String city, String postcode,
            String country, Date fromDate, Date toDate) {
        return new Claimant_Company__c(Basic__c = claimId, Name = address ? 'United Kingdom' : name, Is_Addresses__c = address,
            Is_Partner__c = false, Address1__c = line1, Address2__c = line2, City__c = city, Postcode__c = postcode,
            Country__c = country, From_Date__c = fromDate, To_Date__c = toDate);
    }

    private static Date d(Integer y, Integer m, Integer day) {
        return Date.newInstance(y, m, day);
    }

    // ---------------------------------------------------------------- XpUkAddressPrint

    @IsTest
    static void ukCountryIsLeftOutAndTheOthersStay() {
        for (String uk : new List<String>{ 'United Kingdom', 'UNITED KINGDOM', 'UK', 'U.K.', 'uk ', 'Great Britain', 'GB' }) {
            System.assertEquals(null, XpUkAddressPrint.countryToPrint(uk), uk);
        }
        for (String other : new List<String>{ 'Isle of Man', 'Northern Ireland', 'England', 'Ireland', 'Australia' }) {
            System.assertEquals(other, XpUkAddressPrint.countryToPrint(other), other);
        }
        System.assertEquals(null, XpUkAddressPrint.countryToPrint(null));
    }

    @IsTest
    static void address2ThatRepeatsTheTownIsLeftOut() {
        System.assertEquals(null, XpUkAddressPrint.address2ToPrint('LONDON', 'London'));
        System.assertEquals(null, XpUkAddressPrint.address2ToPrint(' London ', 'LONDON'));
        System.assertEquals('Kentish Town', XpUkAddressPrint.address2ToPrint('Kentish Town', 'London'));
        System.assertEquals('London', XpUkAddressPrint.address2ToPrint('London', null));
        System.assertEquals(null, XpUkAddressPrint.address2ToPrint(null, 'London'));
    }

    @IsTest
    static void danglingSectorDigitIsLeftOut() {
        System.assertEquals('NW5', XpUkAddressPrint.postcodeToPrint('NW5 2', 'United Kingdom'));
        System.assertEquals('CV37', XpUkAddressPrint.postcodeToPrint('CV37 0', 'United Kingdom'));
        System.assertEquals('nw5', XpUkAddressPrint.postcodeToPrint(' nw5  2 ', null));
        System.assertEquals('NW5', XpUkAddressPrint.postcodeToPrint('NW5 2A', 'UK'));
        System.assertEquals('IM1', XpUkAddressPrint.postcodeToPrint('IM1 1', 'Isle of Man'));
        // whole postcodes, the first part alone, "NA" and anything else as stored
        for (String kept : new List<String>{ 'NW5 2AB', 'WC1H 9EU', 'NW5', 'S35', 'NA', 'N/A', 'NOT KNOWN', 'D11', 'B11 1AA' }) {
            System.assertEquals(kept, XpUkAddressPrint.postcodeToPrint(kept, 'United Kingdom'), kept);
        }
        // a postcode of another country is never touched
        System.assertEquals('K1A 0', XpUkAddressPrint.postcodeToPrint('K1A 0', 'Canada'));
        System.assertEquals(null, XpUkAddressPrint.postcodeToPrint(null, 'United Kingdom'));
    }

    // ---------------------------------------------------------------- IPCBR1 Q16

    @IsTest
    static void timeWorkedInsideTheTimeLivedIsPrintedOnce() {
        // C05519: lived and worked 02/01/1962 - 01/08/1969
        Basic__c same = newClaim(new Map<String, Object>{
            'Claimant_lived_UK_From__c' => d(1962, 1, 2), 'Claimant_lived_UK_to__c' => d(1969, 8, 1),
            'Claimant_worked_UK_From__c' => d(1962, 1, 2), 'Claimant_worked_UK_To__c' => d(1969, 8, 1)
        });
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(same.Id);
        System.assertEquals('02/01/1962', w.q16a);
        System.assertEquals('01/08/1969', w.q16b);
        System.assertEquals('', w.q16c);
        System.assertEquals('', w.q16d);

        // inside
        System.assertEquals(true, w.workedInsideLived(d(1962, 1, 2), d(1969, 8, 1), d(1963, 9, 15), d(1968, 9, 15)));
        // more time before or after: kept
        System.assertEquals(false, w.workedInsideLived(d(1962, 1, 2), d(1969, 8, 1), d(1961, 1, 1), d(1968, 9, 15)));
        System.assertEquals(false, w.workedInsideLived(d(1962, 1, 2), d(1969, 8, 1), d(1963, 1, 1), d(1970, 1, 1)));
        // a date missing: kept, as before
        System.assertEquals(false, w.workedInsideLived(null, d(1969, 8, 1), d(1963, 1, 1), d(1968, 1, 1)));
        System.assertEquals(false, w.workedInsideLived(d(1962, 1, 2), d(1969, 8, 1), d(1963, 1, 1), null));
    }

    @IsTest
    static void timeWorkedBeyondTheTimeLivedIsKept() {
        Basic__c b = newClaim(new Map<String, Object>{
            'Claimant_lived_UK_From__c' => d(1962, 1, 2), 'Claimant_lived_UK_to__c' => d(1969, 8, 1),
            'Claimant_worked_UK_From__c' => d(1962, 1, 2), 'Claimant_worked_UK_To__c' => d(1972, 1, 1)
        });
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        System.assertEquals('02/01/1962', w.q16c);
        System.assertEquals('01/01/1972', w.q16d);
    }

    // ---------------------------------------------------------------- IPCBR1 UK addresses (C05519)

    @IsTest
    static void ukAddressesPrintWithoutTheCountryOrTheTownTwice() {
        Basic__c b = newClaim(new Map<String, Object>{ 'Work_In_UK_during_2_years__c' => true });
        insert new List<Claimant_Company__c>{
            row(b.Id, true, null, 'Lupton Street', 'Kentish Town', 'London', 'NW5 2', 'United Kingdom', d(1965, 9, 15), d(1968, 9, 15)),
            row(b.Id, true, null, 'Tavistock Hotel', '48-55 Tavistock Square', 'London', 'WC1H 9EU', 'United Kingdom', d(1963, 9, 15), d(1965, 9, 15)),
            row(b.Id, true, null, 'Allen Hall, Allen Court', '1 Cromwell Range', 'Manchester', 'M14 6FQ', 'United Kingdom', d(1962, 1, 2), d(1962, 9, 15)),
            row(b.Id, false, 'Tavistock Hotel', '48- 55 Tavistock Square', 'London', 'London', 'WC1H 9EU', 'United Kingdom', d(1963, 9, 15), d(1965, 9, 15)),
            row(b.Id, false, 'Marks & Spencer', 'Camden High Street', 'Camden', 'London', 'NW1', 'United Kingdom', d(1965, 9, 15), d(1968, 9, 15)),
            row(b.Id, false, 'Allen Hall', 'Allen Court', '1 Cromwell Range', 'Manchester', 'M14 6FQ', 'United Kingdom', d(1962, 1, 15), d(1962, 9, 15)),
            row(b.Id, false, 'Moorfields Eye Hospital', '162 City Rd', 'London', 'London', 'EC1V 2PD', 'United Kingdom', d(1962, 9, 15), d(1963, 9, 15))
        };
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        String printed = JSON.serialize(w);
        System.assert(!printed.containsIgnoreCase('United Kingdom'), printed);

        // Q15, the first two addresses (in the order they came)
        Map<String, List<String>> q15 = new Map<String, List<String>>{
            w.q15a => new List<String>{ w.q15b, w.q15c, w.q15d }, w.q15g => new List<String>{ w.q15h, w.q15i, w.q15j }
        };
        for (String line1 : q15.keySet()) {
            List<String> rest = q15.get(line1);
            if (line1 == 'Lupton Street') {
                System.assertEquals(new List<String>{ 'Kentish Town', 'London', 'NW5' }, rest);
            } else if (line1 == 'Tavistock Hotel') {
                System.assertEquals(new List<String>{ '48-55 Tavistock Square', 'London', 'WC1H 9EU' }, rest);
            }
        }

        // Q18: the employer whose Address 2 is the town prints the town once, on the line under the street
        List<List<String>> q18 = new List<List<String>>{
            new List<String>{ w.q18a, w.q18b, w.q18c, w.q18d }, new List<String>{ w.q18h, w.q18i, w.q18j, w.q18k }
        };
        Boolean sawTavistock = false;
        for (List<String> employer : q18) {
            if (employer[0] == 'Tavistock Hotel, 48- 55 Tavistock Square') {
                sawTavistock = true;
                System.assertEquals('London', employer[1]);
                System.assertEquals('', employer[2]);
                System.assertEquals('WC1H 9EU', employer[3]);
            }
        }
        System.assert(sawTavistock || w.q64.contains('Tavistock Hotel, 48- 55 Tavistock Square, London, WC1H 9EU, 15/09/1963 - 15/09/1965'), w.q64);

        // the rows of Other information: no country, the town once, "from - to"
        System.assert(w.q64.contains('Moorfields Eye Hospital, 162 City Rd, London, EC1V 2PD, 15/09/1962 - 15/09/1963')
            || w.q50a == 'Moorfields Eye Hospital, 162 City Rd' || w.q18a == 'Moorfields Eye Hospital, 162 City Rd'
            || w.q18h == 'Moorfields Eye Hospital, 162 City Rd', w.q64);
        String q15More = w.q64.substringAfter('Q15 - Additional Info: \n\n').substringBefore('===================');
        System.assert(q15More.contains(' - '), q15More);
        System.assert(!q15More.contains('London, London'), q15More);
        System.assert(Pattern.matches('(?s)UK address: .*\\d{2}/\\d{2}/\\d{4} - \\d{2}/\\d{2}/\\d{4}\\s*', q15More), q15More);
        String q18More = w.q64.substringAfter('Q18 - Additional Info: \n\n').substringBefore('===================');
        System.assert(Pattern.matches('(?s)(Employer \\d: [^\\n]*\\d{2}/\\d{2}/\\d{4} - \\d{2}/\\d{2}/\\d{4}\\n\\n)+', q18More), q18More);
        System.assert(!w.q64.contains('London, London'), w.q64);

        // Q50: the two jobs that ended last, no country
        System.assert(String.isNotBlank(w.q50a), 'Q50 is filled when Q49 is Yes');
        System.assert(!(w.q50b + w.q50c + w.q50i + w.q50j).containsIgnoreCase('kingdom'));
    }

    @IsTest
    static void husbandsUkRowsPrintWithoutTheCountry() {
        Basic__c b = newClaim(new Map<String, Object>());
        Claimant_Company__c his = row(b.Id, true, null, '9 Hill Road', 'Leeds', 'Leeds', 'LS1 1', 'United Kingdom', d(1960, 1, 1), d(1961, 12, 31));
        his.Is_Partner__c = true;
        Claimant_Company__c manx = row(b.Id, true, null, '2 Quay', null, 'Douglas', 'IM1 1AA', 'Isle of Man', d(1962, 1, 1), d(1963, 12, 31));
        manx.Is_Partner__c = true;
        insert new List<Claimant_Company__c>{ his, manx };
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        System.assert(w.q64.contains('9 Hill Road, Leeds, LS1, from 01/01/1960 to 31/12/1961'), w.q64);
        System.assert(w.q64.contains('2 Quay, Douglas, IM1 1AA, Isle of Man, from 01/01/1962 to 31/12/1963'), w.q64);
    }

    // ---------------------------------------------------------------- IPCBR1 Q54

    @IsTest
    static void q54SaysSeeNotesWhenTheTwoPensionsDiffer() {
        Basic__c same = newClaim(new Map<String, Object>{
            'Is_Your_Partner_Currently_Get_Pension__c' => true,
            'isYourPartnerCurrentlyGetPensionText__c' => 'Claimant: Irish State Pension (Contributory)\nHusband: Irish State Pension (Contributory)'
        });
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(same.Id);
        System.assertEquals('Irish State Pension (Contributory)', w.q54a);
        System.assertEquals(true, w.q54b_you);
        System.assertEquals(true, w.q54b_partner);
        System.assert(String.isBlank(w.q54c), 'reference number left blank: ' + w.q54c);

        Basic__c differ = newClaim(new Map<String, Object>{
            'Is_Your_Partner_Currently_Get_Pension__c' => true,
            'isYourPartnerCurrentlyGetPensionText__c' => 'Claimant: Irish State Pension (Contributory)\nHusband: Irish State Pension (Non-Contributory)'
        });
        w = br1(differ.Id);
        System.assertEquals('See notes', w.q54a);
        System.assertEquals(true, w.q54b_you);
        System.assertEquals(true, w.q54b_partner);
        System.assert(String.isBlank(w.q54c));
        System.assert(w.q64.contains('Q54 - Additional Info: \n\nClaimant: Irish State Pension (Contributory)\nHusband: Irish State Pension (Non-Contributory)'), w.q64);
        System.assertEquals('Dept of Social Protection', w.q54d);

        // too long for the box
        System.assertEquals('See notes', w.forOneLineBox('Old Age Pension from the Department of Social Protection'));
        // the same name typed with other spaces or capitals is the same pension
        System.assertEquals('Irish State Pension', w.localPensionName('Irish State Pension', 'irish state  pension'));
    }

    // ---------------------------------------------------------------- IPCBR1 Other information

    @IsTest
    static void otherInformationHasNoHeadingAndTheNewNoteSeven() {
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(newClaim(new Map<String, Object>()).Id);
        System.assert(w.q64.startsWith(' 1 - Certified copies of ID'), w.q64);
        System.assert(!w.q64.contains('Please note'), w.q64);
        System.assert(w.q64.contains('\n\n 7 - Verify if inherited Additional Pension / SERPS / Graduated Retirement Benefit is due, where applicable.\n\n 8 - '), w.q64);
        System.assert(!w.q64.contains('Clarify'), w.q64);
        System.assertEquals(w.q64, w.q64Automatic);
        System.assert(BP_BR1_Wrapper.NOTE_7 != BP_BR1_Wrapper.OLD_NOTE_7);
    }

    // ---------------------------------------------------------------- IPCBR1 Q55-Q63

    @IsTest
    static void countriesArePrintedInDateOrder() {
        Basic__c b = newClaim(new Map<String, Object>());
        insert new List<Claimant_Country_lived__c>{
            new Claimant_Country_lived__c(Basic__c = b.Id, Name = 'Ireland', From_date__c = d(1969, 8, 1), Is_Live_Here_Now__c = true,
                Social_Security_Number__c = '4485590S'),
            new Claimant_Country_lived__c(Basic__c = b.Id, Name = 'Australia', Social_Security_Number__c = 'NA'),
            new Claimant_Country_lived__c(Basic__c = b.Id, Name = 'Ireland', From_date__c = d(1944, 3, 10), To_Date__c = d(1962, 1, 1),
                Social_Security_Number__c = '4485590S')
        };
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        System.assertEquals('Ireland', w.q56);
        System.assertEquals('10/03/1944', w.q57);
        System.assertEquals('01/01/1962', w.q57a);
        System.assertEquals('Ireland', w.q60);
        System.assertEquals('01/08/1969', w.q61a);
        System.assertEquals('CURRENT', w.q61b);
        // the one with no date goes last, to Other information
        System.assert(w.q64.contains('Country 3: Australia'), w.q64);
        System.assertEquals('Australia', w.contryLivedList[2].Name);

        // the Client Summary lists them in the same order
        BP_ClientSummaryPdfController ctrl = summary(b.Id);
        System.assertEquals(d(1944, 3, 10), ctrl.client.ClaimantCountrieslived__r[0].From_date__c);
        System.assertEquals('Australia', ctrl.client.ClaimantCountrieslived__r[2].Name);
    }

    // ---------------------------------------------------------------- IPC1394

    @IsTest
    static void ipc1394PostcodeRuleOnlyForTheUk() {
        Basic__c b = newClaim(new Map<String, Object>{ 'Bank_Post_Code__c' => 'NW5 2', 'Bank_Country__c' => 'United Kingdom' });
        BP_IPC1394_Wrapper.ApplicationDataWrapper w = new BP_IPC1394_Wrapper.ApplicationDataWrapper(BP_PortalUtils.getApplication(b.Id)[0]);
        System.assert(w.Q12.contains('NW5, United Kingdom') && !w.Q12.contains('NW5 2'), w.Q12);
        System.assert(w.Q10.contains('H91 AB12'), w.Q10);
        System.assertEquals('K1A 0', w.ukPostcode('K1A 0', 'Canada'));
        System.assertEquals('NW5 2', w.ukPostcode('NW5 2', null));
        System.assertEquals('NW5', w.ukPostcode('NW5 2', 'UK'));
    }

    // ---------------------------------------------------------------- Client Summary

    @IsTest
    static void summaryPrintsCountyAndUkRowsTheFormsWay() {
        Basic__c b = newClaim(new Map<String, Object>{ 'Partner_same_as_claimant__c' => true });
        insert new List<Claimant_Company__c>{
            row(b.Id, true, null, 'Lupton Street', 'Kentish Town', 'London', 'NW5 2', 'United Kingdom', d(1965, 9, 15), d(1968, 9, 15)),
            row(b.Id, false, 'Moorfields Eye Hospital', '162 City Rd', 'London', 'London', 'EC1V 2PD', 'United Kingdom', d(1962, 9, 15), d(1963, 9, 15))
        };
        BP_ClientSummaryPdfController ctrl = summary(b.Id);
        System.assertEquals('County Galway', ctrl.claimantState);
        System.assertEquals('County Galway', ctrl.partnerState, 'same address as the claimant');
        System.assertEquals('Lupton Street, Kentish Town, London, NW5', ctrl.ukAddresses[0].address);
        System.assertEquals('162 City Rd, London, EC1V 2PD', ctrl.ukEmployers[0].address);

        update new Basic__c(Id = b.Id, Partner_same_as_claimant__c = false, Partner_Country__c = 'Ireland', Partner_State_Name__c = 'Co. Mayo',
            Current_Address_Abroad_State_Name__c = 'County Galway');
        ctrl = summary(b.Id);
        System.assertEquals('County Galway', ctrl.claimantState);
        System.assertEquals('Co. Mayo', ctrl.partnerState);

        update new Basic__c(Id = b.Id, Partner_Country__c = 'Australia', Partner_State_Name__c = 'New South Wales');
        System.assertEquals('New South Wales', summary(b.Id).partnerState);
        System.assertEquals(null, BP_ClientSummaryPdfController.countyForPrint(null, 'Ireland'));
    }

    @IsTest
    static void summaryKnowsWhenThereIsNoHelper() {
        Basic__c none = newClaim(new Map<String, Object>{
            'Friend_First_Name__c' => null, 'Friend_Last_Name__c' => null, 'Friend_Phone__c' => null, 'Friend_Email__c' => null,
            'Relationship__c' => null
        });
        System.assertEquals(true, summary(none.Id).noHelper);
        Basic__c daughter = newClaim(new Map<String, Object>{ 'Friend_First_Name__c' => 'Ann', 'Relationship__c' => 'Daughter' });
        System.assertEquals(false, summary(daughter.Id).noHelper);
    }
}