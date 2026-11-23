@IsTest
private class XpClaimSaleFeeTest {
    private class Hub implements HttpCalloutMock {
        Integer status;
        String body;
        Boolean fail;
        HttpRequest seen;
        Hub(Integer status, String body) {
            this.status = status;
            this.body = body;
            this.fail = false;
        }
        public HttpResponse respond(HttpRequest req) {
            seen = req;
            if (fail) {
                throw new CalloutException('Read timed out');
            }
            HttpResponse res = new HttpResponse();
            res.setStatusCode(status);
            res.setBody(body);
            return res;
        }
    }

    private static final String ANSWER =
        '{"found":true,"leadUrl":"https://app.close.com/lead/lead_abc/","amount":3500,"uplift":25,"currency":"EUR",' +
        '"claimType":"Lump sum due","fee":{"feeInc":1167,"feeEx":949,"tax":"VAT"}}';

    private static Basic__c claim() {
        Product2 deposit = new Product2(Name = 'Claim - Deposit', CurrencyIsoCode = 'EUR');
        insert deposit;
        Basic__c claim = new Basic__c(
            First_Name__c = 'Mary',
            Last_Name__c = 'Murphy & Co',
            Status__c = 'Form In Progress',
            Agent_Making_Sale__c = 'Sean',
            Email__c = 'mary.murphy@example.com',
            Phone__c = '+353861234567',
            Current_Address_Abroad_Country__c = 'IE',
            Current_Address_Abroad_Country_Name__c = 'Ireland',
            CurrencyIsoCode = 'EUR'
        );
        insert claim;
        insert new Basic_Payment__c(Basic__c = claim.Id, Product__c = deposit.Id, Amount__c = 50, Status__c = 'Paid', CurrencyIsoCode = 'EUR');
        return claim;
    }

    private static String numberOf(Basic__c claim) {
        return [SELECT Name FROM Basic__c WHERE Id = :claim.Id].Name;
    }

    private static void hubIsSetUp() {
        XpClaimSaleFee.hubForTest = new Shortfall_Hub__mdt(
            Endpoint__c = 'https://automations.xtrapension.com/api/claims/sale-estimate', Secret__c = 'test-secret-0123456789abcdef');
    }

    /** The text a reader sees: tags out, entities back. */
    private static String shown(String html) {
        return html.replaceAll('<[^>]+>', ' ').replace('&nbsp;', ' ').unescapeHtml4().replaceAll('\\s+', ' ').trim();
    }

    @IsTest
    static void theFeeGoesOnTheSubjectAndInTheCard() {
        Basic__c claim = claim();
        String claimNumber = numberOf(claim);
        hubIsSetUp();
        Hub hub = new Hub(200, ANSWER);
        Test.setMock(HttpCalloutMock.class, hub);

        Test.startTest();
        XpClaimSaleFee.Estimate estimate = XpClaimSaleFee.fetch(claim.Id);
        Messaging.SingleEmailMessage message = BP_PortalUtils.saleEmail(claim.Id, estimate);
        BP_PortalUtils.sendSaleEmailToTeam(claim.Id, estimate);
        Test.stopTest();

        System.assertEquals('test-secret-0123456789abcdef', hub.seen.getHeader('x-hub-secret'));
        Map<String, Object> sent = (Map<String, Object>) JSON.deserializeUntyped(hub.seen.getBody());
        System.assertEquals('mary.murphy@example.com', sent.get('email'));
        System.assertEquals('+353861234567', sent.get('phone'));
        System.assertEquals('Claim ' + claimNumber + ' - IRL - Sean - (Mary Murphy & Co) - € 50 sale - € 949 fee excl', message.getSubject());

        String html = message.getHtmlBody();
        String text = shown(html);
        System.assert(text.startsWith('New Claims sale Mary Murphy & Co ' + claimNumber + ' · Ireland · sold by Sean'), text);
        System.assert(text.contains('Est. fee € 949 ex VAT (€ 1,167 inc VAT)'), text);
        System.assert(text.contains('Estimate sent € 3,500 one-off + € 25 every 4 weeks What the client keeps, after our 25%. An estimate, not the award.'), text);
        System.assert(text.contains('Email mary.murphy@example.com Tel +353861234567 Sales agent Sean'), text);
        System.assert(text.contains('Deposit paid € 50'), text);
        System.assert(text.endsWith('Open the claim Lead in Close'), text);
        System.assert(html.contains('<a href="https://app.close.com/lead/lead_abc/"'), html);
        System.assert(html.contains('<a href="' + URL.getOrgDomainUrl().toExternalForm() + '/' + claim.Id + '"'), html);
        System.assert(html.contains('font-weight:700;word-break:break-word;') && html.contains('>Sean</td>'), 'the agents in bold');
        System.assert(html.contains('>Mary Murphy &amp; Co</p>'), 'what the client typed is escaped');
    }

