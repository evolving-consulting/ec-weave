@SuppressWarnings('PMD.IfStmtsMustUseBraces,PMD.IfElseStmtsMustUseBraces,PMD.NcssMethodCount,PMD.NcssTypeCount,PMD.NcssConstructorCount,PMD.AvoidDebugStatements,PMD.AvoidBooleanMethodParameters,PMD.ExcessiveParameterList,PMD.CyclomaticComplexity,PMD.CognitiveComplexity,PMD.ApexDoc')
public with sharing class WeaveSignatureService {

    public class SignerInput {
        @AuraEnabled public String name;
        @AuraEnabled public String email;
        @AuraEnabled public String role;
        @AuraEnabled public Integer signOrder;
        // 'Email' (default) or 'In Person'. In Person signers are never emailed a link: the sender
        // mints a signing URL on demand (mintInPersonUrl) and hands over their own device.
        @AuraEnabled public String deliveryMethod;
    }

    public static final String DELIVERY_EMAIL     = 'Email';
    public static final String DELIVERY_IN_PERSON = 'In Person';

    private static String normalizeDelivery(String requested) {
        return DELIVERY_IN_PERSON.equalsIgnoreCase(requested) ? DELIVERY_IN_PERSON : DELIVERY_EMAIL;
    }

    // ─── Create ───────────────────────────────────────────────────────────────

    public static Weave_Signature_Request__c createRequest(
        Id templateId,
        Id sourceRecordId,
        String contentVersionId,
        String signingMode,
        Integer expiryDays,
        List<SignerInput> signerInputs
    ) {
        return createRequest(templateId, sourceRecordId, contentVersionId, signingMode, expiryDays, signerInputs, null);
    }

    /**
     * Send As: blank picks Running User when a real person is running (button, screen flow,
     * record-triggered flow fired by a user edit) and Brand Default for the Automated Process
     * or Site guest user (scheduled / platform-event flows).
     */
    public static String resolveSendAs(String requested) {
        if (requested == WeaveSignatureSystemAccess.SEND_AS_RUNNING_USER
            || requested == WeaveSignatureSystemAccess.SEND_AS_BRAND_DEFAULT) return requested;
        if (String.isNotBlank(requested)) {
            throw new AuraHandledException('Send As must be "Running User" or "Brand Default".');
        }
        String userType = UserInfo.getUserType();
        return (userType == 'AutomatedProcess' || userType == 'Guest')
            ? WeaveSignatureSystemAccess.SEND_AS_BRAND_DEFAULT
            : WeaveSignatureSystemAccess.SEND_AS_RUNNING_USER;
    }

    public static Weave_Signature_Request__c createRequest(
        Id templateId,
        Id sourceRecordId,
        String contentVersionId,
        String signingMode,
        Integer expiryDays,
        List<SignerInput> signerInputs,
        String sendAs
    ) {
        if (templateId == null)   throw new AuraHandledException('Template ID is required.');
        if (sourceRecordId == null) throw new AuraHandledException('Source Record ID is required.');
        if (signerInputs == null || signerInputs.isEmpty()) throw new AuraHandledException('At least one signer is required.');

        Savepoint sp = Database.setSavepoint();
        try {
            String baseHtml = renderBaseHtml(templateId, sourceRecordId);
            Weave_Template_Config__c brandTpl = WeaveSignatureSystemAccess.getTemplateBrandAndName(templateId);
            Id resolvedBrandId = WeaveSignatureSystemAccess.resolveBrandId(brandTpl != null ? brandTpl.Brand__c : null);
            Weave_Signature_Request__c req = new Weave_Signature_Request__c(
                Brand__c             = resolvedBrandId,
                Preview_Html__c      = baseHtml.length() <= MAX_PREVIEW_CHARS ? baseHtml : null,
                Status__c            = 'Draft',
                Source_Record_Id__c  = String.valueOf(sourceRecordId),
                Template_Id__c       = templateId,
                Content_Version_Id__c = contentVersionId,
                Signing_Mode__c      = String.isBlank(signingMode) ? 'Parallel' : signingMode,
                Send_As__c           = resolveSendAs(sendAs),
                Expiry_Date__c       = DateTime.now().addDays(expiryDays != null && expiryDays > 0 ? expiryDays : 30)
            );
            insert as user req;
            // First emails go out in the creator's own transaction, so they can send as that person.
            Boolean asRunningUser = req.Send_As__c == WeaveSignatureSystemAccess.SEND_AS_RUNNING_USER;

            Id hostUserId = UserInfo.getUserId();
            List<Weave_Signer__c> signers = new List<Weave_Signer__c>();
            for (SignerInput si : signerInputs) {
                String delivery = normalizeDelivery(si.deliveryMethod);
                signers.add(new Weave_Signer__c(
                    Name                 = si.name,
                    Signature_Request__c = req.Id,
                    Email__c             = si.email,
                    Role__c              = si.role,
                    Sign_Order__c        = si.signOrder,
                    Status__c            = 'Pending',
                    Delivery_Method__c   = delivery,
                    // Stamped now so the audit names a host even if the sender never clicks
                    // Sign now; mintInPersonUrl re-stamps it to whoever actually hosts.
                    Hosted_By__c         = delivery == DELIVERY_IN_PERSON ? hostUserId : null,
                    PIN_Attempts__c      = 0
                ));
            }
            insert as user signers;

            List<Weave_Signature_Placement__c> placements = buildPlacements(req.Id, signers, baseHtml);
            if (!placements.isEmpty()) insert as user placements;

            if (signingMode == 'Sequential') {
                // Send only to the signer with the lowest signOrder
                Weave_Signer__c first = lowestOrderSigner(signers);
                notifySigner(first, req, asRunningUser);
            } else {
                for (Weave_Signer__c s : signers) notifySigner(s, req, asRunningUser);
            }

            req.Status__c = 'Sent';
            update as user req;
            return req;
        } catch (AuraHandledException e) {
            Database.rollback(sp);
            throw e;
        } catch (Exception e) {
            Database.rollback(sp);
            throw new AuraHandledException('Failed to create signature request: ' + e.getMessage());
        }
    }

    // ─── Cancel ───────────────────────────────────────────────────────────────

    public static void cancelRequest(Id requestId, String cancelReason) {
        List<Weave_Signature_Request__c> reqs = [
            SELECT Id, Status__c FROM Weave_Signature_Request__c WHERE Id = :requestId WITH USER_MODE LIMIT 1
        ];
        if (reqs.isEmpty()) throw new AuraHandledException('Signature request not found.');

        Weave_Signature_Request__c req = reqs[0];
        if (req.Status__c == 'Completed' || req.Status__c == 'Canceled' || req.Status__c == 'Declined' || req.Status__c == 'Expired') {
            throw new AuraHandledException('This request is already ' + req.Status__c.toLowerCase() + ' and cannot be canceled.');
        }
        req.Status__c      = 'Canceled';
        req.Cancel_Reason__c = cancelReason;
        req.Canceled_Date__c = DateTime.now();
        update as user req;

        List<Weave_Signer__c> signers = [
            SELECT Id FROM Weave_Signer__c
            WHERE Signature_Request__c = :requestId
            AND Status__c IN ('Pending','Sent','Opened')
            WITH USER_MODE
        ];
        for (Weave_Signer__c s : signers) {
            s.Status__c    = 'Canceled';
            s.Canceled_At__c = DateTime.now();
        }
        if (!signers.isEmpty()) update as user signers;
    }

    // ─── Finalize ─────────────────────────────────────────────────────────────

    public static void finalizeDocument(Id requestId) {
        new SystemFinalizer().run(requestId);
    }

    // Runs in system mode: the final signer is usually a Site guest user with read-only access.
    // Authorization is the PIN-validated signing session that triggered finalization.
    private without sharing class SystemFinalizer {
    public void run(Id requestId) {
        List<Weave_Signature_Request__c> reqs = [
            SELECT Id, Status__c, Source_Record_Id__c, Template_Id__c, Brand__c, Completed_Date__c, Preview_Html__c, CreatedBy.Name, CreatedBy.Email
            FROM Weave_Signature_Request__c WHERE Id = :requestId LIMIT 1
        ];
        if (reqs.isEmpty()) throw new AuraHandledException('Signature request not found.');
        Weave_Signature_Request__c req = reqs[0];

        List<Weave_Signature_Placement__c> placements = [
            SELECT Id, Type__c, Role__c, Field_Label__c, Page__c, X_In__c, Y_In__c, W_In__c, H_In__c, Collected_Value__c, Signer__c
            FROM Weave_Signature_Placement__c WHERE Signature_Request__c = :requestId 
        ];
        List<Weave_Signer__c> signers = [
            SELECT Id, Name, Email__c, Role__c, Status__c, Signed_At__c, IP_Address__c,
                   Delivery_Method__c, Hosted_By__c, Hosted_By__r.Name
            FROM Weave_Signer__c WHERE Signature_Request__c = :requestId
        ];

        Id templateId    = req.Template_Id__c;
        Id sourceRecordId = req.Source_Record_Id__c != null ? (Id) req.Source_Record_Id__c : null;

        // Re-render base document with sig-box placeholders replaced
        String renderedHtml = req.Preview_Html__c;
        if (String.isBlank(renderedHtml) && templateId != null && sourceRecordId != null) {
            Boolean isCanvas = isDocumentTemplate(templateId);
            WeaveEmailTemplateRenderer.RenderedEmailDTO rendered = isCanvas
                ? WeaveEmailTemplateRenderer.renderCanvas(templateId, sourceRecordId)
                : WeaveEmailTemplateRenderer.renderEmail(templateId, sourceRecordId);
            renderedHtml = rendered.htmlBody != null ? rendered.htmlBody : '';
        }

        // Resolve {{#Signers}} block with actual signer data before injecting signatures
        renderedHtml = WeaveEmailTemplateRenderer.resolveSignerBlock(renderedHtml, signers);

        // Inject collected signatures/dates
        for (Weave_Signature_Placement__c pl : placements) {
            if (String.isBlank(pl.Collected_Value__c)) continue;
            String roleType = pl.Role__c + ':' + pl.Type__c;
            String tag      = '{{@' + pl.Role__c + ':' + pl.Type__c
                + (String.isNotBlank(pl.Field_Label__c) ? ':' + pl.Field_Label__c : '') + '}}';
            if (pl.Type__c == 'Full' || pl.Type__c == 'Initials') {
                Decimal w = pl.W_In__c != null ? pl.W_In__c : 2.5;
                Decimal h = pl.H_In__c != null ? pl.H_In__c : 0.75;
                // The signing page exports ink cropped and padded to this placement's w:h ratio,
                // so a fixed w×h box renders it undistorted in the PDF renderer.
                String img = renderInk(pl.Collected_Value__c, w, h);
                renderedHtml = renderedHtml.replace(tag, img);
            } else if (pl.Type__c == 'Date' || pl.Type__c == 'DatePick') {
                renderedHtml = renderedHtml.replace(tag,
                    '<span style="border-bottom:1px solid #333;padding:0 8px;">' + esc(pl.Collected_Value__c) + '</span>');
            } else if (pl.Type__c == 'Field') {
                renderedHtml = renderedHtml.replace(tag,
                    '<span style="font-weight:600;">' + esc(pl.Collected_Value__c) + '</span>');
            }
        }

        String certTitle = 'Document';
        if (templateId != null) {
            List<Weave_Template_Config__c> tc = [SELECT Name FROM Weave_Template_Config__c WHERE Id = :templateId LIMIT 1];
            if (!tc.isEmpty()) certTitle = tc[0].Name;
        }
        renderedHtml += buildCertificatePage(signers, req, certTitle);

        String writeBackErrors = '';
        try {
            writeBackErrors = WeaveSignatureWriteBackService.writeBack(sourceRecordId, placements, templateId);
        } catch (Exception e) {
            writeBackErrors = e.getMessage();
        }

        Blob finalPdf = Test.isRunningTest()
            ? Blob.valueOf('FINAL_PDF_TEST')
            : Blob.toPdf(wrapForSignedPdf(renderedHtml));

        ContentVersion cv = new ContentVersion();
        cv.Title            = 'Signed Document';
        cv.PathOnClient     = 'signed_document.pdf';
        cv.VersionData      = finalPdf;
        cv.FirstPublishLocationId = sourceRecordId;
        insert cv;

        List<ContentVersion> saved = [SELECT Id, ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id LIMIT 1];
        req.Status__c              = 'Completed';
        req.Completed_Date__c      = DateTime.now();
        req.Final_Content_Version_Id__c = saved[0].Id;
        if (String.isNotBlank(writeBackErrors)) req.WriteBack_Errors__c = writeBackErrors;
        update req;

        // Also link the signed copy to the signature request record itself.
        try {
            insert new ContentDocumentLink(
                ContentDocumentId = saved[0].ContentDocumentId,
                LinkedEntityId    = req.Id,
                ShareType         = 'V'
            );
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN, 'Link signed copy to request failed (non-blocking): ' + e.getMessage());
        }

        String mailErr = sendCompletionEmails(req, signers, finalPdf);
        if (String.isNotBlank(mailErr)) {
            update new Weave_Signature_Request__c(Id = req.Id, WriteBack_Errors__c =
                (String.isNotBlank(writeBackErrors) ? writeBackErrors + '\n' : '') + mailErr);
        }
    }

    private String sendCompletionEmails(Weave_Signature_Request__c req, List<Weave_Signer__c> signers, Blob pdf) {
        try {
            String documentTitle = 'Document';
            if (req.Template_Id__c != null) {
                List<Weave_Template_Config__c> tpls = [SELECT Brand__c, Name FROM Weave_Template_Config__c WHERE Id = :req.Template_Id__c LIMIT 1];
                if (!tpls.isEmpty()) documentTitle = tpls[0].Name;
            }
            Id brandId = WeaveSignatureSystemAccess.brandIdForRequest(req);

            WeaveSignatureSystemAccess.SenderInfo sender = WeaveSignatureSystemAccess.senderForRequest(req);

            WeaveBuilderDTOs.WeaveSignatureEmailTemplateDTO tpl =
                WeaveSignatureEmailTemplateService.getEmailTemplate(brandId, WeaveSignatureEmailTemplateService.TYPE_COMPLETION);

            Messaging.EmailFileAttachment att = new Messaging.EmailFileAttachment();
            att.setFileName(documentTitle.replaceAll('[^A-Za-z0-9 _\\-]', '').trim().replaceAll('\\s+', '_') + '_signed.pdf');
            att.setContentType('application/pdf');
            att.setBody(pdf);

            // One email per recipient (signers + the person who sent the request)
            Map<String, String> recipients = new Map<String, String>();
            for (Weave_Signer__c s : signers) {
                if (String.isNotBlank(s.Email__c) && s.Status__c == 'Signed') recipients.put(s.Email__c.toLowerCase(), s.Name);
            }
            String senderName = req.CreatedBy.Name;
            if (String.isNotBlank(req.CreatedBy.Email) && !recipients.containsKey(req.CreatedBy.Email.toLowerCase())) {
                recipients.put(req.CreatedBy.Email.toLowerCase(), senderName);
            }

            List<Messaging.SingleEmailMessage> mails = new List<Messaging.SingleEmailMessage>();
            for (String addr : recipients.keySet()) {
                Map<String, Object> ctx = new Map<String, Object>{
                    'SignerName'    => recipients.get(addr),
                    'SenderName'    => senderName,
                    'CompanyName'   => UserInfo.getOrganizationName(),
                    'DocumentTitle' => documentTitle,
                    'DocumentInfo'  => '<div style="border-left:4px solid #2261D5;padding:12px 16px;margin:16px 0;background:#fbfcfc;"><p style="margin:0;color:#5b6270;font-size:12px;">Document</p><p style="margin:4px 0 0;font-weight:700;">' + documentTitle.escapeHtml4() + '</p></div>'
                };
                Messaging.SingleEmailMessage m = new Messaging.SingleEmailMessage();
                m.setToAddresses(new List<String>{ addr });
                String subj = WeaveSignatureEmailTemplateService.renderSubject(tpl, ctx);
                m.setSubject(String.isNotBlank(subj) ? subj : documentTitle + ' Has Been Signed');
                m.setHtmlBody(WeaveSignatureEmailTemplateService.renderBody(tpl, ctx, brandId));
                m.setFileAttachments(new List<Messaging.EmailFileAttachment>{ att });
                m.setSaveAsActivity(false);
                WeaveSignatureSystemAccess.applySender(m, sender);
                mails.add(m);
            }
            if (mails.isEmpty()) return '';
            List<Messaging.SendEmailResult> results = Messaging.sendEmail(mails, false);
            String err = '';
            for (Messaging.SendEmailResult r : results) {
                if (!r.isSuccess()) err += 'Completion email failed: ' + r.getErrors()[0].getMessage() + '; ';
            }
            return err;
        } catch (Exception e) {
            return 'Completion email failed: ' + e.getMessage();
        }
    }
    }

    // ─── PIN Validation (called without sharing from VF controller) ───────────

    public static String validateAndOpenPin(Id signerId, String enteredPin) {
        List<Weave_Signer__c> rows = new GuestWriter().loadSignerForPin(signerId);
        if (rows.isEmpty()) return 'Invalid signing link.';
        Weave_Signer__c s = rows[0];

        String reqStatus = s.Signature_Request__r.Status__c;
        if (reqStatus == 'Canceled' || reqStatus == 'Expired' || reqStatus == 'Declined')
            return 'This signature request has been ' + reqStatus.toLowerCase() + '.';
        if (s.Status__c == 'Signed')   return 'You have already signed this document.';
        if (s.Status__c == 'Canceled') return 'This signing invitation has been canceled.';
        if (s.PIN_Expiry__c != null && s.PIN_Expiry__c < DateTime.now())
            return 'Your PIN has expired. Please request a new link.';
        if (s.PIN_Attempts__c != null && s.PIN_Attempts__c >= 3)
            return 'Maximum PIN attempts exceeded. Contact the sender.';

        if (hashPin(enteredPin, signerId) != s.PIN_Hash__c) {
            s.PIN_Attempts__c = (s.PIN_Attempts__c == null ? 0 : s.PIN_Attempts__c) + 1;
            // Signature_Request__c is master-detail (not updateable): update only changed fields.
            new GuestWriter().updateSigner(new Weave_Signer__c(Id = s.Id, PIN_Attempts__c = s.PIN_Attempts__c));
            return 'Incorrect PIN. ' + (3 - s.PIN_Attempts__c.intValue()) + ' attempt(s) remaining.';
        }

        s.Status__c    = 'Opened';
        s.Opened_At__c = DateTime.now();
        s.PIN_Attempts__c = 0;
        new GuestWriter().updateSigner(new Weave_Signer__c(Id = s.Id, Status__c = s.Status__c, Opened_At__c = s.Opened_At__c, PIN_Attempts__c = 0));
        return 'OK';
    }

    // ─── Sequential: advance to next signer after one completes ──────────────

    // Runs as the Site guest user after a signer submits (WeaveSignatureController), so reads
    // go through WeaveSignatureSystemAccess: the guest has no FLS/sharing on these objects.
    public static void advanceSequentialSigning(Id requestId) {
        Weave_Signature_Request__c req = WeaveSignatureSystemAccess.getRequest(requestId);
        if (req == null || req.Signing_Mode__c != 'Sequential') return;

        Weave_Signer__c next = WeaveSignatureSystemAccess.nextPendingSigner(requestId);
        // Runs as the guest user after the previous signer: never "as" a person. An In Person
        // signer is only marked Sent here — the host mints their link from the Weave UI.
        if (next != null) notifySigner(next, req, false);
    }

    // ─── Private helpers ──────────────────────────────────────────────────────

    // Signing-page access runs as the site guest user, which has no FLS, no Edit
    // (Guest license) and no sharing on Weave_Signer__c. These narrowly scoped reads/writes
    // (PIN check, attempts / Opened / Sent stamps) must bypass all three.
    private without sharing class GuestWriter {
        List<Weave_Signer__c> loadSignerForPin(Id signerId) {
            return [
                SELECT Id, PIN_Hash__c, PIN_Expiry__c, PIN_Attempts__c, Status__c,
                       Signature_Request__r.Status__c
                FROM Weave_Signer__c WHERE Id = :signerId WITH SYSTEM_MODE LIMIT 1
            ];
        }
        void updateSigner(Weave_Signer__c s) { update as system s; }
    }

    /**
     * Routes a signer to their delivery method. In Person signers are marked Sent (so the request
     * rolls forward and sequential ordering is unaffected) but are never emailed — the sender mints
     * a link on demand with mintInPersonUrl and hands over their device.
     */
    private static void notifySigner(Weave_Signer__c signer, Weave_Signature_Request__c req, Boolean asRunningUser) {
        if (signer.Delivery_Method__c == DELIVERY_IN_PERSON) {
            markHandedOff(signer);
            return;
        }
        generateAndSendPin(signer, req, asRunningUser);
    }

    private static void markHandedOff(Weave_Signer__c signer) {
        signer.Status__c  = 'Sent';
        signer.Sent_At__c = DateTime.now();
        new GuestWriter().updateSigner(new Weave_Signer__c(
            Id = signer.Id, Status__c = signer.Status__c, Sent_At__c = signer.Sent_At__c
        ));
    }

    private class MintedLink {
        String url;
        String pin;
        Id brandId;
    }

    /**
     * Mints a fresh one-time PIN for a signer and returns their signing URL. Does not send anything.
     * The PIN lives for 10 minutes and the token carries it, so the signing page needs no PIN entry.
     */
    private static MintedLink mintPinAndUrl(Weave_Signer__c signer, Weave_Signature_Request__c req) {
        String pin = String.valueOf(Math.abs(Math.mod(Crypto.getRandomInteger(), 1000000))).leftPad(6, '0');
        signer.PIN_Hash__c   = hashPin(pin, signer.Id);
        signer.PIN_Expiry__c = DateTime.now().addMinutes(10);
        signer.Status__c     = 'Sent';
        signer.Sent_At__c    = DateTime.now();
        new GuestWriter().updateSigner(new Weave_Signer__c(
            Id = signer.Id, PIN_Hash__c = signer.PIN_Hash__c, PIN_Expiry__c = signer.PIN_Expiry__c,
            Status__c = signer.Status__c, Sent_At__c = signer.Sent_At__c, PIN_Attempts__c = 0
        ));
        Id brandId = null;
        try {
            brandId = WeaveSignatureSystemAccess.brandIdForRequest(req);
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN, 'Brand lookup failed while minting signing link (non-blocking): ' + e.getMessage());
        }
        String token = EncodingUtil.base64Encode(Blob.valueOf(
            signer.Id + ':' + pin + ':' + (brandId != null ? String.valueOf(brandId) : '')));
        MintedLink link = new MintedLink();
        link.url     = buildSigningUrl(token);
        link.pin     = pin;
        link.brandId = brandId;
        return link;
    }

    /**
     * Mints a signing URL for an In Person signer, on demand, from the sender's own session.
     * Re-stamps Hosted_By__c to whoever is hosting right now, so a re-mint after the 10-minute PIN
     * expiry (or a hand-off to a different colleague) records the person actually present.
     */
    public static String mintInPersonUrl(Id signerId) {
        if (signerId == null) throw new AuraHandledException('Signer is required.');
        List<Weave_Signer__c> rows = [
            SELECT Id, Name, Status__c, Delivery_Method__c, Sign_Order__c,
                   Signature_Request__c, Signature_Request__r.Status__c,
                   Signature_Request__r.Signing_Mode__c, Signature_Request__r.Brand__c,
                   Signature_Request__r.Template_Id__c
            FROM Weave_Signer__c WHERE Id = :signerId WITH USER_MODE LIMIT 1
        ];
        if (rows.isEmpty()) throw new AuraHandledException('Signer not found.');
        Weave_Signer__c signer = rows[0];

        if (signer.Delivery_Method__c != DELIVERY_IN_PERSON) {
            throw new AuraHandledException('This signer receives their document by email, not in person.');
        }
        if (signer.Status__c == 'Signed') {
            throw new AuraHandledException('This signer has already signed.');
        }
        if (signer.Status__c == 'Declined' || signer.Status__c == 'Canceled') {
            throw new AuraHandledException('This signing invitation is no longer active.');
        }
        String reqStatus = signer.Signature_Request__r.Status__c;
        if (reqStatus == 'Completed' || reqStatus == 'Canceled' || reqStatus == 'Declined' || reqStatus == 'Expired') {
            throw new AuraHandledException('This signature request is ' + reqStatus.toLowerCase() + ' and can no longer be signed.');
        }
        if (signer.Signature_Request__r.Signing_Mode__c == 'Sequential') {
            Weave_Signer__c next = WeaveSignatureSystemAccess.nextActionableSigner(signer.Signature_Request__c);
            if (next != null && next.Id != signer.Id) {
                throw new AuraHandledException('Signers must sign in order. ' + next.Name + ' is up next.');
            }
        }

        update as user new Weave_Signer__c(Id = signer.Id, Hosted_By__c = UserInfo.getUserId());

        Weave_Signature_Request__c req = new Weave_Signature_Request__c(
            Id          = signer.Signature_Request__c,
            Brand__c    = signer.Signature_Request__r.Brand__c,
            Template_Id__c = signer.Signature_Request__r.Template_Id__c
        );
        return mintPinAndUrl(signer, req).url;
    }

    private static void generateAndSendPin(Weave_Signer__c signer, Weave_Signature_Request__c req, Boolean asRunningUser) {
        MintedLink link = mintPinAndUrl(signer, req);
        String signingUrl = link.url;
        String pin        = link.pin;
        Id brandId        = link.brandId;

        String documentTitle = '';
        try {
            // System mode: also reached from the guest signing page (sequential advance).
            Weave_Template_Config__c tplCfg = WeaveSignatureSystemAccess.getTemplateBrandAndName(req.Template_Id__c);
            if (tplCfg != null) documentTitle = tplCfg.Name;
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN, 'Template lookup failed during notification send (non-blocking): ' + e.getMessage());
        }

        String actionButton = '<p><a href="' + signingUrl + '" style="display:inline-block;background:#2261D5;color:#fff;padding:12px 24px;border-radius:6px;text-decoration:none;font-weight:600;">Review &amp; Sign Document</a></p>';
        String securityNote = '<p style="color:#5b6270;font-size:12px;">Your one-time PIN: <strong style="letter-spacing:4px;">' + pin + '</strong>. This link is unique to you and expires in 10 minutes.</p>';
        String documentInfo = '<div style="border-left:4px solid #2261D5;padding:12px 16px;margin:16px 0;background:#fbfcfc;">'
            + '<p style="margin:0;color:#5b6270;font-size:12px;">Document</p>'
            + '<p style="margin:4px 0 0;font-weight:700;">' + documentTitle + '</p>'
            + '<p style="margin:4px 0 0;color:#5b6270;font-size:13px;">Your role: <strong>' + (signer.Role__c != null ? signer.Role__c : 'Signer') + '</strong></p>'
            + '</div>';

        Map<String, Object> ctx = new Map<String, Object>{
            'SignerName'       => signer.Name,
            'SenderName'       => UserInfo.getName(),
            'CompanyName'      => UserInfo.getOrganizationName(),
            'DocumentTitle'    => documentTitle,
            'RoleName'         => signer.Role__c != null ? signer.Role__c : 'Signer',
            'Message'          => '',
            'ActionButton'     => actionButton,
            'DocumentInfo'     => documentInfo,
            'SecurityNote'     => securityNote,
            'SignatureUrl'     => signingUrl,
            'ExpirationHours'  => '0.17',
            'VerificationCode' => pin
        };

        WeaveBuilderDTOs.WeaveSignatureEmailTemplateDTO tpl =
            WeaveSignatureEmailTemplateService.getEmailTemplate(brandId, WeaveSignatureEmailTemplateService.TYPE_REQUEST);

        String subject = WeaveSignatureEmailTemplateService.renderSubject(tpl, ctx);
        String htmlBody = WeaveSignatureEmailTemplateService.renderBody(tpl, ctx, brandId);

        Messaging.SingleEmailMessage m = new Messaging.SingleEmailMessage();
        m.setToAddresses(new List<String>{ signer.Email__c });
        m.setSubject(String.isNotBlank(subject) ? subject : 'Action Required: Sign Document');
        m.setHtmlBody(htmlBody);
        m.setSaveAsActivity(false);
        WeaveSignatureSystemAccess.applySender(m, WeaveSignatureSystemAccess.senderForRequest(req), asRunningUser != true);
        Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ m });
    }

    private static String hashPin(String pin, Id signerId) {
        Blob hash = Crypto.generateDigest('SHA-256', Blob.valueOf(pin + ':' + signerId));
        return EncodingUtil.convertToHex(hash);
    }

    private static final String SIGN_PAGE_PATH = '/apex/WeaveSignaturePage';

    /**
     * Builds the public signing link. Order of precedence:
     * 1. Signature_Site_URL__c from Weave Signature Config (works from Flow, batch and Lightning,
     *    where Site.getBaseUrl() is blank).
     * 2. Site.getBaseUrl() when the request itself runs inside a Site.
     */
    @TestVisible
    private static String buildSigningUrl(String token) {
        String page = null;
        try {
            String siteUrl = WeaveSignatureSystemAccess.getSigningSiteUrl();
            if (String.isNotBlank(siteUrl)) page = pageUrlFrom(siteUrl);
        } catch (Exception e) {
            page = null;
        }
        if (String.isBlank(page)) {
            String base;
            try { base = Site.getBaseUrl(); } catch (Exception e) { base = null; }
            if (String.isNotBlank(base)) page = pageUrlFrom(base);
        }
        if (String.isBlank(page)) {
            // Not configured: last resort, only reachable by signers who can log in to the org.
            page = pageUrlFrom(Url.getOrgDomainUrl().toExternalForm());
        }
        return page + '?token=' + EncodingUtil.urlEncode(token, 'UTF-8');
    }

    private static String pageUrlFrom(String configured) {
        String url = configured.trim();
        while (url.endsWith('/')) url = url.substring(0, url.length() - 1);
        if (url.containsIgnoreCase('WeaveSignaturePage')) return url;
        return url + SIGN_PAGE_PATH;
    }

    private static Boolean isDocumentTemplate(Id templateId) {
        try {
            List<Weave_Template_Config__c> t = [
                SELECT Template_Output_Type__c FROM Weave_Template_Config__c
                WHERE Id = :templateId WITH USER_MODE LIMIT 1
            ];
            return !t.isEmpty() && t[0].get('Template_Output_Type__c') == 'Document';
        } catch (Exception e) { return false; }
    }

    private static Weave_Signer__c lowestOrderSigner(List<Weave_Signer__c> signers) {
        Weave_Signer__c first = signers[0];
        for (Weave_Signer__c s : signers) {
            Integer cur  = s.Sign_Order__c != null ? s.Sign_Order__c.intValue() : 999;
            Integer best = first.Sign_Order__c != null ? first.Sign_Order__c.intValue() : 999;
            if (cur < best) first = s;
        }
        return first;
    }

    private static final Integer MAX_PREVIEW_CHARS = 131000;

    private static String renderBaseHtml(Id templateId, Id sourceRecordId) {
        try {
            Boolean isCanvas = isDocumentTemplate(templateId);
            WeaveEmailTemplateRenderer.RenderedEmailDTO r = isCanvas
                ? WeaveEmailTemplateRenderer.renderCanvas(templateId, sourceRecordId)
                : WeaveEmailTemplateRenderer.renderEmail(templateId, sourceRecordId);
            return r.htmlBody != null ? r.htmlBody : '';
        } catch (Exception e) { return ''; }
    }

    private static List<Weave_Signature_Placement__c> buildPlacements(
        Id requestId, List<Weave_Signer__c> signers, String html
    ) {
        if (String.isBlank(html)) return new List<Weave_Signature_Placement__c>();

        // Strip {{#Signers}}...{{/Signers}} blocks before scanning for placement tags
        html = html.replaceAll('(?s)\\{\\{#Signers\\}\\}.*?\\{\\{/Signers\\}\\}', '');

        Map<String, Weave_Signer__c> byRole = new Map<String, Weave_Signer__c>();
        for (Weave_Signer__c s : signers) {
            if (String.isNotBlank(s.Role__c)) byRole.put(s.Role__c.toLowerCase(), s);
        }

        // Unified tag syntax: {{@Role:Full|Initials|Date|DatePick|Field[:Label]}}
        Pattern p = Pattern.compile('\\{\\{@([A-Za-z][A-Za-z0-9_]*):(Full|Initials|Date|DatePick|Field)(?::([^}\\n]+))?\\}\\}');
        Matcher m = p.matcher(html);

        // Track unique role+type combos to deduplicate (same tag repeated = multiple placements OK,
        // but we only need one Signer lookup per combo)
        List<Weave_Signature_Placement__c> results = new List<Weave_Signature_Placement__c>();
        while (m.find()) {
            String role       = m.group(1);  // e.g. Buyer, Loan_Officer
            String plType     = m.group(2);  // Full | Initials | Date | DatePick | Field
            String fieldLabel = m.group(3);  // only present for Field type

            if (String.isBlank(role)) continue;
            if (plType == 'Field' && String.isBlank(fieldLabel)) continue;

            Weave_Signer__c signer = byRole.get(role.toLowerCase());

            results.add(new Weave_Signature_Placement__c(
                Signature_Request__c = requestId,
                Signer__c            = signer != null ? signer.Id : null,
                Type__c              = plType,
                Role__c              = role,
                Field_Label__c       = plType == 'Field' ? fieldLabel.trim() : null,
                Page__c              = 1,
                X_In__c              = 1.0,
                Y_In__c              = 9.0,
                W_In__c              = plType == 'Initials' ? 1.0 : 2.5,
                H_In__c              = (plType == 'Date' || plType == 'DatePick') ? 0.3 : 0.75
            ));
        }
        return results;
    }

    /**
     * Turns the cached base HTML into a read-only signing preview: signer blocks are removed and each
     * {{@Role:Type[:Label]}} tag becomes a labelled placeholder (highlighted for the current signer's role).
     */
    public static String buildSigningPreview(String html, String currentRole) {
        if (String.isBlank(html)) return '';
        html = html.replaceAll('(?s)\\{\\{#Signers\\}\\}.*?\\{\\{/Signers\\}\\}', '');
        Matcher m = Pattern.compile('\\{\\{@([A-Za-z][A-Za-z0-9_]*):(Full|Initials|Date|DatePick|Field)(?::([^}\\n]+))?\\}\\}').matcher(html);
        String out = '';
        Integer last = 0;
        while (m.find()) {
            out += html.substring(last, m.start());
            last = m.end();
            out += buildSigningTag(m.group(1), m.group(2), m.group(3), currentRole);
        }
        return out + html.substring(last);
    }

    // Interactive tag markup for the signing page. The page's JS (WeaveSignaturePage) finds
    // .wv-tag elements inside the preview iframe, makes them clickable, and swaps in the
    // collected value. data-wv-key must match the keys submitSignatures expects:
    // "role:type" for Full/Initials/DatePick, the lower-cased field label for Field.
    @TestVisible
    private static String buildSigningTag(String role, String type, String label, String currentRole) {
        Boolean mine = String.isNotBlank(currentRole) && role.equalsIgnoreCase(currentRole);
        String roleText = role.replace('_', ' ');
        String fieldLabel = String.isNotBlank(label) ? label.trim() : '';
        if (!mine) {
            return '<span class="wv-other">Awaiting ' + roleText.escapeHtml4() + '</span>';
        }
        if (type == 'Date') {
            return '<span class="wv-auto" data-wv-type="Date">Date (auto)</span>';
        }
        String key = type == 'Field'
            ? fieldLabel.toLowerCase()
            : role.toLowerCase() + ':' + type.toLowerCase();
        String text = type == 'Full' ? 'Sign'
            : type == 'Initials' ? 'Initial'
            : type == 'DatePick' ? 'Date'
            : (String.isNotBlank(fieldLabel) ? fieldLabel : 'Field');
        return '<span class="wv-tag" tabindex="0" role="button"'
            + ' data-wv-key="' + key.escapeHtml4() + '"'
            + ' data-wv-type="' + type.escapeHtml4() + '"'
            + ' data-wv-label="' + fieldLabel.escapeHtml4() + '">'
            + '<span class="wv-tag-flag">' + text.escapeHtml4() + '</span></span>';
    }

    // Signature ink for the signed PDF. Blob.toPdf cannot display embedded raster images
    // (data: URIs show a broken-image icon), so the signing page also sends a run-length ink map
    // ("W,H|y:x1-x2,...") after a '\n#VEC:' marker, which is drawn here as absolutely positioned blocks.
    @TestVisible
    private static String renderInk(String collected, Decimal wIn, Decimal hIn) {
        Integer m = collected.indexOf('\n#VEC:');
        if (m < 0) {
            return '<img src="' + collected + '" style="width:' + wIn + 'in;height:' + hIn + 'in;display:block;" alt="Signature"/>';
        }
        String vec = collected.substring(m + 6);
        try {
            List<String> head = vec.substringBefore('|').split(',');
            Integer gw = Integer.valueOf(head[0]);
            Integer gh = Integer.valueOf(head[1]);
            Decimal wPt = wIn * 72, hPt = hIn * 72;
            Decimal cw = wPt / gw, ch = hPt / gh;
            String body = vec.substringAfter('|');
            String out = '<div style="position:relative;display:block;width:' + wPt.setScale(1) + 'pt;height:' + hPt.setScale(1) + 'pt;">';
            if (String.isNotBlank(body)) {
                for (String row : body.split(';')) {
                    List<String> kv = row.split(':');
                    if (kv.size() < 2) continue;
                    Decimal top = (Decimal.valueOf(kv[0]) * ch).setScale(2);
                    for (String run : kv[1].split(',')) {
                        List<String> xs = run.split('-');
                        Integer x1 = Integer.valueOf(xs[0]);
                        Integer x2 = Integer.valueOf(xs[1]);
                        out += '<div style="position:absolute;background-color:#0f1d2e;left:' + (x1 * cw).setScale(2)
                            + 'pt;top:' + top + 'pt;width:' + ((x2 - x1 + 1) * cw + 0.2).setScale(2)
                            + 'pt;height:' + (ch + 0.2).setScale(2) + 'pt;"></div>';
                    }
                }
            }
            return out + '</div>';
        } catch (Exception e) {
            return '<img src="' + collected.substring(0, m) + '" style="width:' + wIn + 'in;height:' + hIn + 'in;display:block;" alt="Signature"/>';
        }
    }

    // Neutral (black/grey) so the certificate is never branded. Wording avoids guaranteeing legal
    // outcomes: it states what was captured and the laws the signing process is designed to meet.
    private static String buildCertificatePage(List<Weave_Signer__c> signers, Weave_Signature_Request__c req, String documentTitle) {
        String f = 'font-family:Arial,Helvetica,sans-serif;';
        String rows = '';
        Boolean anyInPerson = false;
        Boolean anyEmail    = false;
        for (Weave_Signer__c s : signers) {
            Boolean inPerson = s.Delivery_Method__c == DELIVERY_IN_PERSON;
            if (inPerson) anyInPerson = true; else anyEmail = true;
            String method = inPerson
                ? ('In Person' + (s.Hosted_By__r != null && String.isNotBlank(s.Hosted_By__r.Name)
                    ? ' (hosted by ' + esc(s.Hosted_By__r.Name) + ')' : ''))
                : 'Email';
            rows += '<tr>'
                + '<td style="padding:6pt;border:1px solid #bdbdbd;">' + esc(s.Name) + '</td>'
                + '<td style="padding:6pt;border:1px solid #bdbdbd;">' + esc(s.Email__c) + '</td>'
                + '<td style="padding:6pt;border:1px solid #bdbdbd;">' + esc(s.Role__c) + '</td>'
                + '<td style="padding:6pt;border:1px solid #bdbdbd;">' + method + '</td>'
                + '<td style="padding:6pt;border:1px solid #bdbdbd;">' + esc(s.Status__c) + '</td>'
                + '<td style="padding:6pt;border:1px solid #bdbdbd;">' + utc(s.Signed_At__c) + '</td>'
                + '<td style="padding:6pt;border:1px solid #bdbdbd;">' + (String.isNotBlank(s.IP_Address__c) ? esc(s.IP_Address__c) : '&mdash;') + '</td>'
                + '</tr>';
        }
        // Only claim what actually happened: email signers verified a PIN sent to them, in-person
        // signers signed on a device presented by the named host.
        String howSigned = '';
        if (anyEmail) {
            howSigned += 'Signers listed with method Email reviewed this document and applied an electronic signature after verifying a one-time PIN sent to their email address. ';
        }
        if (anyInPerson) {
            howSigned += 'Signers listed with method In Person reviewed this document and applied an electronic signature in the presence of the named host, on a device the host provided and accessed through that host\'s authenticated Salesforce session. ';
        }
        // Quote the disclosure in-person signers were actually shown, so the certificate records
        // what they consented to rather than only that they signed.
        String consentBlock = '';
        if (anyInPerson) {
            String consent = inPersonConsentFor(req);
            if (String.isNotBlank(consent)) {
                consentBlock = '<p style="' + f + 'font-size:8pt;color:#555555;margin-top:12pt;line-height:1.5;">'
                    + '<strong>Disclosure presented to in-person signers:</strong> ' + esc(consent) + '</p>';
            }
        }
        DateTime done = req.Completed_Date__c != null ? req.Completed_Date__c : DateTime.now();
        String th = 'padding:6pt;border:1px solid #333333;background-color:#e5e5e5;color:#111111;text-align:left;';
        return '<div style="page-break-before:always;padding:24pt 0;' + f + 'color:#111111;">'
            + '<h2 style="' + f + 'font-size:18pt;color:#111111;margin:0 0 4pt;border-bottom:2px solid #111111;padding-bottom:6pt;">Certificate of Completion</h2>'
            + '<p style="' + f + 'font-size:9pt;color:#555555;margin:6pt 0 14pt;">Electronic signature record</p>'
            + '<table style="width:100%;border-collapse:collapse;' + f + 'font-size:9pt;margin-bottom:14pt;">'
            + '<tr><td style="width:25%;padding:4pt 0;color:#555555;border:none;">Document</td><td style="padding:4pt 0;border:none;">' + esc(documentTitle) + '</td></tr>'
            + '<tr><td style="padding:4pt 0;color:#555555;border:none;">Request ID</td><td style="padding:4pt 0;border:none;">' + req.Id + '</td></tr>'
            + '<tr><td style="padding:4pt 0;color:#555555;border:none;">Completed</td><td style="padding:4pt 0;border:none;">' + utc(done) + '</td></tr>'
            + '</table>'
            + '<table style="width:100%;border-collapse:collapse;' + f + 'font-size:9pt;">'
            + '<thead><tr><th style="' + th + '">Name</th><th style="' + th + '">Email</th><th style="' + th + '">Role</th><th style="' + th + '">Method</th><th style="' + th + '">Status</th><th style="' + th + '">Signed (UTC)</th><th style="' + th + '">IP Address</th></tr></thead>'
            + '<tbody>' + rows + '</tbody></table>'
            + '<p style="' + f + 'font-size:8pt;color:#555555;margin-top:16pt;line-height:1.5;">' + howSigned
            + 'Electronic signatures are intended to be legally binding under the U.S. Electronic Signatures in Global and National Commerce Act (ESIGN Act) and applicable state enactments of the Uniform Electronic Transactions Act (UETA). '
            + 'This certificate is a record of the signing events and is not legal advice.</p>'
            + consentBlock
            + '</div>';
    }

    // Brand wording where the brand sets it, otherwise Weave's built-in ESIGN/UETA text.
    private static String inPersonConsentFor(Weave_Signature_Request__c req) {
        try {
            Id brandId = WeaveSignatureSystemAccess.brandIdForRequest(req);
            WeaveBuilderDTOs.WeaveBrandDTO b = WeaveSignatureSystemAccess.loadBrandForRender(brandId);
            if (b != null && String.isNotBlank(b.inPersonConsentText)) return b.inPersonConsentText.trim();
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN, 'Consent text lookup failed (non-blocking): ' + e.getMessage());
        }
        return WeaveBrandDefaults.IN_PERSON_CONSENT;
    }

    private static String utc(DateTime dt) {
        return dt == null ? '' : dt.formatGmt('yyyy-MM-dd HH:mm:ss') + ' UTC';
    }

    private static String wrapForSignedPdf(String htmlBody) {
        return '<!DOCTYPE html><html><head><meta charset="UTF-8"><title>Signed Document</title>'
            + '<style>@page{margin:0.75in;}body{font-family:Arial,Helvetica,sans-serif;font-size:11pt;color:#222;}'
            + 'table{border-collapse:collapse;width:100%;}td,th{padding:4px;border:1px solid #d1d5db;}'
            + 'img{max-width:100%;height:auto;}</style></head><body>'
            + (htmlBody != null ? htmlBody : '') + '</body></html>';
    }

    private static String esc(String s) { return s != null ? s.escapeHtml4() : ''; }
    private static String escAttr(String s) { return s != null ? s.replace('"', '&quot;') : ''; }
}
