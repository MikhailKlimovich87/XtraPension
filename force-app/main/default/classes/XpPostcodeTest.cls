/**
 * XpPostcode: the four questions BP_MissingInfo asks of a postcode, and the UK country names (owner's decision of
 * 25/11/2026, docs/claims-audit-2026-11-22/findings-raw.md, section N). Every value seen on a real claim in production
 * on 25/11/2026 is here, plus real UK postcodes, Irish Eircodes, Australian and Canadian codes.
 */
@IsTest
private class XpPostcodeTest {

    // a non-breaking space, as a copy-paste from a web page brings it
    private static final String NBSP = String.fromCharArray(new List<Integer>{ 160 });

    private static void each(List<String> values, Boolean expected, String question) {
        for (String v : values) {
            Boolean got = question == 'notKnown' ? XpPostcode.isNotKnown(v)
                : question == 'invented' ? XpPostcode.isInvented(v)
                : question == 'fullUk' ? XpPostcode.isFullUk(v)
                : question == 'firstPart' ? XpPostcode.isUkFirstPart(v)
                : XpPostcode.isUkCountry(v);
            System.assertEquals(expected, got, question + ' of "' + v + '"');
        }
    }

    @IsTest
    static void notKnownWords() {
        each(new List<String>{ 'NA', 'na', ' N/A ', 'n/a', 'N.A.', 'n.a', 'N / A', 'NOT KNOWN', 'Not known', 'not  known', 'NOTKNOWN',
            'UNKNOWN', 'Unknown', 'NONE', 'none', 'N' + NBSP + 'A' }, true, 'notKnown');
        each(new List<String>{ null, '', '   ', 'X', 'XXXX', 'TBC', 'BT1', 'N7', 'SW1A 1AA', 'NAA', 'NAN', 'D04 HX07', 'CRUMLIN', '-', '.' },
            false, 'notKnown');
    }

    @IsTest
    static void inventedValues() {
        // one character repeated, a dash, a dot, a letter or two then one digit repeated (4 times or more)
        each(new List<String>{ 'XXXX', 'xxxx', 'X', 'XX', 'XXXXXXXX', 'XX XX', ' xXx ', '0', '00', '0000', '-', '--', '.', '...', '1111',
            'AAAA', 'FB111111', 'fb111111', 'F1111', 'BT1111', 'B 1111' }, true, 'invented');
        each(new List<String>{ null, '', '  ', 'NA', 'N/A', 'NONE', 'UNKNOWN', 'TBC',
            // partial or old UK codes: not invented (on a UK row they are "not a whole UK postcode")
            'BT1', 'BT30', 'N7', 'N19', 'CV37 0', 'W4 5', 'NW5 2', 'S35', 'LS9', 'TW8 9', 'F2981111', 'SW1',
            // a first part with its sector made of the same digit: not invented (3 digits at most)
            'B11 1', 'W11 1', 'BT22 2', 'B111', 'D111', 'A000',
            // whole UK postcodes
            'SW1A 1AA', 'BT30 6AA', 'W4 5TF', 'SE58RS',
            // Irish: Dublin districts, partial and whole Eircodes, a town typed in the box
            'D11', 'D22', 'D6W', 'P85', 'D04 HX07', 'A92 XP5N', 'D6WK278', 'V93E0C6', 'CRUMLIN',
            // Australian and Canadian
            '2000', '3000', '6000', '0800', 'K1A 0B1', 'M5V 3L9', '123456', 'Test' }, false, 'invented');
    }

    // Known limit: a real Australian postcode made of one digit repeated (Penshurst NSW 2222) reads as invented. It is
    // only a slip for the agent, whose text says to leave it when it is right.
    @IsTest
    static void oneDigitRepeatedIsInventedEvenWhenReal() {
        System.assert(XpPostcode.isInvented('2222'));
    }

    @IsTest
    static void wholeUkPostcodes() {
        each(new List<String>{ 'BT30 6AA', 'SW1A 1AA', 'W4 5TF', 'w4 5tf', 'W45TF', '  bt30   6aa ', 'SE58RS', 'SE153LS', 'N179DB',
            'EC1A 1BB', 'M1 1AE', 'B33 8TH', 'CR2 6XH', 'DN55 1PT', 'GIR 0AA', 'EC4V 3BJ', 'WC1H 9EU', 'N1C 4AA', 'E1W 1AA', 'W1A 0AX',
            'SW1A' + NBSP + '2HB', 'B20 3PU', 'NW5 1TN', 'WD2 1AQ', 'UB11 1FW', 'SO23 9QG', 'EC4Y 8BB', 'NW5 2EE' }, true, 'fullUk');
        each(new List<String>{ null, '', '  ', 'NA', 'N/A', 'XXXX', 'BT1', 'BT30', 'CV37 0', 'W4 5', 'NW5 2', 'S35', 'N7', 'W9', 'TW8 9',
            'F2981111', 'FB111111', 'D04 HX07', 'K1A 0B1', '2000', 'SW1A 1AAA', 'BT30 6CA', 'QA1 1AA', 'BT30-6AA', 'SW1A1A' }, false, 'fullUk');
    }

    // John (training call of 20/11/2026): the first part when the whole postcode is not known, the outward code alone
    // or with the sector digit
    @IsTest
    static void firstPartsOfAUkPostcode() {
        each(new List<String>{ 'S35', 'N7', 'BT1', 'SW1A', 'NW5 2', 'CV37 0', 'W4 5', 'BT30', 'LS9', 'LS6', 'SW1', 'W7', 'TW8 9', 'N19', 'WC1',
            'W9', 'W3', 'B11 1', 'W11 1', 'nw5 2', 'NW52', '  s35 ', 'EC1A', 'EC4V 3', 'SE1P', 'N1C', 'SW1A 1', 'M1' }, true, 'firstPart');
        each(new List<String>{ null, '', '  ', 'NA', 'XXXX', 'FB111111', 'F2981111', 'BT30 6AA', 'SW1A 1AA', 'D04 HX07', 'K1A 0B1', '2000',
            'QA1', 'X1', 'CV37 05', 'NW5 2E', 'GIR', 'TBC', 'London', '-' }, false, 'firstPart');
    }

    @IsTest
    static void ukCountries() {
        each(new List<String>{ 'United Kingdom', ' united kingdom ', 'UK', 'uk', 'GB', 'England', 'Scotland', 'Wales', 'Northern Ireland',
            'Great Britain' }, true, 'ukCountry');
        each(new List<String>{ null, '', 'Ireland', 'Australia', 'Canada', 'test', 'United States', 'Isle of Man' }, false, 'ukCountry');
    }

    // The answers never overlap: a value is at most one of not known, invented, whole UK postcode, first part
    @IsTest
    static void theAnswersDoNotOverlap() {
        for (String v : new List<String>{ 'NA', 'NONE', 'XXXX', '0000', '-', 'FB111111', 'B1111', 'B11 1', 'SW1A 1AA', 'BT1', 'N7', 'NW5 2',
                'F2981111', 'D04 HX07', '2000' }) {
            Integer yes = (XpPostcode.isNotKnown(v) ? 1 : 0) + (XpPostcode.isInvented(v) ? 1 : 0) + (XpPostcode.isFullUk(v) ? 1 : 0)
                + (XpPostcode.isUkFirstPart(v) ? 1 : 0);
            System.assert(yes <= 1, v);
        }
    }
}