    @IsTest
    static void withoutAnAnswerTheEmailHasNoFee() {
        Basic__c claim = claim();
        String claimNumber = numberOf(claim);
        Test.startTest();
        // hub not set up in Salesforce
        System.assertEquals(null, XpClaimSaleFee.fetch(claim.Id));
        XpClaimSaleFee.hubForTest = new Shortfall_Hub__mdt(Endpoint__c = 'https://x', Secret__c = XpClaimSaleFee.SECRET_PLACEHOLDER);
        System.assertEquals(null, XpClaimSaleFee.fetch(claim.Id), 'the placeholder is not a secret');
        // hub refuses, answers rubbish, or does not answer
        hubIsSetUp();
        Test.setMock(HttpCalloutMock.class, new Hub(403, '{"error":"FORBIDDEN"}'));
        System.assertEquals(null, XpClaimSaleFee.fetch(claim.Id));
        Test.setMock(HttpCalloutMock.class, new Hub(200, '<html>'));
        System.assertEquals(null, XpClaimSaleFee.fetch(claim.Id));
        Hub down = new Hub(200, ANSWER);
        down.fail = true;
        Test.setMock(HttpCalloutMock.class, down);
        System.assertEquals(null, XpClaimSaleFee.fetch(claim.Id));
        // a claim that is not there
        System.assertEquals(null, XpClaimSaleFee.fetch(null));
        Messaging.SingleEmailMessage message = BP_PortalUtils.saleEmail(claim.Id, null);
        Test.stopTest();

        System.assertEquals('Claim ' + claimNumber + ' - IRL - Sean - (Mary Murphy & Co) - € 50 sale', message.getSubject());
        String text = shown(message.getHtmlBody());
        System.assert(!text.contains('Est. fee') && !text.contains('Estimate') && !text.contains('Lead in Close'), text);
        System.assert(text.contains('Claim ' + claimNumber + ' Email mary.murphy@example.com'), 'the card still has the claim: ' + text);
        System.assertEquals(message.getSubject(), BP_PortalUtils.saleEmail(claim.Id).getSubject(), 'the old signature still works');
    }

    @IsTest
    static void theTileFollowsWhatTheEstimateHas() {
        System.assertEquals('', XpClaimSaleFee.subjectSuffix(null));
        System.assertEquals('', XpClaimSaleFee.estimateTile(null));

        XpClaimSaleFee.Estimate none = XpClaimSaleFee.parse('{"found":false}');
        System.assertEquals('', XpClaimSaleFee.subjectSuffix(none));
        System.assertEquals('No estimate: no lead in Close with this e-mail or phone.', shown(XpClaimSaleFee.estimateTile(none)));

        XpClaimSaleFee.Estimate empty = XpClaimSaleFee.parse('{"found":true,"amount":null,"uplift":null,"currency":null,"fee":null}');
        System.assertEquals('', XpClaimSaleFee.subjectSuffix(empty));
        System.assertEquals('No estimate: the lead in Close has no amount.', shown(XpClaimSaleFee.estimateTile(empty)));

        XpClaimSaleFee.Estimate weekly = XpClaimSaleFee.parse('{"found":true,"amount":0,"uplift":120,"currency":"EUR","fee":null}');
        System.assertEquals('', XpClaimSaleFee.subjectSuffix(weekly), 'no one-off amount, no fee to show');
        System.assertEquals('Estimate sent No one-off amount + € 120 every 4 weeks An estimate, not the award.', shown(XpClaimSaleFee.estimateTile(weekly)));

        XpClaimSaleFee.Estimate australia = XpClaimSaleFee.parse(
            '{"found":true,"amount":150000,"uplift":0,"currency":"AUD","fee":{"feeInc":50000,"feeEx":45455,"tax":"GST"},"leadUrl":"https://elsewhere.example/x"}');
        System.assertEquals(' - AUD$ 45,455 fee excl', XpClaimSaleFee.subjectSuffix(australia));
        System.assertEquals(
            'Est. fee AUD$ 45,455 ex GST (AUD$ 50,000 inc GST) Estimate sent AUD$ 150,000 one-off What the client keeps, after our 25%. An estimate, not the award.',
            shown(XpClaimSaleFee.estimateTile(australia)));
        Basic__c claim = claim();
        String card = XpClaimSaleFee.saleBody([SELECT Id, Name, First_Name__c, Last_Name__c, Email__c, Phone__c, Agent_Making_Sale__c,
            Validation_Agent__c, Current_Address_Abroad_Country_Name__c FROM Basic__c WHERE Id = :claim.Id], null, australia);
        System.assert(!card.contains('Lead in Close') && !card.contains('elsewhere.example'), 'a link that is not Close is left out');
        System.assert(!card.contains('Deposit paid'), 'no deposit, no row');

        XpClaimSaleFee.Estimate canada = XpClaimSaleFee.parse('{"found":true,"amount":3000,"currency":"CAD","fee":{"feeInc":1000,"feeEx":1000,"tax":null}}');
        System.assertEquals(' - CAD$ 1,000 fee', XpClaimSaleFee.subjectSuffix(canada), 'no tax in Canada, nothing excluded');
        System.assert(shown(XpClaimSaleFee.estimateTile(canada)).startsWith('Est. fee CAD$ 1,000 Estimate sent CAD$ 3,000 one-off'));

        System.assertEquals('IRL', XpClaimSaleFee.countryShort('IE', 'Ireland'));
        System.assertEquals('AUS', XpClaimSaleFee.countryShort(' au ', 'Australia'));
        System.assertEquals('CAN', XpClaimSaleFee.countryShort('CA', null));
        System.assertEquals('Ireland', XpClaimSaleFee.countryShort(null, 'Ireland'), 'no code, the name as before');
        System.assertEquals('Andorra', XpClaimSaleFee.countryShort('AD', 'Andorra'), 'a code that is not in the list, the name');

        System.assertEquals('€ 1,234,568', XpClaimSaleFee.money(1234567.5, null));
        System.assertEquals('£ 999', XpClaimSaleFee.money(999.4, 'gbp'));
        System.assertEquals('ZAR 1,000', XpClaimSaleFee.money(1000, 'ZAR'));
    }
}