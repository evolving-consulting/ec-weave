// PMD.ApexXSSFromURLParam: 'token' from URL is base64-decoded, then cast to Salesforce Id type.
// The cast fails fast if the value is not a valid Id. signerIdStr (the only string property set
// from token data) is escaped with {!JSENCODE()} in WeaveSignaturePage before script injection.
// PMD.ApexCRUDViolation: without sharing + WITH SYSTEM_MODE are required so unauthenticated
// site-guest users can reach signing records. The guest has no FLS or sharing on these objects;
// authorization is the signed token (signer Id + PIN), validated before any data is exposed.
// Do NOT switch these queries to USER_MODE: that enforces guest FLS + sharing and breaks signing.
@SuppressWarnings('PMD.IfStmtsMustUseBraces,PMD.IfElseStmtsMustUseBraces,PMD.CyclomaticComplexity,PMD.CognitiveComplexity,PMD.ApexDoc,PMD.ApexXSSFromURLParam,PMD.ApexCRUDViolation,PMD.NcssMethodCount,PMD.NcssTypeCount,PMD.NcssConstructorCount,PMD.AvoidDebugStatements')
global without sharing class WeaveSignatureController {

    // ─── Page state (read by VF bindings) ────────────────────────────────────
    public String signerName    { get; private set; }
    public String signerRole    { get; private set; }
    public String documentTitle { get; private set; }
    public String errorMessage  { get; private set; }
    public Boolean isPinVerified { get; private set; }
    public Boolean isAlreadySigned { get; private set; }
    public Boolean isTerminal   { get; private set; }
    // completed | declined | canceled | expired | invalid — drives the closed-transaction screen
    public String terminalKind  { get; private set; }
    public String terminalTitle { get; private set; }
    public Boolean isCompletedTerminal { get { return terminalKind == 'completed'; } }
    public Id signerId          { get; private set; }
    public String signerIdStr   { get; private set; }

    // ─── Brand (resolved from token's brandId segment) ───────────────────────
    public String brandColor    { get; private set; }
    public String brandColorMid { get; private set; }
    public String brandLogoUrl  { get; private set; }
    public String brandName     { get; private set; }
    public String returnUrl     { get; private set; }
    public Boolean hasBrandLogo { get; private set; }

    // ─── In-person session ───────────────────────────────────────────────────
    // An in-person signer never received the emailed invitation that normally carries the
    // ESIGN disclosure, so it is shown on screen instead.
    public Boolean isInPerson   { get; private set; }
    public String hostName      { get; private set; }
    public String consentText   { get; private set; }
    public Boolean hasHostName  { get { return String.isNotBlank(hostName); } }

    // Placements serialized to JSON for JS consumption
    public String placementsJson { get; private set; }
    // Form fields serialized to JSON
    public String formFieldsJson { get; private set; }
    // Read-only document preview (HTML) shown in a sandboxed iframe
    public String previewHtml    { get; private set; }
    public Boolean hasPreview    { get; private set; }

    public WeaveSignatureController() {
        isPinVerified   = false;
        isAlreadySigned = false;
        isTerminal      = false;
        terminalKind    = 'invalid';
        terminalTitle   = 'Link unavailable';
        errorMessage    = '';
        placementsJson  = '[]';
        formFieldsJson  = '[]';
        previewHtml     = '';
        hasPreview      = false;
        brandColor      = WeaveBrandDefaults.PRIMARY;
        brandColorMid   = WeaveBrandDefaults.SECONDARY;
        returnUrl       = '';
        brandLogoUrl    = '';
        brandName       = WeaveBrandDefaults.NAME;
        hasBrandLogo    = false;
        isInPerson      = false;
        hostName        = '';
        consentText     = WeaveBrandDefaults.IN_PERSON_CONSENT;

        String token = ApexPages.currentPage().getParameters().get('token');
        if (String.isBlank(token)) {
            errorMessage = 'Invalid signing link.';
            isTerminal   = true;
            return;
        }

        try {
            Blob decoded = EncodingUtil.base64Decode(token);
            String[] parts = decoded.toString().split(':');
            if (parts.size() < 2) {
                errorMessage = 'Invalid signing link.';
                isTerminal   = true;
                return;
            }
            signerId    = (Id) parts[0];
            signerIdStr = parts[0];
            String pin  = parts[1];

            List<Weave_Signer__c> rows = [
                SELECT Id, Name, Role__c, Status__c,
                       Delivery_Method__c, Hosted_By__r.Name,
                       Signature_Request__c,
                       Signature_Request__r.Status__c,
                       Signature_Request__r.Template_Id__c,
                       Signature_Request__r.Brand__c,
                       Signature_Request__r.Template_Id__r.Name
                FROM Weave_Signer__c WHERE Id = :signerId WITH SYSTEM_MODE LIMIT 1
            ];
            if (rows.isEmpty()) {
                errorMessage = 'Invalid signing link.';
                isTerminal   = true;
                return;
            }
            Weave_Signer__c s = rows[0];

            // Brand: request's resolved brand → token's 3rd segment (legacy) → settings default.
            Id tokenBrandId = null;
            if (parts.size() >= 3 && String.isNotBlank(parts[2])) {
                try { tokenBrandId = (Id) parts[2]; } catch (Exception ex) { tokenBrandId = null; }
            }
            Id brandId = s.Signature_Request__r.Brand__c != null
                ? s.Signature_Request__r.Brand__c
                : WeaveSignatureSystemAccess.resolveBrandId(tokenBrandId);
            applyBrand(brandId);
            signerName  = s.Name;
            signerRole  = s.Role__c;
            isInPerson  = s.Delivery_Method__c == WeaveSignatureService.DELIVERY_IN_PERSON;
            if (s.Hosted_By__r != null) hostName = s.Hosted_By__r.Name;
            documentTitle = s.Signature_Request__r.Template_Id__r != null
                ? s.Signature_Request__r.Template_Id__r.Name
                : 'Document';

            String reqStatus = s.Signature_Request__r.Status__c;
            if (reqStatus == 'Completed') {
                setTerminal('completed', 'Transaction completed',
                    'This transaction has been completed. The document is no longer available to view or sign.');
                return;
            }
            if (reqStatus == 'Declined' || s.Status__c == 'Declined') {
                setTerminal('declined', 'Transaction declined',
                    'This transaction was declined and can no longer be completed. Please contact the sender.');
                return;
            }
            if (reqStatus == 'Canceled') {
                setTerminal('canceled', 'Transaction canceled',
                    'This transaction was canceled by the sender and can no longer be completed. Please contact the sender.');
                return;
            }
            if (reqStatus == 'Expired') {
                setTerminal('expired', 'Transaction expired',
                    'This transaction has expired and can no longer be completed. Please contact the sender.');
                return;
            }
            if (s.Status__c == 'Signed') {
                isAlreadySigned = true;
                isPinVerified   = true;
                return;
            }
            if (s.Status__c == 'Canceled') {
                setTerminal('canceled', 'Invitation canceled',
                    'Your signing invitation was canceled and can no longer be completed. Please contact the sender.');
                return;
            }

            // DML is not allowed in a constructor: defer PIN validation to onLoad() (page action).
            pendingPin        = pin;
            pendingRequestId  = s.Signature_Request__c;
            pendingTemplateId = s.Signature_Request__r.Template_Id__c;
        } catch (Exception e) {
            errorMessage = 'An error occurred loading this signing link.';
            isTerminal   = true;
        }
    }

    private void setTerminal(String kind, String title, String message) {
        terminalKind  = kind;
        terminalTitle = title;
        errorMessage  = message;
        isTerminal    = true;
    }

    private void applyBrand(Id brandId) {
        try {
            // System-mode, render-only read: the guest user cannot read Weave_Brand__c.
            WeaveBuilderDTOs.WeaveBrandDTO b = WeaveSignatureSystemAccess.loadBrandForRender(brandId);
            if (b == null) return;
            if (String.isNotBlank(b.primaryColor))   brandColor    = b.primaryColor;
            if (String.isNotBlank(b.secondaryColor)) brandColorMid = b.secondaryColor;
            if (String.isNotBlank(b.logoUrl))        brandLogoUrl  = b.logoUrl;
            if (String.isNotBlank(b.displayName))    brandName     = b.displayName;
            else if (String.isNotBlank(b.name))      brandName     = b.name;
            hasBrandLogo = String.isNotBlank(b.logoUrl);
            if (String.isNotBlank(b.returnUrl) && b.returnUrl.trim().toLowerCase().startsWith('https://')) {
                returnUrl = b.returnUrl.trim();
            }
            if (String.isNotBlank(b.inPersonConsentText)) consentText = b.inPersonConsentText.trim();
        } catch (Exception ex) {
            System.debug(LoggingLevel.WARN, 'Brand load failed (non-blocking): ' + ex.getMessage());
        }
    }

    private String pendingPin;
    private Id pendingRequestId;
    private Id pendingTemplateId;

    // Page action: DML (PIN attempts / Opened status) is permitted here.
    public PageReference onLoad() {
        if (pendingPin == null || isTerminal || isAlreadySigned) return null;
        try {
            String result = WeaveSignatureService.validateAndOpenPin(signerId, pendingPin);
            if (result == 'OK') {
                isPinVerified = true;
                loadPlacements(pendingRequestId, pendingTemplateId);
            } else {
                errorMessage = result;
            }
        } catch (Exception e) {
            errorMessage = 'An error occurred loading this signing link.';
        }
        return null;
    }

    private void loadPreview(Id requestId) {
        try {
            // System-mode read: Preview_Html__c is only reachable after PIN validation.
            List<Weave_Signature_Request__c> rows = [SELECT Preview_Html__c FROM Weave_Signature_Request__c WHERE Id = :requestId LIMIT 1];
            if (!rows.isEmpty() && String.isNotBlank(rows[0].Preview_Html__c)) {
                previewHtml = WeaveSignatureService.buildSigningPreview(rows[0].Preview_Html__c, signerRole);
                hasPreview  = String.isNotBlank(previewHtml);
            }
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN, 'Preview load failed (non-blocking): ' + e.getMessage());
        }
    }

    private void loadPlacements(Id requestId, Id templateId) {
        loadPreview(requestId);
        // Deduplicate by role+type so the signer draws once per unique combo
        // (same tag repeated in doc = multiple DB records but one input widget)
        Set<String> seen = new Set<String>();
        List<Map<String,Object>> pls = new List<Map<String,Object>>();
        for (Weave_Signature_Placement__c pl : [
            SELECT Id, Type__c, Role__c, Field_Label__c, W_In__c, H_In__c
            FROM Weave_Signature_Placement__c
            WHERE Signature_Request__c = :requestId
            AND Signer__c = :signerId
            AND Type__c IN ('Full','Initials','Date','DatePick')
            WITH SYSTEM_MODE
        ]) {
            String key = pl.Role__c.toLowerCase() + ':' + pl.Type__c.toLowerCase();
            if (seen.contains(key)) continue;
            seen.add(key);
            pls.add(new Map<String,Object>{
                'id'    => pl.Id,
                'type'  => pl.Type__c,
                'role'  => pl.Role__c,
                'wIn'   => pl.W_In__c,
                'hIn'   => pl.H_In__c
            });
        }
        placementsJson = JSON.serialize(pls);

        // Form fields (Field-type placements) for this signer's role
        if (templateId != null && String.isNotBlank(signerRole)) {
            List<Map<String,Object>> ffs = new List<Map<String,Object>>();
            for (Weave_Signature_Form_Field__c f : [
                SELECT Id, Tag_Label__c, Field_Type__c, Required__c, Picklist_Values__c,
                       Display_Order__c, On_Certificate__c
                FROM Weave_Signature_Form_Field__c
                WHERE Weave_Template_Config__c = :templateId
                AND Signer_Role__c = :signerRole
                WITH SYSTEM_MODE
                ORDER BY Display_Order__c ASC NULLS LAST
            ]) {
                ffs.add(new Map<String,Object>{
                    'label'         => f.Tag_Label__c,
                    'type'          => f.Field_Type__c,
                    'required'      => f.Required__c,
                    'options'       => f.Picklist_Values__c,
                    'onCertificate' => f.On_Certificate__c,
                    'order'         => f.Display_Order__c
                });
            }
            formFieldsJson = JSON.serialize(ffs);
        }
    }

    // ─── @RemoteAction methods (called from VF page JavaScript) ──────────────

    @RemoteAction
    global static String submitSignatures(String signerIdStr, String signaturesJson, String formValuesJson) {
        if (!WeaveLicenseGate.isAllowed(WeaveLicenseGate.FEATURE_SIGNATURE)) {
            return 'Error: ' + WeaveLicenseGate.messageFor(WeaveLicenseGate.effectiveStatus());
        }
        try {
            Id sigId = (Id) signerIdStr;
            List<Weave_Signer__c> signers = [
                SELECT Id, Status__c, Signature_Request__c,
                       Signature_Request__r.Status__c,
                       Signature_Request__r.Signing_Mode__c
                FROM Weave_Signer__c WHERE Id = :sigId WITH SYSTEM_MODE LIMIT 1
            ];
            if (signers.isEmpty()) return 'Error: Signer not found.';
            Weave_Signer__c signer = signers[0];
            if (signer.Status__c == 'Signed') return 'Already signed.';
            String rs = signer.Signature_Request__r.Status__c;
            if (rs == 'Canceled') return 'Error: Request has been canceled.';
            if (rs == 'Declined' || rs == 'Expired' || rs == 'Completed') {
                return 'Error: This request is ' + rs.toLowerCase() + ' and can no longer be signed.';
            }

            Map<String,Object> sigs       = (Map<String,Object>) JSON.deserializeUntyped(signaturesJson);
            Map<String,Object> formValues = (Map<String,Object>) JSON.deserializeUntyped(formValuesJson);

            List<Weave_Signature_Placement__c> placements = [
                SELECT Id, Type__c, Role__c, Field_Label__c, Signer__c
                FROM Weave_Signature_Placement__c
                WHERE Signature_Request__c = :signer.Signature_Request__c
                AND Signer__c = :sigId
                WITH SYSTEM_MODE
            ];
            List<Weave_Signature_Placement__c> toUpdate = new List<Weave_Signature_Placement__c>();
            for (Weave_Signature_Placement__c pl : placements) {
                // Key convention: role:type for drawn signatures, fieldLabel for field inputs
                String roleTypeKey  = pl.Role__c.toLowerCase() + ':' + pl.Type__c.toLowerCase();
                String fieldLblKey  = String.isNotBlank(pl.Field_Label__c) ? pl.Field_Label__c.toLowerCase() : '';
                if ((pl.Type__c == 'Full' || pl.Type__c == 'Initials') && sigs.containsKey(roleTypeKey)) {
                    pl.Collected_Value__c = (String) sigs.get(roleTypeKey);
                    toUpdate.add(pl);
                } else if (pl.Type__c == 'DatePick' && sigs.containsKey(roleTypeKey)) {
                    pl.Collected_Value__c = (String) sigs.get(roleTypeKey);
                    toUpdate.add(pl);
                } else if (pl.Type__c == 'Date') {
                    pl.Collected_Value__c = DateTime.now().format('MMM d, yyyy h:mm a z');
                    toUpdate.add(pl);
                } else if (pl.Type__c == 'Field' && String.isNotBlank(fieldLblKey) && formValues.containsKey(fieldLblKey)) {
                    pl.Collected_Value__c = (String) formValues.get(fieldLblKey);
                    toUpdate.add(pl);
                }
            }
            if (!toUpdate.isEmpty()) update toUpdate;

            // Stamp IP from page parameter (passed from JS)
            signer.Status__c   = 'Signed';
            signer.Signed_At__c = DateTime.now();
            String ip = clientIp();
            if (String.isNotBlank(ip)) signer.IP_Address__c = ip;
            String ua = clientUserAgent();
            if (String.isNotBlank(ua)) signer.User_Agent__c = ua;
            update signer;

            checkAndFinalize(signer.Signature_Request__c, signer.Signature_Request__r.Signing_Mode__c);
            return 'OK';
        } catch (Exception e) {
            return 'Error: ' + e.getMessage();
        }
    }

    // Best-effort device string. Matters most for in-person signing, where the device belongs to
    // the host rather than the signer and the audit record should say so.
    private static String clientUserAgent() {
        try {
            String v = ApexPages.currentPage().getHeaders().get('User-Agent');
            return String.isNotBlank(v) ? v.left(255) : null;
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN, 'User-Agent capture failed (non-blocking): ' + e.getMessage());
        }
        return null;
    }

    // Best-effort client IP from the proxy headers Salesforce sets on the page request.
    private static String clientIp() {
        try {
            Map<String, String> h = ApexPages.currentPage().getHeaders();
            for (String k : new List<String>{ 'True-Client-IP', 'X-Salesforce-SIP', 'X-Forwarded-For' }) {
                String v = h.get(k);
                if (String.isNotBlank(v)) return v.split(',')[0].trim().left(45);
            }
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN, 'IP capture failed (non-blocking): ' + e.getMessage());
        }
        return null;
    }

    @RemoteAction
    global static String declineRequest(String signerIdStr, String reason) {
        if (!WeaveLicenseGate.isAllowed(WeaveLicenseGate.FEATURE_SIGNATURE)) {
            return 'Error: ' + WeaveLicenseGate.messageFor(WeaveLicenseGate.effectiveStatus());
        }
        try {
            Id sigId = (Id) signerIdStr;
            List<Weave_Signer__c> rows = [
                SELECT Id, Status__c, Signature_Request__c FROM Weave_Signer__c WHERE Id = :sigId WITH SYSTEM_MODE LIMIT 1
            ];
            if (rows.isEmpty()) return 'Error: Not found.';
            Weave_Signer__c s = rows[0];
            s.Status__c       = 'Declined';
            s.Decline_Reason__c = reason;
            update s;

            Weave_Signature_Request__c req = new Weave_Signature_Request__c(
                Id = s.Signature_Request__c, Status__c = 'Declined'
            );
            update req;
            return 'OK';
        } catch (Exception e) {
            return 'Error: ' + e.getMessage();
        }
    }

    private static void checkAndFinalize(Id requestId, String signingMode) {
        List<Weave_Signer__c> pending = [
            SELECT Id FROM Weave_Signer__c
            WHERE Signature_Request__c = :requestId
            AND Status__c NOT IN ('Signed', 'Declined', 'Canceled')
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        if (pending.isEmpty()) {
            // Finalize asynchronously: PDF render + emails can exceed the guest remoting timeout.
            System.enqueueJob(new WeaveSignatureFinalizeJob(requestId));
        } else if (signingMode == 'Sequential') {
            WeaveSignatureService.advanceSequentialSigning(requestId);
        }
    }
}
