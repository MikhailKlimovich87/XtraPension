public with sharing class TwilioSmsSender {

    public static final String ACCOUNT_ID =
        XtraPension_Data__c.getInstance().Twilio_Account__c;
    public static final String TOKEN_ID =
        XtraPension_Data__c.getInstance().Twilio_Token__c;
    public static final String FROM_NAME = 'XtraPension';
    public static final String TWILIO_FROM_NUMBER = '+19033076997';

    // Phone prefixes where Twilio refuses the "XtraPension" name as sender (error 21612), so the SMS goes from
    // TWILIO_FROM_NUMBER. 10/11/2026: Canada (and the rest of +1), Spain and Belgium refused it and were delivered
    // from the number; Australia, New Zealand and South Africa were on the number already.
    public static final List<String> NUMBER_PREFIXES =
        new List<String>{'+1', '+61', '+64', '+27', '+34', '+32'};

    // Same rule by address country, only used when the phone is not saved in +international form.
    public static final Set<String> ALPHA_SENDER_COUNTRIES =
        new Set<String>{'AU', 'NZ', 'US', 'CA', 'ZA', 'ES', 'BE'};

    private static final Map<String, String> DIAL_CODES = new Map<String, String>{
        'IE' => '353', 'GB' => '44', 'AU' => '61', 'NZ' => '64', 'US' => '1', 'CA' => '1', 'ZA' => '27',
        'ES' => '34', 'FR' => '33', 'DE' => '49', 'NL' => '31', 'BE' => '32', 'CH' => '41', 'IT' => '39',
        'PT' => '351'
    };

    /**
     * The sender Twilio accepts for this phone: the number for NUMBER_PREFIXES, the "XtraPension" name elsewhere.
     * Decided by the phone, not the address (a client living in Ireland with a US mobile needs the number).
     */
    public static String fromFor(String phoneNumber, String countryCode) {
        String to = toE164(phoneNumber, countryCode);
        if (to != null && to.startsWith('+')) {
            for (String prefix : NUMBER_PREFIXES) {
                if (to.startsWith(prefix)) {
                    return TWILIO_FROM_NUMBER;
                }
            }
            return FROM_NAME;
        }
        return countryCode != null && ALPHA_SENDER_COUNTRIES.contains(countryCode.toUpperCase())
            ? TWILIO_FROM_NUMBER
            : FROM_NAME;
    }

    /**
     * +international form, which Twilio needs: drops spaces, dashes, dots and brackets, 00353... becomes +353...,
     * and a local number (087 123 4567) gets the dialling code of the address country. Anything else is left as it was.
     */
    public static String toE164(String phoneNumber, String countryCode) {
        if (String.isBlank(phoneNumber)) {
            return phoneNumber;
        }
        String p = phoneNumber.trim().replaceAll('[\\s\\-\\.\\(\\)]', '');
        if (p.startsWith('+')) {
            return p;
        }
        if (p.startsWith('00') && p.length() > 2 && p.substring(2).isNumeric()) {
            return '+' + p.substring(2);
        }
        String dial = countryCode == null ? null : DIAL_CODES.get(countryCode.toUpperCase());
        if (dial != null && p.isNumeric()) {
            if (p.startsWith('0') && p.length() > 6) {
                return '+' + dial + p.substring(1);
            }
            if (p.startsWith(dial) && p.length() >= dial.length() + 8) {
                return '+' + p;
            }
        }
        return phoneNumber.trim();
    }

    /**
     * Sends an SMS through Twilio.
     * Returns null if phoneNumber is blank (no callout is attempted).
     * If Twilio refuses the "XtraPension" sender for that number (21612), sends once more from the number.
     */
    public static HttpResponse send(String message, String phoneNumber, String countryCode) {
        if (String.isBlank(phoneNumber)) {
            System.debug('TwilioSmsSender: phone number is blank, skipping callout.');
            return null;
        }
        String to = toE164(phoneNumber, countryCode);
        String fromValue = fromFor(to, countryCode);
        HttpResponse res = post(message, to, fromValue);
        if (fromValue == FROM_NAME && refusedSender(res) && Limits.getCallouts() < Limits.getLimitCallouts()) {
            res = post(message, to, TWILIO_FROM_NUMBER);
        }
        return res;
    }

    @TestVisible
    private static Boolean refusedSender(HttpResponse res) {
        if (res == null || res.getStatusCode() != 400) {
            return false;
        }
        String body = res.getBody() == null ? '' : res.getBody();
        return body.contains('<Code>21612</Code>') || Pattern.compile('"code"\\s*:\\s*21612').matcher(body).find();
    }

    private static HttpResponse post(String message, String to, String fromValue) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint('https://api.twilio.com/2010-04-01/Accounts/'
                        + ACCOUNT_ID + '/Messages');
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/x-www-form-urlencoded');

        Blob headerValue = Blob.valueOf(ACCOUNT_ID + ':' + TOKEN_ID);
        req.setHeader('Authorization',
                      'BASIC ' + EncodingUtil.base64Encode(headerValue));

        req.setBody(
            'To='   + EncodingUtil.urlEncode(to, 'UTF-8') +
            '&From=' + fromValue +
            '&Body=' + EncodingUtil.urlEncode(message, 'UTF-8')
        );

        return new Http().send(req);
    }
}