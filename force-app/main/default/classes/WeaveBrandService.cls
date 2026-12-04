@SuppressWarnings('PMD.IfStmtsMustUseBraces,PMD.IfElseStmtsMustUseBraces,PMD.CyclomaticComplexity,PMD.CognitiveComplexity,PMD.ApexDoc,PMD.AvoidNonRestrictiveQueries,PMD.NcssMethodCount,PMD.NcssTypeCount,PMD.NcssConstructorCount')
public with sharing class WeaveBrandService {

    private static final String COLOR_REGEX = '^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6})$';
    private static final String EMAIL_REGEX = '^[A-Z0-9._%+-]+@[A-Z0-9.-]+\\.[A-Z]{2,}$';
    private static final Set<String> IMAGE_TYPES = new Set<String>{ 'png', 'jpg', 'jpeg', 'gif', 'svg', 'webp', 'bmp' };

    // ── Public read methods ───────────────────────────────────────────────────

    public static List<WeaveBuilderDTOs.WeaveBrandSummaryDTO> getBrands() {
        WeaveTemplateSecurityService.assertCanManageTemplates();
        List<WeaveBuilderDTOs.WeaveBrandSummaryDTO> results = new List<WeaveBuilderDTOs.WeaveBrandSummaryDTO>();
        for (Weave_Brand__c brand : [
            SELECT Id, Name, API_Name__c, Display_Name__c, Status__c,
                Primary_Color__c, Secondary_Color__c, Logo_URL__c,
                Org_Wide_Email_Address__c, Description__c, LastModifiedDate
            FROM Weave_Brand__c
            WITH USER_MODE
            ORDER BY Name ASC
            LIMIT 2000
        ]) {
            results.add(toSummaryDto(brand));
        }
        return results;
    }

    public static WeaveBuilderDTOs.WeaveBrandDTO loadBrand(Id brandId) {
        WeaveTemplateSecurityService.assertCanManageTemplates();
        if (brandId == null) return new WeaveBuilderDTOs.WeaveBrandDTO();
        List<Weave_Brand__c> brands = [
            SELECT Id, Name, API_Name__c, Display_Name__c, Status__c,
                Primary_Color__c, Secondary_Color__c,
                Logo_Content_Document_Id__c, Logo_URL__c,
                Org_Wide_Email_Address__c, Physical_Address__c,
                Unsubscribe_URL__c, Unsubscribe_Label__c,
                Header_HTML__c, Header_Editor_Mode__c,
                Footer_HTML__c, Footer_Editor_Mode__c,
                Description__c, Contact_Email__c, Contact_Phone__c, Return_URL__c,
                In_Person_Consent_Text__c,
                Page_Number_Enabled__c, Page_Number_Format__c, Page_Number_Position__c,
                Header_Height_In__c, Footer_Height_In__c,
                Header_Flush_To_Edge__c, Footer_Flush_To_Edge__c,
                Page_Margin_Left_In__c, Page_Margin_Right_In__c
            FROM Weave_Brand__c
            WHERE Id = :brandId
            WITH USER_MODE
            LIMIT 1
        ];
        if (brands.isEmpty()) throw new AuraHandledException('Brand not found.');
        return toDto(brands[0]);
    }

    public static WeaveBuilderDTOs.WeaveBrandDTO saveBrand(WeaveBuilderDTOs.WeaveBrandDTO dto) {
        WeaveTemplateSecurityService.assertCanManageTemplates();
        if (dto == null) throw new AuraHandledException('Brand data is required.');
        if (String.isBlank(dto.name)) throw new AuraHandledException('Brand name is required.');

        if (String.isNotBlank(dto.primaryColor) && !Pattern.matches(COLOR_REGEX, dto.primaryColor)) {
            throw new AuraHandledException('Primary color must be a valid hex color (e.g. #2261D5).');
        }
        if (String.isNotBlank(dto.secondaryColor) && !Pattern.matches(COLOR_REGEX, dto.secondaryColor)) {
            throw new AuraHandledException('Secondary color must be a valid hex color (e.g. #5948F1).');
        }
        if (String.isNotBlank(dto.orgWideEmailAddress) &&
            !Pattern.matches(EMAIL_REGEX, dto.orgWideEmailAddress.toUpperCase())) {
            throw new AuraHandledException('Org Wide Email Address is not a valid email format.');
        }
        if (String.isNotBlank(dto.headerHtml)) {
            DceHtmlPolicy.assertSafeTemplateHtml(dto.headerHtml, 'Brand Header');
        }
        if (String.isNotBlank(dto.footerHtml)) {
            DceHtmlPolicy.assertSafeTemplateHtml(dto.footerHtml, 'Brand Footer');
        }

        if (String.isNotBlank(dto.returnUrl) && !dto.returnUrl.trim().toLowerCase().startsWith('https://')) {
            throw new AuraHandledException('Return URL must start with https://');
        }

        String apiName = dto.id == null ? generateBrandApiName(dto.name) : dto.apiName;

        Weave_Brand__c brand = new Weave_Brand__c(
            Id = dto.id,
            Name = dto.name,
            API_Name__c = apiName,
            Display_Name__c = dto.displayName,
            Status__c = String.isBlank(dto.status) ? 'Active' : dto.status,
            Primary_Color__c = dto.primaryColor,
            Secondary_Color__c = dto.secondaryColor,
            Logo_Content_Document_Id__c = dto.logoContentDocumentId,
            Logo_URL__c = dto.logoUrl,
            Org_Wide_Email_Address__c = dto.orgWideEmailAddress,
            Physical_Address__c = dto.physicalAddress,
            Unsubscribe_URL__c = dto.unsubscribeUrl,
            Unsubscribe_Label__c = String.isBlank(dto.unsubscribeLabel) ? 'Unsubscribe' : dto.unsubscribeLabel,
            Header_HTML__c = dto.headerHtml,
            Header_Editor_Mode__c = String.isBlank(dto.headerEditorMode) ? 'Visual' : dto.headerEditorMode,
            Footer_HTML__c = dto.footerHtml,
            Footer_Editor_Mode__c = String.isBlank(dto.footerEditorMode) ? 'Visual' : dto.footerEditorMode,
            Description__c = dto.description,
            Contact_Email__c = dto.contactEmail,
            Contact_Phone__c = dto.contactPhone,
            Return_URL__c = String.isBlank(dto.returnUrl) ? null : dto.returnUrl.trim(),
            In_Person_Consent_Text__c = String.isBlank(dto.inPersonConsentText) ? null : dto.inPersonConsentText.trim(),
            Page_Number_Enabled__c = dto.pageNumberEnabled == true,
            Page_Number_Format__c = String.isBlank(dto.pageNumberFormat)
                ? 'Page {{Page.Number}} of {{Page.Count}}'
                : dto.pageNumberFormat,
            Page_Number_Position__c = String.isBlank(dto.pageNumberPosition) ? 'Center' : dto.pageNumberPosition,
            // Blank means "use the built-in reservation" — a stored zero or negative would
            // reserve no page margin at all and let body text run under the header.
            Header_Height_In__c = (dto.headerHeightIn != null && dto.headerHeightIn > 0) ? dto.headerHeightIn : null,
            Footer_Height_In__c = (dto.footerHeightIn != null && dto.footerHeightIn > 0) ? dto.footerHeightIn : null,
            Header_Flush_To_Edge__c = dto.headerFlushToEdge != false,
            Footer_Flush_To_Edge__c = dto.footerFlushToEdge != false,
            Page_Margin_Left_In__c = (dto.pageMarginLeftIn != null && dto.pageMarginLeftIn > 0) ? dto.pageMarginLeftIn : null,
            Page_Margin_Right_In__c = (dto.pageMarginRightIn != null && dto.pageMarginRightIn > 0) ? dto.pageMarginRightIn : null
        );
        upsert as user brand;
        return loadBrand(brand.Id);
    }

    public static void deleteBrand(Id brandId) {
        WeaveTemplateSecurityService.assertCanManageTemplates();
        if (brandId == null) return;
        List<Weave_Brand__c> records = [
            SELECT Id FROM Weave_Brand__c WHERE Id = :brandId WITH USER_MODE LIMIT 1
        ];
        if (!records.isEmpty()) {
            delete as user records;
        }
    }

    // ── Conditional brand resolution (Weave_Template_Brand_Rule__c) ──────────

    /**
     * The brand to use for one record being rendered: the first Weave_Template_Brand_Rule__c
     * (ordered by Display_Order__c) whose Condition__c evaluates true against parentRecord, or
     * the template's configured default brand when no rule matches (or none exist). This is the
     * single place brand resolution happens — WeaveEmailTemplateRenderer's email and canvas
     * paths, and WeavePdfService (via the resolved brand id on RenderedEmailDTO), all go through
     * it, so the same record always resolves to the same brand everywhere.
     */
    public static Id resolveBrandForRecord(Id templateId, SObject parentRecord) {
        return resolveBrandForRecord(templateId, resolveDefaultBrandId(templateId), parentRecord);
    }

    /** Same, when the caller already has the template's configured default brand in hand. */
    public static Id resolveBrandForRecord(Id templateId, Id defaultBrandId, SObject parentRecord) {
        if (templateId == null || parentRecord == null) return defaultBrandId;
        List<Weave_Template_Brand_Rule__c> rules;
        try {
            rules = [
                SELECT Brand__c, Condition__c
                FROM Weave_Template_Brand_Rule__c
                WHERE Weave_Template_Config__c = :templateId
                WITH USER_MODE
                ORDER BY Display_Order__c ASC NULLS LAST
            ];
        } catch (Exception e) {
            // Weave_Template_Brand_Rule__c not yet deployed to this org — behave exactly as
            // before Brand Rules existed.
            return defaultBrandId;
        }
        if (rules.isEmpty()) return defaultBrandId;
        GenericMergeFieldResolver.MergeContext ctx = new GenericMergeFieldResolver.MergeContext();
        ctx.parentRecord = parentRecord;
        for (Weave_Template_Brand_Rule__c rule : rules) {
            if (String.isBlank(rule.Condition__c) || rule.Brand__c == null) continue;
            try {
                if (GenericMergeFieldResolver.evaluateCondition(rule.Condition__c.trim(), ctx)) {
                    return rule.Brand__c;
                }
            } catch (Exception ignored) {
                // A malformed condition is skipped, not fatal — later rules (and the default) still apply.
            }
        }
        return defaultBrandId;
    }

    private static Id resolveDefaultBrandId(Id templateId) {
        if (templateId == null) return null;
        try {
            List<Weave_Template_Config__c> rows = [
                SELECT Brand__c FROM Weave_Template_Config__c WHERE Id = :templateId WITH USER_MODE LIMIT 1
            ];
            return rows.isEmpty() ? null : rows[0].Brand__c;
        } catch (Exception e) {
            return null;
        }
    }

    // ── Brand Rule CRUD (Weave_Template_Brand_Rule__c) ────────────────────────

    public static List<WeaveBuilderDTOs.WeaveBrandRuleDTO> getBrandRules(Id templateId) {
        WeaveTemplateSecurityService.assertCanManageTemplates();
        List<WeaveBuilderDTOs.WeaveBrandRuleDTO> results = new List<WeaveBuilderDTOs.WeaveBrandRuleDTO>();
        if (templateId == null) return results;
        for (Weave_Template_Brand_Rule__c rule : [
            SELECT Id, Brand__c, Brand__r.Name, Condition__c, Display_Order__c, Description__c
            FROM Weave_Template_Brand_Rule__c
            WHERE Weave_Template_Config__c = :templateId
            WITH USER_MODE
            ORDER BY Display_Order__c ASC NULLS LAST
        ]) {
            WeaveBuilderDTOs.WeaveBrandRuleDTO dto = new WeaveBuilderDTOs.WeaveBrandRuleDTO();
            dto.id = rule.Id;
            dto.brandId = rule.Brand__c;
            dto.brandName = rule.Brand__c != null ? rule.Brand__r.Name : null;
            dto.condition = rule.Condition__c;
            dto.displayOrder = rule.Display_Order__c != null ? Integer.valueOf(rule.Display_Order__c) : null;
            dto.description = rule.Description__c;
            results.add(dto);
        }
        return results;
    }

    /** Upserts every rule in dtos for templateId and deletes any id in deletedIds. */
    public static void saveBrandRules(Id templateId, List<WeaveBuilderDTOs.WeaveBrandRuleDTO> dtos, List<Id> deletedIds) {
        WeaveTemplateSecurityService.assertCanManageTemplates();
        if (templateId == null) throw new AuraHandledException('Template Id is required.');
        if (deletedIds != null && !deletedIds.isEmpty()) {
            delete as user [
                SELECT Id FROM Weave_Template_Brand_Rule__c
                WHERE Id IN :deletedIds AND Weave_Template_Config__c = :templateId
                WITH USER_MODE
            ];
        }
        if (dtos == null || dtos.isEmpty()) return;
        List<Weave_Template_Brand_Rule__c> records = new List<Weave_Template_Brand_Rule__c>();
        for (WeaveBuilderDTOs.WeaveBrandRuleDTO dto : dtos) {
            if (dto.brandId == null) throw new AuraHandledException('Each Brand Rule needs a Brand.');
            if (String.isBlank(dto.condition)) throw new AuraHandledException('Each Brand Rule needs a Condition.');
            records.add(new Weave_Template_Brand_Rule__c(
                Id = dto.id,
                Weave_Template_Config__c = templateId,
                Brand__c = dto.brandId,
                Condition__c = dto.condition.trim(),
                Display_Order__c = dto.displayOrder,
                Description__c = dto.description
            ));
        }
        upsert as user records;
        for (Integer i = 0; i < dtos.size(); i++) {
            if (dtos[i].id == null) dtos[i].id = records[i].Id;
        }
    }

    // ── File / image management ───────────────────────────────────────────────

    public static List<Map<String,String>> getBrandFiles(Id brandId) {
        List<ContentDocumentLink> links = [
            SELECT ContentDocumentId,
                ContentDocument.Title,
                ContentDocument.FileType,
                ContentDocument.LatestPublishedVersionId
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :brandId
            WITH USER_MODE
            ORDER BY ContentDocument.CreatedDate DESC
        ];

        Set<Id> versionIds = new Set<Id>();
        for (ContentDocumentLink cdl : links) {
            if (cdl.ContentDocument.LatestPublishedVersionId != null) {
                versionIds.add(cdl.ContentDocument.LatestPublishedVersionId);
            }
        }
        Map<Id, String> urlByVersionId = new Map<Id, String>();
        if (!versionIds.isEmpty()) {
            for (ContentDistribution cd : [
                SELECT ContentVersionId, ContentDownloadUrl
                FROM ContentDistribution
                WHERE ContentVersionId IN :versionIds
                WITH USER_MODE
            ]) {
                if (String.isNotBlank(cd.ContentDownloadUrl)) {
                    urlByVersionId.put(cd.ContentVersionId, cd.ContentDownloadUrl);
                }
            }
        }

        List<Map<String,String>> result = new List<Map<String,String>>();
        for (ContentDocumentLink cdl : links) {
            String docType = (cdl.ContentDocument.FileType ?? '').toLowerCase();
            if (IMAGE_TYPES.contains(docType)) {
                Map<String,String> row = new Map<String,String>{
                    'contentDocumentId' => cdl.ContentDocumentId,
                    'contentVersionId'  => cdl.ContentDocument.LatestPublishedVersionId,
                    'title'             => cdl.ContentDocument.Title,
                    'fileType'          => cdl.ContentDocument.FileType
                };
                String existingUrl = urlByVersionId.get(cdl.ContentDocument.LatestPublishedVersionId);
                if (existingUrl != null) {
                    row.put('publicUrl', existingUrl);
                }
                result.add(row);
            }
        }
        return result;
    }

    public static String createBrandPublicImageLink(Id brandId, Id contentVersionId) {
        List<ContentDistribution> existing = [
            SELECT ContentDownloadUrl FROM ContentDistribution
            WHERE ContentVersionId = :contentVersionId
            WITH USER_MODE LIMIT 1
        ];
        String publicUrl;
        if (!existing.isEmpty() && !String.isBlank(existing[0].ContentDownloadUrl)) {
            publicUrl = existing[0].ContentDownloadUrl;
        } else {
            ContentDistribution cd = new ContentDistribution();
            cd.Name = 'Weave Brand Image';
            cd.ContentVersionId = contentVersionId;
            cd.PreferencesAllowViewInBrowser = true;
            cd.PreferencesLinkLatestVersion = true;
            cd.PreferencesNotifyOnVisit = false;
            cd.PreferencesPasswordRequired = false;
            insert as user cd;
            cd = [SELECT ContentDownloadUrl FROM ContentDistribution WHERE Id = :cd.Id WITH USER_MODE LIMIT 1];
            publicUrl = cd.ContentDownloadUrl;
        }

        // If this is the logo content version, update the brand's Logo_URL__c
        if (brandId != null && !String.isBlank(publicUrl)) {
            updateBrandLogoUrl(brandId, contentVersionId, publicUrl);
        }
        return publicUrl;
    }

    public static void deleteBrandFile(Id contentDocumentId) {
        ContentDocument doc = new ContentDocument(Id = contentDocumentId);
        delete as user doc;
    }

    // ── Private helpers ───────────────────────────────────────────────────────

    private static void updateBrandLogoUrl(Id brandId, Id contentVersionId, String publicUrl) {
        List<ContentVersion> versions = [
            SELECT ContentDocumentId FROM ContentVersion
            WHERE Id = :contentVersionId WITH USER_MODE LIMIT 1
        ];
        if (versions.isEmpty()) return;
        List<Weave_Brand__c> brands = [
            SELECT Id, Logo_Content_Document_Id__c
            FROM Weave_Brand__c WHERE Id = :brandId WITH USER_MODE LIMIT 1
        ];
        if (brands.isEmpty() || brands[0].Logo_Content_Document_Id__c != versions[0].ContentDocumentId) return;
        brands[0].Logo_URL__c = publicUrl;
        update as user brands;
    }

    private static WeaveBuilderDTOs.WeaveBrandSummaryDTO toSummaryDto(Weave_Brand__c brand) {
        WeaveBuilderDTOs.WeaveBrandSummaryDTO dto = new WeaveBuilderDTOs.WeaveBrandSummaryDTO();
        dto.id = brand.Id;
        dto.name = brand.Name;
        dto.apiName = brand.API_Name__c;
        dto.displayName = brand.Display_Name__c;
        dto.status = brand.Status__c;
        dto.primaryColor = brand.Primary_Color__c;
        dto.secondaryColor = brand.Secondary_Color__c;
        dto.logoUrl = brand.Logo_URL__c;
        dto.orgWideEmailAddress = brand.Org_Wide_Email_Address__c;
        dto.description = brand.Description__c;
        dto.lastModifiedDate = brand.LastModifiedDate;
        return dto;
    }

    private static WeaveBuilderDTOs.WeaveBrandDTO toDto(Weave_Brand__c brand) {
        WeaveBuilderDTOs.WeaveBrandDTO dto = new WeaveBuilderDTOs.WeaveBrandDTO();
        dto.id = brand.Id;
        dto.name = brand.Name;
        dto.apiName = brand.API_Name__c;
        dto.displayName = brand.Display_Name__c;
        dto.status = brand.Status__c;
        dto.primaryColor = brand.Primary_Color__c;
        dto.secondaryColor = brand.Secondary_Color__c;
        dto.logoContentDocumentId = brand.Logo_Content_Document_Id__c;
        dto.logoUrl = brand.Logo_URL__c;
        dto.orgWideEmailAddress = brand.Org_Wide_Email_Address__c;
        dto.physicalAddress = brand.Physical_Address__c;
        dto.unsubscribeUrl = brand.Unsubscribe_URL__c;
        dto.unsubscribeLabel = brand.Unsubscribe_Label__c;
        dto.headerHtml = brand.Header_HTML__c;
        dto.headerEditorMode = String.isBlank(brand.Header_Editor_Mode__c) ? 'Visual' : brand.Header_Editor_Mode__c;
        dto.footerHtml = brand.Footer_HTML__c;
        dto.footerEditorMode = String.isBlank(brand.Footer_Editor_Mode__c) ? 'Visual' : brand.Footer_Editor_Mode__c;
        dto.description = brand.Description__c;
        dto.contactEmail = brand.Contact_Email__c;
        dto.contactPhone = brand.Contact_Phone__c;
        dto.returnUrl = brand.Return_URL__c;
        dto.inPersonConsentText = brand.In_Person_Consent_Text__c;
        dto.pageNumberEnabled = brand.Page_Number_Enabled__c == true;
        dto.pageNumberFormat = String.isBlank(brand.Page_Number_Format__c)
            ? 'Page {{Page.Number}} of {{Page.Count}}'
            : brand.Page_Number_Format__c;
        dto.pageNumberPosition = String.isBlank(brand.Page_Number_Position__c) ? 'Center' : brand.Page_Number_Position__c;
        dto.headerHeightIn = brand.Header_Height_In__c;
        dto.footerHeightIn = brand.Footer_Height_In__c;
        dto.headerFlushToEdge = brand.Header_Flush_To_Edge__c != false;
        dto.footerFlushToEdge = brand.Footer_Flush_To_Edge__c != false;
        dto.pageMarginLeftIn = brand.Page_Margin_Left_In__c;
        dto.pageMarginRightIn = brand.Page_Margin_Right_In__c;
        return dto;
    }

    @TestVisible
    static String generateBrandApiName(String displayName) {
        if (String.isBlank(displayName)) return 'untitled_brand';
        String base = displayName.toLowerCase()
            .replaceAll('[^a-z0-9]+', '_')
            .replaceAll('^_+|_+$', '');
        if (String.isBlank(base)) base = 'untitled_brand';
        String likePattern = base + '%';
        Set<String> existing = new Set<String>();
        for (Weave_Brand__c b : [
            SELECT API_Name__c FROM Weave_Brand__c WHERE API_Name__c LIKE :likePattern WITH USER_MODE
        ]) {
            existing.add(b.API_Name__c);
        }
        if (!existing.contains(base)) return base;
        for (Integer i = 2; i <= 999; i++) {
            String candidate = base + '_' + i;
            if (!existing.contains(candidate)) return candidate;
        }
        return base + '_' + System.currentTimeMillis();
    }
}
