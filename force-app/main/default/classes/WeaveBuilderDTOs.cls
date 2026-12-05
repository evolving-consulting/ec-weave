@SuppressWarnings('PMD.AvoidBooleanMethodParameters,PMD.ExcessiveParameterList,PMD.ApexDoc')
public with sharing class WeaveBuilderDTOs {

    public class WeaveBuilderTemplateDTO {
        @AuraEnabled public Id id { get; set; }
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public String apiName { get; set; }
        @AuraEnabled public String status { get; set; }
        @AuraEnabled public String parentObjectApiName { get; set; }
        @AuraEnabled public String parentObjectLabel { get; set; }
        @AuraEnabled public String defaultFromEmail { get; set; }
        @AuraEnabled public String replyTo { get; set; }
        @AuraEnabled public String description { get; set; }
        @AuraEnabled public Boolean allowUserEditBeforeSend { get; set; }
        @AuraEnabled public Boolean storeEmailHistory { get; set; }
        @AuraEnabled public Boolean showCurrencySymbol { get; set; }
        @AuraEnabled public String subjectTemplate { get; set; }
        @AuraEnabled public String subjectVariantB { get; set; }
        @AuraEnabled public Id brandId { get; set; }
        @AuraEnabled public String brandName { get; set; }
        @AuraEnabled public List<WeaveBuilderQueryDTO> queries { get; set; }
        @AuraEnabled public List<WeaveBuilderComponentDTO> components { get; set; }
        @AuraEnabled public List<WeaveBuilderRecipientDTO> recipients { get; set; }
        @AuraEnabled public List<WeaveBuilderActionDTO> actions { get; set; }
        @AuraEnabled public List<WeaveBuilderAttachmentDTO> attachments { get; set; }
        @AuraEnabled public List<WeaveBuilderImageSourceDTO> imageSources { get; set; }
        @AuraEnabled public List<Id> deletedQueryIds { get; set; }
        @AuraEnabled public List<Id> deletedComponentIds { get; set; }
        @AuraEnabled public List<Id> deletedRecipientIds { get; set; }
        @AuraEnabled public List<Id> deletedActionIds { get; set; }
        @AuraEnabled public List<Id> deletedAttachmentIds { get; set; }
        @AuraEnabled public List<Id> deletedImageSourceIds { get; set; }
        @AuraEnabled public String templateOutputType { get; set; }
        @AuraEnabled public String documentFormat { get; set; }
        @AuraEnabled public String canvasPageSize { get; set; }
        @AuraEnabled public String canvasOrientation { get; set; }
        @AuraEnabled public String pdfPageSize { get; set; }
        @AuraEnabled public Decimal pdfPageWidthIn { get; set; }
        @AuraEnabled public Decimal pdfPageHeightIn { get; set; }
        @AuraEnabled public String signerRoles { get; set; }
        @AuraEnabled public Decimal pageMarginTopOverrideIn { get; set; }
        @AuraEnabled public Decimal pageMarginRightOverrideIn { get; set; }
        @AuraEnabled public Decimal pageMarginBottomOverrideIn { get; set; }
        @AuraEnabled public Decimal pageMarginLeftOverrideIn { get; set; }
        @AuraEnabled public List<WeaveBrandRuleDTO> brandRules { get; set; }
        @AuraEnabled public List<Id> deletedBrandRuleIds { get; set; }

        public WeaveBuilderTemplateDTO() {
            this.status = 'Draft';
            this.allowUserEditBeforeSend = true;
            this.storeEmailHistory = true;
            this.showCurrencySymbol = true;
            this.queries = new List<WeaveBuilderQueryDTO>();
            this.components = new List<WeaveBuilderComponentDTO>();
            this.recipients = new List<WeaveBuilderRecipientDTO>();
            this.actions = new List<WeaveBuilderActionDTO>();
            this.attachments = new List<WeaveBuilderAttachmentDTO>();
            this.imageSources = new List<WeaveBuilderImageSourceDTO>();
            this.brandRules = new List<WeaveBrandRuleDTO>();
            this.deletedQueryIds = new List<Id>();
            this.deletedComponentIds = new List<Id>();
            this.deletedRecipientIds = new List<Id>();
            this.deletedActionIds = new List<Id>();
            this.deletedAttachmentIds = new List<Id>();
            this.deletedImageSourceIds = new List<Id>();
            this.deletedBrandRuleIds = new List<Id>();
        }
    }

    public class WeaveBrandRuleDTO {
        @AuraEnabled public Id id { get; set; }
        @AuraEnabled public String localKey { get; set; }
        @AuraEnabled public Id brandId { get; set; }
        @AuraEnabled public String brandName { get; set; }
        @AuraEnabled public String condition { get; set; }
        @AuraEnabled public Integer displayOrder { get; set; }
        @AuraEnabled public String description { get; set; }
    }

    public class WeaveCtaDTO {
        @AuraEnabled public Id id { get; set; }
        @AuraEnabled public String localKey { get; set; }
        @AuraEnabled public String apiName { get; set; }
        @AuraEnabled public String label { get; set; }
        @AuraEnabled public String url { get; set; }
        @AuraEnabled public String backgroundColor { get; set; }
        @AuraEnabled public String textColor { get; set; }
        @AuraEnabled public Integer borderRadius { get; set; }
        @AuraEnabled public String alignment { get; set; }
        @AuraEnabled public Integer fontSize { get; set; }
    }

    public class WeaveConditionalDTO {
        @AuraEnabled public Id id { get; set; }
        @AuraEnabled public String localKey { get; set; }
        @AuraEnabled public String apiName { get; set; }
        @AuraEnabled public String conditionType { get; set; }
        @AuraEnabled public String fieldPath { get; set; }
        @AuraEnabled public String operator { get; set; }
        @AuraEnabled public String compareValue { get; set; }
        @AuraEnabled public String trueContent { get; set; }
        @AuraEnabled public String falseContent { get; set; }
    }

    /** One row of the read-only "Sections" tab: a query-linked component, wherever its region. */
    public class WeaveSectionSummaryDTO {
        @AuraEnabled public Id componentId { get; set; }
        @AuraEnabled public String componentName { get; set; }
        @AuraEnabled public String componentType { get; set; }
        @AuraEnabled public String region { get; set; }
        @AuraEnabled public Id linkedQueryId { get; set; }
        @AuraEnabled public String linkedQueryApiName { get; set; }
        @AuraEnabled public Boolean hasGrouping { get; set; }
        @AuraEnabled public Boolean hasAggregates { get; set; }
    }

    public class WeaveBuilderTemplateSummaryDTO {
        @AuraEnabled public Id id { get; set; }
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public String apiName { get; set; }
        @AuraEnabled public String status { get; set; }
        @AuraEnabled public String parentObjectApiName { get; set; }
        @AuraEnabled public String parentObjectLabel { get; set; }
        @AuraEnabled public String description { get; set; }
        @AuraEnabled public Datetime lastModifiedDate { get; set; }
        @AuraEnabled public Id brandId { get; set; }
        @AuraEnabled public String brandName { get; set; }
        @AuraEnabled public String templateOutputType { get; set; }
    }

    public class WeaveBrandSummaryDTO {
        @AuraEnabled public Id id { get; set; }
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public String apiName { get; set; }
        @AuraEnabled public String displayName { get; set; }
        @AuraEnabled public String status { get; set; }
        @AuraEnabled public String primaryColor { get; set; }
        @AuraEnabled public String secondaryColor { get; set; }
        @AuraEnabled public String logoUrl { get; set; }
        @AuraEnabled public String orgWideEmailAddress { get; set; }
        @AuraEnabled public String description { get; set; }
        @AuraEnabled public Datetime lastModifiedDate { get; set; }
    }

    public class WeaveBrandDTO {
        @AuraEnabled public Id id { get; set; }
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public String apiName { get; set; }
        @AuraEnabled public String displayName { get; set; }
        @AuraEnabled public String status { get; set; }
        @AuraEnabled public String primaryColor { get; set; }
        @AuraEnabled public String secondaryColor { get; set; }
        @AuraEnabled public String logoContentDocumentId { get; set; }
        @AuraEnabled public String logoUrl { get; set; }
        @AuraEnabled public String orgWideEmailAddress { get; set; }
        @AuraEnabled public String physicalAddress { get; set; }
        @AuraEnabled public String unsubscribeUrl { get; set; }
        @AuraEnabled public String unsubscribeLabel { get; set; }
        @AuraEnabled public String headerHtml { get; set; }
        @AuraEnabled public String headerEditorMode { get; set; }
        @AuraEnabled public String footerHtml { get; set; }
        @AuraEnabled public String footerEditorMode { get; set; }
        @AuraEnabled public String description { get; set; }
        @AuraEnabled public String contactEmail { get; set; }
        @AuraEnabled public String contactPhone { get; set; }
        @AuraEnabled public String returnUrl { get; set; }
        @AuraEnabled public String inPersonConsentText { get; set; }
        @AuraEnabled public Boolean pageNumberEnabled { get; set; }
        @AuraEnabled public String pageNumberFormat { get; set; }
        @AuraEnabled public String pageNumberPosition { get; set; }
        @AuraEnabled public Decimal headerHeightIn { get; set; }
        @AuraEnabled public Decimal footerHeightIn { get; set; }
        @AuraEnabled public Boolean headerFlushToEdge { get; set; }
        @AuraEnabled public Boolean footerFlushToEdge { get; set; }
        @AuraEnabled public Decimal pageMarginLeftIn { get; set; }
        @AuraEnabled public Decimal pageMarginRightIn { get; set; }

        public WeaveBrandDTO() {
            this.status = 'Active';
            this.primaryColor = WeaveBrandDefaults.PRIMARY;
            this.secondaryColor = WeaveBrandDefaults.SECONDARY;
            this.headerEditorMode = 'Visual';
            this.footerEditorMode = 'Visual';
            this.unsubscribeLabel = 'Unsubscribe';
            this.pageNumberEnabled = false;
            this.pageNumberFormat = 'Page {{Page.Number}} of {{Page.Count}}';
            this.pageNumberPosition = 'Center';
            this.headerFlushToEdge = true;
            this.footerFlushToEdge = true;
        }
    }

    public class WeaveBuilderQueryDTO {
        @AuraEnabled public Id id { get; set; }
        @AuraEnabled public String localKey { get; set; }
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public String queryApiName { get; set; }
        @AuraEnabled public String soqlQuery { get; set; }
        @AuraEnabled public String parentLookupField { get; set; }
        @AuraEnabled public String relationshipType { get; set; } // 'down' (child) or 'up' (parent lookup)
        @AuraEnabled public String soqlObject { get; set; }      // derived from SOQL, cached for UI
        @AuraEnabled public Id parentQueryId { get; set; }
        @AuraEnabled public String parentQueryLocalKey { get; set; }
        @AuraEnabled public String columnConfig { get; set; }
        @AuraEnabled public String groupConfig { get; set; }
    }

    public class WeaveBuilderComponentDTO {
        @AuraEnabled public Id id { get; set; }
        @AuraEnabled public String localKey { get; set; }
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public String componentType { get; set; }
        @AuraEnabled public String region { get; set; }
        @AuraEnabled public Integer displayOrder { get; set; }
        @AuraEnabled public Id linkedQueryId { get; set; }
        @AuraEnabled public String linkedQueryName { get; set; }
        @AuraEnabled public String configJson { get; set; }
        @AuraEnabled public String htmlOutput { get; set; }
        @AuraEnabled public Boolean canvasMode { get; set; }
        @AuraEnabled public Decimal canvasX { get; set; }
        @AuraEnabled public Decimal canvasY { get; set; }
        @AuraEnabled public Decimal canvasW { get; set; }
        @AuraEnabled public Decimal canvasH { get; set; }
        @AuraEnabled public Integer canvasPage { get; set; }
        @AuraEnabled public String visibilityCondition { get; set; }
    }

    public class WeaveBuilderRecipientDTO {
        @AuraEnabled public Id id { get; set; }
        @AuraEnabled public String localKey { get; set; }
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public Boolean active { get; set; }
        @AuraEnabled public Integer displayOrder { get; set; }
        @AuraEnabled public String recipientType { get; set; }
        @AuraEnabled public String recipientSourceType { get; set; }
        @AuraEnabled public String sourceObjectApiName { get; set; }
        @AuraEnabled public String sourceObjectLabel { get; set; }
        @AuraEnabled public String parentLookupFieldApiName { get; set; }
        @AuraEnabled public String parentLookupFieldLabel { get; set; }
        @AuraEnabled public String nameFieldApiName { get; set; }
        @AuraEnabled public String nameFieldLabel { get; set; }
        @AuraEnabled public String emailFieldApiName { get; set; }
        @AuraEnabled public String emailFieldLabel { get; set; }
        @AuraEnabled public String filterLogic { get; set; }
        @AuraEnabled public Boolean defaultSelected { get; set; }
        @AuraEnabled public Boolean allowMultiple { get; set; }
        @AuraEnabled public Boolean required { get; set; }
        @AuraEnabled public String segmentId { get; set; }
        @AuraEnabled public String segmentName { get; set; }
    }

    public class WeaveBuilderActionDTO {
        @AuraEnabled public Id id { get; set; }
        @AuraEnabled public String localKey { get; set; }
        @AuraEnabled public Boolean active { get; set; }
        @AuraEnabled public Integer runOrder { get; set; }
        @AuraEnabled public String actionType { get; set; }
        @AuraEnabled public Boolean expanded { get; set; }
        // Update Field fields
        @AuraEnabled public String fieldApiName { get; set; }
        @AuraEnabled public String fieldLabel { get; set; }
        @AuraEnabled public String valueType { get; set; }
        @AuraEnabled public String value { get; set; }
        // Create Task fields
        @AuraEnabled public String taskSubject { get; set; }
        @AuraEnabled public String assignedToType { get; set; }
        @AuraEnabled public Id assignedUserId { get; set; }
        @AuraEnabled public String dueDateStrategy { get; set; }
        @AuraEnabled public Integer daysAfterSend { get; set; }
        @AuraEnabled public String taskStatus { get; set; }
        @AuraEnabled public String taskPriority { get; set; }
        @AuraEnabled public String taskDescription { get; set; }

        public WeaveBuilderActionDTO() {
            this.active = true;
            this.actionType = 'Update Field';
            this.valueType = 'Static';
            this.assignedToType = 'Current User';
            this.dueDateStrategy = 'Same Day';
            this.daysAfterSend = 0;
            this.taskStatus = 'Completed';
            this.taskPriority = 'Normal';
        }
    }

    public class WeaveBuilderAttachmentDTO {
        @AuraEnabled public Id id { get; set; }
        @AuraEnabled public String localKey { get; set; }
        @AuraEnabled public Boolean active { get; set; }
        @AuraEnabled public Integer displayOrder { get; set; }
        @AuraEnabled public String attachmentSource { get; set; }
        @AuraEnabled public String staticContentDocumentId { get; set; }
        @AuraEnabled public Id linkedQueryId { get; set; }
        @AuraEnabled public String linkedQueryName { get; set; }
        @AuraEnabled public String fileTitleFilter { get; set; }
        @AuraEnabled public Integer maxAttachments { get; set; }

        public WeaveBuilderAttachmentDTO() {
            this.active = true;
            this.attachmentSource = 'Static File';
            this.maxAttachments = 5;
        }
    }

    public class WeaveBuilderImageSourceDTO {
        @AuraEnabled public Id id { get; set; }
        @AuraEnabled public String localKey { get; set; }
        @AuraEnabled public String imageApiName { get; set; }
        @AuraEnabled public Integer displayOrder { get; set; }
        @AuraEnabled public String imageSource { get; set; }
        @AuraEnabled public Id linkedQueryId { get; set; }
        @AuraEnabled public String linkedQueryName { get; set; }
        @AuraEnabled public String fileTitleFilter { get; set; }
        @AuraEnabled public Integer maxImages { get; set; }
        @AuraEnabled public String imageLayout { get; set; }
        @AuraEnabled public Integer imageMaxWidth { get; set; }
        @AuraEnabled public Boolean showCaptions { get; set; }
        @AuraEnabled public String imageSort { get; set; }

        public WeaveBuilderImageSourceDTO() {
            this.imageSource = 'Source Record Files';
            this.maxImages = 10;
            this.imageLayout = 'Full Width';
            this.imageMaxWidth = 300;
            this.showCaptions = true;
            this.imageSort = 'Title A-Z';
        }
    }

    public class WeaveAssetDTO {
        @AuraEnabled public Id id { get; set; }
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public String description { get; set; }
        @AuraEnabled public String status { get; set; }
        @AuraEnabled public String assetType { get; set; }
        @AuraEnabled public String contentDocumentId { get; set; }
        @AuraEnabled public String publicUrl { get; set; }
        @AuraEnabled public String tags { get; set; }
        @AuraEnabled public Datetime lastModifiedDate { get; set; }

        public WeaveAssetDTO() {
            this.status = 'Active';
            this.assetType = 'Image';
        }
    }

    public class WeaveOrgWideEmailDTO {
        @AuraEnabled public Id id { get; set; }
        @AuraEnabled public String displayName { get; set; }
        @AuraEnabled public String address { get; set; }
        @AuraEnabled public String label { get; set; }
    }

    public class WeaveBuilderObjectDTO {
        @AuraEnabled public String label { get; set; }
        @AuraEnabled public String apiName { get; set; }
        @AuraEnabled public String pluralLabel { get; set; }
        @AuraEnabled public String relationshipType { get; set; }  // 'self', 'up', 'down'
        @AuraEnabled public String connectorField { get; set; }    // field linking this object to parent

        public WeaveBuilderObjectDTO(String label, String apiName, String pluralLabel) {
            this.label = label;
            this.apiName = apiName;
            this.pluralLabel = pluralLabel;
        }
    }

    public class WeaveScheduledSendDTO {
        @AuraEnabled public Id id { get; set; }
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public String status { get; set; }
        @AuraEnabled public String sendType { get; set; }
        @AuraEnabled public String outputType { get; set; }
        @AuraEnabled public String scheduledAt { get; set; }
        @AuraEnabled public String filterClause { get; set; }
        @AuraEnabled public String filterConditions { get; set; }
        @AuraEnabled public String recordId { get; set; }
        @AuraEnabled public Id emailTemplateId { get; set; }
        @AuraEnabled public String emailTemplateName { get; set; }
        @AuraEnabled public Integer recordsTargeted { get; set; }
        @AuraEnabled public Integer recordsSent { get; set; }
        @AuraEnabled public Integer recordsFailed { get; set; }
        @AuraEnabled public String errorDetail { get; set; }
        @AuraEnabled public String jobName { get; set; }
        @AuraEnabled public String templateName { get; set; }
        @AuraEnabled public String objectApiName { get; set; }
    }

    public class WeaveBulkSendDTO {
        @AuraEnabled public Id templateId { get; set; }
        @AuraEnabled public Id emailTemplateId { get; set; }
        @AuraEnabled public String outputType { get; set; }
        @AuraEnabled public String scheduleMode { get; set; }  // 'once' | 'recurring'
        @AuraEnabled public String scheduledAt { get; set; }
        @AuraEnabled public String recurringConfigJson { get; set; }
        @AuraEnabled public String filterConditionsJson { get; set; }
        @AuraEnabled public Integer batchSize { get; set; }
    }

    public class WeaveBuilderFieldDTO {
        @AuraEnabled public String label { get; set; }
        @AuraEnabled public String apiName { get; set; }
        @AuraEnabled public String dataType { get; set; }
        @AuraEnabled public String relationshipName { get; set; }
        @AuraEnabled public Boolean isSortable { get; set; }
        @AuraEnabled public Boolean isFilterable { get; set; }
        @AuraEnabled public Boolean isNameField { get; set; }
        @AuraEnabled public List<String> referenceTo { get; set; }

        public WeaveBuilderFieldDTO() {
            this.referenceTo = new List<String>();
        }
    }

    // ─── Signature Config DTOs ────────────────────────────────────────────────

    public class WeaveSignatureConfigDTO {
        @AuraEnabled public Id id { get; set; }
        @AuraEnabled public String signatureSiteUrl { get; set; }
        @AuraEnabled public String defaultFromEmail { get; set; }
        @AuraEnabled public String defaultReplyToEmail { get; set; }
        @AuraEnabled public Integer linkExpirationDays { get; set; }
        @AuraEnabled public Boolean remindersEnabled { get; set; }
        @AuraEnabled public String reminderHours { get; set; }
        @AuraEnabled public Boolean requireEmailVerification { get; set; }
        @AuraEnabled public Boolean prefillSignerEmail { get; set; }
        @AuraEnabled public Id defaultBrandId { get; set; }

        public WeaveSignatureConfigDTO() {
            this.linkExpirationDays = 2;
            this.remindersEnabled = true;
            this.reminderHours = '48,72';
            this.requireEmailVerification = true;
            this.prefillSignerEmail = true;
        }
    }

    public class WeaveSignatureEmailTemplateDTO {
        @AuraEnabled public Id id { get; set; }
        @AuraEnabled public Id brandId { get; set; }
        @AuraEnabled public String brandName { get; set; }
        @AuraEnabled public String emailType { get; set; }
        @AuraEnabled public String subject { get; set; }
        @AuraEnabled public String body { get; set; }
        @AuraEnabled public String brandColorOverride { get; set; }
        @AuraEnabled public String logoUrlOverride { get; set; }
        @AuraEnabled public Integer logoHeightPx { get; set; }
        @AuraEnabled public String footerTextOverride { get; set; }
        @AuraEnabled public Boolean isActive { get; set; }

        public WeaveSignatureEmailTemplateDTO() {
            this.logoHeightPx = 48;
            this.isActive = true;
        }
    }

    public class WeaveSignatureSetupCheckDTO {
        @AuraEnabled public String label { get; set; }
        @AuraEnabled public Boolean passed { get; set; }
        @AuraEnabled public String detail { get; set; }
        @AuraEnabled public String actionLabel { get; set; }
        @AuraEnabled public String actionUrl { get; set; }
    }

    public class WeaveSignatureSetupStatusDTO {
        @AuraEnabled public Boolean allPassed { get; set; }
        @AuraEnabled public List<WeaveSignatureSetupCheckDTO> checks { get; set; }

        public WeaveSignatureSetupStatusDTO() {
            this.checks = new List<WeaveSignatureSetupCheckDTO>();
            this.allPassed = false;
        }
    }
}
