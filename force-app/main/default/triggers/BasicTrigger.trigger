trigger BasicTrigger on Basic__c (before insert, before update, after update) {
    BasicTriggerHandler handler = new BasicTriggerHandler(
        Trigger.new,
        Trigger.newMap,
        Trigger.oldMap
    );

    switch on Trigger.operationType {
        when BEFORE_INSERT {
            handler.distributeBetweenAgents();
            handler.partnerGrbFollowsStatePension();
        }
        when BEFORE_UPDATE {
            handler.blockEditsWhileOutForSignature();
            handler.markWorkedInUkAnswered();
            handler.partnerGrbFollowsStatePension();
        }
        when AFTER_UPDATE {
            handler.generatePdfFiles();
            // A detail printed on the Stage 1 pack changed: rebuilt and replaced at the printing house while it can be
            XpStage1Pack.onUpdate(Trigger.new, Trigger.oldMap);
            handler.regeneratePackOnSourceChange();
            XpStage1Pack.flush();
        }
    }
}