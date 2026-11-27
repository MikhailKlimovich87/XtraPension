/**
 * Postcodes on a claim: one rule for each question, for BP_MissingInfo (owner's decision of 25/11/2026 with John's
 * instruction to the validation agents of 20/11/2026, docs/claims-audit-2026-11-22/findings-raw.md, section N).
 * Nothing here changes what a document prints.
 *
 *  - isNotKnown: the box says the postcode is not known: "NA", "N/A", "N.A.", "NOT KNOWN", "UNKNOWN", "NONE" (any case;
 *    spaces, dots, slashes and dashes aside). The agents type it for an address that had no postcode.
 *  - isInvented: a value typed only to fill the box: one character repeated ("XXXX", "0000", "-", "."), or a letter or
 *    two followed by one digit repeated at least four times ("FB111111"). Four, so that a first part with its sector
 *    ("B11 1", "W11 1") is not one; "D11" (Dublin 11) is not one either.
 *  - isFullUk: a whole UK postcode, outward + inward code ("BT30 6AA", "SW1A 1AA", "W4 5TF", "GIR 0AA"), with or
 *    without the space, any case, extra spaces aside.
 *  - isUkFirstPart: the first part of a UK postcode, what John told the agents to type when the whole one is not
 *    known: the outward code alone ("S35", "N7", "BT1", "SW1A") or with the sector digit ("NW5 2", "CV37 0", "W4 5").
 *    Outward codes are A9, A99, AA9, AA99, A9A, AA9A, with the letters each position may hold.
 *  - isUkCountry: a row's or an address's country is the UK ("United Kingdom" is what the claim rows hold).
 */
public with sharing class XpPostcode {

    private static final Set<String> NOT_KNOWN = new Set<String>{ 'NA', 'NOTKNOWN', 'UNKNOWN', 'NONE' };

    private static final String OUTWARD = '[A-PR-UWYZ](?:[0-9][0-9]?|[A-HK-Y][0-9][0-9]?|[0-9][A-HJKPSTUW]|[A-HK-Y][0-9][ABEHMNPRVWXY])';
    // the inward code (9AA) never holds C, I, K, M, O or V; GIR 0AA is the one exception to the outward shapes
    private static final Pattern FULL_UK = Pattern.compile('GIR0AA|' + OUTWARD + '[0-9][ABD-HJLNP-UW-Z]{2}');
    private static final Pattern FIRST_PART_UK = Pattern.compile(OUTWARD + '[0-9]?');
    private static final Pattern LETTERS_THEN_DIGITS = Pattern.compile('([A-Z]{1,2})([0-9]{4,})');

    private static final Set<String> UK = new Set<String>{
        'united kingdom', 'uk', 'u.k.', 'gb', 'great britain', 'britain', 'england', 'scotland', 'wales', 'northern ireland'
    };

    public static Boolean isNotKnown(String value) {
        if (String.isBlank(value)) return false;
        return NOT_KNOWN.contains(value.toUpperCase().replaceAll('[\\s\\u00A0./\\-]', ''));
    }

    public static Boolean isInvented(String value) {
        String v = compact(value);
        if (v == '') return false;
        if (sameCharacter(v)) return true;
        Matcher m = LETTERS_THEN_DIGITS.matcher(v);
        return m.matches() && sameCharacter(m.group(2));
    }

    public static Boolean isFullUk(String value) {
        String v = compact(value);
        return v != '' && FULL_UK.matcher(v).matches();
    }

    public static Boolean isUkFirstPart(String value) {
        String v = compact(value);
        return v != '' && FIRST_PART_UK.matcher(v).matches();
    }

    public static Boolean isUkCountry(String country) {
        return !String.isBlank(country) && UK.contains(country.trim().toLowerCase());
    }

    // Upper-case, every space (non-breaking ones too) taken out
    private static String compact(String value) {
        return value == null ? '' : value.replaceAll('[\\s\\u00A0]', '').toUpperCase();
    }

    private static Boolean sameCharacter(String v) {
        return v.replace(v.substring(0, 1), '') == '';
    }
}