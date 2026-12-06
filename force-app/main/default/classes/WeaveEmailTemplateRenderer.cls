/**
 * Renders Weave templates by assembling component HTML_Output values by region,
 * executing linked queries for Related Table components, and resolving merge tags.
 */
@SuppressWarnings('PMD.IfStmtsMustUseBraces,PMD.IfElseStmtsMustUseBraces,PMD.NcssMethodCount,PMD.NcssTypeCount,PMD.NcssConstructorCount,PMD.AvoidDebugStatements,PMD.AvoidBooleanMethodParameters,PMD.ExcessiveParameterList,PMD.CyclomaticComplexity,PMD.CognitiveComplexity,PMD.ApexDoc')
public with sharing class WeaveEmailTemplateRenderer {

    private static Map<String, SObject> standardMergeAliases;

    /** Record-image galleries for the template being rendered, keyed by lower-cased
        Image_API_Name__c. Transaction-scoped; set per render call (like activeBrand). */
    private static Map<String, String> activeImageGalleries;

    /** Whether currency merge fields show their symbol for the template being rendered.
        Transaction-scoped; set per render call (like activeBrand). */
    private static Boolean showCurrencySymbol = true;

    /** CTA button records for the template being rendered. Transaction-scoped. */
    private static Map<String, Weave_Template_CTA__c> activeCtas;
    /** Conditional block records for the template being rendered. Transaction-scoped. */
    private static Map<String, Weave_Template_Conditional__c> activeConditionals;
    /** Top-level queries of the template being rendered, keyed by lower-cased Query_API_Name__c.
        Lets a conditional whose Field_Path__c starts with a query name find that query. */
    private static Map<String, Weave_Template_Query__c> activeQueryByKey = new Map<String, Weave_Template_Query__c>();
    /** Rows already fetched per query (lower-cased API name) for this render, so a conditional
        outside a section reuses the section's rows instead of issuing another SOQL. */
    private static Map<String, List<SObject>> queryRowCache = new Map<String, List<SObject>>();
    /** Parent record + context of the template being rendered; row-scoped conditionals need the
        real parent because a row's merge context carries the row in its parentRecord slot. */
    private static GenericMergeFieldResolver.MergeContext activeRenderContext;
    private static Id activeRecordId;
    /** Max depth for conditionals whose content contains further conditionals. */
    private static final Integer MAX_CONDITIONAL_DEPTH = 5;

    /** Aggregate values for {{Agg.Query.FN.Field}} tags in the component being rendered,
        keyed by aggKey(). Reset per component by beginAggScope(). */
    private static Map<String, Object> aggValues = new Map<String, Object>();
    /** Display style for each computed aggregate; same keys as aggValues. */
    private static Map<String, String> aggStyles = new Map<String, String>();
    /** CurrencyIsoCode to format each aggregate in (Currency style only); same keys as aggValues. */
    private static Map<String, String> aggCurrencies = new Map<String, String>();
    /** Aggregates the current component asks for, keyed by lower-cased query API name. */
    private static Map<String, List<AggSpec>> aggRequests = new Map<String, List<AggSpec>>();
    /** Per-group subtotals ({{GroupAgg.*}}) the current component asks for, same keying.
        Computed once per group rather than once per query, so each block totals itself. */
    private static Map<String, List<AggSpec>> groupAggRequests = new Map<String, List<AggSpec>>();

    public static RenderedEmailDTO renderEmail(Id templateId, Id recordId) {
        return renderEmail(templateId, recordId, true);
    }

    public static RenderedEmailDTO renderEmail(Id templateId, Id recordId, Boolean enforceActive) {
        if (templateId == null) throw WeaveErrors.fail('Template Id is required.');
        if (recordId == null) throw WeaveErrors.fail('Record Id is required.');

        Weave_Template_Config__c template = enforceActive ? loadTemplate(templateId) : loadTemplateForPreview(templateId);
        List<Weave_Template_Component__c> components = loadComponents(templateId);
        List<Weave_Template_Query__c> queries = loadQueries(templateId);

        SObject parentRecord = loadParentRecord(template, components, recordId);

        showCurrencySymbol = template.Show_Currency_Symbol__c != false;
        loadCtasAndConditionals(templateId);
        GenericMergeFieldResolver.MergeContext context = buildContext(parentRecord, template.Parent_Object_API_Name__c);
        context.renderHtmlFormattedFields = true;

        Id resolvedBrandId = WeaveBrandService.resolveBrandForRecord(templateId, template.Brand__c, parentRecord);
        activeBrand = resolvedBrandId != null ? loadBrand(resolvedBrandId, enforceActive) : null;
        if (activeBrand != null) context.aliasValues.put('ActiveBrand', activeBrand.API_Name__c);
        activeImageGalleries = WeaveRecordImageResolver.renderGalleries(templateId, recordId);

        String headerHtml = assembleRegion(components, 'Header', parentRecord, template.Parent_Object_API_Name__c, recordId, context, queries);
        String bodyHtml   = assembleRegion(components, 'Body',   parentRecord, template.Parent_Object_API_Name__c, recordId, context, queries);
        String footerHtml = assembleRegion(components, 'Footer', parentRecord, template.Parent_Object_API_Name__c, recordId, context, queries);

        Weave_Brand__c brand = activeBrand;
        String brandHeader = brand != null ? resolveBrandMergeTags(brand.Header_HTML__c, brand) : '';
        String brandFooter = brand != null ? resolveBrandMergeTags(brand.Footer_HTML__c, brand) : '';

        String regionHtml = (headerHtml == null ? '' : headerHtml)
                          + (bodyHtml == null ? '' : bodyHtml)
                          + (footerHtml == null ? '' : footerHtml);

        // The brand's header and footer ARE the page header and footer — the fields mean nothing
        // else — so they become furniture without the author tagging them, which is how
        // renderCanvas has always treated them. {{#PageHeader}} / {{#PageFooter}} remain for a
        // component that wants to add to the furniture, or a template with no brand at all.
        //
        // A component's own blocks sit inside the brand's: brand header first, brand footer last,
        // which is the order the flow produced before any of this was page furniture.
        WeavePageFurniture.Parts authored = WeavePageFurniture.extract(regionHtml);
        String fullHtml = WeavePageFurniture.assemble(new WeavePageFurniture.Parts(
            authored.body,
            brandHeader + authored.header,
            authored.footer + brandFooter
        ));

        // Strip {{#Signers}} block in preview/email contexts (no signer data available)
        fullHtml = resolveSignerBlock(fullHtml, null);

        String subjectTemplate = (String.isNotBlank(template.Subject_Variant_B__c) && Math.random() >= 0.5)
            ? template.Subject_Variant_B__c
            : template.Subject_Template__c;
        String subject = GenericMergeFieldResolver.resolveTemplate(subjectTemplate, buildContext(parentRecord, template.Parent_Object_API_Name__c));
        String plainText = stripHtml(fullHtml);

        RenderedEmailDTO result = new RenderedEmailDTO(subject, fullHtml, plainText);
        result.resolvedBrandId = resolvedBrandId;
        return result;
    }

    // ── Load template ─────────────────────────────────────────────────────────

    private static Weave_Template_Config__c loadTemplate(Id templateId) {
        List<Weave_Template_Config__c> templates = [
            SELECT Id, Name, Status__c, Parent_Object_API_Name__c, Subject_Template__c, Subject_Variant_B__c,
                Default_From_Email__c, Allow_User_Edit_Before_Send__c, Store_Email_History__c, Brand__c,
                Pdf_Page_Size__c, Pdf_Page_Width_In__c, Pdf_Page_Height_In__c,
                Page_Orientation__c, Canvas_Orientation__c, Show_Currency_Symbol__c
            FROM Weave_Template_Config__c
            WHERE Id = :templateId
            WITH USER_MODE
            LIMIT 1
        ];
        if (templates.isEmpty()) throw WeaveErrors.fail('Template not found.');
        Weave_Template_Config__c template = templates[0];
        if (template.Status__c != 'Active') throw WeaveErrors.fail('Template is not active.');
        if (String.isBlank(template.Parent_Object_API_Name__c)) throw WeaveErrors.fail('Template parent object is not configured.');
        GenericDynamicQueryService.assertValidObject(template.Parent_Object_API_Name__c);
        return template;
    }

    private static Weave_Template_Config__c loadTemplateForPreview(Id templateId) {
        List<Weave_Template_Config__c> templates = [
            SELECT Id, Name, Status__c, Parent_Object_API_Name__c, Subject_Template__c, Subject_Variant_B__c,
                Default_From_Email__c, Allow_User_Edit_Before_Send__c, Store_Email_History__c, Brand__c,
                Pdf_Page_Size__c, Pdf_Page_Width_In__c, Pdf_Page_Height_In__c,
                Page_Orientation__c, Canvas_Orientation__c, Show_Currency_Symbol__c
            FROM Weave_Template_Config__c
            WHERE Id = :templateId
            WITH USER_MODE
            LIMIT 1
        ];
        if (templates.isEmpty()) throw WeaveErrors.fail('Template not found.');
        Weave_Template_Config__c template = templates[0];
        if (String.isBlank(template.Parent_Object_API_Name__c)) throw WeaveErrors.fail('Template parent object is not configured.');
        GenericDynamicQueryService.assertValidObject(template.Parent_Object_API_Name__c);
        return template;
    }

    private static List<Weave_Template_Component__c> loadComponents(Id templateId) {
        return [
            SELECT Id, Name, Component_Type__c, Region__c, Display_Order__c,
                Linked_Query__c, Linked_Query__r.SOQL_Query__c, Linked_Query__r.Parent_Lookup_Field__c,
                Linked_Query__r.Query_API_Name__c,
                Config_JSON__c, HTML_Output__c, Visibility_Condition__c,
                Canvas_Mode__c, Canvas_X__c, Canvas_Y__c, Canvas_W__c, Canvas_H__c, Canvas_Page__c
            FROM Weave_Template_Component__c
            WHERE Weave_Template_Config__c = :templateId
            WITH USER_MODE
            ORDER BY Region__c ASC, Display_Order__c ASC NULLS LAST, Name ASC
        ];
    }

    private static List<Weave_Template_Query__c> loadQueries(Id templateId) {
        return [
            SELECT Id, Name, Query_API_Name__c, SOQL_Query__c, Parent_Lookup_Field__c
            FROM Weave_Template_Query__c
            WHERE Weave_Template_Config__c = :templateId
            AND Parent_Query__c = null
            WITH USER_MODE
        ];
    }

    // ── Assemble region HTML ───────────────────────────────────────────────────

    private static String assembleRegion(
        List<Weave_Template_Component__c> components,
        String region,
        SObject parentRecord,
        String parentObjectApiName,
        Id recordId,
        GenericMergeFieldResolver.MergeContext context,
        List<Weave_Template_Query__c> queries
    ) {
        String html = '';
        for (Weave_Template_Component__c c : components) {
            if (c.Region__c != region) continue;
            html += renderComponent(c, parentRecord, parentObjectApiName, recordId, context, queries);
        }
        return html;
    }

    private static String renderComponent(
        Weave_Template_Component__c c,
        SObject parentRecord,
        String parentObjectApiName,
        Id recordId,
        GenericMergeFieldResolver.MergeContext context,
        List<Weave_Template_Query__c> queries
    ) {
        registerRenderScope(context, recordId, queries);
        // Component-level visibility: skip entirely when condition evaluates to false
        if (String.isNotBlank(c.Visibility_Condition__c)) {
            if (!GenericMergeFieldResolver.evaluateCondition(c.Visibility_Condition__c.trim(), context)) return '';
        }
        // Collect {{Agg.*}} requests before any query runs, so each query's rows can be
        // aggregated while they are still in hand (no second, possibly disagreeing SOQL).
        beginAggScope(c.HTML_Output__c);
        if (c.Component_Type__c == 'Related Table') {
            return renderRelatedTableComponent(c, parentRecord, parentObjectApiName, recordId, context);
        }
        // All other types: resolve merge tags in HTML_Output, pre-processing any
        // {{Section.queryApiName}}<table>...</table> inline section patterns first
        if (String.isBlank(c.HTML_Output__c)) return '';
        String html = processInlineSections(c.HTML_Output__c, recordId, queries, parentObjectApiName);
        // {{Agg.query.FN.field}} totals over the rows the sections above just rendered
        html = processAggTags(html);
        // {{Images.apiName}} tags expand to a record-image figure grid (raw HTML, before merge resolution)
        html = processImageSections(html);
        // {{CTA.ApiName}} / {{Conditional.ApiName}} expand to their stored HTML before merge resolution
        html = resolveCtaTags(html);
        html = resolveConditionalTags(html, context);
        // Conditionals may inject {{Section.*}} / {{Agg.*}} tags — run a second pass
        if (html.contains('{{Section.') || html.containsIgnoreCase('{{Agg.')) {
            beginAggScope(html);
            html = processInlineSections(html, recordId, queries, parentObjectApiName);
            html = processAggTags(html);
        }
        // {{Brand.*}} tags are valid in component HTML, not only in the brand header/footer
        if (activeBrand != null && html.contains('{{Brand.')) html = resolveBrandMergeTags(html, activeBrand);
        html = GenericMergeFieldResolver.resolveConditionals(html, context);
        return GenericMergeFieldResolver.resolveTemplate(html, context);
    }

    private static String renderRelatedTableComponent(
        Weave_Template_Component__c c,
        SObject parentRecord,
        String parentObjectApiName,
        Id recordId,
        GenericMergeFieldResolver.MergeContext parentContext
    ) {
        if (c.Linked_Query__c == null) return '';
        String storedSoql = c.Linked_Query__r.SOQL_Query__c;
        String parentLookupField = c.Linked_Query__r.Parent_Lookup_Field__c;
        if (String.isBlank(storedSoql) || String.isBlank(parentLookupField)) return '';

        // Extract the child object name from the stored SOQL (SELECT ... FROM <ObjectName> ...)
        String childObjectApiName = extractObjectName(storedSoql);
        if (String.isBlank(childObjectApiName)) return '';

        // Validate parent lookup field before injecting it into the query
        GenericDynamicQueryService.assertValidField(childObjectApiName, parentLookupField);

        // Build final SOQL: inject WHERE + WITH USER_MODE before any ORDER BY / LIMIT
        storedSoql = injectSelectField(storedSoql, childObjectApiName, 'CurrencyIsoCode');
        String finalSoql = injectParentFilter(storedSoql, parentLookupField);

        List<SObject> childRecords;
        try {
            childRecords = Database.query(finalSoql);
        } catch (QueryException e) {
            throw WeaveErrors.fail('Unable to execute query for Related Table component: ' + e.getMessage());
        }
        if (String.isNotBlank(c.Linked_Query__r.Query_API_Name__c)) {
            queryRowCache.put(c.Linked_Query__r.Query_API_Name__c.toLowerCase(), childRecords);
        }
        if (childRecords == null || childRecords.isEmpty()) return '';

        computeAggs(c.Linked_Query__r.Query_API_Name__c, childObjectApiName, childRecords);

        // Use HTML_Output as the row template; resolve merge tags per child record
        if (String.isBlank(c.HTML_Output__c)) return '';

        // If the stored output contains a full table structure (thead + tbody), split it so
        // the header is emitted once and only the body rows are repeated per child record.
        String htmlTemplate = c.HTML_Output__c;
        Pattern tbodyOpen  = Pattern.compile('(?i)<tbody[^>]*>');
        Pattern tbodyClose = Pattern.compile('(?i)</tbody>');
        Matcher mOpen  = tbodyOpen.matcher(htmlTemplate);
        Matcher mClose = tbodyClose.matcher(htmlTemplate);

        String tablePrefix = '';
        String rowTemplate = htmlTemplate;
        String tableSuffix = '';

        if (mOpen.find() && mClose.find()) {
            Integer bodyStart = mOpen.start();
            Integer bodyEnd   = mOpen.end();
            Integer closeStart = mClose.start();
            Integer closeEnd   = mClose.end();
            tablePrefix = htmlTemplate.substring(0, bodyEnd);         // …<tbody>
            rowTemplate = htmlTemplate.substring(bodyEnd, closeStart); // <tr>…</tr>
            tableSuffix = htmlTemplate.substring(closeStart);          // </tbody>…
        }

        // Multi-level: load child queries of this linked query and pre-fetch their rows
        List<Weave_Template_Query__c> childQueries = [
            SELECT Id, Query_API_Name__c, SOQL_Query__c, Parent_Lookup_Field__c
            FROM Weave_Template_Query__c
            WHERE Parent_Query__c = :c.Linked_Query__c
            WITH USER_MODE
        ];
        Map<Id, Map<Id, List<SObject>>> childRowsByQueryId = new Map<Id, Map<Id, List<SObject>>>();
        if (!childQueries.isEmpty()) {
            Set<Id> parentRowIds = new Set<Id>();
            for (SObject r : childRecords) parentRowIds.add(r.Id);
            for (Weave_Template_Query__c childQ : childQueries) {
                childRowsByQueryId.put(childQ.Id, fetchChildRows(childQ.SOQL_Query__c, childQ.Parent_Lookup_Field__c, parentRowIds));
            }
        }

        // Pre-build one merge context per child row, carrying any grand-child section HTML
        // resolved by {{Section.queryApiName}} tags, so grouping can reuse them in order.
        Map<Id, GenericMergeFieldResolver.MergeContext> contextByRowId =
            new Map<Id, GenericMergeFieldResolver.MergeContext>();
        for (SObject childRecord : childRecords) {
            GenericMergeFieldResolver.MergeContext childContext = buildContext(childRecord, parentObjectApiName);
            if (!childQueries.isEmpty()) {
                for (Weave_Template_Query__c childQ : childQueries) {
                    Map<Id, List<SObject>> rowsByParent = childRowsByQueryId.get(childQ.Id);
                    List<SObject> grandChildRows = rowsByParent != null ? rowsByParent.get(childRecord.Id) : null;
                    if (grandChildRows != null && !grandChildRows.isEmpty()) {
                        childContext.sectionHtmlByKey.put(
                            childQ.Query_API_Name__c,
                            buildSimpleTableHtml(grandChildRows, childQ.SOQL_Query__c)
                        );
                    }
                }
            }
            if (childRecord.Id != null) contextByRowId.put(childRecord.Id, childContext);
        }

        // Grouping: the body template may hold header/subtotal <tr>s (single- or
        // multi-level) around the data row.
        GroupTemplateParts groupParts = splitGroupTemplate(rowTemplate, childObjectApiName);

        String tableHtml = tablePrefix
            + renderGroupedRows(
                childRecords, groupParts,
                c.Linked_Query__r.Query_API_Name__c, childObjectApiName,
                parentObjectApiName, contextByRowId
            );
        tableHtml += tableSuffix;
        // Totals rows live in tableSuffix (</tbody><tfoot>…), so resolve after assembly
        return processAggTags(tableHtml);
    }

    // ── Parent record loading ─────────────────────────────────────────────────

    /** Brand of the template currently being rendered (transaction-scoped; set per render call). */
    private static Weave_Brand__c activeBrand;

    private static SObject loadParentRecord(
        Weave_Template_Config__c template,
        List<Weave_Template_Component__c> components,
        Id recordId
    ) {
        Set<String> fieldPaths = collectParentFieldPaths(components, template);
        fieldPaths.add('Id');
        // Multi-currency orgs only: lets currency merge tags format in the record's own currency.
        if (GenericDynamicQueryService.isReadableField(template.Parent_Object_API_Name__c, 'CurrencyIsoCode')) {
            fieldPaths.add('CurrencyIsoCode');
        }
        // Record-name field is schema-defined (Name, CaseNumber, WorkOrderNumber, Subject, ...) or absent.
        String nameField = GenericDynamicQueryService.getNameFieldApiName(template.Parent_Object_API_Name__c);
        if (nameField != null) fieldPaths.add(nameField);
        // OwnerId only where it exists and is readable (detail objects, some custom objects lack it)
        if (GenericDynamicQueryService.isReadableField(template.Parent_Object_API_Name__c, 'OwnerId')) {
            fieldPaths.add('OwnerId');
        }
        // {{Parent.Name}} on an object whose name field is named differently: query the real one
        if (fieldPaths.remove('Name') && nameField != null) fieldPaths.add(nameField);
        return GenericDynamicQueryService.queryRecordById(
            template.Parent_Object_API_Name__c, recordId, fieldPaths
        );
    }

    private static Set<String> collectParentFieldPaths(
        List<Weave_Template_Component__c> components,
        Weave_Template_Config__c template
    ) {
        Set<String> paths = new Set<String>();
        // Collect from subject template
        if (!String.isBlank(template.Subject_Template__c)) {
            for (String path : GenericMergeFieldResolver.extractPlaceholders(template.Subject_Template__c)) {
                if (path.startsWith('Parent.')) {
                    paths.add(path.substringAfter('Parent.'));
                }
            }
        }
        // Collect from each component's HTML_Output (non-related-table components only)
        String parentObjApi = template.Parent_Object_API_Name__c;
        for (Weave_Template_Component__c c : components) {
            if (c.Component_Type__c == 'Related Table') continue;
            if (String.isNotBlank(c.HTML_Output__c)) {
                for (String path : GenericMergeFieldResolver.extractPlaceholders(c.HTML_Output__c)) {
                    if (path.startsWith('Parent.')) {
                        paths.add(path.substringAfter('Parent.'));
                    } else if (!path.contains('.')) {
                        // Only add if the field actually exists on the parent object
                        if (GenericDynamicQueryService.isValidFieldPath(parentObjApi, path)) {
                            paths.add(path);
                        }
                    }
                }
                // Fields referenced only inside conditions must also be queried, otherwise the condition is always false
                for (String path : extractConditionFieldPaths(c.HTML_Output__c)) {
                    addConditionPath(paths, parentObjApi, path);
                }
            }
            // The component's own Visibility_Condition__c can reference a field that appears
            // nowhere else in the template — without this, the condition always evaluates false.
            addConditionPath(paths, parentObjApi, extractFieldFromExpr(c.Visibility_Condition__c));
        }
        // Same reasoning for Brand Rules: a rule can pick its brand on a field the template
        // never otherwise displays, so that field still has to be queried for the rule to match.
        try {
            for (Weave_Template_Brand_Rule__c rule : [
                SELECT Condition__c FROM Weave_Template_Brand_Rule__c
                WHERE Weave_Template_Config__c = :template.Id
                WITH USER_MODE
            ]) {
                addConditionPath(paths, parentObjApi, extractFieldFromExpr(rule.Condition__c));
            }
        } catch (Exception e) {
            // Weave_Template_Brand_Rule__c not yet deployed to this org.
        }
        // CTA URLs may contain merge tags (e.g. {{Parent.Website}}) stored on the CTA record
        try {
            for (Weave_Template_CTA__c cta : [
                SELECT URL__c FROM Weave_Template_CTA__c
                WHERE Weave_Template_Config__c = :template.Id
                WITH USER_MODE
            ]) {
                if (String.isNotBlank(cta.URL__c)) {
                    for (String path : GenericMergeFieldResolver.extractPlaceholders(cta.URL__c)) {
                        if (path.startsWith('Parent.')) paths.add(path.substringAfter('Parent.'));
                        else if (!path.contains('.') && GenericDynamicQueryService.isValidFieldPath(parentObjApi, path))
                            paths.add(path);
                    }
                }
            }
        } catch (Exception e) {
            // Weave_Template_CTA__c not yet deployed to this org.
        }
        // Conditional records can reference parent fields that appear nowhere else in the template
        try {
            for (Weave_Template_Conditional__c cond : [
                SELECT Field_Path__c, True_Content__c, False_Content__c FROM Weave_Template_Conditional__c
                WHERE Weave_Template_Config__c = :template.Id
                WITH USER_MODE
            ]) {
                addConditionPath(paths, parentObjApi, cond.Field_Path__c);
                // True/false content may also contain merge tags
                for (String content : new String[]{ cond.True_Content__c, cond.False_Content__c }) {
                    if (String.isNotBlank(content)) {
                        for (String path : GenericMergeFieldResolver.extractPlaceholders(content)) {
                            if (path.startsWith('Parent.')) paths.add(path.substringAfter('Parent.'));
                            else if (!path.contains('.') && GenericDynamicQueryService.isValidFieldPath(parentObjApi, path))
                                paths.add(path);
                        }
                    }
                }
            }
        } catch (Exception e) {
            // Weave_Template_Conditional__c not yet deployed to this org.
        }
        return paths;
    }

    private static void addConditionPath(Set<String> paths, String parentObjApi, String path) {
        if (String.isBlank(path)) return;
        String p = path.startsWith('Parent.') ? path.substringAfter('Parent.') : path;
        if (GenericDynamicQueryService.isValidFieldPath(parentObjApi, p)) paths.add(p);
    }

    /** Field name referenced in a bare condition expression, e.g. "Status__c == 'Active'" or "Amount__c > 100". */
    private static String extractFieldFromExpr(String expr) {
        if (String.isBlank(expr)) return null;
        Matcher f = Pattern.compile('([A-Za-z_][A-Za-z0-9_]*(?:\\.[A-Za-z_][A-Za-z0-9_]*)*)').matcher(expr.replaceAll('\'[^\']*\'', ''));
        return f.find() ? f.group(1) : null;
    }

    /** Field names used in {{#IF expr}}, {{#unless expr}}, {{#Field}} and {{^Field}} conditions. */
    private static Set<String> extractConditionFieldPaths(String html) {
        Set<String> found = new Set<String>();
        if (String.isBlank(html) || !html.contains('{{')) return found;
        Matcher m = Pattern.compile('(?i)\\{\\{\\s*#(?:if|unless)\\s+([^}]+?)\\s*\\}\\}').matcher(html);
        while (m.find()) {
            String fld = extractFieldFromExpr(m.group(1));
            if (fld != null) found.add(fld);
        }
        Matcher t = Pattern.compile('\\{\\{[#^]([A-Za-z_][A-Za-z0-9_.]*(?:__[cr])?)\\}\\}').matcher(html);
        while (t.find()) found.add(t.group(1));
        return found;
    }

    // ── Merge context ─────────────────────────────────────────────────────────

    private static GenericMergeFieldResolver.MergeContext buildContext(
        SObject parentRecord,
        String parentObjectApiName
    ) {
        GenericMergeFieldResolver.MergeContext context = new GenericMergeFieldResolver.MergeContext();
        context.parentRecord = parentRecord;
        context.parentObjectApiName = parentObjectApiName;
        context.sectionHtmlByKey = new Map<String, String>();
        context.aliasRecords = loadStandardMergeAliases();
        context.aliasValues = loadStandardMergeAliasValues(parentRecord);
        context.escapeHtml = false;
        context.renderHtmlFormattedFields = true;
        context.showCurrencySymbol = showCurrencySymbol;
        return context;
    }

    private static Map<String, SObject> loadStandardMergeAliases() {
        if (standardMergeAliases != null) return standardMergeAliases;
        standardMergeAliases = new Map<String, SObject>();
        Id currentUserId = UserInfo.getUserId();
        List<User> currentUsers = [
            SELECT Id, Name, FirstName, LastName, Email, Phone, MobilePhone,
                Street, City, State, PostalCode, Country
            FROM User WHERE Id = :currentUserId WITH USER_MODE LIMIT 1
        ];
        if (!currentUsers.isEmpty()) {
            standardMergeAliases.put('Sender', currentUsers[0]);
            // 'User' is a friendlier synonym for the same record, so {{User.FirstName}} works
            // through the existing alias machinery rather than as a hardcoded value.
            standardMergeAliases.put('User', currentUsers[0]);
        }
        List<Organization> orgs = [
            SELECT Id, Name, Street, City, State, PostalCode, Country
            FROM Organization WITH USER_MODE LIMIT 1
        ];
        if (!orgs.isEmpty()) {
            standardMergeAliases.put('Organization', orgs[0]);
            standardMergeAliases.put('Org', orgs[0]);
        }
        return standardMergeAliases;
    }

    private static Map<String, String> loadStandardMergeAliasValues(SObject parentRecord) {
        Map<String, String> values = new Map<String, String>();
        // Delegate address formatting if Sender/Org are loaded
        SObject sender = standardMergeAliases != null ? standardMergeAliases.get('Sender') : null;
        SObject org = standardMergeAliases != null ? standardMergeAliases.get('Organization') : null;
        values.put('Sender.Address', formatAddress(sender));
        values.put('Organization.Address', formatAddress(org));
        values.put('User.Address', formatAddress(sender));
        values.put('Org.Address', formatAddress(org));
        // Dates, running user, org and page-number tags — see WeaveGlobalMergeTags.
        values.putAll(WeaveGlobalMergeTags.values());
        return values;
    }

    private static String formatAddress(SObject record) {
        if (record == null) return '';
        List<String> parts = new List<String>();
        addPart(parts, record, 'Street');
        addPart(parts, record, 'City');
        addPart(parts, record, 'State');
        addPart(parts, record, 'PostalCode');
        addPart(parts, record, 'Country');
        return String.join(parts, ', ');
    }

    private static void addPart(List<String> parts, SObject record, String field) {
        try {
            Object val = record.get(field);
            if (val != null && !String.isBlank(String.valueOf(val))) {
                parts.add(String.valueOf(val));
            }
        } catch (Exception ignored) {}
    }


    // ── Related-list aggregates: {{Agg.QueryApiName.FN.Field}} ────────────────

    private static final Pattern AGG_PATTERN = Pattern.compile(
        '(?i)\\{\\{\\s*Agg\\.([A-Za-z0-9_]+)\\.(SUM|AVG|MIN|MAX|COUNT)(?:\\.([A-Za-z0-9_]+))?\\s*\\}\\}'
    );

    /** Same shape as AGG_PATTERN, but scoped to the group block it sits in. */
    private static final Pattern GROUP_AGG_PATTERN = Pattern.compile(
        '(?i)\\{\\{\\s*GroupAgg\\.([A-Za-z0-9_]+)\\.(SUM|AVG|MIN|MAX|COUNT)(?:\\.([A-Za-z0-9_]+))?\\s*\\}\\}'
    );

    private class AggSpec {
        String queryApiName;
        String fn;
        String field;
        String key;
        AggSpec(String queryApiName, String fn, String field) {
            this.queryApiName = queryApiName;
            this.fn = fn.toUpperCase();
            this.field = String.isBlank(field) ? null : field.trim();
            this.key = aggKey(queryApiName, this.fn, this.field);
        }
    }

    private static String aggKey(String queryApiName, String fn, String field) {
        return (queryApiName == null ? '' : queryApiName.toLowerCase())
             + '|' + (fn == null ? '' : fn.toUpperCase())
             + '|' + (field == null ? '' : field.toLowerCase());
    }

    /**
     * Scans html for {{Agg.*}} tags and groups the requests by lower-cased query API
     * name, so each query's rows can be aggregated while they are still in hand.
     */
    private static Map<String, List<AggSpec>> collectAggRequests(String html) {
        if (String.isBlank(html) || !html.containsIgnoreCase('{{Agg.')) {
            return new Map<String, List<AggSpec>>();
        }
        return collectSpecs(html, AGG_PATTERN);
    }

    /** Same, for the {{GroupAgg.*}} family. */
    private static Map<String, List<AggSpec>> collectGroupAggRequests(String html) {
        if (String.isBlank(html) || !html.containsIgnoreCase('{{GroupAgg.')) {
            return new Map<String, List<AggSpec>>();
        }
        return collectSpecs(html, GROUP_AGG_PATTERN);
    }

    private static Map<String, List<AggSpec>> collectSpecs(String html, Pattern tagPattern) {
        Map<String, List<AggSpec>> byQuery = new Map<String, List<AggSpec>>();
        Matcher m = tagPattern.matcher(html);
        while (m.find()) {
            String fn = m.group(2).toUpperCase();
            String field = m.group(3);
            if (fn != 'COUNT' && String.isBlank(field)) continue;
            AggSpec spec = new AggSpec(m.group(1), fn, field);
            String qKey = spec.queryApiName.toLowerCase();
            if (!byQuery.containsKey(qKey)) byQuery.put(qKey, new List<AggSpec>());
            byQuery.get(qKey).add(spec);
        }
        return byQuery;
    }

    /** Resets the aggregate state for a component about to be rendered. */
    private static void beginAggScope(String html) {
        aggRequests = collectAggRequests(html);
        groupAggRequests = collectGroupAggRequests(html);
        aggValues = new Map<String, Object>();
        aggStyles = new Map<String, String>();
        aggCurrencies = new Map<String, String>();
    }

    /**
     * Computes every requested aggregate for one query over the rows that query already
     * returned — no second SOQL, so a total can never disagree with the rendered rows.
     */
    private static void computeAggs(String queryApiName, String childObjectApiName, List<SObject> rows) {
        if (String.isBlank(queryApiName) || aggRequests == null || aggRequests.isEmpty()) return;
        List<AggSpec> specs = aggRequests.get(queryApiName.toLowerCase());
        if (specs == null || specs.isEmpty()) return;
        aggregateRows(specs, childObjectApiName, rows, aggValues, aggStyles, aggCurrencies);
    }

    /**
     * Runs one pass over rows for each spec, writing the result and its display style into
     * the supplied maps. Shared by the whole-query totals ({{Agg.*}}) and the per-group
     * subtotals ({{GroupAgg.*}}), so the two can never disagree about how a value is
     * computed or formatted.
     */
    private static void aggregateRows(
        List<AggSpec> specs,
        String childObjectApiName,
        List<SObject> rows,
        Map<String, Object> outValues,
        Map<String, String> outStyles,
        Map<String, String> outCurrencies
    ) {
        List<SObject> safeRows = rows == null ? new List<SObject>() : rows;

        for (AggSpec spec : specs) {
            if (spec.field == null) {
                // COUNT with no field — plain row count
                outValues.put(spec.key, safeRows.size());
                outStyles.put(spec.key, 'Count');
                continue;
            }
            Schema.DisplayType fieldType = describeFieldType(childObjectApiName, spec.field);
            if (fieldType == null) continue; // unknown/unreadable field — tag is stripped later
            if (fieldType == Schema.DisplayType.Currency) {
                outCurrencies.put(spec.key, firstRowCurrencyIsoCode(safeRows));
            }

            Integer nonNullCount = 0;
            Decimal total = null;
            Object minVal = null;
            Object maxVal = null;
            for (SObject row : safeRows) {
                Object val;
                try { val = row.get(spec.field); } catch (Exception ignored) { val = null; }
                if (val == null) continue;
                nonNullCount++;
                Decimal num = toAggDecimal(val);
                if (num != null) total = (total == null ? num : total + num);
                if (minVal == null || compareAggValues(val, minVal) < 0) minVal = val;
                if (maxVal == null || compareAggValues(val, maxVal) > 0) maxVal = val;
            }

            Object result;
            String style = aggStyleFor(fieldType);
            if (spec.fn == 'COUNT') {
                result = nonNullCount;
                style = 'Count';
            } else if (spec.fn == 'SUM') {
                result = (total == null ? 0 : total);
            } else if (spec.fn == 'AVG') {
                result = (total == null || nonNullCount == 0)
                    ? null
                    : (total / nonNullCount).setScale(2, System.RoundingMode.HALF_UP);
            } else if (spec.fn == 'MIN') {
                result = minVal;
            } else {
                result = maxVal;
            }
            outValues.put(spec.key, result);
            outStyles.put(spec.key, style);
        }
    }

    /**
     * Resolves every {{GroupAgg.*}} tag in one group's subtotal row against that group's
     * rows alone. Tags whose query or field could not be resolved are stripped.
     */
    private static String processGroupAggTags(
        String html,
        String queryApiName,
        String childObjectApiName,
        List<SObject> rowsInGroup
    ) {
        if (String.isBlank(html) || !html.containsIgnoreCase('{{GroupAgg.')) return html;

        Map<String, Object> values = new Map<String, Object>();
        Map<String, String> styles = new Map<String, String>();
        Map<String, String> currencies = new Map<String, String>();
        if (!String.isBlank(queryApiName) && groupAggRequests != null) {
            List<AggSpec> specs = groupAggRequests.get(queryApiName.toLowerCase());
            if (specs != null && !specs.isEmpty()) {
                aggregateRows(specs, childObjectApiName, rowsInGroup, values, styles, currencies);
            }
        }

        Matcher m = GROUP_AGG_PATTERN.matcher(html);
        String out = '';
        Integer last = 0;
        while (m.find()) {
            out += html.substring(last, m.start());
            String key = aggKey(m.group(1), m.group(2), m.group(3));
            if (values.containsKey(key)) {
                Object val = values.get(key);
                String style = styles.get(key);
                if (val != null) {
                    out += (style == 'Count')
                        ? String.valueOf(val)
                        : GenericMergeFieldResolver.formatValue(val, style, currencies.get(key), showCurrencySymbol);
                }
            }
            last = m.end();
        }
        out += html.substring(last);
        // Strip any malformed {{GroupAgg.*}} tag the pattern above did not match
        return out.replaceAll('(?i)\\{\\{\\s*GroupAgg\\.[^}]*\\}\\}', '');
    }

    /**
     * Replaces every {{Agg.*}} tag with its computed, formatted value. Tags whose query
     * or field could not be resolved are stripped, so they never leak into an email or PDF.
     */
    private static String processAggTags(String html) {
        if (String.isBlank(html)) return html;
        if (!html.containsIgnoreCase('{{Agg.')) {
            // No whole-query totals, but a {{GroupAgg.*}} may still be sitting outside a
            // group block, where it has nothing to total — strip it rather than leak it.
            return html.containsIgnoreCase('{{GroupAgg.')
                ? html.replaceAll('(?i)\\{\\{\\s*GroupAgg\\.[^}]*\\}\\}', '')
                : html;
        }
        Matcher m = AGG_PATTERN.matcher(html);
        String out = '';
        Integer last = 0;
        while (m.find()) {
            out += html.substring(last, m.start());
            String key = aggKey(m.group(1), m.group(2), m.group(3));
            if (aggValues != null && aggValues.containsKey(key)) {
                Object val = aggValues.get(key);
                String style = aggStyles.get(key);
                if (val != null) {
                    out += (style == 'Count')
                        ? String.valueOf(val)
                        : GenericMergeFieldResolver.formatValue(val, style, aggCurrencies.get(key), showCurrencySymbol);
                }
            }
            last = m.end();
        }
        out += html.substring(last);
        // Strip any malformed {{Agg.*}} tag the pattern above did not match, plus any
        // {{GroupAgg.*}} left outside a group block (where it has nothing to total).
        return out
            .replaceAll('(?i)\\{\\{\\s*Agg\\.[^}]*\\}\\}', '')
            .replaceAll('(?i)\\{\\{\\s*GroupAgg\\.[^}]*\\}\\}', '');
    }

    /**
     * CurrencyIsoCode of the first row that has one — best-effort for a related list that
     * mixes currencies under one total; null (→ org default) when none is found.
     */
    private static String firstRowCurrencyIsoCode(List<SObject> rows) {
        for (SObject row : rows) {
            try {
                String isoCode = (String) row.get('CurrencyIsoCode');
                if (String.isNotBlank(isoCode)) return isoCode;
            } catch (Exception ignored) {}
        }
        return null;
    }

    private static String aggStyleFor(Schema.DisplayType fieldType) {
        if (fieldType == Schema.DisplayType.Currency) return 'Currency';
        if (fieldType == Schema.DisplayType.Percent)  return 'Percent';
        if (fieldType == Schema.DisplayType.Date)     return 'Date';
        if (fieldType == Schema.DisplayType.Datetime) return 'DateTime';
        return 'Number';
    }

    private static Decimal toAggDecimal(Object val) {
        if (val instanceof Decimal) return (Decimal) val;
        if (val instanceof Integer) { Decimal d = (Integer) val; return d; }
        if (val instanceof Long)    { Decimal d = (Long) val;    return d; }
        if (val instanceof Double)  return Decimal.valueOf((Double) val);
        return null;
    }

    private static Integer compareAggValues(Object a, Object b) {
        Decimal da = toAggDecimal(a);
        Decimal db = toAggDecimal(b);
        if (da != null && db != null) return da == db ? 0 : (da > db ? 1 : -1);
        if (a instanceof Datetime && b instanceof Datetime) {
            Datetime ta = (Datetime) a;
            Datetime tb = (Datetime) b;
            return ta == tb ? 0 : (ta > tb ? 1 : -1);
        }
        if (a instanceof Date && b instanceof Date) {
            Date ta = (Date) a;
            Date tb = (Date) b;
            return ta == tb ? 0 : (ta > tb ? 1 : -1);
        }
        return String.valueOf(a).compareTo(String.valueOf(b));
    }

    private static Schema.DisplayType describeFieldType(String objectApiName, String fieldApiName) {
        if (String.isBlank(objectApiName) || String.isBlank(fieldApiName)) return null;
        try {
            GenericDynamicQueryService.assertValidField(objectApiName, fieldApiName);
            Schema.DescribeSObjectResult objDesc =
                Schema.describeSObjects(new List<String>{ objectApiName })[0];
            Schema.SObjectField fld = objDesc.fields.getMap().get(fieldApiName.toLowerCase());
            return fld == null ? null : fld.getDescribe().getType();
        } catch (Exception ignored) {
            return null;
        }
    }

    // ── Related-list grouping: <tr data-weave-group="FieldA|FieldB|..."> ──────

    private static final Pattern GROUP_ATTR_PATTERN = Pattern.compile(
        '(?i)\\s*data-weave-group\\s*=\\s*"([^"]*)"'
    );
    private static final Pattern SAFE_FIELD_PATH = Pattern.compile(
        '^[A-Za-z][A-Za-z0-9_]*(\\.[A-Za-z][A-Za-z0-9_]*)*$'
    );
    /** data-weave-group-level="N" (1-based) — which nesting level a header/subtotal <tr> belongs to. */
    private static final Pattern GROUP_LEVEL_ATTR_PATTERN = Pattern.compile(
        '(?i)\\s*data-weave-group-level\\s*=\\s*"([0-9]+)"'
    );

    /**
     * Reads the data-weave-group field path (or pipe-delimited field list, for multi-level
     * grouping) off a <tr> template. Returns null when the attribute is absent or does not
     * hold a safe field path, so a malformed marker degrades to an ungrouped render instead
     * of throwing.
     */
    private static String extractGroupField(String trHtml) {
        if (String.isBlank(trHtml)) return null;
        Matcher m = GROUP_ATTR_PATTERN.matcher(trHtml);
        if (!m.find()) return null;
        String path = m.group(1).trim();
        if (String.isBlank(path)) return null;
        return path;
    }

    /** 1-based nesting level off data-weave-group-level; defaults to 1 when absent. */
    private static Integer extractGroupLevel(String trHtml) {
        if (String.isBlank(trHtml)) return 1;
        Matcher m = GROUP_LEVEL_ATTR_PATTERN.matcher(trHtml);
        if (!m.find()) return 1;
        try {
            Integer level = Integer.valueOf(m.group(1));
            return (level != null && level > 0) ? level : 1;
        } catch (Exception ignored) {
            return 1;
        }
    }

    private static Boolean hasGroupLevelAttr(String trHtml) {
        return !String.isBlank(trHtml) && GROUP_LEVEL_ATTR_PATTERN.matcher(trHtml).find();
    }

    private static final Pattern GROUP_TOTAL_ATTR_PATTERN = Pattern.compile(
        '(?i)\\s*data-weave-group-total(\\s*=\\s*"[^"]*")?'
    );

    /** True when this <tr> is the per-group subtotal template. */
    private static Boolean isGroupTotalRow(String trHtml) {
        return !String.isBlank(trHtml) && GROUP_TOTAL_ATTR_PATTERN.matcher(trHtml).find();
    }

    /** Drops whole <tr data-weave-group-total> rows — a subtotal needs a group to total. */
    private static String removeGroupTotalRows(String html) {
        if (String.isBlank(html) || !html.containsIgnoreCase('data-weave-group-total')) return html;
        return html.replaceAll('(?is)<tr[^>]*data-weave-group-total[^>]*>.*?</tr>', '');
    }

    private static String stripGroupTotalAttr(String trHtml) {
        if (String.isBlank(trHtml)) return trHtml;
        return GROUP_TOTAL_ATTR_PATTERN.matcher(trHtml).replaceAll('');
    }

    /** Removes the marker attribute so it never reaches the rendered email or PDF. */
    private static String stripGroupAttr(String trHtml) {
        if (String.isBlank(trHtml)) return trHtml;
        return GROUP_ATTR_PATTERN.matcher(trHtml).replaceAll('');
    }

    /** Removes the level marker so it never reaches the rendered email or PDF. */
    private static String stripGroupLevelAttr(String trHtml) {
        if (String.isBlank(trHtml)) return trHtml;
        return GROUP_LEVEL_ATTR_PATTERN.matcher(trHtml).replaceAll('');
    }

    /** Splits a (possibly single-field) data-weave-group value into validated field paths. */
    private static List<String> parseGroupFieldList(String marker, String childObjectApiName) {
        List<String> fields = new List<String>();
        if (String.isBlank(marker)) return fields;
        for (String segment : marker.split('\\|')) {
            String trimmed = segment.trim();
            if (String.isBlank(trimmed)) continue;
            if (!SAFE_FIELD_PATH.matcher(trimmed).matches()) continue;
            if (isGroupFieldUsable(childObjectApiName, trimmed)) fields.add(trimmed);
        }
        return fields;
    }

    /**
     * A single-segment group field must exist and be readable on the child object; dotted
     * paths are left to the row-level traversal, which already degrades to null safely.
     */
    private static Boolean isGroupFieldUsable(String childObjectApiName, String fieldPath) {
        if (String.isBlank(fieldPath)) return false;
        if (fieldPath.contains('.') || String.isBlank(childObjectApiName)) return true;
        try {
            GenericDynamicQueryService.assertValidField(childObjectApiName, fieldPath);
            return true;
        } catch (Exception ignored) {
            return false;
        }
    }

    /**
     * Resolves a (possibly dotted) field path against one row without building a merge
     * context — used only to decide which group a row belongs to.
     */
    private static Object groupValueOf(SObject row, String fieldPath) {
        if (row == null || String.isBlank(fieldPath)) return null;
        List<String> segments = fieldPath.split('\\.');
        SObject current = row;
        for (Integer i = 0; i < segments.size(); i++) {
            try {
                if (i == segments.size() - 1) return current.get(segments[i]);
                current = current.getSObject(segments[i]);
                if (current == null) return null;
            } catch (Exception ignored) {
                return null;
            }
        }
        return null;
    }

    /**
     * Splits rows into contiguous groups by fieldPath, preserving the query's order of
     * first appearance and the order of rows inside each group. Rows whose group value is
     * null are collected into a single block rendered last.
     */
    private static List<List<SObject>> groupRows(List<SObject> rows, String fieldPath) {
        List<List<SObject>> groups = new List<List<SObject>>();
        if (rows == null || rows.isEmpty()) return groups;

        Map<String, List<SObject>> byKey = new Map<String, List<SObject>>();
        List<String> keyOrder = new List<String>();
        List<SObject> nullGroup = new List<SObject>();

        for (SObject row : rows) {
            Object val = groupValueOf(row, fieldPath);
            if (val == null) {
                nullGroup.add(row);
                continue;
            }
            String key = String.valueOf(val);
            if (!byKey.containsKey(key)) {
                byKey.put(key, new List<SObject>());
                keyOrder.add(key);
            }
            byKey.get(key).add(row);
        }

        for (String key : keyOrder) groups.add(byKey.get(key));
        if (!nullGroup.isEmpty()) groups.add(nullGroup);
        return groups;
    }

    /** Result of splitting a group template: ordered fields plus per-level header/subtotal rows. */
    private class GroupTemplateParts {
        List<String> fields = new List<String>();
        Map<Integer, String> headerByLevel = new Map<Integer, String>();
        Map<Integer, String> subtotalByLevel = new Map<Integer, String>();
        String rowTemplate;
    }

    /**
     * Renders rows grouped by parts.fields: one level of nesting per field, outer to inner.
     * Each level emits its own header (if configured) before its subtotal, with the data
     * rows (or the next nested level) in between. With an empty field list this is exactly
     * the ungrouped loop, so existing single-level and ungrouped templates are unaffected.
     */
    private static String renderGroupedRows(
        List<SObject> rows,
        GroupTemplateParts parts,
        String queryApiName,
        String childObjectApiName,
        String parentObjectApiName,
        Map<Id, GenericMergeFieldResolver.MergeContext> contextByRowId
    ) {
        if (rows == null || rows.isEmpty() || parts == null) return '';
        return renderGroupLevel(
            rows, 0, parts, queryApiName, childObjectApiName, parentObjectApiName, contextByRowId
        );
    }

    private static String renderGroupLevel(
        List<SObject> rows,
        Integer levelIndex,
        GroupTemplateParts parts,
        String queryApiName,
        String childObjectApiName,
        String parentObjectApiName,
        Map<Id, GenericMergeFieldResolver.MergeContext> contextByRowId
    ) {
        String outHtml = '';
        if (rows == null || rows.isEmpty()) return outHtml;

        if (levelIndex >= parts.fields.size()) {
            // Past the deepest grouping level (or ungrouped entirely) — plain data rows.
            for (SObject row : rows) {
                GenericMergeFieldResolver.MergeContext rowCtx =
                    rowContext(row, queryApiName, parentObjectApiName, contextByRowId);
                outHtml += resolveRowTemplate(parts.rowTemplate, rowCtx, new RowScope(queryApiName, row));
            }
            return outHtml;
        }

        Integer level = levelIndex + 1; // 1-based, matches data-weave-group-level
        String headerTemplate = parts.headerByLevel.get(level);
        String subtotalTemplate = parts.subtotalByLevel.get(level);

        for (List<SObject> rowGroup : groupRows(rows, parts.fields[levelIndex])) {
            if (rowGroup.isEmpty()) continue;
            if (!String.isBlank(headerTemplate)) {
                GenericMergeFieldResolver.MergeContext headerCtx =
                    rowContext(rowGroup[0], queryApiName, parentObjectApiName, contextByRowId);
                outHtml += resolveRowTemplate(headerTemplate, headerCtx, new RowScope(queryApiName, rowGroup[0]));
            }
            outHtml += renderGroupLevel(
                rowGroup, levelIndex + 1, parts, queryApiName, childObjectApiName,
                parentObjectApiName, contextByRowId
            );
            if (!String.isBlank(subtotalTemplate)) {
                // Totals for this block only, then the group's own merge tags (the heading
                // value, say) resolved against its first row.
                GenericMergeFieldResolver.MergeContext subCtx =
                    rowContext(rowGroup[0], queryApiName, parentObjectApiName, contextByRowId);
                String subtotal = processGroupAggTags(
                    subtotalTemplate, queryApiName, childObjectApiName, rowGroup
                );
                outHtml += resolveRowTemplate(subtotal, subCtx, new RowScope(queryApiName, rowGroup[0]));
            }
        }
        return outHtml;
    }

    /** Pre-built context for a row (multi-level sections), else a fresh one. */
    private static GenericMergeFieldResolver.MergeContext rowContext(
        SObject row,
        String queryApiName,
        String parentObjectApiName,
        Map<Id, GenericMergeFieldResolver.MergeContext> contextByRowId
    ) {
        GenericMergeFieldResolver.MergeContext ctx =
            (contextByRowId != null && row.Id != null && contextByRowId.containsKey(row.Id))
                ? contextByRowId.get(row.Id)
                : buildContext(row, parentObjectApiName);
        // {{queryApiName.Field}} inside a row means this row. Copy the alias map first: it
        // starts as the shared standard-alias map and must not leak one row into the next.
        if (String.isNotBlank(queryApiName)) {
            ctx.aliasRecords = new Map<String, SObject>(ctx.aliasRecords);
            ctx.aliasRecords.put(queryApiName, row);
        }
        return ctx;
    }

    /** Row/header/subtotal template → HTML: Conditional records (row-scoped), {{#IF}} blocks, merge tags. */
    private static String resolveRowTemplate(
        String template,
        GenericMergeFieldResolver.MergeContext rowCtx,
        RowScope scope
    ) {
        String html = resolveConditionalTags(template, rowCtx, scope);
        return GenericMergeFieldResolver.resolveTemplate(
            GenericMergeFieldResolver.resolveConditionals(html, rowCtx),
            rowCtx
        );
    }

    /** Collects every top-level <tr>…</tr> block in document order (nested <tr>s don't split it). */
    private static List<String> collectTopLevelTrs(String html) {
        List<String> result = new List<String>();
        if (String.isBlank(html)) return result;
        String lower = html.toLowerCase();
        Integer pos = 0;
        Integer guard = 50;
        while (guard-- > 0) {
            Integer trStart = lower.indexOf('<tr', pos);
            if (trStart < 0) break;
            Integer trEnd = findMatchingTrEnd(lower, trStart);
            if (trEnd < 0) break;
            result.add(html.substring(trStart, trEnd));
            pos = trEnd;
        }
        return result;
    }

    /** True once any row shows the new multi-level grammar (a level attribute, or a pipe-delimited field list). */
    private static Boolean usesMultiLevelGrammar(List<String> trs) {
        for (String tr : trs) {
            if (hasGroupLevelAttr(tr)) return true;
            String marker = extractGroupField(tr);
            if (marker != null && marker.contains('|')) return true;
        }
        return false;
    }

    /**
     * Splits a <tbody> template into an ordered field list plus per-level header/subtotal
     * rows. Supports two grammars:
     *  - new, multi-level: the data row carries data-weave-group="FieldA|FieldB|…" (the
     *    authoritative, ordered field list); header/subtotal rows carry
     *    data-weave-group-level="N" to say which level they belong to, and are optional
     *    per level (omitted entirely when "show name"/"subtotal" is off for that level).
     *  - legacy, single-level: the heading <tr> (or the lone <tr>, when no heading is
     *    shown) carries data-weave-group="Field" with no level attribute — parsed exactly
     *    as before so every template saved prior to multi-level grouping renders unchanged.
     */
    private static GroupTemplateParts splitGroupTemplate(String bodyTemplate, String childObjectApiName) {
        GroupTemplateParts parts = new GroupTemplateParts();
        parts.rowTemplate = removeGroupTotalRows(stripGroupAttr(bodyTemplate));
        if (String.isBlank(bodyTemplate)) return parts;

        List<String> trs = collectTopLevelTrs(bodyTemplate);
        if (trs.isEmpty()) return parts;

        return usesMultiLevelGrammar(trs)
            ? splitGroupTemplateMultiLevel(trs, childObjectApiName)
            : splitGroupTemplateLegacy(trs, childObjectApiName);
    }

    /** Legacy single-level parse: heading <tr> (or lone <tr>), data <tr>, optional subtotal <tr>. */
    private static GroupTemplateParts splitGroupTemplateLegacy(List<String> trs, String childObjectApiName) {
        GroupTemplateParts parts = new GroupTemplateParts();

        String firstTr = trs[0];
        String marker = extractGroupField(firstTr);
        if (marker == null) {
            parts.rowTemplate = removeGroupTotalRows(stripGroupAttr(firstTr));
            return parts;
        }

        // A marker makes the first <tr> structural even when the field turns out to be
        // unusable — the heading is then dropped rather than repeated once per row.
        String groupField = isGroupFieldUsable(childObjectApiName, marker) ? marker : null;
        if (groupField != null) parts.fields.add(groupField);

        if (trs.size() < 2) {
            // Marker on the only row: group the rows, print no heading.
            parts.rowTemplate = removeGroupTotalRows(stripGroupAttr(firstTr));
            return parts;
        }

        parts.rowTemplate = trs[1];
        if (trs.size() >= 3 && isGroupTotalRow(trs[2])) {
            if (groupField != null) parts.subtotalByLevel.put(1, stripGroupTotalAttr(trs[2]));
        }
        if (groupField != null) parts.headerByLevel.put(1, stripGroupAttr(firstTr));
        return parts;
    }

    /**
     * New multi-level parse: zero or more header <tr>s (each data-weave-group-level="N"),
     * exactly one data <tr> (carries the authoritative field list), zero or more subtotal
     * <tr>s. The first <tr> with neither a level attribute nor the total attribute is the
     * data row; any further such row is ignored (defensive — a malformed template degrades
     * to using the first one found rather than throwing).
     */
    private static GroupTemplateParts splitGroupTemplateMultiLevel(List<String> trs, String childObjectApiName) {
        GroupTemplateParts parts = new GroupTemplateParts();
        String dataRow = null;

        for (String tr : trs) {
            if (isGroupTotalRow(tr)) continue;
            if (hasGroupLevelAttr(tr)) continue;
            if (dataRow == null) dataRow = tr;
        }

        if (dataRow == null) {
            parts.rowTemplate = removeGroupTotalRows(stripGroupAttr(String.join(trs, '')));
            return parts;
        }

        for (String tr : trs) {
            if (isGroupTotalRow(tr)) {
                Integer level = extractGroupLevel(tr);
                if (!parts.subtotalByLevel.containsKey(level)) {
                    parts.subtotalByLevel.put(level, stripGroupLevelAttr(stripGroupTotalAttr(tr)));
                }
            } else if (hasGroupLevelAttr(tr)) {
                Integer level = extractGroupLevel(tr);
                if (!parts.headerByLevel.containsKey(level)) {
                    parts.headerByLevel.put(level, stripGroupLevelAttr(stripGroupAttr(tr)));
                }
            }
        }

        List<String> fields = parseGroupFieldList(extractGroupField(dataRow), childObjectApiName);
        parts.fields = fields;
        parts.rowTemplate = stripGroupAttr(dataRow);

        // Keep only headers/subtotals whose level maps to a real, resolved field.
        Map<Integer, String> keptHeaders = new Map<Integer, String>();
        Map<Integer, String> keptSubtotals = new Map<Integer, String>();
        for (Integer lvl = 1; lvl <= fields.size(); lvl++) {
            if (parts.headerByLevel.containsKey(lvl)) keptHeaders.put(lvl, parts.headerByLevel.get(lvl));
            if (parts.subtotalByLevel.containsKey(lvl)) keptSubtotals.put(lvl, parts.subtotalByLevel.get(lvl));
        }
        parts.headerByLevel = keptHeaders;
        parts.subtotalByLevel = keptSubtotals;
        return parts;
    }

    // ── Utilities ─────────────────────────────────────────────────────────────

    /** Result of scanning a run of candidate <tr>s for a group template inline in a document. */
    private class InlineGroupScan {
        GroupTemplateParts parts = new GroupTemplateParts();
        Integer consumedCount = 0;
    }

    /**
     * Same grammar as splitGroupTemplate, but over a bounded run of candidate <tr>s pulled
     * from a live document (not an isolated <tbody>), so it also reports how many of those
     * rows actually belong to the group template — the rest must be left untouched.
     */
    private static InlineGroupScan scanInlineGroupTrs(List<String> candidateTrs, String childObjectApiName) {
        if (candidateTrs.isEmpty()) return new InlineGroupScan();
        return usesMultiLevelGrammar(candidateTrs)
            ? scanInlineGroupTrsMultiLevel(candidateTrs, childObjectApiName)
            : scanInlineGroupTrsLegacy(candidateTrs, childObjectApiName);
    }

    private static InlineGroupScan scanInlineGroupTrsLegacy(List<String> candidateTrs, String childObjectApiName) {
        InlineGroupScan scan = new InlineGroupScan();

        String firstTr = candidateTrs[0];
        String marker = extractGroupField(firstTr);
        if (marker == null) {
            scan.parts.rowTemplate = stripGroupAttr(firstTr);
            scan.consumedCount = 1;
            // No grouping: a following subtotal row has nothing to total, so it is
            // swallowed along with the row template rather than left to render literally.
            if (candidateTrs.size() >= 2 && isGroupTotalRow(candidateTrs[1])) {
                scan.consumedCount = 2;
            }
            return scan;
        }

        String groupField = isGroupFieldUsable(childObjectApiName, marker) ? marker : null;
        if (groupField != null) scan.parts.fields.add(groupField);

        if (candidateTrs.size() < 2) {
            scan.parts.rowTemplate = stripGroupAttr(firstTr);
            scan.consumedCount = 1;
            return scan;
        }

        scan.parts.rowTemplate = candidateTrs[1];
        scan.consumedCount = 2;
        if (groupField != null) scan.parts.headerByLevel.put(1, stripGroupAttr(firstTr));

        if (candidateTrs.size() >= 3 && isGroupTotalRow(candidateTrs[2])) {
            if (groupField != null) scan.parts.subtotalByLevel.put(1, stripGroupTotalAttr(candidateTrs[2]));
            scan.consumedCount = 3;
        }
        return scan;
    }

    private static InlineGroupScan scanInlineGroupTrsMultiLevel(List<String> candidateTrs, String childObjectApiName) {
        InlineGroupScan scan = new InlineGroupScan();

        Integer i = 0;
        while (i < candidateTrs.size()) {
            String tr = candidateTrs[i];
            if (isGroupTotalRow(tr)) break; // totals only come after the data row
            if (hasGroupLevelAttr(tr)) {
                Integer level = extractGroupLevel(tr);
                if (!scan.parts.headerByLevel.containsKey(level)) {
                    scan.parts.headerByLevel.put(level, stripGroupLevelAttr(stripGroupAttr(tr)));
                }
                i++;
                continue;
            }
            // First row that is neither a header nor a total = the data row.
            scan.parts.rowTemplate = stripGroupAttr(tr);
            i++;
            break;
        }
        scan.consumedCount = i;

        if (scan.parts.rowTemplate == null) {
            // Only header-shaped rows found, no data row — nothing usable here; leave
            // everything but the very first candidate row untouched.
            scan.parts = new GroupTemplateParts();
            scan.parts.rowTemplate = stripGroupAttr(candidateTrs[0]);
            scan.consumedCount = 1;
            return scan;
        }

        List<String> fields = parseGroupFieldList(extractGroupField(candidateTrs[i - 1]), childObjectApiName);
        scan.parts.fields = fields;

        while (i < candidateTrs.size() && isGroupTotalRow(candidateTrs[i])) {
            Integer level = extractGroupLevel(candidateTrs[i]);
            if (!scan.parts.subtotalByLevel.containsKey(level)) {
                scan.parts.subtotalByLevel.put(level, stripGroupLevelAttr(stripGroupTotalAttr(candidateTrs[i])));
            }
            i++;
        }
        scan.consumedCount = i;

        Map<Integer, String> keptHeaders = new Map<Integer, String>();
        Map<Integer, String> keptSubtotals = new Map<Integer, String>();
        for (Integer lvl = 1; lvl <= fields.size(); lvl++) {
            if (scan.parts.headerByLevel.containsKey(lvl)) keptHeaders.put(lvl, scan.parts.headerByLevel.get(lvl));
            if (scan.parts.subtotalByLevel.containsKey(lvl)) keptSubtotals.put(lvl, scan.parts.subtotalByLevel.get(lvl));
        }
        scan.parts.headerByLevel = keptHeaders;
        scan.parts.subtotalByLevel = keptSubtotals;
        return scan;
    }

    // ── Inline section rendering ──────────────────────────────────────────────

    /**
     * Finds {{Section.queryApiName}}<table>...</table> patterns in html,
     * executes the named query filtered to recordId, renders each row using the
     * extracted row template, and replaces the entire block with the rendered table.
     * Any remaining (unfound) {{Section.*}} tags are left for the merge resolver.
     */
    @SuppressWarnings('PMD.ApexSOQLInjection')
    private static String processInlineSections(
        String html,
        Id recordId,
        List<Weave_Template_Query__c> queries,
        String parentObjectApiName
    ) {
        if (String.isBlank(html) || queries == null || queries.isEmpty()) return html;

        // Check if any section tags exist at all
        if (!html.contains('{{Section.')) return html;

        // Build lookup: lowercase query API name → query record
        Map<String, Weave_Template_Query__c> queryByKey = new Map<String, Weave_Template_Query__c>();
        for (Weave_Template_Query__c q : queries) {
            if (!String.isBlank(q.Query_API_Name__c) && !String.isBlank(q.SOQL_Query__c) && !String.isBlank(q.Parent_Lookup_Field__c)) {
                queryByKey.put(q.Query_API_Name__c.toLowerCase(), q);
            }
        }
        if (queryByKey.isEmpty()) return html;

        // Process section tags — pattern: {{Section.key}} immediately followed by a <tr>…</tr>
        // row template inside the same table. Each iteration replaces the first match found.
        Boolean changed = true;
        Integer safetyLimit = 10;
        while (changed && safetyLimit-- > 0) {
            changed = false;
            Pattern sectionPat = Pattern.compile('(?i)\\{\\{Section\\.([^}]+)\\}\\}');
            Matcher sm = sectionPat.matcher(html);
            if (!sm.find()) break;

            String sectionKey = sm.group(1);
            Weave_Template_Query__c q = queryByKey.get(sectionKey.toLowerCase());
            if (q == null) {
                // No matching query — remove the tag so the merge resolver doesn't see it
                html = html.substring(0, sm.start()) + html.substring(sm.end());
                changed = true;
                continue;
            }

            Integer sectionStart = sm.start();
            Integer sectionEnd   = sm.end();

            // Find the row template: the first <tr>…</tr> after the section tag
            String lowerHtml = html.toLowerCase();
            Integer trStart = lowerHtml.indexOf('<tr', sectionEnd);
            if (trStart < 0 || trStart - sectionEnd > 2000) {
                // No row template found — remove the section tag and move on
                html = html.substring(0, sectionStart) + html.substring(sectionEnd);
                changed = true;
                continue;
            }
            Integer trEnd = findMatchingTrEnd(lowerHtml, trStart);
            if (trEnd < 0) {
                html = html.substring(0, sectionStart) + html.substring(sectionEnd);
                changed = true;
                continue;
            }

            // Collect the run of <tr>s starting here (bounded, same-<tbody>) that the group
            // template (single- or multi-level, or just one ungrouped data row) may claim.
            List<Integer> trEnds = new List<Integer>();
            List<String> candidateTrs = new List<String>();
            Integer scanPos = trStart;
            Integer scanGuard = 10;
            while (scanGuard-- > 0) {
                Integer bodyClose = lowerHtml.indexOf('</tbody', scanPos);
                if (scanPos != trStart) {
                    Integer nextStart = lowerHtml.indexOf('<tr', scanPos);
                    if (nextStart < 0 || (bodyClose >= 0 && nextStart > bodyClose)) break;
                    scanPos = nextStart;
                }
                Integer tEnd = findMatchingTrEnd(lowerHtml, scanPos);
                if (tEnd < 0) break;
                candidateTrs.add(html.substring(scanPos, tEnd));
                trEnds.add(tEnd);
                scanPos = tEnd;
            }

            String childObjectApiName = extractObjectName(q.SOQL_Query__c);
            InlineGroupScan scan = scanInlineGroupTrs(candidateTrs, childObjectApiName);
            Integer blockEnd = scan.consumedCount > 0 ? trEnds[scan.consumedCount - 1] : trEnd;

            // Execute query filtered to this record and render the group template (or plain
            // rows, when ungrouped) once per matching record
            String renderedRows = '';
            if (!String.isBlank(childObjectApiName)) {
                try {
                    List<SObject> rows = fetchQueryRows(q, recordId);
                    computeAggs(q.Query_API_Name__c, childObjectApiName, rows);
                    if (rows != null && !rows.isEmpty()) {
                        renderedRows = renderGroupedRows(
                            rows, scan.parts, q.Query_API_Name__c, childObjectApiName,
                            parentObjectApiName, null
                        );
                    }
                } catch (Exception ignored) {}
            }

            // Replace {{Section.xxx}} + row template with N rendered rows (or nothing if no data)
            html = html.substring(0, sectionStart) + renderedRows + html.substring(blockEnd);
            changed = true;
        }
        return html;
    }

    /**
     * Replaces each {{Images.apiName}} tag with the pre-rendered record-image gallery HTML
     * (raw) resolved by WeaveRecordImageResolver. Unmatched tags are stripped so they never
     * leak into the email/PDF. Runs before merge resolution.
     */
    private static String processImageSections(String html) {
        if (String.isBlank(html) || !html.contains('{{Images.')) return html;
        Map<String, String> galleries = activeImageGalleries != null
            ? activeImageGalleries : new Map<String, String>();
        Matcher m = Pattern.compile('(?i)\\{\\{Images\\.([^}]+)\\}\\}').matcher(html);
        String out = '';
        Integer last = 0;
        while (m.find()) {
            out += html.substring(last, m.start());
            String key = m.group(1).trim().toLowerCase();
            String gallery = galleries.get(key);
            if (gallery != null) out += gallery;
            last = m.end();
        }
        out += html.substring(last);
        return out;
    }

    private static Integer findMatchingTrEnd(String lowerHtml, Integer trStart) {
        Integer depth = 0;
        Integer pos = trStart;
        while (pos < lowerHtml.length()) {
            Integer nextOpen  = lowerHtml.indexOf('<tr', pos);
            Integer nextClose = lowerHtml.indexOf('</tr', pos);
            if (nextOpen >= 0 && (nextClose < 0 || nextOpen < nextClose)) {
                depth++;
                pos = nextOpen + 3;
            } else if (nextClose >= 0) {
                depth--;
                Integer closeEnd = lowerHtml.indexOf('>', nextClose) + 1;
                if (depth == 0) return closeEnd;
                pos = closeEnd > nextClose ? closeEnd : nextClose + 4;
            } else {
                break;
            }
        }
        return -1;
    }

    private static Integer findMatchingTableEnd(String lowerHtml, Integer tableStart) {
        Integer depth = 0;
        Integer pos = tableStart;
        while (pos < lowerHtml.length()) {
            Integer nextOpen  = lowerHtml.indexOf('<table', pos);
            Integer nextClose = lowerHtml.indexOf('</table', pos);
            if (nextOpen >= 0 && (nextClose < 0 || nextOpen < nextClose)) {
                depth++;
                pos = nextOpen + 6;
            } else if (nextClose >= 0) {
                depth--;
                Integer closeEnd = lowerHtml.indexOf('>', nextClose) + 1;
                if (depth == 0) return closeEnd;
                pos = closeEnd > nextClose ? closeEnd : nextClose + 8;
            } else {
                break;
            }
        }
        return -1;
    }

    // ── SOQL helpers ──────────────────────────────────────────────────────────

    @SuppressWarnings('PMD.ApexSOQLInjection')
    private static String injectParentFilter(String storedSoql, String parentLookupField) {
        // Insert WHERE clause + WITH USER_MODE before ORDER BY / LIMIT / GROUP BY
        String upper = storedSoql.toUpperCase();
        Integer insertAt = -1;
        for (String keyword : new List<String>{ 'ORDER BY', 'LIMIT', 'GROUP BY', 'HAVING' }) {
            Integer pos = upper.indexOf(keyword);
            if (pos >= 0 && (insertAt < 0 || pos < insertAt)) {
                insertAt = pos;
            }
        }
        // parentLookupField is validated by assertValidField before this call
        Boolean hasWhere = upper.indexOf(' WHERE ') >= 0;
        String filter = hasWhere
            ? ' AND ' + parentLookupField + ' = :recordId WITH USER_MODE'
            : ' WHERE ' + parentLookupField + ' = :recordId WITH USER_MODE';
        if (insertAt < 0) {
            return storedSoql.trim() + filter;
        }
        return storedSoql.substring(0, insertAt).trim() + filter + ' ' + storedSoql.substring(insertAt).trim();
    }

    @SuppressWarnings('PMD.ApexSOQLInjection')
    private static String injectParentFilterIN(String storedSoql, String parentLookupField) {
        String upper = storedSoql.toUpperCase();
        Integer insertAt = -1;
        for (String keyword : new List<String>{ 'ORDER BY', 'LIMIT', 'GROUP BY', 'HAVING' }) {
            Integer pos = upper.indexOf(keyword);
            if (pos >= 0 && (insertAt < 0 || pos < insertAt)) insertAt = pos;
        }
        Boolean hasWhere = upper.indexOf(' WHERE ') >= 0;
        String filter = hasWhere
            ? ' AND ' + parentLookupField + ' IN :parentRowIds WITH USER_MODE'
            : ' WHERE ' + parentLookupField + ' IN :parentRowIds WITH USER_MODE';
        if (insertAt < 0) return storedSoql.trim() + filter;
        return storedSoql.substring(0, insertAt).trim() + filter + ' ' + storedSoql.substring(insertAt).trim();
    }

    @SuppressWarnings('PMD.ApexSOQLInjection')
    private static Map<Id, List<SObject>> fetchChildRows(
        String storedSoql, String parentLookupField, Set<Id> parentRowIds
    ) {
        Map<Id, List<SObject>> result = new Map<Id, List<SObject>>();
        if (String.isBlank(storedSoql) || String.isBlank(parentLookupField) || parentRowIds == null || parentRowIds.isEmpty()) {
            return result;
        }
        String childObjectApiName = extractObjectName(storedSoql);
        if (String.isBlank(childObjectApiName)) return result;
        try {
            GenericDynamicQueryService.assertValidField(childObjectApiName, parentLookupField);
            storedSoql = injectSelectField(storedSoql, childObjectApiName, 'CurrencyIsoCode');
            String finalSoql = injectParentFilterIN(storedSoql, parentLookupField);
            List<SObject> allRows = Database.query(finalSoql);
            for (SObject row : allRows) {
                try {
                    Id pId = (Id) row.get(parentLookupField);
                    if (!result.containsKey(pId)) result.put(pId, new List<SObject>());
                    result.get(pId).add(row);
                } catch (Exception ignored) {}
            }
        } catch (Exception ignored) {}
        return result;
    }

    private static String buildSimpleTableHtml(List<SObject> rows, String soql) {
        if (rows == null || rows.isEmpty() || String.isBlank(soql)) return '';
        Matcher m = Pattern.compile('(?i)SELECT\\s+(.+?)\\s+FROM').matcher(soql);
        if (!m.find()) return '';
        List<String> fields = new List<String>();
        for (String f : m.group(1).split(',')) {
            String trimmed = f.trim();
            if (String.isNotBlank(trimmed)) fields.add(trimmed);
        }
        if (fields.isEmpty()) return '';
        String html = '<table style="width:100%;border-collapse:collapse;font-size:12px;">';
        html += '<thead><tr>';
        for (String f : fields) {
            html += '<th style="border:1px solid #ddd;padding:4px;text-align:left;">' + f + '</th>';
        }
        html += '</tr></thead><tbody>';
        for (SObject row : rows) {
            html += '<tr>';
            for (String f : fields) {
                Object val;
                try { val = row.get(f); } catch (Exception ignored) { val = null; }
                html += '<td style="border:1px solid #ddd;padding:4px;">' + (val != null ? String.valueOf(val) : '') + '</td>';
            }
            html += '</tr>';
        }
        html += '</tbody></table>';
        return html;
    }

    private static String extractObjectName(String soql) {
        if (String.isBlank(soql)) return null;
        Matcher m = Pattern.compile('(?i)\\bFROM\\s+(\\w+)').matcher(soql);
        return m.find() ? m.group(1) : null;
    }

    /**
     * Adds fieldApiName to an admin-authored SOQL's SELECT list when the object exposes it
     * and it isn't already selected — used to pull in CurrencyIsoCode (multi-currency orgs
     * only; isReadableField is false everywhere else) so child rows can format their own
     * currency fields in their own currency.
     */
    private static String injectSelectField(String soql, String objectApiName, String fieldApiName) {
        if (String.isBlank(soql) || !GenericDynamicQueryService.isReadableField(objectApiName, fieldApiName)) {
            return soql;
        }
        Matcher m = Pattern.compile('(?i)SELECT\\s+(.+?)\\s+FROM').matcher(soql);
        if (!m.find()) return soql;
        String selectList = m.group(1);
        for (String f : selectList.split(',')) {
            if (f.trim().equalsIgnoreCase(fieldApiName)) return soql;
        }
        return soql.substring(0, m.end(1)) + ', ' + fieldApiName + soql.substring(m.end(1));
    }

    private static String stripHtml(String input) {
        if (input == null) return '';
        String plain = input.replaceAll('(?i)<br\\s*/?>', '\n');
        plain = plain.replaceAll('<[^>]+>', '');
        plain = plain.replace('&nbsp;', ' ').replace('&amp;', '&')
                     .replace('&lt;', '<').replace('&gt;', '>')
                     .replace('&quot;', '"').replace('&#39;', '\'');
        return plain;
    }

    // ── Brand helpers ─────────────────────────────────────────────────────────

    private static Weave_Brand__c loadBrand(Id brandId, Boolean enforceActive) {
        List<Weave_Brand__c> brands = [
            SELECT Id, API_Name__c, Display_Name__c, Primary_Color__c, Secondary_Color__c, Logo_URL__c,
                Physical_Address__c, Unsubscribe_URL__c, Unsubscribe_Label__c,
                Header_HTML__c, Footer_HTML__c, Status__c, Contact_Email__c, Contact_Phone__c
            FROM Weave_Brand__c
            WHERE Id = :brandId
            WITH USER_MODE
            LIMIT 1
        ];
        if (brands.isEmpty()) return null;
        if (enforceActive && brands[0].Status__c != 'Active') return null;
        return brands[0];
    }

    private static String resolveBrandMergeTags(String html, Weave_Brand__c brand) {
        if (String.isBlank(html) || brand == null) return '';
        String result = html;
        result = result.replace('{{Brand.PrimaryColor}}',   brand.Primary_Color__c   ?? '');
        result = result.replace('{{Brand.SecondaryColor}}', brand.Secondary_Color__c ?? '');
        result = result.replace('{{Brand.LogoUrl}}',        brand.Logo_URL__c        ?? '');
        result = result.replace('{{Brand.DisplayName}}',    brand.Display_Name__c    ?? '');
        result = result.replace('{{Brand.PhysicalAddress}}',brand.Physical_Address__c ?? '');
        result = result.replace('{{Brand.ContactEmail}}',   brand.Contact_Email__c   ?? '');
        result = result.replace('{{Brand.ContactPhone}}',   brand.Contact_Phone__c   ?? '');
        String unsubLink = '';
        if (String.isNotBlank(brand.Unsubscribe_URL__c)) {
            String label = String.isBlank(brand.Unsubscribe_Label__c) ? 'Unsubscribe' : brand.Unsubscribe_Label__c;
            unsubLink = '<a href="' + brand.Unsubscribe_URL__c + '">' + label + '</a>';
        }
        result = result.replace('{{Brand.UnsubscribeLink}}', unsubLink);
        // Brand header/footer are concatenated into the output after region assembly and never
        // reach GenericMergeFieldResolver, so global tags have to be resolved here.
        result = WeaveGlobalMergeTags.resolve(result);
        return result;
    }

    // ── Canvas rendering ──────────────────────────────────────────────────────

    public static RenderedEmailDTO renderCanvas(Id templateId, Id recordId) {
        return renderCanvas(templateId, recordId, true);
    }

    public static RenderedEmailDTO renderCanvas(Id templateId, Id recordId, Boolean enforceActive) {
        if (templateId == null) throw WeaveErrors.fail('Template Id is required.');
        if (recordId == null) throw WeaveErrors.fail('Record Id is required.');

        Weave_Template_Config__c template = enforceActive ? loadTemplate(templateId) : loadTemplateForPreview(templateId);
        List<Weave_Template_Component__c> components = loadComponents(templateId);
        List<Weave_Template_Query__c> queries = loadQueries(templateId);

        SObject parentRecord = loadParentRecord(template, components, recordId);
        showCurrencySymbol = template.Show_Currency_Symbol__c != false;
        loadCtasAndConditionals(templateId);
        GenericMergeFieldResolver.MergeContext context = buildContext(parentRecord, template.Parent_Object_API_Name__c);
        context.renderHtmlFormattedFields = true;

        // Determine page dimensions. Pdf_Page_Size__c / Page_Orientation__c are the single
        // source of truth — the same fields WeavePdfService.resolvePageSizeProperty() uses —
        // so the on-screen canvas and the generated PDF always agree on page geometry.
        Boolean landscape = false;
        Decimal pageW = 8.5;
        Decimal pageH = 11.0;
        try {
            String pageSize = template.Pdf_Page_Size__c;
            String orient = String.isNotBlank(template.Page_Orientation__c)
                ? template.Page_Orientation__c
                : template.Canvas_Orientation__c;
            if (pageSize == 'Legal')       { pageW = 8.5;  pageH = 14.0;  }
            else if (pageSize == 'A4')     { pageW = 8.27; pageH = 11.69; }
            else if (pageSize == 'A3')     { pageW = 11.69; pageH = 16.54; }
            else if (pageSize == 'A5')     { pageW = 5.83; pageH = 8.27;  }
            else if (pageSize == 'Custom' && template.Pdf_Page_Width_In__c != null && template.Pdf_Page_Height_In__c != null) {
                pageW = template.Pdf_Page_Width_In__c;
                pageH = template.Pdf_Page_Height_In__c;
            }
            if (orient == 'Landscape') { Decimal tmp = pageW; pageW = pageH; pageH = tmp; landscape = true; }
        } catch (Exception ex) {
            // Fields not yet deployed — use Letter portrait defaults
            System.debug(LoggingLevel.WARN, 'Page size/orientation fields unavailable (using defaults): ' + ex.getMessage());
        }

        Id resolvedBrandId = WeaveBrandService.resolveBrandForRecord(templateId, template.Brand__c, parentRecord);
        activeBrand = resolvedBrandId != null ? loadBrand(resolvedBrandId, enforceActive) : null;
        if (activeBrand != null) context.aliasValues.put('ActiveBrand', activeBrand.API_Name__c);
        activeImageGalleries = WeaveRecordImageResolver.renderGalleries(templateId, recordId);

        // Group canvas components by page
        Map<Integer, List<Weave_Template_Component__c>> byPage = new Map<Integer, List<Weave_Template_Component__c>>();
        for (Weave_Template_Component__c c : components) {
            if (c.Canvas_Mode__c != true) continue;
            Integer pg = c.Canvas_Page__c != null ? c.Canvas_Page__c.intValue() : 1;
            if (!byPage.containsKey(pg)) byPage.put(pg, new List<Weave_Template_Component__c>());
            byPage.get(pg).add(c);
        }
        if (byPage.isEmpty()) {
            // No canvas components — fall back to email rendering
            return renderEmail(templateId, recordId, enforceActive);
        }

        List<Integer> pageNums = new List<Integer>(byPage.keySet());
        pageNums.sort();

        List<String> pageDivs = new List<String>();
        for (Integer pg : pageNums) {
            if (!pageDivs.isEmpty()) pageDivs.add('<div class="weave-page-break"></div>');
            String pageHtml = '<div style="position:relative;width:' + pageW + 'in;height:' + pageH + 'in;overflow:hidden;page-break-inside:avoid;">';
            for (Weave_Template_Component__c c : byPage.get(pg)) {
                Decimal x = c.Canvas_X__c != null ? c.Canvas_X__c : 0;
                Decimal y = c.Canvas_Y__c != null ? c.Canvas_Y__c : 0;
                Decimal w = c.Canvas_W__c != null ? c.Canvas_W__c : 1;
                Decimal h = c.Canvas_H__c != null ? c.Canvas_H__c : 0.5;
                String boxStyle = 'position:absolute;left:' + x + 'in;top:' + y + 'in;width:' + w + 'in;height:' + h + 'in;overflow:hidden;';
                String innerHtml = renderComponent(c, parentRecord, template.Parent_Object_API_Name__c, recordId, context, queries);
                pageHtml += '<div style="' + boxStyle + '">' + (innerHtml != null ? innerHtml : '') + '</div>';
            }
            pageHtml += '</div>';
            pageDivs.add(pageHtml);
        }

        String canvasHtml = resolveSignerBlock(String.join(pageDivs, '\n'), null);

        // Apply brand header/footer — wrap in weave-pdf-header/footer classes so the PDF
        // wrapper can position them as fixed elements (repeating on every page) rather than
        // placing them in the document flow where they would push the canvas page off the PDF boundary.
        Weave_Brand__c brand = activeBrand;
        String brandHeader = brand != null ? resolveBrandMergeTags(brand.Header_HTML__c, brand) : '';
        String brandFooter = brand != null ? resolveBrandMergeTags(brand.Footer_HTML__c, brand) : '';

        // On a canvas template the brand header/footer are page furniture by definition — the
        // canvas pages are absolutely positioned and edge-to-edge, so anything left in the flow
        // would push them off the page boundary. Any {{#PageHeader}} / {{#PageFooter}} blocks the
        // author wrote inside a canvas component join them.
        WeavePageFurniture.Parts authored = WeavePageFurniture.extract(canvasHtml);
        WeavePageFurniture.Parts parts = new WeavePageFurniture.Parts(
            authored.body,
            brandHeader + authored.header,
            brandFooter + authored.footer
        );
        String fullHtml = WeavePageFurniture.assemble(parts);

        String subject  = String.isNotBlank(template.Subject_Template__c)
            ? GenericMergeFieldResolver.resolveTemplate(template.Subject_Template__c, buildContext(parentRecord, template.Parent_Object_API_Name__c))
            : template.Name;

        RenderedEmailDTO canvasResult = new RenderedEmailDTO(subject, fullHtml, stripHtml(fullHtml));
        canvasResult.resolvedBrandId = resolvedBrandId;
        return canvasResult;
    }

    // ── Signer block resolution ───────────────────────────────────────────────

    /**
     * Resolves {{#Signers}}...{{/Signers}} blocks in html.
     * When signers is null/empty, strips the block entirely (preview/email contexts).
     * When signers is provided, repeats the inner template once per signer.
     * Inner tags: {{Name}}, {{Role}}, {{Email}}, {{Status}}, {{SignedDate}}, {{IP}}
     */
    public static String resolveSignerBlock(String html, List<Weave_Signer__c> signers) {
        if (String.isBlank(html) || !html.contains('{{#Signers}}')) return html;
        Pattern pat = Pattern.compile('(?s)\\{\\{#Signers\\}\\}(.*?)\\{\\{/Signers\\}\\}');
        Matcher m = pat.matcher(html);
        String result = html;
        while (m.find()) {
            String fullMatch   = m.group(0);
            String rowTemplate = m.group(1);
            String replacement = '';
            if (signers != null && !signers.isEmpty()) {
                for (Weave_Signer__c s : signers) {
                    replacement += rowTemplate
                        .replace('{{Name}}',       escHtml(s.Name))
                        .replace('{{Role}}',       escHtml(s.Role__c))
                        .replace('{{Email}}',      escHtml(s.Email__c))
                        .replace('{{Status}}',     escHtml(s.Status__c))
                        .replace('{{SignedDate}}',  s.Signed_At__c != null ? s.Signed_At__c.format('MMM d, yyyy h:mm a') : '')
                        .replace('{{IP}}',         escHtml(s.IP_Address__c));
                }
            }
            result = result.replace(fullMatch, replacement);
        }
        return result;
    }

    private static String escHtml(String s) { return s != null ? s.escapeHtml4() : ''; }

    // ── CTA & Conditional resolution ─────────────────────────────────────────

    private static void loadCtasAndConditionals(Id templateId) {
        activeCtas = new Map<String, Weave_Template_CTA__c>();
        activeConditionals = new Map<String, Weave_Template_Conditional__c>();
        queryRowCache = new Map<String, List<SObject>>();
        activeQueryByKey = new Map<String, Weave_Template_Query__c>();
        activeRenderContext = null;
        activeRecordId = null;
        for (Weave_Template_CTA__c cta : [
            SELECT Id, API_Name__c, Label__c, URL__c, Background_Color__c, Text_Color__c,
                Border_Radius__c, Alignment__c, Font_Size__c
            FROM Weave_Template_CTA__c
            WHERE Weave_Template_Config__c = :templateId
            WITH USER_MODE
        ]) {
            activeCtas.put(cta.API_Name__c.toLowerCase(), cta);
        }
        for (Weave_Template_Conditional__c cond : [
            SELECT Id, API_Name__c, Condition_Type__c, Field_Path__c, Operator__c,
                Compare_Value__c, True_Content__c, False_Content__c
            FROM Weave_Template_Conditional__c
            WHERE Weave_Template_Config__c = :templateId
            WITH USER_MODE
        ]) {
            activeConditionals.put(cond.API_Name__c.toLowerCase(), cond);
        }
    }

    private static final Pattern CTA_TAG_PATTERN = Pattern.compile('\\{\\{CTA\\.([A-Za-z_][A-Za-z0-9_]*)\\}\\}');

    private static String resolveCtaTags(String html) {
        if (String.isBlank(html) || activeCtas == null || activeCtas.isEmpty() || !html.contains('{{CTA.')) return html;
        Matcher m = CTA_TAG_PATTERN.matcher(html);
        while (m.find()) {
            String apiName = m.group(1);
            Weave_Template_CTA__c cta = activeCtas.get(apiName.toLowerCase());
            if (cta != null) {
                html = html.replace(m.group(0), buildCtaHtml(cta));
            }
        }
        return html;
    }

    private static String buildCtaHtml(Weave_Template_CTA__c cta) {
        String bgColor = String.isNotBlank(cta.Background_Color__c) ? cta.Background_Color__c : '#1f5f5b';
        String textColor = String.isNotBlank(cta.Text_Color__c) ? cta.Text_Color__c : '#ffffff';
        Integer borderRadius = cta.Border_Radius__c != null ? cta.Border_Radius__c.intValue() : 6;
        Integer fontSize = cta.Font_Size__c != null ? cta.Font_Size__c.intValue() : 14;
        String align = String.isNotBlank(cta.Alignment__c) ? cta.Alignment__c.toLowerCase() : 'center';
        String label = String.isNotBlank(cta.Label__c) ? cta.Label__c.escapeHtml4() : '';
        String url = String.isNotBlank(cta.URL__c) ? cta.URL__c : '#';

        return '<table role="presentation" cellpadding="0" cellspacing="0" border="0" style="margin:0 '
            + (align == 'center' ? 'auto' : (align == 'right' ? '0 0 auto' : 'auto 0 0'))
            + ';" align="' + align + '"><tr><td style="background-color:' + bgColor
            + ';border-radius:' + borderRadius + 'px;padding:10px 24px;text-align:center;">'
            + '<a href="' + url + '" target="_blank" style="color:' + textColor
            + ';font-size:' + fontSize + 'px;font-weight:600;text-decoration:none;display:inline-block;">'
            + label + '</a></td></tr></table>';
    }

    private static final Pattern COND_TAG_PATTERN = Pattern.compile('\\{\\{Conditional\\.([A-Za-z_][A-Za-z0-9_]*)\\}\\}');
    private static final Pattern BLOCK_COND_OPEN = Pattern.compile('\\{\\{#Conditional\\.([A-Za-z_][A-Za-z0-9_]*)\\}\\}');

    /** The query row a template is being rendered for; null at component scope. */
    private class RowScope {
        String queryKey;
        String queryApiName;
        SObject row;
        RowScope(String queryApiName, SObject row) {
            this.queryApiName = queryApiName;
            this.queryKey = queryApiName != null ? queryApiName.toLowerCase() : null;
            this.row = row;
        }
    }

    /** Remembers the parent context, record and queries of the render in progress. */
    private static void registerRenderScope(
        GenericMergeFieldResolver.MergeContext context,
        Id recordId,
        List<Weave_Template_Query__c> queries
    ) {
        activeRenderContext = context;
        if (activeRecordId != recordId) queryRowCache = new Map<String, List<SObject>>();
        activeRecordId = recordId;
        activeQueryByKey = new Map<String, Weave_Template_Query__c>();
        if (queries == null) return;
        for (Weave_Template_Query__c q : queries) {
            if (String.isNotBlank(q.Query_API_Name__c)) activeQueryByKey.put(q.Query_API_Name__c.toLowerCase(), q);
        }
    }

    /** Runs a top-level query for the record being rendered, once per render. Throws on bad SOQL. */
    @SuppressWarnings('PMD.ApexSOQLInjection')
    private static List<SObject> fetchQueryRows(Weave_Template_Query__c q, Id recordId) {
        String key = q.Query_API_Name__c != null ? q.Query_API_Name__c.toLowerCase() : null;
        if (key != null && queryRowCache.containsKey(key)) return queryRowCache.get(key);
        String childObjectApiName = extractObjectName(q.SOQL_Query__c);
        GenericDynamicQueryService.assertValidField(childObjectApiName, q.Parent_Lookup_Field__c);
        String soqlWithCurrency = injectSelectField(q.SOQL_Query__c, childObjectApiName, 'CurrencyIsoCode');
        String finalSoql = injectParentFilter(soqlWithCurrency, q.Parent_Lookup_Field__c);
        List<SObject> rows = Database.query(finalSoql);
        if (rows == null) rows = new List<SObject>();
        if (key != null) queryRowCache.put(key, rows);
        return rows;
    }

    /** Rows of a query for conditional evaluation; empty (never an exception) when unavailable. */
    private static List<SObject> rowsForConditional(String queryKey) {
        if (queryRowCache.containsKey(queryKey)) return queryRowCache.get(queryKey);
        Weave_Template_Query__c q = activeQueryByKey.get(queryKey);
        if (q == null || activeRecordId == null
            || String.isBlank(q.SOQL_Query__c) || String.isBlank(q.Parent_Lookup_Field__c)) {
            return new List<SObject>();
        }
        try {
            return fetchQueryRows(q, activeRecordId);
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN, 'Conditional could not load rows for ' + queryKey + ': ' + e.getMessage());
            queryRowCache.put(queryKey, new List<SObject>());
            return queryRowCache.get(queryKey);
        }
    }

    private static String resolveConditionalTags(String html, GenericMergeFieldResolver.MergeContext context) {
        return resolveConditionalTags(html, context, null);
    }

    /**
     * Expands {{#Conditional.X}}…{{/Conditional.X}} blocks and {{Conditional.X}} tags. Content a
     * conditional inserts may hold further conditionals, so repeat up to MAX_CONDITIONAL_DEPTH.
     * Unknown names render as nothing rather than leaking the raw tag.
     */
    private static String resolveConditionalTags(
        String html,
        GenericMergeFieldResolver.MergeContext context,
        RowScope scope
    ) {
        if (String.isBlank(html) || !html.contains('Conditional.')) return html;
        for (Integer depth = 0; depth < MAX_CONDITIONAL_DEPTH; depth++) {
            Boolean hasBlock = html.contains('{{#Conditional.');
            Boolean hasTag = html.contains('{{Conditional.');
            if (!hasBlock && !hasTag) break;
            if (hasBlock) html = resolveBlockConditionalTags(html, context, scope);
            if (html.contains('{{Conditional.')) html = resolveInlineConditionalTags(html, context, scope);
        }
        return html;
    }

    private static String resolveInlineConditionalTags(
        String html,
        GenericMergeFieldResolver.MergeContext context,
        RowScope scope
    ) {
        Matcher m = COND_TAG_PATTERN.matcher(html);
        String out = '';
        Integer lastEnd = 0;
        while (m.find()) {
            out += html.substring(lastEnd, m.start());
            Weave_Template_Conditional__c cond = activeConditionals != null
                ? activeConditionals.get(m.group(1).toLowerCase()) : null;
            if (cond == null) {
                System.debug(LoggingLevel.WARN, 'Unknown conditional: ' + m.group(1));
            } else {
                String content = evaluateConditionalRecord(cond, context, scope)
                    ? cond.True_Content__c : cond.False_Content__c;
                out += String.isNotBlank(content) ? content : '';
            }
            lastEnd = m.end();
        }
        return out + html.substring(lastEnd);
    }

    private static String resolveBlockConditionalTags(
        String html,
        GenericMergeFieldResolver.MergeContext context,
        RowScope scope
    ) {
        Integer guard = 50;
        Matcher m = BLOCK_COND_OPEN.matcher(html);
        while (guard-- > 0 && m.find()) {
            String apiName = m.group(1);
            String closeTag = '{{/Conditional.' + apiName + '}}';
            Integer closeIdx = html.indexOf(closeTag, m.end());
            String replacement;
            Integer blockEnd;
            if (closeIdx < 0) {
                // Unclosed block: drop the stray opening tag, keep the content
                replacement = '';
                blockEnd = m.end();
            } else {
                Weave_Template_Conditional__c cond = activeConditionals != null
                    ? activeConditionals.get(apiName.toLowerCase()) : null;
                if (cond == null) System.debug(LoggingLevel.WARN, 'Unknown block conditional: ' + apiName);
                Boolean show = cond != null && evaluateConditionalRecord(cond, context, scope);
                replacement = show ? html.substring(m.end(), closeIdx) : '';
                blockEnd = closeIdx + closeTag.length();
            }
            html = html.substring(0, m.start()) + replacement + html.substring(blockEnd);
            m = BLOCK_COND_OPEN.matcher(html);
        }
        return html;
    }

    /**
     * Evaluates a Weave_Template_Conditional__c, picking the data its Field_Path__c points at:
     *  - "<query>.Field" inside a row of that query        → that row
     *  - "<query>.Field" anywhere else                     → true when ANY row of the query
     *    passes (Falsy: when NO row has a value); a query with no rows is false (Falsy: true)
     *  - "Parent.Field" / "Field"                          → the parent record (inside a row a
     *    bare field is looked up on the row first)
     */
    private static Boolean evaluateConditionalRecord(
        Weave_Template_Conditional__c cond,
        GenericMergeFieldResolver.MergeContext context,
        RowScope scope
    ) {
        if (String.isBlank(cond.Field_Path__c)) return false;
        String path = cond.Field_Path__c.trim();
        String condType = String.isNotBlank(cond.Condition_Type__c) ? cond.Condition_Type__c : 'Truthy';

        String firstSegment = path.contains('.') ? path.substringBefore('.') : null;
        String queryKey = (firstSegment != null && firstSegment != 'Parent'
            && activeQueryByKey.containsKey(firstSegment.toLowerCase()))
            ? firstSegment.toLowerCase() : null;

        if (queryKey != null && (scope == null || scope.queryKey != queryKey)) {
            Weave_Template_Query__c q = activeQueryByKey.get(queryKey);
            Boolean anyTruthy = false;
            for (SObject row : rowsForConditional(queryKey)) {
                GenericMergeFieldResolver.MergeContext ctx =
                    conditionContext(context, new RowScope(q.Query_API_Name__c, row));
                if (condType == 'Falsy') {
                    if (GenericMergeFieldResolver.isTruthyValue(GenericMergeFieldResolver.resolveValue(path, ctx))) {
                        anyTruthy = true;
                        break;
                    }
                } else if (testConditional(cond, condType, path, ctx)) {
                    return true;
                }
            }
            return condType == 'Falsy' ? !anyTruthy : false;
        }
        return testConditional(cond, condType, path, conditionContext(context, scope));
    }

    private static Boolean testConditional(
        Weave_Template_Conditional__c cond,
        String condType,
        String path,
        GenericMergeFieldResolver.MergeContext ctx
    ) {
        Object val = GenericMergeFieldResolver.resolveValue(path, ctx);
        if (condType == 'Falsy') return !GenericMergeFieldResolver.isTruthyValue(val);
        if (condType == 'Expression' && String.isNotBlank(cond.Operator__c) && cond.Compare_Value__c != null) {
            return GenericMergeFieldResolver.compareValue(val, cond.Operator__c.trim(), cond.Compare_Value__c);
        }
        return GenericMergeFieldResolver.isTruthyValue(val);
    }

    /**
     * Context a condition is evaluated in: the real parent record (Parent.X), plus — when
     * scoped to a row — that row as the child record and under its query's alias.
     */
    private static GenericMergeFieldResolver.MergeContext conditionContext(
        GenericMergeFieldResolver.MergeContext context,
        RowScope scope
    ) {
        GenericMergeFieldResolver.MergeContext base = activeRenderContext != null ? activeRenderContext : context;
        if (scope == null) return base != null ? base : context;
        GenericMergeFieldResolver.MergeContext ctx = new GenericMergeFieldResolver.MergeContext();
        ctx.parentRecord = base != null ? base.parentRecord : null;
        ctx.parentObjectApiName = base != null ? base.parentObjectApiName : null;
        ctx.childRecord = scope.row;
        ctx.childObjectApiName = scope.row != null ? String.valueOf(scope.row.getSObjectType()) : null;
        ctx.aliasRecords = new Map<String, SObject>(base != null && base.aliasRecords != null
            ? base.aliasRecords : new Map<String, SObject>());
        if (String.isNotBlank(scope.queryApiName)) ctx.aliasRecords.put(scope.queryApiName, scope.row);
        ctx.aliasValues = base != null && base.aliasValues != null ? base.aliasValues : new Map<String, String>();
        return ctx;
    }

    // ── Rendered Email DTO ────────────────────────────────────────────────────

    public class RenderedEmailDTO {
        @AuraEnabled public String subject { get; set; }
        @AuraEnabled public String htmlBody { get; set; }
        @AuraEnabled public String plainTextBody { get; set; }
        /** The Weave_Brand__c actually resolved for this render (Brand Rules or the template's
            default), so downstream PDF rendering can reuse the same brand instead of re-deriving
            it from the template's default alone. Null when the template has no brand at all. */
        @AuraEnabled public Id resolvedBrandId { get; set; }

        public RenderedEmailDTO(String subject, String htmlBody, String plainTextBody) {
            this.subject = subject;
            this.htmlBody = htmlBody;
            this.plainTextBody = plainTextBody;
        }
    }
}
