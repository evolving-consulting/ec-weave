@SuppressWarnings('PMD.IfStmtsMustUseBraces,PMD.IfElseStmtsMustUseBraces,PMD.AvoidBooleanMethodParameters,PMD.ExcessiveParameterList,PMD.CyclomaticComplexity,PMD.CognitiveComplexity,PMD.ApexDoc')
public with sharing class WeaveSignatureAuraController {

    /**
     * Returns the new request Id so the sender UI can offer in-person hand-off right after sending.
     */
    @AuraEnabled
    public static String createSignatureRequest(
        String templateId,
        String sourceRecordId,
        String contentVersionId,
        String signingMode,
        Integer expiryDays,
        String signerInputsJson
    ) {
        try {
            WeaveLicenseGate.assertAllowedForUI(WeaveLicenseGate.FEATURE_SIGNATURE);
            List<WeaveSignatureService.SignerInput> inputs = parseSignerInputs(signerInputsJson);
            Weave_Signature_Request__c created = WeaveSignatureService.createRequest(
                (Id) templateId,
                (Id) sourceRecordId,
                contentVersionId,
                signingMode,
                expiryDays,
                inputs,
                WeaveSignatureSystemAccess.SEND_AS_RUNNING_USER
            );
            return created != null ? String.valueOf(created.Id) : null;
        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    /**
     * Mints a one-time signing URL for an In Person signer so the host can open it on their own
     * device. Safe to call repeatedly: each call issues a fresh 10-minute PIN and re-records the
     * host, which is how a session resumed after a pause stays accurate.
     */
    @AuraEnabled(cacheable=false)
    public static String getInPersonSigningUrl(String signerId) {
        try {
            WeaveLicenseGate.assertAllowedForUI(WeaveLicenseGate.FEATURE_SIGNATURE);
            if (String.isBlank(signerId)) throw new AuraHandledException('Signer is required.');
            return WeaveSignatureService.mintInPersonUrl((Id) signerId);
        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @AuraEnabled
    public static void cancelSignatureRequest(String requestId, String cancelReason) {
        WeaveLicenseGate.assertAllowedForUI(WeaveLicenseGate.FEATURE_WRITE);
        try {
            WeaveSignatureService.cancelRequest((Id) requestId, cancelReason);
        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @AuraEnabled(cacheable=false)
    public static List<Weave_Signature_Request__c> getSignatureRequests(
        String sourceRecordId,
        String signatureRequestId
    ) {
        try {
            if (String.isNotBlank(signatureRequestId)) {
                return [
                    SELECT Id, Name, Status__c, Signing_Mode__c, Expiry_Date__c, Completed_Date__c,
                           Cancel_Reason__c,
                           (SELECT Id, Name, Email__c, Role__c, Status__c, Sign_Order__c,
                                   Signed_At__c, Sent_At__c, Opened_At__c,
                                   Delivery_Method__c, Hosted_By__r.Name
                            FROM Signers__r ORDER BY Sign_Order__c ASC NULLS LAST)
                    FROM Weave_Signature_Request__c
                    WHERE Id = :signatureRequestId
                    WITH USER_MODE LIMIT 1
                ];
            }
            if (String.isNotBlank(sourceRecordId)) {
                return [
                    SELECT Id, Name, Status__c, Signing_Mode__c, Expiry_Date__c, Completed_Date__c,
                           Cancel_Reason__c,
                           (SELECT Id, Name, Email__c, Role__c, Status__c, Sign_Order__c,
                                   Signed_At__c, Sent_At__c, Opened_At__c,
                                   Delivery_Method__c, Hosted_By__r.Name
                            FROM Signers__r ORDER BY Sign_Order__c ASC NULLS LAST)
                    FROM Weave_Signature_Request__c
                    WHERE Source_Record_Id__c = :sourceRecordId
                    WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 10
                ];
            }
            return new List<Weave_Signature_Request__c>();
        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    private static final Set<String> TERMINAL_STATUSES = new Set<String>{ 'Completed', 'Canceled', 'Declined', 'Expired' };

    /**
     * Related-list rows for the Signature Requests card on a source record. Returns plain maps
     * (not SObjects) so field keys stay un-namespaced in subscriber orgs.
     */
    @AuraEnabled(cacheable=false)
    public static List<Map<String,Object>> getSignatureRequestRows(String sourceRecordId) {
        List<Map<String,Object>> rows = new List<Map<String,Object>>();
        if (String.isBlank(sourceRecordId)) return rows;
        try {
            for (Weave_Signature_Request__c r : [
                SELECT Id, Name, Status__c, Template_Id__c, Template_Id__r.Name, Signing_Mode__c,
                       Completed_Date__c, Expiry_Date__c, Canceled_Date__c, Cancel_Reason__c,
                       (SELECT Id, Name, Email__c, Role__c, Status__c, Sign_Order__c,
                               Delivery_Method__c, Hosted_By__r.Name, Signed_At__c
                        FROM Signers__r ORDER BY Sign_Order__c ASC NULLS LAST)
                FROM Weave_Signature_Request__c
                WHERE Source_Record_Id__c = :sourceRecordId
                WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 50
            ]) {
                Map<String,Object> row = new Map<String,Object>();
                row.put('signers', buildSignerRows(r));
                row.put('id',            r.Id);
                row.put('name',          r.Name);
                row.put('status',        r.Status__c);
                row.put('templateId',    r.Template_Id__c);
                row.put('templateName',  r.Template_Id__r?.Name);
                row.put('completedDate', r.Completed_Date__c);
                row.put('expiryDate',    r.Expiry_Date__c);
                row.put('canceledDate',  r.Canceled_Date__c);
                row.put('cancelReason',  r.Cancel_Reason__c);
                row.put('canCancel',     !TERMINAL_STATUSES.contains(r.Status__c));
                rows.add(row);
            }
            return rows;
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @AuraEnabled(cacheable=false)
    public static List<Map<String,Object>> getSignerFormFields(String templateId) {
        try {
            List<Weave_Signature_Form_Field__c> recs = [
                SELECT Id, Tag_Label__c, Signer_Role__c, Field_Type__c,
                       Target_Field_Api_Name__c, Required__c, Picklist_Values__c,
                       Display_Order__c, Write_Back__c, On_Certificate__c
                FROM Weave_Signature_Form_Field__c
                WHERE Weave_Template_Config__c = :templateId
                WITH USER_MODE ORDER BY Display_Order__c ASC NULLS LAST
            ];
            List<Map<String,Object>> result = new List<Map<String,Object>>();
            for (Weave_Signature_Form_Field__c f : recs) {
                // Compute the unified merge tag: {{@Role:Field:Label}}
                String role  = String.isNotBlank(f.Signer_Role__c) ? f.Signer_Role__c.trim() : 'Signer';
                String label = String.isNotBlank(f.Tag_Label__c)   ? f.Tag_Label__c.trim()   : 'Field';
                String tag   = '{{@' + role + ':Field:' + label + '}}';
                Map<String,Object> row = new Map<String,Object>();
                row.put('Id',                    f.Id);
                row.put('Tag_Label__c',          f.Tag_Label__c);
                row.put('Signer_Role__c',        f.Signer_Role__c);
                row.put('Field_Type__c',         f.Field_Type__c);
                row.put('Target_Field_Api_Name__c', f.Target_Field_Api_Name__c);
                row.put('Required__c',           f.Required__c);
                row.put('Picklist_Values__c',    f.Picklist_Values__c);
                row.put('Display_Order__c',      f.Display_Order__c);
                row.put('Write_Back__c',         f.Write_Back__c);
                row.put('On_Certificate__c',     f.On_Certificate__c);
                row.put('mergeTag',              tag);
                result.add(row);
            }
            return result;
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @AuraEnabled
    public static void upsertSignerFormField(String fieldJson) {
        WeaveLicenseGate.assertAllowedForUI(WeaveLicenseGate.FEATURE_WRITE);
        try {
            Map<String,Object> raw = (Map<String,Object>) JSON.deserializeUntyped(fieldJson);
            Weave_Signature_Form_Field__c f = new Weave_Signature_Form_Field__c();
            if (raw.containsKey('Id') && raw.get('Id') != null) f.Id = (Id) raw.get('Id');
            f.Weave_Template_Config__c   = (Id)      raw.get('templateId');
            f.Tag_Label__c               = (String)  raw.get('tagLabel');
            f.Signer_Role__c             = (String)  raw.get('signerRole');
            f.Field_Type__c              = (String)  raw.get('fieldType');
            f.Target_Field_Api_Name__c   = (String)  raw.get('targetFieldApiName');
            f.Required__c                = raw.containsKey('required') && (Boolean) raw.get('required');
            f.Write_Back__c              = raw.containsKey('writeBack') && (Boolean) raw.get('writeBack');
            f.On_Certificate__c          = raw.containsKey('onCertificate') && (Boolean) raw.get('onCertificate');
            f.Picklist_Values__c         = (String)  raw.get('picklistValues');
            if (raw.containsKey('displayOrder') && raw.get('displayOrder') != null) {
                f.Display_Order__c = Decimal.valueOf(String.valueOf(raw.get('displayOrder')));
            }
            upsert as user f;
        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @AuraEnabled(cacheable=true)
    public static String getTemplateSignerRoles(String templateId) {
        List<Weave_Template_Config__c> rows = [
            SELECT Signer_Roles__c FROM Weave_Template_Config__c
            WHERE Id = :templateId WITH USER_MODE LIMIT 1
        ];
        return rows.isEmpty() ? null : rows[0].Signer_Roles__c;
    }

    /**
     * Per-document default delivery, used to pre-fill the sender's per-signer Delivery picker.
     * Template configuration, not a value user actions change, so cacheable is correct here.
     */
    @AuraEnabled(cacheable=true)
    public static String getTemplateDefaultDelivery(String templateId) {
        if (String.isBlank(templateId)) return WeaveSignatureService.DELIVERY_EMAIL;
        List<Weave_Template_Config__c> rows = [
            SELECT Default_Signing_Delivery__c FROM Weave_Template_Config__c
            WHERE Id = :templateId WITH USER_MODE LIMIT 1
        ];
        String v = rows.isEmpty() ? null : rows[0].Default_Signing_Delivery__c;
        return v == WeaveSignatureService.DELIVERY_IN_PERSON
            ? WeaveSignatureService.DELIVERY_IN_PERSON
            : WeaveSignatureService.DELIVERY_EMAIL;
    }

    @AuraEnabled
    public static void deleteSignerFormField(String fieldId) {
        WeaveLicenseGate.assertAllowedForUI(WeaveLicenseGate.FEATURE_WRITE);
        try {
            delete as user new Weave_Signature_Form_Field__c(Id = (Id) fieldId);
        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    private static final Set<String> SIGNER_OPEN_STATUSES = new Set<String>{ 'Pending', 'Sent', 'Opened' };

    /**
     * Flattens a request's signers to un-namespaced maps for the status card, and works out which
     * one the host may sign with in person right now (sequential requests allow only the first
     * unfinished signer; parallel requests allow any).
     */
    private static List<Map<String,Object>> buildSignerRows(Weave_Signature_Request__c r) {
        List<Map<String,Object>> out = new List<Map<String,Object>>();
        if (r.Signers__r == null) return out;

        Boolean requestLive = !TERMINAL_STATUSES.contains(r.Status__c);
        Boolean sequential  = r.Signing_Mode__c == 'Sequential';
        Boolean turnTaken   = false;

        for (Weave_Signer__c s : r.Signers__r) {
            Boolean open     = SIGNER_OPEN_STATUSES.contains(s.Status__c);
            Boolean inPerson = s.Delivery_Method__c == WeaveSignatureService.DELIVERY_IN_PERSON;
            Boolean isTurn   = open && (!sequential || !turnTaken);
            if (open && sequential) turnTaken = true;

            Map<String,Object> row = new Map<String,Object>();
            row.put('signerId',        s.Id);
            row.put('name',            s.Name);
            row.put('email',           s.Email__c);
            row.put('role',            s.Role__c);
            row.put('status',          s.Status__c);
            row.put('signOrder',       s.Sign_Order__c);
            row.put('deliveryMethod',  inPerson ? WeaveSignatureService.DELIVERY_IN_PERSON : WeaveSignatureService.DELIVERY_EMAIL);
            row.put('hostedByName',    s.Hosted_By__r?.Name);
            row.put('signedAt',        s.Signed_At__c);
            row.put('canSignInPerson', requestLive && inPerson && isTurn);
            out.add(row);
        }
        return out;
    }

    private static List<WeaveSignatureService.SignerInput> parseSignerInputs(String jsonStr) {
        List<Object> raw = (List<Object>) JSON.deserializeUntyped(jsonStr);
        List<WeaveSignatureService.SignerInput> inputs = new List<WeaveSignatureService.SignerInput>();
        for (Object obj : raw) {
            Map<String,Object> m = (Map<String,Object>) obj;
            WeaveSignatureService.SignerInput si = new WeaveSignatureService.SignerInput();
            si.name      = (String) m.get('name');
            si.email     = (String) m.get('email');
            si.role      = (String) m.get('role');
            si.signOrder = m.containsKey('signOrder') && m.get('signOrder') != null
                ? Integer.valueOf(String.valueOf(m.get('signOrder'))) : 1;
            si.deliveryMethod = (String) m.get('deliveryMethod');
            inputs.add(si);
        }
        return inputs;
    }
}
