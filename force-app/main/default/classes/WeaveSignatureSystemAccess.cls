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
            SELECT Id, Status__c, Signing_Mode__c, Template_Id__c
            FROM Weave_Signature_Request__c WHERE Id = :requestId WITH SYSTEM_MODE LIMIT 1
        ];
        return rows.isEmpty() ? null : rows[0];
    }

    public static Weave_Signer__c nextPendingSigner(Id requestId) {
        List<Weave_Signer__c> rows = [
            SELECT Id, Name, Email__c, Role__c, Sign_Order__c, Status__c
            FROM Weave_Signer__c
            WHERE Signature_Request__c = :requestId AND Status__c = 'Pending'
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

    public static String getSigningSiteUrl() {
        List<Weave_Signature_Config__c> rows = [
            SELECT Signature_Site_URL__c FROM Weave_Signature_Config__c
            WHERE Signature_Site_URL__c != null WITH SYSTEM_MODE LIMIT 1
        ];
        return rows.isEmpty() ? null : rows[0].Signature_Site_URL__c;
    }

    // ─── Brand (render-only subset; no manage-templates check) ───────────────

    public static WeaveBuilderDTOs.WeaveBrandDTO loadBrandForRender(Id brandId) {
        if (brandId == null) return null;
        List<Weave_Brand__c> rows = [
            SELECT Id, Name, Display_Name__c, Primary_Color__c, Secondary_Color__c,
                   Logo_URL__c, Header_HTML__c, Footer_HTML__c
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
