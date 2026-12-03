/**
 * Invocable Apex action that sends a Weave document for e-signature from a Flow.
 * Wraps WeaveSignatureService.createRequest (same path as the signature UI).
 *
 * Usage: Flow Action element → category "Dynamic Communication Engine" → "Send Weave Signature Request"
 */
@SuppressWarnings('PMD.IfStmtsMustUseBraces,PMD.IfElseStmtsMustUseBraces,PMD.ApexDoc,PMD.CyclomaticComplexity,PMD.CognitiveComplexity')
public with sharing class WeaveCreateSignatureRequestAction {

    public class ActionRequest {
        @InvocableVariable(label='Template Id' required=true description='The Weave document template that defines the signature tags and write-back fields.')
        public Id templateId;

        @InvocableVariable(label='Source Record Id' required=true description='Record the document is generated from (e.g. the Opportunity). Write-back fields update this record.')
        public Id sourceRecordId;

        @InvocableVariable(label='Content Document Id' required=false description='Optional generated PDF (output of Generate Weave PDF). Its latest version is stored on the request.')
        public Id contentDocumentId;

        @InvocableVariable(label='Signer Name' required=true)
        public String signerName;

        @InvocableVariable(label='Signer Email' required=true)
        public String signerEmail;

        @InvocableVariable(label='Signer Role' required=false description='Must match the role used in the template tags, e.g. Client. Defaults to Signer.')
        public String signerRole;

        @InvocableVariable(label='Expiry Days' required=false description='Days until the request expires. Default 30.')
        public Integer expiryDays;

        @InvocableVariable(label='Send As' required=false description='"Running User" sends the signing email from the person running the flow. "Brand Default" sends from the brand Org-Wide Email Address, else Signature Settings. Blank: Running User for a real person, Brand Default for scheduled/platform-event flows.')
        public String sendAs;

        @InvocableVariable(label='Delivery Method' required=false description='"Email" (default) sends the signer a signing link and PIN. "In Person" sends nothing: use the returned In Person Signing URL to open the signing page on the sender\'s own device.')
        public String deliveryMethod;
    }

    public class ActionResult {
        @InvocableVariable(label='Success')
        public Boolean success;

        @InvocableVariable(label='Signature Request Id')
        public Id signatureRequestId;

        @InvocableVariable(label='Error Message')
        public String errorMessage;

        @InvocableVariable(label='In Person Signing URL' description='Only set when Delivery Method is In Person. Open it on the sender\'s device — a screen flow can redirect straight to it. The link carries a one-time PIN valid for 10 minutes.')
        public String inPersonSigningUrl;
    }

    @InvocableMethod(
        label='Send Weave Signature Request'
        description='Creates a Weave e-signature request for a single signer. Emails the signing link/PIN, or, when Delivery Method is In Person, sends nothing and returns a signing URL to open on the sender\'s device.'
        category='Dynamic Communication Engine'
    )
    public static List<ActionResult> sendForSignature(List<ActionRequest> requests) {
        List<ActionResult> results = new List<ActionResult>();
        for (ActionRequest req : requests) {
            results.add(process(req));
        }
        return results;
    }

    private static ActionResult process(ActionRequest req) {
        ActionResult res = new ActionResult();
        res.success = false;
        try {
            WeaveLicenseGate.assertAllowedForUI(WeaveLicenseGate.FEATURE_SIGNATURE);
            if (req.templateId == null || req.sourceRecordId == null) {
                res.errorMessage = 'Template Id and Source Record Id are required.';
                return res;
            }
            if (String.isBlank(req.signerName) || String.isBlank(req.signerEmail)) {
                res.errorMessage = 'Signer name and email are required.';
                return res;
            }

            String cvId = null;
            if (req.contentDocumentId != null) {
                List<ContentVersion> cvs = [
                    SELECT Id FROM ContentVersion
                    WHERE ContentDocumentId = :req.contentDocumentId AND IsLatest = true
                    WITH USER_MODE LIMIT 1
                ];
                if (!cvs.isEmpty()) cvId = cvs[0].Id;
            }

            WeaveSignatureService.SignerInput si = new WeaveSignatureService.SignerInput();
            si.name = req.signerName;
            si.email = req.signerEmail;
            si.role = String.isBlank(req.signerRole) ? 'Signer' : req.signerRole;
            si.signOrder = 1;
            si.deliveryMethod = req.deliveryMethod;

            Weave_Signature_Request__c created = WeaveSignatureService.createRequest(
                req.templateId, req.sourceRecordId, cvId, 'Parallel', req.expiryDays,
                new List<WeaveSignatureService.SignerInput>{ si }, req.sendAs
            );
            res.success = true;
            res.signatureRequestId = created.Id;

            if (WeaveSignatureService.DELIVERY_IN_PERSON.equalsIgnoreCase(req.deliveryMethod)) {
                // Single-signer action, so the one signer on the request is the one to hand over to.
                List<Weave_Signer__c> made = [
                    SELECT Id FROM Weave_Signer__c
                    WHERE Signature_Request__c = :created.Id WITH USER_MODE LIMIT 1
                ];
                if (!made.isEmpty()) {
                    res.inPersonSigningUrl = WeaveSignatureService.mintInPersonUrl(made[0].Id);
                }
            }
        } catch (Exception e) {
            res.success = false;
            res.errorMessage = e.getMessage();
        }
        return res;
    }
}
