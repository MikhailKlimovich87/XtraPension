/**
 * Regenerates the whole document pack of a claim after its data changed, one step per transaction
 * (each step makes callouts, and a callout is not allowed once there is uncommitted DML):
 *   1. IPCBR1 + IPC1394 and the Client Summary
 *   2. wet-signature BR1 + IPC1394 (only if they already exist)
 *   3. Direct Debit mandate
 *   4. Stage 1 ZIP (only if it exists and has not been sent to the printing house yet)
 * The signed Summary / ddMandate copies are never touched: the Client Summary is the PDF titled exactly "Client Summary"
 * (BP_ClientSummaryPdfService.clientSummaries), and the mandate service leaves out titles with "completed".
 *
 * forStage1 (18/11/2026, XpStage1Pack): a detail the Stage 1 pack prints changed. Step 2 also builds the Pink and Yellow
 * pages, the DWP authority and the payment notes again, and step 4 replaces a ZIP already sent while the printing house has not taken it.
 * With "only", steps 1 and 3 are skipped: the claim is before Form completed and has no full forms to regenerate.
 */
public class BP_RegeneratePackQueueable implements Queueable, Database.AllowsCallouts {

    private static final Integer LAST_STEP = 4;

    private Id claimId;
    private Integer step;
    private Boolean stage1Changed = false;
    // The pack already sent can still be replaced at the printing house (decided when the change was saved)
    private Boolean replaceSent = false;
    private Boolean stage1Only = false;
    // A Stage 1 document failed to build in step 2: the ZIP of step 4 may carry the old one
    private Boolean stage1Failed = false;

    public BP_RegeneratePackQueueable(Id claimId) {
        this(claimId, 1);
    }

    public BP_RegeneratePackQueueable(Id claimId, Integer step) {
        this.claimId = claimId;
        this.step = step;
    }

    public BP_RegeneratePackQueueable forStage1(Boolean replaceSent, Boolean only) {
        this.stage1Changed = true;
        this.replaceSent = replaceSent == true;
        this.stage1Only = only == true;
        if (this.stage1Only && this.step < 2) {
            this.step = 2;
        }
        return this;
    }

    public void execute(QueueableContext context) {
        // Pending Client is also "sent to validation with something missing" (10/11/2026): no documents are built for
        // such a claim until it is sent complete. One whose documents exist (e.g. a voided DocuSign) still regenerates.
        // Its Stage 1 pack exists since the Short Form, so a change printed on it still goes to steps 2 and 4.
        if (step == 1 && waitsForSend()) {
            if (!stage1Changed) {
                return;
            }
            stage1Only = true;
            step = 2;
        }
        try {
            if (step == 1) {
                BP_GeneratePdfFileController.getApplication(claimId);
                BP_ClientSummaryPdfService.generatePdf(claimId);
            } else if (step == 2) {
                stage1Documents();
            } else if (step == 3 && !stage1Only) {
                BP_DirectDebitManadatePdfService.generatePdf(claimId);
            } else if (step == 4 && hasDocument('%Stage 1%')) {
                if (stage1Changed && stage1Failed) {
                    XpStage1Pack.alertNotRebuilt(claimId);
                }
                if (isStage1NotSent()) {
                    BP_PortalUtils.generateZipArchiveAfterCreatedClaim(claimId);
                } else if (replaceSent) {
                    // Same file name: the hourly upload overwrites the one at the printing house
                    XpStage1Pack.replaceNow(claimId);
                }
            }
        } catch (Exception ex) {
            if (step == 2) {
                stage1Failed = true;
            }
            insert new Application_Form_Error__c(
                Error_Body__c = 'Pack regeneration step ' + step + ' failed for claim ' + claimId + '\n' + ex.getMessage() + '\n' + ex.getStackTraceString(),
                Error_Date__c = Date.today()
            );
        }
        if (step < LAST_STEP && !Test.isRunningTest()) {
            System.enqueueJob(next());
        }
    }

    // The callouts of the wet-signature pages come first: the other pages save files (DML)
    private void stage1Documents() {
        if (hasDocument('%IPCBR1_Wet_Signature')) {
            Integer before = versionCount('%IPCBR1_Wet_Signature');
            BP_GeneratePdfFileController.generateSignature(claimId);
            // The PDF service reports a failure without throwing: no new version means the page was not built
            if (stage1Changed && versionCount('%IPCBR1_Wet_Signature') == before) {
                stage1Failed = true;
            }
        }
        if (stage1Changed) {
            // The Pink page and the payment notes print nothing of the claim, but every file of the pack is named
            // after the client: with two names in the ZIP its files no longer sort D1 to D6
            // Audit of 22/11/2026 (D2): '%Pink%' / '%Yellow%' were true for any document of a client called Spinks or
            // Yellowlees. The page is the document BP_ClientSummaryPdfService itself writes to.
            if (!BP_ClientSummaryPdfService.documentsEnding(claimId, BP_ClientSummaryPdfService.PINK_END).isEmpty()) {
                BP_ClientSummaryPdfService.generatePink(claimId);
            }
            if (!BP_ClientSummaryPdfService.documentsEnding(claimId, BP_ClientSummaryPdfService.YELLOW_END).isEmpty()) {
                BP_ClientSummaryPdfService.generateYellow(claimId);
            }
            if (hasDocument('%DWP_Authority%')) {
                BP_ClientSummaryPdfService.generateDWP(claimId);
            }
            if (hasDocument('%PC1394_Payment_Notes%')) {
                BP_ClientSummaryPdfService.generateNotes(claimId);
            }
        }
    }

    @TestVisible
    private BP_RegeneratePackQueueable next() {
        BP_RegeneratePackQueueable job = new BP_RegeneratePackQueueable(claimId, stage1Only && step == 2 ? 4 : step + 1);
        job.stage1Changed = stage1Changed;
        job.replaceSent = replaceSent;
        job.stage1Only = stage1Only;
        job.stage1Failed = stage1Failed;
        return job;
    }

    private Integer versionCount(String titlePattern) {
        Set<Id> documentIds = new Set<Id>();
        for (ContentDocumentLink link : [
            SELECT ContentDocumentId FROM ContentDocumentLink
            WHERE LinkedEntityId = :claimId AND ContentDocument.Title LIKE :titlePattern
        ]) {
            documentIds.add(link.ContentDocumentId);
        }
        return [SELECT COUNT() FROM ContentVersion WHERE ContentDocumentId IN :documentIds];
    }

    private Boolean hasDocument(String titlePattern) {
        return ![
            SELECT Id FROM ContentDocumentLink
            WHERE LinkedEntityId = :claimId AND ContentDocument.Title LIKE :titlePattern
            LIMIT 1
        ].isEmpty();
    }

    @TestVisible
    // The full BR1 is '<name>_<C number>_IPCBR1' (BP_GeneratePdfFileController); '%_D5_IPCBR1' never matched it, so a
    // Pending Client claim with documents never regenerated (audit 11/11/2026). The wet-signature one ends in _Wet_Signature.
    private Boolean waitsForSend() {
        List<Basic__c> claims = [SELECT Status__c FROM Basic__c WHERE Id = :claimId];
        return !claims.isEmpty() && claims[0].Status__c == 'Pending Client' && !hasDocument('%IPCBR1');
    }

    private Boolean isStage1NotSent() {
        return [SELECT FTP_Claim_Created_Send_Date__c FROM Basic__c WHERE Id = :claimId].FTP_Claim_Created_Send_Date__c == null;
    }
}