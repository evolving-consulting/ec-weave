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

    /** Aggregate values for {{Agg.Query.FN.Field}} tags in the component being rendered,
        keyed by aggKey(). Reset per component by beginAggScope(). */
    private static Map<String, Object> aggValues = new Map<String, Object>();
    /** Display style for each computed aggregate; same keys as aggValues. */
    private static Map<String, String> aggStyles = new Map<String, String>();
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

        GenericMergeFieldResolver.MergeContext context = buildContext(parentRecord, template.Parent_Object_API_Name__c);
        context.renderHtmlFormattedFields = true;

        activeBrand = template.Brand__c != null ? loadBrand(template.Brand__c, enforceActive) : null;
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

        return new RenderedEmailDTO(subject, fullHtml, plainText);
    }

    // ── Load template ─────────────────────────────────────────────────────────

    private static Weave_Template_Config__c loadTemplate(Id templateId) {
        List<Weave_Template_Config__c> templates = [
            SELECT Id, Name, Status__c, Parent_Object_API_Name__c, Subject_Template__c, Subject_Variant_B__c,
                Default_From_Email__c, Allow_User_Edit_Before_Send__c, Store_Email_History__c, Brand__c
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
                Default_From_Email__c, Allow_User_Edit_Before_Send__c, Store_Email_History__c, Brand__c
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
        String finalSoql = injectParentFilter(storedSoql, parentLookupField);

        List<SObject> childRecords;
        try {
            childRecords = Database.query(finalSoql);
        } catch (QueryException e) {
            throw WeaveErrors.fail('Unable to execute query for Related Table component: ' + e.getMessage());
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

        // Grouping: the body template may hold a <tr data-weave-group="Field"> header row
        // ahead of the data row. { groupField, headerTemplate, rowTemplate }
        List<String> groupParts = splitGroupTemplate(rowTemplate, childObjectApiName);

        String tableHtml = tablePrefix
            + renderGroupedRows(
                childRecords, groupParts[1], groupParts[2], groupParts[3], groupParts[0],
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
            if (String.isBlank(c.HTML_Output__c)) continue;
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
        return paths;
    }

    private static void addConditionPath(Set<String> paths, String parentObjApi, String path) {
        String p = path.startsWith('Parent.') ? path.substringAfter('Parent.') : path;
        if (GenericDynamicQueryService.isValidFieldPath(parentObjApi, p)) paths.add(p);
    }

    /** Field names used in {{#IF expr}}, {{#unless expr}}, {{#Field}} and {{^Field}} conditions. */
    private static Set<String> extractConditionFieldPaths(String html) {
        Set<String> found = new Set<String>();
        if (String.isBlank(html) || !html.contains('{{')) return found;
        Matcher m = Pattern.compile('(?i)\\{\\{\\s*#(?:if|unless)\\s+([^}]+?)\\s*\\}\\}').matcher(html);
        while (m.find()) {
            Matcher f = Pattern.compile('([A-Za-z_][A-Za-z0-9_]*(?:\\.[A-Za-z_][A-Za-z0-9_]*)*)').matcher(m.group(1).replaceAll('\'[^\']*\'', ''));
            if (f.find()) found.add(f.group(1));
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
    }

    /**
     * Computes every requested aggregate for one query over the rows that query already
     * returned — no second SOQL, so a total can never disagree with the rendered rows.
     */
    private static void computeAggs(String queryApiName, String childObjectApiName, List<SObject> rows) {
        if (String.isBlank(queryApiName) || aggRequests == null || aggRequests.isEmpty()) return;
        List<AggSpec> specs = aggRequests.get(queryApiName.toLowerCase());
        if (specs == null || specs.isEmpty()) return;
        aggregateRows(specs, childObjectApiName, rows, aggValues, aggStyles);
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
        Map<String, String> outStyles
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
        if (!String.isBlank(queryApiName) && groupAggRequests != null) {
            List<AggSpec> specs = groupAggRequests.get(queryApiName.toLowerCase());
            if (specs != null && !specs.isEmpty()) {
                aggregateRows(specs, childObjectApiName, rowsInGroup, values, styles);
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
                        : GenericMergeFieldResolver.formatValue(val, style);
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
                        : GenericMergeFieldResolver.formatValue(val, style);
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

    // ── Related-list grouping: <tr data-weave-group="FieldPath"> ──────────────

    private static final Pattern GROUP_ATTR_PATTERN = Pattern.compile(
        '(?i)\\s*data-weave-group\\s*=\\s*"([^"]*)"'
    );
    private static final Pattern SAFE_FIELD_PATH = Pattern.compile(
        '^[A-Za-z][A-Za-z0-9_]*(\\.[A-Za-z][A-Za-z0-9_]*)*$'
    );

    /**
     * Reads the data-weave-group field path off a <tr> template. Returns null when the
     * attribute is absent or does not hold a safe field path, so a malformed marker
     * degrades to an ungrouped render instead of throwing.
     */
    private static String extractGroupField(String trHtml) {
        if (String.isBlank(trHtml)) return null;
        Matcher m = GROUP_ATTR_PATTERN.matcher(trHtml);
        if (!m.find()) return null;
        String path = m.group(1).trim();
        if (String.isBlank(path)) return null;
        return SAFE_FIELD_PATH.matcher(path).matches() ? path : null;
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

    /**
     * Renders rows grouped by groupField: one copy of headerTemplate per group (resolved
     * against the group's first row) followed by one copy of rowTemplate per row. With a
     * null groupField this is exactly the ungrouped loop, so existing templates are
     * unaffected.
     */
    private static String renderGroupedRows(
        List<SObject> rows,
        String headerTemplate,
        String rowTemplate,
        String subtotalTemplate,
        String groupField,
        String queryApiName,
        String childObjectApiName,
        String parentObjectApiName,
        Map<Id, GenericMergeFieldResolver.MergeContext> contextByRowId
    ) {
        String outHtml = '';
        if (rows == null || rows.isEmpty()) return outHtml;

        Boolean grouped = !String.isBlank(groupField);
        List<List<SObject>> groups = grouped
            ? groupRows(rows, groupField)
            : new List<List<SObject>>{ rows };

        for (List<SObject> rowGroup : groups) {
            if (rowGroup.isEmpty()) continue;
            if (grouped && !String.isBlank(headerTemplate)) {
                GenericMergeFieldResolver.MergeContext headerCtx =
                    rowContext(rowGroup[0], parentObjectApiName, contextByRowId);
                outHtml += GenericMergeFieldResolver.resolveTemplate(
                    GenericMergeFieldResolver.resolveConditionals(headerTemplate, headerCtx),
                    headerCtx
                );
            }
            for (SObject row : rowGroup) {
                GenericMergeFieldResolver.MergeContext rowCtx =
                    rowContext(row, parentObjectApiName, contextByRowId);
                outHtml += GenericMergeFieldResolver.resolveTemplate(
                    GenericMergeFieldResolver.resolveConditionals(rowTemplate, rowCtx),
                    rowCtx
                );
            }
            if (!String.isBlank(subtotalTemplate)) {
                // Totals for this block only, then the group's own merge tags (the heading
                // value, say) resolved against its first row.
                GenericMergeFieldResolver.MergeContext subCtx =
                    rowContext(rowGroup[0], parentObjectApiName, contextByRowId);
                String subtotal = processGroupAggTags(
                    subtotalTemplate, queryApiName, childObjectApiName, rowGroup
                );
                outHtml += GenericMergeFieldResolver.resolveTemplate(
                    GenericMergeFieldResolver.resolveConditionals(subtotal, subCtx),
                    subCtx
                );
            }
        }
        return outHtml;
    }

    /**
     * With no grouping, a following <tr data-weave-group-total> has nothing to total, so it
     * is swallowed with the row template. Returns the end of the block to replace.
     */
    private static Integer consumeUngroupedSubtotalRow(String lowerHtml, Integer trEnd) {
        Integer nextStart = lowerHtml.indexOf('<tr', trEnd);
        Integer bodyClose = lowerHtml.indexOf('</tbody', trEnd);
        Boolean inBody = nextStart >= 0 && (bodyClose < 0 || nextStart < bodyClose);
        if (!inBody) return trEnd;
        Integer nextEnd = findMatchingTrEnd(lowerHtml, nextStart);
        if (nextEnd < 0) return trEnd;
        return isGroupTotalRow(lowerHtml.substring(nextStart, nextEnd)) ? nextEnd : trEnd;
    }

    /** Pre-built context for a row (multi-level sections), else a fresh one. */
    private static GenericMergeFieldResolver.MergeContext rowContext(
        SObject row,
        String parentObjectApiName,
        Map<Id, GenericMergeFieldResolver.MergeContext> contextByRowId
    ) {
        if (contextByRowId != null && row.Id != null && contextByRowId.containsKey(row.Id)) {
            return contextByRowId.get(row.Id);
        }
        return buildContext(row, parentObjectApiName);
    }

    /**
     * Splits a <tbody> template into { groupField, headerTemplate, rowTemplate,
     * subtotalTemplate }. The heading <tr> carries data-weave-group, the subtotal <tr>
     * carries data-weave-group-total; either may be absent. A marker on the only <tr>
     * means "group the rows but print no heading".
     */
    private static List<String> splitGroupTemplate(String bodyTemplate, String childObjectApiName) {
        List<String> parts = new List<String>{
            null, null, removeGroupTotalRows(stripGroupAttr(bodyTemplate)), null
        };
        if (String.isBlank(bodyTemplate)) return parts;

        String lower = bodyTemplate.toLowerCase();
        Integer firstStart = lower.indexOf('<tr');
        if (firstStart < 0) return parts;
        Integer firstEnd = findMatchingTrEnd(lower, firstStart);
        if (firstEnd < 0) return parts;

        String firstTr = bodyTemplate.substring(firstStart, firstEnd);
        String marker = extractGroupField(firstTr);
        if (marker == null) return parts;

        // A marker makes the first <tr> structural even when the field turns out to be
        // unusable — the heading is then dropped rather than repeated once per row.
        String groupField = isGroupFieldUsable(childObjectApiName, marker) ? marker : null;

        Integer secondStart = lower.indexOf('<tr', firstEnd);
        Integer secondEnd = secondStart < 0 ? -1 : findMatchingTrEnd(lower, secondStart);
        if (secondStart < 0 || secondEnd < 0) {
            // Marker on the only row: group the rows, print no heading.
            return new List<String>{
                groupField, null, removeGroupTotalRows(stripGroupAttr(bodyTemplate)), null
            };
        }

        String dataRow = bodyTemplate.substring(secondStart, secondEnd);
        String subtotal = null;
        Integer thirdStart = lower.indexOf('<tr', secondEnd);
        Integer thirdEnd = thirdStart < 0 ? -1 : findMatchingTrEnd(lower, thirdStart);
        if (thirdEnd > 0) {
            String thirdTr = bodyTemplate.substring(thirdStart, thirdEnd);
            // A subtotal row only makes sense inside a group; drop it otherwise.
            if (isGroupTotalRow(thirdTr)) {
                subtotal = groupField == null ? null : stripGroupTotalAttr(thirdTr);
            }
        }

        return new List<String>{
            groupField,
            groupField == null ? null : stripGroupAttr(firstTr),
            dataRow,
            subtotal
        };
    }

    // ── Utilities ─────────────────────────────────────────────────────────────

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

            String rowTemplate = html.substring(trStart, trEnd);
            String groupField = null;
            String groupHeaderTemplate = null;
            String groupSubtotalTemplate = null;
            Integer blockEnd = trEnd;

            // Grouping: a <tr data-weave-group="Field"> is the group-header template and the
            // next <tr> in the same <tbody> is the data row. The marker on a lone <tr> means
            // "group the rows but print no header".
            String markerField = extractGroupField(rowTemplate);
            if (markerField != null) {
                // Structural either way: a marked <tr> is the heading template, dropped when
                // the field is unusable rather than repeated once per row.
                groupField = isGroupFieldUsable(extractObjectName(q.SOQL_Query__c), markerField)
                    ? markerField : null;
                Integer secondStart = lowerHtml.indexOf('<tr', trEnd);
                Integer bodyClose = lowerHtml.indexOf('</tbody', trEnd);
                Boolean sameBody = secondStart >= 0 && (bodyClose < 0 || secondStart < bodyClose);
                Integer secondEnd = sameBody ? findMatchingTrEnd(lowerHtml, secondStart) : -1;
                if (secondEnd > 0) {
                    groupHeaderTemplate = groupField == null ? null : stripGroupAttr(rowTemplate);
                    rowTemplate = html.substring(secondStart, secondEnd);
                    blockEnd = secondEnd;

                    // Optional third <tr data-weave-group-total> — one subtotal per group.
                    Integer thirdStart = lowerHtml.indexOf('<tr', secondEnd);
                    Integer thirdBodyClose = lowerHtml.indexOf('</tbody', secondEnd);
                    Boolean thirdInBody = thirdStart >= 0
                        && (thirdBodyClose < 0 || thirdStart < thirdBodyClose);
                    Integer thirdEnd = thirdInBody ? findMatchingTrEnd(lowerHtml, thirdStart) : -1;
                    if (thirdEnd > 0) {
                        String thirdTr = html.substring(thirdStart, thirdEnd);
                        if (isGroupTotalRow(thirdTr)) {
                            // Consumed either way, so an unusable group field drops it
                            // instead of leaking a stray totals row.
                            groupSubtotalTemplate = groupField == null
                                ? null : stripGroupTotalAttr(thirdTr);
                            blockEnd = thirdEnd;
                        }
                    }
                } else {
                    rowTemplate = stripGroupAttr(rowTemplate);
                }
            } else {
                rowTemplate = stripGroupAttr(rowTemplate);
                blockEnd = consumeUngroupedSubtotalRow(lowerHtml, trEnd);
            }

            // Execute query filtered to this record and render one copy of rowTemplate per row
            String renderedRows = '';
            String childObjectApiName = extractObjectName(q.SOQL_Query__c);
            if (!String.isBlank(childObjectApiName)) {
                try {
                    GenericDynamicQueryService.assertValidField(childObjectApiName, q.Parent_Lookup_Field__c);
                    String finalSoql = injectParentFilter(q.SOQL_Query__c, q.Parent_Lookup_Field__c);
                    List<SObject> rows = Database.query(finalSoql);
                    computeAggs(q.Query_API_Name__c, childObjectApiName, rows);
                    if (rows != null && !rows.isEmpty()) {
                        renderedRows = renderGroupedRows(
                            rows, groupHeaderTemplate, rowTemplate, groupSubtotalTemplate,
                            groupField, q.Query_API_Name__c, childObjectApiName,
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
            SELECT Id, Display_Name__c, Primary_Color__c, Secondary_Color__c, Logo_URL__c,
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
        GenericMergeFieldResolver.MergeContext context = buildContext(parentRecord, template.Parent_Object_API_Name__c);
        context.renderHtmlFormattedFields = true;

        // Determine page dimensions
        String pageSizeField = 'Canvas_Page_Size__c';
        String orientField   = 'Canvas_Orientation__c';
        Boolean landscape    = false;
        Decimal pageW = 8.5;
        Decimal pageH = 11.0;
        try {
            String pageSize = (String) template.get(pageSizeField);
            String orient   = (String) template.get(orientField);
            if (pageSize == 'A4') { pageW = 8.27; pageH = 11.69; }
            if (orient == 'Landscape') { Decimal tmp = pageW; pageW = pageH; pageH = tmp; landscape = true; }
        } catch (Exception ex) {
            // Fields not yet deployed — use Letter portrait defaults
            System.debug(LoggingLevel.WARN, 'Page size/orientation fields unavailable (using defaults): ' + ex.getMessage());
        }

        activeBrand = template.Brand__c != null ? loadBrand(template.Brand__c, enforceActive) : null;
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

        return new RenderedEmailDTO(subject, fullHtml, stripHtml(fullHtml));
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

    // ── Rendered Email DTO ────────────────────────────────────────────────────

    public class RenderedEmailDTO {
        @AuraEnabled public String subject { get; set; }
        @AuraEnabled public String htmlBody { get; set; }
        @AuraEnabled public String plainTextBody { get; set; }

        public RenderedEmailDTO(String subject, String htmlBody, String plainTextBody) {
            this.subject = subject;
            this.htmlBody = htmlBody;
            this.plainTextBody = plainTextBody;
        }
    }
}
