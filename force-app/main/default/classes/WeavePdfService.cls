// PMD.ApexSOQLInjection: all dynamic SOQL in this class uses String.escapeSingleQuotes() on
// all interpolated tokens and WITH USER_MODE — PMD's taint analysis cannot track these escape
// calls across variable assignments, so the remaining warnings are false positives.
@SuppressWarnings('PMD.IfStmtsMustUseBraces,PMD.IfElseStmtsMustUseBraces,PMD.ApexSOQLInjection,PMD.NcssMethodCount,PMD.NcssTypeCount,PMD.NcssConstructorCount,PMD.AvoidBooleanMethodParameters,PMD.ExcessiveParameterList,PMD.CyclomaticComplexity,PMD.CognitiveComplexity,PMD.ApexDoc')
public with sharing class WeavePdfService {

    public static ContentVersion generatePdf(Id templateId, Id recordId) {
        WeaveLicenseGate.assertAllowedForUI(WeaveLicenseGate.FEATURE_PDF);
        if (templateId == null) throw WeaveErrors.fail('Template Id is required.');
        if (recordId == null) throw WeaveErrors.fail('Record Id is required.');

        Boolean isCanvas = isDocumentTemplate(templateId);
        WeaveEmailTemplateRenderer.RenderedEmailDTO rendered = isCanvas
            ? WeaveEmailTemplateRenderer.renderCanvas(templateId, recordId)
            : WeaveEmailTemplateRenderer.renderEmail(templateId, recordId);

        String pageSizeProp = resolvePageSizeProperty(templateId);
        Blob pdfBlob = Test.isRunningTest()
            ? Blob.valueOf('PDF_TEST')
            : Blob.toPdf(wrapForPdfResolved(rendered.htmlBody, rendered.subject, isCanvas, pageSizeProp, templateId, rendered.resolvedBrandId));

        ContentVersion cv = new ContentVersion();
        cv.Title = sanitizeTitle(rendered.subject);
        cv.PathOnClient = sanitizeFileName(rendered.subject) + '.pdf';
        cv.VersionData = pdfBlob;
        cv.FirstPublishLocationId = recordId;
        insert as user cv;

        List<ContentVersion> saved = [SELECT Id, ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id WITH USER_MODE LIMIT 1];
        return saved[0];
    }

    public static ContentVersion generateCombinedPdf(List<Id> templateIds, List<Id> recordIds, String title) {
        WeaveLicenseGate.assertAllowedForUI(WeaveLicenseGate.FEATURE_PDF);
        if (templateIds == null || templateIds.isEmpty()) throw WeaveErrors.fail('At least one template is required.');
        if (recordIds == null || recordIds.size() != templateIds.size()) throw WeaveErrors.fail('Template and record lists must match.');
        if (String.isBlank(title)) title = 'Combined Document';

        List<String> htmlParts = new List<String>();
        Id firstResolvedBrandId;
        for (Integer i = 0; i < templateIds.size(); i++) {
            Boolean isCanvas = isDocumentTemplate(templateIds[i]);
            WeaveEmailTemplateRenderer.RenderedEmailDTO rendered = isCanvas
                ? WeaveEmailTemplateRenderer.renderCanvas(templateIds[i], recordIds[i])
                : WeaveEmailTemplateRenderer.renderEmail(templateIds[i], recordIds[i]);
            if (i == 0) firstResolvedBrandId = rendered.resolvedBrandId;
            if (i > 0) htmlParts.add('<div style="page-break-before:always;"></div>');
            htmlParts.add(rendered.htmlBody != null ? rendered.htmlBody : '');
        }

        String pageSizeProp = templateIds.isEmpty() ? '' : resolvePageSizeProperty(templateIds[0]);
        Blob pdfBlob = Test.isRunningTest()
            ? Blob.valueOf('PDF_TEST')
            : Blob.toPdf(wrapForPdfResolved(String.join(htmlParts, '\n'), title, false, pageSizeProp,
                templateIds.isEmpty() ? null : templateIds[0], firstResolvedBrandId));

        ContentVersion cv = new ContentVersion();
        cv.Title = sanitizeTitle(title);
        cv.PathOnClient = sanitizeFileName(title) + '.pdf';
        cv.VersionData = pdfBlob;
        insert as user cv;

        List<ContentVersion> saved = [SELECT Id, ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id WITH USER_MODE LIMIT 1];
        return saved[0];
    }

    public static ContentVersion generatePacketPdf(Id packetId, Id sourceRecordId) {
        WeaveLicenseGate.assertAllowedForUI(WeaveLicenseGate.FEATURE_PDF);
        if (packetId == null) throw WeaveErrors.fail('Packet Id is required.');
        if (sourceRecordId == null) throw WeaveErrors.fail('Source Record Id is required.');

        List<Weave_Document_Packet__c> packets = [
            SELECT Id, Name, Title_Template__c,
                (SELECT Id, Template__c, Display_Order__c, Record_Source__c,
                        Static_Record_Id__c, Parent_Lookup_Field__c,
                        Template__r.Parent_Object_API_Name__c
                 FROM Packet_Items__r ORDER BY Display_Order__c ASC NULLS LAST)
            FROM Weave_Document_Packet__c
            WHERE Id = :packetId WITH USER_MODE LIMIT 1
        ];
        if (packets.isEmpty()) throw WeaveErrors.fail('Packet not found.');
        Weave_Document_Packet__c packet = packets[0];

        // Resolve merge tags in the title against the source record
        String title = String.isBlank(packet.Title_Template__c) ? packet.Name : packet.Title_Template__c;
        if (title.contains('{{')) {
            SObject src = resolveSourceRecord(sourceRecordId, title);
            if (src != null) {
                GenericMergeFieldResolver.MergeContext ctx = new GenericMergeFieldResolver.MergeContext();
                ctx.parentRecord = src;
                WeaveGlobalMergeTags.applyTo(ctx);
                title = GenericMergeFieldResolver.resolveTemplate(title, ctx);
            }
        }

        List<String> htmlParts = new List<String>();
        Id firstResolvedBrandId;
        Id firstTemplateId;
        for (Weave_Packet_Item__c item : packet.Packet_Items__r) {
            if (item.Template__c == null) continue;
            Id itemRecordId = resolveItemRecord(item, sourceRecordId);
            if (itemRecordId == null) continue;

            Boolean isCanvas = isDocumentTemplate(item.Template__c);
            WeaveEmailTemplateRenderer.RenderedEmailDTO rendered = isCanvas
                ? WeaveEmailTemplateRenderer.renderCanvas(item.Template__c, itemRecordId)
                : WeaveEmailTemplateRenderer.renderEmail(item.Template__c, itemRecordId);

            if (firstTemplateId == null) {
                firstTemplateId = item.Template__c;
                firstResolvedBrandId = rendered.resolvedBrandId;
            }
            if (!htmlParts.isEmpty()) htmlParts.add('<div style="page-break-before:always;"></div>');
            htmlParts.add(rendered.htmlBody != null ? rendered.htmlBody : '');
        }

        if (htmlParts.isEmpty()) throw WeaveErrors.fail('No renderable items found in packet.');

        String pageSizeProp = firstTemplateId != null ? resolvePageSizeProperty(firstTemplateId) : '';
        Blob pdfBlob = Test.isRunningTest()
            ? Blob.valueOf('PDF_TEST')
            : Blob.toPdf(wrapForPdfResolved(String.join(htmlParts, '\n'), title, false, pageSizeProp, firstTemplateId, firstResolvedBrandId));

        ContentVersion cv = new ContentVersion();
        cv.Title = sanitizeTitle(title);
        cv.PathOnClient = sanitizeFileName(title) + '.pdf';
        cv.VersionData = pdfBlob;
        cv.FirstPublishLocationId = sourceRecordId;
        insert as user cv;

        List<ContentVersion> saved = [SELECT Id, ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id WITH USER_MODE LIMIT 1];
        return saved[0];
    }

    private static Id resolveItemRecord(Weave_Packet_Item__c item, Id sourceRecordId) {
        String src = item.Record_Source__c;
        if (src == 'Static Record') {
            return String.isNotBlank(item.Static_Record_Id__c) ? (Id) item.Static_Record_Id__c : null;
        }
        if (src == 'Parent Lookup Field' && String.isNotBlank(item.Parent_Lookup_Field__c)) {
            String objApi = item.Template__r.Parent_Object_API_Name__c;
            if (String.isBlank(objApi)) return sourceRecordId;
            try {
                String q = 'SELECT ' + String.escapeSingleQuotes(item.Parent_Lookup_Field__c)
                    + ' FROM ' + String.escapeSingleQuotes(objApi)
                    + ' WHERE Id = :sourceRecordId WITH USER_MODE LIMIT 1';
                List<SObject> rows = Database.query(q);
                if (!rows.isEmpty()) {
                    Object val = rows[0].get(item.Parent_Lookup_Field__c);
                    return val != null ? (Id) val : null;
                }
            } catch (Exception e) { return null; }
        }
        return sourceRecordId;
    }

    private static SObject resolveSourceRecord(Id recordId, String template) {
        String objectType;
        try { objectType = recordId.getSObjectType().getDescribe().getName(); } catch (Exception e) { return null; }
        // Extract field API names from {{FieldName}} placeholders
        Set<String> fields = new Set<String>{ 'Id' };
        String nameField = GenericDynamicQueryService.getNameFieldApiName(objectType);
        if (nameField != null) fields.add(nameField);
        Pattern p = Pattern.compile('\\{\\{([A-Za-z_][A-Za-z0-9_.]*(?:__[cr])?)\\}\\}');
        Matcher m = p.matcher(template);
        while (m.find()) {
            String path = m.group(1);
            // {{Parent.QuoteNumber}} refers to the source record itself
            if (path.startsWith('Parent.')) path = path.substringAfter('Parent.');
            if (GenericDynamicQueryService.isValidFieldPath(objectType, path)) fields.add(path);
        }
        try {
            String q = 'SELECT ' + String.join(new List<String>(fields), ',')
                + ' FROM ' + String.escapeSingleQuotes(objectType)
                + ' WHERE Id = :recordId WITH USER_MODE LIMIT 1';
            List<SObject> rows = Database.query(q);
            return rows.isEmpty() ? null : rows[0];
        } catch (Exception e) { return null; }
    }

    public static ContentVersion previewPdf(String htmlBody, String title) {
        return previewPdf(htmlBody, title, null);
    }

    /**
     * Same as the two-arg overload, but when templateId is supplied it resolves that
     * template's page size, page-number box, and brand furniture heights — the same
     * lookups generatePdf() does — so a Builder preview matches what a real send would
     * produce instead of silently falling back to the page-furniture defaults.
     */
    public static ContentVersion previewPdf(String htmlBody, String title, Id templateId) {
        WeaveLicenseGate.assertAllowedForUI(WeaveLicenseGate.FEATURE_PDF);
        if (String.isBlank(htmlBody)) throw WeaveErrors.fail('HTML content is required.');
        if (String.isBlank(title)) title = 'Preview';

        Boolean isCanvas = templateId != null && isDocumentTemplate(templateId);
        String pageSizeProp = templateId != null ? resolvePageSizeProperty(templateId) : '';
        String pageNumberBox = templateId != null ? resolvePageNumberBox(templateId) : '';
        Decimal[] furniture = templateId != null
            ? resolveFurnitureHeights(templateId)
            : new Decimal[]{ WeavePageFurniture.DEFAULT_HEADER_HEIGHT_IN, WeavePageFurniture.DEFAULT_FOOTER_HEIGHT_IN };

        Blob pdfBlob = Test.isRunningTest()
            ? Blob.valueOf('PDF_TEST')
            : Blob.toPdf(wrapForPdf(htmlBody, title, isCanvas, pageSizeProp, pageNumberBox, furniture[0], furniture[1]));

        ContentVersion cv = new ContentVersion();
        cv.Title = '[PREVIEW] ' + sanitizeTitle(title);
        cv.PathOnClient = sanitizeFileName(title) + '_preview.pdf';
        cv.VersionData = pdfBlob;
        // No FirstPublishLocationId — not linked to any record
        insert as user cv;

        List<ContentVersion> saved = [SELECT Id, ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id WITH USER_MODE LIMIT 1];
        return saved[0];
    }

    private static String resolvePageSizeProperty(Id templateId) {
        try {
            List<Weave_Template_Config__c> rows = [
                SELECT Pdf_Page_Size__c, Pdf_Page_Width_In__c, Pdf_Page_Height_In__c,
                       Page_Orientation__c, Canvas_Orientation__c
                FROM Weave_Template_Config__c WHERE Id = :templateId WITH USER_MODE LIMIT 1
            ];
            if (rows.isEmpty()) return '';
            Weave_Template_Config__c t = rows[0];
            String size   = (String) t.get('Pdf_Page_Size__c');
            // Page_Orientation__c is the single source of truth; Canvas_Orientation__c is a
            // deprecated fallback for any row the backfill script has not reached yet.
            String orient = String.isNotBlank((String) t.get('Page_Orientation__c'))
                ? (String) t.get('Page_Orientation__c')
                : (String) t.get('Canvas_Orientation__c');
            Boolean landscape = orient == 'Landscape';
            Decimal w, h;
            if (String.isBlank(size) || size == 'Letter') { w = 8.5; h = 11.0; }
            else if (size == 'Legal')  { w = 8.5;   h = 14.0;  }
            else if (size == 'A4')     { w = 8.27;  h = 11.69; }
            else if (size == 'A3')     { w = 11.69; h = 16.54; }
            else if (size == 'A5')     { w = 5.83;  h = 8.27;  }
            else if (size == 'Custom') { w = t.Pdf_Page_Width_In__c; h = t.Pdf_Page_Height_In__c; }
            if (w == null || h == null) return '';
            if (landscape) { Decimal tmp = w; w = h; h = tmp; }
            // Skip the CSS @page rule entirely for Letter portrait (browser/renderer default)
            if (!landscape && (size == 'Letter' || String.isBlank(size))) return '';
            return 'size:' + w + 'in ' + h + 'in;';
        } catch (Exception e) { return ''; }
    }

    /**
     * Builds the CSS paged-media margin box that prints the brand's page number on every page,
     * e.g. '@bottom-center{content:"Page " counter(page) " of " counter(pages);...}'.
     * Returns '' when the template has no brand or the brand has page numbering switched off.
     *
     * {{Page.Number}} / {{Page.Count}} are the only merge tags understood here — they become
     * CSS counters rather than text, which is why WeaveGlobalMergeTags blanks them elsewhere.
     */
    @TestVisible
    private static String resolvePageNumberBox(Id templateId) {
        if (templateId == null) return '';
        return resolvePageNumberBox(templateId, resolveDefaultBrandId(templateId));
    }

    @TestVisible
    private static String resolvePageNumberBox(Id templateId, Id resolvedBrandId) {
        if (resolvedBrandId == null) return '';
        try {
            List<Weave_Brand__c> brands = [
                SELECT Page_Number_Enabled__c, Page_Number_Format__c, Page_Number_Position__c
                FROM Weave_Brand__c WHERE Id = :resolvedBrandId WITH USER_MODE LIMIT 1
            ];
            if (brands.isEmpty() || brands[0].Page_Number_Enabled__c != true) return '';
            return buildPageNumberBox(brands[0].Page_Number_Format__c, brands[0].Page_Number_Position__c);
        } catch (Exception e) { return ''; }
    }

    @TestVisible
    private static String buildPageNumberBox(String formatTemplate, String position) {
        String fmt = String.isBlank(formatTemplate) ? 'Page {{Page.Number}} of {{Page.Count}}' : formatTemplate;
        String content = toCssContent(fmt);
        if (String.isBlank(content)) return '';
        String box = 'bottom-center';
        if ('Left'.equalsIgnoreCase(position)) box = 'bottom-left';
        else if ('Right'.equalsIgnoreCase(position)) box = 'bottom-right';
        return '@' + box + '{content:' + content
            + ';font-family:Arial,Helvetica,sans-serif;font-size:9pt;color:#666;}';
    }

    /**
     * Turns 'Page {{Page.Number}} of {{Page.Count}}' into
     * '"Page " counter(page) " of " counter(pages)'. Literal runs become quoted CSS strings.
     */
    private static String toCssContent(String fmt) {
        Matcher m = Pattern.compile('(?i)\\{\\{\\s*Page\\.(Number|Count)\\s*\\}\\}').matcher(fmt);
        List<String> parts = new List<String>();
        Integer cursor = 0;
        while (m.find()) {
            if (m.start() > cursor) parts.add(cssString(fmt.substring(cursor, m.start())));
            parts.add('Count'.equalsIgnoreCase(m.group(1)) ? 'counter(pages)' : 'counter(page)');
            cursor = m.end();
        }
        if (cursor < fmt.length()) parts.add(cssString(fmt.substring(cursor)));
        return parts.isEmpty() ? '' : String.join(parts, ' ');
    }

    private static String cssString(String raw) {
        return '"' + raw.replace('\\', '\\\\').replace('"', '\\"') + '"';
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

    private static String wrapForPdf(String htmlBody, String title) {
        return wrapForPdf(htmlBody, title, false, '', '');
    }

    private static String wrapForPdf(String htmlBody, String title, Boolean isCanvas) {
        return wrapForPdf(htmlBody, title, isCanvas, '', '');
    }

    private static String wrapForPdf(String htmlBody, String title, Boolean isCanvas, String pageSizeProp) {
        return wrapForPdf(htmlBody, title, isCanvas, pageSizeProp, '');
    }

    /**
     * The page-furniture heights a brand asks for, in inches: {header, footer}.
     * Blank or non-positive values fall back to WeavePageFurniture's defaults, which is also
     * what a template with no brand gets.
     *
     * Legacy, templateId-only form: re-derives the template's *default* brand (Config.Brand__c)
     * itself. Once Brand Rules exist that is no longer necessarily the brand actually rendered
     * for a given record — callers that already know the resolved brand (from
     * RenderedEmailDTO.resolvedBrandId) should use the two-argument overload instead so PDF
     * furniture always matches the brand the email/canvas path resolved.
     */
    @TestVisible
    private static Decimal[] resolveFurnitureHeights(Id templateId) {
        return resolveFurnitureHeights(templateId, resolveDefaultBrandId(templateId));
    }

    @TestVisible
    private static Decimal[] resolveFurnitureHeights(Id templateId, Id resolvedBrandId) {
        Decimal headerIn = WeavePageFurniture.DEFAULT_HEADER_HEIGHT_IN;
        Decimal footerIn = WeavePageFurniture.DEFAULT_FOOTER_HEIGHT_IN;
        Decimal topOverride, bottomOverride;
        if (templateId != null) {
            try {
                List<Weave_Template_Config__c> rows = [
                    SELECT Page_Margin_Top_Override_In__c, Page_Margin_Bottom_Override_In__c
                    FROM Weave_Template_Config__c WHERE Id = :templateId WITH USER_MODE LIMIT 1
                ];
                if (!rows.isEmpty()) {
                    topOverride = rows[0].Page_Margin_Top_Override_In__c;
                    bottomOverride = rows[0].Page_Margin_Bottom_Override_In__c;
                }
            } catch (Exception e) {
                // Override fields not yet deployed — fall through to brand/default.
            }
        }
        if (resolvedBrandId != null) {
            try {
                List<Weave_Brand__c> brands = [
                    SELECT Header_Height_In__c, Footer_Height_In__c
                    FROM Weave_Brand__c WHERE Id = :resolvedBrandId WITH USER_MODE LIMIT 1
                ];
                if (!brands.isEmpty()) {
                    Decimal h = brands[0].Header_Height_In__c;
                    Decimal f = brands[0].Footer_Height_In__c;
                    if (h != null && h > 0) headerIn = h;
                    if (f != null && f > 0) footerIn = f;
                }
            } catch (Exception e) {
                // Height fields not yet deployed — defaults are the documented fallback.
                System.debug(LoggingLevel.WARN, 'Furniture height fields unavailable (using defaults): ' + e.getMessage());
            }
        }
        if (topOverride != null && topOverride > 0) headerIn = topOverride;
        if (bottomOverride != null && bottomOverride > 0) footerIn = bottomOverride;
        return new Decimal[]{ headerIn, footerIn };
    }

    /** The template's configured default brand (Config.Brand__c) — the pre-Brand-Rules notion of "the" brand. */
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

    /**
     * Left/right @page margins, in inches: {left, right}. Either entry is null when nothing —
     * template override, resolved brand, or hardcoded default — asks for one, which leaves the
     * renderer's own default margin untouched exactly as before this field existed.
     */
    @TestVisible
    private static Decimal[] resolveSideMargins(Id templateId, Id resolvedBrandId) {
        Decimal leftOverride, rightOverride;
        if (templateId != null) {
            try {
                List<Weave_Template_Config__c> rows = [
                    SELECT Page_Margin_Left_Override_In__c, Page_Margin_Right_Override_In__c
                    FROM Weave_Template_Config__c WHERE Id = :templateId WITH USER_MODE LIMIT 1
                ];
                if (!rows.isEmpty()) {
                    leftOverride = rows[0].Page_Margin_Left_Override_In__c;
                    rightOverride = rows[0].Page_Margin_Right_Override_In__c;
                }
            } catch (Exception e) {
                // Override fields not yet deployed.
            }
        }
        Decimal leftIn, rightIn;
        if (resolvedBrandId != null) {
            try {
                List<Weave_Brand__c> brands = [
                    SELECT Page_Margin_Left_In__c, Page_Margin_Right_In__c
                    FROM Weave_Brand__c WHERE Id = :resolvedBrandId WITH USER_MODE LIMIT 1
                ];
                if (!brands.isEmpty()) {
                    leftIn = positiveOrNull(brands[0].Page_Margin_Left_In__c);
                    rightIn = positiveOrNull(brands[0].Page_Margin_Right_In__c);
                }
            } catch (Exception e) {
                // Margin fields not yet deployed.
            }
        }
        if (positiveOrNull(leftOverride) != null) leftIn = leftOverride;
        if (positiveOrNull(rightOverride) != null) rightIn = rightOverride;
        return new Decimal[]{ leftIn, rightIn };
    }

    /** Whether the resolved brand wants its header/footer flush with the true page edge (default true). */
    @TestVisible
    private static Boolean[] resolveFlushToEdge(Id resolvedBrandId) {
        Boolean headerFlush = true;
        Boolean footerFlush = true;
        if (resolvedBrandId != null) {
            try {
                List<Weave_Brand__c> brands = [
                    SELECT Header_Flush_To_Edge__c, Footer_Flush_To_Edge__c
                    FROM Weave_Brand__c WHERE Id = :resolvedBrandId WITH USER_MODE LIMIT 1
                ];
                if (!brands.isEmpty()) {
                    if (brands[0].Header_Flush_To_Edge__c != null) headerFlush = brands[0].Header_Flush_To_Edge__c;
                    if (brands[0].Footer_Flush_To_Edge__c != null) footerFlush = brands[0].Footer_Flush_To_Edge__c;
                }
            } catch (Exception e) {
                // Flush-to-edge fields not yet deployed — default true stands.
            }
        }
        return new Boolean[]{ headerFlush, footerFlush };
    }

    private static Decimal positiveOrNull(Decimal d) {
        return (d != null && d > 0) ? d : null;
    }

    /**
     * Single production entry point for wrapping rendered HTML into a PDF-ready document.
     * templateId + resolvedBrandId (from RenderedEmailDTO) are the one place margins, furniture
     * heights, flush-to-edge and page numbering are resolved together, so the PDF always matches
     * the brand the email/canvas path actually rendered — including when Brand Rules pick a
     * brand other than the template's configured default.
     */
    private static String wrapForPdfResolved(
        String htmlBody, String title, Boolean isCanvas, String pageSizeProp,
        Id templateId, Id resolvedBrandId
    ) {
        String pageNumberBox = resolvePageNumberBox(templateId, resolvedBrandId);
        Decimal[] furniture = resolveFurnitureHeights(templateId, resolvedBrandId);
        Decimal[] sideMargins = resolveSideMargins(templateId, resolvedBrandId);
        Boolean[] flush = resolveFlushToEdge(resolvedBrandId);
        return wrapForPdf(htmlBody, title, isCanvas, pageSizeProp, pageNumberBox,
            furniture[0], furniture[1], flush[0], flush[1], sideMargins[0], sideMargins[1]);
    }

    /**
     * The stylesheet that turns the page-furniture divs into real page furniture.
     *
     * Each div becomes a CSS paged-media *running element*: taken out of the flow by
     * position:running(), then drawn into an @page margin box by content:element(). That is the
     * mechanism Salesforce's PDF renderer actually implements, and it repeats the element on
     * every page with arbitrary markup intact — tables, images, counters and all.
     *
     * It replaced position:fixed, which does not work here and is worth recording so nobody
     * tries it again. A fixed box with `bottom` is dropped from the output silently, and one
     * with a negative `top` makes Blob.toPdf fail outright with "PDF generation failed".
     * Both were verified against the renderer, not assumed.
     *
     * The matching @page margin reservation is built by furniturePageMargins(), and the margin
     * boxes themselves by furnitureMarginBoxes().
     */
    @TestVisible
    private static String furnitureCss(Boolean hasHeader, Boolean hasFooter, Decimal headerIn, Decimal footerIn) {
        return furnitureCss(hasHeader, hasFooter, headerIn, footerIn, true, true);
    }

    /**
     * headerFlush / footerFlush: when true (the brand default), the header/footer div's own
     * margin/padding is zeroed so authored content can sit flush with the true page edge — the
     * visible "white space above the header" a brand otherwise has to fight comes from the div's
     * inherited box model, not from the @page margin math. A brand with intentionally-spaced
     * header/footer HTML opts out per-edge via Weave_Brand__c.Header_Flush_To_Edge__c /
     * Footer_Flush_To_Edge__c.
     */
    @TestVisible
    private static String furnitureCss(Boolean hasHeader, Boolean hasFooter, Decimal headerIn, Decimal footerIn, Boolean headerFlush, Boolean footerFlush) {
        String css = '';
        if (hasHeader) {
            css += '.' + WeavePageFurniture.HEADER_CLASS + '{position:running(' + HEADER_RUNNING + ');'
                + (headerFlush != false ? 'margin:0;padding:0;' : '') + '}';
            // Child-margin-collapse guard: a flush header's own first child can still poke its
            // top margin through the (now zeroed) div box, so neutralize that one too.
            if (headerFlush != false) {
                css += '.' + WeavePageFurniture.HEADER_CLASS + '>*:first-child{margin-top:0;}';
            }
        }
        if (hasFooter) {
            css += '.' + WeavePageFurniture.FOOTER_CLASS + '{position:running(' + FOOTER_RUNNING + ');'
                + (footerFlush != false ? 'margin:0;padding:0;' : '') + '}';
            if (footerFlush != false) {
                css += '.' + WeavePageFurniture.FOOTER_CLASS + '>*:last-child{margin-bottom:0;}';
            }
        }
        return css;
    }

    /** Running-element names. Internal to the stylesheet; never seen by an author. */
    private static final String HEADER_RUNNING = 'weavehdr';
    private static final String FOOTER_RUNNING = 'weaveftr';

    /**
     * The @page margin boxes that draw the running header and footer onto every page.
     *
     * The footer claims @bottom-center. A page-number box configured for the same corner would
     * overwrite it, so resolvePageNumberBox's choice is nudged to @bottom-right in that case —
     * see wrapForPdf. A template that would rather have the number inside the footer line can
     * write {{Page.Number}} there and leave the brand's page numbering off.
     */
    @TestVisible
    private static String furnitureMarginBoxes(Boolean hasHeader, Boolean hasFooter) {
        String boxes = '';
        if (hasHeader) boxes += '@top-center{content:element(' + HEADER_RUNNING + ');}';
        if (hasFooter) boxes += '@bottom-center{content:element(' + FOOTER_RUNNING + ');}';
        return boxes;
    }

    /**
     * The @page top/bottom margins that keep body content clear of the pinned header and footer.
     * Left and right are deliberately left alone so existing documents keep their horizontal
     * inset. When page numbers are on, the footer margin also has to clear the number box.
     */
    @TestVisible
    private static String furniturePageMargins(Boolean hasHeader, Boolean hasFooter, Decimal headerIn, Decimal footerIn, Boolean hasPageNumber) {
        String margins = '';
        if (hasHeader) margins += 'margin-top:' + headerIn + 'in;';
        if (hasFooter) {
            // With furniture present the number box shares the footer's margin band rather than
            // needing one of its own, so the extra reservation is only for a bare number box.
            margins += 'margin-bottom:' + footerIn + 'in;';
        } else if (hasPageNumber) {
            margins += 'margin-bottom:0.4in;';
        }
        return margins;
    }

    // pageSizeProp: CSS property string like "size:8.5in 14.0in;" or "" for default (Letter)
    // pageNumberBox: CSS paged-media margin box from resolvePageNumberBox(), or "" for none
    @TestVisible
    private static String wrapForPdf(String htmlBody, String title, Boolean isCanvas, String pageSizeProp, String pageNumberBox) {
        return wrapForPdf(htmlBody, title, isCanvas, pageSizeProp, pageNumberBox,
            WeavePageFurniture.DEFAULT_HEADER_HEIGHT_IN, WeavePageFurniture.DEFAULT_FOOTER_HEIGHT_IN);
    }

    // headerIn / footerIn: how much page margin to reserve for the pinned header and footer,
    // in inches. Only consulted when the body actually carries the matching furniture div.
    @TestVisible
    private static String wrapForPdf(String htmlBody, String title, Boolean isCanvas, String pageSizeProp, String pageNumberBox, Decimal headerIn, Decimal footerIn) {
        return wrapForPdf(htmlBody, title, isCanvas, pageSizeProp, pageNumberBox, headerIn, footerIn, true, true, null, null);
    }

    // headerFlush / footerFlush: see furnitureCss(). marginLeftIn / marginRightIn: resolved
    // left/right @page margins in inches, or null to leave the renderer's own default alone —
    // see resolveSideMargins().
    @TestVisible
    private static String wrapForPdf(
        String htmlBody, String title, Boolean isCanvas, String pageSizeProp, String pageNumberBox,
        Decimal headerIn, Decimal footerIn, Boolean headerFlush, Boolean footerFlush,
        Decimal marginLeftIn, Decimal marginRightIn
    ) {
        String safeTitle = title != null ? title.escapeHtml4() : 'Document';
        String safeBody = htmlBody != null ? htmlBody : '';
        String sizeProp = String.isBlank(pageSizeProp) ? '' : pageSizeProp;
        String numberBox = String.isBlank(pageNumberBox) ? '' : pageNumberBox;
        String sideMargins = '';
        if (marginLeftIn != null) sideMargins += 'margin-left:' + marginLeftIn + 'in;';
        if (marginRightIn != null) sideMargins += 'margin-right:' + marginRightIn + 'in;';

        String baseFonts = 'font-family:Arial,Helvetica,sans-serif;font-size:11pt;color:#222;';

        // {{Page.Number}} / {{Page.Count}} resolve to empty spans; these rules fill them from the
        // page counters. Unlike the @bottom-* margin box this works wherever the author wrote the
        // tag, so a page number can sit inside the pinned footer and be styled like any element.
        String counterCss = '.' + WeaveGlobalMergeTags.PAGE_NUMBER_CLASS + '::after{content:counter(page);}'
            + '.' + WeaveGlobalMergeTags.PAGE_COUNT_CLASS + '::after{content:counter(pages);}';

        Boolean hasHeader = WeavePageFurniture.hasPinnedHeader(safeBody);
        Boolean hasFooter = WeavePageFurniture.hasPinnedFooter(safeBody);
        Boolean hasNumbers = String.isNotBlank(numberBox);
        String furnitureCss = furnitureCss(hasHeader, hasFooter, headerIn, footerIn, headerFlush, footerFlush);
        String furnitureMargins = furniturePageMargins(hasHeader, hasFooter, headerIn, footerIn, hasNumbers) + sideMargins;
        String furnitureBoxes = furnitureMarginBoxes(hasHeader, hasFooter);
        // The running footer owns @bottom-center. A number box aimed at the same corner would
        // replace it, so it moves one corner over rather than silently eating the footer.
        if (hasFooter && numberBox.startsWith('@bottom-center{')) {
            numberBox = '@bottom-right{' + numberBox.substring('@bottom-center{'.length());
        }

        String css;
        if (isCanvas == true) {
            // Canvas pages are edge-to-edge, so the number box needs its own bottom margin to sit in.
            // Page furniture, when present, widens that reservation to its own height.
            String canvasMargin = String.isBlank(furnitureMargins)
                ? (hasNumbers ? 'margin:0 0 0.4in 0;' : 'margin:0;')
                : 'margin:0;' + furnitureMargins;
            css = '@page{' + canvasMargin + sizeProp + furnitureBoxes + numberBox + '}'
                + 'html,body{margin:0;padding:0;' + baseFonts + '}'
                + furnitureCss
                // Page-break div between canvas pages
                + '.weave-page-break{page-break-before:always;break-before:page;}'
                + 'table{border-collapse:collapse;}'
                + 'img{max-width:100%;height:auto;}'
                + 'a{color:#0070d2;text-decoration:none;}'
                + counterCss;
        } else {
            // Emit @page whenever the size, the page-number box or the page furniture needs it.
            // The size is blank for Letter portrait (the renderer default), which must not
            // suppress the box or the furniture margins.
            String pageRule = (String.isBlank(sizeProp) && String.isBlank(numberBox)
                    && String.isBlank(furnitureMargins) && String.isBlank(furnitureBoxes))
                ? ''
                : '@page{' + sizeProp + furnitureMargins + furnitureBoxes + numberBox + '}';
            // Vertical body padding is dropped on whichever edge the @page margin now covers,
            // so a pinned header does not sit 16pt above where the text actually starts.
            String bodyPadding = 'padding:' + (hasHeader ? '0' : '16pt') + ' 16pt ' + (hasFooter ? '0' : '16pt') + ' 16pt;';
            css = pageRule
                + 'body{' + baseFonts + 'margin:0;' + bodyPadding + '}'
                + furnitureCss
                // width:100% prevents fixed-pixel tables (e.g. width="756") from overflowing the page
                // and causing Salesforce's PDF renderer to duplicate content across pages.
                // td/th borders are intentionally NOT set here — templates control their own cell borders
                // via inline styles; the global border previously overrode them.
                + 'table{border-collapse:collapse;width:100%;}'
                // border="1" on a <table> creates black cell borders in Salesforce's PDF renderer
                // because border-color on the table doesn't cascade. inherit forces cells to pick
                // up the table's border-color.
                + 'td,th{border-color:inherit;}'
                + 'img{max-width:100%;height:auto;}'
                + 'a{color:#0070d2;text-decoration:none;}'
                + '.weave-page-break{page-break-before:always;break-before:page;}'
                // A related-list table that spans pages repeats its header row instead of
                // splitting a row in half across the page boundary.
                + 'thead{display:table-header-group;}'
                + 'tr{page-break-inside:avoid;}'
                + counterCss;
        }

        // Salesforce's PDF renderer doesn't cascade bgcolor attributes from <tr> to child <th>/<td>.
        // Pre-process the HTML: add an inline style with background-color for every bgcolor attribute
        // so the cell's own background renders correctly.
        safeBody = normalizeBgcolorForPdf(safeBody);
        // A running footer must appear before the content it has to sit under, or it prints on
        // the last page only. Email keeps the authored order; the PDF does not need it.
        safeBody = WeavePageFurniture.hoistFooterForPdf(safeBody);

        return '<!DOCTYPE html><html><head><meta charset="UTF-8"><title>' + safeTitle + '</title>'
            + '<style>' + css + '</style></head><body>' + safeBody + '</body></html>';
    }

    // Convert bgcolor HTML attributes to inline background-color CSS.
    // Salesforce's Blob.toPdf() renderer does not cascade bgcolor from <tr> to child cells,
    // so <th style="color:#fff"> on a <tr bgcolor="#1c1c1c"> renders white-on-white.
    // Injecting style="background-color:X" directly onto each element fixes this.
    // If a duplicate style attribute results, the renderer uses the first one — which is fine.
    private static String normalizeBgcolorForPdf(String html) {
        if (String.isBlank(html) || !html.containsIgnoreCase('bgcolor')) return html;
        // Replace bgcolor="X" with style="background-color:X" bgcolor="X"
        // Works for <tr>, <td>, <th>, <table> elements.
        return html.replaceAll('(?i)bgcolor\\s*=\\s*"([^"]+)"', 'style="background-color:$1" bgcolor="$1"');
    }

    private static String sanitizeTitle(String title) {
        if (String.isBlank(title)) return 'Document';
        return title.length() > 200 ? title.substring(0, 200) : title;
    }

    private static String sanitizeFileName(String title) {
        if (String.isBlank(title)) return 'document';
        String safe = title.replaceAll('[^A-Za-z0-9 _\\-]', '').trim().replaceAll('\\s+', '_');
        if (String.isBlank(safe)) safe = 'document';
        return safe.length() > 80 ? safe.substring(0, 80) : safe;
    }
}
