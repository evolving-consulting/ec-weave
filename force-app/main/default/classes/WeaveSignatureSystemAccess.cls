/**
 * System-mode reads for the e-signature flow paths that run as the Site guest user
 * (WeaveSignaturePage → controller → sequential advance / PIN email).
 *
 * The guest user has no FLS, no sharing and no manage-templates permission on Weave
 * config objects, so USER_MODE queries there either throw or return nothing. Access on
 * these paths is authorized by the signed token (signer Id + PIN) checked in
 * WeaveSignatureController / WeaveSignatureService.validateAndOpenPin, not by the
 * running user. Keep this class read-only and narrowly scoped: only the fields the
 * signing page and the signature emails render.
 */
@SuppressWarnings('PMD.ApexCRUDViolation,PMD.ApexDoc')
public without sharing class WeaveSignatureSystemAccess {

    // ─── Signature request / signers ─────────────────────────────────────────

    public static Weave_Signature_Request__c getRequest(Id requestId) {
        List<Weave_Signature_Request__c> rows = [
            SELECT Id, Status__c, Signing_Mode__c, Template_Id__c, Brand__c, Source_Record_Id__c
            FROM Weave_Signature_Request__c WHERE Id = :requestId WITH SYSTEM_MODE LIMIT 1
        ];
        return rows.isEmpty() ? null : rows[0];
    }

    public static Weave_Signer__c nextPendingSigner(Id requestId) {
        List<Weave_Signer__c> rows = [
            SELECT Id, Name, Email__c, Role__c, Sign_Order__c, Status__c, Delivery_Method__c
            FROM Weave_Signer__c
            WHERE Signature_Request__c = :requestId AND Status__c = 'Pending'
            WITH SYSTEM_MODE ORDER BY Sign_Order__c ASC NULLS LAST LIMIT 1
        ];
        return rows.isEmpty() ? null : rows[0];
    }

    /**
     * Lowest-order signer who still has something to do — Pending, Sent or Opened. Unlike
     * nextPendingSigner this includes signers already handed their link, which is what sequential
     * turn-taking has to compare against (an In Person signer sits at Sent while awaiting the host).
     */
    public static Weave_Signer__c nextActionableSigner(Id requestId) {
        List<Weave_Signer__c> rows = [
            SELECT Id, Name, Email__c, Role__c, Sign_Order__c, Status__c, Delivery_Method__c
            FROM Weave_Signer__c
            WHERE Signature_Request__c = :requestId AND Status__c IN ('Pending', 'Sent', 'Opened')
            WITH SYSTEM_MODE ORDER BY Sign_Order__c ASC NULLS LAST LIMIT 1
        ];
        return rows.isEmpty() ? null : rows[0];
    }

    public static Weave_Template_Config__c getTemplateBrandAndName(Id templateId) {
        if (templateId == null) return null;
        List<Weave_Template_Config__c> rows = [
            SELECT Id, Name, Brand__c FROM Weave_Template_Config__c
            WHERE Id = :templateId WITH SYSTEM_MODE LIMIT 1
        ];
        return rows.isEmpty() ? null : rows[0];
    }

    // ─── Signature config ────────────────────────────────────────────────────

    public static Id getDefaultBrandId() {
        List<Weave_Signature_Config__c> rows = [
            SELECT Default_Brand__c FROM Weave_Signature_Config__c WITH SYSTEM_MODE LIMIT 1
        ];
        return rows.isEmpty() ? null : rows[0].Default_Brand__c;
    }

    /**
     * Decision tree: document brand, then Signature Settings default brand, else null
     * (callers fall back to the built-in Weave defaults). Inactive/missing brands are skipped.
     */
    public static Id resolveBrandId(Id templateBrandId) {
        if (isActiveBrand(templateBrandId)) return templateBrandId;
        Id defaultId = getDefaultBrandId();
        return isActiveBrand(defaultId) ? defaultId : null;
    }

    private static Boolean isActiveBrand(Id brandId) {
        if (brandId == null) return false;
        List<Weave_Brand__c> rows = [
            SELECT Id FROM Weave_Brand__c
            WHERE Id = :brandId AND Status__c != 'Inactive' WITH SYSTEM_MODE LIMIT 1
        ];
        return !rows.isEmpty();
    }

    /** Brand for an existing request: the one stored at creation, else re-resolved from the template. */
    public static Id brandIdForRequest(Weave_Signature_Request__c req) {
        if (req == null) return null;
        if (req.Brand__c != null) return req.Brand__c;
        Weave_Template_Config__c tpl = getTemplateBrandAndName(req.Template_Id__c);
        return resolveBrandId(tpl != null ? tpl.Brand__c : null);
    }

    public static String getSigningSiteUrl() {
        List<Weave_Signature_Config__c> rows = [
            SELECT Signature_Site_URL__c FROM Weave_Signature_Config__c
            WHERE Signature_Site_URL__c != null WITH SYSTEM_MODE LIMIT 1
        ];
        return rows.isEmpty() ? null : rows[0].Signature_Site_URL__c;
    }

    // ─── Sender (From + Reply-To) for signature emails ───────────────────────

    public class SenderInfo {
        public Id orgWideId;
        public String replyTo;
    }

    // Parallel requests send one email per signer; cache per request for the transaction.
    private static Map<Id, SenderInfo> senderCache = new Map<Id, SenderInfo>();

    /** Apply the resolved From / Reply-To to a message. */
    public static final String SEND_AS_RUNNING_USER = 'Running User';
    public static final String SEND_AS_BRAND_DEFAULT = 'Brand Default';

    public static void applySender(Messaging.SingleEmailMessage m, SenderInfo s) {
        applySender(m, s, true);
    }

    /**
     * useOrgWide=false sends From the running user (first email of a "Running User" request,
     * sent in the creator's own transaction); Reply-To still applies.
     */
    public static void applySender(Messaging.SingleEmailMessage m, SenderInfo s, Boolean useOrgWide) {
        if (m == null || s == null) return;
        if (useOrgWide == true && s.orgWideId != null) m.setOrgWideEmailAddressId(s.orgWideId);
        if (String.isNotBlank(s.replyTo)) m.setReplyTo(s.replyTo);
    }

    public static SenderInfo senderForRequest(Weave_Signature_Request__c req) {
        if (req == null) return new SenderInfo();
        if (req.Id != null && senderCache.containsKey(req.Id)) return senderCache.get(req.Id);
        SenderInfo s = sendersForRequests(new List<Weave_Signature_Request__c>{ req }).get(req.Id);
        return s != null ? s : new SenderInfo();
    }

    /**
     * From: the request's brand Org-Wide Email Address (same document brand → default brand
     * tree as colors), else Signature Settings › Send Emails From.
     * Reply-To: the document template's Reply_To__c (literal or {{Parent.X}} tag resolved on
     * the source record), else Signature Settings › Reply-To. Fixed query count per call.
     */
    public static Map<Id, SenderInfo> sendersForRequests(List<Weave_Signature_Request__c> reqs) {
        Map<Id, SenderInfo> out = new Map<Id, SenderInfo>();
        if (reqs == null || reqs.isEmpty()) return out;

        // Fill in fields the caller may not have queried.
        Set<Id> reqIds = new Set<Id>();
        for (Weave_Signature_Request__c r : reqs) if (r.Id != null) reqIds.add(r.Id);
        Map<Id, Weave_Signature_Request__c> full = new Map<Id, Weave_Signature_Request__c>([
            SELECT Id, Template_Id__c, Brand__c, Source_Record_Id__c, Send_As__c, CreatedBy.Email
            FROM Weave_Signature_Request__c WHERE Id IN :reqIds WITH SYSTEM_MODE
        ]);

        Map<Id, Id> reqToBrand = new Map<Id, Id>();
        Set<Id> templateIds = new Set<Id>();
        for (Weave_Signature_Request__c r : reqs) {
            Weave_Signature_Request__c f = full.containsKey(r.Id) ? full.get(r.Id) : r;
            reqToBrand.put(r.Id, brandIdForRequest(f));
            if (f.Template_Id__c != null) templateIds.add(f.Template_Id__c);
        }

        Set<Id> brandIds = new Set<Id>(reqToBrand.values());
        Map<Id, Weave_Brand__c> brands = new Map<Id, Weave_Brand__c>([
            SELECT Id, Org_Wide_Email_Address__c FROM Weave_Brand__c
            WHERE Id IN :brandIds WITH SYSTEM_MODE
        ]);
        Map<Id, Weave_Template_Config__c> templates = new Map<Id, Weave_Template_Config__c>([
            SELECT Id, Reply_To__c FROM Weave_Template_Config__c WHERE Id IN :templateIds WITH SYSTEM_MODE
        ]);
        List<Weave_Signature_Config__c> cfg = [
            SELECT Default_From_Email__c, Default_Reply_To_Email__c FROM Weave_Signature_Config__c WITH SYSTEM_MODE LIMIT 1
        ];
        String cfgFrom    = cfg.isEmpty() ? null : cfg[0].Default_From_Email__c;
        String cfgReplyTo = cfg.isEmpty() ? null : cfg[0].Default_Reply_To_Email__c;

        Map<Id, String> reqToFrom = new Map<Id, String>();
        Set<String> addresses = new Set<String>();
        for (Weave_Signature_Request__c r : reqs) {
            Weave_Brand__c b = brands.get(reqToBrand.get(r.Id));
            String addr = b != null && String.isNotBlank(b.Org_Wide_Email_Address__c)
                ? b.Org_Wide_Email_Address__c : cfgFrom;
            if (String.isNotBlank(addr)) {
                addr = addr.trim().toLowerCase();
                reqToFrom.put(r.Id, addr);
                addresses.add(addr);
            }
        }
        Map<String, Id> oweByAddress = new Map<String, Id>();
        if (!addresses.isEmpty()) {
            for (OrgWideEmailAddress owe : [
                SELECT Id, Address FROM OrgWideEmailAddress WHERE Address IN :addresses WITH SYSTEM_MODE
            ]) oweByAddress.put(owe.Address.toLowerCase(), owe.Id);
        }

        // Reply-To: group tagged templates by tag so each distinct tag+object is one query.
        Map<Id, String> reqToReplyTo = new Map<Id, String>();
        Map<String, Set<Id>> recordsByTag = new Map<String, Set<Id>>();
        Map<Id, Id> reqToRecord = new Map<Id, Id>();
        for (Weave_Signature_Request__c r : reqs) {
            Weave_Signature_Request__c f = full.containsKey(r.Id) ? full.get(r.Id) : r;
            Weave_Template_Config__c t = templates.get(f.Template_Id__c);
            String rt = t != null ? t.Reply_To__c : null;
            if (String.isBlank(rt)) continue;
            if (!WeaveReplyToResolver.isTag(rt)) {
                reqToReplyTo.put(r.Id, WeaveReplyToResolver.isValidEmail(rt) ? rt.trim() : null);
                continue;
            }
            Id recId = toId(f.Source_Record_Id__c);
            if (recId == null) continue;
            reqToRecord.put(r.Id, recId);
            String key = rt.trim() + '|' + recId.getSObjectType();
            if (!recordsByTag.containsKey(key)) recordsByTag.put(key, new Set<Id>());
            recordsByTag.get(key).add(recId);
        }
        Map<String, String> resolvedByTagRecord = new Map<String, String>();
        for (String key : recordsByTag.keySet()) {
            String tag = key.substringBeforeLast('|');
            Map<Id, String> vals = WeaveReplyToResolver.resolveMany(tag, recordsByTag.get(key), AccessLevel.SYSTEM_MODE);
            for (Id recId : vals.keySet()) resolvedByTagRecord.put(tag + '|' + recId, vals.get(recId));
        }
        for (Id reqId : reqToRecord.keySet()) {
            Weave_Signature_Request__c f = full.containsKey(reqId) ? full.get(reqId) : null;
            Weave_Template_Config__c t = f != null ? templates.get(f.Template_Id__c) : null;
            if (t == null) continue;
            reqToReplyTo.put(reqId, resolvedByTagRecord.get(t.Reply_To__c.trim() + '|' + reqToRecord.get(reqId)));
        }

        for (Weave_Signature_Request__c r : reqs) {
            SenderInfo s = new SenderInfo();
            String fromAddr = reqToFrom.get(r.Id);
            s.orgWideId = fromAddr != null ? oweByAddress.get(fromAddr) : null;
            // Reply-To: template → (Running User requests) the person who sent it → Signature Settings.
            Weave_Signature_Request__c f = full.containsKey(r.Id) ? full.get(r.Id) : r;
            String fallback = f.Send_As__c == SEND_AS_RUNNING_USER && f.CreatedBy != null
                ? f.CreatedBy.Email : cfgReplyTo;
            String rt = reqToReplyTo.get(r.Id);
            s.replyTo = String.isNotBlank(rt) ? rt
                : (WeaveReplyToResolver.isValidEmail(fallback) ? fallback.trim() : null);
            out.put(r.Id, s);
            if (r.Id != null) senderCache.put(r.Id, s);
        }
        return out;
    }

    private static Id toId(String value) {
        if (String.isBlank(value)) return null;
        try { return Id.valueOf(value); } catch (Exception e) { return null; }
    }

    // ─── Brand (render-only subset; no manage-templates check) ───────────────

    public static WeaveBuilderDTOs.WeaveBrandDTO loadBrandForRender(Id brandId) {
        if (brandId == null) return null;
        List<Weave_Brand__c> rows = [
            SELECT Id, Name, Display_Name__c, Primary_Color__c, Secondary_Color__c,
                   Logo_URL__c, Header_HTML__c, Footer_HTML__c, Return_URL__c,
                   Physical_Address__c, Contact_Email__c, Contact_Phone__c,
                   In_Person_Consent_Text__c
            FROM Weave_Brand__c WHERE Id = :brandId WITH SYSTEM_MODE LIMIT 1
        ];
        if (rows.isEmpty()) return null;
        Weave_Brand__c b = rows[0];
        WeaveBuilderDTOs.WeaveBrandDTO dto = new WeaveBuilderDTOs.WeaveBrandDTO();
        dto.id             = b.Id;
        dto.name           = b.Name;
        dto.displayName    = b.Display_Name__c;
        dto.primaryColor   = b.Primary_Color__c;
        dto.secondaryColor = b.Secondary_Color__c;
        dto.logoUrl        = b.Logo_URL__c;
        dto.headerHtml     = b.Header_HTML__c;
        dto.footerHtml     = b.Footer_HTML__c;
        dto.returnUrl      = b.Return_URL__c;
        dto.inPersonConsentText = b.In_Person_Consent_Text__c;
        dto.physicalAddress = b.Physical_Address__c;
        dto.contactEmail   = b.Contact_Email__c;
        dto.contactPhone   = b.Contact_Phone__c;
        return dto;
    }

    // ─── Signature email templates ───────────────────────────────────────────

    public static List<Weave_Signature_Email_Template__c> queryEmailTemplates(Id brandId) {
        return brandId != null
            ? [SELECT Id, Name, Brand__c, Email_Type__c, Subject__c, Body__c,
                      Brand_Color_Override__c, Logo_URL_Override__c, Logo_Height_Px__c,
                      Footer_Text_Override__c, Is_Active__c
               FROM Weave_Signature_Email_Template__c
               WHERE Brand__c = :brandId WITH SYSTEM_MODE]
            : [SELECT Id, Name, Brand__c, Email_Type__c, Subject__c, Body__c,
                      Brand_Color_Override__c, Logo_URL_Override__c, Logo_Height_Px__c,
                      Footer_Text_Override__c, Is_Active__c
               FROM Weave_Signature_Email_Template__c
               WHERE Brand__c = null WITH SYSTEM_MODE];
    }
}
