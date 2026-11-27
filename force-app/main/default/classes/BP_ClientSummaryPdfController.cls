public with sharing class BP_ClientSummaryPdfController {

    public Basic__c client { get; private set; }
    // Canada (25/11/2026): the transit number given on the Short Form, for the yellow page
    public String shortFormTransit { get; private set; }
    public List<String> addressLines { get; private set; }
    public String ninoString {get; private set; }
    // Client summary "UK NINO?" (12/11/2026): "Forgot" (had one, number not known) is a Yes, like BR1 Q5a and the
    // IPC1394; only "Never Had" is a No. The number row then says "Not known".
    // 24/11/2026 (owner): the answer is XpClaimNino.answerToPrint, the rule the IPCBR1 and the IPC1394 read.
    public Boolean claimantHadNino { get; private set; }
    public String claimantNinoText { get; private set; }
    public Boolean partnerHadNino { get; private set; }
    public String partnerNinoText { get; private set; }
    // "UK NINO?" never answered (no answer, the old tick box off, no real number on file): none of the three boxes
    // is ticked. "No" was ticked, for the claimant and for the husband / wife.
    public Boolean claimantNinoNotAnswered { get; private set; }
    public Boolean partnerNinoNotAnswered { get; private set; }
    // Section 3 "Other Names in Full" without the surname or the first name twice when the middle-name box holds the
    // whole name ("Desmond Victor Waters", C05502), the same rule as BR1 Q22 (12/11/2026)
    public String partnerOtherNames { get; private set; }
    // QC call of 23/11/2026. "Same as Claimant? Yes": the rows under it show the claimant's address as it is now. They
    // showed the copy the form made in the Partner_* fields on the day it was ticked, which a later change of the
    // claimant's address does not reach (the Summary printed the old address under a new one).
    public String partnerCountry { get; private set; }
    public String partnerPostcode { get; private set; }
    public String partnerAddress1 { get; private set; }
    public String partnerAddress2 { get; private set; }
    public String partnerCity { get; private set; }
    public String partnerState { get; private set; }
    // "Maiden Name" of a husband reads oddly: "Previous / Maiden Name" for a Mr
    public String partnerFormerNameLabel { get; private set; }
    // "UK Company Worked In" is printed only when there is a company to show
    public Boolean hasUkCompanies { get; private set; }

    // ---- Audit of 22-23/11/2026: the summary "for approval" against what the forms send (D7, D8, F7, F8) ----
    // One row of UK history, an employer or an address, of the claimant or of the husband / wife
    public class UkRow {
        public String name { get; private set; }
        // Address 1, Address 2, town, postcode, country: the summary stopped at Address 2
        public String address { get; private set; }
        public Date fromDate { get; private set; }
        public Date toDate { get; private set; }
        UkRow(Claimant_Company__c row) {
            this.name = row.Name;
            List<String> parts = new List<String>();
            // QC call of 26/11/2026: as the IPCBR1 prints a UK row (XpUkAddressPrint): no "United Kingdom", no Address 2
            // that repeats the town ("162 City Rd, London, London"), "NW5" for a postcode typed "NW5 2"
            for (String part : new List<String>{ row.Address1__c, XpUkAddressPrint.address2ToPrint(row.Address2__c, row.City__c), row.City__c,
                    XpUkAddressPrint.postcodeToPrint(row.Postcode__c, row.Country__c), XpUkAddressPrint.countryToPrint(row.Country__c) }) {
                if (String.isNotBlank(part)) parts.add(part.trim());
            }
            this.address = String.join(parts, ', ');
            this.fromDate = row.From_Date__c;
            this.toDate = row.To_Date__c;
        }
    }
    // In date order (the earliest first, a row without a "from" date last): they came in no order
    public List<UkRow> ukEmployers { get; private set; }
    public List<UkRow> ukAddresses { get; private set; }
    public List<UkRow> partnerUkEmployers { get; private set; }
    public List<UkRow> partnerUkAddresses { get; private set; }
    // "Address not known" of the husband / wife: the IPCBR1 prints NOT KNOWN in Q26, the summary printed an address
    public Boolean partnerAddressUnknown { get; private set; }
    // An Australian or Canadian bank has no IBAN (the IPC1394 sends the BSB, or the institution and transit numbers,
    // and the account number): the IBAN left on the claim from an earlier bank is not printed
    public Boolean showIban { get; private set; }
    // The bank's country code in capitals ('' when there is none): the IBAN row and the label of the sort code row
    // ("Institution No. + Transit No." for Canada) read this one value, so "ca" and "CA" print the same
    public String bankCountry { get; private set; }
    // "Ever Paid Married Woman's Stamp?" (owner's decision of 23/11/2026): the forms ask it twice (step 2,
    // Claimant_Ever_Paid_Married_Woman_s_Stam__c, and step 6, Ever_Pay_Reduced_UK_nino__c). Yes when EITHER answer is
    // Yes, the same rule as IPCBR1 Q48, so the two documents agree. The summary read step 2 alone, the IPCBR1 step 6.
    public Boolean paidMarriedWomansStamp { get; private set; }

    // ---- QC training call of 26/11/2026 (salesforce/claims-qc-call-2611-forms/README.md) ----
    // State / Province of an address in Ireland as "County Galway" (John: "Do we not need County Galway in there for
    // state province?"), the claimant's and the husband's or wife's; one already "Co. X" or "County X" as it is
    public String claimantState { get; private set; }
    // No helper given: Section 1 keeps its rows (and the numbering), each one "N/A" (John: "N/A, capitals")
    public Boolean noHelper { get; private set; }

    public BP_ClientSummaryPdfController() {

        String recordId =
            ApexPages.currentPage()
                     .getParameters()
                     .get('id');

        if (String.isBlank(recordId)) {
            return;
        }

        client = getApplication(recordId)[0];
        shortFormTransit = (String) client.get('Bank_Transit_Number__c');
        ninoString = '';
        // Audit of 22/11/2026 (D4 / D5). "On file" is a real number: the text of the field is a NINO once spaces, dots
        // and dashes are taken out (XpClaimNino); "NA", "none" or "not known" typed there is not one.
        // Owner's decisions of 23-24/11/2026: the number is the fact. Whenever the field holds a real NINO the DWP
        // letter prints it, clean ("AB123456C"), whatever the answer: "Yes" printed it as typed ("ab 12 34 56 c"),
        // "Never Had" printed "None" over it. A text that is not a NINO prints as before: the words for "Forgot" /
        // "Never Had", else the field as it is, else "N/A".
        String claimantNinoOnFile = XpClaimNino.asNino(client.Claimant_nino__c);
        if (claimantNinoOnFile != null) {
            ninoString = claimantNinoOnFile;
        } else if(String.isNotBlank(client.Has_Nino__c) &&  client.Has_Nino__c != 'Yes') {
            // DWP letter "Nat Ins No" (12/11/2026): words for the DWP, not the picklist values
            ninoString = ninoWord(client.Has_Nino__c);
        } else {
            ninoString = client.Claimant_nino__c;
            if(String.isBlank(ninoString)) {
                ninoString = 'N/A';
            }
        }
        // "UK NINO?": XpClaimNino.answerToPrint. Yes for "Yes" (whatever the old tick box says), for a real number
        // on file (with "Never Had" too) and for the old tick box alone; "Forgot" has its own box on the page (and
        // counts as had one here, as before); "Never Had" with no real number is No; never answered ticks no box.
        String claimantAnswer = XpClaimNino.answerToPrint(client.Has_Nino__c, client.Claimant_hasNino__c, client.Claimant_nino__c);
        String partnerAnswer = XpClaimNino.answerToPrint(client.Partner_Has_Nino_values__c, client.Partner_Has_Nino__c, client.Partner_Nino__c);
        claimantNinoNotAnswered = claimantAnswer == null;
        partnerNinoNotAnswered = partnerAnswer == null;
        claimantHadNino = claimantAnswer == 'Yes' || claimantAnswer == 'Forgot';
        claimantNinoText = client.Has_Nino__c == 'Forgot' && String.isBlank(client.Claimant_nino__c) ? 'Not known' : client.Claimant_nino__c;
        partnerHadNino = partnerAnswer == 'Yes' || partnerAnswer == 'Forgot';
        partnerNinoText = client.Partner_Has_Nino_values__c == 'Forgot' && String.isBlank(client.Partner_Nino__c) ? 'Not known' : client.Partner_Nino__c;
        partnerOtherNames = otherNamesInFull(client.Partner_First_Name__c, client.Partner_Other_Name__c, client.Partner_Surname__c);
        Boolean sameAddress = client.Partner_same_as_claimant__c == true;
        partnerCountry = sameAddress ? client.Current_Address_Abroad_Country_Name__c : client.Partner_Country__c;
        partnerPostcode = sameAddress ? client.Eircode__c : client.Partner_Postcode__c;
        partnerAddress1 = sameAddress ? client.Claimant_address1__c : client.Partner_Address1__c;
        partnerAddress2 = sameAddress ? client.Claimant_address2__c : client.Partner_Address2__c;
        partnerCity = sameAddress ? client.Claimant_City__c : client.Partner_City__c;
        partnerState = sameAddress ? client.Current_Address_Abroad_State_Name__c : client.Partner_State_Name__c;
        partnerState = countyForPrint(partnerState, partnerCountry);
        claimantState = countyForPrint(client.Current_Address_Abroad_State_Name__c, client.Current_Address_Abroad_Country_Name__c);
        noHelper = String.isBlank(client.Friend_First_Name__c) && String.isBlank(client.Friend_Last_Name__c)
            && String.isBlank(client.Friend_Phone__c) && String.isBlank(client.Friend_Email__c) && String.isBlank(client.Relationship__c);
        partnerFormerNameLabel = client.Partner_Title__c == 'Mr' ? 'Previous / Maiden Name' : 'Maiden Name';
        hasUkCompanies = client.Claimant_Companies__r != null && !client.Claimant_Companies__r.isEmpty();
        ukEmployers = new List<UkRow>();
        ukAddresses = new List<UkRow>();
        partnerUkEmployers = new List<UkRow>();
        partnerUkAddresses = new List<UkRow>();
        for (Claimant_Company__c row : [
            SELECT Name, Address1__c, Address2__c, City__c, Postcode__c, Country__c, From_Date__c, To_Date__c, Is_Partner__c, Is_Addresses__c
            FROM Claimant_Company__c
            WHERE Basic__c = :client.Id
            ORDER BY From_Date__c ASC NULLS LAST, CreatedDate ASC, Id ASC
        ]) {
            if (row.Is_Partner__c) {
                (row.Is_Addresses__c ? partnerUkAddresses : partnerUkEmployers).add(new UkRow(row));
            } else {
                (row.Is_Addresses__c ? ukAddresses : ukEmployers).add(new UkRow(row));
            }
        }
        partnerAddressUnknown = client.Partner_Address_Unknown__c == true;
        bankCountry = client.Bank_Country_Code__c == null ? '' : client.Bank_Country_Code__c.trim().toUpperCase();
        paidMarriedWomansStamp = client.Claimant_Ever_Paid_Married_Woman_s_Stam__c == true || client.Ever_Pay_Reduced_UK_nino__c == true;
        showIban = bankCountry != 'AU' && bankCountry != 'CA';
              
        List<String> allAddress = new List<String>();
        addPart(allAddress, client.Claimant_address1__c);
        addPart(allAddress, client.Claimant_address2__c);
        addPart(allAddress, client.Claimant_City__c);
        addPart(allAddress, client.Current_Address_Abroad_State_Name__c);
        addPart(allAddress, client.Eircode__c);
        addPart(allAddress, client.Current_Address_Abroad_Country_Name__c);
        Integer counterStr = 0;
        String addressLine = '';
        addressLines = new List<String>();
        for(String item :allAddress) {
            addressLine = addressLine + item + ', ';
            counterStr = counterStr + addressLine.length();
            if(counterStr>50) {
                counterStr = 0;
                System.debug(addressLine);
                addressLines.add(addressLine);
                addressLine = '';
            }
        }
        if(String.isNotBlank(addressLine)) {
            addressLines.add(addressLine);
        }
        if(addressLines.size()>0) {
            Integer lastIndex = addressLines.size() - 1;
            addressLines[lastIndex] = addressLines[lastIndex].replaceAll(',\\s*$', '');
        }
    }

    // First name + middle names, never the surname or the first name twice (the BR1 Q22 rule, BP_BR1_Wrapper)
    @TestVisible
    private static String otherNamesInFull(String first, String middle, String last) {
        String f = first == null ? '' : first.normalizeSpace();
        String m = middle == null ? '' : middle.normalizeSpace();
        String l = last == null ? '' : last.normalizeSpace();
        if (String.isNotBlank(m) && String.isNotBlank(l)) {
            m = (' ' + m + ' ').replaceAll('(?i)\\s' + Pattern.quote(l) + '(?=\\s)', ' ').normalizeSpace();
        }
        if (String.isNotBlank(m) && String.isNotBlank(f) && (m.equalsIgnoreCase(f) || m.toLowerCase().startsWith(f.toLowerCase() + ' '))) {
            m = m.substring(f.length()).normalizeSpace();
        }
        return String.isBlank(f) ? m : (String.isBlank(m) ? f : f + ' ' + m);
    }

    // "Galway" in Ireland -> "County Galway"; "Co. Galway", "Co Galway", "County Galway", another country or a blank
    // box as they are
    @TestVisible
    private static String countyForPrint(String state, String country) {
        if (String.isBlank(state) || country == null || country.trim().toLowerCase() != 'ireland') return state;
        String t = state.trim();
        String low = t.toLowerCase();
        if (low.startsWith('co.') || low.startsWith('co ') || low.startsWith('county ')) return t;
        return 'County ' + t;
    }

    // Has_Nino__c as the DWP letter prints it: Forgot -> Not known, Never Had -> None (12/11/2026)
    @TestVisible
    private static String ninoWord(String value) {
        if (value == 'Forgot') return 'Not known';
        if (value == 'Never Had') return 'None';
        return value;
    }

    // A part already printed is not printed again (case does not matter): in Ireland the county is often the town
    // too, and the Yellow page, the DWP letter and the summary read "46 WILFIELD PARK, DUBLIN, DUBLIN" (C05500, 11/11/2026).
    @TestVisible
    private static void addPart(List<String> parts, String value) {
        if (String.isBlank(value)) {
            return;
        }
        String key = value.trim().toLowerCase();
        for (String part : parts) {
            if (part.trim().toLowerCase() == key) {
                return;
            }
        }
        parts.add(value);
    }

    public static List<Basic__c> getApplication(String basicId) {

        

        return [

            SELECT
                Id,
                Name,
                Deposit_Payment_Date__c,
                Friend_First_Name__c,
                Friend_Last_Name__c,
                Friend_Phone__c,
                Friend_Email__c,
                Relationship__c,

                Claimant_title__c,
                First_Name__c,
                Claimant_Middle_Name__c,
                Last_Name__c,
                Claimant_other_names__c,
                Claimant_dob__c,
                Claimant_maiden_Name__c,
                Phone__c,
                Email__c,
                Claimant_marital_Status__c,
                // Remarried and the marriage notes (12/11/2026, docs/claims-call-1111b/CONTRACT.md)
                Previous_Marriage_Ended__c, Date_Of_Remarriage__c, Current_Spouse_First_Name__c, Current_Spouse_Last_Name__c,
                Current_Spouse_DOB__c, Marriage_Notes__c, Partner_Has_Nino_values__c,
                // audit of 22-23/11/2026 (D7, F7)
                Current_Spouse_Nino__c, Partner_Address_Unknown__c,
                Claimant_nationality__c,
                Claimant_date_Of_Marriage__c,
                Claimant_date_Of_Bereavement__c,
                Claimant_date_Of_Divorce__c,
                Claimant_hasNino__c,
                Claimant_nino__c,
                Has_Nino__c,
                Current_Address_Abroad_State__c,
                Claimant_address1__c,
                Claimant_address2__c,
                Claimant_City__c,
                Current_Address_Abroad_State_Name__c,
                Eircode__c,
                Current_Address_Abroad_Country_Name__c,

                Claimant_ever_Lived_UK__c,
                Claimant_lived_UK_From__c,
                Claimant_lived_UK_to__c,

                Claimant_Ever_Worked_UK__c,
                Claimant_worked_UK_From__c,
                Claimant_worked_UK_To__c,

                Claimant_has_Proof_Of_UK_Work__c,
                Claimant_self_Employed_UK__c,
                Ever_Self_Employed_UK_after_1978__c,
                Claimant_Ever_Paid_Married_Woman_s_Stam__c,
                Ever_Pay_Reduced_UK_nino__c,
                Claimant_Minded_Kids__c,

                Partner_Title__c,
                Partner_Surname__c,
                Partner_Other_Name__c,
                Partner_DOB__c,
                Partner_Maiden_Name__c,
                Partner_Has_Nino__c,
                Partner_Nino__c,
                Partner_same_as_claimant__c,
                Partner_Country__c,
                Partner_City__c,
                Partner_Address1__c,
                Partner_Address2__c,
                Partner_Postcode__c,
                Partner_First_Name__c,
                Partner_State_Name__c,

                Claimant_State_Pension__c,
                Claimant_Graduated_Retirement_Benefit__c,
                Claimant_Widows_Benefit__c,
                Claimant_Bereavement_Benefit__c,

                Partner_State_Pension__c,
                Partner_Graduated_Retirement_Benefit__c,
                Partner_Widows_Benefit__c,
                Partner_Bereavement_Benefit__c,

                Pension_Claiming_from_Today__c,
                Pension_Start_Date__c,
                Pension_Work_After_Pension_Age__c,
                Pension_Deferred_Pension__c,
                Pension_Imprisoned_Since_Pension_Age__c,

                Bank_Account_Type__c,
                Bank_Account_Owner_Name__c,
                Bank_Name__c,
                Bank_Sort_Code__c,
                Bank_Country_Code__c,
                Bank_Transit_Number__c,
                Bank_IBAN__c,
                Bank_Account__c,
                Bank_BIC__c,
                // Shown on the summary since 11/11/2026: HM Forces (BR1 Q17) and Other information
                Claimant_HM_Forces__c, Claimant_HM_Forces_Service__c, Claimant_HM_Forces_Enlisted__c,
                Claimant_HM_Forces_Discharged__c, Claimant_HM_Forces_Discharged_Where__c, Claimant_HM_Forces_Regiment__c,
                Claimant_HM_Forces_Service_No__c, Claimant_HM_Forces_Rank__c,
                Notes__c,

                (
                    SELECT
                        Id,
                        Name,
                        Country_Type__c,
                        From_Date__c,
                        To_Date__c,
                        Social_Security_Number__c,
                        Is_Partner__c
                    FROM ClaimantCountrieslived__r
                    WHERE Is_Partner__c = false
                    // the order of the IPCBR1's Q55-Q63 (26/11/2026): the earliest first
                    ORDER BY From_Date__c ASC NULLS LAST, CreatedDate ASC
                ),

                (
                    SELECT
                        Id,
                        Name,
                        Dob__c,
                        Minded_From__c,
                        Minded_To__c,
                        Nino__c
                    FROM Clamant_Children__r
                ),

                (
                    SELECT
                        Id,
                        Name,
                        Address1__c,
                        Address2__c,
                        City__c,
                        Country__c,
                        Postcode__c,
                        From_Date__c, 
                        To_Date__c,
                        Is_Partner__c,
                        Is_Addresses__c
                    FROM Claimant_Companies__r
                    WHERE Is_Partner__c = false AND Is_Addresses__c = false
                )

            FROM Basic__c
            WHERE Id = :basicId
            LIMIT 1
        ];
    }
}