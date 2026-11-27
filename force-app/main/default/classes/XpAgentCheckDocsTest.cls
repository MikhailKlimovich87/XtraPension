/**
 * BasicTriggerHandler.regeneratePackOnSourceChange (26/11/2026): a claim moved into Agent Check, from any stage, gets its
 * whole pack built again (IPCBR1, IPC1394, Client Summary, DD mandate) for QC. C05516 went Pending Client -> Agent Check
 * on the path and reached QC with no documents at all.
 */
@IsTest
private class XpAgentCheckDocsTest {

    private static Basic__c claim(String status) {
        Basic__c c = new Basic__c(Status__c = status, First_Name__c = 'Megan', Last_Name__c = 'Test');
        insert c;
        BasicTriggerHandler.packRegenerationQueued.clear();
        return c;
    }

    @IsTest
    static void pendingClientToAgentCheckBuildsThePack() {
        Basic__c c = claim('Pending Client');
        update new Basic__c(Id = c.Id, Status__c = 'Agent Check');
        System.assert(BasicTriggerHandler.packRegenerationQueued.contains(c.Id), 'the C05516 path');
    }

    @IsTest
    static void everyStageIntoAgentCheckBuildsThePack() {
        for (String stage : new List<String>{ 'Form completed', 'Fix', 'Validation Call' }) {
            Basic__c c = claim(stage);
            update new Basic__c(Id = c.Id, Status__c = 'Agent Check');
            System.assert(BasicTriggerHandler.packRegenerationQueued.contains(c.Id), stage + ' -> Agent Check');
        }
    }

    @IsTest
    static void otherMovesAreAsBefore() {
        // a status change alone, not into Agent Check, still regenerates nothing
        Basic__c c = claim('Agent Check');
        update new Basic__c(Id = c.Id, Status__c = 'QC Approved');
        System.assert(!BasicTriggerHandler.packRegenerationQueued.contains(c.Id));
    }

    @IsTest
    static void stayingInAgentCheckIsNotAMove() {
        Basic__c c = claim('Agent Check');
        update new Basic__c(Id = c.Id, Last_Name__c = 'Tester');
        // a printed field changed while in Agent Check: the regeneration it always had
        System.assert(BasicTriggerHandler.packRegenerationQueued.contains(c.Id), 'source change in Agent Check, as before');
    }
}