/**
 * QC call of 26/11/2026 (salesforce/claims-qc-call-2611-fields):
 *  - validation rule Basic__c.Nothing_To_Claim_Not_To_QC: a claim whose Estimate says nothing to claim cannot go to
 *    Agent Check or QC Approved, except for a System Administrator;
 *  - formula Basic__c.Claim_Story__c, the "Story" in the page header.
 * Everything here rolls back with the test: no claim of the org is touched.
 */
@IsTest
private class XpNothingToClaimRuleTest {

    private static final String ALIAS = 'xpntc';

    @TestSetup
    static void agentUser() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            // The validation and QC agents have the Senior Agent profile; an org without it (sandbox) gets a Standard User
            List<Profile> profiles = [SELECT Id, Name FROM Profile WHERE Name IN ('Senior Agent', 'Standard User') ORDER BY Name];
            System.assert(!profiles.isEmpty(), 'no Senior Agent or Standard User profile');
            insert new User(
                LastName = 'Nothingtoclaim', Alias = ALIAS, Email = 'nothing.to.claim@example.com',
                Username = 'nothing.to.claim.' + System.currentTimeMillis() + '@example.com.test',
                ProfileId = profiles[0].Id, LocaleSidKey = 'en_GB', LanguageLocaleKey = 'en_US',
                TimeZoneSidKey = 'Europe/London', EmailEncodingKey = 'UTF-8'
            );
        }
    }

    private static User agent() {
        return [SELECT Id, Profile.Name FROM User WHERE Alias = :ALIAS LIMIT 1];
    }

    private static User admin() {
        List<User> admins = [SELECT Id FROM User WHERE IsActive = true AND Profile.Name = 'System Administrator' LIMIT 1];
        System.assert(!admins.isEmpty(), 'no active System Administrator');
        return admins[0];
    }

    private static Basic__c claim(String status, String estimate) {
        Contact c = new Contact(LastName = 'Nothing', Email = 'xp.nothing.' + Crypto.getRandomInteger() + '@example.com');
        insert c;
        Basic__c b = BP_TestDataFactory.createBasic(c.Id, false);
        b.Email__c = c.Email;
        insert b;
        // the stage first, then the estimate (as claims-claim-size writes it on a claim already there)
        update new Basic__c(Id = b.Id, Status__c = status);
        update new Basic__c(Id = b.Id, Estimate__c = estimate);
        return b;
    }

    private static String move(Id claimId, String status) {
        try {
            update new Basic__c(Id = claimId, Status__c = status);
            return null;
        } catch (DmlException e) {
            return e.getDmlMessage(0);
        }
    }

    @IsTest
    static void anAgentCannotSendANothingToClaimClaimToQc() {
        User a = agent();
        System.assertNotEquals('System Administrator', a.Profile.Name);
        System.runAs(a) {
            Basic__c nothing = claim('Pending Client', 'Nothing to claim');
            String error = move(nothing.Id, 'Agent Check');
            System.assert(error != null && error.startsWith('NOTHING TO CLAIM'), 'blocked to Agent Check: ' + error);
            System.assertEquals('Pending Client', [SELECT Status__c FROM Basic__c WHERE Id = :nothing.Id].Status__c);

            Basic__c noClaim = claim('Form completed', 'No claim: no UK years on the claim');
            System.assertNotEquals(null, move(noClaim.Id, 'QC Approved'), 'blocked to QC Approved');
            System.assertNotEquals(null, move(noClaim.Id, 'Agent Check'), 'blocked to Agent Check');

            // the New State Pension label the calculator adds does not hide it
            Basic__c nsp = claim('Fix', 'Nothing to claim (New State Pension)');
            System.assertNotEquals(null, move(nsp.Id, 'Agent Check'), 'blocked from Fix');
        }
    }

    @IsTest
    static void everythingElseStillMoves() {
        System.runAs(agent()) {
            Basic__c money = claim('Pending Client', '€5,500 + €10 a week');
            System.assertEquals(null, move(money.Id, 'Agent Check'), 'a claim with money goes to QC');
            System.assertEquals(null, move(money.Id, 'QC Approved'));

            Basic__c blank = claim('Pending Client', null);
            System.assertEquals(null, move(blank.Id, 'Agent Check'), 'no estimate yet: not blocked');

            Basic__c nothing = claim('Pending Client', 'Nothing to claim');
            System.assertEquals(null, move(nothing.Id, 'Deposit Refund'), 'the refund is the way out');

            // a DocuSign void puts a sent claim back in QC Approved: not blocked
            Basic__c sent = claim('Sent for eSignature', 'Nothing to claim');
            System.assertEquals(null, move(sent.Id, 'QC Approved'));

            // other fields of a claim already in QC are not blocked
            Basic__c inQc = claim('Agent Check', 'Nothing to claim');
            update new Basic__c(Id = inQc.Id, Estimate_Note__c = 'From the claim: same as the estimate sent.');
        }
    }

    @IsTest
    static void aSystemAdministratorCanStillMoveIt() {
        Basic__c nothing = claim('Pending Client', 'Nothing to claim');
        System.runAs(admin()) {
            System.assertEquals(null, move(nothing.Id, 'Agent Check'), 'admin passes');
            System.assertEquals(null, move(nothing.Id, 'QC Approved'), 'admin passes');
        }
    }

    private static Basic__c story(String status, String title, String partnerTitle, Boolean worked, Boolean lived, String nino) {
        Basic__c b = new Basic__c(
            Claimant_marital_Status__c = status, Claimant_title__c = title, Partner_Title__c = partnerTitle,
            Partner_Ever_Worked_UK__c = worked, Partner_Ever_Lived_UK__c = lived,
            Partner_Has_Nino_values__c = nino, Partner_Has_Nino__c = nino == 'Yes'
        );
        return b;
    }

    @IsTest
    static void theStoryReadsTheCaseInOneLine() {
        Basic__c remarriedWidow = story('Remarried', 'Mrs', 'Mr', true, true, 'Yes');
        remarriedWidow.Previous_Marriage_Ended__c = 'Widowed';
        List<Basic__c> rows = new List<Basic__c>{
            story('Single', 'Mr', null, false, false, null),
            story('Married', 'Mrs', 'Mr', false, false, 'Never Had'),
            story('Married', 'Mr', null, true, true, 'Forgot'),
            story('Widowed', 'Mrs', 'Mr', true, true, 'Yes'),
            story('Widowed', 'Ms', null, false, true, 'Never Had'),
            story('Divorced', 'Mr', 'Mrs', false, false, null),
            story('Civil Partner', 'Mr', 'Mr', true, false, 'Yes'),
            story('Separated', 'Dr', null, false, false, 'Yes'),
            remarriedWidow,
            story(null, 'Mr', null, false, false, null)
        };
        Formula.recalculateFormulas(rows);
        List<String> want = new List<String>{
            'Single',
            'Married · husband never in UK',
            'Married · wife worked in UK · NINO not known',
            'Widowed · late husband worked in UK',
            'Widowed · late husband lived in UK, never worked · no NINO',
            'Divorced · former wife never in UK',
            'Civil Partner · partner worked in UK',
            'Separated · spouse has a UK NINO',
            'Remarried · late husband worked in UK',
            null
        };
        for (Integer i = 0; i < rows.size(); i++) {
            System.assertEquals(want[i], rows[i].Claim_Story__c, 'row ' + i);
        }
    }
}