/**
 * Finalizes a completed signature request asynchronously (write-back, signed PDF,
 * completion emails). Enqueued by WeaveSignatureController when the last signer
 * submits, so the guest-user @RemoteAction returns well within the remoting timeout.
 */
public without sharing class WeaveSignatureFinalizeJob implements Queueable {

    @TestVisible
    private static Boolean forceFailure = false;

    private final Id requestId;

    public WeaveSignatureFinalizeJob(Id requestId) {
        this.requestId = requestId;
    }

    public void execute(QueueableContext context) {
        try {
            if (Test.isRunningTest() && forceFailure) {
                throw new FinalizeException('Forced finalize failure');
            }
            WeaveSignatureService.finalizeDocument(requestId);
        } catch (Exception e) {
            update new Weave_Signature_Request__c(Id = requestId, WriteBack_Errors__c = e.getMessage());
        }
    }

    public class FinalizeException extends Exception {}
}
