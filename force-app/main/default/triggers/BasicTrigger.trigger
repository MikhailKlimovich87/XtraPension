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
            // "Wants a helper?" left blank on the sale = No (Sean, 25/11/2026)
            XpWantsHelperDefault.apply(Trigger.new, null);
        }
        when BEFORE_UPDATE {
            handler.blockEditsWhileOutForSignature();
            handler.markWorkedInUkAnswered();
            handler.partnerGrbFollowsStatePension();
            XpWantsHelperDefault.apply(Trigger.new, Trigger.oldMap);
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