@SuppressWarnings('PMD.IfStmtsMustUseBraces,PMD.IfElseStmtsMustUseBraces,PMD.CyclomaticComplexity,PMD.CognitiveComplexity,PMD.ApexDoc')
public with sharing class WeaveScheduledEmailService {
    private static final String EMAIL_REGEX = '^[A-Z0-9._%+-]+@[A-Z0-9.-]+\\.[A-Z]{2,}$';
    private static final Integer MIN_SCHEDULE_MINUTES = 5;

    public static Id scheduleEmail(GenericEmailSendRequest request, Datetime scheduledAt) {
        WeaveLicenseGate.assertAllowedForUI(WeaveLicenseGate.FEATURE_SCHEDULE);
        validateScheduleRequest(request, scheduledAt);

        Weave_Template_Config__c template = request.templateId == null ? null : loadTemplate(request.templateId);

        applyAuthoritativeContent(request, template);

        if (String.isBlank(request.subject)) throw new AuraHandledException('Email subject is required.');
        if (String.isBlank(request.htmlBody)) throw new AuraHandledException('Email body is required.');

        applyUnsubscribeBackstop(request, template);

        List<String> toAddresses = normalizeRecipients(request.toRecipients);
        List<String> ccAddresses = normalizeRecipients(request.ccRecipients);
        List<String> bccAddresses = normalizeRecipients(request.bccRecipients);
        if (toAddresses.isEmpty()) throw new AuraHandledException('At least one To recipient is required.');

        List<String> attachmentVersionIds = resolveAttachmentVersionIds(request.attachmentContentDocumentIds);

        String resolvedFromEmail = resolveFromEmail(template);
        String orgWideEmailAddressId = findOrgWideEmailAddressId(resolvedFromEmail);

        WeaveScheduledSendPayload payload = new WeaveScheduledSendPayload();
        payload.templateId = request.templateId;
        payload.recordId = request.recordId == null ? null : String.valueOf(request.recordId);
        payload.subject = request.subject.trim();
        payload.htmlBody = request.htmlBody;
        payload.toAddresses = toAddresses;
        payload.ccAddresses = ccAddresses;
        payload.bccAddresses = bccAddresses;
        payload.attachmentVersionIds = attachmentVersionIds;
        payload.orgWideEmailAddressId = orgWideEmailAddressId;
        payload.replyTo = template == null ? null
            : WeaveReplyToResolver.resolve(template.Reply_To__c, request.recordId, AccessLevel.USER_MODE);
        payload.storeHistory = template == null
            ? (request.storeHistory == true)
            : (template.Store_Email_History__c == true);
        payload.scheduledByUserId = UserInfo.getUserId();

        if (!Weave_Scheduled_Send__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).isCreateable()) {
            throw new AuraHandledException('You do not have permission to schedule email sends.');
        }

        Weave_Scheduled_Send__c scheduledSend = new Weave_Scheduled_Send__c();
        scheduledSend.Template__c = request.templateId;
        scheduledSend.Record_Id__c = payload.recordId;
        scheduledSend.Scheduled_At__c = scheduledAt;
        scheduledSend.Status__c = 'Pending';
        scheduledSend.Send_Type__c = 'Individual';
        scheduledSend.Job_Name__c = truncate('Scheduled: ' + request.subject, 255);
        scheduledSend.Send_Request_Payload__c = JSON.serialize(payload);

        insert as user scheduledSend;
        return scheduledSend.Id;
    }

    private static void validateScheduleRequest(GenericEmailSendRequest request, Datetime scheduledAt) {
        if (request == null) throw new AuraHandledException('Send request is required.');
        if (request.recordId == null) throw new AuraHandledException('Record Id is required.');
        if (scheduledAt == null) throw new AuraHandledException('Scheduled date/time is required.');
        if (scheduledAt <= System.now().addMinutes(MIN_SCHEDULE_MINUTES)) {
            throw new AuraHandledException(
                'Scheduled time must be at least ' + MIN_SCHEDULE_MINUTES + ' minutes from now.'
            );
        }
    }

    private static Weave_Template_Config__c loadTemplate(Id templateId) {
        List<Weave_Template_Config__c> templates = [
            SELECT Id, Name, Status__c, Store_Email_History__c, Allow_User_Edit_Before_Send__c,
                Default_From_Email__c, Reply_To__c, Parent_Object_API_Name__c,
                Brand__c, Brand__r.Org_Wide_Email_Address__c,
                Brand__r.Unsubscribe_URL__c, Brand__r.Unsubscribe_Label__c
            FROM Weave_Template_Config__c
            WHERE Id = :templateId WITH USER_MODE LIMIT 1
        ];
        if (templates.isEmpty()) throw new AuraHandledException('Template not found.');
        if (templates[0].Status__c != 'Active') throw new AuraHandledException('Template is not active.');
        return templates[0];
    }

    private static void applyAuthoritativeContent(GenericEmailSendRequest request, Weave_Template_Config__c template) {
        if (template == null || template.Allow_User_Edit_Before_Send__c == true) return;
        WeaveEmailTemplateRenderer.RenderedEmailDTO rendered =
            WeaveEmailTemplateRenderer.renderEmail(template.Id, request.recordId);
        request.subject = rendered.subject;
        request.htmlBody = rendered.htmlBody;
    }

    private static void applyUnsubscribeBackstop(GenericEmailSendRequest request, Weave_Template_Config__c template) {
        if (template?.Brand__c == null) return;
        String unsubUrl = template.Brand__r?.Unsubscribe_URL__c;
        if (String.isBlank(unsubUrl)) return;
        if (request.htmlBody != null && request.htmlBody.contains(unsubUrl)) return;
        String label = String.isBlank(template.Brand__r?.Unsubscribe_Label__c)
            ? 'Unsubscribe'
            : template.Brand__r.Unsubscribe_Label__c;
        request.htmlBody = (request.htmlBody ?? '')
            + '<p style="font-size:11px;color:#666;text-align:center;">To unsubscribe, <a href="'
            + unsubUrl + '">' + label + '</a>.</p>';
    }

    private static String resolveFromEmail(Weave_Template_Config__c template) {
        if (template == null) return null;
        if (String.isNotBlank(template.Default_From_Email__c)) return template.Default_From_Email__c;
        return template.Brand__c != null ? template.Brand__r.Org_Wide_Email_Address__c : null;
    }

    private static String findOrgWideEmailAddressId(String fromEmail) {
        if (String.isBlank(fromEmail)) return null;
        List<OrgWideEmailAddress> addrs = [
            SELECT Id FROM OrgWideEmailAddress WHERE Address = :fromEmail.trim() WITH USER_MODE LIMIT 1
        ];
        return addrs.isEmpty() ? null : String.valueOf(addrs[0].Id);
    }

    private static List<String> normalizeRecipients(List<RecipientInputDTO> recipients) {
        List<String> addresses = new List<String>();
        Set<String> seen = new Set<String>();
        if (recipients == null) return addresses;
        for (RecipientInputDTO r : recipients) {
            if (r == null || String.isBlank(r.email)) continue;
            String email = r.email.trim();
            if (!Pattern.matches(EMAIL_REGEX, email.toUpperCase())) {
                throw new AuraHandledException('Invalid email address: ' + email);
            }
            String key = email.toLowerCase();
            if (!seen.contains(key)) {
                addresses.add(email);
                seen.add(key);
            }
        }
        return addresses;
    }

    private static List<String> resolveAttachmentVersionIds(List<Id> contentDocumentIds) {
        List<String> versionIds = new List<String>();
        if (contentDocumentIds == null || contentDocumentIds.isEmpty()) return versionIds;
        Set<Id> uniqueIds = new Set<Id>(contentDocumentIds);
        uniqueIds.remove(null);
        if (uniqueIds.isEmpty()) return versionIds;
        Set<Id> seen = new Set<Id>();
        for (ContentVersion cv : [
            SELECT Id FROM ContentVersion
            WHERE ContentDocumentId IN :uniqueIds AND IsLatest = true WITH USER_MODE
        ]) {
            if (!seen.contains(cv.Id)) {
                versionIds.add(String.valueOf(cv.Id));
                seen.add(cv.Id);
            }
        }
        return versionIds;
    }

    private static String truncate(String value, Integer maxLength) {
        if (value == null || value.length() <= maxLength) return value;
        return value.substring(0, maxLength);
    }

    // ─── Record-page list + cancel (runtime; Weave_User) ─────────────────────

    /** A one-off send can be cancelled while Pending; a recurring send any time until cancelled/failed. */
    public static Boolean canCancel(String status, String sendType) {
        if (status == 'Pending') return true;
        return sendType == 'Recurring' && status != 'Cancelled' && status != 'Failed';
    }

    /**
     * Scheduled sends for one record, newest first. USER_MODE: Weave_User sees only the sends
     * they scheduled; users with View All see everyone's.
     */
    public static List<Map<String, Object>> getScheduledSendRows(String recordId) {
        List<Map<String, Object>> rows = new List<Map<String, Object>>();
        if (String.isBlank(recordId)) return rows;
        for (Weave_Scheduled_Send__c s : [
            SELECT Id, Name, Status__c, Send_Type__c, Scheduled_At__c, Job_Name__c,
                   Send_Request_Payload__c, Error_Detail__c, Template__c, Template__r.Name,
                   CreatedBy.Name, LastModifiedDate
            FROM Weave_Scheduled_Send__c
            WHERE Record_Id__c = :recordId
            WITH USER_MODE ORDER BY Scheduled_At__c DESC NULLS LAST LIMIT 50
        ]) {
            String subject = null;
            String recipients = null;
            try {
                if (String.isNotBlank(s.Send_Request_Payload__c)) {
                    WeaveScheduledSendPayload p = (WeaveScheduledSendPayload) JSON.deserialize(
                        s.Send_Request_Payload__c, WeaveScheduledSendPayload.class);
                    subject = p.subject;
                    if (p.toAddresses != null) recipients = String.join(p.toAddresses, ', ');
                }
            } catch (Exception e) {
                subject = null; // recurring payloads use a different shape; fall back to the job name
            }
            if (String.isBlank(subject) && String.isNotBlank(s.Job_Name__c)) {
                subject = s.Job_Name__c.removeStart('Scheduled: ');
            }
            Map<String, Object> row = new Map<String, Object>();
            row.put('id',           s.Id);
            row.put('name',         s.Name);
            row.put('subject',      subject);
            row.put('recipients',   recipients);
            row.put('status',       s.Status__c);
            row.put('sendType',     s.Send_Type__c);
            row.put('scheduledAt',  s.Scheduled_At__c);
            row.put('templateId',   s.Template__c);
            row.put('templateName', s.Template__r?.Name);
            row.put('scheduledBy',  s.CreatedBy?.Name);
            row.put('canceledDate', s.Status__c == 'Cancelled' ? s.LastModifiedDate : null);
            row.put('errorDetail',  s.Error_Detail__c);
            row.put('canCancel',    canCancel(s.Status__c, s.Send_Type__c));
            rows.add(row);
        }
        return rows;
    }

    /** Cancels a scheduled send the user can edit. The jobs skip Cancelled rows, so aborting the cron is best-effort. */
    public static void cancelScheduledSend(Id scheduledSendId) {
        if (scheduledSendId == null) throw new AuraHandledException('Scheduled send ID is required.');
        List<Weave_Scheduled_Send__c> rows = [
            SELECT Id, Job_Name__c, Status__c, Send_Type__c FROM Weave_Scheduled_Send__c
            WHERE Id = :scheduledSendId WITH USER_MODE LIMIT 1
        ];
        if (rows.isEmpty()) throw new AuraHandledException('Scheduled send not found.');
        Weave_Scheduled_Send__c rec = rows[0];
        if (!canCancel(rec.Status__c, rec.Send_Type__c)) {
            throw new AuraHandledException('This send is ' + String.valueOf(rec.Status__c).toLowerCase() + ' and can no longer be cancelled.');
        }
        update as user new Weave_Scheduled_Send__c(Id = rec.Id, Status__c = 'Cancelled');
        if (String.isNotBlank(rec.Job_Name__c)) {
            try {
                for (CronTrigger ct : [SELECT Id FROM CronTrigger WHERE CronJobDetail.Name = :rec.Job_Name__c LIMIT 1]) {
                    System.abortJob(ct.Id);
                }
            } catch (Exception e) {
                System.debug(LoggingLevel.WARN, 'Cron abort skipped (job will no-op on Cancelled): ' + e.getMessage());
            }
        }
    }
}
