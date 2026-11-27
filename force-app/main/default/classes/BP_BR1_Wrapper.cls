public with sharing class BP_BR1_Wrapper {

    // Other information, QC training call of 26/11/2026 (John): the automatic text has no "Please note:" heading, and
    // note 7 is NOTE_7. OLD_HEADING and OLD_NOTE_7 are the text of before, kept to bring a text saved in the IPCBR1
    // Editor up to date (salesforce/claims-qc-call-2611-forms/README.md).
    public static final String NOTE_7 = ' 7 - Verify if inherited Additional Pension / SERPS / Graduated Retirement Benefit is due, where applicable.';
    public static final String OLD_NOTE_7 = ' 7 - Clarify if inherited Additional Pension / SERPS / Graduated Benefit is due.';
    public static final String OLD_HEADING = 'Please note:\n\n';

    public class ApplicationDataWrapper {
        Public String q1;
        Public String q2;
        Public String q3;
        Public String q4;
        Public String q5;
        Public Boolean q5a_no;
        Public Boolean q5a_yes;
        Public String q6a;
        Public String q6b;
        Public String q6c;
        Public String q6d;
        Public String q7;
        Public String q8;
        Public Boolean q9_mobile;
        Public String q10;
        Public Boolean q11_no;
        Public Boolean q11_yes;
        Public Boolean q12a;
        Public Boolean q12b;
        Public Boolean q12c;
        Public Boolean q12d;
        Public Boolean q13a;
        Public Boolean q13b;
        Public Boolean q13c;
        Public Boolean q13d;
        Public Boolean q14_no;
        Public Boolean q14_yes;

        // Missing variables
        Public String q15a;
        Public String q15b;
        Public String q15c;
        Public String q15d;
        Public String q15e;
        Public String q15f;
        Public String q15g;
        Public String q15h;
        Public String q15i;
        Public String q15j;
        Public String q15k;
        Public String q15l;

        Public String q16a;
        Public String q16b;
        Public String q16c;
        Public String q16d;
        Public String q16e;
        Public String q16f;
        Public String q16g;
        Public String q16h;
        Public Boolean q17_no;
        // HM Forces (Q17): yes, Army / Navy / RAF, enlisted, discharged, where, regiment or corps, service number, rank
        Public Boolean q17_yes;
        Public Boolean q17a;
        Public Boolean q17b;
        Public Boolean q17c;
        Public String q17d;
        Public String q17e;
        Public String q17f;
        Public String q17g;
        Public String q17h;
        Public String q17i;
        Public Boolean q18_no;
        Public Boolean q18_yes;
        Public String q18a;
        Public String q18b;
        Public String q18c;
        Public String q18d;
        Public String q18e;
        Public String q18f;
        Public String q18g;
        Public String q18h;
        Public String q18i;
        Public String q18j;
        Public String q18k;
        Public String q18l;
        Public String q18m;
        Public String q18n;
        Public Boolean q19_no;
        Public Boolean q19_yes;
        Public Boolean q20_single;
        Public Boolean q20_married;
        Public Boolean q20_divorced;
        Public Boolean q20_annulled;
        Public Boolean q20_separated;
        Public Boolean q20_widowed;
        Public String q21;
        Public String q22;
        Public String q23;
        Public String q24;
        Public Boolean q25_yes;
        Public Boolean q25_no;
        Public String q26a;
        Public String q26b;
        Public String q26c;
        Public String q26d;
        Public String q27;
        Public String q28;
        Public String q29;
        Public String q30;
        Public Boolean q31_no;
        Public Boolean q31_yes;
        Public Boolean q32_no;
        Public Boolean q32_yes;
        Public Boolean q33_no;
        Public Boolean q33_yes;

        Public Boolean q46_no;
        Public Boolean q46_yes;
        Public String q46a;
        Public Boolean q47_no;
        Public Boolean q47_yes;
        Public Boolean q48_no;
        Public Boolean q48_yes;
        Public Boolean q49_no;
        Public Boolean q49_yes;

        // Missing variables
        Public String q50a;
        Public String q50b;
        Public String q50c;
        Public String q50d;
        Public String q50f;
        Public String q50g;
        Public String q50h;
        Public String q50i;
        Public String q50j;
        Public String q50k;
        Public String q50m;
        Public String q50n;
        Public String q51a;
        Public String q51d;
        Public String q51g;
        Public Boolean q51b_you;
        Public Boolean q51b_partner;
        Public Boolean q51e_you;
        Public Boolean q51e_partner;
        Public Boolean q51h_you;
        Public Boolean q51h_partner;

        Public Boolean q51_no;
        Public Boolean q51_yes;
        Public Boolean q52_no;
        Public Boolean q53_no;
        Public Boolean q53_yes;
        Public Boolean q54_no;
        Public Boolean q54_yes;
        // QC call of 23/11/2026: the boxes of Q51 and Q54 the form has and nothing filled
        Public String q51c;
        Public String q51f;
        Public String q51i;
        Public String q54a;
        Public Boolean q54b_you;
        Public Boolean q54b_partner;
        Public String q54c;
        Public String q54d;
        Public String q54e;
        Public String q54f;
        Public String q54g;
        Public String q55;
         Public Boolean q55a;
        Public Boolean q55b;
        Public String q56;
        Public String q57;
        Public String q57a;
        Public Boolean q58_no;
        Public Boolean q58_yes;
        Public String q58a;
        Public String q59;
        Public Boolean q59a;
        Public Boolean q59b;
        Public String q60;
        Public String q61a;
        Public String q61b;
        Public Boolean q62_no;
        Public Boolean q62_yes;
        Public String q62a;
        Public String q63;
        Public String q64;
        // Other information as the claim's data makes it, before the text typed in the editor replaces it. Never sent
        // to the PDF (transient: it is not in the JSON).
        Public transient String q64Automatic;
        Public Boolean q67;
        Public String name;
        Public String stateName;
        Public String countryName;
        Public String partnerCountryName;
        Public String partnerStateName;
        Public List<Claimant_Country_lived__c> contryLivedList;


        // Q18 has two employer slots: the two longest jobs go there (John, 10/11/2026), in their own order; the rest go
        // to Other information. A job without both dates counts as the shortest; equal lengths keep the earlier one.
        private List<Claimant_Company__c> longestFirst(List<Claimant_Company__c> employers) {
            if (employers.size() <= 2) {
                return employers;
            }
            List<Integer> days = new List<Integer>();
            for (Claimant_Company__c employer : employers) {
                days.add(employer.From_Date__c != null && employer.To_Date__c != null
                    ? employer.From_Date__c.daysBetween(employer.To_Date__c) : -1);
            }
            Integer first = 0;
            for (Integer i = 1; i < employers.size(); i++) {
                if (days[i] > days[first]) first = i;
            }
            Integer second = first == 0 ? 1 : 0;
            for (Integer i = 0; i < employers.size(); i++) {
                if (i != first && days[i] > days[second]) second = i;
            }
            List<Claimant_Company__c> sorted = new List<Claimant_Company__c>{
                employers[Math.min(first, second)], employers[Math.max(first, second)]
            };
            for (Integer i = 0; i < employers.size(); i++) {
                if (i != first && i != second) sorted.add(employers[i]);
            }
            return sorted;
        }

        private String textOf(Object value) {
            return value == null ? '' : String.valueOf(value);
        }

        // Q58 / Q62 "Did you pay into the social security system of that country?": Yes, unless the number is "N/A"
        // (worked there for a UK employer, NI paid in the UK; John, 11/11/2026). A blank number is still Yes, as before.
        private Boolean paidThere(String socialSecurityNumber) {
            String n = socialSecurityNumber == null ? '' : socialSecurityNumber.replaceAll('[\\s./]', '').toUpperCase();
            return n != 'NA';
        }

        // ---- Call of 11/11/2026 17h13 (docs/claims-call-1111b/CONTRACT.md) ----
        // Other information: the previous marriage when remarried (BR1 Q20), a divorced client's former spouse who has
        // died since, and the marriage notes box of the forms (Marriage_Notes__c). '' when there is nothing to say.
        @TestVisible
        private String previousMarriageBlock(Basic__c app) {
            // Every field from the populated fields: callers (and the devs' tests) query different field lists
            Map<String, Object> g = app.getPopulatedFieldsAsMap();
            String status = (String) g.get('Claimant_marital_Status__c');
            Boolean remarried = status == 'Remarried';
            String notes = (String) g.get('Marriage_Notes__c');
            Date died = (Date) g.get('Claimant_date_Of_Bereavement__c');
            if (!remarried && !(status == 'Divorced' && died != null) && String.isBlank(notes)) return '';
            String title = (String) g.get('Partner_Title__c');
            String spouse = spouseWord(title);
            List<String> lines = new List<String>();
            if (remarried) {
                Boolean widowed = (String) g.get('Previous_Marriage_Ended__c') == 'Widowed';
                String who = (widowed ? 'Late ' : 'Former ') + spouse;
                String name = spouseFullName(g);
                String line = who + ': ' + (String.isBlank(name) ? 'name not known' : name);
                if (g.get('Partner_DOB__c') != null) line += ', born ' + formatDate((Date) g.get('Partner_DOB__c'));
                line += ', National Insurance number: ' + spouseNino(g) + '.';
                lines.add(line);
                if (g.get('Claimant_date_Of_Marriage__c') != null) lines.add('We married on ' + formatDate((Date) g.get('Claimant_date_Of_Marriage__c')) + '.');
                if (g.get('Claimant_date_Of_Divorce__c') != null) lines.add('We divorced on ' + formatDate((Date) g.get('Claimant_date_Of_Divorce__c')) + '.');
                if (died != null) lines.add(pronoun(title) + ' died on ' + formatDate(died) + '.');
                if (g.get('Partner_Address_Unknown__c') == true) {
                    lines.add(possessive(title) + ' address is not known.');
                } else if (g.get('Partner_same_as_claimant__c') != true && String.isNotBlank((String) g.get('Partner_Address1__c'))) {
                    lines.add(possessive(title) + ' last address: ' + joinParts(new List<String>{ (String) g.get('Partner_Address1__c'),
                        (String) g.get('Partner_Address2__c'), (String) g.get('Partner_City__c'), (String) g.get('Partner_State_Name__c'),
                        (String) g.get('Partner_Postcode__c'), (String) g.get('Partner_Country__c') }) + '.');
                }
                Date again = (Date) g.get('Date_Of_Remarriage__c');
                lines.add(again != null ? 'I remarried on ' + formatDate(again) + '.' : 'I have since remarried.');
                lines.add('Please check whether my ' + who.toLowerCase() + '\'s National Insurance record can be used for my State Pension.');
            } else if (status == 'Divorced' && died != null) {
                lines.add('My former ' + spouse + ' died on ' + formatDate(died) + '.');
            }
            if (String.isNotBlank(notes)) {
                if (!lines.isEmpty()) lines.add('');
                lines.add(notes.trim());
            }
            String heading = remarried ? 'Previous marriage (BR1 Q20: married more than once)' : 'Marriage - Additional Info';
            return '===================\n' + heading + ': \n\n' + String.join(lines, '\n') + '\n\n';
        }

        // The new fields are read from the populated fields, so a caller whose query does not select them still works
        private Map<String, Object> given1111b(Basic__c app) {
            return app.getPopulatedFieldsAsMap();
        }

        private String spouseWord(String title) {
            if (title == 'Mr') return 'husband';
            if (title == 'Mrs' || title == 'Ms' || title == 'Miss') return 'wife';
            return 'husband / wife';
        }

        private String pronoun(String title) {
            return title == 'Mr' ? 'He' : (title == 'Mrs' || title == 'Ms' || title == 'Miss') ? 'She' : 'They';
        }

        private String possessive(String title) {
            return title == 'Mr' ? 'His' : (title == 'Mrs' || title == 'Ms' || title == 'Miss') ? 'Her' : 'Their';
        }

        // Title, first, middle and last name. The middle-name box sometimes holds the whole name ("Desmond Victor
        // Waters", C05502): then it is used as it is.
        private String spouseFullName(Map<String, Object> g) {
            String middle = g.get('Partner_Other_Name__c') == null ? '' : ((String) g.get('Partner_Other_Name__c')).trim();
            String last = g.get('Partner_Surname__c') == null ? '' : ((String) g.get('Partner_Surname__c')).trim();
            List<String> parts = new List<String>{ (String) g.get('Partner_Title__c') };
            if (String.isNotBlank(middle) && String.isNotBlank(last) && middle.toLowerCase().contains(last.toLowerCase())) {
                parts.add(middle);
            } else {
                parts.addAll(new List<String>{ (String) g.get('Partner_First_Name__c'), middle, last });
            }
            List<String> kept = new List<String>();
            for (String part : parts) {
                if (String.isNotBlank(part)) kept.add(part.trim());
            }
            return String.join(kept, ' ');
        }

        // BR1 Q22 "Other names in full": first name + middle names. When the middle-name box holds the whole name, the
        // surname (Q21) is taken out of it and the first name is not repeated.
        @TestVisible
        private String otherNamesInFull(String first, String middle, String last) {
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

        private String spouseNino(Map<String, Object> g) {
            String nino = (String) g.get('Partner_Nino__c');
            if (String.isNotBlank(nino)) return nino;
            return (String) g.get('Partner_Has_Nino_values__c') == 'Never Had' ? 'none' : 'not known';
        }

        private String joinParts(List<String> parts) {
            List<String> kept = new List<String>();
            for (String part : parts) {
                if (String.isNotBlank(part)) kept.add(part.trim());
            }
            return String.join(kept, ', ');
        }

        // ---- QC training call of 23/11/2026 (salesforce/claims-qc-call-2311/README.md) ----
        // Q7 "all other last names": John wants the whole former name ("Megan Ellen Croash"), not the surname alone.
        // A maiden name typed as one surname gets the first and middle names in front; one already typed in full
        // (it has the first name in it) is printed as it is.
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

        // Ireland: the State / Province box holds the county ("Dublin", "Kerry"). Printed "Co. Dublin", so an address
        // reads "Dublin, Co. Dublin" and not "Dublin, Dublin".
        @TestVisible
        private String countyForPrint(String state, String country) {
            if (String.isBlank(state) || country == null || country.trim().toLowerCase() != 'ireland') return state;
            String t = state.trim();
            String low = t.toLowerCase();
            if (low.startsWith('co.') || low.startsWith('co ') || low.startsWith('county ')) return t;
            return 'Co. ' + t;
        }

        // The social security office that pays the pension where the client lives (Q54, the same one as Q59 / Q63)
        @TestVisible
        private List<String> localOffice(String country) {
            String c = country == null ? '' : country.trim().toLowerCase();
            if (c == 'ireland') return new List<String>{ 'Dept of Social Protection', 'College Road', 'Sligo, F91 T384', 'Ireland' };
            if (c == 'australia') return new List<String>{ 'Services Australia, Seniors Services', 'PO Box 7808', 'Canberra BC ACT 2610', 'Australia' };
            if (c == 'canada') return new List<String>{ 'Service Canada, Intl Operations', 'PO Box 250', 'Fredericton NB E3B 4Z6', 'Canada' };
            return new List<String>{ '', '', '', '' };
        }

        // Q54 text as the long form saves it since 20/11/2026: one line per person, "Claimant: ..." and "Wife: ...".
        // Returns { own, spouse } ('' when that person gets nothing) or null when the text is free text from before.
        @TestVisible
        private List<String> localPensions(String text) {
            if (String.isBlank(text)) return null;
            String own = '';
            String spouse = '';
            Pattern line = Pattern.compile('(?i)^(Claimant|Husband|Wife|Civil partner|Husband or wife|Partner|Spouse):\\s*(.+)$');
            for (String raw : text.split('\\r?\\n')) {
                String t = raw.trim();
                if (String.isBlank(t)) continue;
                Matcher m = line.matcher(t);
                if (!m.matches()) return null;
                if (m.group(1).toLowerCase() == 'claimant') own = m.group(2).trim();
                else spouse = m.group(2).trim();
            }
            return new List<String>{ own, spouse };
        }

        // The Q54 box when the pension is not one name that fits it: "See notes" (QC call of 26/11/2026, John: "It
        // should be saying see notes"). The line per person is in Other information ("Q54 - Additional Info").
        @TestVisible
        private final String SEE_NOTES = 'See notes';

        // One name for the Q54 box: the pension when only one of the two gets one or both get the same (both boxes are
        // then ticked), "See notes" when husband and wife get different things (26/11/2026; it was the part the two
        // have in common, "Irish State Pension (see Q64)", or "See Other information (Q54)").
        @TestVisible
        private String localPensionName(String own, String spouse) {
            String name;
            if (String.isBlank(own)) {
                name = spouse;
            } else if (String.isBlank(spouse) || own.normalizeSpace().equalsIgnoreCase(spouse.normalizeSpace())) {
                name = own;
            } else {
                name = SEE_NOTES;
            }
            return forOneLineBox(name);
        }

        // A one-line box of the form is 217pt: about 34 capitals at the form's 10pt. Longer than that was cut at the
        // right edge ("IRISH STATE PENSION (NON-CONTRIBUTOR", found in testing, 23/11/2026). The two long names of the
        // form's own list are shortened; anything else too long is "See notes", the name being in full in Other information.
        @TestVisible
        private final Integer ONE_LINE_FITS = 34;
        @TestVisible
        private String forOneLineBox(String name) {
            if (name == null) return name;
            String t = name.normalizeSpace();
            if (t.length() > ONE_LINE_FITS) t = t.replace('(Non-Contributory)', '(Non-Contrib.)').replace('(Contributory)', '(Contrib.)');
            return t.length() > ONE_LINE_FITS ? SEE_NOTES : t;
        }

        // City, county and postcode on one line. "Co." goes in front of an Irish county only while the line still
        // fits its box: "Carrick-on-Shannon, Co. Leitrim, N41 XY12" lost the end of the Eircode.
        @TestVisible
        private String townLine(String city, String state, String country, String postcode) {
            for (String county : new List<String>{ countyForPrint(state, country), state }) {
                String line = joinParts(new List<String>{ city, county, postcode });
                if (line.length() <= ONE_LINE_FITS || county == state) return line;
            }
            return '';
        }

        // Other information typed in the IPCBR1 Editor (Basic__c.BR1_Other_Information__c). Read here, so every caller
        // gets it whatever its own query selects. Blank: the automatic text is printed.
        private String otherInformationTyped(Basic__c app) {
            if (app == null || app.Id == null) return null;
            Map<String, Object> given = app.getPopulatedFieldsAsMap();
            if (given.containsKey('BR1_Other_Information__c')) return (String) given.get('BR1_Other_Information__c');
            List<Basic__c> rows = [SELECT BR1_Other_Information__c FROM Basic__c WHERE Id = :app.Id LIMIT 1];
            return rows.isEmpty() ? null : rows[0].BR1_Other_Information__c;
        }

        // ---- Audit of 22/11/2026 (docs/claims-audit-2026-11-22/findings-raw.md, section J) ----
        // B1 / E4. Q5 and Q24 are boxes of 9 characters. A number kept as "ab 12 34 56 c" or "AB-12-34-56-C" does not
        // fit, and the PDF service then leaves the box empty. A text that is a NINO once its spaces, dots and dashes
        // are taken out (XpClaimNino) is printed that way. Anything else ("NOT KNOWN", "NA", a number with a digit
        // too many) is printed exactly as it is stored, as before. Nothing stored changes.
        private String ninoForBox(String stored) {
            String nino = XpClaimNino.asNino(stored);
            return nino != null ? nino : stored;
        }

        // Notes__c is a rich text field: Salesforce keeps "Tom & Co" as "Tom &amp; Co", and the form, which prints
        // capitals, showed "TOM &AMP; CO" (and &QUOT; &#39; &LT; &GT;). Here it becomes the text as it is stored,
        // without the markup: a line break, paragraph, heading, list item or table row is a new line, a table cell is
        // followed by a space, every other tag of the editor goes, then the characters come back. Only real tags are
        // in the stored value as "<...>": a "<" that was typed is stored as "&lt;" (checked in the org, 23/11/2026).
        private String plainText(String rich) {
            if (String.isBlank(rich)) {
                return rich;
            }
            String text = rich.replaceAll('(?i)<br\\s*/?>', '\n')
                .replaceAll('(?i)</(td|th)>', ' ')
                .replaceAll('(?i)</(p|div|li|h[1-6]|tr|blockquote|pre)>', '\n')
                .replaceAll('<[^>]+>', '');
            return text.unescapeHtml4().replace('\u00A0', ' ').replaceAll('[ \\t]+\n', '\n').trim();
        }

        // ---- Q15 / Q50: whose UK rows go where (owner's decisions of 23-24/11/2026; audit E2, E3, F2, F3) ----
        // Whose the rows marked Is_Partner__c are, for their heading in Other information: "Husband's", "Wife's",
        // "Civil partner's", "Late husband's" (widowed), "Former wife's" (divorced). Remarried: they are the rows of
        // the form's section 3, the previous husband or wife, whose UK record the claim is made on (Q21-Q28 then hold
        // the current one): "Late" or "Former" by how that marriage ended, the words previousMarriageBlock uses.
        // Husband or wife as BP_MissingInfo works it out: the spouse's own title, else the opposite of the
        // claimant's, capitals and a full stop aside ("MR", "Mr."); "Husband's or wife's" only when neither tells
        // (a "Dr" married to a "Dr").
        @TestVisible
        private String spouseRowsOwner(Basic__c app) {
            Map<String, Object> g = app.getPopulatedFieldsAsMap();
            String status = (String) g.get('Claimant_marital_Status__c');
            String title = plainTitle((String) g.get('Partner_Title__c'));
            String own = plainTitle((String) g.get('Claimant_title__c'));
            String who = 'husband\'s or wife\'s';
            if (status == 'Civil Partner') {
                who = 'civil partner\'s';
            } else if (title == 'mr') {
                who = 'husband\'s';
            } else if (title == 'mrs' || title == 'ms' || title == 'miss') {
                who = 'wife\'s';
            } else if (own == 'mrs' || own == 'ms' || own == 'miss') {
                who = 'husband\'s';
            } else if (own == 'mr') {
                who = 'wife\'s';
            }
            String lead = '';
            if (status == 'Widowed' || (status == 'Remarried' && (String) g.get('Previous_Marriage_Ended__c') == 'Widowed')) {
                lead = 'late ';
            } else if (status == 'Divorced' || status == 'Remarried') {
                lead = 'former ';
            }
            return (lead + who).capitalize();
        }

        // A title as typed ("Mr", "MR", "Mr. ") in small letters without the full stop
        private String plainTitle(String title) {
            return String.isBlank(title) ? '' : title.toLowerCase().replace('.', '').trim();
        }

        // One UK row of the husband or wife as a line of Other information: the employer's name (an address row has
        // none: its Name holds the country), the address, then the dates. '' for a row with nothing in it.
        @TestVisible
        private String ukRowLine(Claimant_Company__c row, Boolean employer) {
            String place = joinParts(new List<String>{ employer ? row.Name : null, row.Address1__c, rowAddress2(row),
                row.City__c, rowPostcode(row), rowCountry(row) });
            String dates = row.From_Date__c == null ? '' : 'from ' + formatDate(row.From_Date__c);
            if (row.To_Date__c != null) dates = (dates == '' ? '' : dates + ' ') + 'to ' + formatDate(row.To_Date__c);
            return joinParts(new List<String>{ place, dates });
        }

        // ---- QC training call of 26/11/2026 (salesforce/claims-qc-call-2611-forms/README.md) ----
        // A UK row (address or employer) as Q15, Q18, Q50, their "Additional Info" blocks and the husband's or wife's
        // rows print it (XpUkAddressPrint): no "United Kingdom" after the town, no Address 2 that repeats the town
        // ("LONDON / LONDON"), and "NW5" for a postcode typed "NW5 2".
        private String rowCountry(Claimant_Company__c row) {
            return XpUkAddressPrint.countryToPrint(row.Country__c);
        }

        private String rowAddress2(Claimant_Company__c row) {
            return XpUkAddressPrint.address2ToPrint(row.Address2__c, row.City__c);
        }

        private String rowPostcode(Claimant_Company__c row) {
            return XpUkAddressPrint.postcodeToPrint(row.Postcode__c, row.Country__c);
        }

        // ", country" for cityWithCountry, '' when there is none to print
        private String rowCountryWithComma(Claimant_Company__c row) {
            String country = rowCountry(row);
            return String.isBlank(country) ? '' : ', ' + country;
        }

        // The dates of a row in "Q15 / Q18 - Additional Info": "15/01/1962 - 15/09/1962" (John: "just put in a hyphen");
        // one date alone as before
        private String rowDates(Claimant_Company__c row) {
            return String.join(new List<String>{ formatDate(row.From_Date__c), formatDate(row.To_Date__c) }, ' - ')
                .removeStart(' - ').removeEnd(' - ');
        }

        // One row of "Q15 - Additional Info" / "Q18 - Additional Info": the parts that have a value, then the dates
        @TestVisible
        private String additionalRowText(Claimant_Company__c row, Boolean employer) {
            return joinParts(new List<String>{ employer ? row.Name : null, row.Address1__c, rowAddress2(row), row.City__c,
                rowCountry(row), rowPostcode(row), rowDates(row) });
        }

        // Q16 "Tell us about any time you spent in the UK": row 1 is the time lived there, row 2 the time worked there.
        // The time worked is left out when it is the same as the time lived or falls inside it (C05519 printed
        // 02/01/1962 - 01/08/1969 twice); it is kept when it adds time before or after, or when a date is missing.
        @TestVisible
        private Boolean workedInsideLived(Date livedFrom, Date livedTo, Date workedFrom, Date workedTo) {
            if (workedFrom == null && workedTo == null) return true;
            if (livedFrom == null || livedTo == null || workedFrom == null || workedTo == null) return false;
            return workedFrom >= livedFrom && workedTo <= livedTo;
        }

        // Q55-Q63: the countries in date order, the earliest "from" first (a row "Ireland, from birth to going to the
        // UK" is Country 1, the current one Country 2). A row without a "from" date goes last; equal dates keep the
        // order they came in.
        @TestVisible
        private List<Claimant_Country_lived__c> byFromDate(List<Claimant_Country_lived__c> rows) {
            List<Claimant_Country_lived__c> left = new List<Claimant_Country_lived__c>(rows);
            List<Claimant_Country_lived__c> sorted = new List<Claimant_Country_lived__c>();
            while (!left.isEmpty()) {
                Integer first = 0;
                for (Integer i = 1; i < left.size(); i++) {
                    Date a = left[i].From_date__c;
                    Date b = left[first].From_date__c;
                    if (a != null && (b == null || a < b)) first = i;
                }
                sorted.add(left.remove(first));
            }
            return sorted;
        }

        // Q50: the claimant's two jobs that ended last, the later one first. A job without an end date counts by its
        // start date, one without dates comes last; equal dates keep the order they arrive in.
        @TestVisible
        private List<Claimant_Company__c> endedLast(List<Claimant_Company__c> employers) {
            List<Claimant_Company__c> left = new List<Claimant_Company__c>(employers);
            List<Claimant_Company__c> picked = new List<Claimant_Company__c>();
            while (picked.size() < 2 && !left.isEmpty()) {
                Integer best = 0;
                for (Integer i = 1; i < left.size(); i++) {
                    if (endOf(left[i]) > endOf(left[best])) best = i;
                }
                picked.add(left.remove(best));
            }
            return picked;
        }

        private Date endOf(Claimant_Company__c employer) {
            if (employer.To_Date__c != null) return employer.To_Date__c;
            return employer.From_Date__c != null ? employer.From_Date__c : Date.newInstance(1900, 1, 1);
        }

        // ONLY ADDED FOR DATE FORMATTING
        private String formatDate(Date value) {
            if (value == null) {
                return '';
            }

            return String.valueOf(value.day()).leftPad(2, '0') + '/' +
                   String.valueOf(value.month()).leftPad(2, '0') + '/' +
                   String.valueOf(value.year());
        }


        // Country arrives pre-prefixed with ', '; a blank city must not print "null"
        private String cityWithCountry(String city, String countryWithComma) {
            if (String.isBlank(city)) {
                return String.isBlank(countryWithComma) ? '' : countryWithComma.removeStart(', ');
            }
            return city + (String.isBlank(countryWithComma) ? '' : countryWithComma);
       }

        public ApplicationDataWrapper(Basic__c app) {
            String notes = '';
            // Single (12/11/2026 audit): what the record still holds about a spouse (an earlier status, rows from the Short
            // Form) is kept on the claim but never printed: no spouse notes, no Q13, no spouse employers or addresses
            Boolean withSpouse = app.Claimant_marital_Status__c != 'Single';
            String partnerLivedNotes = withSpouse ? app.Partner_Ever_Lived_UK_Notes__c : null;
            String partnerDwpReference = withSpouse ? app.Partner_Reference_on_Any_DWP_Letters__c : null;
            String partnerWaitingText = withSpouse ? app.Partner_is_Waiting_Uk_Benefits_text__c : null;
            this.name = app.Name;
            this.stateName = app.Current_Address_Abroad_State_Name__c;
            this.countryName = app.Current_Address_Abroad_Country_Name__c;
            this.partnerCountryName = app.Partner_Country__c;
            this.partnerStateName = app.Partner_State_Name__c;

            this.q1 = app.Claimant_title__c;
            this.q2 = app.First_Name__c;
            this.q3 = app.Claimant_Middle_Name__c;
            this.q4 = app.Last_Name__c;
            this.q5 = ninoForBox(app.Claimant_nino__c);

            
            if(String.isNotBlank(app.Claimant_Ever_Lived_UK_Notes__c)||
                String.isNotBlank(partnerLivedNotes) ||
                String.isNotBlank(partnerDwpReference)||
                String.isNotBlank(app.Claimant_is_Waiting_Uk_Benefits_text__c)||
                String.isNotBlank(partnerWaitingText)) {
                notes = notes + '===================\n'; 
                notes = notes + 'UK Residence, DWP References and Pending UK Benefits - Additional Info: \n\n'; 

                if(String.isNotBlank(app.Claimant_Ever_Lived_UK_Notes__c)) {
                notes = notes + app.Claimant_Ever_Lived_UK_Notes__c;
                notes = notes + '\n\n';
                }
                if(String.isNotBlank(partnerLivedNotes)) {
                    notes = notes + partnerLivedNotes;
                    notes = notes + '\n\n';
                }
                 if(String.isNotBlank(partnerDwpReference)) {
                notes = notes +  partnerDwpReference;
                notes = notes + '\n\n';
                }
                
                if(String.isNotBlank(app.Claimant_is_Waiting_Uk_Benefits_text__c)) {
                    notes = notes  + app.Claimant_is_Waiting_Uk_Benefits_text__c;
                    notes = notes + '\n\n';
                }
                if(String.isNotBlank(partnerWaitingText)) {
                    notes = notes + partnerWaitingText;
                    notes = notes + '\n\n';
            }
            }
            
            
            // "Ever had a NINO?": one rule for every document, XpClaimNino.answerToPrint (owner's decisions of
            // 23-24/11/2026; audit B2 / E9 / F10). "Yes" needs no box here: the question is "if you do not know your
            // NI number, have you ever had one?". Changed by it: "Yes" with the old tick box off, and a real number
            // in the field with "Never Had" or with no answer, ticked "No"; they print as Yes. Never answered (no
            // answer, the old tick box off, no real number) also ticked "No", which told the DWP the claimant never
            // had a number when nobody had said so: neither box now. The old tick box is read from the populated
            // fields, so a caller whose query leaves it out still works.
            String ninoAnswer = XpClaimNino.answerToPrint(app.Has_Nino__c, app.getPopulatedFieldsAsMap().get('Claimant_hasNino__c') == true, app.Claimant_nino__c);
            if (ninoAnswer == 'Never Had') {
                this.q5a_no = true;
            } else if (ninoAnswer == 'Forgot') {
                this.q5a_yes = true;
            }
            
            

            this.q6a = app.Claimant_address1__c;
            this.q6b = app.Claimant_address2__c;

            String addressStr = townLine(app.Claimant_City__c, app.Current_Address_Abroad_State_Name__c, app.Current_Address_Abroad_Country_Name__c, app.Eircode__c);
            
            this.q6c = addressStr.removeEnd(', ');
            this.q6d = app.Current_Address_Abroad_Country_Name__c;

            if(String.isBlank(app.Claimant_address2__c)) {
                this.q6b = addressStr.removeEnd(', ');
                this.q6c = app.Current_Address_Abroad_Country_Name__c;
                this.q6d = '';
            }
            String q7Name = '';
            // The whole former name: first and middle names in front of a maiden name typed as a surname only. A
            // "maiden name" that is the present surname, or "N/A", is not a former name.
            String formerName = fullFormerName(app.First_Name__c, app.Claimant_Middle_Name__c, app.Claimant_maiden_Name__c);
            if (String.isNotBlank(app.Last_Name__c) && formerName.equalsIgnoreCase(fullFormerName(app.First_Name__c, app.Claimant_Middle_Name__c, app.Last_Name__c))) formerName = '';
            q7Name = String.isBlank(formerName) ?  q7Name : q7Name + formerName + ', ';
            q7Name = String.isBlank(app.Claimant_other_names__c) ? q7Name : q7Name + app.Claimant_other_names__c + ', ';

            this.q7 = q7Name.removeEnd(', ');
            this.q8 = app.Phone__c;

            this.q9_mobile = true;

            this.q10 = formatDate(app.Claimant_dob__c);

            this.q11_no = true;
            this.q11_yes = false;

            this.q12a = app.Claimant_State_Pension__c;
            this.q12b = app.Claimant_Graduated_Retirement_Benefit__c;
            this.q12c = app.Claimant_Widows_Benefit__c;
            this.q12d = app.Claimant_Bereavement_Benefit__c;

            this.q13a = withSpouse ? app.Partner_State_Pension__c : null;
            this.q13b = withSpouse ? app.Partner_Graduated_Retirement_Benefit__c : null;
            this.q13c = withSpouse ? app.Partner_Widows_Benefit__c : null;
            this.q13d = withSpouse ? app.Partner_Bereavement_Benefit__c : null;

            this.q14_no = app.Claimant_ever_Lived_UK__c ? false : true;
            this.q14_yes = app.Claimant_ever_Lived_UK__c ? true : false;

            // Q16 (time lived, then time worked in the UK) is filled after Q15, with the rows Q15 leaves for it

            // Q17 HM Forces, from the Claimant_HM_Forces_* fields (long form or Claim page, 10/11/2026); No until asked.
            // Read from the populated fields, so a caller whose query does not select them still gets "No".
            Map<String, Object> given = app.getPopulatedFieldsAsMap();
            Boolean forces = given.get('Claimant_HM_Forces__c') == true;
            String service = forces ? (String) given.get('Claimant_HM_Forces_Service__c') : null;
            this.q17_no = !forces;
            this.q17_yes = forces;
            this.q17a = service == 'Army';
            this.q17b = service == 'Navy';
            this.q17c = service == 'RAF';
            this.q17d = forces ? formatDate((Date) given.get('Claimant_HM_Forces_Enlisted__c')) : '';
            this.q17e = forces ? formatDate((Date) given.get('Claimant_HM_Forces_Discharged__c')) : '';
            this.q17f = forces ? textOf(given.get('Claimant_HM_Forces_Discharged_Where__c')) : '';
            this.q17g = forces ? textOf(given.get('Claimant_HM_Forces_Regiment__c')) : '';
            this.q17h = forces ? textOf(given.get('Claimant_HM_Forces_Service_No__c')) : '';
            this.q17i = forces ? textOf(given.get('Claimant_HM_Forces_Rank__c')) : '';

            this.q18_no = app.Claimant_Ever_Worked_UK__c ? false : true;
            this.q18_yes = app.Claimant_Ever_Worked_UK__c ? true : false;

            // q18a-q18f, q18h-q18m are taken from Claimant_Companies__r.
            // They cannot be populated directly from Basic__c because
            // selector contains array indexes [0] and [1].
            //
            // If Claimant_Companies__r is queried:
            // Q15 / Q50 (owner's decisions of 23-24/11/2026): a row marked Is_Partner__c is the husband's or wife's,
            // address or employer. Until then every address row went to Q15 (and past the second, to "Q15 - Additional
            // Info" and Q16), whoever it belonged to, mixed with the claimant's own.
            List<Claimant_Company__c> ukCompaniesPartner = new List<Claimant_Company__c>();
            List<Claimant_Company__c> ukAddressesPartner = new List<Claimant_Company__c>();
            List<Claimant_Company__c> ukHadAddress = new List<Claimant_Company__c>();
            List<Claimant_Company__c> ukCompaniesClaim = new List<Claimant_Company__c>();

            if(app.Claimant_Companies__r != null && app.Claimant_Companies__r.size()>0) {
                for(Claimant_Company__c itemwrap : app.Claimant_Companies__r) {
                    // Single: the spouse's employers and UK addresses left on the record are not printed at all
                    if(itemwrap.Is_Partner__c && !withSpouse) {
                        continue;
                    }
                    if(itemwrap.Is_Partner__c) {
                        if(itemwrap.Is_Addresses__c) {
                            ukAddressesPartner.add(itemwrap);
                        } else {
                            ukCompaniesPartner.add(itemwrap);
                        }
                    } else if(itemwrap.Is_Addresses__c) {
                        ukHadAddress.add(itemwrap);
                    } else {
                        ukCompaniesClaim.add(itemwrap);
                    }
                }
            }
            // Q15 (and Q16 rows 3-4, which share the list) is the claimant's own UK addresses:
            //  - she has address rows of her own: only hers;
            //  - she has none and never lived in the UK (Q14 "No"): empty. His addresses are not hers;
            //  - she has none and DID live in the UK (Q14 "Yes"): the husband's or wife's address rows, as they have
            //    always printed. On a claim made on the spouse's record the forms only ever ask for HIS past UK
            //    addresses and nothing asks for hers, and they were the marital home (on the real claims of 23/11/2026
            //    her "lived in the UK to" date is the end of his address): an empty Q15 under "Yes" would lose what
            //    is known. BP_MissingInfo tells the agent, who can check they were her home too or add her own.
            // His rows are printed under his own heading in Other information in all three cases (below).
            if (ukHadAddress.isEmpty() && !ukAddressesPartner.isEmpty() && app.Claimant_ever_Lived_UK__c == true) {
                ukHadAddress.addAll(ukAddressesPartner);
            }
            ukCompaniesClaim = longestFirst(ukCompaniesClaim);
            List<Claimant_Company__c> withoutAddressCompanies = new List<Claimant_Company__c>();
            if( ukHadAddress.size()>0) {
                if(ukHadAddress[0] != null) {
                    this.q15a = ukHadAddress[0].Address1__c;
                    this.q15b = rowAddress2(ukHadAddress[0]);
                    String country = rowCountryWithComma(ukHadAddress[0]);
                    String city = String.isBlank(ukHadAddress[0].City__c) ? '' : ukHadAddress[0].City__c;

                    this.q15c = cityWithCountry(city, country);
                    this.q15d = rowPostcode(ukHadAddress[0]);
                    this.q15e = formatDate(ukHadAddress[0].From_Date__c);
                    this.q15f = formatDate(ukHadAddress[0].To_Date__c);

                    if(String.isBlank(rowAddress2(ukHadAddress[0]))) {
                        this.q15b =  cityWithCountry(city, country);
                        this.q15c = '';
                        this.q15d = rowPostcode(ukHadAddress[0]);
                    }
                }

                if(ukHadAddress.size()>1 && ukHadAddress[1] != null) {
                    this.q15g = ukHadAddress[1].Address1__c;
                    this.q15h = rowAddress2(ukHadAddress[1]);
                    String country = rowCountryWithComma(ukHadAddress[1]);
                    String city = String.isBlank(ukHadAddress[1].City__c) ? '' : ukHadAddress[1].City__c;
                    this.q15i = cityWithCountry(city, country);
                    this.q15j = rowPostcode(ukHadAddress[1]);
                    this.q15k = formatDate(ukHadAddress[1].From_Date__c);
                    this.q15l = formatDate(ukHadAddress[1].To_Date__c);

                    if(String.isBlank(rowAddress2(ukHadAddress[1]))) {
                        this.q15h =  cityWithCountry(city, country);
                        this.q15i = '';
                        this.q15j = rowPostcode(ukHadAddress[1]);
                    }
                }


                if(ukHadAddress.size()>2) {
                    Integer index = 0;
                    notes = notes + '===================\n';
                    notes = notes + 'Q15 - Additional Info: \n\n';
                    for(Claimant_Company__c item : ukHadAddress) {
                        index ++;
                        if(index>2) {
                            if(String.isNotBlank(item.Address1__c)) {
                                // 26/11/2026: no "United Kingdom", Address 2 not repeating the town, "NW5" for
                                // "NW5 2", and the dates as "from - to"
                                notes = notes + 'UK address: ' + additionalRowText(item, false);
                                notes = notes + '\n\n';
                            } else {
                                withoutAddressCompanies.add(item);
                            }                          
                        }
                    }
                }
            }
            // Q16 (26/11/2026): the time worked in the UK is not printed again when it is the time lived there or
            // falls inside it; the rows after it then move up one.
            List<Date> q16Rows = new List<Date>{ app.Claimant_lived_UK_From__c, app.Claimant_lived_UK_to__c };
            if (!workedInsideLived(app.Claimant_lived_UK_From__c, app.Claimant_lived_UK_to__c, app.Claimant_worked_UK_From__c, app.Claimant_worked_UK_To__c)) {
                q16Rows.addAll(new List<Date>{ app.Claimant_worked_UK_From__c, app.Claimant_worked_UK_To__c });
            }
            for (Claimant_Company__c item : withoutAddressCompanies) {
                q16Rows.addAll(new List<Date>{ item.From_Date__c, item.To_Date__c });
            }
            while (q16Rows.size() < 8) q16Rows.add(null);
            this.q16a = formatDate(q16Rows[0]);
            this.q16b = formatDate(q16Rows[1]);
            this.q16c = formatDate(q16Rows[2]);
            this.q16d = formatDate(q16Rows[3]);
            this.q16e = q16Rows[4] == null ? null : formatDate(q16Rows[4]);
            this.q16f = q16Rows[5] == null ? null : formatDate(q16Rows[5]);
            this.q16g = q16Rows[6] == null ? null : formatDate(q16Rows[6]);
            this.q16h = q16Rows[7] == null ? null : formatDate(q16Rows[7]);

            if(withoutAddressCompanies.size()>2) {
                Integer index = 0;  
                notes = notes + '===================\n'; 
                notes = notes + 'Q16 - Additional Info: \n\n';    
                for(Claimant_Company__c item : withoutAddressCompanies) {
                    notes = notes + 'UK address: ';
                    if (item.From_Date__c != null) {
                        notes = notes + 'From: ' + formatDate(item.From_Date__c) + ', ';
                    }
                    if (item.To_Date__c!= null) {
                        notes = notes + 'To: ' + formatDate(item.To_Date__c) + ', ';
                    }
                    notes = notes.removeEnd(', ');
                    notes = notes + '\n\n'; 
                }
            }

            if( ukCompaniesClaim.size()>0) {
                if(ukCompaniesClaim[0] != null) {
                    String firstLine = '';
                    if(String.isNotBlank(ukCompaniesClaim[0].Name)) {
                        firstLine = ukCompaniesClaim[0].Name + ', ';
                    }
                    if(String.isNotBlank(ukCompaniesClaim[0].Address1__c)) {
                        firstLine = firstLine + ukCompaniesClaim[0].Address1__c + ', ';
                    }
                    this.q18a = firstLine.removeEnd(', ');
                    this.q18b = rowAddress2(ukCompaniesClaim[0]);
                    String country = rowCountryWithComma(ukCompaniesClaim[0]);
                    this.q18c = cityWithCountry(ukCompaniesClaim[0].City__c, country);
                    this.q18d = rowPostcode(ukCompaniesClaim[0]);
                    this.q18e = formatDate(ukCompaniesClaim[0].From_Date__c);
                    this.q18f = formatDate(ukCompaniesClaim[0].To_Date__c);

                    if(String.isBlank(rowAddress2(ukCompaniesClaim[0]))) {
                        this.q18b = cityWithCountry(ukCompaniesClaim[0].City__c, country);
                        this.q18c = '';
                        this.q18d = rowPostcode(ukCompaniesClaim[0]);
                    }
                }

                if(ukCompaniesClaim.size()>1 && ukCompaniesClaim[1] != null) {
                    String firstLine = '';
                    if(String.isNotBlank(ukCompaniesClaim[1].Name)) {
                        firstLine = ukCompaniesClaim[1].Name + ', ';
                    }
                    if(String.isNotBlank(ukCompaniesClaim[1].Address1__c)) {
                        firstLine = firstLine + ukCompaniesClaim[1].Address1__c + ', ';
                    }
                    this.q18h = firstLine.removeEnd(', ');
                    this.q18i = rowAddress2(ukCompaniesClaim[1]);
                    String country = rowCountryWithComma(ukCompaniesClaim[1]);
                    this.q18j = cityWithCountry(ukCompaniesClaim[1].City__c, country);
                    this.q18k = rowPostcode(ukCompaniesClaim[1]);
                    this.q18l = formatDate(ukCompaniesClaim[1].From_Date__c);
                    this.q18m = formatDate(ukCompaniesClaim[1].To_Date__c);

                    if(String.isBlank(rowAddress2(ukCompaniesClaim[1]))) {
                        this.q18i =  cityWithCountry(ukCompaniesClaim[1].City__c, country);
                        this.q18j = '';
                        this.q18k = rowPostcode(ukCompaniesClaim[1]);
                    }
                }

                if(ukCompaniesClaim.size()>2) {
                    Integer index = 0;
                    notes = notes + '===================\n';
                    notes = notes + 'Q18 - Additional Info: \n\n';
                    for(Claimant_Company__c item : ukCompaniesClaim) {
                        index ++;
                        if(index>2) {
                            // 26/11/2026: as "Q15 - Additional Info" (no UK, no town twice, "NW5", "from - to")
                            notes = notes + 'Employer ' + index + ': ' + additionalRowText(item, true);
                            notes = notes + '\n\n';
                        }
                    }
                }
            }

            

            // ---- Q50 (owner's decision of 23/11/2026; audit E3 / F2) ----
            // Q49 asks whether the claimant was employed in the UK, or by a UK employer, and paid NI as an employee in
            // the 2 years before State Pension age ("No Go to question 51"). Q50 is its follow-up: "Did you pay these
            // contributions through an employer? ... Tell us about any UK or Isle of Man employers you have had while
            // you were outside the UK or Isle of Man" (name and address, payroll number, dates). So its boxes are the
            // CLAIMANT's own employers, and only when Q49 is Yes. They carried the husband's or wife's employers,
            // without the employer's name, whatever Q49 said. His employers are never hers: no fallback here.
            // The claim does not say which jobs fell in those 2 years: the two that ended last are printed, name and
            // address as in Q18. Every own employer is already on the form (Q18, or "Q18 - Additional Info"), so
            // Q50 sends nothing more to Other information.
            // NOT ticked: the form's two boxes "Did you pay these contributions through an employer?" (q50_yes /
            // q50_no). The claim holds no answer to that question; a rule for it is the owner's to give.
            List<Claimant_Company__c> q50Employers = app.Work_In_UK_during_2_years__c == true
                ? endedLast(ukCompaniesClaim) : new List<Claimant_Company__c>();
            if (q50Employers.size() > 0) {
                Claimant_Company__c job = q50Employers[0];
                String country = rowCountryWithComma(job);
                this.q50a = joinParts(new List<String>{ job.Name, job.Address1__c });
                this.q50b = rowAddress2(job);
                this.q50c = cityWithCountry(job.City__c, country);
                this.q50d = rowPostcode(job);
                this.q50f = formatDate(job.From_Date__c);
                this.q50g = formatDate(job.To_Date__c);
                if (String.isBlank(rowAddress2(job))) {
                    this.q50b = cityWithCountry(job.City__c, country);
                    this.q50c = '';
                }
            }
            if (q50Employers.size() > 1) {
                Claimant_Company__c job = q50Employers[1];
                String country = rowCountryWithComma(job);
                this.q50h = joinParts(new List<String>{ job.Name, job.Address1__c });
                this.q50i = rowAddress2(job);
                this.q50j = cityWithCountry(job.City__c, country);
                this.q50k = rowPostcode(job);
                this.q50m = formatDate(job.From_Date__c);
                this.q50n = formatDate(job.To_Date__c);
                if (String.isBlank(rowAddress2(job))) {
                    this.q50i = cityWithCountry(job.City__c, country);
                    this.q50j = '';
                }
            }

            // ---- The husband's or wife's UK addresses and employers (audit E2 / E3) ----
            // The form has no question for them: Q21-Q28 ask the name, the NI number, "did they ever work or live in
            // the UK", the address now and the dates. On a claim made on the husband's or wife's record they are what
            // lets the DWP trace that record, so they are on the form: every row, in Other information, under a
            // heading that says whose they are ("Husband's UK addresses", "Late husband's UK employers"), the
            // employer's name included. On a Remarried claim the two blocks come after "Previous marriage" (the end of
            // this constructor), which is where the reader learns who the former or late husband is. A text typed in
            // the IPCBR1 Editor still replaces the whole of Other information: it is printed as it was typed.
            String rowsOwner = spouseRowsOwner(app);
            String spouseRows = '';
            String spouseAddressLines = '';
            for (Claimant_Company__c item : ukAddressesPartner) {
                String line = ukRowLine(item, false);
                if (String.isNotBlank(line)) spouseAddressLines += line + '\n\n';
            }
            if (String.isNotBlank(spouseAddressLines)) {
                spouseRows += '===================\n' + rowsOwner + ' UK addresses: \n\n' + spouseAddressLines;
            }
            String spouseEmployerLines = '';
            for (Claimant_Company__c item : ukCompaniesPartner) {
                String line = ukRowLine(item, true);
                if (String.isNotBlank(line)) spouseEmployerLines += line + '\n\n';
            }
            if (String.isNotBlank(spouseEmployerLines)) {
                spouseRows += '===================\n' + rowsOwner + ' UK employers: \n\n' + spouseEmployerLines;
            }
            Boolean spouseRowsAfterPreviousMarriage = app.Claimant_marital_Status__c == 'Remarried';
            if (!spouseRowsAfterPreviousMarriage) {
                notes = notes + spouseRows;
            }

            this.q19_no = app.Claimant_has_Proof_Of_UK_Work__c ? false : true;
            this.q19_yes = app.Claimant_has_Proof_Of_UK_Work__c ? true : false;

            this.q20_single = app.Claimant_marital_Status__c == 'Single' ? true : false;
            this.q20_married = app.Claimant_marital_Status__c == 'Married'? true : false;
            if(app.Claimant_marital_Status__c == 'Civil Partner') {
                this.q20_married = true;
            }
            // Remarried (call of 11/11/2026 17h13): Q20 asks for the CURRENT status, so married
            Boolean remarried = app.Claimant_marital_Status__c == 'Remarried';
            if (remarried) {
                this.q20_married = true;
            }
            this.q20_divorced = app.Claimant_marital_Status__c == 'Divorced'? true : false;
            this.q20_annulled = app.Claimant_marital_Status__c == 'Annulled'? true : false;
            this.q20_separated = app.Claimant_marital_Status__c == 'Separated'? true : false;
            this.q20_widowed = app.Claimant_marital_Status__c == 'Widowed'? true : false;

            if (remarried) {
                // BR1 Q20: "If married more than once give details of previous marriages in the section named 'Other
                // information'". Q21-Q28 are the current husband / wife; the spouse of the form's section 3 (the former
                // one, whose UK record we claim on) goes in Other information (previousMarriageBlock).
                this.q21 = ((String) given1111b(app).get('Current_Spouse_Last_Name__c'));
                this.q22 = ((String) given1111b(app).get('Current_Spouse_First_Name__c'));
                this.q23 = '';
                this.q24 = ninoForBox(((String) given1111b(app).get('Current_Spouse_Nino__c')));
                this.q25_yes = false;
                this.q25_no = false;
                this.q27 = formatDate(((Date) given1111b(app).get('Current_Spouse_DOB__c')));
                this.q28 = formatDate(((Date) given1111b(app).get('Date_Of_Remarriage__c')));
                this.q29 = '';
                this.q30 = '';
                // Q31-Q33 "Are you sending your ... certificate?": No. We send certified copies, never the originals, and
                // "Yes" asks the DWP to post the certificate back (John, 23/11/2026). The copies are note 1 of Other information.
                this.q31_no = true;
                this.q31_yes = false;
                this.q32_no = ((String) given1111b(app).get('Previous_Marriage_Ended__c')) == 'Divorced';
                this.q33_no = ((String) given1111b(app).get('Previous_Marriage_Ended__c')) == 'Widowed';
            } else if(app.Claimant_marital_Status__c != 'Single') {
                this.q21 = app.Partner_Surname__c;
                this.q22 = String.isNotBlank(app.Partner_First_Name__c) ? app.Partner_First_Name__c + ' ' + app.Partner_Other_Name__c : app.Partner_Other_Name__c;
                if(String.isBlank(app.Partner_Other_Name__c)) {
                    this.q22 = app.Partner_First_Name__c;
                }
                if(String.isBlank(app.Partner_Other_Name__c) && String.isBlank(app.Partner_First_Name__c)) {
                    this.q22 = '';
                }
                // The whole name typed in Middle Name(s) ("Desmond Victor Waters", C05502) printed "Desmond Desmond
                // Victor Waters": Q22 is the other names in full, without the surname or the first name twice (12/11/2026)
                this.q22 = otherNamesInFull(app.Partner_First_Name__c, app.Partner_Other_Name__c, app.Partner_Surname__c);

                this.q23 = app.Partner_Maiden_Name__c;
                this.q24 = ninoForBox(app.Partner_Nino__c);

                this.q25_yes = app.Partner_Ever_Lived_UK__c ? true : false;
                this.q25_no = app.Partner_Ever_Lived_UK__c ?  false : true;

                if(!app.Partner_same_as_claimant__c) {
                    this.q26a = app.Partner_Address1__c;
                    this.q26b = app.Partner_Address2__c;
                    String addressPartnerStr = '';
                    addressPartnerStr = String.isNotBlank(app.Partner_City__c) ? app.Partner_City__c + ', ' : '';
                    // "Co." only while city, county and country still fit the line
                    String partnerCountyStr = countyForPrint(app.Partner_State_Name__c, app.Partner_Country__c);
                    if (joinParts(new List<String>{ app.Partner_City__c, partnerCountyStr, app.Partner_Country__c }).length() > ONE_LINE_FITS) partnerCountyStr = app.Partner_State_Name__c;
                    addressPartnerStr = String.isNotBlank(partnerCountyStr) ? addressPartnerStr + partnerCountyStr + ', ' : addressPartnerStr;
                    addressPartnerStr = String.isNotBlank(app.Partner_Country__c) ? addressPartnerStr + app.Partner_Country__c + ', ' : addressPartnerStr;
                    this.q26c = addressPartnerStr.removeEnd(', ');
                    this.q26d = app.Partner_Postcode__c;

                    if(String.isBlank(app.Partner_Address2__c)) {
                        this.q26b =  addressPartnerStr.removeEnd(', ');
                        this.q26c = '';
                        this.q26d = app.Partner_Postcode__c;
                    }
                }
                // Not known (11/11/2026 17h13): a blank Q26 reads as "same address as you"
                if (given1111b(app).get('Partner_Address_Unknown__c') == true) {
                    this.q26a = 'Not known';
                    this.q26b = '';
                    this.q26c = '';
                    this.q26d = '';
                }
                

                this.q27 = formatDate(app.Partner_DOB__c);
                this.q28 = formatDate(app.Claimant_date_Of_Marriage__c);
                this.q29 = formatDate(app.Claimant_date_Of_Divorce__c);
                this.q30 = formatDate(app.Claimant_date_Of_Bereavement__c);
                // Q30 is for widows: a divorced client's former spouse who died since goes in Other information
                if (app.Claimant_marital_Status__c == 'Divorced') {
                    this.q30 = '';
                }

                // No selector in source JSON
                // Q31-Q33: No (certified copies are sent, not the originals; John, 23/11/2026). Q32 only for a divorce,
                // Q33 only for a widow or widower; otherwise they do not apply and stay empty.
                this.q31_no = true;
                this.q31_yes = false;

                if(app.Claimant_marital_Status__c == 'Divorced') {
                    this.q32_no = true;
                }

                if(app.Claimant_marital_Status__c == 'Widowed') {
                    this.q33_no = true;
                }
            }

            // Q46 asks "claim from the earliest date possible?". The portal only offers a start date
            // (today or a chosen date), so the answer is always "No" and Q46a carries that start date.
            // Until 23/11/2026 "Yes" was ticked on every claim: the code still sent q46_yes for "claiming from today",
            // written when the template's two boxes carried each other's name. The portal's template of 15/10/2026
            // (IPCBR1 12/25 v4.0) names them by their printed label, so q46_no is the box beside "No" (seen ticked
            // "Yes" on C05512's BR1 of 23/11/2026, and by John on the QC call: "No is the default. No, that's wrong").
            this.q46_no = true;
            this.q46_yes = false;

            this.q46a = formatDate(app.DocuSign_Date__c);

            Boolean selfEmployedUK = app.Ever_Self_Employed_UK_after_1978__c == true;
            this.q47_no = !selfEmployedUK;
            this.q47_yes = selfEmployedUK;

            // Q48 "Have you been paying reduced rate NI contributions?" is the married woman's stamp. The forms ask it
            // twice: step 2 ("Ever Paid UK Married Woman's Stamp?", Claimant_Ever_Paid_Married_Woman_s_Stam__c) and
            // step 6 ("Did you ever pay reduced UK National Insurance ...?", Ever_Pay_Reduced_UK_nino__c, shown only
            // to some claimants). Only step 6 was read here, and only step 2 on the Client Summary. Owner's decision
            // of 23/11/2026: Yes when EITHER answer is Yes, on both documents. Step 2 is read from the populated
            // fields, so a caller whose query does not select it still works.
            // (Q47 is another question, self-employment in the UK since 6 April 1978, and is not touched.)
            Boolean reducedRate = app.Ever_Pay_Reduced_UK_nino__c == true || given.get('Claimant_Ever_Paid_Married_Woman_s_Stam__c') == true;
            this.q48_no = !reducedRate;
            this.q48_yes = reducedRate;

            this.q49_no = app.Work_In_UK_during_2_years__c  ? false : true;
            this.q49_yes = app.Work_In_UK_during_2_years__c ? true : false;

            

            List<BenefitWrapper> benefits = new List<BenefitWrapper>();

            if(app.Claimant_State_Pension__c || (withSpouse && app.Partner_State_Pension__c)) {
                benefits.add(new BenefitWrapper('State Pension', app.Claimant_State_Pension__c, (withSpouse && app.Partner_State_Pension__c)));
            }
            if(app.Claimant_Graduated_Retirement_Benefit__c || (withSpouse && app.Partner_Graduated_Retirement_Benefit__c)) {
                benefits.add(new BenefitWrapper('Graduated Retirement Benefit', app.Claimant_Graduated_Retirement_Benefit__c, (withSpouse && app.Partner_Graduated_Retirement_Benefit__c)));
            }
            if(app.Claimant_Widows_Benefit__c || (withSpouse && app.Partner_Widows_Benefit__c)) {
                benefits.add(new BenefitWrapper('Widows Benefit', app.Claimant_Widows_Benefit__c, (withSpouse && app.Partner_Widows_Benefit__c)));
            }
            if(app.Claimant_Bereavement_Benefit__c || (withSpouse && app.Partner_Bereavement_Benefit__c)) {
                benefits.add(new BenefitWrapper('Bereavement Benefit', app.Claimant_Bereavement_Benefit__c, (withSpouse && app.Partner_Bereavement_Benefit__c)));
            }
            if(benefits.size()>0) {
                this.q51_yes = true;

                this.q51a = benefits[0].name;
                this.q51b_you = benefits[0].you;
                this.q51b_partner = benefits[0].partner;
                // "Reference on any DWP letters" of the husband or wife, when it is a reference and not a paragraph
                String dwpRef = partnerDwpReference == null ? '' : partnerDwpReference.trim();
                // ... and has a digit in it: "N/A" or "no, worked on London Transport" is not a reference
                Boolean shortRef = String.isNotBlank(dwpRef) && dwpRef.length() <= 30 && !dwpRef.contains('\n') && Pattern.matches('.*\\d.*', dwpRef);
                if (shortRef && benefits[0].partner) this.q51c = dwpRef;
                if (shortRef && benefits.size() > 1 && benefits[1].partner) this.q51f = dwpRef;
                if (shortRef && benefits.size() > 2 && benefits[2].partner) this.q51i = dwpRef;

                if(benefits.size()>1) {
                    this.q51d = benefits[1].name;
                    this.q51e_you = benefits[1].you;
                    this.q51e_partner = benefits[1].partner;
                }

                if(benefits.size()>2) {
                    this.q51g = benefits[2].name;
                    this.q51h_you = benefits[2].you;
                    this.q51h_partner = benefits[2].partner;
                }
                if(benefits.size()>3) {
                    Integer index = 0;
                    notes = notes + '===================\n'; 
                    notes = notes  + 'Q51 - Additional Info: \n\n';
                    for(BenefitWrapper item : benefits) {
                        index ++;
                        if(index>3) {
                             notes = notes  + 'Name of benefit entitlement: ' + item.name + ' ';
                             notes = notes  + 'Getting this or waiting to hear about this: ';
                            if(item.you && !item.partner) {
                                notes = notes  +  'You\n\n';
                            }
                            else if (!item.you && item.partner) {
                                notes = notes  +  'Your husband, wife or civil partner\n\n';
                            }
                            else if(item.you && item.partner) {
                                notes = notes  +  'You and Your husband, wife or civil partner\n\n';
                            }
                        }
                    }
                }
                
            } else {
                this.q51_no = true;
            }           

            

            // No selector in source JSON
            this.q52_no = true;

            this.q53_no = app.Claimant_Minded_Kids__c  ? false : true;
            this.q53_yes = app.Claimant_Minded_Kids__c ? true : false;

            if(app.Clamant_Children__r.size()>0) {
                Integer index = 0;  
                notes = notes + '===================\n'; 
                notes = notes + 'Q53 - Additional Info: \n\n';
                for(Claimant_Child__c item : app.Clamant_Children__r) {
                    index ++;
                    notes = notes + 'Child' + index + ': ';
                    if(String.isNotBlank(item.Name)) {
                        notes = notes + item.Name + ', ';
                    }
                    if(item.Dob__c != null) {
                        notes = notes + formatDate(item.Dob__c) + ', ';
                    }
                    if(item.Minded_From__c != null) {
                            notes = notes + formatDate(item.Minded_From__c) + ', ';
                    }
                    if(item.Minded_To__c != null) {
                            notes = notes + ' - ' + formatDate(item.Minded_To__c) + ', ';
                    }
                    if(String.isNotBlank(item.Nino__c)) {
                        notes = notes + item.Nino__c + ', ';
                    }
                    notes = notes.removeEnd(', ');
                    notes = notes + '\n\n';  
                }
            }

            this.q54_no = app.Is_Your_Partner_Currently_Get_Pension__c  ? false : true;
            this.q54_yes = app.Is_Your_Partner_Currently_Get_Pension__c ? true : false;

            if(String.isNotBlank(app.isYourPartnerCurrentlyGetPensionText__c)) {
                notes = notes + '===================\n';
                notes = notes + 'Q54 - Additional Info: \n\n' + app.isYourPartnerCurrentlyGetPensionText__c;
                notes = notes + '\n\n';
            }
            // QC call of 23/11/2026: the boxes of Q54 were left empty. One benefit fits there: its name, who gets it
            // (husband and wife both, as a rule) and the office that pays it. The line per person stays in Other information.
            if (this.q54_yes) {
                // a late or former husband or wife gets nothing now (a line about them may be left from an earlier status)
                Boolean spouseAlive = withSpouse && app.Claimant_marital_Status__c != 'Widowed' && app.Claimant_marital_Status__c != 'Divorced';
                List<String> local = localPensions(app.isYourPartnerCurrentlyGetPensionText__c);
                if (local != null) {
                    String ownPension = local[0];
                    String spousePension = spouseAlive ? local[1] : '';
                    this.q54a = localPensionName(ownPension, spousePension);
                    this.q54b_you = String.isNotBlank(ownPension);
                    this.q54b_partner = String.isNotBlank(spousePension);
                } else if (String.isNotBlank(app.isYourPartnerCurrentlyGetPensionText__c)) {
                    // free text (every claim until the long form's pickers are live): who gets it is not known, so no
                    // box is ticked for a couple. With no husband or wife alive it can only be the client.
                    String freeText = app.isYourPartnerCurrentlyGetPensionText__c.trim();
                    this.q54a = freeText.length() <= ONE_LINE_FITS && !freeText.contains('\n') ? freeText : SEE_NOTES;
                    if (!spouseAlive) this.q54b_you = true;
                }
                // "Reference number, if known" (q54c) stays blank: the DWP has the PPS number and asks the office below
                // (John, 26/11/2026: "we don't have a reference number... skip that one")
                if (String.isNotBlank(this.q54a)) {
                    List<String> office = localOffice(app.Current_Address_Abroad_Country_Name__c);
                    this.q54d = office[0];
                    this.q54e = office[1];
                    this.q54f = office[2];
                    this.q54g = office[3];
                }
            }
            
            this.q55 = app.Claimant_nationality__c;
            this.q55a = true;
            this.q55b = true;

            contryLivedList = new List<Claimant_Country_lived__c>();
            // Single (12/11/2026 audit): spouse rows left on the record are not the client's countries
            List<Claimant_Country_lived__c> livedIn = new List<Claimant_Country_lived__c>();
            if (app.ClaimantCountrieslived__r != null) {
                for (Claimant_Country_lived__c livedRow : app.ClaimantCountrieslived__r) {
                    if (withSpouse || livedRow.getPopulatedFieldsAsMap().get('Is_Partner__c') != true) livedIn.add(livedRow);
                }
            }
            // In date order (26/11/2026): Country 1 is the earliest, so the time in Ireland before the UK comes first
            livedIn = byFromDate(livedIn);

            if(livedIn.size()>0) { 
                contryLivedList.addAll(livedIn);

                if(livedIn[0] != null) {
                    // Slide 202: every country prints Lived and Worked and Q58 Yes; "live here now" only sets CURRENT (04/11/2026)
                    this.q55a = true;
                    this.q55b = true;

                    this.q56 = livedIn[0].Name;

                    this.q57 = formatDate(
                        livedIn[0].From_date__c
                    );

                    this.q57a = formatDate(
                        livedIn[0].To_Date__c
                    );

                    if( livedIn[0].Is_Live_Here_Now__c) {
                        this.q57a = 'CURRENT';
                    }

                    // "N/A" = worked there for a UK employer, NI paid in the UK: did not pay in that country (John, 11/11/2026)
                    this.q58_no = !paidThere(livedIn[0].Social_Security_Number__c);
                    this.q58_yes = !this.q58_no;

                    this.q58a =
                        livedIn[0].Social_Security_Number__c;
                    if(livedIn[0].Name == 'Australia') {
                        this.q59 = 'Services Australia\n' + 'Seniors Services\n' + 'PO Box 7808\n' + 'Canberra BC ACT 2610\n' + 'Australia\n';
                    } else if (livedIn[0].Name == 'Ireland') {
                        this.q59 = 'Dept of Social Protection\n' + 'College Road\n' + 'Sligo, F91 T384\n' + 'Ireland\n';
                    } else if (livedIn[0].Name == 'Canada') {
                        this.q59 = 'Service Canada\n' + 'International Operations\n' + 'PO Box 250\n' + 'Fredericton NB E3B 4Z6\n' + 'Canada\n';
                    }
                    
                }

                if(livedIn.size()>1 && livedIn[1] != null) {
                    this.q59a = true;
                    this.q59b = true;

                    this.q60 = livedIn[1].Name;

                    this.q61a = formatDate(
                        livedIn[1].From_date__c
                    );

                    this.q61b = formatDate(
                        livedIn[1].To_Date__c
                    );
                    if( livedIn[1].Is_Live_Here_Now__c) {
                        this.q61b = 'CURRENT';
                    }

                    this.q62_no = !paidThere(livedIn[1].Social_Security_Number__c);
                    this.q62_yes = !this.q62_no;

                    this.q62a =
                        livedIn[1].Social_Security_Number__c;
                     if(livedIn[1].Name == 'Australia') {
                        this.q63 = 'Services Australia\n' + 'Seniors Services\n' + 'PO Box 7808\n' + 'Canberra BC ACT 2610\n' + 'Australia\n';
                    } else if (livedIn[1].Name == 'Ireland') {
                        this.q63 = 'Dept of Social Protection\n' + 'College Road\n' + 'Sligo, F91 T384\n' + 'Ireland\n';
                    } else if (livedIn[1].Name == 'Canada') {
                        this.q63 = 'Service Canada\n' + 'International Operations\n' + 'PO Box 250\n' + 'Fredericton NB E3B 4Z6\n' + 'Canada\n';
                    }
                }

                if(livedIn.size()>2) {
                    Integer index = 0; 
                    notes = notes + '===================\n';  
                    notes = notes + 'Q55 - Additional Info: \n\n';      
                    for(Claimant_Country_lived__c item : livedIn) {
                        index ++;
                        if(index>2) { 
                            notes = notes + 'Country ' + index + ': ';                         
                            if (String.isNotBlank(item.Name)) {
                                notes = notes + item.Name + ', ';
                            }
                            if (item.From_date__c != null) {
                                notes = notes + formatDate(item.From_date__c);
                            }
                            if (item.To_Date__c != null) {
                                notes = notes +  ' - ' + formatDate(item.To_Date__c) + ', ';
                            }
                            if(item.Is_Live_Here_Now__c) {
                                notes = notes + ' - CURRENT, ';
                            }
                            notes = notes + 'Lived and worked, Did you pay into the social security system of that country? - ' + (paidThere(item.Social_Security_Number__c) ? 'Yes' : 'No') + ', ';
                            if (String.isNotBlank(item.Social_Security_Number__c)) {
                                notes = notes + item.Social_Security_Number__c + ', ';
                            }
                            notes = notes.removeEnd(', ');
                            notes = notes + '\n\n';                            
                        }
                    }
                }
                
                
            }

            notes = notes + previousMarriageBlock(app);
            // Remarried: the previous husband's or wife's UK rows, after the block that says who he or she is
            if (spouseRowsAfterPreviousMarriage) {
                notes = notes + spouseRows;
            }
            String otherNotes = plainText(app.Notes__c);
            notes = String.isBlank(otherNotes) ? notes : notes + '===================\n' + 'Other Notes - Additional Info: \n\n' + otherNotes;

            // Note 1 is new (John, 23/11/2026): Q11 and Q31-Q33 say "No" to sending certificates because certified
            // copies go in the envelope, and this says so at the top.
            // QC call of 26/11/2026 (John): no "Please note:" heading ("I'd kill off that to give us a bit more space"),
            // and note 7 asks to verify, with "Retirement" and "where applicable". OLD_HEADING / OLD_NOTE_7 /
            // NOTE_7 are what a text saved in the IPCBR1 Editor before that day was brought up to date with.
            this.q64 =
                ' 1 - Certified copies of ID and of marriage, divorce and death certificates, as applicable, are enclosed.\n\n' +
                ' 2 - This is a first-time claim — not a LEAP underpayment review.\n\n' +
                ' 3 - Claim is deferred, not a late claim. Do not apply 12-month backdating or treat as retrospective arrears.\n\n' +
                ' 4 - Pre-2016 (old system) rules only apply.\n\n' +
                ' 5 - Post-2016 10-year minimum qualifying period does not apply.\n\n' +
                ' 6 - Authorised representative is XtraPension Ltd (Letter of Authority encl).\n\n' +
                BP_BR1_Wrapper.NOTE_7 + '\n\n' +
                ' 8 - Trace existing NINO, or allocate a DWP administrative NINO if none exists.\n\n' +
                ' 9 - Process under the reciprocal agreement rules for claimant\'s country of residence.\n\n' +
                '10 - Claimant confirms no Adult Dependency Increase or disqualifying overlapping benefits were received during the deferral period.\n\n' +
                notes;
            // What the automatic text is, for the editor (XpBr1OtherInfoEditor)
            this.q64Automatic = this.q64;
            // The IPCBR1 Editor has one box for the whole of Other information (John, 23/11/2026). A text saved there
            // is printed as it is, in place of the automatic one, until the box is emptied.
            String typed = otherInformationTyped(app);
            if (String.isNotBlank(typed)) this.q64 = typed;

            this.q67 = false;
        }
    }

    public class BenefitWrapper {
        public String name;
        public Boolean you;
        public Boolean partner;
        public BenefitWrapper(String name, Boolean you, Boolean partner) {
            this.name = name;
            this.you = you;
            this.partner = partner;
        }
    }
}