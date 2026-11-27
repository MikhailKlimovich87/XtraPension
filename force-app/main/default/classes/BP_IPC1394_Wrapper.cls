public with sharing class BP_IPC1394_Wrapper {
    public class ApplicationDataWrapper {
        Public String Q1;
        Public String Q2;
        Public String Q3;
        Public String Q4;
        Public String Q5_NINO;
        Public Boolean Q5_check_No;
        Public Boolean Q5_check_Yes;
        Public String Q6;
        Public String Q7DATE;
        Public String Q8;
        Public Boolean Q9_check_Mobile;
        Public Boolean Q9c;
        Public String Q10;
        Public String Q11;
        Public String Q12;
        Public String Q13;
        Public Boolean Q13_check_Checking;
        Public Boolean Q14_check_4weeks;
        Public Boolean Q14_check_13weeks;
        Public String Q14;
        Public String Q15;
        Public String Q16;
        Public String Q17;
        Public String Q17a;
        Public String Q17b;
        Public String Q18;
        Public String bankCountryCode;




        // ONLY ADDED FOR DATE FORMATTING
        private String formatDate(Date value) {
            if (value == null) {
                return '';
            }

            return String.valueOf(value.day()).leftPad(2, '0') + '/' +
                   String.valueOf(value.month()).leftPad(2, '0') + '/' +
                   String.valueOf(value.year());
        }

        // Comb fields: strip all whitespace and upper-case. A value longer than the comb is dropped
        // (left blank for the agent to notice) rather than printed truncated and wrong.
        private String combValue(String value, Integer maxLength) {
            if (String.isBlank(value)) {
                return null;
            }
            String normalised = value.deleteWhitespace().toUpperCase();
            return normalised.length() > maxLength ? null : normalised;
        }

        // Free-text comb: keep spaces, only trim and cap the length
        private String textValue(String value, Integer maxLength) {
            if (String.isBlank(value)) {
                return null;
            }
            String trimmed = value.normalizeSpace();
            return trimmed.length() > maxLength ? trimmed.substring(0, maxLength) : trimmed;
        }

        private String formatBankAddress(String address) {
            if (String.isBlank(address)) {
                return address;
            }

            String result = '';
            Integer start = 0;
            Integer chunkSize = 35;

            while (start < address.length()) {
                Integer targetPosition = start + chunkSize;

                if (targetPosition >= address.length()) {
                    result += address.substring(start);
                    break;
                }

                Integer commaPosition = address.indexOf(', ', targetPosition);

                if (commaPosition == -1) {
                    result += address.substring(start);
                    break;
                }

                result += address.substring(start, commaPosition + 2);
                result += '\n';

                start = commaPosition + 2;
            }

            return result;
        }

        // BSB as 3 + 3 digits for Q17a / Q17b. "062-000" splits on the dash; "062000" typed without it is split 3/3
        // (it used to put all 6 digits in Q17a and leave Q17b empty).
        private List<String> bsbParts(String bsb) {
            String compact = bsb.deleteWhitespace();
            if (!compact.contains('-') && compact.length() == 6 && compact.isNumeric()) {
                return new List<String>{ compact.left(3), compact.right(3) };
            }
            return compact.split('-');
        }

        // The two rules below are the ones of BP_BR1_Wrapper (IPCBR1 Q7 and Q6), so both forms print the same.
        @TestVisible
        private String fullFormerName(String first, String middle, String former) {
            String f = first == null ? '' : first.normalizeSpace();
            String m = middle == null ? '' : middle.normalizeSpace();
            String n = former == null ? '' : former.normalizeSpace();
            // "N/A", "None", "-", "Same": no former name was given
            String letters = n.toLowerCase().replaceAll('[^\\p{L}]', '');
            if (new Set<String>{ '', 'na', 'none', 'nil', 'same', 'notapplicable' }.contains(letters)) return '';
            // several names typed in one box ("Croash, Smith"), or no first name to add: as typed
            if (String.isBlank(f) || n.contains(',')) return n;
            Set<String> has = new Set<String>(n.toLowerCase().split('[^\\p{L}]+'));
            List<String> firstWords = f.split('[^\\p{L}]+');
            // typed in full already (it has the first name in it)
            if (!firstWords.isEmpty() && has.contains(firstWords[0].toLowerCase())) return n;
            // in front of it: the first and middle names it does not already carry ("Ellen Croash" -> "Megan Ellen Croash")
            List<String> lead = new List<String>();
            for (String word : (f + ' ' + m).split(' ')) {
                if (String.isNotBlank(word) && !has.contains(word.toLowerCase().replaceAll('[^\\p{L}]', ''))) lead.add(word);
            }
            return (String.join(lead, ' ') + ' ' + n).normalizeSpace();
        }

        @TestVisible
        private String countyForPrint(String state, String country) {
            if (String.isBlank(state) || country == null || country.trim().toLowerCase() != 'ireland') return state;
            String t = state.trim();
            String low = t.toLowerCase();
            if (low.startsWith('co.') || low.startsWith('co ') || low.startsWith('county ')) return t;
            return 'Co. ' + t;
        }

        // QC call of 26/11/2026: a UK postcode typed as its first part and the sector digit ("NW5 2") prints as the
        // first part, the rule of the IPCBR1 (XpUkAddressPrint). Here only for an address whose country is the UK:
        // the claimant's address and the bank are abroad, and a blank country is not taken for the UK.
        @TestVisible
        private String ukPostcode(String postcode, String country) {
            return String.isBlank(country) ? postcode : XpUkAddressPrint.postcodeToPrint(postcode, country);
        }

        public ApplicationDataWrapper(Basic__c app) {
            this.Q1 = app.Claimant_title__c;
            this.Q2 = app.First_Name__c;
            this.Q3 = app.Claimant_Middle_Name__c;
            this.Q4 = app.Last_Name__c;
            // Audit of 22/11/2026: "AB-12-34-56-C", or a number with a non-breaking space, was left out (longer than
            // the 9 boxes). A text that is a NINO without its spaces, dots and dashes (XpClaimNino, the rule the
            // IPCBR1 uses) is printed that way; anything else goes through combValue as before.
            String claimantNino = XpClaimNino.asNino(app.Claimant_nino__c);
            this.Q5_NINO = claimantNino != null ? claimantNino : combValue(app.Claimant_nino__c, 9);

            if(String.isNotBlank(app.Bank_Country_Code__c)) {
                // Audit of 22/11/2026 (B7): the PDF service picks the Australian / Canadian form by this code as
                // written. "au" got the general form, with the BSB boxes this class fills left off the page.
                this.bankCountryCode = app.Bank_Country_Code__c.trim().toUpperCase();
            }

            // "Ever had a NINO?": one rule for every document, XpClaimNino.answerToPrint (owner's decisions of
            // 23-24/11/2026; audit B2 / E9 / F10). "Yes" needs no box beside the number: the question is "if you do not know your
            // NI number, have you ever had one?". Changed by it: "Yes" with the old tick box off, and a real number
            // in the field with "Never Had" or with no answer, ticked "No"; they print as Yes. Never answered (no
            // answer, the old tick box off, no real number) also ticked "No", which told the DWP the claimant never
            // had a number when nobody had said so: neither box now. The old tick box is read from the populated
            // fields, so a caller whose query leaves it out still works.
            String ninoAnswer = XpClaimNino.answerToPrint(app.Has_Nino__c, app.getPopulatedFieldsAsMap().get('Claimant_hasNino__c') == true, app.Claimant_nino__c);
            if (ninoAnswer == 'Never Had') {
                this.Q5_check_No = true;
            } else if (ninoAnswer == 'Forgot') {
                this.Q5_check_Yes = true;
            }

            this.Q6 = app.Claimant_maiden_Name__c;
            String q6Name = '';
            // QC call of 23/11/2026: the whole former name ("Megan Ellen Croash"), the same rule as IPCBR1 Q7
            String formerName = fullFormerName(app.First_Name__c, app.Claimant_Middle_Name__c, app.Claimant_maiden_Name__c);
            if (String.isNotBlank(app.Last_Name__c) && formerName.equalsIgnoreCase(fullFormerName(app.First_Name__c, app.Claimant_Middle_Name__c, app.Last_Name__c))) formerName = '';
            q6Name = String.isBlank(formerName) ?  q6Name : q6Name + formerName + ', ';
            q6Name = String.isBlank(app.Claimant_other_names__c) ? q6Name : q6Name + app.Claimant_other_names__c + ', ';

            this.Q6 = q6Name.removeEnd(', ');
            this.Q7DATE = formatDate(app.Claimant_dob__c);
            this.Q8 = app.Phone__c; 
            this.Q9_check_Mobile = true; 

            String addressLine = '';

            if(String.isNotBlank(app.Claimant_address1__c)) {
                addressLine = addressLine + app.Claimant_address1__c;
            }
            if(String.isNotBlank(app.Claimant_address2__c)) {
                addressLine = addressLine + ', ' + app.Claimant_address2__c;
            }
            if(String.isNotBlank(app.Claimant_City__c)) {
                addressLine = addressLine + ', ' + app.Claimant_City__c;
            }
            if(String.isNotBlank(app.Current_Address_Abroad_State_Name__c)) {
                // Ireland: "Co. Dublin", so the address reads "Dublin, Co. Dublin" (QC call of 23/11/2026)
                addressLine = addressLine + ', ' + countyForPrint(app.Current_Address_Abroad_State_Name__c, app.Current_Address_Abroad_Country_Name__c);
            }
            if(String.isNotBlank(app.Eircode__c)) {
                // a UK postcode typed "NW5 2" prints "NW5", as on the IPCBR1 (26/11/2026; only for an address in the UK)
                addressLine = addressLine + ', ' + ukPostcode(app.Eircode__c, app.Current_Address_Abroad_Country_Name__c);
            }
            if(String.isNotBlank(app.Current_Address_Abroad_Country_Name__c)){
                addressLine = addressLine + ', ' + app.Current_Address_Abroad_Country_Name__c;
            }

            this.Q10 = formatBankAddress(addressLine);
            this.Q11 = app.Bank_Name__c;

            // 25/11/2026: with no street (bank details still to come) the line began with ", " and Q12 printed
            // ", Ireland" (C05500, C05502, C05514, C05515, C05517, C05522). Only the parts that have a value are joined,
            // with the same ", ", so a full address is the same text as before.
            List<String> bankParts = new List<String>();
            for (String part : new List<String>{ app.Bank_Address__c, app.Bank_City__c, ukPostcode(app.Bank_Post_Code__c, app.Bank_Country__c), app.Bank_Country__c }) {
                if (String.isNotBlank(part)) bankParts.add(part);
            }
            String bankAddressLine = String.join(bankParts, ', ');

            this.Q12 = formatBankAddress(bankAddressLine);
            this.Q13_check_Checking = true;
            this.Q14_check_4weeks = app.Paid_Interval__c == '4 weeks';
            this.Q14_check_13weeks = String.isNotBlank(app.Paid_Interval__c) && app.Paid_Interval__c != '4 weeks';
            this.Q15 = textValue(app.Bank_Account_Owner_Name__c, 35);
            this.Q16 = combValue(app.Bank_Account__c, 34);
            if (app.Bank_Country_Code__c == 'CA') {
                // "Direct Payment request to Canada" (IPC1394 Canada): account number of up to 12 characters,
                // bank number = 4 digits starting with zero (0 + the 3-digit institution number) and a 5-digit transit
                // number. The portal's Canada template calls those two boxes Q17a and Q17b.
                this.Q16 = combValue(XpCanadaBank.accountNumber(app.Bank_Account__c), 12);
                XpCanadaBank.Parts ca = XpCanadaBank.parts(app.Bank_Sort_Code__c);
                if (ca != null) {
                    this.Q17a = '0' + ca.institution;
                    this.Q17b = ca.transit;
                }
            } else if(String.isNotBlank(app.Bank_Country_Code__c) &&  app.Bank_Country_Code__c == 'AU') {
                if(String.isNotBlank(app.Bank_Sort_Code__c)) {
                    List<String> parts = bsbParts(app.Bank_Sort_Code__c);
                    if(parts.size()>0) {
                        this.Q17a = parts[0];
                    }
                    if(parts.size()>1) {
                        this.Q17b = parts[1];
                    }
                }
                
            } else {
                this.Q17 = combValue(app.Bank_IBAN__c, 34);
            }
            this.Q18 = combValue(app.Bank_BIC__c, 11);
        }
    }
}