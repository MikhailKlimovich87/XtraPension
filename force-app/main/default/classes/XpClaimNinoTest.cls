/**
 * XpClaimNino: which texts of a NINO field are a National Insurance number (audit of 22-23/11/2026).
 */
@IsTest
private class XpClaimNinoTest {

    @IsTest
    static void aNinoIsReadWhateverSeparatesItsParts() {
        System.assertEquals('AB123456C', XpClaimNino.asNino('AB123456C'));
        System.assertEquals('AB123456C', XpClaimNino.asNino('ab123456c'));
        System.assertEquals('AB123456C', XpClaimNino.asNino(' ab 12 34 56 c '));
        System.assertEquals('AB123456C', XpClaimNino.asNino('AB-12-34-56-C'));
        System.assertEquals('AB123456C', XpClaimNino.asNino('AB.12.34.56.C'));
        System.assertEquals('AB123456C', XpClaimNino.asNino('AB/12/34/56/C'));
        // a non-breaking space (pasted from a letter or a web page) and a tab
        System.assertEquals('AB123456C', XpClaimNino.asNino('AB 12 34 56 C'));
        System.assertEquals('AB123456C', XpClaimNino.asNino('AB\t12 34 56\tC'));
        // a temporary number counts
        System.assertEquals('TN070355F', XpClaimNino.asNino('TN 07 03 55 F'));
    }

    @IsTest
    static void whatIsNotANinoIsNotOne() {
        for (String text : new List<String>{
            null, '', '   ', 'NA', 'N/A', 'n/a', 'none', 'None', 'NOT KNOWN', 'not known', 'Forgot', '-', 'unknown',
            'AB1234567C',      // a digit too many
            'AB12345C',        // a digit short
            'AB123456',        // no letter at the end
            'A1234567C', '123456789', 'ABC123456', 'AB12345 6CD', 'AB123456C AB123456C'
        }) {
            System.assertEquals(null, XpClaimNino.asNino(text), 'taken for a NINO: ' + text);
        }
    }

    @IsTest
    static void compactKeepsLettersAndDigitsOnly() {
        System.assertEquals('', XpClaimNino.compact(null));
        System.assertEquals('NOTKNOWN', XpClaimNino.compact('Not known.'));
        System.assertEquals('AB123456C', XpClaimNino.compact('ab-12.34 56 c'));
    }
}