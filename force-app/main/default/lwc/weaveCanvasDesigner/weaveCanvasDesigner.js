import { LightningElement, api, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getTemplateFiles from '@salesforce/apex/WeaveTemplateBuilderController.getTemplateFiles';
import createPublicImageLink from '@salesforce/apex/WeaveTemplateBuilderController.createPublicImageLink';
import getAssets from '@salesforce/apex/WeaveTemplateBuilderController.getAssets';
import loadBrand from '@salesforce/apex/WeaveTemplateBuilderController.loadBrand';
import { GLOBAL_TAG_GROUPS, GLOBAL_TAGS, filterGlobalTagGroups } from 'c/weaveGlobalTags';

const COPY_RESET_MS = 2000;

// Aggregate functions offered per table column. 'none' = no totals cell for that column.
const AGG_OPTIONS = [
    { label: 'No total', value: 'none' },
    { label: 'Sum',      value: 'SUM'  },
    { label: 'Average',  value: 'AVG'  },
    { label: 'Minimum',  value: 'MIN'  },
    { label: 'Maximum',  value: 'MAX'  },
    { label: 'Count',    value: 'COUNT' }
];

function extractSoqlFields(soql) {
    if (!soql) return [];
    const match = soql.match(/SELECT\s+([\s\S]+?)\s+FROM/i);
    if (!match) return [];
    return match[1].split(',')
        .map(f => f.trim().split(/\s+/).pop())
        .filter(f => f && !/[()]/g.test(f))
        .slice(0, 25);
}

function buildMergeColumns(fields) {
    return fields.map((f, i) => ({
        field: f,
        header: f,
        selected: true,
        agg: 'none',
        isFirst: i === 0,
        isLast: i === fields.length - 1
    }));
}

const NO_GROUP = '';
const MAX_GROUP_LEVELS = 3;

/** A fresh, empty group level row for the repeatable "Group Rows" list. */
function newGroupLevel() {
    return { field: '', showName: true, subtotal: false };
}

/** Group levels with a chosen field, in outer→inner order. */
function activeGroupLevels(groups) {
    return (groups || []).filter(g => g && g.field);
}

/**
 * Builds the header <tr> for one nesting level, tagged with its 1-based level so the
 * renderer can line it up with the matching field in the data row's field list. With
 * showName off, no header row is emitted at all for that level — the level still groups
 * the rows (its field lives in the data row's own marker), it just prints no heading.
 * A heading row also keeps itself from orphaning alone at the bottom of a PDF page.
 */
function buildGroupHeaderHtml(group, level, colCount) {
    if (!group || !group.field || !group.showName) return '';
    return `<tr data-weave-group-level="${level}">` +
           `<td colspan="${colCount}" style="background:#f2f4f4;padding:8px;` +
           `border-bottom:1px solid #d9dedf;font-family:Arial,sans-serif;font-size:13px;` +
           `font-weight:700;color:#0f1d2e;page-break-after:avoid;">{{${group.field}}}</td></tr>`;
}

/**
 * Builds the subtotal <tr> for one nesting level: the same per-column functions as the
 * grand total, but scoped to that level's own rows. Returns '' when nothing is aggregated.
 */
function buildGroupSubtotalHtml(queryApiName, cols, group, level) {
    if (!group || !group.field || !group.subtotal) return '';
    if (!cols.some(c => c.agg && c.agg !== 'none')) return '';
    const cells = cols
        .map(c => {
            const tag = (c.agg && c.agg !== 'none')
                ? `{{GroupAgg.${queryApiName}.${c.agg}.${c.field}}}`
                : '';
            return `<td style="border-top:1px solid #d9dedf;padding:8px;` +
                   `font-family:Arial,sans-serif;font-size:13px;font-weight:600;` +
                   `color:#33445a;">${tag}</td>`;
        })
        .join('');
    return `<tr data-weave-group-total data-weave-group-level="${level}">${cells}</tr>`;
}

/**
 * Builds the markup the renderer expects for a related-list table: a {{Section.X}} tag
 * immediately followed by the <tr> row template it repeats, plus a <tfoot> totals row
 * carrying {{Agg.X.FN.Field}} tags for any column with an aggregate selected. One or more
 * group levels add header <tr>s (outer→inner, before the data row) and subtotal <tr>s
 * (inner→outer, after it) around that data row; the data row itself carries the full,
 * ordered field list so the renderer always knows every level even when a level's own
 * heading is hidden.
 */
function buildSectionTableHtml(queryApiName, cols, groups) {
    const th = cols
        .map(c => `<th style="border-bottom:2px solid #d9dedf;padding:8px;text-align:left;` +
                  `font-family:Arial,sans-serif;font-size:12px;color:#5b6270;">` +
                  `${c.header || c.field}</th>`)
        .join('');
    const td = cols
        .map(c => `<td style="border-bottom:1px solid #e6e9ea;padding:8px;` +
                  `font-family:Arial,sans-serif;font-size:13px;color:#0f1d2e;">` +
                  `{{${c.field}}}</td>`)
        .join('');

    const levels = activeGroupLevels(groups);
    const rowAttr = levels.length
        ? ` data-weave-group="${levels.map(g => g.field).join('|')}"`
        : '';
    const headers = levels.map((g, i) => buildGroupHeaderHtml(g, i + 1, cols.length)).join('');
    // Innermost subtotal closes first, then each level out — nested-brace order.
    const subtotals = levels
        .map((g, i) => buildGroupSubtotalHtml(queryApiName, cols, g, i + 1))
        .reverse()
        .join('');

    let tfoot = '';
    if (cols.some(c => c.agg && c.agg !== 'none')) {
        const cells = cols
            .map(c => {
                const tag = (c.agg && c.agg !== 'none')
                    ? `{{Agg.${queryApiName}.${c.agg}.${c.field}}}`
                    : '';
                return `<td style="border-top:2px solid #d9dedf;padding:8px;` +
                       `font-family:Arial,sans-serif;font-size:13px;font-weight:700;` +
                       `color:#0f1d2e;">${tag}</td>`;
            })
            .join('');
        tfoot = `<tfoot><tr>${cells}</tr></tfoot>`;
    }

    return `<table cellpadding="0" cellspacing="0" border="0" style="width:100%;border-collapse:collapse;margin:16px 0;">` +
           `<thead><tr>${th}</tr></thead>` +
           `<tbody>{{Section.${queryApiName}}}${headers}<tr${rowAttr}>${td}</tr>` +
           `${subtotals}</tbody>` +
           `${tfoot}</table>`;
}

/** True when any group level asks for subtotals but no column has a total to subtotal. */
function wantsSubtotalWithoutTotals(groups, cols) {
    return activeGroupLevels(groups).some(g => g.subtotal)
        && !(cols || []).some(c => c.agg && c.agg !== 'none');
}

/** Recomputes the AI config's warning flag after a column or toggle change. */
function withSubtotalWarning(qc) {
    return {
        ...qc,
        showSubtotalNoTotalsWarning: wantsSubtotalWithoutTotals(qc.groups, qc.columns)
    };
}

/** "No grouping" plus every field the query selects, minus fields other levels already use. */
function buildGroupFieldOptions(cols, groups, levelIndex) {
    const usedElsewhere = new Set(
        (groups || [])
            .filter((g, i) => i !== levelIndex && g && g.field)
            .map(g => g.field)
    );
    return [{ label: 'No grouping', value: NO_GROUP }].concat(
        (cols || [])
            .filter(c => !usedElsewhere.has(c.field))
            .map(c => ({ label: c.field, value: c.field }))
    );
}

function recomputeFirstLast(cols) {
    return cols.map((c, i) => ({ ...c, isFirst: i === 0, isLast: i === cols.length - 1 }));
}

let _ctaSeq = 0;
let _aiCondSeq = 0;

export default class WeaveCanvasDesigner extends LightningElement {
    @api parentFields;
    @api previewRecordId;
    @api brandDetails; // {displayName, logoUrl, primaryColor, secondaryColor, headerHtml, footerHtml}
    @api outputType = 'Email'; // 'Email' | 'Document'
    @api pdfPageSize = 'Letter'; // 'Letter' | 'Legal' | 'A4' | 'A3' | 'A5' | 'Custom'
    @api pdfPageWidthIn = null;  // used when pdfPageSize === 'Custom'
    @api pdfPageHeightIn = null;
    @api canvasOrientation = 'Portrait'; // 'Portrait' | 'Landscape'
    @api templateCtas = [];
    @api templateConditionals = [];

    _draftTemplate = {};

    @api
    get draftTemplate() { return this._draftTemplate; }
    set draftTemplate(val) {
        this._draftTemplate = val || {};
        const htmlComp = this._findHtmlSource(val?.components, this.activeRegion);
        this.htmlContent = htmlComp?.htmlOutput || '';
        this._refreshBrandPreviewOptions();
    }

    @track mode = 'richtext';
    @track htmlContent = '';
    @track activeRegion = 'Body'; // 'Body' | 'Header' | 'Footer'

    // Brand preview (Header/Footer zones only)
    @track brandPreviewOptions = [];
    @track previewAsBrandId = '';
    @track previewBrandDetails = null;
    @track isLoadingPreviewBrand = false;
    _brandDetailsCache = {};

    // Insert: Asset Library
    @track showInsertAsset = false;
    @track isLoadingAssets = false;
    @track assetLibraryItems = [];

    // Image panel
    @track showInsertImage = false;
    @track templateImages = [];
    @track isLoadingImages = false;
    @track showManualImageUrl = false;
    @track insertImageUrl = '';
    @track imgWidth = '';
    @track imgHeight = '';

    // CTA panel
    @track showInsertCta = false;
    // Conditional panel
    @track showInsertConditional = false;
    @track showInsertGlobal = false;
    @track globalTagSearch = '';
    @track aiGlobalTags = [];
    @track condType = 'truthy';
    @track condFieldPath = '';
    @track condOperator = '==';
    @track condValue = '';
    @track condIfContent = '';
    @track condElseContent = '';
    @track showCondIfTagPicker = false;
    @track showCondElseTagPicker = false;
    @track condTagSearch = '';
    @track ctaLabel = 'Click Here';
    @track ctaHref = '#';
    @track showCtaTagPicker = false;
    @track ctaTagSearch = '';

    // Enhanced Merge Tag
    @track showInsertMerge = false;
    @track selectedInsertMergeField = '';
    @track selectedMergeQueryId = '';
    @track mergeAsTable = false;
    @track mergeColumns = [];
    @track mergeGroupLevels = [];

    // AI Modal
    @track showAiModal = false;
    @track aiStep = 1;
    @track pdfConstraintsExpanded = false;
    @track sfRulesExpanded = false;
    @track aiDescription = '';
    @track aiParentFieldOptions = [];
    @track aiQueryConfigs = [];
    @track aiCtas = [];
    @track aiGalleries = [];
    @track aiConditionals = [];
    @track aiCondTagSearch = '';
    @track promptCopied = false;
    @track showQueryRef = false;
    @track qrefConfigs = [];
    @track aiBrandConfig = { primaryColor: '', secondaryColor: '', headerDescription: '', footerDescription: '', logoUrl: '' };
    @track showAiBrandLogoPicker = false;

    _copyTimer = null;
    _lastRenderedHeaderHtml = null;
    _lastRenderedFooterHtml = null;

    /** Pushes the resolved brand's header/footer HTML into the read-only preview strips.
        lwc:dom="manual": this is trusted, admin-authored brand content (already passed through
        DceHtmlPolicy on save), rendered the same way weaveEmailComposer previews rendered HTML. */
    renderedCallback() {
        const headerHtml = this.brandPreviewHeaderHtml;
        if (headerHtml !== this._lastRenderedHeaderHtml) {
            const el = this.template.querySelector('.brand-preview-header');
            if (el) {
                // eslint-disable-next-line @lwc/lwc/no-inner-html
                el.innerHTML = headerHtml;
                this._lastRenderedHeaderHtml = headerHtml;
            }
        }
        const footerHtml = this.brandPreviewFooterHtml;
        if (footerHtml !== this._lastRenderedFooterHtml) {
            const el = this.template.querySelector('.brand-preview-footer');
            if (el) {
                // eslint-disable-next-line @lwc/lwc/no-inner-html
                el.innerHTML = footerHtml;
                this._lastRenderedFooterHtml = footerHtml;
            }
        }
    }

    // ── Mode computed ─────────────────────────────────────────────────────────

    get isRichTextMode() { return this.mode === 'richtext'; }
    get isHtmlMode() { return this.mode === 'html'; }

    get richTextModeClass() {
        return 'mode-tab' + (this.mode === 'richtext' ? ' mode-tab_active' : '');
    }
    get htmlModeClass() {
        return 'mode-tab' + (this.mode === 'html' ? ' mode-tab_active' : '');
    }

    // ── Region zone (Body / Header / Footer) ─────────────────────────────────

    get isBodyRegion()   { return this.activeRegion === 'Body'; }
    get isHeaderRegion() { return this.activeRegion === 'Header'; }
    get isFooterRegion() { return this.activeRegion === 'Footer'; }
    get isFurnitureRegion() { return this.activeRegion !== 'Body'; }

    get regionTabClassBody()   { return 'mode-tab' + (this.activeRegion === 'Body'   ? ' mode-tab_active' : ''); }
    get regionTabClassHeader() { return 'mode-tab' + (this.activeRegion === 'Header' ? ' mode-tab_active' : ''); }
    get regionTabClassFooter() { return 'mode-tab' + (this.activeRegion === 'Footer' ? ' mode-tab_active' : ''); }

    handleRegionChange(event) {
        const region = event.currentTarget.dataset.region;
        if (!region || region === this.activeRegion) return;
        this.activeRegion = region;
        const htmlComp = this._findHtmlSource(this._draftTemplate.components, region);
        this.htmlContent = htmlComp?.htmlOutput || '';
        this._closeAllInsertPanels();
    }

    /** Default Brand + every Brand Rule's brand, deduplicated, for the "Preview as brand" picker. */
    _refreshBrandPreviewOptions() {
        const seen = new Set();
        const options = [];
        const defaultId = this._draftTemplate.brandId;
        const defaultName = this._draftTemplate.brandName;
        if (defaultId && !seen.has(defaultId)) {
            seen.add(defaultId);
            options.push({ label: (defaultName || 'Default Brand') + ' (Default)', value: defaultId });
        }
        for (const rule of (this._draftTemplate.brandRules || [])) {
            if (rule.brandId && !seen.has(rule.brandId)) {
                seen.add(rule.brandId);
                options.push({ label: rule.brandName || rule.brandId, value: rule.brandId });
            }
        }
        this.brandPreviewOptions = options;
        if (!options.some(o => o.value === this.previewAsBrandId)) {
            this.previewAsBrandId = defaultId || '';
            this.previewBrandDetails = defaultId ? (this._brandDetailsCache[defaultId] || null) : null;
        }
    }

    get hasBrandPreviewOptions() { return this.brandPreviewOptions.length > 1; }

    /** The brand whose header/footer the preview strip shows: the one picked, or the template default. */
    get effectiveBrandPreview() {
        if (this.previewAsBrandId && this.previewAsBrandId !== this._draftTemplate.brandId) {
            return this.previewBrandDetails;
        }
        return this.brandDetails;
    }

    get hasBrandPreview() {
        const b = this.effectiveBrandPreview;
        return !!(b && (b.headerHtml || b.footerHtml));
    }

    get brandPreviewHeaderHtml() { return this.effectiveBrandPreview?.headerHtml || ''; }
    get brandPreviewFooterHtml() { return this.effectiveBrandPreview?.footerHtml || ''; }
    get brandPreviewName() { return this.effectiveBrandPreview?.displayName || this.effectiveBrandPreview?.name || ''; }
    get hasBrandPreviewSelected() { return !!this.previewAsBrandId; }

    handlePreviewAsBrandChange(event) {
        const brandId = event.detail.value;
        this.previewAsBrandId = brandId;
        if (!brandId || brandId === this._draftTemplate.brandId) {
            this.previewBrandDetails = null;
            return;
        }
        if (this._brandDetailsCache[brandId]) {
            this.previewBrandDetails = this._brandDetailsCache[brandId];
            return;
        }
        this.isLoadingPreviewBrand = true;
        loadBrand({ brandId })
            .then(brand => {
                this._brandDetailsCache[brandId] = brand;
                if (this.previewAsBrandId === brandId) this.previewBrandDetails = brand;
            })
            .catch(() => {})
            .finally(() => { this.isLoadingPreviewBrand = false; });
    }

    handleEditBrandHeaderFooter() {
        const brandId = this.previewAsBrandId || this._draftTemplate.brandId;
        if (!brandId) return;
        this.dispatchEvent(new CustomEvent('editbrand', { detail: { brandId }, bubbles: true, composed: true }));
    }

    // ── Insert toolbar computed ───────────────────────────────────────────────

    get hasNoQueries() { return !(this._draftTemplate.queries || []).length; }
    get hasParentFields() { return !!(this.parentFields || []).length; }
    get hasQueries() { return !!(this._draftTemplate.queries || []).length; }

    get queryOptions() {
        return (this._draftTemplate.queries || []).map(q => ({
            label: q.name,
            value: q.queryApiName || q.name
        }));
    }

    get mergeTagOptions() {
        return (this.parentFields || []).map(f => ({
            label: f.label + '  →  {{Parent.' + f.value + '}}',
            value: f.value
        }));
    }

    get noInsertImageUrl() { return !this.insertImageUrl?.trim(); }
    get noInsertMergeSelected() { return !this.selectedInsertMergeField; }
    get noMergeQuerySelected() { return !this.selectedMergeQueryId; }
    get noCtaLabel() { return !(this.ctaLabel || '').trim(); }
    get hasTemplateImages() { return this.templateImages.length > 0; }
    get hasMergeColumns() { return this.mergeColumns.length > 0; }
    get aggOptions() { return AGG_OPTIONS; }
    get mergeGroupLevelRows() {
        return this.mergeGroupLevels.map((g, i) => ({
            ...g,
            idx: i,
            noField: !g.field,
            fieldOptions: buildGroupFieldOptions(this.mergeColumns, this.mergeGroupLevels, i)
        }));
    }
    get canAddMergeGroupLevel() {
        return this.mergeGroupLevels.length < MAX_GROUP_LEVELS
            && this.mergeGroupLevels.length < this.mergeColumns.length;
    }
    get showSubtotalNoTotalsWarning() {
        return wantsSubtotalWithoutTotals(this.mergeGroupLevels, this.mergeColumns);
    }
    /** aiQueryConfigs enriched with per-level field options for the repeatable group-level list. */
    get aiQueryConfigsView() {
        return this.aiQueryConfigs.map(qc => ({
            ...qc,
            groupLevelRows: (qc.groups || []).map((g, i) => ({
                ...g,
                idx: i,
                qid: qc.queryId,
                noField: !g.field,
                fieldOptions: buildGroupFieldOptions(qc.columns, qc.groups, i)
            })),
            canAddGroupLevel: (qc.groups || []).length < MAX_GROUP_LEVELS
                && (qc.groups || []).length < qc.columns.length
        }));
    }

    get hasAiCtas() { return this.aiCtas.length > 0; }
    get hasAiGalleries() { return this.aiGalleries.length > 0; }
    get hasBrandConfig() {
        const b = this.aiBrandConfig;
        return !!(b.primaryColor || b.secondaryColor || b.headerDescription || b.footerDescription || b.logoUrl);
    }

    get hasBrandLinked() {
        const bd = this.brandDetails;
        return !!(bd && (bd.logoUrl || bd.headerHtml || bd.footerHtml || bd.primaryColor || bd.secondaryColor));
    }

    get brandPrimarySwatchStyle() {
        const c = this.brandDetails?.primaryColor;
        return c ? `background-color:${c}` : '';
    }

    get brandSecondarySwatchStyle() {
        const c = this.brandDetails?.secondaryColor;
        return c ? `background-color:${c}` : '';
    }

    get draftTemplateId() { return this._draftTemplate.id || ''; }
    get hasDraftTemplateId() { return !!this._draftTemplate.id; }
    get imageAcceptTypes() { return ['.jpg', '.jpeg', '.png', '.gif', '.svg', '.webp']; }

    get insertBtnClassImage() { return 'insert-btn' + (this.showInsertImage ? ' insert-btn_active' : ''); }
    get insertBtnClassMerge() { return 'insert-btn' + (this.showInsertMerge ? ' insert-btn_active' : ''); }
    get insertBtnClassCta()   { return 'insert-btn' + (this.showInsertCta ? ' insert-btn_active' : ''); }
    get insertBtnClassConditional() { return 'insert-btn' + (this.showInsertConditional ? ' insert-btn_active' : ''); }
    get insertBtnClassGlobal() { return 'insert-btn' + (this.showInsertGlobal ? ' insert-btn_active' : ''); }

    // ── Global tags ───────────────────────────────────────────────────────────

    /** Groups matching the picker's search box, each tag flagged if it is PDF-only. */
    get globalTagGroups() {
        return filterGlobalTagGroups(this.globalTagSearch).map(group => ({
            ...group,
            tags: group.tags.map(t => ({ ...t, hasHint: !!t.hint }))
        }));
    }

    get hasGlobalTagMatches() { return this.globalTagGroups.length > 0; }

    /** Checkbox rows for the AI wizard's Select Data step. */
    get aiGlobalTagOptions() {
        const chosen = new Set(this.aiGlobalTags || []);
        return GLOBAL_TAGS.map(t => ({
            key: t.key,
            tag: t.tag,
            label: t.label + ' — ' + t.tag,
            checked: chosen.has(t.tag)
        }));
    }


    get condTypeOptions() {
        return [
            { label: 'Truthy — show if field has a value  ({{#Field}})', value: 'truthy' },
            { label: 'Falsy — show if field is empty  ({{^Field}})', value: 'falsy' },
            { label: 'Expression — compare field to a value  ({{#IF}})', value: 'expression' }
        ];
    }

    get condOperatorOptions() {
        return [
            { label: '== (equals)', value: '==' },
            { label: '!= (not equals)', value: '!=' },
            { label: '> (greater than)', value: '>' },
            { label: '< (less than)', value: '<' },
            { label: '>= (greater or equal)', value: '>=' },
            { label: '<= (less or equal)', value: '<=' }
        ];
    }

    get conditionalFieldOptions() {
        return this.availableFieldTags.map(t => ({ label: t.label, value: t.label }));
    }

    get isCondExpression() { return this.condType === 'expression'; }
    get noCondFieldPath() { return !this.condFieldPath; }

    get filteredCondTags() {
        const term = (this.condTagSearch || '').toLowerCase();
        const tags = this.availableFieldTags;
        if (!term) return tags;
        return tags.filter(t => t.label.toLowerCase().includes(term));
    }
    get hasFilteredCondTags() { return this.filteredCondTags.length > 0; }

    // ── Merge tag computed ────────────────────────────────────────────────────

    get selectedMergeQuery() {
        if (!this.selectedMergeQueryId) return null;
        return (this._draftTemplate.queries || []).find(
            q => (q.queryApiName || q.name) === this.selectedMergeQueryId
        ) || null;
    }

    get selectedMergeQueryIsSelf() {
        const q = this.selectedMergeQuery;
        if (!q) return false;
        // 'self' = parent record, 'up' = parent lookup — neither is a child list
        // Also catch legacy data where soqlObject matches the parent (should be 'self' but stored as 'down')
        const parentObj = this._draftTemplate?.parentObjectApiName;
        return q.relationshipType === 'self'
            || q.relationshipType === 'up'
            || q.queryApiName === 'ParentRecord'
            || (parentObj && q.soqlObject === parentObj);
    }

    get mergeQueryFieldOptions() {
        const q = this.selectedMergeQuery;
        if (!q) return [];
        const fields = extractSoqlFields(q.soqlQuery || '');
        return fields.map(f => ({ label: f, value: f }));
    }

    get noMergeFieldSelected() { return !this.selectedInsertMergeField; }

    // ── CTA tag picker computed ───────────────────────────────────────────────

    get availableFieldTags() {
        return (this._draftTemplate.queries || []).flatMap(q => {
            const fields = extractSoqlFields(q.soqlQuery || '');
            const isSelf = q.relationshipType === 'self' || q.queryApiName === 'ParentRecord';
            const prefix = isSelf ? 'Parent' : (q.queryApiName || q.name);
            return fields.map(f => ({
                label: `${prefix}.${f}`,
                value: `{{${prefix}.${f}}}`
            }));
        });
    }

    get filteredCtaFieldTags() {
        const term = (this.ctaTagSearch || '').toLowerCase();
        if (!term) return this.availableFieldTags;
        return this.availableFieldTags.filter(t => t.label.toLowerCase().includes(term));
    }

    get hasFilteredCtaTags() { return this.filteredCtaFieldTags.length > 0; }

    // ── AI step computed ──────────────────────────────────────────────────────

    get isAiStep1() { return this.aiStep === 1; }
    get isAiStep2() { return this.aiStep === 2; }
    get isAiStep3() { return this.aiStep === 3; }
    get isAiStep4() { return this.aiStep === 4; }
    get isAiStep5() { return this.aiStep === 5; }

    get aiStepClass1() { return 'ai-step-dot' + (this.aiStep === 1 ? ' ai-step-dot_active' : (this.aiStep > 1 ? ' ai-step-dot_done' : '')); }
    get aiStepClass2() { return 'ai-step-dot' + (this.aiStep === 2 ? ' ai-step-dot_active' : (this.aiStep > 2 ? ' ai-step-dot_done' : '')); }
    get aiStepClass3() { return 'ai-step-dot' + (this.aiStep === 3 ? ' ai-step-dot_active' : (this.aiStep > 3 ? ' ai-step-dot_done' : '')); }
    get aiStepClass4() { return 'ai-step-dot' + (this.aiStep === 4 ? ' ai-step-dot_active' : (this.aiStep > 4 ? ' ai-step-dot_done' : '')); }
    get aiStepClass5() { return 'ai-step-dot' + (this.aiStep === 5 ? ' ai-step-dot_active' : ''); }

    get aiCondFilteredTags() {
        const term = (this.aiCondTagSearch || '').toLowerCase();
        return this.availableFieldTags.filter(t => !term || t.label.toLowerCase().includes(term));
    }
    get hasAiCondFilteredTags() { return this.aiCondFilteredTags.length > 0; }

    // ── PDF / output type computed ────────────────────────────────────────────

    get isPdfTemplate() { return this.outputType === 'Document'; }

    // Returns { label, widthIn, maxPx } for the current page size + orientation selection
    get pdfPageDimensions() {
        const PAGE_SIZES = {
            Letter: { label: 'US Letter (8.5 × 11 in)', widthIn: 8.5,   heightIn: 11.0  },
            Legal:  { label: 'US Legal (8.5 × 14 in)',  widthIn: 8.5,   heightIn: 14.0  },
            A4:     { label: 'A4 (8.27 × 11.69 in)',    widthIn: 8.27,  heightIn: 11.69 },
            A3:     { label: 'A3 (11.69 × 16.54 in)',   widthIn: 11.69, heightIn: 16.54 },
            A5:     { label: 'A5 (5.83 × 8.27 in)',     widthIn: 5.83,  heightIn: 8.27  }
        };
        const landscape = this.canvasOrientation === 'Landscape';
        let widthIn, heightIn, label;
        if (this.pdfPageSize === 'Custom') {
            widthIn  = parseFloat(this.pdfPageWidthIn)  || 8.5;
            heightIn = parseFloat(this.pdfPageHeightIn) || 11;
            label = `Custom (${widthIn} × ${heightIn} in)`;
        } else {
            const def = PAGE_SIZES[this.pdfPageSize] || PAGE_SIZES.Letter;
            widthIn  = def.widthIn;
            heightIn = def.heightIn;
            label = def.label;
        }
        if (landscape) { const tmp = widthIn; widthIn = heightIn; heightIn = tmp; }
        return { label, widthIn, heightIn, maxPx: Math.round(widthIn * 96) - 60 };
    }

    get pdfConstraintsChevron() { return this.pdfConstraintsExpanded ? '▴' : '▾'; }
    get sfRulesChevron() { return this.sfRulesExpanded ? '▴' : '▾'; }

    // ── AI prompt computed ────────────────────────────────────────────────────

    get hasQrefConfigs() { return this.qrefConfigs.length > 0; }

    /** qrefConfigs enriched with per-level field options for the repeatable group-level list. */
    get qrefConfigsView() {
        return this.qrefConfigs.map(qc => ({
            ...qc,
            groupLevelRows: (qc.groups || []).map((g, i) => ({
                ...g,
                idx: i,
                qid: qc.queryId,
                noField: !g.field,
                fieldOptions: buildGroupFieldOptions(qc.columns, qc.groups, i)
            })),
            canAddGroupLevel: (qc.groups || []).length < MAX_GROUP_LEVELS
                && (qc.groups || []).length < qc.columns.length
        }));
    }

    /**
     * Plain-text reference of every query on this template: object, relationship, the
     * stored SOQL, the exact merge tags the renderer expects, and — for child lists — the
     * ready-to-paste table HTML for the grouping and totals chosen in the modal.
     */
    get queryReferenceText() {
        const t = this._draftTemplate || {};
        const out = [];

        out.push(`WEAVE QUERY REFERENCE \u2014 ${t.name || 'Untitled template'}`);
        out.push(`Parent object: ${t.parentObjectApiName || '(not set)'}`);
        out.push('');
        out.push('PARENT RECORD FIELDS \u2014 usable anywhere in the body:');
        const pFields = this.parentFields || [];
        if (pFields.length) {
            pFields.forEach(f => out.push(
                `  {{Parent.${f.value}}}${f.label && f.label !== f.value ? '   // ' + f.label : ''}`
            ));
        } else {
            out.push('  (no parent fields loaded)');
        }

        if (!this.qrefConfigs.length) {
            out.push('');
            out.push('QUERIES: none configured on this template.');
            return out.join('\n');
        }

        this.qrefConfigs.forEach(qc => {
            out.push('');
            out.push('\u2500'.repeat(64));
            out.push(`QUERY: ${qc.queryName}`);
            out.push(`  API name:     ${qc.queryId}`);
            out.push(`  Object:       ${qc.soqlObject || '(not set)'}`);
            out.push(`  Relationship: ${qc.relationshipType || '(not set)'}${qc.isSingle ? '  (single record)' : '  (child list \u2014 repeats)'}`);
            if (qc.parentLookupField) out.push(`  Parent lookup field: ${qc.parentLookupField}`);
            out.push(`  SOQL: ${qc.soql}`);
            out.push('');

            if (!qc.fields.length) {
                out.push('  (no fields found in this query\u2019s SELECT clause)');
                return;
            }

            if (qc.isSingle) {
                out.push('  Field tags \u2014 use directly anywhere in the body:');
                qc.fields.forEach(f => out.push(`    {{${qc.prefix}.${f}}}`));
                return;
            }

            const cols = (qc.columns || []).filter(c => c.selected);
            const aggCols = cols.filter(c => c.agg && c.agg !== 'none');

            out.push(`  Section tag: {{Section.${qc.queryId}}}`);
            out.push('    Place it immediately before the repeating <tr>\u2026</tr> (or block).');
            out.push('    The renderer repeats that markup once per row and removes the tag.');
            out.push('');
            out.push('  Field tags INSIDE the repeating row \u2014 no prefix:');
            cols.forEach(c => out.push(
                `    {{${c.field}}}${c.header && c.header !== c.field ? '   // column "' + c.header + '"' : ''}`
            ));

            if (aggCols.length) {
                out.push('');
                out.push('  Grand totals \u2014 use OUTSIDE the repeating row (e.g. in <tfoot>):');
                aggCols.forEach(c => out.push(`    {{Agg.${qc.queryId}.${c.agg}.${c.field}}}`));
                out.push(`    {{Agg.${qc.queryId}.COUNT}}    // row count`);
            } else {
                out.push('');
                out.push(`  Grand totals: none selected. Format is {{Agg.${qc.queryId}.SUM|AVG|MIN|MAX.Field}},`);
                out.push(`    or {{Agg.${qc.queryId}.COUNT}} for the row count.`);
            }

            out.push('');
            const qcLevels = activeGroupLevels(qc.groups);
            if (qcLevels.length) {
                out.push(`  Grouping: by ${qcLevels.map(g => g.field).join(' \u2192 ')} (outer to inner).`);
                out.push(`    The repeating <tr> carries data-weave-group="${qcLevels.map(g => g.field).join('|')}".`);
                qcLevels.forEach((g, i) => {
                    const level = i + 1;
                    out.push(`    Level ${level} (${g.field}): ` + (g.showName
                        ? `<tr data-weave-group-level="${level}"> heading with {{${g.field}}}.`
                        : 'no heading row shown.'));
                    if (g.subtotal) {
                        if (aggCols.length) {
                            out.push(`      Subtotal: <tr data-weave-group-total data-weave-group-level="${level}">`);
                            aggCols.forEach(c => out.push(`        {{GroupAgg.${qc.queryId}.${c.agg}.${c.field}}}`));
                        } else {
                            out.push('      Subtotal requested, but no column has a total selected \u2014 pick one above.');
                        }
                    }
                });
            } else {
                out.push('  Grouping: none. Add data-weave-group="FieldApiName" (or "FieldA|FieldB" for');
                out.push('    nested levels) to the repeating <tr>, with <tr data-weave-group-level="N">');
                out.push('    headings and <tr data-weave-group-total data-weave-group-level="N"> subtotals.');
            }

            if (cols.length) {
                out.push('');
                out.push('  Ready-to-paste HTML:');
                out.push(buildSectionTableHtml(qc.queryId, cols, qc.groups));
            }
        });

        const galleries = (t.imageSources || []).filter(g => g.imageApiName);
        if (galleries.length) {
            out.push('');
            out.push('\u2500'.repeat(64));
            out.push('RECORD IMAGE GALLERIES \u2014 put the tag on its own line:');
            galleries.forEach(g => out.push(
                `  {{Images.${g.imageApiName}}}   // ${g.imageSource || ''} ${g.imageLayout || ''}`.trimEnd()
            ));
        }

        return out.join('\n');
    }

    get aiCopyBtnClass() {
        return this.promptCopied ? 'ai-copy-btn ai-copy-btn_success' : 'ai-copy-btn';
    }

    get weaveAiPrompt() {
        const desc = this.aiDescription?.trim() || '[describe your document here]';
        const objectName = this._draftTemplate.parentObjectApiName || 'the parent object';
        const subject = this._draftTemplate.subjectTemplate || this._draftTemplate.name || '';

        // Selected parent fields
        const selectedParentFields = (this.aiParentFieldOptions || []).filter(f => f.checked);
        const parentFieldLines = selectedParentFields.length
            ? selectedParentFields.map(f => `  - ${f.label} → {{Parent.${f.value}}}`).join('\n')
            : '  (none selected — go back to Step 2 and choose the fields to include)';

        // Query sections
        const includedQueries = (this.aiQueryConfigs || []).filter(qc => qc.include);
        let querySection = '';
        if (includedQueries.length > 0) {
            querySection = '\n\nQUERY SECTIONS (Related Lists):';
            for (const qc of includedQueries) {
                querySection += `\n\n• Section "${qc.queryName}" — reference as {{Section.${qc.queryId}}}`;
                if (qc.asTable) {
                    const selectedCols = (qc.columns || []).filter(c => c.selected);
                    if (selectedCols.length > 0) {
                        querySection += '\n  Render as a table with these columns (in order):';
                        for (const col of selectedCols) {
                            const header = col.header && col.header !== col.field ? col.header : col.field;
                            querySection += `\n    - Column header: "${header}" → field: {{${col.field}}}`;
                        }
                        const aggCols = selectedCols.filter(c => c.agg && c.agg !== 'none');
                        if (aggCols.length > 0) {
                            querySection += '\n  End this table with a <tfoot> totals row ' +
                                '(one <td> per column, empty where no total is listed):';
                            for (const col of aggCols) {
                                const header = col.header && col.header !== col.field ? col.header : col.field;
                                querySection += `\n    - Column "${header}" → {{Agg.${qc.queryId}.${col.agg}.${col.field}}}`;
                            }
                        }
                    }
                    const qcLevels = activeGroupLevels(qc.groups);
                    if (qcLevels.length) {
                        querySection += `\n  Group the rows by ${qcLevels.map(g => g.field).join(' then ')} ` +
                            `(outer to inner): put data-weave-group="${qcLevels.map(g => g.field).join('|')}" ` +
                            'on the repeating <tr> itself.';
                        const subCols = selectedCols.filter(c => c.agg && c.agg !== 'none');
                        for (let i = 0; i < qcLevels.length; i++) {
                            const g = qcLevels[i];
                            const level = i + 1;
                            querySection += g.showName
                                ? `\n  Level ${level} (${g.field}): add <tr data-weave-group-level="${level}"> ` +
                                  `before the data row with a single full-width <td> containing {{${g.field}}}.`
                                : `\n  Level ${level} (${g.field}): no heading row.`;
                            if (g.subtotal && subCols.length > 0) {
                                querySection += `\n    After the data row, add one <tr data-weave-group-total ` +
                                    `data-weave-group-level="${level}"> subtotal row (one <td> per column, ` +
                                    'empty where no subtotal is listed):';
                                for (const col of subCols) {
                                    const header = col.header && col.header !== col.field
                                        ? col.header : col.field;
                                    querySection += `\n      - Column "${header}" → ` +
                                        `{{GroupAgg.${qc.queryId}.${col.agg}.${col.field}}}`;
                                }
                            }
                        }
                    }
                } else {
                    querySection += '\n  Include records (not as a full table).';
                }
            }
        }

        // CTA buttons
        let ctaSection = '';
        const ctasToInclude = (this.aiCtas || []).filter(c => c.label?.trim());
        if (ctasToInclude.length > 0) {
            ctaSection = '\n\nCTA BUTTONS TO INCLUDE:';
            for (const cta of ctasToInclude) {
                ctaSection += `\n  - Label: "${cta.label}" → href: ${cta.href || '#'}`;
            }
        }

        // Images
        let imageSection = '';
        const selectedImages = (this.templateImages || []).filter(img => img.aiSelected && img.publicUrl);
        if (selectedImages.length > 0) {
            imageSection = '\n\nIMAGES TO INCLUDE:';
            for (const img of selectedImages) {
                imageSection += `\n  - "${img.name}" → ${img.publicUrl}`;
            }
        }

        // Record image galleries (expand at send time via {{Images.apiName}})
        let gallerySection = '';
        const selectedGalleries = (this.aiGalleries || []).filter(g => g.selected);
        if (selectedGalleries.length > 0) {
            gallerySection = '\n\nRECORD IMAGE GALLERIES TO INCLUDE:';
            for (const g of selectedGalleries) {
                gallerySection += `\n  - Place the tag {{Images.${g.apiName}}} on its own line where these images should appear.`;
            }
            gallerySection += '\n  Each tag expands at send time into a grid of the record\'s attached images (sizing, captions and order are configured on the template). Insert the tag verbatim on its own line — do not wrap it in a table cell, and do not add your own <img> tags for these.';
        }

        // Global tags the admin ticked in the wizard
        let globalSection = '';
        const chosenGlobals = this.aiGlobalTags || [];
        if (chosenGlobals.length > 0) {
            const chosen = GLOBAL_TAGS.filter(t => chosenGlobals.includes(t.tag));
            globalSection = '\n\nGLOBAL TAGS TO USE (resolved by Weave at render time — emit them verbatim, never invent a value):';
            for (const t of chosen) {
                globalSection += `\n  - ${t.tag} — ${t.label}`;
                if (t.hint) globalSection += ` (${t.hint})`;
            }
            if (chosen.some(t => t.key === 'PageBreak')) {
                globalSection += '\n  Place {{Page.Break}} on its own line, outside any table, where a new page should start.';
            }
            if (chosen.some(t => t.key === 'PageNumber' || t.key === 'PageCount')) {
                globalSection += '\n  {{Page.Number}} and {{Page.Count}} only resolve inside the Brand\'s page-number format — they render blank in body content, so do not place them here.';
            }
        }

        // Brand details
        let brandSection = '';
        const bc = this.aiBrandConfig;
        const bd = this.brandDetails;
        const brandName = this._draftTemplate.brandName;
        if (this.hasBrandLinked) {
            brandSection = '\n\nBRAND DETAILS (system-managed):';
            if (brandName || bd?.displayName) brandSection += `\n  Brand: ${brandName || bd?.displayName}`;
            if (bd?.primaryColor) brandSection += `\n  Primary Color: ${bd.primaryColor}`;
            if (bd?.secondaryColor) brandSection += `\n  Secondary Color: ${bd.secondaryColor}`;
            if (bd?.logoUrl) brandSection += `\n  Logo URL: ${bd.logoUrl}`;
            brandSection += '\n  IMPORTANT: Do NOT generate a custom header or footer — the brand header and footer HTML are managed by the system and will be injected automatically around the body content.';
        } else {
            const hasAnyBrand = bc.primaryColor || bc.secondaryColor || bc.headerDescription || bc.footerDescription || bc.logoUrl;
            if (hasAnyBrand) {
                brandSection = '\n\nBRAND STYLE GUIDANCE:';
                if (bc.primaryColor) brandSection += `\n  Primary Color: ${bc.primaryColor}`;
                if (bc.secondaryColor) brandSection += `\n  Secondary Color: ${bc.secondaryColor}`;
                if (bc.logoUrl) brandSection += `\n  Logo URL (use in header/logo area): ${bc.logoUrl}`;
                if (bc.headerDescription) brandSection += `\n  Header design: ${bc.headerDescription}`;
                if (bc.footerDescription) brandSection += `\n  Footer design: ${bc.footerDescription}`;
            }
        }

        let condSection = '';
        const activeConds = (this.aiConditionals || []).filter(c => c.fieldPath);
        if (activeConds.length > 0) {
            condSection = '\n\nCONDITIONAL BLOCKS TO GENERATE:';
            activeConds.forEach((c, i) => {
                condSection += `\n\nConditional ${i + 1}`;
                if (c.description) condSection += `: ${c.description}`;
                if (c.condType === 'truthy') {
                    condSection += `\n  Syntax: {{#${c.fieldPath}}}[content when field has value]{{/${c.fieldPath}}}`;
                } else if (c.condType === 'falsy') {
                    condSection += `\n  Syntax: {{^${c.fieldPath}}}[content when field is empty]{{/${c.fieldPath}}}`;
                } else {
                    const op = c.operator || '==';
                    const val = c.value || '';
                    condSection += `\n  Syntax: {{#IF ${c.fieldPath} ${op} '${val}'}}[if-true content]${c.elseContent ? '{{:else}}[else content]' : ''}{{/IF}}`;
                }
                if (c.ifContent) condSection += `\n  Content when true: ${c.ifContent}`;
                if (c.elseContent && c.condType === 'expression') condSection += `\n  Content when false: ${c.elseContent}`;
            });
            condSection += '\n\nUse these conditional blocks in the generated HTML exactly as specified above.';
        }

        const subjectLine = subject ? `\nDOCUMENT TITLE: ${subject}\n` : '';

        // PDF-specific guardrails injected automatically for Document output type
        const pdfRules = this.isPdfTemplate ? `

PDF RENDERING RULES (this template outputs to PDF — these rules are mandatory):
• NEVER use border="1" on <table> elements — PDF renderers draw black borders that ignore CSS border-color
  ✗ Wrong:  <table border="1" style="border-color:#eeeeee">
  ✓ Correct: <table border="0"> with border:1px solid #eeeeee on each <td>
• Footer sections must have page-break-inside:avoid; break-inside:avoid on the containing <tr> AND <td> so they never split across pages
• Add page-break-inside:avoid to any section that must stay on one page (e.g. a signature block, a totals row)
• Do NOT use position:fixed or position:absolute — unsupported in PDF renderers
• Do NOT use min-height — use padding instead
• Page size: ${this.pdfPageDimensions.label} — max outer table width: ${this.pdfPageDimensions.maxPx}px (page width minus ~0.5 in side margins)
• ALWAYS wrap ALL content in a single outer table with 40px top/bottom and 48px left/right padding so content is never flush against the page edge:
  <table border="0" cellpadding="0" cellspacing="0" width="100%"><tbody><tr><td style="padding:40px 48px;">…all content here…</td></tr></tbody></table>
  This outer wrapper is mandatory — without it the PDF will have no margins.` : '';

        return `You are building an HTML template for Weave, a Salesforce Dynamic Communication Engine.

⚠️ CRITICAL — READ BEFORE WRITING ANYTHING:
Your response must begin IMMEDIATELY with a table or block-level HTML tag (e.g. <table ...).
Do NOT output <!DOCTYPE>, <html>, <head>, <meta>, <body>, <style>, or any document wrapper — not even as a comment.
The very first character of your response must be < and the very first tag must be a content tag.
If you wrap the output in a document structure, it will be REJECTED and cannot be saved.

PROHIBITED TAGS — any of these will block saving:
<meta> <html> <head> <body> <link> <script> <style> <iframe> <object> <embed>
<form> <input> <button> <svg> <math> <video> <audio> <base> <noscript>
<template> <details> <summary> <dialog> <picture> <source>

PROHIBITED PATTERNS — also block saving:
• Any event handler attribute: onclick, onload, onerror, onmouseover, etc.
• javascript: or vbscript: in any href or src
• url() in CSS containing any http/https address
• @import, expression(), -moz-binding:, behavior:
• HTML entities inside tag attributes (e.g. &#x6a;)

ALLOWED TAGS ONLY: <table> <thead> <tbody> <tfoot> <tr> <th> <td> <a> <p> <div> <span>
<img> <h1> <h2> <h3> <h4> <h5> <h6> <ul> <ol> <li> <br> <strong> <em> <u> <blockquote> <hr>
${subjectLine}
DOCUMENT DESCRIPTION:
${desc}

OUTPUT REQUIREMENTS:
• All CSS must be inline style="…" on each element — no <style> blocks anywhere
• Use HTML tables for layout (no flexbox or CSS grid) — required for PDF/email rendering
• Web-safe fonts only: Arial, Helvetica, Georgia, Times New Roman, Courier New
• Design for ${this.pdfPageDimensions.label} with ~0.5 in margins
• All colors as hex values (#rrggbb)
• No JavaScript
• Images: use a direct https:// URL in the src attribute (no data: URIs)

WEAVE MERGE TAG SYNTAX:
• Parent record fields: {{Parent.FieldApiName}}
  Examples: {{Parent.Name}}, {{Parent.CloseDate__c}}, {{Parent.Account.BillingCity}}
• Section reference: {{Section.QueryApiName}}
• Inside a section, child record fields use no prefix: {{FieldApiName}}
• Related-list totals: {{Agg.QueryApiName.SUM|AVG|MIN|MAX|COUNT.FieldApiName}} — computed over
  that section's rows. Use only in a <tfoot> row of that section's table, never inside the
  repeating <tr>. {{Agg.QueryApiName.COUNT}} (no field) is the row count.
• Related-list grouping: a <tr data-weave-group="FieldApiName"> placed between
  {{Section.QueryApiName}} and the repeating <tr> is a group heading, repeated once per
  distinct value of that field; put the attribute on the repeating <tr> instead to group
  the rows without printing a heading. Emit it only when asked for above.
• Per-group subtotals: {{GroupAgg.QueryApiName.SUM|AVG|MIN|MAX|COUNT.FieldApiName}} — same
  functions as {{Agg.*}}, but totalling only the group block it sits in. Use it exclusively
  inside a <tr data-weave-group-total> placed after that section's repeating <tr>.
• Keep merge tags verbatim — do not replace them with sample values

CONDITIONAL SYNTAX (use to show or hide content based on field values):
• Truthy block — show content only when a field has a value:
    {{#Parent.FieldApiName}}content here{{/Parent.FieldApiName}}
• Falsy block — show content only when a field is blank or false:
    {{^Parent.FieldApiName}}content here{{/Parent.FieldApiName}}
• Expression block — compare a field to a value, with optional else branch:
    {{#IF Parent.FieldApiName == 'SomeValue'}}show this{{:else}}show that{{/IF}}
  Supported operators: == != > < >= <=
• Rules: Use field paths exactly as listed in AVAILABLE PARENT FIELDS. Conditionals can wrap any HTML. Do NOT nest conditionals inside each other.

AVAILABLE PARENT FIELDS (${objectName}):
${parentFieldLines}${querySection}${ctaSection}${imageSection}${gallerySection}${globalSection}${brandSection}${condSection}${pdfRules}

Generate the complete HTML template now.`;
    }

    // ── Mode handler ──────────────────────────────────────────────────────────

    handleModeChange(event) {
        if (this.mode === 'richtext') {
            const lirt = this.template.querySelector('c-weave-rich-text-editor');
            if (lirt) this.htmlContent = lirt.value || this.htmlContent;
        }
        this.mode = event.currentTarget.dataset.mode;
        this._closeAllInsertPanels();
    }

    // ── Rich Text handler ─────────────────────────────────────────────────────

    handleRichTextChange(event) {
        this.htmlContent = event.detail.value;
        this._emitHtmlChanged();
    }

    // ── HTML textarea handler ─────────────────────────────────────────────────

    handleHtmlChange(event) {
        this.htmlContent = event.detail.value;
        this._emitHtmlChanged();
    }

    // ── Insert: Image ─────────────────────────────────────────────────────────

    handleInsertImageToggle() {
        const opening = !this.showInsertImage;
        this._closeAllInsertPanels();
        this.showInsertImage = opening;
        if (opening) this._loadImages();
    }

    handleInsertImageClose() {
        this.showInsertImage = false;
        this.insertImageUrl = '';
        this.showManualImageUrl = false;
        this.imgWidth = '';
        this.imgHeight = '';
    }

    handleToggleManualImageUrl() {
        this.showManualImageUrl = !this.showManualImageUrl;
    }

    handleInsertImageUrlChange(event) {
        this.insertImageUrl = event.detail.value;
    }

    handleInsertImageConfirm() {
        const url = this.insertImageUrl?.trim();
        if (!url) return;
        this._insertImageUrl(url);
    }

    handleImgWidthChange(event) { this.imgWidth = event.detail.value; }
    handleImgHeightChange(event) { this.imgHeight = event.detail.value; }

    handleSelectTemplateImage(event) {
        const cvId = event.currentTarget.dataset.cvid;
        const img = this.templateImages.find(i => i.cvId === cvId);
        if (!img) return;
        if (img.publicUrl) {
            this._insertImageUrl(img.publicUrl);
            return;
        }
        // Mark as loading
        this.templateImages = this.templateImages.map(i =>
            i.cvId === cvId ? { ...i, loading: true } : i
        );
        createPublicImageLink({ contentVersionId: cvId })
            .then(url => {
                this.templateImages = this.templateImages.map(i =>
                    i.cvId === cvId ? { ...i, publicUrl: url, loading: false } : i
                );
                this._insertImageUrl(url);
            })
            .catch(() => {
                this.templateImages = this.templateImages.map(i =>
                    i.cvId === cvId ? { ...i, loading: false } : i
                );
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Error', message: 'Could not get public URL for this image.', variant: 'error'
                }));
            });
    }

    _insertImageUrl(url) {
        const w = parseInt(this.imgWidth, 10);
        const h = parseInt(this.imgHeight, 10);
        let style = 'max-width:100%;display:block;';
        if (w > 0) style += `width:${w}px;`;
        if (h > 0) style += `height:${h}px;`;
        const widthAttr = w > 0 ? ` width="${w}"` : '';
        const heightAttr = h > 0 ? ` height="${h}"` : '';
        const snippet = `<img src="${url}" alt=""${widthAttr}${heightAttr} style="${style}" />`;
        this._appendHtml(snippet);
        this.handleInsertImageClose();
    }

    handleImageUploadFinished() {
        this._loadImages();
    }

    // ── Insert: Asset Library ─────────────────────────────────────────────────

    get hasAssetLibraryItems() { return this.assetLibraryItems.length > 0; }
    get insertBtnClassAsset() { return 'insert-btn' + (this.showInsertAsset ? ' insert-btn_active' : ''); }

    handleInsertAssetToggle() {
        const opening = !this.showInsertAsset;
        this._closeAllInsertPanels();
        this.showInsertAsset = opening;
        if (opening) this._loadAssets();
    }

    handleInsertAssetClose() {
        this.showInsertAsset = false;
    }

    _loadAssets() {
        this.isLoadingAssets = true;
        getAssets({ assetType: null })
            .then(rows => {
                this.assetLibraryItems = (rows || []).filter(a => a.publicUrl);
            })
            .catch(() => { this.assetLibraryItems = []; })
            .finally(() => { this.isLoadingAssets = false; });
    }

    handleSelectAsset(event) {
        const assetId = event.currentTarget.dataset.id;
        const asset = this.assetLibraryItems.find(a => a.id === assetId);
        if (!asset?.publicUrl) return;
        this._appendHtml(`<img src="${asset.publicUrl}" alt="${asset.name || ''}" style="max-width:100%;display:block;" />`);
        this.handleInsertAssetClose();
    }

    // ── Insert: Global Tag ────────────────────────────────────────────────────

    handleInsertGlobalToggle() {
        const opening = !this.showInsertGlobal;
        this._closeAllInsertPanels();
        this.showInsertGlobal = opening;
    }

    handleInsertGlobalClose() {
        this.showInsertGlobal = false;
        this.globalTagSearch = '';
    }

    handleGlobalTagSearch(event) {
        this.globalTagSearch = event.target.value;
    }

    handleInsertGlobalTag(event) {
        const tag = event.currentTarget.dataset.tag;
        if (!tag) return;
        this._appendHtml(tag);
        this.handleInsertGlobalClose();
    }

    handleCopyGlobalTag(event) {
        event.stopPropagation();
        const tag = event.currentTarget.dataset.tag;
        if (!tag) return;
        navigator.clipboard?.writeText(tag);
        this.dispatchEvent(new ShowToastEvent({
            title: 'Copied', message: tag + ' copied to clipboard.', variant: 'success'
        }));
    }

    handleAiGlobalTagToggle(event) {
        const tag = event.currentTarget.dataset.tag;
        const chosen = new Set(this.aiGlobalTags || []);
        if (event.target.checked) chosen.add(tag);
        else chosen.delete(tag);
        this.aiGlobalTags = Array.from(chosen);
    }

    // ── Insert: CTA Button ────────────────────────────────────────────────────

    handleInsertCtaToggle() {
        const opening = !this.showInsertCta;
        this._closeAllInsertPanels();
        this.showInsertCta = opening;
    }

    get hasTemplateCtas() { return (this.templateCtas || []).length > 0; }
    get hasTemplateConditionals() { return (this.templateConditionals || []).length > 0; }

    handleInsertCtaRecord(event) {
        const apiName = event.currentTarget.dataset.apiname;
        this._appendHtml('{{CTA.' + apiName + '}}');
        this.handleInsertCtaClose();
    }

    handleInsertConditionalRecord(event) {
        const apiName = event.currentTarget.dataset.apiname;
        this._appendHtml('{{Conditional.' + apiName + '}}');
        this.handleInsertConditionalClose();
    }

    handleInsertCtaClose() {
        this.showInsertCta = false;
        this.ctaLabel = 'Click Here';
        this.ctaHref = '#';
        this.showCtaTagPicker = false;
        this.ctaTagSearch = '';
    }

    handleCtaLabelChange(event) { this.ctaLabel = event.detail.value; }
    handleCtaHrefChange(event)  { this.ctaHref  = event.detail.value; }

    handleToggleCtaTagPicker() {
        this.showCtaTagPicker = !this.showCtaTagPicker;
        this.ctaTagSearch = '';
    }

    handleCtaTagSearch(event) { this.ctaTagSearch = event.target.value; }

    handleInsertCtaFieldTag(event) {
        const tag = event.currentTarget.dataset.tag;
        this.ctaHref = (this.ctaHref || '') + tag;
        this.showCtaTagPicker = false;
        this.ctaTagSearch = '';
    }

    handleInsertCtaConfirm() {
        const label = (this.ctaLabel || '').trim() || 'Click Here';
        const href  = (this.ctaHref  || '').trim() || '#';
        this._appendHtml(
            '<table cellpadding="0" cellspacing="0" border="0" style="margin:16px 0;">' +
            '<tr><td style="background:#1f5f5b;padding:12px 28px;border-radius:6px;text-align:center;">' +
            `<a href="${href}" style="color:#ffffff;font-family:Arial,sans-serif;font-size:14px;font-weight:600;text-decoration:none;">${label}</a>` +
            '</td></tr></table>'
        );
        this.handleInsertCtaClose();
    }

    // ── Insert: Conditional Block ─────────────────────────────────────────────

    handleInsertConditionalToggle() {
        const opening = !this.showInsertConditional;
        this._closeAllInsertPanels();
        this.showInsertConditional = opening;
        if (opening) {
            this.condType = 'truthy';
            this.condFieldPath = '';
            this.condOperator = '==';
            this.condValue = '';
            this.condIfContent = '';
            this.condElseContent = '';
        }
    }

    handleInsertConditionalClose() {
        this.showInsertConditional = false;
        this.showInsertGlobal = false;
        this.globalTagSearch = '';
        this.showCondIfTagPicker = false;
        this.showCondElseTagPicker = false;
        this.condTagSearch = '';
    }

    handleConditionalModalBackdropClick() { this.showInsertConditional = false; }
    handleConditionalModalInnerClick(event) { event.stopPropagation(); }

    handleCondTypeChange(event) { this.condType = event.detail.value; }
    handleCondFieldChange(event) { this.condFieldPath = event.detail.value; }
    handleCondOperatorChange(event) { this.condOperator = event.detail.value; }
    handleCondValueChange(event) { this.condValue = event.detail.value; }
    handleCondIfContentChange(event) { this.condIfContent = event.detail.value; }
    handleCondElseContentChange(event) { this.condElseContent = event.detail.value; }

    handleCondIfTagPickerToggle() {
        this.showCondIfTagPicker = !this.showCondIfTagPicker;
        this.showCondElseTagPicker = false;
        this.condTagSearch = '';
    }

    handleCondElseTagPickerToggle() {
        this.showCondElseTagPicker = !this.showCondElseTagPicker;
        this.showCondIfTagPicker = false;
        this.condTagSearch = '';
    }

    handleCondTagSearch(event) { this.condTagSearch = event.target.value; }

    handleInsertCondTag(event) {
        const tag = event.currentTarget.dataset.tag;
        const target = event.currentTarget.dataset.target;
        if (target === 'elseContent') {
            this.condElseContent = (this.condElseContent || '') + tag;
            this.showCondElseTagPicker = false;
        } else {
            this.condIfContent = (this.condIfContent || '') + tag;
            this.showCondIfTagPicker = false;
        }
        this.condTagSearch = '';
    }

    handleInsertConditionalConfirm() {
        const field = this.condFieldPath;
        if (!field) return;
        const ifContent = this.condIfContent || '';
        let snippet;
        if (this.condType === 'truthy') {
            snippet = `{{#${field}}}${ifContent}{{/${field}}}`;
        } else if (this.condType === 'falsy') {
            snippet = `{{^${field}}}${ifContent}{{/${field}}}`;
        } else {
            const op = this.condOperator || '==';
            const val = this.condValue || '';
            const elseBlock = this.condElseContent ? `{{:else}}${this.condElseContent}` : '';
            snippet = `{{#IF ${field} ${op} '${val}'}}${ifContent}${elseBlock}{{/IF}}`;
        }
        this._appendHtml(snippet);
        this._closeAllInsertPanels();
    }

    // ── Insert: Merge Tag ─────────────────────────────────────────────────────

    handleInsertMergeToggle() {
        const opening = !this.showInsertMerge;
        this._closeAllInsertPanels();
        this.showInsertMerge = opening;
        if (opening) {
            this.selectedInsertMergeField = '';
            this.selectedMergeQueryId = '';
            this.mergeAsTable = false;
            this.mergeColumns = [];
            this.mergeGroupLevels = [];
        }
    }

    handleInsertMergeClose() {
        this.showInsertMerge = false;
        this.selectedInsertMergeField = '';
        this.selectedMergeQueryId = '';
        this.mergeAsTable = false;
        this.mergeColumns = [];
        this.mergeGroupLevels = [];
    }

    handleMergeQueryChange(event) {
        this.selectedMergeQueryId = event.detail.value;
        this.mergeAsTable = false;
        this.mergeColumns = [];
        this.mergeGroupLevels = [];
        this.selectedInsertMergeField = '';
        const query = (this._draftTemplate.queries || []).find(
            q => (q.queryApiName || q.name) === this.selectedMergeQueryId
        );
        if (query) {
            const fields = extractSoqlFields(query.soqlQuery || '');
            this.mergeColumns = buildMergeColumns(fields);
        }
    }

    handleMergeFieldChange(event) {
        this.selectedInsertMergeField = event.detail.value;
    }

    handleMergeAsTableChange(event) {
        this.mergeAsTable = event.target.checked;
    }

    handleColumnToggle(event) {
        const field = event.target.dataset.field;
        this.mergeColumns = this.mergeColumns.map(c =>
            c.field === field ? { ...c, selected: event.target.checked } : c
        );
    }

    handleColumnHeaderChange(event) {
        const field = event.target.dataset.field;
        const val = event.detail.value;
        this.mergeColumns = this.mergeColumns.map(c =>
            c.field === field ? { ...c, header: val } : c
        );
    }

    handleMergeGroupAdd() {
        if (this.mergeGroupLevels.length >= MAX_GROUP_LEVELS) return;
        this.mergeGroupLevels = [...this.mergeGroupLevels, newGroupLevel()];
    }

    handleMergeGroupRemove(event) {
        const idx = parseInt(event.currentTarget.dataset.idx, 10);
        this.mergeGroupLevels = this.mergeGroupLevels.filter((g, i) => i !== idx);
    }

    handleMergeGroupFieldChange(event) {
        const idx = parseInt(event.currentTarget.dataset.idx, 10);
        const val = event.detail.value || '';
        this.mergeGroupLevels = this.mergeGroupLevels.map((g, i) =>
            (i === idx ? { ...g, field: val } : g)
        );
    }

    handleMergeGroupShowChange(event) {
        const idx = parseInt(event.currentTarget.dataset.idx, 10);
        const checked = event.target.checked;
        this.mergeGroupLevels = this.mergeGroupLevels.map((g, i) =>
            (i === idx ? { ...g, showName: checked } : g)
        );
    }

    handleMergeGroupSubtotalChange(event) {
        const idx = parseInt(event.currentTarget.dataset.idx, 10);
        const checked = event.target.checked;
        this.mergeGroupLevels = this.mergeGroupLevels.map((g, i) =>
            (i === idx ? { ...g, subtotal: checked } : g)
        );
    }

    handleColumnAggChange(event) {
        const field = event.target.dataset.field;
        const val = event.detail.value;
        this.mergeColumns = this.mergeColumns.map((c) => {
            return c.field === field ? { ...c, agg: val } : c;
        });
    }

    handleColumnMove(event) {
        const idx = parseInt(event.currentTarget.dataset.idx, 10);
        const dir = event.currentTarget.dataset.dir;
        const cols = [...this.mergeColumns];
        const swap = dir === 'up' ? idx - 1 : idx + 1;
        if (swap < 0 || swap >= cols.length) return;
        [cols[idx], cols[swap]] = [cols[swap], cols[idx]];
        this.mergeColumns = recomputeFirstLast(cols);
    }

    handleInsertQueryConfirm() {
        if (!this.selectedMergeQueryId) return;
        // Single-field insert for self queries (ParentRecord)
        if (!this.mergeAsTable && this.selectedMergeQueryIsSelf && this.selectedInsertMergeField) {
            this._appendHtml(`{{Parent.${this.selectedInsertMergeField}}}`);
            this.handleInsertMergeClose();
            return;
        }
        // Section / table insert
        const selectedCols = this.mergeColumns.filter(c => c.selected);
        if (this.mergeAsTable && selectedCols.length > 0) {
            this._appendHtml(buildSectionTableHtml(this.selectedMergeQueryId, selectedCols, this.mergeGroupLevels));
        } else {
            this._appendHtml(`{{Section.${this.selectedMergeQueryId}}}`);
        }
        this.handleInsertMergeClose();
    }

    // ── AI Modal ──────────────────────────────────────────────────────────────

    handleOpenAiModal() {
        this._initAiModal();
        this.showAiModal = true;
        this.aiStep = 1;
        this._loadImages();
    }

    handleCloseAiModal() {
        this.showAiModal = false;
    }

    handleAiNext() {
        if (this.aiStep < 5) this.aiStep += 1;
    }

    handleAiBack() {
        if (this.aiStep > 1) this.aiStep -= 1;
    }

    handleAiModalBackdropClick() {
        this.showAiModal = false;
    }

    handleAiModalInnerClick(event) {
        event.stopPropagation();
    }

    _initAiModal() {
        // Build parent field options from the parent-record query's selected fields (not ALL object fields)
        const parentObj = this._draftTemplate.parentObjectApiName;
        const parentQuery = (this._draftTemplate.queries || []).find(q =>
            q.relationshipType === 'self' ||
            (parentObj && q.soqlObject === parentObj)
        );
        const parentFieldApiNames = parentQuery
            ? extractSoqlFields(parentQuery.soqlQuery || '')
            : [];
        // Build a lookup map from parentFields for label resolution
        const fieldLabelMap = {};
        (this.parentFields || []).forEach(f => { fieldLabelMap[f.value] = f.label; });
        if (parentFieldApiNames.length > 0) {
            this.aiParentFieldOptions = parentFieldApiNames
                .filter(f => f !== 'Id')
                .map(f => ({
                    value: f,
                    label: fieldLabelMap[f] || f,
                    checked: false
                }));
        } else {
            // Fallback: all parent fields except Id
            this.aiParentFieldOptions = (this.parentFields || [])
                .filter(f => f.value !== 'Id')
                .map(f => ({ value: f.value, label: f.label, checked: false }));
        }

        // Build query configs — exclude parent-record queries (those live in Merge Fields)
        this.aiQueryConfigs = (this._draftTemplate.queries || [])
            .filter(q => {
                if (q.relationshipType === 'self') return false;
                const apiName = (q.queryApiName || '').toLowerCase();
                if (apiName === 'parentrecord' || apiName === 'parent_record') return false;
                if (parentObj && q.soqlObject === parentObj) return false;
                return true;
            })
            .map(q => {
                const apiName = q.queryApiName || q.name;
                const fields = extractSoqlFields(q.soqlQuery || '');
                return {
                    queryId: apiName,
                    queryName: q.name,
                    include: false,
                    asTable: false,
                    canBeTable: q.relationshipType === 'down',
                    columns: buildMergeColumns(fields),
                    groups: [],
                    showSubtotalNoTotalsWarning: false
                };
            });

        this.aiCtas = [];
        // Record image galleries configured on this template (tag = {{Images.apiName}})
        this.aiGalleries = (this._draftTemplate.imageSources || [])
            .filter(s => s.imageApiName)
            .map(s => ({
                apiName: s.imageApiName,
                source: s.imageSource,
                layout: s.imageLayout,
                selected: false
            }));
        this.aiConditionals = [];
        this.aiCondTagSearch = '';
        this.aiDescription = '';

        // Initialize brand config — colors/logo pre-filled from brandDetails if linked
        const bd = this.brandDetails;
        this.aiBrandConfig = {
            primaryColor: bd?.primaryColor || '',
            secondaryColor: bd?.secondaryColor || '',
            headerDescription: '',
            footerDescription: '',
            logoUrl: bd?.logoUrl || ''
        };
        this.showAiBrandLogoPicker = false;
    }

    handleAiDescriptionChange(event) {
        this.aiDescription = event.detail.value;
    }

    handleAiFieldToggle(event) {
        const field = event.target.dataset.field;
        const checked = event.target.checked;
        this.aiParentFieldOptions = this.aiParentFieldOptions.map(f =>
            f.value === field ? { ...f, checked } : f
        );
    }

    handleAiQueryToggle(event) {
        const qid = event.target.dataset.qid;
        const include = event.target.checked;
        this.aiQueryConfigs = this.aiQueryConfigs.map(qc =>
            qc.queryId === qid ? { ...qc, include } : qc
        );
    }

    handleAiQueryAsTableToggle(event) {
        const qid = event.target.dataset.qid;
        const asTable = event.target.checked;
        this.aiQueryConfigs = this.aiQueryConfigs.map(qc =>
            qc.queryId === qid ? { ...qc, asTable } : qc
        );
    }

    handleAiColToggle(event) {
        const qid = event.target.dataset.qid;
        const field = event.target.dataset.field;
        const selected = event.target.checked;
        this.aiQueryConfigs = this.aiQueryConfigs.map(qc => {
            if (qc.queryId !== qid) return qc;
            return { ...qc, columns: qc.columns.map(c => c.field === field ? { ...c, selected } : c) };
        });
    }

    handleAiColHeaderChange(event) {
        const qid = event.target.dataset.qid;
        const field = event.target.dataset.field;
        const header = event.detail.value;
        this.aiQueryConfigs = this.aiQueryConfigs.map(qc => {
            if (qc.queryId !== qid) return qc;
            return { ...qc, columns: qc.columns.map(c => c.field === field ? { ...c, header } : c) };
        });
    }

    handleAiColAggChange(event) {
        const qid = event.target.dataset.qid;
        const field = event.target.dataset.field;
        const val = event.detail.value;
        this.aiQueryConfigs = this.aiQueryConfigs.map(qc => {
            if (qc.queryId !== qid) return qc;
            const columns = qc.columns.map((c) => {
                return c.field === field ? { ...c, agg: val } : c;
            });
            return withSubtotalWarning({ ...qc, columns });
        });
    }

    /** Applies mutator to one group level of the aiQueryConfigs entry matching the event's data-qid/data-idx. */
    _mutateAiGroupLevel(event, mutator) {
        const qid = event.currentTarget.dataset.qid;
        const idx = parseInt(event.currentTarget.dataset.idx, 10);
        this.aiQueryConfigs = this.aiQueryConfigs.map((qc) => {
            if (qc.queryId !== qid) return qc;
            return withSubtotalWarning({
                ...qc,
                groups: qc.groups.map((g, i) => (i === idx ? mutator(g) : g))
            });
        });
    }

    handleAiGroupAdd(event) {
        const qid = event.currentTarget.dataset.qid;
        this.aiQueryConfigs = this.aiQueryConfigs.map((qc) => {
            if (qc.queryId !== qid || qc.groups.length >= MAX_GROUP_LEVELS) return qc;
            return { ...qc, groups: [...qc.groups, newGroupLevel()] };
        });
    }

    handleAiGroupRemove(event) {
        const qid = event.currentTarget.dataset.qid;
        const idx = parseInt(event.currentTarget.dataset.idx, 10);
        this.aiQueryConfigs = this.aiQueryConfigs.map((qc) => {
            if (qc.queryId !== qid) return qc;
            return withSubtotalWarning({ ...qc, groups: qc.groups.filter((g, i) => i !== idx) });
        });
    }

    handleAiGroupFieldChange(event) {
        const val = event.detail.value || NO_GROUP;
        this._mutateAiGroupLevel(event, g => ({ ...g, field: val }));
    }

    handleAiGroupShowChange(event) {
        const checked = event.target.checked;
        this._mutateAiGroupLevel(event, g => ({ ...g, showName: checked }));
    }

    handleAiGroupSubtotalChange(event) {
        const checked = event.target.checked;
        this._mutateAiGroupLevel(event, g => ({ ...g, subtotal: checked }));
    }

    handleAiColMove(event) {
        const qid = event.currentTarget.dataset.qid;
        const idx = parseInt(event.currentTarget.dataset.idx, 10);
        const dir = event.currentTarget.dataset.dir;
        this.aiQueryConfigs = this.aiQueryConfigs.map(qc => {
            if (qc.queryId !== qid) return qc;
            const cols = [...qc.columns];
            const swap = dir === 'up' ? idx - 1 : idx + 1;
            if (swap < 0 || swap >= cols.length) return qc;
            [cols[idx], cols[swap]] = [cols[swap], cols[idx]];
            return { ...qc, columns: recomputeFirstLast(cols) };
        });
    }

    handleAiAddCta() {
        this.aiCtas = [...this.aiCtas, { id: ++_ctaSeq, label: '', href: '' }];
    }

    handleAiCtaChange(event) {
        const idx = parseInt(event.target.dataset.idx, 10);
        const field = event.target.dataset.field;
        const value = event.detail.value;
        this.aiCtas = this.aiCtas.map((c, i) => i === idx ? { ...c, [field]: value } : c);
    }

    handleAiRemoveCta(event) {
        const idx = parseInt(event.currentTarget.dataset.idx, 10);
        this.aiCtas = this.aiCtas.filter((_, i) => i !== idx);
    }

    handleAiBrandChange(event) {
        const field = event.target.dataset.field;
        const value = event.detail.value;
        this.aiBrandConfig = { ...this.aiBrandConfig, [field]: value };
    }

    handleAiBrandColorChange(event) {
        const field = event.target.dataset.field;
        const value = event.target.value;
        this.aiBrandConfig = { ...this.aiBrandConfig, [field]: value };
    }

    handleToggleAiBrandLogoPicker() {
        this.showAiBrandLogoPicker = !this.showAiBrandLogoPicker;
    }

    handleAiBrandLogoSelect(event) {
        const cvId = event.currentTarget.dataset.cvid;
        const img = this.templateImages.find(i => i.cvId === cvId);
        if (!img) return;
        if (img.publicUrl) {
            this.aiBrandConfig = { ...this.aiBrandConfig, logoUrl: img.publicUrl };
            this.showAiBrandLogoPicker = false;
        } else {
            createPublicImageLink({ contentVersionId: cvId })
                .then(url => {
                    this.templateImages = this.templateImages.map(i =>
                        i.cvId === cvId ? { ...i, publicUrl: url } : i
                    );
                    this.aiBrandConfig = { ...this.aiBrandConfig, logoUrl: url };
                    this.showAiBrandLogoPicker = false;
                });
        }
    }

    handleAiGalleryToggle(event) {
        const apiName = event.currentTarget.dataset.gallery;
        this.aiGalleries = this.aiGalleries.map(g =>
            g.apiName === apiName ? { ...g, selected: event.target.checked } : g
        );
    }

    handleAiImageToggle(event) {
        const cvId = event.target.dataset.cvid;
        const aiSelected = event.target.checked;
        // If selecting and no publicUrl yet, fetch it
        const img = this.templateImages.find(i => i.cvId === cvId);
        if (aiSelected && img && !img.publicUrl) {
            createPublicImageLink({ contentVersionId: cvId })
                .then(url => {
                    this.templateImages = this.templateImages.map(i =>
                        i.cvId === cvId ? { ...i, publicUrl: url, aiSelected: true } : i
                    );
                })
                .catch(() => {});
        }
        this.templateImages = this.templateImages.map(i =>
            i.cvId === cvId ? { ...i, aiSelected } : i
        );
    }

    handleTogglePdfConstraints() {
        this.pdfConstraintsExpanded = !this.pdfConstraintsExpanded;
    }

    handleToggleSfRules() {
        this.sfRulesExpanded = !this.sfRulesExpanded;
    }

    // \u2500\u2500 Query reference modal \u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500

    handleOpenQueryRef() {
        const t = this._draftTemplate || {};
        const parentObj = t.parentObjectApiName || '';
        this.qrefConfigs = (t.queries || []).map(q => {
            const apiName = q.queryApiName || q.name;
            const isParentRec = q.relationshipType === 'self'
                || apiName === 'ParentRecord'
                || (parentObj && q.soqlObject === parentObj);
            const isSingle = isParentRec || q.relationshipType === 'up';
            const fields = extractSoqlFields(q.soqlQuery || '');
            const columns = buildMergeColumns(fields);
            return {
                queryId: apiName,
                queryName: q.name,
                soqlObject: q.soqlObject || '',
                relationshipType: q.relationshipType || '',
                parentLookupField: q.parentLookupField || '',
                soql: q.soqlQuery || '(no SOQL stored)',
                badge: `${q.soqlObject || '?'} \u00b7 ${isSingle ? 'single record' : 'child list'}`,
                prefix: isParentRec ? 'Parent' : apiName,
                isSingle,
                canBeTable: !isSingle && columns.length > 0,
                singleHint: isSingle
                    ? 'Single record \u2014 its fields merge directly, so there is nothing to group or total.'
                    : 'No fields found in this query\u2019s SELECT clause.',
                fields,
                columns,
                groups: []
            };
        });
        this.showQueryRef = true;
    }

    handleCloseQueryRef() {
        this.showQueryRef = false;
    }

    handleQrefBackdropClick() {
        this.showQueryRef = false;
    }

    handleQrefInnerClick(event) {
        event.stopPropagation();
    }

    /** Applies mutator to the config whose queryId matches the event's data-qid. */
    _updateQref(event, mutator) {
        const qid = event.target.dataset.qid;
        this.qrefConfigs = this.qrefConfigs.map(qc => (qc.queryId === qid ? mutator(qc) : qc));
    }

    _updateQrefColumns(event, mutator) {
        const field = event.target.dataset.field;
        this._updateQref(event, qc => ({
            ...qc,
            columns: qc.columns.map(c => (c.field === field ? mutator(c) : c))
        }));
    }

    handleQrefGroupAdd(event) {
        const qid = event.currentTarget.dataset.qid;
        this.qrefConfigs = this.qrefConfigs.map(qc => {
            if (qc.queryId !== qid || qc.groups.length >= MAX_GROUP_LEVELS) return qc;
            return { ...qc, groups: [...qc.groups, newGroupLevel()] };
        });
    }

    handleQrefGroupRemove(event) {
        const qid = event.currentTarget.dataset.qid;
        const idx = parseInt(event.currentTarget.dataset.idx, 10);
        this.qrefConfigs = this.qrefConfigs.map(qc =>
            (qc.queryId === qid ? { ...qc, groups: qc.groups.filter((g, i) => i !== idx) } : qc)
        );
    }

    /** Applies mutator to one group level of the qrefConfigs entry matching data-qid/data-idx. */
    _mutateQrefGroupLevel(event, mutator) {
        const qid = event.currentTarget.dataset.qid;
        const idx = parseInt(event.currentTarget.dataset.idx, 10);
        this.qrefConfigs = this.qrefConfigs.map(qc => {
            if (qc.queryId !== qid) return qc;
            return { ...qc, groups: qc.groups.map((g, i) => (i === idx ? mutator(g) : g)) };
        });
    }

    handleQrefGroupFieldChange(event) {
        const value = event.detail.value || '';
        this._mutateQrefGroupLevel(event, g => ({ ...g, field: value }));
    }

    handleQrefGroupShowChange(event) {
        const checked = event.target.checked;
        this._mutateQrefGroupLevel(event, g => ({ ...g, showName: checked }));
    }

    handleQrefGroupSubtotalChange(event) {
        const checked = event.target.checked;
        this._mutateQrefGroupLevel(event, g => ({ ...g, subtotal: checked }));
    }

    handleQrefColToggle(event) {
        const checked = event.target.checked;
        this._updateQrefColumns(event, c => ({ ...c, selected: checked }));
    }

    handleQrefColHeaderChange(event) {
        const value = event.target.value;
        this._updateQrefColumns(event, c => ({ ...c, header: value }));
    }

    handleQrefColAggChange(event) {
        const value = event.detail.value;
        this._updateQrefColumns(event, c => ({ ...c, agg: value }));
    }

    handleQrefColMove(event) {
        const idx = parseInt(event.target.dataset.idx, 10);
        const dir = event.target.dataset.dir;
        const target = dir === 'up' ? idx - 1 : idx + 1;
        this._updateQref(event, qc => {
            if (target < 0 || target >= qc.columns.length) return qc;
            const cols = [...qc.columns];
            [cols[idx], cols[target]] = [cols[target], cols[idx]];
            return { ...qc, columns: recomputeFirstLast(cols) };
        });
    }

    handleCopyQueries() {
        const text = this.queryReferenceText;
        const done = () => {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Copied',
                message: 'Query reference copied to your clipboard.',
                variant: 'success'
            }));
        };
        try {
            navigator.clipboard.writeText(text)
                .then(done)
                .catch(() => { this._fallbackCopyText(text, done); });
        } catch {
            this._fallbackCopyText(text, done);
        }
    }

    _fallbackCopyText(text, done) {
        const ta = document.createElement('textarea');
        ta.value = text;
        ta.style.cssText = 'position:fixed;opacity:0;';
        document.body.appendChild(ta);
        ta.focus();
        ta.select();
        try { document.execCommand('copy'); done(); } catch { /* silent */ }
        document.body.removeChild(ta);
    }

    handleCopyPrompt() {
        const prompt = this.weaveAiPrompt;
        try {
            navigator.clipboard.writeText(prompt)
                .then(() => this._setCopied())
                .catch(() => this._fallbackCopy(prompt));
        } catch {
            this._fallbackCopy(prompt);
        }
    }

    // ── AI Step 3 — Conditional block handlers ────────────────────────────────

    handleAiCondAdd() {
        const id = ++_aiCondSeq;
        this.aiConditionals = [...this.aiConditionals, {
            id,
            num: id,
            description: '',
            condType: 'truthy',
            fieldPath: '',
            operator: '==',
            value: '',
            ifContent: '',
            elseContent: '',
            showIfPicker: false,
            showElsePicker: false,
            isExpression: false
        }];
    }

    handleAiCondRemove(event) {
        const id = Number(event.currentTarget.dataset.id);
        this.aiConditionals = this.aiConditionals.filter(c => c.id !== id);
    }

    _updateAiCond(id, patch) {
        this.aiConditionals = this.aiConditionals.map(c => {
            if (c.id !== id) return c;
            const updated = { ...c, ...patch };
            updated.isExpression = updated.condType === 'expression';
            return updated;
        });
    }

    handleAiCondDescChange(event) {
        this._updateAiCond(Number(event.currentTarget.dataset.id), { description: event.detail.value });
    }

    handleAiCondTypeChange(event) {
        this._updateAiCond(Number(event.currentTarget.dataset.id), { condType: event.detail.value });
    }

    handleAiCondFieldChange(event) {
        this._updateAiCond(Number(event.currentTarget.dataset.id), { fieldPath: event.detail.value });
    }

    handleAiCondOperatorChange(event) {
        this._updateAiCond(Number(event.currentTarget.dataset.id), { operator: event.detail.value });
    }

    handleAiCondValueChange(event) {
        this._updateAiCond(Number(event.currentTarget.dataset.id), { value: event.detail.value });
    }

    handleAiCondIfContentChange(event) {
        this._updateAiCond(Number(event.currentTarget.dataset.id), { ifContent: event.detail.value });
    }

    handleAiCondElseContentChange(event) {
        this._updateAiCond(Number(event.currentTarget.dataset.id), { elseContent: event.detail.value });
    }

    handleAiCondIfPickerToggle(event) {
        const id = Number(event.currentTarget.dataset.id);
        this.aiConditionals = this.aiConditionals.map(c => ({
            ...c,
            showIfPicker: c.id === id ? !c.showIfPicker : false,
            showElsePicker: false
        }));
        this.aiCondTagSearch = '';
    }

    handleAiCondElsePickerToggle(event) {
        const id = Number(event.currentTarget.dataset.id);
        this.aiConditionals = this.aiConditionals.map(c => ({
            ...c,
            showElsePicker: c.id === id ? !c.showElsePicker : false,
            showIfPicker: false
        }));
        this.aiCondTagSearch = '';
    }

    handleAiCondTagSearch(event) {
        this.aiCondTagSearch = event.target.value;
    }

    handleInsertAiCondTag(event) {
        const tag = event.currentTarget.dataset.tag;
        const id = Number(event.currentTarget.dataset.id);
        const target = event.currentTarget.dataset.target;
        this._updateAiCond(id, {
            [target]: ((this.aiConditionals.find(c => c.id === id) || {})[target] || '') + tag,
            showIfPicker: false,
            showElsePicker: false
        });
        this.aiCondTagSearch = '';
    }

    // ── Helpers ───────────────────────────────────────────────────────────────

    _loadImages() {
        if (!this._draftTemplate.id) return;
        this.isLoadingImages = true;
        getTemplateFiles({ templateId: this._draftTemplate.id, fileType: 'image' })
            .then(files => {
                const existing = new Map(this.templateImages.map(i => [i.cvId, i]));
                this.templateImages = (files || []).map(f => {
                    const prev = existing.get(f.contentVersionId);
                    return {
                        cvId: f.contentVersionId,
                        docId: f.contentDocumentId,
                        name: f.title,
                        fileType: f.fileType,
                        publicUrl: prev?.publicUrl || '',
                        loading: false,
                        aiSelected: prev?.aiSelected || false
                    };
                });
            })
            .catch(() => {})
            .finally(() => { this.isLoadingImages = false; });
    }

    _appendHtml(snippet) {
        const lirt = this.template.querySelector('c-weave-rich-text-editor');
        const current = (lirt ? lirt.value : null) ?? this.htmlContent ?? '';
        this.htmlContent = current + snippet;
        this._emitHtmlChanged();
    }

    _closeAllInsertPanels() {
        this.showInsertImage = false;
        this.showInsertAsset = false;
        this.showInsertQuery = false;
        this.showInsertMerge = false;
        this.showInsertCta = false;
        this.showInsertConditional = false;
        this.showCondIfTagPicker = false;
        this.showCondElseTagPicker = false;
        this.condTagSearch = '';
        this.insertImageUrl = '';
        this.showManualImageUrl = false;
        this.imgWidth = '';
        this.imgHeight = '';
        this.selectedInsertMergeField = '';
        this.selectedMergeQueryId = '';
        this.mergeAsTable = false;
        this.mergeColumns = [];
        this.mergeGroupLevels = [];
        this.ctaLabel = 'Click Here';
        this.ctaHref = '#';
        this.showCtaTagPicker = false;
        this.ctaTagSearch = '';
    }

    // Templates created by API/migration have no htmlMode flag: fall back to the first plain Body component
    // that carries HTML, so the builder is not empty and saving updates it instead of duplicating content.
    // Header/Footer zones are new — they only ever look for the flagged component, never that legacy fallback.
    _findHtmlSource(components, region) {
        const list = components || [];
        const flagged = list.find(c => this._isHtmlModeComponent(c) && (c.region || 'Body') === region);
        if (flagged) return flagged;
        if (region === 'Body') {
            return list.find(c => c && c.region === 'Body' && c.canvasMode !== true
                && c.componentType !== 'Related Table' && c.htmlOutput) || null;
        }
        return null;
    }

    _isHtmlModeComponent(c) {
        if (!c) return false;
        try {
            const cfg = c.configJson ? JSON.parse(c.configJson) : {};
            return cfg.htmlMode === true;
        } catch { return false; }
    }

    _emitHtmlChanged() {
        const region = this.activeRegion;
        const existing = this._findHtmlSource(this._draftTemplate.components, region);
        const otherComps = (this._draftTemplate.components || []).filter(c => c !== existing);
        const htmlComp = {
            id: existing?.id || null,
            localKey: existing?.localKey || ('html-mode-content-' + region.toLowerCase()),
            name: region === 'Body' ? 'HTML Content' : region + ' Content',
            componentType: 'HTML Block',
            region,
            displayOrder: 0,
            htmlOutput: this.htmlContent,
            configJson: '{"htmlMode":true}',
            canvasMode: false
        };
        this.dispatchEvent(new CustomEvent('componentschanged', {
            detail: { components: [...otherComps, htmlComp] },
            bubbles: false
        }));
    }

    _setCopied() {
        this.promptCopied = true;
        clearTimeout(this._copyTimer);
        this._copyTimer = setTimeout(() => { this.promptCopied = false; }, COPY_RESET_MS);
    }

    _fallbackCopy(text) {
        const ta = document.createElement('textarea');
        ta.value = text;
        ta.style.cssText = 'position:fixed;opacity:0;';
        document.body.appendChild(ta);
        ta.focus();
        ta.select();
        try { document.execCommand('copy'); this._setCopied(); } catch { /* silent */ }
        document.body.removeChild(ta);
    }
}
