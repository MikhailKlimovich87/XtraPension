/**
 * What a new Claims sale is worth to us, on the team's sale e-mail (John, 20/11/2026: "when a sale happens, include what
 * our fee excluding VAT is ... I'd love to see that on the subject line").
 *
 *   Claim C05514 - IRL - Tomas - (Patrick McGonagle) - € 50 sale - € 949 fee excl
 *
 * Salesforce does not hold the estimate the lead got: it lives on the lead in the Claims Close. fetch() asks the hub
 * (xp-hub, POST /api/claims/sale-estimate, settings in Shortfall_Hub__mdt record Claims_Sale_Estimate), which finds the
 * lead by the claim's e-mail, then phone, and answers with the estimate and our fee on it. saleBody() draws the e-mail. The fee rule lives on the hub
 * (src/lib/claims-ai/sale-estimate.ts): the estimate is what the client keeps after our 25%, so the fee is a third of
 * it, and VAT 23% (euro) or GST 10% (AUD) is inside the fee.
 *
 * An estimate, not the award. Any failure (hub not set up, down, slow, no lead) leaves the e-mail as it was: nothing
 * here may stop the client's e-mails, which go out in the same transaction (BP_PortalApplicationHelper.paidEmail).
 */
public without sharing class XpClaimSaleFee {
    public static final String HUB_RECORD = 'Claims_Sale_Estimate';
    /** The hub answers in 1-2 s. Kept short: the client's welcome e-mails wait for this. */
    @TestVisible static final Integer HUB_TIMEOUT_MS = 10000;
    @TestVisible static final String SECRET_PLACEHOLDER = '__SHORTFALL_HUB_SECRET__';
    /** Tests only: the hub settings, so they never depend on the deployed record. */
    @TestVisible static Shortfall_Hub__mdt hubForTest;

    public class Estimate {
        /** False when Close has no lead with the claim's e-mail or phone. */
        public Boolean found = false;
        /** One-off amount the client keeps and the 4-weekly uplift, in currencyCode. */
        public Decimal amount;
        public Decimal uplift;
        public String currencyCode;
        /** Our fee on the one-off amount, tax included and excluded; tax is VAT, GST or null. Null without an amount. */
        public Decimal feeInc;
        public Decimal feeEx;
        public String tax;
        public String leadUrl;
    }

    /** The estimate of the claim's lead, or null when the hub cannot be asked. A callout: call it before any DML. */
    public static Estimate fetch(String basicId) {
        try {
            Shortfall_Hub__mdt hub = Test.isRunningTest() ? hubForTest : Shortfall_Hub__mdt.getInstance(HUB_RECORD);
            if (hub == null || String.isBlank(hub.Endpoint__c) || String.isBlank(hub.Secret__c) || hub.Secret__c == SECRET_PLACEHOLDER) {
                return null;
            }
            List<Basic__c> claims = [SELECT Email__c, Phone__c FROM Basic__c WHERE Id = :basicId];
            if (claims.isEmpty() || (String.isBlank(claims[0].Email__c) && String.isBlank(claims[0].Phone__c))) {
                return null;
            }
            HttpRequest req = new HttpRequest();
            req.setEndpoint(hub.Endpoint__c);
            req.setMethod('POST');
            req.setHeader('Content-Type', 'application/json');
            req.setHeader('x-hub-secret', hub.Secret__c);
            req.setTimeout(HUB_TIMEOUT_MS);
            req.setBody(JSON.serialize(new Map<String, Object>{ 'email' => claims[0].Email__c, 'phone' => claims[0].Phone__c }));
            HttpResponse res = new Http().send(req);
            return res.getStatusCode() == 200 ? parse(res.getBody()) : null;
        } catch (Exception e) {
            return null;
        }
    }

    @TestVisible
    private static Estimate parse(String body) {
        Map<String, Object> j = (Map<String, Object>) JSON.deserializeUntyped(body);
        Estimate e = new Estimate();
        e.found = j.get('found') == true;
        e.amount = dec(j.get('amount'));
        e.uplift = dec(j.get('uplift'));
        e.currencyCode = (String) j.get('currency');
        e.leadUrl = (String) j.get('leadUrl');
        Map<String, Object> fee = (Map<String, Object>) j.get('fee');
        if (fee != null) {
            e.feeInc = dec(fee.get('feeInc'));
            e.feeEx = dec(fee.get('feeEx'));
            e.tax = (String) fee.get('tax');
        }
        return e;
    }

    /** " - € 949 fee excl" for the subject (John's wording, 20/11/2026); "excl" only where a tax comes off; empty without a fee. */
    public static String subjectSuffix(Estimate e) {
        if (e == null || e.feeEx == null || e.feeEx <= 0) {
            return '';
        }
        return ' - ' + money(e.feeEx, e.currencyCode) + ' fee' + (String.isBlank(e.tax) ? '' : ' excl');
    }

    /** The claim's country in three letters (ISO 3166), by its two-letter code: the countries UK pensioners claim from. */
    private static final Map<String, String> COUNTRY_SHORT = new Map<String, String>{
        'IE' => 'IRL', 'AU' => 'AUS', 'CA' => 'CAN', 'NZ' => 'NZL', 'US' => 'USA', 'ZA' => 'ZAF', 'GB' => 'GBR',
        'ES' => 'ESP', 'FR' => 'FRA', 'PT' => 'PRT', 'IT' => 'ITA', 'DE' => 'DEU', 'NL' => 'NLD', 'BE' => 'BEL',
        'CH' => 'CHE', 'AT' => 'AUT', 'SE' => 'SWE', 'NO' => 'NOR', 'DK' => 'DNK', 'FI' => 'FIN', 'PL' => 'POL',
        'GR' => 'GRC', 'CY' => 'CYP', 'MT' => 'MLT', 'TR' => 'TUR', 'IL' => 'ISR', 'AE' => 'ARE', 'IN' => 'IND',
        'PK' => 'PAK', 'TH' => 'THA', 'PH' => 'PHL', 'JP' => 'JPN', 'JM' => 'JAM', 'BB' => 'BRB'
    };

    /** "IRL" for the subject (John, 20/11/2026): the country's three letters, or its name when the code is not in the list. */
    public static String countryShort(String isoCode, String name) {
        String code = String.isBlank(isoCode) ? null : COUNTRY_SHORT.get(isoCode.trim().toUpperCase());
        return code == null ? name : code;
    }

    // >>> body
    /*
     * The body of the sale e-mail, in the look of the Claims e-mails (claims-xtrapension src/lib/estimate.php, the hub's
     * src/lib/booking/mail-layout.ts): a teal band with a small yellow label over the client's name, then a white card
     * with the fee in a tinted tile, the claim's details as label and value rows, and buttons. Built for mail apps:
     * tables, styles inline, colours also as bgcolor (Outlook on Windows draws with Word).
     */
    private static final String FONT = 'Arial,Helvetica,sans-serif';
    private static final String TEAL = '#006C61';
    private static final String INK = '#123330';
    private static final String MUTED = '#516B67';
    private static final String RULE = '#E1EFED';
    private static final String TABLE = '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0"';

    /** app: Name, First_Name__c, Last_Name__c, Email__c, Phone__c, Agent_Making_Sale__c, Validation_Agent__c, country. depositText: "€ 50" or null. */
    public static String saleBody(Basic__c app, String depositText, Estimate e) {
        String name = words(new List<String>{ app.First_Name__c, app.Last_Name__c }, ' ');
        String sub = words(new List<String>{
            app.Name,
            app.Current_Address_Abroad_Country_Name__c,
            String.isBlank(app.Agent_Making_Sale__c) ? null : 'sold by ' + app.Agent_Making_Sale__c
        }, ' &middot; ');
        String lead = e == null || String.isBlank(e.leadUrl) || !e.leadUrl.startsWith('https://app.close.com/') ? null : e.leadUrl;
        return
            TABLE + ' bgcolor="#F3FBFA" style="background-color:#F3FBFA;"><tr><td align="center" style="padding:20px 10px;">' +
            '<table role="presentation" width="600" cellpadding="0" cellspacing="0" border="0" style="width:100%;max-width:600px;border-collapse:separate;">' +
            '<tr><td bgcolor="' + TEAL + '" style="background-color:' + TEAL + ';border-radius:14px 14px 0 0;padding:20px 28px;font-family:' + FONT + ';">' +
            '<p style="margin:0;font-size:12px;line-height:18px;font-weight:700;letter-spacing:0.08em;text-transform:uppercase;color:#FFD665;">New Claims sale</p>' +
            '<p style="margin:6px 0 0;font-size:24px;line-height:30px;font-weight:800;color:#FFFFFF;">' + name + '</p>' +
            '<p style="margin:6px 0 0;font-size:15px;line-height:22px;color:#DFF7F3;">' + sub + '</p>' +
            '</td></tr>' +
            '<tr><td bgcolor="#FFFFFF" style="background-color:#FFFFFF;border:1px solid #D2EBE7;border-top:0;border-radius:0 0 14px 14px;padding:22px 28px;font-family:' + FONT + ';">' +
            estimateTile(e) +
            TABLE + ' style="border-top:1px solid ' + RULE + ';">' +
            fact('Claim', app.Name, false) +
            fact('Email', app.Email__c, false) +
            fact('Tel', app.Phone__c, false) +
            fact('Sales agent', app.Agent_Making_Sale__c, true) +
            fact('Validation agent', app.Validation_Agent__c, true) +
            fact('Deposit paid', depositText, false) +
            '</table>' +
            '<div style="height:18px;line-height:18px;font-size:1px;">&nbsp;</div>' +
            '<table role="presentation" cellpadding="0" cellspacing="0" border="0" style="border-collapse:separate;"><tr>' +
            button('Open the claim', URL.getOrgDomainUrl().toExternalForm() + '/' + app.Id, true) +
            (lead == null ? '' : button('Lead in Close', lead, false)) +
            '</tr></table>' +
            '</td></tr></table></td></tr></table>';
    }

    /** The tinted tile: our fee, big, over the estimate the lead got. A line in grey when Close has nothing; empty when the hub gave no answer. */
    @TestVisible
    private static String estimateTile(Estimate e) {
        if (e == null) {
            return '';
        }
        String gap = '<div style="height:18px;line-height:18px;font-size:1px;">&nbsp;</div>';
        String label = '<p style="margin:0;font-size:12px;line-height:18px;font-weight:700;letter-spacing:0.06em;text-transform:uppercase;color:' + TEAL + ';">';
        Boolean oneOff = e.amount != null && e.amount > 0;
        Boolean uplift = e.uplift != null && e.uplift > 0;
        Boolean fee = e.feeEx != null && e.feeEx > 0;
        if (e.found != true || (!oneOff && !uplift)) {
            return '<p style="margin:0;font-size:14px;line-height:20px;color:' + MUTED + ';">' +
                (e.found != true ? 'No estimate: no lead in Close with this e-mail or phone.' : 'No estimate: the lead in Close has no amount.') + '</p>' + gap;
        }
        String html = TABLE + ' bgcolor="#E8FBF8" style="background-color:#E8FBF8;border-radius:10px;border-collapse:separate;">';
        if (fee) {
            html += '<tr><td style="padding:16px 18px;font-family:' + FONT + ';">' + label + 'Est. fee</p>' +
                '<p style="margin:2px 0 0;font-size:16px;line-height:38px;color:' + INK + ';">' +
                '<span style="font-size:30px;line-height:38px;font-weight:800;color:' + TEAL + ';white-space:nowrap;">' + esc(money(e.feeEx, e.currencyCode)) + '</span>' +
                (String.isBlank(e.tax) ? '' :
                    ' <strong>ex ' + esc(e.tax) + '</strong>' +
                    ' <span style="font-size:14px;color:' + MUTED + ';white-space:nowrap;">(' + esc(money(e.feeInc, e.currencyCode)) + ' inc ' + esc(e.tax) + ')</span>') +
                '</p></td></tr>';
        }
        html += '<tr><td style="padding:12px 18px 14px;font-family:' + FONT + ';' + (fee ? 'border-top:1px solid #C9E7E2;' : '') + '">' +
            label + 'Estimate sent</p>' +
            '<p style="margin:2px 0 0;font-size:16px;line-height:24px;color:' + INK + ';">' +
            (oneOff ? '<strong>' + esc(money(e.amount, e.currencyCode)) + '</strong> one-off' : 'No one-off amount') +
            (uplift ? ' + <strong>' + esc(money(e.uplift, e.currencyCode)) + '</strong> every 4 weeks' : '') + '</p>' +
            '<p style="margin:4px 0 0;font-size:13px;line-height:18px;color:' + MUTED + ';">' +
            (oneOff ? 'What the client keeps, after our 25%. ' : '') + 'An estimate, not the award.</p>' +
            '</td></tr></table>';
        return html + gap;
    }

    /** A label and value row; nothing for an empty value. */
    private static String fact(String label, String value, Boolean bold) {
        if (String.isBlank(value)) {
            return '';
        }
        String cell = 'border-bottom:1px solid ' + RULE + ';font-family:' + FONT + ';line-height:22px;';
        return '<tr><td valign="top" width="34%" style="width:34%;padding:10px 12px 10px 0;font-size:14px;color:' + MUTED + ';' + cell + '">' + label + '</td>' +
            '<td valign="top" style="padding:10px 0;font-size:16px;color:' + INK + ';font-weight:' + (bold ? '700' : '400') + ';word-break:break-word;' + cell + '">' + esc(value) + '</td></tr>';
    }

    /** A button as a padded cell: filled teal, or white with a teal edge. */
    private static String button(String label, String href, Boolean filled) {
        String bg = filled ? TEAL : '#FFFFFF';
        return '<td align="center" bgcolor="' + bg + '" style="background-color:' + bg + ';border:1px solid ' + TEAL + ';border-radius:8px;">' +
            '<a href="' + esc(href) + '" target="_blank" style="display:inline-block;padding:10px 16px;font-family:' + FONT + ';font-size:15px;line-height:20px;font-weight:700;color:' +
            (filled ? '#FFFFFF' : TEAL) + ';text-decoration:none;">' + label + '</a></td>' +
            '<td width="10" style="width:10px;font-size:1px;line-height:1px;">&nbsp;</td>';
    }

    /** The filled parts, escaped and joined. */
    private static String words(List<String> parts, String separator) {
        List<String> filled = new List<String>();
        for (String part : parts) {
            if (String.isNotBlank(part)) {
                filled.add(esc(part));
            }
        }
        return String.join(filled, separator);
    }

    private static String esc(String text) {
        return text == null ? '' : text.escapeHtml4();
    }

    /** "€ 949", "AUD$ 12,500": the currency as the sale subject writes the deposit, whole units, thousands with commas. */
    @TestVisible
    private static String money(Decimal amount, String isoCode) {
        String iso = String.isBlank(isoCode) ? 'EUR' : isoCode.toUpperCase();
        String symbol = iso == 'EUR' ? '€ ' : iso == 'GBP' ? '£ ' : iso == 'ZAR' ? iso + ' ' : iso + '$ ';
        String digits = String.valueOf(amount.setScale(0, RoundingMode.HALF_UP).abs());
        String grouped = '';
        while (digits.length() > 3) {
            grouped = ',' + digits.right(3) + grouped;
            digits = digits.left(digits.length() - 3);
        }
        return symbol + (amount < 0 ? '-' : '') + digits + grouped;
    }
    // <<< body

    private static Decimal dec(Object value) {
        return value == null ? null : Decimal.valueOf(String.valueOf(value));
    }
}