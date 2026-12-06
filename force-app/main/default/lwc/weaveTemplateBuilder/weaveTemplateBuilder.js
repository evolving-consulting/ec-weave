import { LightningElement, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import isSandboxOrg from '@salesforce/apex/WeaveTemplateBuilderController.isSandboxOrg';
import getTemplates from '@salesforce/apex/WeaveTemplateBuilderController.getTemplates';
import getAvailableObjects from '@salesforce/apex/WeaveTemplateBuilderController.getAvailableObjects';
import getOrgWideEmailAddresses from '@salesforce/apex/WeaveTemplateBuilderController.getOrgWideEmailAddresses';
import getRelatedObjectsForQuery from '@salesforce/apex/WeaveTemplateBuilderController.getRelatedObjectsForQuery';
import getFieldsForObject from '@salesforce/apex/WeaveTemplateBuilderController.getFieldsForObject';
import getUpdateableFieldsForObject from '@salesforce/apex/WeaveTemplateBuilderController.getUpdateableFieldsForObject';
import loadTemplate from '@salesforce/apex/WeaveTemplateBuilderController.loadTemplate';
import saveTemplate from '@salesforce/apex/WeaveTemplateBuilderController.saveTemplate';
import deleteTemplate from '@salesforce/apex/WeaveTemplateBuilderController.deleteTemplate';
import getTemplateFiles from '@salesforce/apex/WeaveTemplateBuilderController.getTemplateFiles';
import createPublicImageLink from '@salesforce/apex/WeaveTemplateBuilderController.createPublicImageLink';
import deleteTemplateFile from '@salesforce/apex/WeaveTemplateBuilderController.deleteTemplateFile';
import previewTemplate from '@salesforce/apex/WeaveTemplateBuilderController.previewTemplate';
import previewTemplatePdf from '@salesforce/apex/WeaveTemplateBuilderController.previewTemplatePdf';
import sendTestEmail from '@salesforce/apex/WeaveTemplateBuilderController.sendTestEmail';
import createScheduledSend from '@salesforce/apex/WeaveTemplateBuilderController.createScheduledSend';
import scheduleRecurringEmail from '@salesforce/apex/WeaveEmailTemplateController.scheduleRecurringEmail';
import getScheduledSends from '@salesforce/apex/WeaveTemplateBuilderController.getScheduledSends';
import cancelScheduledSend from '@salesforce/apex/WeaveTemplateBuilderController.cancelScheduledSend';
import sendScheduledSendNow from '@salesforce/apex/WeaveTemplateBuilderController.sendScheduledSendNow';
import getBrands from '@salesforce/apex/WeaveTemplateBuilderController.getBrands';
import loadBrand from '@salesforce/apex/WeaveTemplateBuilderController.loadBrand';
import saveBrand from '@salesforce/apex/WeaveTemplateBuilderController.saveBrand';
import deleteBrand from '@salesforce/apex/WeaveTemplateBuilderController.deleteBrand';
import getBrandFiles from '@salesforce/apex/WeaveTemplateBuilderController.getBrandFiles';
import createBrandPublicImageLink from '@salesforce/apex/WeaveTemplateBuilderController.createBrandPublicImageLink';
import deleteBrandFile from '@salesforce/apex/WeaveTemplateBuilderController.deleteBrandFile';
import getSectionsSummary from '@salesforce/apex/WeaveTemplateBuilderController.getSectionsSummary';
import getCTAs from '@salesforce/apex/WeaveTemplateBuilderController.getCTAs';
import saveCTA from '@salesforce/apex/WeaveTemplateBuilderController.saveCTA';
import deleteCTA from '@salesforce/apex/WeaveTemplateBuilderController.deleteCTA';
import getConditionals from '@salesforce/apex/WeaveTemplateBuilderController.getConditionals';
import saveConditional from '@salesforce/apex/WeaveTemplateBuilderController.saveConditional';
import deleteConditional from '@salesforce/apex/WeaveTemplateBuilderController.deleteConditional';
// cloneQuery server method available via WeaveTemplateBuilderController.cloneQuery — used by composer, not builder (builder clones locally)
import getAssets from '@salesforce/apex/WeaveTemplateBuilderController.getAssets';
import saveAsset from '@salesforce/apex/WeaveTemplateBuilderController.saveAsset';
import deleteAsset from '@salesforce/apex/WeaveTemplateBuilderController.deleteAsset';
import createAssetPublicLink from '@salesforce/apex/WeaveTemplateBuilderController.createAssetPublicLink';
import getActiveSegments from '@salesforce/apex/WeaveTemplateBuilderController.getActiveSegments';
import cloneTemplate from '@salesforce/apex/WeaveTemplateBuilderController.cloneTemplate';
import getSchedulerStatus from '@salesforce/apex/WeaveTemplateBuilderController.getSchedulerStatus';
import activateScheduler from '@salesforce/apex/WeaveTemplateBuilderController.activateScheduler';
import deactivateScheduler from '@salesforce/apex/WeaveTemplateBuilderController.deactivateScheduler';
import getSignerFormFields from '@salesforce/apex/WeaveSignatureAuraController.getSignerFormFields';
import upsertSignerFormField from '@salesforce/apex/WeaveSignatureAuraController.upsertSignerFormField';
import deleteSignerFormField from '@salesforce/apex/WeaveSignatureAuraController.deleteSignerFormField';
import { stripNamespaceAll } from 'c/weaveRecordUtils';
import { GLOBAL_TAGS, filterGlobalTags } from 'c/weaveGlobalTags';

const STATUS_OPTIONS = [
  { label: 'Draft', value: 'Draft' },
  { label: 'Active', value: 'Active' },
  { label: 'Inactive', value: 'Inactive' }
];
const COMPONENT_TYPE_OPTIONS = [
  { label: 'Text', value: 'Text' },
  { label: 'Related Table', value: 'Related Table' },
  { label: 'Divider', value: 'Divider' },
  { label: 'Spacer', value: 'Spacer' },
  { label: 'Image', value: 'Image' },
  { label: 'Button', value: 'Button' },
  { label: 'HTML Block', value: 'HTML Block' }
];
const REGION_OPTIONS = [
  { label: 'Header', value: 'Header' },
  { label: 'Body', value: 'Body' },
  { label: 'Footer', value: 'Footer' }
];
const ACTION_TYPE_OPTIONS = [
  { label: 'Update Field', value: 'Update Field' },
  { label: 'Create Task', value: 'Create Task' }
];
const RECIPIENT_TYPE_OPTIONS = [
  { label: 'To', value: 'To' },
  { label: 'CC', value: 'CC' },
  { label: 'BCC', value: 'BCC' }
];
const RECIPIENT_SOURCE_OPTIONS = [
  { label: 'Parent Field', value: 'Parent Field' },
  { label: 'Related Records (from query)', value: 'Related Records' },
  { label: 'Manual (static email)', value: 'Manual' },
  { label: 'Dynamic Segment', value: 'Dynamic Segment' }
];
const VALUE_TYPE_OPTIONS = [
  { label: 'Static Text', value: 'Static' },
  { label: 'Merge Tag / Field', value: 'Merge Tag' }
];
const ASSIGNED_TO_OPTIONS = [
  { label: 'Current User', value: 'Current User' },
  { label: 'Record Owner', value: 'Record Owner' },
  { label: 'Specific User', value: 'Specific User' }
];
const DUE_DATE_OPTIONS = [
  { label: 'Same Day as Send', value: 'Same Day' },
  { label: 'Days After Send', value: 'N Days After Send' }
];
const TASK_STATUS_OPTIONS = [
  { label: 'Completed', value: 'Completed' },
  { label: 'Not Started', value: 'Not Started' },
  { label: 'In Progress', value: 'In Progress' }
];
const TASK_PRIORITY_OPTIONS = [
  { label: 'Normal', value: 'Normal' },
  { label: 'High', value: 'High' },
  { label: 'Low', value: 'Low' }
];
const BUTTON_COLOR_OPTIONS = [
  { label: 'Teal (Default)', value: '#1f5f5b' },
  { label: 'Blue', value: '#0070d2' },
  { label: 'Green', value: '#27ae60' },
  { label: 'Red', value: '#c0392b' },
  { label: 'Orange', value: '#e67e22' },
  { label: 'Gray', value: '#6b7280' }
];

const FROM_EMAIL_TYPE_OPTIONS = [
  { label: 'Current User', value: 'CurrentUser' },
  { label: 'Org Wide Email', value: 'OrgWide' }
];
const REPLY_TO_MODE_OPTIONS = [
  { label: 'Default (reply to sender)', value: 'None' },
  { label: 'Specific email address', value: 'Specific' },
  { label: 'Record owner', value: 'Owner' },
  { label: 'Email field on record', value: 'Field' }
];
const OWNER_REPLY_TO_TAG = '{{Parent.Owner.Email}}';
const PARENT_TAG_RE = /^\{\{\s*Parent\.([A-Za-z0-9_.]+)\s*\}\}$/;

// Reply_To__c holds a literal address or a single {{Parent.X}} tag; derive the UI mode from it.
function replyToModeOf(value) {
  const v = (value || '').trim();
  if (!v) return 'None';
  const m = v.match(PARENT_TAG_RE);
  if (m) return m[1] === 'Owner.Email' ? 'Owner' : 'Field';
  return 'Specific';
}
const OUTPUT_TYPE_OPTIONS = [
  { label: 'Email', value: 'Email' },
  { label: 'Document', value: 'Document' }
];
const SCHEDULE_OUTPUT_TYPE_OPTIONS = [
  { label: 'Email', value: 'Email' },
  { label: 'PDF', value: 'PDF' },
  { label: 'Email + PDF', value: 'Email + PDF' }
];
const DOCUMENT_FORMAT_OPTIONS = [
  { label: 'PDF', value: 'PDF' }
];
const PDF_PAGE_SIZE_OPTIONS = [
  { label: 'Letter (8.5 × 11 in)', value: 'Letter' },
  { label: 'Legal (8.5 × 14 in)', value: 'Legal' },
  { label: 'A4 (8.27 × 11.69 in)', value: 'A4' },
  { label: 'A3 (11.69 × 16.54 in)', value: 'A3' },
  { label: 'A5 (5.83 × 8.27 in)', value: 'A5' },
  { label: 'Custom', value: 'Custom' }
];
const PAGE_ORIENTATION_OPTIONS = [
  { label: 'Portrait', value: 'Portrait' },
  { label: 'Landscape', value: 'Landscape' }
];
const ATTACHMENT_SOURCE_OPTIONS = [
  { label: 'Static File', value: 'Static File' },
  { label: 'Source Record Files', value: 'Source Record Files' },
  { label: 'Related Record Files', value: 'Related Record Files' }
];

const IMAGE_SOURCE_OPTIONS = [
  { label: 'Source Record Files', value: 'Source Record Files' },
  { label: 'Related Record Files', value: 'Related Record Files' }
];

const IMAGE_LAYOUT_OPTIONS = [
  { label: 'Full Width', value: 'Full Width' },
  { label: '2 Columns', value: '2 Columns' },
  { label: '3 Columns', value: '3 Columns' },
  { label: 'Fixed Width', value: 'Fixed Width' }
];

const IMAGE_SORT_OPTIONS = [
  { label: 'Title A-Z', value: 'Title A-Z' },
  { label: 'Newest', value: 'Newest' },
  { label: 'Oldest', value: 'Oldest' }
];

const CTA_ALIGNMENT_OPTIONS = [
  { label: 'Left', value: 'Left' },
  { label: 'Center', value: 'Center' },
  { label: 'Right', value: 'Right' }
];
const CONDITIONAL_TYPE_OPTIONS = [
  { label: 'Expression', value: 'Expression' },
  { label: 'Truthy (field has value)', value: 'Truthy' },
  { label: 'Falsy (field is blank)', value: 'Falsy' }
];
const CONDITIONAL_OPERATOR_OPTIONS = [
  { label: '== (equals)', value: '==' },
  { label: '!= (not equals)', value: '!=' },
  { label: '> (greater than)', value: '>' },
  { label: '< (less than)', value: '<' },
  { label: '>= (greater or equal)', value: '>=' },
  { label: '<= (less or equal)', value: '<=' }
];

let _localKeyCounter = 0;
function nextKey() { return 'local-' + (++_localKeyCounter); }

function parseSoqlObject(soql) {
  if (!soql) return '';
  const match = soql.match(/FROM\s+(\w+)/i);
  return match ? match[1] : '';
}

// A Related Records recipient persists only the query's object + parent lookup (that's what the
// resolver sends from), not the query itself. Re-link it to the matching template query on load
// so the builder's "Linked Query" picker shows the saved choice instead of coming back blank.
function withRecipientQueryLink(recipient, queries) {
  const r = { ...recipient, localKey: recipient.localKey || nextKey() };
  if (r.recipientSourceType !== 'Related Records' || r._linkedQueryLocalKey || !r.sourceObjectApiName) return r;
  const lower = v => (v || '').toLowerCase();
  const candidates = (queries || []).filter(q =>
    lower(q.soqlObject) === lower(r.sourceObjectApiName) &&
    (!r.parentLookupFieldApiName || lower(q.parentLookupField) === lower(r.parentLookupFieldApiName))
  );
  if (candidates.length === 0) return r;
  // Several queries on the same object: prefer the one that selects the recipient's email field.
  const email = lower(r.emailFieldApiName);
  const selectsEmail = q => {
    const m = (q.soqlQuery || '').match(/SELECT\s+(.+?)\s+FROM/i);
    return !!m && m[1].split(',').some(f => lower(f.trim()) === email);
  };
  const match = candidates.find(selectsEmail) || candidates[0];
  return { ...r, _linkedQueryLocalKey: match.localKey };
}

function emptyTemplate() {
  return {
    id: null, name: '', apiName: '', status: 'Draft',
    parentObjectApiName: '', defaultFromEmail: '', replyTo: '', description: '',
    allowUserEditBeforeSend: true, storeEmailHistory: true, showCurrencySymbol: true,
    subjectTemplate: '', subjectVariantB: '',
    brandId: null, brandName: null,
    queries: [], components: [], recipients: [], actions: [],
    deletedQueryIds: [], deletedComponentIds: [], deletedRecipientIds: [], deletedActionIds: [],
    attachments: [], deletedAttachmentIds: [],
    imageSources: [], deletedImageSourceIds: [],
    brandRules: [], deletedBrandRuleIds: [],
    canvasPageSize: 'Letter', canvasOrientation: 'Portrait', templateOutputType: 'Email',
    documentFormat: 'PDF', pdfPageSize: 'Letter', pdfPageWidthIn: null, pdfPageHeightIn: null,
    signerRoles: null,
    pageMarginTopOverrideIn: null, pageMarginRightOverrideIn: null,
    pageMarginBottomOverrideIn: null, pageMarginLeftOverrideIn: null
  };
}

// ── List pagination ────────────────────────────────────────────────────────
// Both lists hold configuration records and are already filtered client-side,
// so paging is a pure slice over the filtered array — no extra round trips.
const DEFAULT_PAGE_SIZE = 25;
const MIN_PAGE_SIZE = 10;
const PAGE_SIZE_OPTIONS = [
  { label: '10 per page',  value: '10'  },
  { label: '25 per page',  value: '25'  },
  { label: '50 per page',  value: '50'  },
  { label: '100 per page', value: '100' }
];

function pageCount(total, size) {
  return total === 0 ? 1 : Math.ceil(total / size);
}

/** Keeps the page in range when filtering or a refresh shrinks the list under it. */
function clampPage(page, count) {
  return Math.min(Math.max(1, page), count);
}

function pageSlice(list, page, size) {
  const start = (page - 1) * size;
  return list.slice(start, start + size);
}

function rangeLabel(total, page, size, noun) {
  if (total === 0) return 'No ' + noun + 's';
  const first = (page - 1) * size + 1;
  const last = Math.min(total, page * size);
  return 'Showing ' + first + '–' + last + ' of ' + total + ' ' + noun + (total === 1 ? '' : 's');
}


function emptyBrand() {
  return {
    id: null, name: '', apiName: '', displayName: '', status: 'Active',
    primaryColor: '#2261D5', secondaryColor: '#5948F1',
    logoUrl: '', logoContentDocumentId: null,
    orgWideEmailAddress: '', physicalAddress: '',
    unsubscribeUrl: '', unsubscribeLabel: 'Unsubscribe',
    headerHtml: '', headerEditorMode: 'Visual',
    footerHtml: '', footerEditorMode: 'Visual',
    pageNumberEnabled: false,
    pageNumberFormat: 'Page {{Page.Number}} of {{Page.Count}}',
    pageNumberPosition: 'Center',
    headerHeightIn: null, footerHeightIn: null,
    headerFlushToEdge: true, footerFlushToEdge: true,
    pageMarginLeftIn: null, pageMarginRightIn: null,
    description: '', returnUrl: '', inPersonConsentText: ''
  };
}

function emptyAsset() {
  return {
    id: null, name: '', description: '', status: 'Active', assetType: 'Image',
    contentDocumentId: null, publicUrl: '', tags: ''
  };
}

const ASSET_TYPE_OPTIONS = [
  { label: 'Image', value: 'Image' },
  { label: 'Icon', value: 'Icon' },
  { label: 'Logo', value: 'Logo' },
  { label: 'Other', value: 'Other' }
];
const ASSET_STATUS_OPTIONS = [
  { label: 'Active', value: 'Active' },
  { label: 'Inactive', value: 'Inactive' }
];

function statusPillClass(status) {
  const s = (status || 'draft').toLowerCase();
  return 'status-pill status-pill_' + (s === 'active' ? 'active' : s === 'inactive' ? 'archived' : 'draft');
}

export default class WeaveTemplateBuilder extends LightningElement {
  @track templates = [];
  @track draftTemplate = emptyTemplate();
  @track isEditing = false;
  @track isLoading = false;
  @track errorMessage = null;
  @track licenseReadOnly = false;
  @track activeTab = 'settings';
  @track objectOptions = [];
  @track relatedObjectOptions = [];
  @track relatedObjectMeta = {}; // apiName -> { type, connectorField }
  @track orgWideEmailOptions = [];
  @track newComponentType = 'Text';
  @track newComponentRegion = 'Body';
  @track newActionType = 'Update Field';
  @track showQueryModal = false;
  @track editingQuery = {};
  @track editingQueryKey = null;
  @track editingQueryRelatedObjectOptions = [];
  @track editingQueryRelatedObjectMeta = {};
  @track editingQueryParentObjectApiName = null;
  @track showComponentModal = false;
  @track editingComponent = {};
  @track editingComponentKey = null;
  @track componentEditorMode = 'rich';
  @track parentFieldsForMergeTags = [];
  @track isLoadingMergeTags = false;
  @track mergeTagSearch = '';
  @track previewRecordId = '';
  @track previewSubject = '';
  @track previewHtml = '';
  @track previewIsLoading = false;
  @track isPreviewingPdf = false;
  @track isSendingTest = false;
  @track scheduleDateTime = '';
  @track scheduleDate = '';
  @track scheduleTime = '09:00';
  @track scheduleType = 'Bulk';
  @track scheduleMode = 'once';
  @track scheduleBulkFilter = '';
  @track scheduleOutputType = 'Email';
  @track isScheduling = false;
  @track recurringDays = [];
  @track recurringTime = '09:00';
  @track recurringStartDate = '';
  @track recurringEndType = 'noEnd';
  @track recurringEndDate = '';
  @track recurringMaxSends = '';
  @track scheduledSends = [];
  @track isLoadingSchedules = false;
  @track libraryFilter = 'all';
  @track searchTerm = '';
  @track showInfoBanner = true;
  @track isDirty = false;
  @track _fromEmailType = null;
  @track _replyToMode = null;
  replyToModeOptions = REPLY_TO_MODE_OPTIONS;
  @track showRecipientModal = false;
  @track editingRecipient = {};
  @track editingRecipientKey = null;
  @track showActionModal = false;
  @track editingAction = {};
  @track editingActionKey = null;
  @track showBrandRuleModal = false;
  @track editingBrandRule = {};
  @track editingBrandRuleKey = null;
  @track rulesSubSection = 'ctas';
  @track ctas = [];
  @track conditionals = [];
  @track editingCta = null;
  @track editingConditional = null;
  @track isLoadingCtas = false;
  @track isLoadingConditionals = false;
  @track showConditionalElse = false;
  @track condMergeTagSearch = '';
  _activeCondTarget = 'true';
  @track expandedQueryKey = null;
  @track updateableFields = [];
  @track _actionFocusedField = null;
  @track templateImages = [];
  @track templateAttachments = [];
  @track isLoadingFiles = false;
  @track signerFormFields = [];
  @track signerRolesList = [];
  _roleKeyCounter = 0;
  @track isEditingSignerField = false;
  @track showSignerFieldModal = false;
  @track draftSignerField = {};
  @track isSignerFieldLoading = false;
  @track selectedAttachmentRuleKey = null;
  @track selectedImageSourceKey = null;
  @track sidebarView = 'templates';
  @track brands = [];
  @track draftBrand = emptyBrand();
  @track isBrandEditing = false;
  @track isBrandLoading = false;
  @track brandFilter = 'all';
  @track brandSearchTerm = '';
  @track brandImages = [];
  @track isLoadingBrandFiles = false;
  @track brandHeaderEditorMode = 'Visual';
  @track brandFooterEditorMode = 'Visual';
  @track brandActiveTab = 'identity';
  @track copiedTag = null;
  @track insertedTag = null;
  @track brandPage = 1;
  @track brandPageSize = DEFAULT_PAGE_SIZE;
  @track templatePage = 1;
  @track templatePageSize = DEFAULT_PAGE_SIZE;
  @track assets = [];
  @track draftAsset = emptyAsset();
  @track isAssetEditing = false;
  @track isAssetSaving = false;
  @track assetFilter = 'all';
  @track assetSearchTerm = '';
  @track assetPage = 1;
  @track assetPageSize = DEFAULT_PAGE_SIZE;
  @track marginEntryMode = 'in';
  @track sectionsSummary = [];
  @track isLoadingSections = false;
  // Which brand editor the user last interacted with — decides where an image chip inserts.
  _lastBrandEditor = 'header';
  @track availableSegments = [];
  @track showCloneModal = false;
  @track cloneSourceId = null;
  @track cloneName = '';
  @track cloneApiName = '';
  @track cloneError = null;
  @track cloneOutputType = 'Email';
  @track isCloning = false;
  @track schedulerStatus = null;
  @track isLoadingScheduler = false;
  @track selectedFrequency = 'every_hour';
  @track isTogglingScheduler = false;

  // Brand AI Prompt Builder
  @track showBrandAiModal = false;
  @track brandAiStep = 1;
  @track brandAiHeaderDesc = '';
  @track brandAiFooterDesc = '';
  @track brandAiImages = []; // { id, title, publicUrl, imgTag, width, include }
  @track brandPromptCopied = false;
  @track brandSfRulesExpanded = false;
  _brandCopyTimer = null;

  statusOptions = STATUS_OPTIONS;
  fromEmailTypeOptions = FROM_EMAIL_TYPE_OPTIONS;
  outputTypeOptions = OUTPUT_TYPE_OPTIONS;
  scheduleOutputTypeOptions = SCHEDULE_OUTPUT_TYPE_OPTIONS;
  documentFormatOptions = DOCUMENT_FORMAT_OPTIONS;
  pdfPageSizeOptions = PDF_PAGE_SIZE_OPTIONS;
  pageOrientationOptions = PAGE_ORIENTATION_OPTIONS;
  componentTypeOptions = COMPONENT_TYPE_OPTIONS;
  regionOptions = REGION_OPTIONS;
  actionTypeOptions = ACTION_TYPE_OPTIONS;
  recipientTypeOptions = RECIPIENT_TYPE_OPTIONS;
  recipientSourceOptions = RECIPIENT_SOURCE_OPTIONS;
  valueTypeOptions = VALUE_TYPE_OPTIONS;
  assignedToOptions = ASSIGNED_TO_OPTIONS;
  dueDateOptions = DUE_DATE_OPTIONS;
  taskStatusOptions = TASK_STATUS_OPTIONS;
  taskPriorityOptions = TASK_PRIORITY_OPTIONS;
  buttonColorOptions = BUTTON_COLOR_OPTIONS;

  isSandbox = false;

  connectedCallback() {
    this.loadData();
    // Keep the library current when templates are created elsewhere (another tab, Flow, import).
    this._onVisible = () => { if (document.visibilityState === 'visible') this._refreshTemplates(); };
    document.addEventListener('visibilitychange', this._onVisible);
    window.addEventListener('focus', this._onVisible);
    // eslint-disable-next-line @lwc/lwc/no-async-operation
    this._poll = setInterval(() => { if (document.visibilityState === 'visible') this._refreshTemplates(); }, 30000);
    Promise.resolve(isSandboxOrg()).then(v => { this.isSandbox = v === true; }).catch(() => { this.isSandbox = false; });
  }

  disconnectedCallback() {
    document.removeEventListener('visibilitychange', this._onVisible);
    window.removeEventListener('focus', this._onVisible);
    clearInterval(this._poll);
  }

  // Silent template-list refresh (no spinner, never touches an open editor/modal).
  _refreshTemplates() {
    if (!this.isLibraryView || this.showCloneModal) return Promise.resolve();
    return getTemplates()
      .then(templates => { this.templates = this._mapTemplates(templates); })
      .catch(() => { /* silent: next refresh will retry */ });
  }

  _mapTemplates(templates) {
    const objMap = {};
    (this.objectOptions || []).forEach(o => {
      const m = /^(.*) \(([^)]+)\)$/.exec(o.label);
      objMap[o.value] = m ? m[1] : o.label;
    });
    return (templates || []).map(t => ({
      ...t,
      statusClass: statusPillClass(t.status),
      statusLabel: t.status || 'Draft',
      parentObjectLabel: objMap[t.parentObjectApiName] || t.parentObjectApiName || '',
      lastModifiedDisplay: t.lastModifiedDate ? new Date(t.lastModifiedDate).toLocaleString() : ''
    }));
  }

  loadData() {
    this.isLoading = true;
    this.errorMessage = null;
    Promise.all([
      getTemplates(),
      getAvailableObjects(),
      getOrgWideEmailAddresses(),
      getBrands()
    ])
    .then(([templates, objects, emails, brands]) => {
      this.brands = (brands || []).map(b => ({
        ...b,
        primaryColorStyle: 'background-color:' + (b.primaryColor || '#ccc'),
        secondaryColorStyle: 'background-color:' + (b.secondaryColor || '#ccc'),
        lastModifiedDisplay: b.lastModifiedDate ? new Date(b.lastModifiedDate).toLocaleString() : '',
        statusPillClass: 'status-pill ' + ((b.status || '').toLowerCase() === 'active' ? 'status-pill_active' : 'status-pill_draft')
      }));
      const objMap = {};
      (objects || []).forEach(o => { objMap[o.apiName] = o.label; });
      this.objectOptions = (objects || []).map(o => ({ label: o.label + ' (' + o.apiName + ')', value: o.apiName }));
      this.templates = (templates || []).map(t => ({
        ...t,
        statusClass: statusPillClass(t.status),
        statusLabel: t.status || 'Draft',
        parentObjectLabel: objMap[t.parentObjectApiName] || t.parentObjectApiName || '',
        lastModifiedDisplay: t.lastModifiedDate ? new Date(t.lastModifiedDate).toLocaleString() : ''
      }));
      this.orgWideEmailOptions = [{ label: '-- Org Default --', value: '' }]
        .concat((emails || []).map(e => ({ label: e.displayName + ' <' + e.address + '>', value: e.address })));
    })
    .catch(err => { this.errorMessage = this.extractError(err); })
    .finally(() => { this.isLoading = false; });
  }

  // ── View state ──────────────────────────────────────────────────────────────

  get isTemplatesView() { return this.sidebarView === 'templates'; }
  get isBrandsView()    { return this.sidebarView === 'brands' && !this.isBrandEditing; }
  get isBrandEditorView() { return this.sidebarView === 'brands' && this.isBrandEditing; }
  get isAssetsView()    { return this.sidebarView === 'assets'; }
  get sidebarNavClassTemplates() { return 'sidebar-nav-btn' + (this.sidebarView === 'templates' ? ' sidebar-nav-btn_active' : ''); }
  get sidebarNavClassBrands()    { return 'sidebar-nav-btn' + (this.sidebarView === 'brands'    ? ' sidebar-nav-btn_active' : ''); }
  get sidebarNavClassAssets()    { return 'sidebar-nav-btn' + (this.sidebarView === 'assets'    ? ' sidebar-nav-btn_active' : ''); }

  get filteredBrands() {
    let list = this.brands;
    if (this.brandFilter !== 'all') list = list.filter(b => (b.status || '').toLowerCase() === this.brandFilter);
    if (this.brandSearchTerm) {
      const t = this.brandSearchTerm.toLowerCase();
      list = list.filter(b => (b.name || '').toLowerCase().includes(t) || (b.displayName || '').toLowerCase().includes(t));
    }
    return list;
  }
  get hasBrands() { return this.filteredBrands.length > 0; }

  get brandPageCount() { return pageCount(this.filteredBrands.length, this.brandPageSize); }
  get brandPageSafe() { return clampPage(this.brandPage, this.brandPageCount); }
  get pagedBrands() { return pageSlice(this.filteredBrands, this.brandPageSafe, this.brandPageSize); }
  get brandRangeLabel() { return rangeLabel(this.filteredBrands.length, this.brandPageSafe, this.brandPageSize, 'brand'); }
  get brandHasPrevDisabled() { return this.brandPageSafe <= 1; }
  get brandHasNextDisabled() { return this.brandPageSafe >= this.brandPageCount; }
  get brandPagerHidden() { return this.filteredBrands.length <= MIN_PAGE_SIZE; }
  get brandPageSizeStr() { return String(this.brandPageSize); }

  handleBrandPrevPage() { this.brandPage = Math.max(1, this.brandPageSafe - 1); }
  handleBrandNextPage() { this.brandPage = Math.min(this.brandPageCount, this.brandPageSafe + 1); }
  handleBrandPageSize(event) {
    this.brandPageSize = parseInt(event.detail.value, 10) || DEFAULT_PAGE_SIZE;
    this.brandPage = 1;
  }

  get brandOptions() {
    const opts = [{ label: '-- No Brand --', value: '' }];
    (this.brands || []).filter(b => b.status === 'Active').forEach(b => {
      opts.push({ label: b.displayName || b.name, value: b.id });
    });
    return opts;
  }

  // ── Asset library ─────────────────────────────────────────────────────────

  get assetTypeOptions() { return ASSET_TYPE_OPTIONS; }
  get assetStatusOptions() { return ASSET_STATUS_OPTIONS; }

  get filteredAssets() {
    let list = this.assets;
    if (this.assetFilter !== 'all') list = list.filter(a => (a.assetType || '').toLowerCase() === this.assetFilter);
    if (this.assetSearchTerm) {
      const t = this.assetSearchTerm.toLowerCase();
      list = list.filter(a => (a.name || '').toLowerCase().includes(t) || (a.tags || '').toLowerCase().includes(t));
    }
    return list;
  }
  get hasAssets() { return this.filteredAssets.length > 0; }

  get assetPageCount() { return pageCount(this.filteredAssets.length, this.assetPageSize); }
  get assetPageSafe() { return clampPage(this.assetPage, this.assetPageCount); }
  get pagedAssets() { return pageSlice(this.filteredAssets, this.assetPageSafe, this.assetPageSize); }
  get assetRangeLabel() { return rangeLabel(this.filteredAssets.length, this.assetPageSafe, this.assetPageSize, 'asset'); }
  get assetHasPrevDisabled() { return this.assetPageSafe <= 1; }
  get assetHasNextDisabled() { return this.assetPageSafe >= this.assetPageCount; }
  get assetPagerHidden() { return this.filteredAssets.length <= MIN_PAGE_SIZE; }
  get assetPageSizeStr() { return String(this.assetPageSize); }

  get assetFilterTabClassAll()   { return 'filter-tab' + (this.assetFilter === 'all'   ? ' filter-tab_active' : ''); }
  get assetFilterTabClassImage() { return 'filter-tab' + (this.assetFilter === 'image' ? ' filter-tab_active' : ''); }
  get assetFilterTabClassIcon()  { return 'filter-tab' + (this.assetFilter === 'icon'  ? ' filter-tab_active' : ''); }
  get assetFilterTabClassLogo()  { return 'filter-tab' + (this.assetFilter === 'logo'  ? ' filter-tab_active' : ''); }
  get assetFilterTabClassOther() { return 'filter-tab' + (this.assetFilter === 'other' ? ' filter-tab_active' : ''); }

  handleAssetPrevPage() { this.assetPage = Math.max(1, this.assetPageSafe - 1); }
  handleAssetNextPage() { this.assetPage = Math.min(this.assetPageCount, this.assetPageSafe + 1); }
  handleAssetPageSize(event) {
    this.assetPageSize = parseInt(event.detail.value, 10) || DEFAULT_PAGE_SIZE;
    this.assetPage = 1;
  }
  handleAssetFilterChange(event) { this.assetFilter = event.currentTarget.dataset.filter; this.assetPage = 1; }
  handleAssetSearch(event) { this.assetSearchTerm = event.detail.value; this.assetPage = 1; }

  _mapAsset(a) {
    return { ...a, hasPublicUrl: !!a.publicUrl };
  }

  _refreshAssets() {
    getAssets({ assetType: null })
      .then(rows => { this.assets = (rows || []).map(a => this._mapAsset(a)); })
      .catch(err => { this.showToast('Error', this.extractError(err), 'error'); });
  }

  handleNewAsset() {
    this.draftAsset = emptyAsset();
    this.isAssetEditing = true;
  }

  handleEditAsset(event) {
    const assetId = event.currentTarget.dataset.id;
    const asset = (this.assets || []).find(a => a.id === assetId);
    if (!asset) return;
    this.draftAsset = { ...emptyAsset(), ...asset };
    this.isAssetEditing = true;
  }

  handleCancelAssetEdit() {
    this.isAssetEditing = false;
    this.draftAsset = emptyAsset();
  }

  handleAssetFieldChange(event) {
    const field = event.currentTarget.dataset.field;
    const value = event.detail ? event.detail.value : event.target.value;
    this.draftAsset = { ...this.draftAsset, [field]: value };
  }

  handleSaveAsset() {
    if (!this.draftAsset.name) { this.showToast('Error', 'Asset name is required.', 'error'); return; }
    this.isAssetSaving = true;
    saveAsset({ assetJson: JSON.stringify(this.draftAsset) })
      .then(saved => {
        this.draftAsset = this._mapAsset(saved);
        this._refreshAssets();
        this.showToast('Success', 'Asset saved.', 'success');
      })
      .catch(err => { this.showToast('Error', this.extractError(err), 'error'); })
      .finally(() => { this.isAssetSaving = false; });
  }

  handleDeleteAsset(event) {
    const assetId = event.currentTarget.dataset.id;
    deleteAsset({ assetId })
      .then(() => {
        this._refreshAssets();
        if (this.draftAsset.id === assetId) this.handleCancelAssetEdit();
        this.showToast('Success', 'Asset deleted.', 'success');
      })
      .catch(err => { this.showToast('Error', this.extractError(err), 'error'); });
  }

  /** lightning-file-upload is bound to the asset record (record-id), so the file is already
      linked — this just turns that ContentVersion into a public URL and stamps the asset. */
  handleAssetUploadFinished(event) {
    const assetId = this.draftAsset.id;
    const files = (event.detail && event.detail.files) || [];
    if (!assetId || files.length === 0) return;
    const file = files[0];
    createAssetPublicLink({ assetId, contentVersionId: file.contentVersionId })
      .then(url => {
        this.draftAsset = { ...this.draftAsset, publicUrl: url, contentDocumentId: file.documentId };
        this._refreshAssets();
        this.showToast('Success', 'Image uploaded.', 'success');
      })
      .catch(err => { this.showToast('Error', this.extractError(err), 'error'); });
  }

  handleAssetTagCopy(event) {
    const tag = event.currentTarget.dataset.tag;
    if (!tag) return;
    navigator.clipboard.writeText(tag).then(() => {
      this.copiedTag = tag;
      // eslint-disable-next-line @lwc/lwc/no-async-operation
      setTimeout(() => { this.copiedTag = null; }, 1800);
    }).catch(() => {
      this.showToast('Copy failed', 'Could not copy to clipboard.', 'error');
    });
  }

  get templateHasBrand() { return !!this.draftTemplate.brandId; }
  get selectedBrandName() { return this.draftTemplate.brandName || ''; }

  get templateBrandDetails() {
    if (!this.draftTemplate.brandId) return null;
    // Use draftBrand if it matches the template's selected brand; otherwise return name only
    const bd = this.draftBrand;
    if (bd && bd.id === this.draftTemplate.brandId) {
      return {
        displayName: bd.displayName || '',
        logoUrl: bd.logoUrl || '',
        primaryColor: bd.primaryColor || '',
        secondaryColor: bd.secondaryColor || '',
        headerHtml: bd.headerHtml || '',
        footerHtml: bd.footerHtml || ''
      };
    }
    return { displayName: this.draftTemplate.brandName || '' };
  }

  get brandHeaderEditorIsRich() { return this.brandHeaderEditorMode === 'Visual'; }
  get brandHeaderEditorIsHtml() { return this.brandHeaderEditorMode === 'HTML Source'; }
  get brandFooterEditorIsRich() { return this.brandFooterEditorMode === 'Visual'; }
  get brandFooterEditorIsHtml() { return this.brandFooterEditorMode === 'HTML Source'; }
  get brandHeaderToggleLabel() { return this.brandHeaderEditorIsRich ? '<> HTML Source' : 'Rich Text'; }
  get brandFooterToggleLabel() { return this.brandFooterEditorIsRich ? '<> HTML Source' : 'Rich Text'; }

  get hasBrandImages() { return (this.brandImages || []).length > 0; }
  get brandImagesWithUrls() { return (this.brandImages || []).filter(img => img.publicUrl); }
  get hasBrandImagesWithUrls() { return this.brandImagesWithUrls.length > 0; }

  get pageSizeOptions() { return PAGE_SIZE_OPTIONS; }

  get pageNumberPositionOptions() {
    return [
      { label: 'Left',   value: 'Left'   },
      { label: 'Center', value: 'Center' },
      { label: 'Right',  value: 'Right'  }
    ];
  }

  /** Tags that resolve the same way on every template, with no parent record needed. */
  get globalStaticTags() {
    return GLOBAL_TAGS;
  }

  get brandStaticTags() {
    return [
      { key: 'LogoUrl',         label: '{{Brand.LogoUrl}}',         tag: '{{Brand.LogoUrl}}'         },
      { key: 'DisplayName',     label: '{{Brand.DisplayName}}',     tag: '{{Brand.DisplayName}}'     },
      { key: 'PhysicalAddress', label: '{{Brand.PhysicalAddress}}', tag: '{{Brand.PhysicalAddress}}' },
      { key: 'UnsubscribeLink', label: '{{Brand.UnsubscribeLink}}', tag: '{{Brand.UnsubscribeLink}}' },
      { key: 'ContactEmail',    label: '{{Brand.ContactEmail}}',    tag: '{{Brand.ContactEmail}}'    },
      { key: 'ContactPhone',    label: '{{Brand.ContactPhone}}',    tag: '{{Brand.ContactPhone}}'    }
    ];
  }

  get brandFilterTabClassAll()      { return 'filter-tab' + (this.brandFilter === 'all'      ? ' filter-tab_active' : ''); }
  get brandFilterTabClassActive()   { return 'filter-tab' + (this.brandFilter === 'active'   ? ' filter-tab_active' : ''); }
  get brandFilterTabClassInactive() { return 'filter-tab' + (this.brandFilter === 'inactive' ? ' filter-tab_active' : ''); }

  get brandTabClass_identity() { return 'editor-tab' + (this.brandActiveTab === 'identity' ? ' editor-tab_active' : ''); }
  get brandPreviewStyle() {
    const hex = v => (/^#[0-9a-fA-F]{3,8}$/.test(v || '') ? v : null);
    const b = this.draftBrand || {};
    return `--bp-primary:${hex(b.primaryColor) || '#1f3550'};--bp-accent:${hex(b.secondaryColor) || '#8bbfc4'};`;
  }
  get brandPreviewName() { return (this.draftBrand && (this.draftBrand.displayName || this.draftBrand.name)) || 'Your Brand'; }
  get brandPreviewInitial() { return this.brandPreviewName.charAt(0).toUpperCase(); }
  get brandTabClass_colors()   { return 'editor-tab' + (this.brandActiveTab === 'colors'   ? ' editor-tab_active' : ''); }
  get brandTabClass_contact()  { return 'editor-tab' + (this.brandActiveTab === 'contact'  ? ' editor-tab_active' : ''); }
  get brandTabClass_assets()   { return 'editor-tab' + (this.brandActiveTab === 'assets'   ? ' editor-tab_active' : ''); }
  get brandTabClass_content()  { return 'editor-tab' + (this.brandActiveTab === 'content'  ? ' editor-tab_active' : ''); }
  get isBrandTab_identity() { return this.brandActiveTab === 'identity'; }
  get isBrandTab_colors()   { return this.brandActiveTab === 'colors'; }
  get isBrandTab_contact()  { return this.brandActiveTab === 'contact'; }
  get isBrandTab_assets()   { return this.brandActiveTab === 'assets'; }
  get isBrandTab_content()  { return this.brandActiveTab === 'content'; }
  // Brand AI step classes
  get brandAiStepClass1() { return 'ai-step-dot' + (this.brandAiStep === 1 ? ' ai-step-dot_active' : (this.brandAiStep > 1 ? ' ai-step-dot_done' : '')); }
  get brandAiStepClass2() { return 'ai-step-dot' + (this.brandAiStep === 2 ? ' ai-step-dot_active' : (this.brandAiStep > 2 ? ' ai-step-dot_done' : '')); }
  get brandAiStepClass3() { return 'ai-step-dot' + (this.brandAiStep === 3 ? ' ai-step-dot_active' : ''); }
  get isBrandAiStep1() { return this.brandAiStep === 1; }
  get isBrandAiStep2() { return this.brandAiStep === 2; }
  get isBrandAiStep3() { return this.brandAiStep === 3; }
  get brandSfRulesChevron() { return this.brandSfRulesExpanded ? '▲' : '▼'; }
  get brandAiCopyBtnClass() { return 'ai-copy-btn' + (this.brandPromptCopied ? ' ai-copy-btn_success' : ''); }
  get brandAiCopyBtnLabel() { return this.brandPromptCopied ? '✓ Copied!' : '⌘ Copy Prompt'; }
  get brandAiIncludedImages() { return (this.brandAiImages || []).filter(i => i.include && i.publicUrl); }

  get brandAiPrompt() {
    const bd = this.draftBrand;
    const name = bd.displayName || bd.name || '';
    const primary = bd.primaryColor || '';
    const secondary = bd.secondaryColor || '';
    const logoUrl = bd.logoUrl || '';
    const physical = bd.physicalAddress || '';
    const unsubUrl = bd.unsubscribeUrl || '';
    const unsubLabel = bd.unsubscribeLabel || 'Unsubscribe';
    const contactEmail = bd.contactEmail || '';
    const contactPhone = bd.contactPhone || '';

    const logoLine = logoUrl
      ? `  Logo: <img src="${logoUrl}" width="600" alt="${name}" style="max-width:100%;display:block;">`
      : '  Logo: (none)';

    const unsubLine = unsubUrl
      ? `  Unsubscribe: {{Brand.UnsubscribeLink}} = "${unsubUrl}" / label: "${unsubLabel}"`
      : '';
    const emailLine = contactEmail ? `  Contact Email: {{Brand.ContactEmail}} = "${contactEmail}"` : '';
    const phoneLine = contactPhone ? `  Contact Phone: {{Brand.ContactPhone}} = "${contactPhone}"` : '';

    const extraDetails = [unsubLine, emailLine, phoneLine].filter(Boolean).join('\n');

    const extraTags = [
      unsubUrl ? '  {{Brand.UnsubscribeLink}}' : '',
      contactEmail ? '  {{Brand.ContactEmail}}' : '',
      contactPhone ? '  {{Brand.ContactPhone}}' : ''
    ].filter(Boolean).join('\n');

    const imageLines = this.brandAiIncludedImages
      .map(img => {
        const w = img.width || 600;
        const hAttr = img.height ? ` height="${img.height}"` : '';
        return `  ${img.title}: <img src="${img.publicUrl}" width="${w}"${hAttr} alt="${img.title}" style="max-width:100%;display:block;">`;
      })
      .join('\n');

    const sfRules = `\n\nSALESFORCE HTML RULES — the following will BLOCK saving:\n` +
      `PROHIBITED TAGS: <meta> <html> <head> <body> <link> <script> <style> <iframe> <object> <embed>\n` +
      `  <form> <input> <button> <svg> <math> <video> <audio> <base> <noscript>\n` +
      `  <template> <details> <summary> <dialog> <picture> <source>\n` +
      `PROHIBITED PATTERNS: event handlers (onclick, onload…), javascript:/vbscript: URIs,\n` +
      `  url(https://…) in CSS, @import, expression(), -moz-binding:, behavior:`;

    return `⚠️ CRITICAL — READ BEFORE WRITING ANYTHING:
Your response must begin IMMEDIATELY with an HTML tag (e.g. <table ...).
Do NOT output <!DOCTYPE>, <html>, <head>, <meta>, <body>, <style>, or any document wrapper.
The very first character must be < and the first tag must be a content tag.

PROHIBITED TAGS — any of these will block saving:
<meta> <html> <head> <body> <link> <script> <style> <iframe> <object> <embed>
<form> <input> <button> <svg> <math> <video> <audio> <base> <noscript>
<template> <details> <summary> <dialog> <picture> <source>

PROHIBITED PATTERNS — also block saving:
• Any event handler attribute: onclick, onload, onerror, onmouseover, etc.
• javascript: or vbscript: in any href or src
• url() in CSS containing any http/https address
• @import, expression(), -moz-binding:, behavior:

You are building brand HTML for Weave — HTML injected into every email that uses this brand.
Generate TWO separate HTML blocks, clearly labelled:

  <!-- BRAND_HEADER -->
  ... your header HTML here ...
  <!-- END BRAND_HEADER -->

  <!-- BRAND_FOOTER -->
  ... your footer HTML here ...
  <!-- END BRAND_FOOTER -->

BRAND DETAILS:
  Brand Name: ${name}
  Primary Color: ${primary}
  Secondary Color: ${secondary}
${logoLine}
  Physical Address: {{Brand.PhysicalAddress}} = "${physical}"
${extraDetails}

AVAILABLE MERGE TAGS (use these — do not hardcode values):
  {{Brand.LogoUrl}}
  {{Brand.DisplayName}}
  {{Brand.PhysicalAddress}}
${extraTags}

${imageLines ? `ASSET IMAGE TAGS (use these for images, do not change the src):\n${imageLines}\n` : ''}
HEADER DESCRIPTION:
  ${this.brandAiHeaderDesc || '(none provided)'}

FOOTER DESCRIPTION:
  ${this.brandAiFooterDesc || '(none provided)'}

OUTPUT REQUIREMENTS:
• All CSS must be inline style="…" on each element — no <style> blocks
• Use table-based layout (table, tr, td) — no div-only layouts
• Max outer table width: 600px
• Web-safe fonts only: Arial, Helvetica, Georgia, 'Times New Roman', Verdana
• Use the exact hex color values from BRAND DETAILS above for all inline CSS colors
• Do NOT hardcode the logo src — use {{Brand.LogoUrl}} or the asset tag provided above
${sfRules}

Generate BRAND_HEADER and BRAND_FOOTER now.`;
  }

  get brandStatusPillClass() {
    const s = (this.draftBrand.status || '').toLowerCase();
    return 'status-pill' + (s === 'active' ? ' status-pill_active' : ' status-pill_draft');
  }

  get isSegmentsView()   { return this.sidebarView === 'segments'; }
  get sidebarNavClassSegments() { return 'sidebar-nav-btn' + (this.sidebarView === 'segments' ? ' sidebar-nav-btn_active' : ''); }
  get isBulkSendView()   { return this.sidebarView === 'bulkSend'; }
  get sidebarNavClassBulkSend()  { return 'sidebar-nav-btn' + (this.sidebarView === 'bulkSend'   ? ' sidebar-nav-btn_active' : ''); }
  get isSchedulerView()  { return this.sidebarView === 'scheduler'; }
  get sidebarNavClassScheduler() { return 'sidebar-nav-btn' + (this.sidebarView === 'scheduler' ? ' sidebar-nav-btn_active' : ''); }
  get isResourcesView()  { return this.sidebarView === 'resources'; }
  get sidebarNavClassResources() { return 'sidebar-nav-btn' + (this.sidebarView === 'resources' ? ' sidebar-nav-btn_active' : ''); }
  get isSignatureView()  { return this.sidebarView === 'signature'; }
  get sidebarNavClassSignature() { return 'sidebar-nav-btn' + (this.sidebarView === 'signature' ? ' sidebar-nav-btn_active' : ''); }

  get schedulerIsActive() { return !!(this.schedulerStatus && this.schedulerStatus.isActive); }
  get schedulerStatusLabel() { return this.schedulerIsActive ? 'Active' : 'Inactive'; }
  get schedulerStatusPillClass() { return this.schedulerIsActive ? 'status-pill status-pill_active' : 'status-pill status-pill_draft'; }
  get schedulerNextFireTime() {
    if (!this.schedulerStatus || !this.schedulerStatus.nextFireTime) return null;
    return new Date(this.schedulerStatus.nextFireTime).toLocaleString();
  }
  get schedulerCronExpression() { return this.schedulerStatus ? this.schedulerStatus.cronExpression : null; }
  get schedulerFrequencyLabel() {
    const opt = this.frequencyOptions.find(o => o.value === (this.schedulerStatus && this.schedulerStatus.frequency));
    return opt ? opt.label : (this.schedulerStatus && this.schedulerStatus.cronExpression) || '';
  }
  get frequencyOptions() {
    return [
      { label: 'Every 5 minutes',  value: 'every_5_min' },
      { label: 'Every 10 minutes', value: 'every_10_min' },
      { label: 'Every 15 minutes', value: 'every_15_min' },
      { label: 'Every 30 minutes', value: 'every_30_min' },
      { label: 'Every hour',       value: 'every_hour' },
      { label: 'Every 6 hours',    value: 'every_6_hours' },
      { label: 'Every 12 hours',   value: 'every_12_hours' },
      { label: 'Daily (8 AM)',     value: 'daily' }
    ];
  }

  get isLibraryView() { return !this.isEditing && this.isTemplatesView; }
  get isEditorView() { return this.isEditing; }
  get mainPanelClass() { return 'main-panel' + ((this.isEditorView || this.isBrandEditorView) ? ' main-panel_editor' : ''); }

  get filteredTemplates() {
    let list = this.templates;
    if (this.libraryFilter !== 'all') {
      list = list.filter(t => (t.status || '').toLowerCase() === this.libraryFilter);
    }
    if (this.searchTerm) {
      const term = this.searchTerm.toLowerCase();
      list = list.filter(t =>
        (t.name || '').toLowerCase().includes(term) ||
        (t.parentObjectApiName || '').toLowerCase().includes(term)
      );
    }
    return list;
  }

  get hasTemplates() { return this.filteredTemplates.length > 0; }

  get templatePageCount() { return pageCount(this.filteredTemplates.length, this.templatePageSize); }
  get templatePageSafe() { return clampPage(this.templatePage, this.templatePageCount); }
  get pagedTemplates() { return pageSlice(this.filteredTemplates, this.templatePageSafe, this.templatePageSize); }
  get templateRangeLabel() { return rangeLabel(this.filteredTemplates.length, this.templatePageSafe, this.templatePageSize, 'template'); }
  get templateHasPrevDisabled() { return this.templatePageSafe <= 1; }
  get templateHasNextDisabled() { return this.templatePageSafe >= this.templatePageCount; }
  get templatePagerHidden() { return this.filteredTemplates.length <= MIN_PAGE_SIZE; }
  get templatePageSizeStr() { return String(this.templatePageSize); }

  handleTemplatePrevPage() { this.templatePage = Math.max(1, this.templatePageSafe - 1); }
  handleTemplateNextPage() { this.templatePage = Math.min(this.templatePageCount, this.templatePageSafe + 1); }
  handleTemplatePageSize(event) {
    this.templatePageSize = parseInt(event.detail.value, 10) || DEFAULT_PAGE_SIZE;
    this.templatePage = 1;
  }
  get hasId() { return !!this.draftTemplate.id; }
  get hasQueries() { return (this.draftTemplate.queries || []).length > 0; }

  get parentQueryOptions() {
    return [{ label: '-- None (root query) --', value: '' }].concat(
      (this.draftTemplate.queries || []).map(q => ({
        label: q.name,
        value: q.localKey || q.queryApiName || ''
      }))
    );
  }

  get queryListItems() {
    const queries = this.draftTemplate.queries || [];
    const keyToName = {};
    queries.forEach(q => { keyToName[q.localKey || q.queryApiName || ''] = q.name; });
    return queries.map(q => {
      const parentKey = q.parentQueryLocalKey || '';
      const parentName = parentKey ? keyToName[parentKey] : null;
      const isExpanded = this.expandedQueryKey === q.localKey;
      let columns = [];
      if (isExpanded) {
        try { columns = q.columnConfig ? JSON.parse(q.columnConfig) : []; } catch { columns = []; }
        if (!columns.length) {
          const fields = this._parseFieldsFromSoql(q.soqlQuery || '');
          columns = fields.map((f, i) => ({ field: f, header: f, visible: true, agg: 'None', showCurrency: false, fieldType: '', order: i + 1 }));
        }
        columns = columns.map((c, i, arr) => ({
          ...c, index: i,
          isCurrency: (c.fieldType || '').toUpperCase() === 'CURRENCY',
          isFirst: i === 0,
          isLast: i === arr.length - 1
        }));
      }
      let groups = [];
      if (isExpanded) {
        try { groups = q.groupConfig ? JSON.parse(q.groupConfig) : []; } catch { groups = []; }
        groups = groups.map((g, i) => ({ ...g, index: i }));
      }
      const isParentQuery = q.relationshipType === 'self' || q.queryApiName === 'ParentRecord';
      const sectionTag = isParentQuery ? '' : '{{Section.' + (q.queryApiName || (q.name || 'Query').replace(/\s+/g, '_')) + '}}';
      return {
        ...q,
        configKey: q.localKey + '_config',
        isChild: !!parentName,
        parentQueryName: parentName || '',
        cardClass: parentName ? 'item-card item-card--child' : 'item-card',
        isExpanded,
        parsedColumns: columns,
        hasColumns: columns.length > 0,
        parsedGroups: groups,
        hasGroups: groups.length > 0,
        sectionTag
      };
    });
  }
  get hasRecipients() { return (this.draftTemplate.recipients || []).length > 0; }
  get hasActions() { return (this.draftTemplate.actions || []).length > 0; }

  get templateStatusPillClass() { return statusPillClass(this.draftTemplate.status); }

  get fromEmailType() {
    if (this._fromEmailType !== null) return this._fromEmailType;
    return this.draftTemplate.defaultFromEmail ? 'OrgWide' : 'CurrentUser';
  }
  get isFromCurrentUser() { return this.fromEmailType === 'CurrentUser'; }
  get isFromOrgWide() { return this.fromEmailType === 'OrgWide'; }

  get replyToMode() {
    if (this._replyToMode !== null) return this._replyToMode;
    return replyToModeOf(this.draftTemplate.replyTo);
  }
  get isReplyToSpecific() { return this.replyToMode === 'Specific'; }
  get isReplyToOwner() { return this.replyToMode === 'Owner'; }
  get isReplyToField() { return this.replyToMode === 'Field'; }
  get replyToSpecificValue() {
    return replyToModeOf(this.draftTemplate.replyTo) === 'Specific' ? this.draftTemplate.replyTo : '';
  }
  get replyToFieldValue() {
    const m = (this.draftTemplate.replyTo || '').trim().match(PARENT_TAG_RE);
    return m && m[1] !== 'Owner.Email' ? m[1] : '';
  }
  get replyToEmailFieldOptions() {
    return (this.parentFieldsForMergeTags || [])
      .filter(f => (f.dataType || '').toUpperCase() === 'EMAIL')
      .map(f => ({ label: f.label + ' (' + f.apiName + ')', value: f.apiName }));
  }
  get hasReplyToEmailFields() { return this.replyToEmailFieldOptions.length > 0; }
  get replyToHint() {
    return this.isDocumentTemplate
      ? 'Where signers\' replies go for this document\'s eSignature emails. Default falls back to Signature Settings › Reply-To.'
      : 'Where recipients\' replies go when they click Reply. Default replies to the From address.';
  }
  get showDocumentFormat() { return this.draftTemplate.templateOutputType === 'Document'; }
  get showCustomPdfSize() { return this.draftTemplate.pdfPageSize === 'Custom'; }
  get isDocumentTemplate() { return this.draftTemplate.templateOutputType === 'Document'; }
  get isEmailTemplate() { return this.draftTemplate.templateOutputType !== 'Document'; }

  // ── Page margin override entry (inches or px, converted client-side) ───────
  get marginModeToggleLabel() { return this.marginEntryMode === 'px' ? 'Switch to inches' : 'Switch to px'; }
  get marginFieldLabelTop()    { return 'Top (' + this.marginEntryMode + ')'; }
  get marginFieldLabelRight()  { return 'Right (' + this.marginEntryMode + ')'; }
  get marginFieldLabelBottom() { return 'Bottom (' + this.marginEntryMode + ')'; }
  get marginFieldLabelLeft()   { return 'Left (' + this.marginEntryMode + ')'; }

  _marginDisplay(inches) {
    if (inches === null || inches === undefined || inches === '') return '';
    const n = this.marginEntryMode === 'px' ? Math.round(inches * 96) : inches;
    return String(n);
  }
  get marginTopDisplay()    { return this._marginDisplay(this.draftTemplate.pageMarginTopOverrideIn); }
  get marginRightDisplay()  { return this._marginDisplay(this.draftTemplate.pageMarginRightOverrideIn); }
  get marginBottomDisplay() { return this._marginDisplay(this.draftTemplate.pageMarginBottomOverrideIn); }
  get marginLeftDisplay()   { return this._marginDisplay(this.draftTemplate.pageMarginLeftOverrideIn); }

  handleMarginModeToggle() {
    this.marginEntryMode = this.marginEntryMode === 'px' ? 'in' : 'px';
  }

  handleMarginOverrideChange(event) {
    const edge = event.currentTarget.dataset.edge;
    const raw = event.detail.value;
    const field = 'pageMargin' + edge.charAt(0).toUpperCase() + edge.slice(1) + 'OverrideIn';
    if (raw === '' || raw === null || raw === undefined) {
      this.draftTemplate = { ...this.draftTemplate, [field]: null };
      return;
    }
    const entered = parseFloat(raw);
    if (isNaN(entered)) return;
    const inches = this.marginEntryMode === 'px' ? entered / 96 : entered;
    this.draftTemplate = { ...this.draftTemplate, [field]: inches };
    this.isDirty = true;
  }

  // ── Filter tab class getters ────────────────────────────────────────────────

  get filterTabClassAll()      { return 'filter-tab' + (this.libraryFilter === 'all'      ? ' filter-tab_active' : ''); }
  get filterTabClassActive()   { return 'filter-tab' + (this.libraryFilter === 'active'   ? ' filter-tab_active' : ''); }
  get filterTabClassDraft()    { return 'filter-tab' + (this.libraryFilter === 'draft'    ? ' filter-tab_active' : ''); }
  get filterTabClassArchived() { return 'filter-tab' + (this.libraryFilter === 'archived' ? ' filter-tab_active' : ''); }

  // ── Editor tab class getters ────────────────────────────────────────────────

  get isTab_settings()   { return this.activeTab === 'settings'; }
  get isTab_queries()    { return this.activeTab === 'queries'; }
  get isTab_body()       { return this.activeTab === 'body'; }
  get isTab_recipients() { return this.activeTab === 'recipients'; }
  get isTab_actions()    { return this.activeTab === 'actions'; }
  get isTab_rules()      { return this.activeTab === 'rules'; }
  get isTab_preview()    { return this.activeTab === 'preview'; }

  get tabClass_settings()   { return 'editor-tab' + (this.activeTab === 'settings'   ? ' editor-tab_active' : ''); }
  get tabClass_queries()    { return 'editor-tab' + (this.activeTab === 'queries'    ? ' editor-tab_active' : ''); }
  get tabClass_body()       { return 'editor-tab' + (this.activeTab === 'body'       ? ' editor-tab_active' : ''); }
  get tabClass_recipients() { return 'editor-tab' + (this.activeTab === 'recipients' ? ' editor-tab_active' : ''); }
  get tabClass_actions()    { return 'editor-tab' + (this.activeTab === 'actions'    ? ' editor-tab_active' : ''); }
  get tabClass_rules()      { return 'editor-tab' + (this.activeTab === 'rules'      ? ' editor-tab_active' : ''); }
  get tabClass_preview()    { return 'editor-tab' + (this.activeTab === 'preview'    ? ' editor-tab_active' : ''); }

  get hasSectionsSummary() { return (this.sectionsSummary || []).length > 0; }

  get hasBrandRules() { return (this.draftTemplate.brandRules || []).length > 0; }

  get isRulesSubCtas() { return this.rulesSubSection === 'ctas'; }
  get isRulesSubConditionals() { return this.rulesSubSection === 'conditionals'; }
  get isRulesSubBrandRules() { return this.rulesSubSection === 'brandRules'; }
  get rulesSubClass_ctas() { return 'rules-pill' + (this.rulesSubSection === 'ctas' ? ' rules-pill_active' : ''); }
  get rulesSubClass_conditionals() { return 'rules-pill' + (this.rulesSubSection === 'conditionals' ? ' rules-pill_active' : ''); }
  get rulesSubClass_brandRules() { return 'rules-pill' + (this.rulesSubSection === 'brandRules' ? ' rules-pill_active' : ''); }
  get hasCtas() { return (this.ctas || []).length > 0; }
  get hasConditionals() { return (this.conditionals || []).length > 0; }
  get isEditingCta() { return this.editingCta != null; }
  get isEditingConditional() { return this.editingConditional != null; }
  get editingConditionalIsExpression() { return this.editingConditional && this.editingConditional.conditionType === 'Expression'; }
  get ctaAlignmentOptions() { return CTA_ALIGNMENT_OPTIONS; }
  get conditionTypeOptions() { return CONDITIONAL_TYPE_OPTIONS; }
  get conditionalOperatorOptions() { return CONDITIONAL_OPERATOR_OPTIONS; }
  get conditionalFieldOptions() {
    const opts = [];
    (this.draftTemplate.queries || []).forEach(q => {
      const tagPrefix = (q.relationshipType === 'self' || q.queryApiName === 'ParentRecord')
        ? 'Parent'
        : (q.queryApiName || (q.name || 'Query').replace(/\s+/g, '_'));
      const groupLabel = (q.relationshipType === 'self' || q.queryApiName === 'ParentRecord')
        ? 'Parent Record'
        : (q.name || q.queryApiName);
      const fields = this._parseFieldsFromSoql(q.soqlQuery || '');
      fields.forEach(f => {
        opts.push({ label: groupLabel + ': ' + f, value: tagPrefix + '.' + f });
      });
    });
    return opts;
  }
  get ctaPreviewStyle() {
    if (!this.editingCta) return '';
    return 'display:inline-block;padding:10px 24px;background:' + (this.editingCta.backgroundColor || '#1f5f5b') +
      ';color:' + (this.editingCta.textColor || '#ffffff') +
      ';border-radius:' + (this.editingCta.borderRadius || 6) + 'px' +
      ';font-size:' + (this.editingCta.fontSize || 14) + 'px' +
      ';text-align:' + (this.editingCta.alignment || 'Center').toLowerCase() +
      ';text-decoration:none;font-weight:600;font-family:var(--weave-font-body);';
  }

  get componentEditorIsRich() { return this.componentEditorMode === 'rich'; }
  get componentEditorIsHtml() { return this.componentEditorMode === 'html'; }
  get componentEditorToggleLabel() { return this.componentEditorMode === 'rich' ? '< > HTML' : 'Rich Text'; }

  _buildMergeTagGroups(term, { queriesOnly = false } = {}) {
    const groups = [];

    if (!queriesOnly) {
      const globalFields = filterGlobalTags(term)
        .map(g => ({ apiName: g.label, label: g.label, tag: g.tag }));
      if (globalFields.length > 0) {
        groups.push({
          key: 'global',
          label: 'Global',
          prefix: '',
          fields: globalFields,
          hasFields: true
        });
      }

      const parentFields = this.parentFieldsForMergeTags.filter(f =>
        !term || f.label.toLowerCase().includes(term) || f.apiName.toLowerCase().includes(term)
      );
      if (parentFields.length > 0 || !term) {
        groups.push({
          key: 'parent',
          label: 'Parent — ' + (this.draftTemplate.parentObjectApiName || ''),
          prefix: 'Parent',
          fields: parentFields,
          hasFields: parentFields.length > 0
        });
      }
    }

    (this.draftTemplate.queries || []).forEach(q => {
      const rawFields = this._parseFieldsFromSoql(q.soqlQuery || '');
      const tagPrefix = (q.relationshipType === 'self' || q.queryApiName === 'ParentRecord')
        ? 'Parent'
        : (q.queryApiName || (q.name || 'Query').replace(/\s+/g, '_'));
      const fields = rawFields
        .map(f => ({ label: f, apiName: f, tag: '{{' + tagPrefix + '.' + f + '}}' }))
        .filter(f => !term || f.label.toLowerCase().includes(term));
      if (fields.length > 0 || !term) {
        groups.push({
          key: q.localKey,
          label: q.name + ' (' + (q.soqlObject || '') + ')',
          prefix: tagPrefix,
          fields,
          hasFields: fields.length > 0
        });
      }
    });

    groups.forEach(g => {
      if (!g.fields[0]?.tag) {
        g.fields = g.fields.map(f => ({
          ...f,
          tag: '{{' + g.prefix + '.' + f.apiName + '}}'
        }));
      }
    });

    return groups;
  }

  get mergeTagGroups() {
    return this._buildMergeTagGroups((this.mergeTagSearch || '').toLowerCase());
  }

  get condMergeTagGroups() {
    const term = (this.condMergeTagSearch || '').toLowerCase();
    const groups = [];

    const sectionFields = [];
    (this.draftTemplate.queries || []).forEach(q => {
      const isParent = q.relationshipType === 'self' || q.queryApiName === 'ParentRecord';
      if (isParent) return;
      const apiName = q.queryApiName || (q.name || 'Query').replace(/\s+/g, '_');
      const label = 'Section: ' + (q.name || apiName);
      if (!term || label.toLowerCase().includes(term)) {
        sectionFields.push({ apiName: label, label, tag: '{{Section.' + apiName + '}}' });
      }
    });
    if (sectionFields.length > 0) {
      groups.push({ key: 'sections', label: 'Sections (full query tables)', prefix: '', fields: sectionFields, hasFields: true });
    }

    const queryGroups = this._buildMergeTagGroups(term, { queriesOnly: true });
    groups.push(...queryGroups);
    return groups;
  }

  _parseFieldsFromSoql(soql) {
    const match = soql.match(/SELECT\s+(.+?)\s+FROM/i);
    if (!match) return [];
    return match[1].split(',').map(f => f.trim()).filter(Boolean);
  }

  loadParentFieldsForMergeTags() {
    const obj = this.draftTemplate.parentObjectApiName;
    if (!obj || this.parentFieldsForMergeTags.length > 0) return;
    this.isLoadingMergeTags = true;
    getFieldsForObject({ objectApiName: obj })
      .then(fields => { this.parentFieldsForMergeTags = fields; })
      .catch(() => { this.parentFieldsForMergeTags = []; })
      .finally(() => { this.isLoadingMergeTags = false; });
  }

  get queryOptionsForComponent() {
    return (this.draftTemplate.queries || []).map(q => ({ label: q.name, value: q.localKey }));
  }
  get editingComponentIsText()         { return this.editingComponent.componentType === 'Text'; }
  get editingComponentIsHtmlBlock()    { return this.editingComponent.componentType === 'HTML Block'; }
  get editingComponentIsRelatedTable() { return this.editingComponent.componentType === 'Related Table'; }
  get editingComponentIsButton()       { return this.editingComponent.componentType === 'Button'; }
  get editingComponentIsImage()        { return this.editingComponent.componentType === 'Image'; }
  get editingComponentHasContent()     { return this.editingComponentIsText || this.editingComponentIsHtmlBlock || this.editingComponentIsButton; }
  get editingComponentButtonConfig()   { return this._parseComponentConfig(this.editingComponent.configJson); }
  get isTab_files()      { return this.activeTab === 'files'; }
  get tabClass_files()   { return 'editor-tab' + (this.activeTab === 'files'     ? ' editor-tab_active' : ''); }
  get isTab_schedules()    { return this.activeTab === 'schedules'; }
  get tabClass_schedules() { return 'editor-tab' + (this.activeTab === 'schedules'   ? ' editor-tab_active' : ''); }
  get isTab_datasources()    { return this.activeTab === 'datasources'; }
  get tabClass_datasources() { return 'editor-tab' + (this.activeTab === 'datasources' ? ' editor-tab_active' : ''); }
  get isTab_signer()       { return this.activeTab === 'signer'; }
  get tabClass_signer()    { return 'editor-tab' + (this.activeTab === 'signer'    ? ' editor-tab_active' : ''); }
  get isTab_writeback()    { return this.activeTab === 'writeback'; }
  get tabClass_writeback() { return 'editor-tab' + (this.activeTab === 'writeback' ? ' editor-tab_active' : ''); }
  get signerFieldModalTitle() { return this.draftSignerField && this.draftSignerField.Id ? 'Edit Signer Field' : 'Add Signer Field'; }

  get signerFieldTypeOptions() {
    return [
      { label: 'Text', value: 'Text' }, { label: 'Number', value: 'Number' },
      { label: 'Currency', value: 'Currency' }, { label: 'Date', value: 'Date' },
      { label: 'Checkbox', value: 'Checkbox' }, { label: 'Picklist', value: 'Picklist' }
    ];
  }
  get allComponentHtml() {
    return (this.draftTemplate.components || []).map(c => c.htmlContent || '').join('\n');
  }
  get scheduleModeOptions() { return [{ label: 'Send Once', value: 'once' }, { label: 'Recurring', value: 'recurring' }]; }
  get isScheduleModeOnce() { return this.scheduleMode === 'once'; }
  get isScheduleModeRecurring() { return this.scheduleMode === 'recurring'; }
  get schedModeTabOnce() { return this.scheduleMode === 'once' ? 'filter-tab filter-tab_active' : 'filter-tab'; }
  get schedModeTabRecurring() { return this.scheduleMode === 'recurring' ? 'filter-tab filter-tab_active' : 'filter-tab'; }
  get isRecurringEndByDate() { return this.recurringEndType === 'endDate'; }
  get isRecurringEndByMaxSends() { return this.recurringEndType === 'maxSends'; }
  get minScheduleDate() {
    const d = new Date();
    return d.toISOString().substring(0, 10);
  }
  get dayOfWeekOptions() {
    return [
      { label: 'Sun', value: 'sun' }, { label: 'Mon', value: 'mon' },
      { label: 'Tue', value: 'tue' }, { label: 'Wed', value: 'wed' },
      { label: 'Thu', value: 'thu' }, { label: 'Fri', value: 'fri' },
      { label: 'Sat', value: 'sat' }
    ];
  }
  get recurringEndTypeOptions() {
    return [
      { label: 'No end', value: 'noEnd' },
      { label: 'End on date', value: 'endDate' },
      { label: 'Stop after X sends', value: 'maxSends' }
    ];
  }
  get hasScheduledSends() { return this.scheduledSends && this.scheduledSends.length > 0; }
  get templateHasId() { return !!this.draftTemplate.id; }
  get hasAttachmentRules() { return (this.draftTemplate.attachments || []).length > 0; }
  get selectedAttachmentRule() {
    if (!this.selectedAttachmentRuleKey) return null;
    return (this.draftTemplate.attachments || []).find(ac => ac.localKey === this.selectedAttachmentRuleKey) || null;
  }
  get isAttachmentRuleStatic() { return (this.selectedAttachmentRule?.attachmentSource || 'Static File') === 'Static File'; }
  get isAttachmentRuleRelated() { return (this.selectedAttachmentRule?.attachmentSource || '') === 'Related Record Files'; }
  get isAttachmentRuleDynamic() { return !this.isAttachmentRuleStatic; }
  get attachmentSourceOptions() { return ATTACHMENT_SOURCE_OPTIONS; }

  // ── Record Image Galleries ───────────────────────────────────────────────────
  get hasImageSources() { return (this.draftTemplate.imageSources || []).length > 0; }
  get selectedImageSource() {
    if (!this.selectedImageSourceKey) return null;
    return (this.draftTemplate.imageSources || []).find(s => s.localKey === this.selectedImageSourceKey) || null;
  }
  get isImageSourceRelated() { return (this.selectedImageSource?.imageSource || '') === 'Related Record Files'; }
  get isImageSourceFixedWidth() { return (this.selectedImageSource?.imageLayout || '') === 'Fixed Width'; }
  get imageSourceOptions() { return IMAGE_SOURCE_OPTIONS; }
  get imageLayoutOptions() { return IMAGE_LAYOUT_OPTIONS; }
  get imageSortOptions() { return IMAGE_SORT_OPTIONS; }
  get queryOptions() { return (this.draftTemplate.queries || []).map(q => ({ label: q.name || q.soqlQuery, value: q.localKey })); }
  get updateableFieldOptions() {
    return (this.updateableFields || []).map(f => ({ label: f.label + ' (' + f.apiName + ')', value: f.apiName }));
  }
  get signerFieldTargetFieldOptions() {
    return (this.updateableFields || []).map(f => ({ label: f.label + ' (' + f.apiName + ')', value: f.apiName }));
  }
  get hasSignerFieldTargetOptions() { return this.signerFieldTargetFieldOptions.length > 0; }
  get parentFieldOptions() {
    return (this.parentFieldsForMergeTags || []).map(f => ({ label: f.label + ' (' + f.apiName + ')', value: f.apiName }));
  }
  get editingRecipientIsParentField()      { return (this.editingRecipient.recipientSourceType || '') === 'Parent Field'; }
  get editingRecipientIsRelatedRecords()   { return (this.editingRecipient.recipientSourceType || '') === 'Related Records'; }
  get editingRecipientIsManual()           { return (this.editingRecipient.recipientSourceType || '') === 'Manual'; }
  get editingRecipientIsDynamicSegment()   { return (this.editingRecipient.recipientSourceType || '') === 'Dynamic Segment'; }
  get segmentComboboxOptions() {
    const opts = [{ label: '-- Select a Segment --', value: '' }];
    (this.availableSegments || []).forEach(s => {
      opts.push({ label: s.Name + ' (' + s.Object_API_Name__c + ')', value: s.Id });
    });
    return opts;
  }
  get hasAvailableSegments() { return (this.availableSegments || []).length > 0; }
  get recipientLinkedQueryFieldOptions() {
    return (this.editingRecipient._linkedQueryFields || []).map(f => ({ label: f, value: f }));
  }
  get recipientHasLinkedQueryFields() {
    return (this.editingRecipient._linkedQueryFields || []).length > 0;
  }
  get templateQueryOptions() {
    return (this.draftTemplate.queries || []).map(q => ({ label: q.name, value: q.localKey }));
  }
  get editingActionIsUpdateField() { return (this.editingAction.actionType || '') === 'Update Field'; }
  get editingActionIsCreateTask() { return (this.editingAction.actionType || '') === 'Create Task'; }
  get editingActionDueDateIsDays() { return (this.editingAction.dueDateStrategy || '') === 'N Days After Send'; }
  get editingActionAssignedSpecific() { return (this.editingAction.assignedToType || '') === 'Specific User'; }
  get editingActionShowsMergeTags() {
    return this.editingActionIsCreateTask || this.editingActionIsUpdateField;
  }
  get actionModalContainerClass() {
    return 'modal-container' + (this.editingActionShowsMergeTags ? ' modal-container_wide' : '');
  }
  get actionModalBodyClass() {
    return 'modal-body' + (this.editingActionShowsMergeTags ? ' modal-body_cols' : '');
  }
  get actionModalLeftClass() {
    return this.editingActionShowsMergeTags ? 'comp-modal-left' : '';
  }

  get regionGroups() {
    const groups = [
      { region: 'Header', components: [], hasComponents: false },
      { region: 'Body', components: [], hasComponents: false },
      { region: 'Footer', components: [], hasComponents: false }
    ];
    (this.draftTemplate.components || []).forEach(c => {
      const group = groups.find(g => g.region === c.region);
      if (group) group.components.push(c);
    });
    groups.forEach(g => { g.hasComponents = g.components.length > 0; });
    return groups;
  }

  // ── Library handlers ────────────────────────────────────────────────────────

  handleStatusFilter(event) { this.libraryFilter = event.currentTarget.dataset.filter; this.templatePage = 1; }
  handleSearch(event) { this.searchTerm = event.detail.value; this.templatePage = 1; }
  dismissInfoBanner() { this.showInfoBanner = false; }

  backToLibrary() {
    this.isEditing = false;
    this.isDirty = false;
    this.loadData();
  }

  handleNew() {
    this.draftTemplate = emptyTemplate();
    this.relatedObjectOptions = [];
    this.activeTab = 'settings';
    this.previewSubject = '';
    this.previewHtml = '';
    this.isDirty = false;
    this._fromEmailType = null;
    this._replyToMode = null;
    this.parentFieldsForMergeTags = [];
    this.isEditing = true;
  }

  openTemplate(event) {
    const templateId = event.currentTarget.dataset.id;
    this.loadTemplateById(templateId);
  }

  handleTemplateClick(event) {
    const templateId = event.currentTarget.dataset.id;
    this.loadTemplateById(templateId);
  }

  loadTemplateById(templateId) {
    this.isLoading = true;
    loadTemplate({ templateId })
      .then(dto => {
        const mappedQueries = (dto.queries || []).map(q => ({
          ...q,
          localKey: q.localKey || nextKey(),
          soqlObject: q.soqlObject || parseSoqlObject(q.soqlQuery)
        }));
        this.draftTemplate = {
          ...emptyTemplate(),
          ...dto,
          queries: mappedQueries,
          components: (dto.components || []).map(c => ({ ...c, localKey: c.localKey || nextKey() })),
          recipients: (dto.recipients || []).map(r => withRecipientQueryLink(r, mappedQueries)),
          actions: (dto.actions || []).map(a => ({
            ...a,
            localKey: a.localKey || nextKey(),
            isUpdateField: a.actionType === 'Update Field',
            isCreateTask: a.actionType === 'Create Task'
          })),
          attachments: (dto.attachments || []).map(ac => {
            const lk = ac.localKey || nextKey();
            const linkedQ = ac.linkedQueryId
              ? mappedQueries.find(q => q.id === ac.linkedQueryId)
              : null;
            return { ...ac, localKey: lk, _linkedQueryLocalKey: linkedQ ? linkedQ.localKey : null };
          }),
          imageSources: (dto.imageSources || []).map(s => {
            const lk = s.localKey || nextKey();
            const linkedQ = s.linkedQueryId
              ? mappedQueries.find(q => q.id === s.linkedQueryId)
              : null;
            return { ...s, localKey: lk, _linkedQueryLocalKey: linkedQ ? linkedQ.localKey : null };
          }),
          brandRules: (dto.brandRules || []).map(r => ({ ...r, localKey: r.localKey || nextKey() })),
          deletedQueryIds: [], deletedComponentIds: [], deletedRecipientIds: [], deletedActionIds: [],
          deletedAttachmentIds: [], deletedImageSourceIds: [], deletedBrandRuleIds: []
        };
        this.selectedAttachmentRuleKey = null;
        this.selectedImageSourceKey = null;
        this.activeTab = 'settings';
        this.isDirty = false;
        this._fromEmailType = null;
        this._replyToMode = null;
        this.parentFieldsForMergeTags = [];
        this.isEditing = true;
        this._parseSignerRoles();
        if (replyToModeOf(dto.replyTo) === 'Field') this.loadParentFieldsForMergeTags();
        if (dto.parentObjectApiName) {
          this.loadRelatedObjects(dto.parentObjectApiName);
          this.loadSegmentsForObject();
        }
        if (dto.brandId) {
          loadBrand({ brandId: dto.brandId })
            .then(b => { this.draftBrand = { ...emptyBrand(), ...b }; })
            .catch(() => {});
        }
      })
      .catch(err => { this.errorMessage = this.extractError(err); })
      .finally(() => { this.isLoading = false; });
  }

  loadSegmentsForObject() {
    getActiveSegments({ objectApiName: '' })
      .then(segments => { this.availableSegments = stripNamespaceAll(segments); })
      .catch(() => { this.availableSegments = []; });
  }

  handleBack() { this.backToLibrary(); }

  handleTabClick(event) {
    this.activeTab = event.currentTarget.dataset.tab;
    this.errorMessage = null;
    if (this.activeTab === 'files') this.loadTemplateFiles();
    if (this.activeTab === 'schedules') this.loadScheduledSends();
    if (this.activeTab === 'body') {
      this.loadParentFieldsForMergeTags();
      if (!this.ctas.length) this.loadCTAs();
      if (!this.conditionals.length) this.loadConditionals();
    }
    if (this.activeTab === 'rules') {
      this.loadCTAs();
      this.loadConditionals();
      this.loadParentFieldsForMergeTags();
    }
    if (this.activeTab === 'signer') {
      this._parseSignerRoles();
    }
    if (this.activeTab === 'writeback') {
      this.loadSignerFormFields();
      const obj = this.draftTemplate.parentObjectApiName;
      if (obj && !this.updateableFields.length) {
        getUpdateableFieldsForObject({ objectApiName: obj })
          .then(fields => { this.updateableFields = fields || []; })
          .catch(() => { this.updateableFields = []; });
      }
    }
  }

  loadSectionsSummary() {
    if (!this.draftTemplate.id) { this.sectionsSummary = []; return; }
    this.isLoadingSections = true;
    getSectionsSummary({ templateId: this.draftTemplate.id })
      .then(rows => {
        this.sectionsSummary = (rows || []).map(r => ({
          ...r,
          groupingLabel: r.hasGrouping ? 'Yes' : '—',
          aggregatesLabel: r.hasAggregates ? 'Yes' : '—'
        }));
      })
      .catch(err => { this.showToast('Error', this.extractError(err), 'error'); })
      .finally(() => { this.isLoadingSections = false; });
  }

  loadSignerFormFields() {
    if (!this.draftTemplate.id) return;
    this.isSignerFieldLoading = true;
    getSignerFormFields({ templateId: this.draftTemplate.id })
      .then(fields => {
        this.signerFormFields = stripNamespaceAll(fields).map(f => ({
          ...f, key: f.Id,
          fieldTypeLabel: f.Field_Type__c || 'Text',
          computedMergeTag: f.mergeTag || ''
        }));
      })
      .catch(() => {})
      .finally(() => { this.isSignerFieldLoading = false; });
  }

  // ── Signer Roles ────────────────────────────────────────────────────────
  _roleRow(role, order) {
    this._roleKeyCounter++;
    const r = role || 'Role';
    return { key: this._roleKeyCounter, role: role || '', order: order || 1,
      tagFull: '{{@' + r + ':Full}}', tagInitials: '{{@' + r + ':Initials}}', tagDate: '{{@' + r + ':Date}}' };
  }

  _parseSignerRoles() {
    try {
      const parsed = this.draftTemplate.signerRoles ? JSON.parse(this.draftTemplate.signerRoles) : [];
      this._roleKeyCounter = 0;
      this.signerRolesList = (Array.isArray(parsed) ? parsed : []).map(r => this._roleRow(r.role, r.order));
    } catch {
      this.signerRolesList = [];
    }
  }

  _syncSignerRolesToTemplate() {
    this.draftTemplate = { ...this.draftTemplate,
      signerRoles: JSON.stringify(this.signerRolesList.map(r => ({ role: r.role, order: r.order }))) };
  }

  handleSignerRoleAdd() {
    this.signerRolesList = [...this.signerRolesList, this._roleRow('', this.signerRolesList.length + 1)];
    this._syncSignerRolesToTemplate();
  }

  handleSignerRoleRemove(event) {
    const key = parseInt(event.currentTarget.dataset.key, 10);
    this.signerRolesList = this.signerRolesList.filter(r => r.key !== key);
    this._syncSignerRolesToTemplate();
  }

  handleSignerRoleChange(event) {
    const key = parseInt(event.currentTarget.dataset.key, 10);
    const field = event.currentTarget.dataset.field;
    const val = field === 'order' ? (parseInt(event.detail.value, 10) || 1) : (event.detail.value || '');
    this.signerRolesList = this.signerRolesList.map(r => {
      if (r.key !== key) return r;
      const u = { ...r, [field]: val };
      const rn = u.role || 'Role';
      return { ...u, tagFull: '{{@' + rn + ':Full}}', tagInitials: '{{@' + rn + ':Initials}}', tagDate: '{{@' + rn + ':Date}}' };
    });
    this._syncSignerRolesToTemplate();
  }

  handleSignerFieldNew() {
    this.draftSignerField = { templateId: this.draftTemplate.id, fieldType: 'Text', required: false, writeBack: false, onCertificate: false };
    this.showSignerFieldModal = true;
  }

  handleSignerFieldEdit(evt) {
    const id = evt.currentTarget.dataset.id;
    const f  = this.signerFormFields.find(x => x.Id === id);
    if (!f) return;
    this.draftSignerField = {
      Id: f.Id, templateId: this.draftTemplate.id,
      tagLabel: f.Tag_Label__c, signerRole: f.Signer_Role__c,
      fieldType: f.Field_Type__c, targetFieldApiName: f.Target_Field_Api_Name__c,
      required: f.Required__c, writeBack: f.Write_Back__c, onCertificate: f.On_Certificate__c,
      picklistValues: f.Picklist_Values__c, displayOrder: f.Display_Order__c
    };
    this.showSignerFieldModal = true;
  }

  handleSignerFieldModalBackdropClick() { this.showSignerFieldModal = false; }
  handleSignerFieldModalInnerClick(evt) { evt.stopPropagation(); }

  handleSignerFieldFieldChange(evt) {
    const field = evt.currentTarget.dataset.field;
    const value = evt.detail ? (evt.detail.checked !== undefined ? evt.detail.checked : evt.detail.value) : evt.target.value;
    this.draftSignerField = { ...this.draftSignerField, [field]: value };
  }

  handleSignerFieldSave() {
    this.isSignerFieldLoading = true;
    upsertSignerFormField({ fieldJson: JSON.stringify(this.draftSignerField) })
      .then(() => {
        this.showSignerFieldModal = false;
        this.isEditingSignerField = false;
        this.loadSignerFormFields();
      })
      .catch(err => { this.errorMessage = this.extractError(err); })
      .finally(() => { this.isSignerFieldLoading = false; });
  }

  handleSignerFieldCancel() {
    this.showSignerFieldModal = false;
    this.isEditingSignerField = false;
  }

  handleSignerFieldDelete(evt) {
    const id = evt.currentTarget.dataset.id;
    // eslint-disable-next-line no-alert
    if (!window.confirm('Delete this signer field?')) return;
    deleteSignerFormField({ fieldId: id })
      .then(() => { this.loadSignerFormFields(); })
      .catch(err => { this.errorMessage = this.extractError(err); });
  }

  handleDataSourceConfigChange(event) {
    const config = event.detail;
    if (!config) return;
    this.draftTemplate = {
      ...this.draftTemplate,
      templateChannels: config.templateChannels || this.draftTemplate.templateChannels,
      dataSourceConfig: JSON.stringify(config)
    };
    this.isDirty = true;
  }

  loadRelatedObjects(parentObjectApiName) {
    if (!parentObjectApiName) { this.relatedObjectOptions = []; this.relatedObjectMeta = {}; return; }
    getRelatedObjectsForQuery({ parentObjectApiName })
      .then(objects => {
        const list = objects || [];
        this.relatedObjectOptions = list.map(o => {
          let label = o.label + ' (' + o.apiName + ')';
          if (o.relationshipType === 'up') label += ' ↑ via ' + o.connectorField;
          return { label, value: o.apiName };
        });
        const meta = {};
        list.forEach(o => { meta[o.apiName] = { type: o.relationshipType || 'down', connectorField: o.connectorField || '' }; });
        this.relatedObjectMeta = meta;
      })
      .catch(() => { this.relatedObjectOptions = []; this.relatedObjectMeta = {}; });
  }

  // Loads related objects for the query modal — scoped to whatever object acts as the parent
  // for the query being edited (the template parent OR a child-query object for grandchildren).
  loadRelatedObjectsForQueryEditor(effectiveParentObjectApiName) {
    if (!effectiveParentObjectApiName) {
      this.editingQueryRelatedObjectOptions = [];
      this.editingQueryRelatedObjectMeta = {};
      return;
    }
    this.editingQueryParentObjectApiName = effectiveParentObjectApiName;
    getRelatedObjectsForQuery({ parentObjectApiName: effectiveParentObjectApiName })
      .then(objects => {
        const list = objects || [];
        this.editingQueryRelatedObjectOptions = list.map(o => {
          let label = o.label + ' (' + o.apiName + ')';
          if (o.relationshipType === 'up') label += ' ↑ via ' + o.connectorField;
          return { label, value: o.apiName };
        });
        const meta = {};
        list.forEach(o => { meta[o.apiName] = { type: o.relationshipType || 'down', connectorField: o.connectorField || '' }; });
        this.editingQueryRelatedObjectMeta = meta;
      })
      .catch(() => { this.editingQueryRelatedObjectOptions = []; this.editingQueryRelatedObjectMeta = {}; });
  }

  // Returns the soqlObject of the query identified by the given localKey.
  _getQuerySoqlObject(localKey) {
    if (!localKey) return null;
    const q = (this.draftTemplate.queries || []).find(x => (x.localKey || x.queryApiName || '') === localKey);
    return q ? (q.soqlObject || null) : null;
  }

  handleFieldChange(event) {
    const field = event.target.dataset.field;
    const value = event.detail.value;
    this.draftTemplate = { ...this.draftTemplate, [field]: value };
    this.isDirty = true;
    if (field === 'parentObjectApiName') this.parentFieldsForMergeTags = [];
    if (field === 'parentObjectApiName' && value) {
      this.loadRelatedObjects(value);
      this.loadSegmentsForObject();
      // Auto-create a ParentRecord query for new templates
      if (!this.draftTemplate.id) {
        const hasParentQuery = this.draftTemplate.queries.some(q =>
          q.queryApiName === 'ParentRecord' || q.relationshipType === 'self'
        );
        if (!hasParentQuery) {
          const parentQuery = {
            id: null, localKey: nextKey(), name: 'Parent Record',
            soqlQuery: `SELECT Id FROM ${value} LIMIT 1`,
            soqlObject: value, queryApiName: 'ParentRecord',
            parentLookupField: 'Id', relationshipType: 'self',
            parentQueryId: null, parentQueryLocalKey: null
          };
          this.draftTemplate = {
            ...this.draftTemplate,
            queries: [parentQuery, ...this.draftTemplate.queries]
          };
        }
      }
    }
  }

  handleCheckboxChange(event) {
    const field = event.target.dataset.field;
    this.draftTemplate = { ...this.draftTemplate, [field]: event.target.checked };
    this.isDirty = true;
  }

  handleFromEmailTypeChange(event) {
    const type = event.detail.value;
    this._fromEmailType = type;
    if (type === 'CurrentUser') {
      this.draftTemplate = { ...this.draftTemplate, defaultFromEmail: '' };
    } else {
      // Switch to OrgWide — keep existing address if any
      this.draftTemplate = { ...this.draftTemplate, defaultFromEmail: this.draftTemplate.defaultFromEmail || '' };
    }
    this.isDirty = true;
  }

  handleReplyToModeChange(event) {
    const mode = event.detail.value;
    const current = this.draftTemplate.replyTo || '';
    const currentMode = replyToModeOf(current);
    this._replyToMode = mode;
    let replyTo = '';
    if (mode === 'Owner') replyTo = OWNER_REPLY_TO_TAG;
    else if (mode === currentMode) replyTo = current;
    if (mode === 'Field') this.loadParentFieldsForMergeTags();
    this.draftTemplate = { ...this.draftTemplate, replyTo };
    this.isDirty = true;
  }

  handleReplyToSpecificChange(event) {
    this.draftTemplate = { ...this.draftTemplate, replyTo: (event.detail.value || '').trim() };
    this.isDirty = true;
  }

  handleReplyToFieldChange(event) {
    const apiName = event.detail.value;
    this.draftTemplate = { ...this.draftTemplate, replyTo: apiName ? '{{Parent.' + apiName + '}}' : '' };
    this.isDirty = true;
  }

  handleSave() { this.doSave(); }

  handleSaveActivate() {
    this.draftTemplate = { ...this.draftTemplate, status: 'Active' };
    this.doSave();
  }

  doSave() {
    if (!this.draftTemplate.name) {
      this.errorMessage = 'Template name is required.';
      return;
    }
    if (!this.draftTemplate.parentObjectApiName) {
      this.errorMessage = 'Parent object is required.';
      return;
    }
    this.isLoading = true;
    // Reset email-only fields for Document templates
    let draft = this.draftTemplate;
    if (draft.templateOutputType === 'Document') {
      draft = { ...draft, allowUserEditBeforeSend: false, storeEmailHistory: false, defaultFromEmail: '' };
    }
    const payload = JSON.stringify(draft);
    saveTemplate({ templateJson: payload })
      .then(dto => {
        const mappedQueries = (dto.queries || []).map(q => ({
          ...q,
          localKey: q.localKey || nextKey(),
          soqlObject: q.soqlObject || parseSoqlObject(q.soqlQuery)
        }));
        this.draftTemplate = {
          ...emptyTemplate(),
          ...dto,
          queries: mappedQueries,
          components: (dto.components || []).map(c => ({ ...c, localKey: c.localKey || nextKey() })),
          recipients: (dto.recipients || []).map(r => withRecipientQueryLink(r, mappedQueries)),
          actions: (dto.actions || []).map(a => ({
            ...a,
            localKey: a.localKey || nextKey(),
            isUpdateField: a.actionType === 'Update Field',
            isCreateTask: a.actionType === 'Create Task'
          })),
          attachments: (dto.attachments || []).map(ac => {
            const lk = ac.localKey || nextKey();
            const linkedQ = ac.linkedQueryId
              ? mappedQueries.find(q => q.id === ac.linkedQueryId)
              : null;
            return { ...ac, localKey: lk, _linkedQueryLocalKey: linkedQ ? linkedQ.localKey : null };
          }),
          imageSources: (dto.imageSources || []).map(s => {
            const lk = s.localKey || nextKey();
            const linkedQ = s.linkedQueryId
              ? mappedQueries.find(q => q.id === s.linkedQueryId)
              : null;
            return { ...s, localKey: lk, _linkedQueryLocalKey: linkedQ ? linkedQ.localKey : null };
          }),
          brandRules: (dto.brandRules || []).map(r => ({ ...r, localKey: r.localKey || nextKey() })),
          deletedQueryIds: [], deletedComponentIds: [], deletedRecipientIds: [], deletedActionIds: [],
          deletedAttachmentIds: [], deletedImageSourceIds: [], deletedBrandRuleIds: []
        };
        this.selectedAttachmentRuleKey = null;
        this.selectedImageSourceKey = null;
        this.isDirty = false;
        this.dispatchEvent(new ShowToastEvent({ title: 'Saved', message: 'Template saved successfully.', variant: 'success' }));
      })
      .catch(err => { this.errorMessage = this.extractError(err); })
      .finally(() => { this.isLoading = false; });
  }

  deleteTemplateFromLibrary(event) {
    event.stopPropagation();
    const templateId = event.currentTarget.dataset.id;
    if (!confirm('Delete this template? This cannot be undone.')) return;
    this.isLoading = true;
    deleteTemplate({ templateId })
      .then(() => {
        this.templates = this.templates.filter(t => t.id !== templateId);
        this.dispatchEvent(new ShowToastEvent({ title: 'Deleted', message: 'Template deleted.', variant: 'success' }));
      })
      .catch(err => { this.errorMessage = this.extractError(err); })
      .finally(() => { this.isLoading = false; });
  }

  handleDeleteTemplate(event) { this.deleteTemplateFromLibrary(event); }

  handleCloneOpen(event) {
    event.stopPropagation();
    const templateId = event.currentTarget.dataset.id;
    const tmpl = this.templates.find(t => t.id === templateId);
    this.cloneSourceId = templateId;
    this.cloneName = (tmpl ? tmpl.name : '') + ' (Copy)';
    this.cloneApiName = this._slugApi(this.cloneName);
    this.cloneError = null;
    this.cloneOutputType = tmpl?.templateOutputType || 'Email';
    this._cloneApiTouched = false;
    this.showCloneModal = true;
  }

  _slugApi(name) {
    let api = (name || '').replace(/[^A-Za-z0-9]+/g, '_').replace(/^_+|_+$/g, '');
    if (!api) return '';
    if (/^[0-9]/.test(api)) api = 'T_' + api;
    return api.substring(0, 60);
  }

  handleCloneFieldChange(event) {
    const field = event.target.dataset.field;
    const value = event.detail.value;
    this[field] = value;
    this.cloneError = null;
    // Keep API name in step with the name until the user edits it by hand.
    if (field === 'cloneName' && !this._cloneApiTouched) this.cloneApiName = this._slugApi(value);
    if (field === 'cloneApiName') this._cloneApiTouched = true;
  }

  handleCloneModalClose() { this.showCloneModal = false; }

  handleCloneConfirm() {
    if (!this.cloneName || !this.cloneApiName) {
      this.cloneError = 'Name and API Name are required to clone.';
      return;
    }
    this.isCloning = true;
    this.cloneError = null;
    cloneTemplate({
      templateId: this.cloneSourceId,
      newName: this.cloneName,
      newApiName: this.cloneApiName,
      newOutputType: this.cloneOutputType
    })
      .then(newTemplateId => {
        this.showCloneModal = false;
        this.dispatchEvent(new ShowToastEvent({ title: 'Cloned', message: 'Template cloned successfully.', variant: 'success' }));
        this.loadData();
        this.loadTemplateById(newTemplateId);
      })
      .catch(err => { this.cloneError = this.extractError(err); })
      .finally(() => { this.isCloning = false; });
  }

  // ── Queries ─────────────────────────────────────────────────────────────────

  handleAddQuery() {
    const parentObj = this.draftTemplate.parentObjectApiName || '';
    this.editingQuery = {
      name: '',
      soqlQuery: parentObj ? `SELECT Id FROM ${parentObj} LIMIT 50` : '',
      soqlObject: parentObj,
      parentLookupField: 'Id',
      localKey: nextKey()
    };
    this.editingQueryKey = this.editingQuery.localKey;
    this.loadRelatedObjectsForQueryEditor(parentObj);
    this.showQueryModal = true;
  }

  handleCopyQueryTag(event) {
    const tag = event.currentTarget.dataset.tag;
    if (navigator.clipboard) {
      navigator.clipboard.writeText(tag).then(() => {
        this.showToast('Copied', tag, 'success');
      });
    }
  }

  handleEditQuery(event) {
    const key = event.currentTarget.dataset.key;
    const q = this.draftTemplate.queries.find(x => x.localKey === key);
    if (q) {
      this.editingQuery = { ...q };
      this.editingQueryKey = key;
      // For grandchild queries, load related objects relative to the parent query's object
      const effectiveParent = q.parentQueryLocalKey
        ? (this._getQuerySoqlObject(q.parentQueryLocalKey) || this.draftTemplate.parentObjectApiName)
        : this.draftTemplate.parentObjectApiName;
      this.loadRelatedObjectsForQueryEditor(effectiveParent);
      this.showQueryModal = true;
    }
  }

  handleDeleteQuery(event) {
    const key = event.currentTarget.dataset.key;
    const q = this.draftTemplate.queries.find(x => x.localKey === key);
    const updatedQueries = this.draftTemplate.queries.filter(x => x.localKey !== key);
    const deletedIds = q?.id ? [...this.draftTemplate.deletedQueryIds, q.id] : [...this.draftTemplate.deletedQueryIds];
    this.draftTemplate = { ...this.draftTemplate, queries: updatedQueries, deletedQueryIds: deletedIds };
    this.isDirty = true;
  }

  handleQueryNameChange(event) {
    this.editingQuery = { ...this.editingQuery, name: event.detail.value };
  }

  handleQueryEditorChange(event) {
    const prev = this.editingQuery.parentQueryLocalKey;
    this.editingQuery = { ...this.editingQuery, ...event.detail };
    const next = this.editingQuery.parentQueryLocalKey;
    if (next !== prev) {
      // Parent query changed: reload the object picker for the new parent's context
      const effectiveParent = next
        ? (this._getQuerySoqlObject(next) || this.draftTemplate.parentObjectApiName)
        : this.draftTemplate.parentObjectApiName;
      this.loadRelatedObjectsForQueryEditor(effectiveParent);
    }
  }

  handleToggleQueryConfig(event) {
    const key = event.currentTarget.dataset.key;
    this.expandedQueryKey = this.expandedQueryKey === key ? null : key;
  }

  handleCloneQueryLocal(event) {
    const key = event.currentTarget.dataset.key;
    const q = this.draftTemplate.queries.find(x => x.localKey === key);
    if (!q) return;
    const clone = {
      ...q, id: null, localKey: nextKey(),
      name: q.name + ' (Copy)',
      queryApiName: (q.queryApiName || q.name.replace(/\s+/g, '_')) + '_copy'
    };
    this.draftTemplate = { ...this.draftTemplate, queries: [...this.draftTemplate.queries, clone] };
    this.isDirty = true;
    this.showToast('Success', 'Query cloned.', 'success');
  }

  handleColumnConfigChange(event) {
    const queryKey = event.currentTarget.dataset.querykey;
    const colIdx = parseInt(event.currentTarget.dataset.colidx, 10);
    const field = event.currentTarget.dataset.field;
    let value = event.detail ? event.detail.value : event.target.value;
    if (event.detail && typeof event.detail.checked === 'boolean') value = event.detail.checked;
    const q = this.draftTemplate.queries.find(x => x.localKey === queryKey);
    if (!q) return;
    let columns = [];
    try { columns = q.columnConfig ? JSON.parse(q.columnConfig) : []; } catch { columns = []; }
    if (!columns.length) {
      const fields = this._parseFieldsFromSoql(q.soqlQuery || '');
      columns = fields.map((f, i) => ({ field: f, header: f, visible: true, agg: 'None', showCurrency: false, fieldType: '', order: i + 1 }));
    }
    if (columns[colIdx]) columns[colIdx] = { ...columns[colIdx], [field]: value };
    const updatedQueries = this.draftTemplate.queries.map(x =>
      x.localKey === queryKey ? { ...x, columnConfig: JSON.stringify(columns) } : x
    );
    this.draftTemplate = { ...this.draftTemplate, queries: updatedQueries };
    this.isDirty = true;
  }

  handleColumnReorder(event) {
    const queryKey = event.currentTarget.dataset.querykey;
    const colIdx = parseInt(event.currentTarget.dataset.colidx, 10);
    const dir = event.currentTarget.dataset.dir;
    const q = this.draftTemplate.queries.find(x => x.localKey === queryKey);
    if (!q) return;
    let columns = [];
    try { columns = q.columnConfig ? JSON.parse(q.columnConfig) : []; } catch { columns = []; }
    if (!columns.length) {
      const fields = this._parseFieldsFromSoql(q.soqlQuery || '');
      columns = fields.map((f, i) => ({ field: f, header: f, visible: true, agg: 'None', showCurrency: false, fieldType: '', order: i + 1 }));
    }
    const swapIdx = dir === 'up' ? colIdx - 1 : colIdx + 1;
    if (swapIdx < 0 || swapIdx >= columns.length) return;
    [columns[colIdx], columns[swapIdx]] = [columns[swapIdx], columns[colIdx]];
    columns = columns.map((c, i) => ({ ...c, order: i + 1 }));
    const updatedQueries = this.draftTemplate.queries.map(x =>
      x.localKey === queryKey ? { ...x, columnConfig: JSON.stringify(columns) } : x
    );
    this.draftTemplate = { ...this.draftTemplate, queries: updatedQueries };
    this.isDirty = true;
  }

  handleAddGroupLevel(event) {
    const queryKey = event.currentTarget.dataset.querykey;
    const q = this.draftTemplate.queries.find(x => x.localKey === queryKey);
    if (!q) return;
    let groups = [];
    try { groups = q.groupConfig ? JSON.parse(q.groupConfig) : []; } catch { groups = []; }
    if (groups.length >= 3) { this.showToast('Info', 'Maximum 3 group levels.', 'info'); return; }
    groups.push({ field: '', level: groups.length + 1, showName: true, subtotal: false });
    const updatedQueries = this.draftTemplate.queries.map(x =>
      x.localKey === queryKey ? { ...x, groupConfig: JSON.stringify(groups) } : x
    );
    this.draftTemplate = { ...this.draftTemplate, queries: updatedQueries };
    this.isDirty = true;
  }

  handleGroupConfigChange(event) {
    const queryKey = event.currentTarget.dataset.querykey;
    const groupIdx = parseInt(event.currentTarget.dataset.groupidx, 10);
    const field = event.currentTarget.dataset.field;
    let value = event.detail ? event.detail.value : event.target.value;
    if (event.detail && typeof event.detail.checked === 'boolean') value = event.detail.checked;
    const q = this.draftTemplate.queries.find(x => x.localKey === queryKey);
    if (!q) return;
    let groups = [];
    try { groups = q.groupConfig ? JSON.parse(q.groupConfig) : []; } catch { groups = []; }
    if (groups[groupIdx]) groups[groupIdx] = { ...groups[groupIdx], [field]: value };
    const updatedQueries = this.draftTemplate.queries.map(x =>
      x.localKey === queryKey ? { ...x, groupConfig: JSON.stringify(groups) } : x
    );
    this.draftTemplate = { ...this.draftTemplate, queries: updatedQueries };
    this.isDirty = true;
  }

  handleRemoveGroupLevel(event) {
    const queryKey = event.currentTarget.dataset.querykey;
    const groupIdx = parseInt(event.currentTarget.dataset.groupidx, 10);
    const q = this.draftTemplate.queries.find(x => x.localKey === queryKey);
    if (!q) return;
    let groups = [];
    try { groups = q.groupConfig ? JSON.parse(q.groupConfig) : []; } catch { groups = []; }
    groups.splice(groupIdx, 1);
    groups.forEach((g, i) => { g.level = i + 1; });
    const updatedQueries = this.draftTemplate.queries.map(x =>
      x.localKey === queryKey ? { ...x, groupConfig: JSON.stringify(groups) } : x
    );
    this.draftTemplate = { ...this.draftTemplate, queries: updatedQueries };
    this.isDirty = true;
  }

  get columnAggOptions() {
    return [
      { label: 'None', value: 'None' },
      { label: 'Sum', value: 'Sum' },
      { label: 'Average', value: 'Average' },
      { label: 'Minimum', value: 'Minimum' },
      { label: 'Maximum', value: 'Maximum' },
      { label: 'Count', value: 'Count' }
    ];
  }

  get queryFieldOptionsForGroup() {
    if (!this.expandedQueryKey) return [];
    const q = this.draftTemplate.queries.find(x => x.localKey === this.expandedQueryKey);
    if (!q) return [];
    let fields = [];
    try { fields = q.columnConfig ? JSON.parse(q.columnConfig) : []; } catch { fields = []; }
    if (fields.length) {
      return fields.map(c => ({ label: c.header || c.field, value: c.field }));
    }
    return this._parseFieldsFromSoql(q.soqlQuery || '').map(f => ({ label: f, value: f }));
  }

  handleQueryModalSave() {
    if (!this.editingQuery.name) return;
    const existing = this.draftTemplate.queries.find(q => q.localKey === this.editingQueryKey);
    let updatedQueries;
    if (existing) {
      updatedQueries = this.draftTemplate.queries.map(q => q.localKey === this.editingQueryKey ? { ...this.editingQuery } : q);
    } else {
      updatedQueries = [...this.draftTemplate.queries, { ...this.editingQuery }];
    }
    this.draftTemplate = { ...this.draftTemplate, queries: updatedQueries };
    this.isDirty = true;
    this.showQueryModal = false;
    this.editingQuery = {};
  }

  handleQueryModalClose() {
    this.showQueryModal = false;
    this.editingQuery = {};
  }

  // ── Components ───────────────────────────────────────────────────────────────

  handleComponentTypeSelect(event) { this.newComponentType = event.detail.value; }
  handleRegionSelect(event) { this.newComponentRegion = event.detail.value; }

  handleCanvasComponentsChanged(event) {
    this.draftTemplate = { ...this.draftTemplate, components: event.detail.components };
    this.isDirty = true;
  }

  handleAddComponent() {
    const newComp = {
      id: null,
      localKey: nextKey(),
      name: this.newComponentType + ' ' + (this.draftTemplate.components.length + 1),
      componentType: this.newComponentType,
      region: this.newComponentRegion,
      displayOrder: this.draftTemplate.components.filter(c => c.region === this.newComponentRegion).length + 1,
      linkedQueryId: null,
      linkedQueryName: null,
      configJson: null,
      htmlOutput: ''
    };
    this.draftTemplate = { ...this.draftTemplate, components: [...this.draftTemplate.components, newComp] };
    this.isDirty = true;
  }

  handleEditComponent(event) {
    const key = event.detail.key;
    const comp = this.draftTemplate.components.find(c => c.localKey === key);
    if (comp) {
      this.editingComponent = { ...comp };
      this.editingComponentKey = key;
      this.componentEditorMode = 'rich';
      this.mergeTagSearch = '';
      this.showComponentModal = true;
      if (comp.componentType === 'Text' || comp.componentType === 'HTML Block' || comp.componentType === 'Button') {
        this.loadParentFieldsForMergeTags();
      }
      // Auto-build columns if Related Table has a linked query but no columns yet
      if (comp.componentType === 'Related Table' && comp._linkedQueryLocalKey) {
        const cfg = this._parseComponentConfig(comp.configJson);
        if (!cfg.columns || cfg.columns.length === 0) {
          const q = this.draftTemplate.queries.find(x => x.localKey === comp._linkedQueryLocalKey);
          if (q) {
            const fields = this._parseFieldsFromSoql(q.soqlQuery || '');
            const columns = fields.map((apiName, idx) => ({ apiName, label: apiName, order: idx + 1 }));
            this.editingComponent = {
              ...this.editingComponent,
              configJson: JSON.stringify({ ...cfg, columns })
            };
          }
        }
      }
    }
  }

  handleToggleEditorMode() {
    this.componentEditorMode = this.componentEditorMode === 'rich' ? 'html' : 'rich';
  }

  handleRichTextChange(event) {
    this.editingComponent = { ...this.editingComponent, htmlOutput: event.detail.value };
  }

  handleMergeTagSearch(event) {
    this.mergeTagSearch = event.target.value;
  }

  handleInsertMergeTag(event) {
    const tag = event.currentTarget.dataset.tag;
    // Button: append tag to URL in configJson
    if (this.editingComponentIsButton) {
      const cfg = this._parseComponentConfig(this.editingComponent.configJson);
      cfg.url = (cfg.url || '') + tag;
      this.editingComponent = { ...this.editingComponent, configJson: JSON.stringify(cfg) };
      return;
    }
    if (this.componentEditorMode === 'rich') {
      const rt = this.template.querySelector('c-weave-rich-text-editor');
      if (rt) {
        rt.insertTextAtCursor(tag);
        return;
      }
    }
    // HTML mode or fallback: append at end
    const current = this.editingComponent.htmlOutput || '';
    this.editingComponent = { ...this.editingComponent, htmlOutput: current + tag };
  }

  /** Inserts the marker WeavePdfService renders as `page-break-before:always`. */
  handleInsertPageBreak() {
    const marker = '<div class="weave-page-break"></div>';
    if (this.componentEditorMode === 'rich') {
      const rt = this.template.querySelector('c-weave-rich-text-editor');
      if (rt) {
        rt.insertHtmlAtCursor(marker);
        return;
      }
    }
    const current = this.editingComponent.htmlOutput || '';
    this.editingComponent = { ...this.editingComponent, htmlOutput: current + marker };
  }

  handleCopyMergeTag(event) {
    event.stopPropagation();
    const tag = event.currentTarget.dataset.tag;
    navigator.clipboard?.writeText(tag);
  }

  handleComponentFieldChange(event) {
    const field = event.target.dataset.field;
    this.editingComponent = { ...this.editingComponent, [field]: event.detail.value };
  }

  handleComponentLinkedQueryChange(event) {
    const selectedKey = event.detail.value;
    const q = this.draftTemplate.queries.find(x => x.localKey === selectedKey);
    const fields = this._parseFieldsFromSoql(q?.soqlQuery || '');
    const existingCfg = this._parseComponentConfig(this.editingComponent.configJson);
    const existingCols = existingCfg.columns || [];
    // Merge: keep existing labels/order for fields still present, add new ones, drop removed
    const colMap = {};
    existingCols.forEach(c => { colMap[c.apiName] = c; });
    const columns = fields.map((apiName, idx) => colMap[apiName]
      ? { ...colMap[apiName] }
      : { apiName, label: apiName, order: idx + 1 }
    );
    columns.forEach((c, i) => { c.order = i + 1; });
    this.editingComponent = {
      ...this.editingComponent,
      linkedQueryId: q?.id || null,
      linkedQueryName: q?.name || '',
      _linkedQueryLocalKey: selectedKey,
      configJson: JSON.stringify({ ...existingCfg, columns })
    };
  }

  _parseComponentConfig(configJson) {
    if (!configJson) return {};
    try { return JSON.parse(configJson); } catch { return {}; }
  }

  get editingComponentColumns() {
    const cfg = this._parseComponentConfig(this.editingComponent.configJson);
    return (cfg.columns || []).map((c, idx) => ({
      ...c,
      _idx: idx,
      _isFirst: idx === 0,
      _isLast: idx === (cfg.columns.length - 1)
    }));
  }

  get editingComponentHasLinkedQuery() {
    return !!this.editingComponent._linkedQueryLocalKey;
  }

  _updateComponentColumns(updater) {
    const cfg = this._parseComponentConfig(this.editingComponent.configJson);
    const columns = updater(cfg.columns || []);
    columns.forEach((c, i) => { c.order = i + 1; });
    this.editingComponent = {
      ...this.editingComponent,
      configJson: JSON.stringify({ ...cfg, columns })
    };
  }

  handleColumnLabelChange(event) {
    const idx = parseInt(event.currentTarget.dataset.idx, 10);
    const value = event.target.value;
    this._updateComponentColumns(cols => cols.map((c, i) => i === idx ? { ...c, label: value } : c));
  }

  handleColumnRemove(event) {
    const idx = parseInt(event.currentTarget.dataset.idx, 10);
    this._updateComponentColumns(cols => cols.filter((_, i) => i !== idx));
  }

  handleColumnMoveUp(event) {
    const idx = parseInt(event.currentTarget.dataset.idx, 10);
    if (idx === 0) return;
    this._updateComponentColumns(cols => {
      const arr = [...cols];
      [arr[idx - 1], arr[idx]] = [arr[idx], arr[idx - 1]];
      return arr;
    });
  }

  handleColumnMoveDown(event) {
    const idx = parseInt(event.currentTarget.dataset.idx, 10);
    this._updateComponentColumns(cols => {
      const arr = [...cols];
      if (idx >= arr.length - 1) return arr;
      [arr[idx], arr[idx + 1]] = [arr[idx + 1], arr[idx]];
      return arr;
    });
  }

  handleButtonConfigChange(event) {
    const field = event.target.dataset.field;
    const value = event.detail.value;
    const cfg = this._parseComponentConfig(this.editingComponent.configJson);
    this.editingComponent = {
      ...this.editingComponent,
      configJson: JSON.stringify({ ...cfg, [field]: value })
    };
  }

  handleComponentModalSave() {
    this.draftTemplate = {
      ...this.draftTemplate,
      components: this.draftTemplate.components.map(c =>
        c.localKey === this.editingComponentKey ? { ...this.editingComponent } : c
      )
    };
    this.isDirty = true;
    this.showComponentModal = false;
    this.editingComponent = {};
  }

  handleComponentModalClose() {
    this.showComponentModal = false;
    this.editingComponent = {};
  }

  handleDeleteComponent(event) {
    const key = event.detail.key;
    const comp = this.draftTemplate.components.find(c => c.localKey === key);
    const updated = this.draftTemplate.components.filter(c => c.localKey !== key);
    const deletedIds = comp?.id ? [...this.draftTemplate.deletedComponentIds, comp.id] : [...this.draftTemplate.deletedComponentIds];
    this.draftTemplate = { ...this.draftTemplate, components: updated, deletedComponentIds: deletedIds };
    this.isDirty = true;
  }

  // ── Recipients ───────────────────────────────────────────────────────────────

  handleAddRecipient() {
    const newR = {
      id: null, localKey: nextKey(), recipientType: 'To',
      recipientSourceType: 'Parent Field', active: true,
      defaultSelected: true, required: false, allowMultiple: true,
      displayOrder: this.draftTemplate.recipients.length + 1,
      emailFieldApiName: '', nameFieldApiName: '', filterLogic: ''
    };
    this.draftTemplate = { ...this.draftTemplate, recipients: [...this.draftTemplate.recipients, newR] };
    this.isDirty = true;
    // Open modal to edit immediately
    this.editingRecipient = { ...newR };
    this.editingRecipientKey = newR.localKey;
    this.showRecipientModal = true;
    this._ensureParentFields();
  }

  handleEditRecipient(event) {
    const key = event.currentTarget.dataset.key;
    const r = this.draftTemplate.recipients.find(x => x.localKey === key);
    if (r) {
      const editingR = { ...r };
      if (r.recipientSourceType === 'Related Records' && r._linkedQueryLocalKey) {
        const q = this.draftTemplate.queries.find(x => x.localKey === r._linkedQueryLocalKey);
        if (q) editingR._linkedQueryFields = this._parseFieldsFromSoql(q.soqlQuery || '');
      }
      this.editingRecipient = editingR;
      this.editingRecipientKey = key;
      this.showRecipientModal = true;
      this._ensureParentFields();
    }
  }

  _ensureParentFields() {
    if (this.parentFieldsForMergeTags.length === 0) this.loadParentFieldsForMergeTags();
  }

  handleRecipientFieldChange(event) {
    const field = event.target.dataset.field;
    const value = event.detail.value;
    this.editingRecipient = { ...this.editingRecipient, [field]: value };
    if (field === 'recipientSourceType' && value === 'Dynamic Segment') {
      this.loadSegmentsForObject();
    }
  }

  handleRecipientQuerySelect(event) {
    const localKey = event.detail.value;
    const q = this.draftTemplate.queries.find(x => x.localKey === localKey);
    const queryFields = this._parseFieldsFromSoql(q?.soqlQuery || '');
    this.editingRecipient = {
      ...this.editingRecipient,
      _linkedQueryLocalKey: localKey,
      _linkedQueryFields: queryFields,
      sourceObjectApiName: q?.soqlObject || '',
      parentLookupFieldApiName: q?.parentLookupField || '',
      emailFieldApiName: '',
      nameFieldApiName: ''
    };
  }

  handleRecipientSegmentChange(event) {
    const segmentId = event.detail.value;
    const seg = (this.availableSegments || []).find(s => s.Id === segmentId);
    this.editingRecipient = {
      ...this.editingRecipient,
      segmentId: segmentId || null,
      segmentName: seg ? seg.Name : null
    };
  }

  handleRecipientCheckboxChange(event) {
    const field = event.target.dataset.field;
    this.editingRecipient = { ...this.editingRecipient, [field]: event.target.checked };
  }

  handleRecipientModalSave() {
    const updated = this.draftTemplate.recipients.map(r =>
      r.localKey === this.editingRecipientKey ? { ...this.editingRecipient } : r
    );
    this.draftTemplate = { ...this.draftTemplate, recipients: updated };
    this.isDirty = true;
    this.showRecipientModal = false;
    this.editingRecipient = {};
  }

  handleRecipientModalClose() {
    this.showRecipientModal = false;
    this.editingRecipient = {};
  }

  handleDeleteRecipient(event) {
    const key = event.currentTarget.dataset.key;
    const r = this.draftTemplate.recipients.find(x => x.localKey === key);
    const updated = this.draftTemplate.recipients.filter(x => x.localKey !== key);
    const deletedIds = r?.id ? [...this.draftTemplate.deletedRecipientIds, r.id] : [...this.draftTemplate.deletedRecipientIds];
    this.draftTemplate = { ...this.draftTemplate, recipients: updated, deletedRecipientIds: deletedIds };
    this.isDirty = true;
  }

  // ── Rules sub-section toggle ──────────────────────────────────────────────

  handleRulesSubClick(event) {
    this.rulesSubSection = event.currentTarget.dataset.sub;
  }

  // ── CTA Buttons CRUD ────────────────────────────────────────────────────

  loadCTAs() {
    if (!this.draftTemplate.id) { this.ctas = []; return; }
    this.isLoadingCtas = true;
    getCTAs({ templateId: this.draftTemplate.id })
      .then(result => {
        this.ctas = (result || []).map(c => ({
          ...c,
          chipStyle: 'background:' + (c.backgroundColor || '#1f5f5b')
        }));
      })
      .catch(err => { this.showToast('Error', this.extractError(err), 'error'); })
      .finally(() => { this.isLoadingCtas = false; });
  }

  handleAddCta() {
    this.editingCta = {
      id: null, apiName: '', label: '', url: '',
      backgroundColor: '#1f5f5b', textColor: '#ffffff',
      borderRadius: 6, alignment: 'Center', fontSize: 14
    };
  }

  handleEditCta(event) {
    const id = event.currentTarget.dataset.id;
    const cta = this.ctas.find(c => c.id === id);
    if (cta) this.editingCta = { ...cta };
  }

  handleCtaFieldChange(event) {
    const field = event.target.dataset.field;
    let value = event.detail ? event.detail.value : event.target.value;
    if (field === 'borderRadius' || field === 'fontSize') value = parseInt(value, 10) || 0;
    this.editingCta = { ...this.editingCta, [field]: value };
  }

  handleSaveCta() {
    if (!this.editingCta.apiName) { this.showToast('Error', 'API Name is required.', 'error'); return; }
    if (!this.editingCta.label) { this.showToast('Error', 'Label is required.', 'error'); return; }
    this.isLoadingCtas = true;
    saveCTA({ templateId: this.draftTemplate.id, dto: this.editingCta })
      .then(() => {
        this.showToast('Success', 'CTA button saved.', 'success');
        this.editingCta = null;
        this.loadCTAs();
      })
      .catch(err => {
        this.showToast('Error', this.extractError(err), 'error');
        this.isLoadingCtas = false;
      });
  }

  handleCancelCta() { this.editingCta = null; }

  handleDeleteCta(event) {
    const id = event.currentTarget.dataset.id;
    this.isLoadingCtas = true;
    deleteCTA({ ctaId: id })
      .then(() => {
        this.showToast('Success', 'CTA deleted.', 'success');
        this.loadCTAs();
      })
      .catch(err => {
        this.showToast('Error', this.extractError(err), 'error');
        this.isLoadingCtas = false;
      });
  }

  handleCopyCtaTag(event) {
    const apiName = event.currentTarget.dataset.apiname;
    const tag = '{{CTA.' + apiName + '}}';
    if (navigator.clipboard) {
      navigator.clipboard.writeText(tag).then(() => { this.showToast('Copied', tag, 'success'); });
    }
  }

  // ── Conditional Blocks CRUD ────────────────────────────────────────────

  loadConditionals() {
    if (!this.draftTemplate.id) { this.conditionals = []; return; }
    this.isLoadingConditionals = true;
    getConditionals({ templateId: this.draftTemplate.id })
      .then(result => { this.conditionals = result || []; })
      .catch(err => { this.showToast('Error', this.extractError(err), 'error'); })
      .finally(() => { this.isLoadingConditionals = false; });
  }

  handleAddConditional() {
    this.editingConditional = {
      id: null, apiName: '', conditionType: 'Expression',
      fieldPath: '', operator: '==', compareValue: '',
      trueContent: '', falseContent: ''
    };
    this.showConditionalElse = false;
    this.condMergeTagSearch = '';
    this._activeCondTarget = 'true';
    this.loadParentFieldsForMergeTags();
  }

  handleEditConditional(event) {
    const id = event.currentTarget.dataset.id;
    const c = this.conditionals.find(x => x.id === id);
    if (c) {
      this.editingConditional = { ...c };
      this.showConditionalElse = !!c.falseContent;
      this.condMergeTagSearch = '';
      this._activeCondTarget = 'true';
      this.loadParentFieldsForMergeTags();
    }
  }

  handleConditionalFieldChange(event) {
    const field = event.target.dataset.field;
    const value = event.detail ? event.detail.value : event.target.value;
    this.editingConditional = { ...this.editingConditional, [field]: value };
  }

  handleConditionalTrueContentChange(event) {
    this.editingConditional = { ...this.editingConditional, trueContent: event.detail.value };
  }

  handleConditionalFalseContentChange(event) {
    this.editingConditional = { ...this.editingConditional, falseContent: event.detail.value };
  }

  handleToggleConditionalElse() { this.showConditionalElse = !this.showConditionalElse; }

  handleConditionalEditorFocus(event) {
    const target = event.currentTarget.dataset.condTarget;
    if (target) this._activeCondTarget = target;
  }

  handleCondMergeTagSearch(event) {
    this.condMergeTagSearch = event.target.value;
  }

  handleInsertCondMergeTag(event) {
    event.stopPropagation();
    const tag = event.currentTarget.dataset.tag;
    const selector = `c-weave-rich-text-editor[data-cond-target="${this._activeCondTarget}"]`;
    const rt = this.template.querySelector(selector);
    if (rt) {
      rt.insertTextAtCursor(tag);
    } else {
      const prop = this._activeCondTarget === 'false' ? 'falseContent' : 'trueContent';
      this.editingConditional = {
        ...this.editingConditional,
        [prop]: (this.editingConditional[prop] || '') + tag
      };
    }
  }

  handleSaveConditional() {
    if (!this.editingConditional.apiName) { this.showToast('Error', 'API Name is required.', 'error'); return; }
    if (!this.editingConditional.fieldPath) { this.showToast('Error', 'Field is required.', 'error'); return; }
    this.isLoadingConditionals = true;
    saveConditional({ templateId: this.draftTemplate.id, conditionalJson: JSON.stringify(this.editingConditional) })
      .then(() => {
        this.showToast('Success', 'Conditional block saved.', 'success');
        this.editingConditional = null;
        this.loadConditionals();
      })
      .catch(err => {
        this.showToast('Error', this.extractError(err), 'error');
        this.isLoadingConditionals = false;
      });
  }

  handleCancelConditional() { this.editingConditional = null; }

  handleDeleteConditional(event) {
    const id = event.currentTarget.dataset.id;
    this.isLoadingConditionals = true;
    deleteConditional({ conditionalId: id })
      .then(() => {
        this.showToast('Success', 'Conditional deleted.', 'success');
        this.loadConditionals();
      })
      .catch(err => {
        this.showToast('Error', this.extractError(err), 'error');
        this.isLoadingConditionals = false;
      });
  }

  handleCopyConditionalTag(event) {
    const apiName = event.currentTarget.dataset.apiname;
    const tag = '{{Conditional.' + apiName + '}}';
    if (navigator.clipboard) {
      navigator.clipboard.writeText(tag).then(() => { this.showToast('Copied', tag, 'success'); });
    }
  }

  // ── Brand Rules ────────────────────────────────────────────────────────────

  handleAddBrandRule() {
    const newR = {
      id: null, localKey: nextKey(), brandId: null, brandName: null,
      condition: '', displayOrder: (this.draftTemplate.brandRules || []).length + 1, description: ''
    };
    this.draftTemplate = { ...this.draftTemplate, brandRules: [...(this.draftTemplate.brandRules || []), newR] };
    this.isDirty = true;
    this.editingBrandRule = { ...newR };
    this.editingBrandRuleKey = newR.localKey;
    this.showBrandRuleModal = true;
  }

  handleEditBrandRule(event) {
    const key = event.currentTarget.dataset.key;
    const r = (this.draftTemplate.brandRules || []).find(x => x.localKey === key);
    if (r) {
      this.editingBrandRule = { ...r };
      this.editingBrandRuleKey = key;
      this.showBrandRuleModal = true;
    }
  }

  handleBrandRuleFieldChange(event) {
    const field = event.target.dataset.field;
    const value = event.detail.value;
    this.editingBrandRule = { ...this.editingBrandRule, [field]: value };
  }

  handleBrandRuleBrandChange(event) {
    const brandId = event.detail.value || null;
    const brand = brandId ? (this.brands || []).find(b => b.id === brandId) : null;
    this.editingBrandRule = {
      ...this.editingBrandRule,
      brandId,
      brandName: brand ? (brand.displayName || brand.name) : null
    };
  }

  handleBrandRuleModalSave() {
    if (!this.editingBrandRule.brandId) { this.showToast('Error', 'A Brand is required.', 'error'); return; }
    if (!this.editingBrandRule.condition) { this.showToast('Error', 'A Condition is required.', 'error'); return; }
    const updated = (this.draftTemplate.brandRules || []).map(r =>
      r.localKey === this.editingBrandRuleKey ? { ...this.editingBrandRule } : r
    );
    this.draftTemplate = { ...this.draftTemplate, brandRules: updated };
    this.isDirty = true;
    this.showBrandRuleModal = false;
    this.editingBrandRule = {};
  }

  handleBrandRuleModalClose() {
    this.showBrandRuleModal = false;
    this.editingBrandRule = {};
  }

  handleDeleteBrandRule(event) {
    const key = event.currentTarget.dataset.key;
    const r = (this.draftTemplate.brandRules || []).find(x => x.localKey === key);
    const updated = (this.draftTemplate.brandRules || []).filter(x => x.localKey !== key);
    const deletedIds = r?.id
      ? [...(this.draftTemplate.deletedBrandRuleIds || []), r.id]
      : [...(this.draftTemplate.deletedBrandRuleIds || [])];
    this.draftTemplate = { ...this.draftTemplate, brandRules: updated, deletedBrandRuleIds: deletedIds };
    this.isDirty = true;
  }

  // ── Actions ──────────────────────────────────────────────────────────────────

  handleActionTypeSelect(event) { this.newActionType = event.detail.value; }

  handleAddAction() {
    const newA = {
      id: null, localKey: nextKey(), active: true,
      actionType: this.newActionType,
      runOrder: this.draftTemplate.actions.length + 1,
      isUpdateField: this.newActionType === 'Update Field',
      isCreateTask: this.newActionType === 'Create Task',
      valueType: 'Static', assignedToType: 'Current User',
      dueDateStrategy: 'Same Day', taskStatus: 'Completed', taskPriority: 'Normal',
      fieldApiName: '', value: '', taskSubject: '', taskDescription: '', daysAfterSend: 1
    };
    this.draftTemplate = { ...this.draftTemplate, actions: [...this.draftTemplate.actions, newA] };
    this.isDirty = true;
    this.editingAction = { ...newA };
    this.editingActionKey = newA.localKey;
    this.showActionModal = true;
    this._loadUpdateableFields();
    this._ensureParentFields();
  }

  handleEditAction(event) {
    const key = event.currentTarget.dataset.key;
    const a = this.draftTemplate.actions.find(x => x.localKey === key);
    if (a) {
      this.editingAction = { ...a };
      this.editingActionKey = key;
      this.showActionModal = true;
      this._loadUpdateableFields();
      this._ensureParentFields();
    }
  }

  handleActionMergeTagFocus(event) {
    this._actionFocusedField = event.target.dataset.field;
  }

  handleInsertActionMergeTag(event) {
    event.stopPropagation();
    const tag = event.currentTarget.dataset.tag;
    const defaultField = this.editingActionIsCreateTask ? 'taskSubject' : 'value';
    const field = this._actionFocusedField || defaultField;
    const isTextarea = field === 'taskDescription';
    const sel = isTextarea
      ? `lightning-textarea[data-field="${field}"]`
      : `lightning-input[data-field="${field}"]`;
    const lwcEl = this.template.querySelector(sel);
    const nativeEl = lwcEl?.querySelector(isTextarea ? 'textarea' : 'input');
    if (nativeEl) {
      const start = nativeEl.selectionStart ?? nativeEl.value.length;
      const end = nativeEl.selectionEnd ?? nativeEl.value.length;
      const val = nativeEl.value || '';
      const newVal = val.slice(0, start) + tag + val.slice(end);
      this.editingAction = { ...this.editingAction, [field]: newVal };
      // eslint-disable-next-line @lwc/lwc/no-async-operation
      setTimeout(() => {
        nativeEl.focus();
        nativeEl.setSelectionRange(start + tag.length, start + tag.length);
      }, 0);
      return;
    }
    this.editingAction = { ...this.editingAction, [field]: (this.editingAction[field] || '') + tag };
  }

  handleCopyActionMergeTag(event) {
    event.stopPropagation();
    navigator.clipboard?.writeText(event.currentTarget.dataset.tag);
  }

  _loadUpdateableFields() {
    const obj = this.draftTemplate.parentObjectApiName;
    if (!obj || this.updateableFields.length > 0) return;
    getUpdateableFieldsForObject({ objectApiName: obj })
      .then(fields => { this.updateableFields = fields || []; })
      .catch(() => { this.updateableFields = []; });
  }

  handleActionFieldChange(event) {
    const field = event.target.dataset.field;
    this.editingAction = { ...this.editingAction, [field]: event.detail.value };
  }

  handleActionNumberChange(event) {
    const field = event.target.dataset.field;
    this.editingAction = { ...this.editingAction, [field]: Number(event.detail.value) };
  }

  handleActionCheckboxChange(event) {
    const field = event.target.dataset.field;
    this.editingAction = { ...this.editingAction, [field]: event.target.checked };
  }

  handleActionModalSave() {
    const updated = this.draftTemplate.actions.map(a =>
      a.localKey === this.editingActionKey ? {
        ...this.editingAction,
        isUpdateField: this.editingAction.actionType === 'Update Field',
        isCreateTask: this.editingAction.actionType === 'Create Task'
      } : a
    );
    this.draftTemplate = { ...this.draftTemplate, actions: updated };
    this.isDirty = true;
    this.showActionModal = false;
    this.editingAction = {};
  }

  handleActionModalClose() {
    this.showActionModal = false;
    this.editingAction = {};
  }

  handleDeleteAction(event) {
    const key = event.currentTarget.dataset.key;
    const a = this.draftTemplate.actions.find(x => x.localKey === key);
    const updated = this.draftTemplate.actions.filter(x => x.localKey !== key);
    const deletedIds = a?.id ? [...this.draftTemplate.deletedActionIds, a.id] : [...this.draftTemplate.deletedActionIds];
    this.draftTemplate = { ...this.draftTemplate, actions: updated, deletedActionIds: deletedIds };
    this.isDirty = true;
  }

  handleActionActiveToggle(event) {
    const key = event.currentTarget.dataset.key;
    this.draftTemplate = {
      ...this.draftTemplate,
      actions: this.draftTemplate.actions.map(a =>
        a.localKey === key ? { ...a, active: event.target.checked } : a
      )
    };
    this.isDirty = true;
  }

  // ── Preview ──────────────────────────────────────────────────────────────────

  handlePreviewRecordChange(event) {
    const detail = event.detail || {};
    this.previewRecordId = detail.value || detail.recordId || (typeof detail === 'string' ? detail : '');
  }

  handlePreview() {
    if (!this.previewRecordId || !this.draftTemplate.id) {
      this.errorMessage = 'Save the template and select a record to preview.';
      return;
    }
    this.errorMessage = '';
    this.previewIsLoading = true;
    this.previewSubject = '';
    this.previewHtml = '';
    previewTemplate({ templateId: this.draftTemplate.id, recordId: this.previewRecordId })
      .then(result => {
        this.previewSubject = result.subject;
        this.previewHtml = result.htmlBody;
      })
      .catch(err => {
        this.errorMessage = err.body?.message || 'Preview failed.';
      })
      .finally(() => { this.previewIsLoading = false; });
  }

  handlePreviewPdf() {
    if (!this.previewRecordId || !this.draftTemplate.id) {
      this.errorMessage = 'Select a record to preview the PDF.';
      return;
    }
    this.isPreviewingPdf = true;
    this.errorMessage = '';
    previewTemplatePdf({ templateId: this.draftTemplate.id, recordId: this.previewRecordId })
      .then(docId => {
        const url = '/sfc/servlet.shepherd/document/download/' + docId;
        window.open(url, '_blank');
      })
      .catch(err => { this.errorMessage = err.body?.message || 'PDF preview failed.'; })
      .finally(() => { this.isPreviewingPdf = false; });
  }

  handleSendTestEmail() {
    if (!this.previewRecordId || !this.draftTemplate.id) {
      this.errorMessage = 'Save the template and select a record before sending a test email.';
      return;
    }
    this.isSendingTest = true;
    this.errorMessage = '';
    sendTestEmail({ templateId: this.draftTemplate.id, recordId: this.previewRecordId })
      .then(() => {
        this.dispatchEvent(new ShowToastEvent({ title: 'Test email sent', message: 'Check your inbox.', variant: 'success' }));
      })
      .catch(err => { this.errorMessage = err.body?.message || 'Test email failed.'; })
      .finally(() => { this.isSendingTest = false; });
  }

  handleScheduleDateTimeChange(event) {
    this.scheduleDateTime = event.target.value;
  }

  handleScheduleDateChange(event) {
    this.scheduleDate = event.detail.value;
  }

  handleScheduleTimeChange(event) {
    this.scheduleTime = event.detail.value;
  }

  handleScheduleModeChange(event) {
    this.scheduleMode = event.detail.value;
  }

  handleScheduleModeToggle(event) {
    this.scheduleMode = event.currentTarget.dataset.value;
  }

  handleBulkFilterChange(event) {
    this.scheduleBulkFilter = event.target.value;
  }

  handleScheduleOutputTypeChange(event) {
    this.scheduleOutputType = event.detail.value;
  }

  handleRecurringDaysChange(event) {
    this.recurringDays = event.detail.value;
  }

  handleRecurringTimeChange(event) {
    this.recurringTime = event.detail.value;
  }

  handleRecurringStartDateChange(event) {
    this.recurringStartDate = event.detail.value;
  }

  handleRecurringEndTypeChange(event) {
    this.recurringEndType = event.detail.value;
  }

  handleRecurringEndDateChange(event) {
    this.recurringEndDate = event.detail.value;
  }

  handleRecurringMaxSendsChange(event) {
    this.recurringMaxSends = event.detail.value;
  }

  handleCreateScheduledSend() {
    if (!this.draftTemplate.id) {
      this.errorMessage = 'Save the template before scheduling.';
      return;
    }
    if (!this.scheduleDate || !this.scheduleTime) {
      this.errorMessage = 'Select a date and time before scheduling.';
      return;
    }
    const scheduledDateTimeStr = this.scheduleDate + 'T' + this.scheduleTime;
    this.isScheduling = true;
    this.errorMessage = '';
    createScheduledSend({
      templateId: this.draftTemplate.id,
      scheduledDateTime: scheduledDateTimeStr,
      sendType: 'Bulk',
      recordId: null,
      filterClause: this.scheduleBulkFilter || null,
      outputType: this.scheduleOutputType
    })
      .then(() => {
        this.dispatchEvent(new ShowToastEvent({ title: 'Send scheduled', message: 'Scheduled for ' + scheduledDateTimeStr, variant: 'success' }));
        this.scheduleDate = '';
        this.scheduleBulkFilter = '';
        this.scheduleOutputType = 'Email';
        this.loadScheduledSends();
      })
      .catch(err => { this.errorMessage = err.body?.message || 'Scheduling failed.'; })
      .finally(() => { this.isScheduling = false; });
  }

  handleCreateRecurringSchedule() {
    if (!this.draftTemplate.id) {
      this.errorMessage = 'Save the template before scheduling.';
      return;
    }
    if (!this.recurringDays || this.recurringDays.length === 0) {
      this.errorMessage = 'Select at least one day of the week.';
      return;
    }
    if (!this.recurringStartDate) {
      this.errorMessage = 'Select a start date.';
      return;
    }
    const recurringConfigJson = JSON.stringify({
      daysOfWeek: this.recurringDays,
      timeOfDay: this.recurringTime,
      startDate: this.recurringStartDate,
      endType: this.recurringEndType,
      endDate: this.recurringEndType === 'endDate' ? this.recurringEndDate : null,
      maxSends: this.recurringEndType === 'maxSends' ? Number(this.recurringMaxSends) : null,
      filterClause: this.scheduleBulkFilter || null
    });
    const request = {
      templateId: this.draftTemplate.id,
      recordId: null,
      subject: this.draftTemplate.subjectTemplate || this.draftTemplate.name || 'Email',
      htmlBody: null,
      toRecipients: [],
      ccRecipients: [],
      bccRecipients: [],
      attachmentContentDocumentIds: [],
      storeHistory: null
    };
    this.isScheduling = true;
    this.errorMessage = '';
    scheduleRecurringEmail({ request, recurringConfigJson })
      .then(() => {
        this.dispatchEvent(new ShowToastEvent({ title: 'Recurring schedule created', message: 'First send will occur on ' + this.recurringStartDate, variant: 'success' }));
        this.recurringDays = [];
        this.recurringStartDate = '';
        this.recurringEndDate = '';
        this.recurringMaxSends = '';
        this.recurringEndType = 'noEnd';
        this.loadScheduledSends();
      })
      .catch(err => { this.errorMessage = err.body?.message || 'Failed to create recurring schedule.'; })
      .finally(() => { this.isScheduling = false; });
  }

  loadScheduledSends() {
    if (!this.draftTemplate.id) return;
    this.isLoadingSchedules = true;
    getScheduledSends({ templateId: this.draftTemplate.id })
      .then(rows => {
        this.scheduledSends = (rows || []).map(r => ({
          ...r,
          isPending: r.status === 'Pending',
          statusClass: 'sched-status sched-status_' + (r.status || 'pending').toLowerCase()
        }));
      })
      .catch(() => { this.scheduledSends = []; })
      .finally(() => { this.isLoadingSchedules = false; });
  }

  handleCancelScheduledSend(event) {
    const sendId = event.currentTarget.dataset.id;
    cancelScheduledSend({ scheduledSendId: sendId })
      .then(() => {
        this.dispatchEvent(new ShowToastEvent({ title: 'Cancelled', message: 'Scheduled send cancelled.', variant: 'success' }));
        this.loadScheduledSends();
      })
      .catch(err => { this.errorMessage = err.body?.message || 'Cancel failed.'; });
  }

  handleSendScheduledSendNow(event) {
    const sendId = event.currentTarget.dataset.id;
    sendScheduledSendNow({ scheduledSendId: sendId })
      .then(() => {
        this.dispatchEvent(new ShowToastEvent({ title: 'Sent', message: 'Send executed successfully.', variant: 'success' }));
        this.loadScheduledSends();
      })
      .catch(err => { this.errorMessage = err.body?.message || 'Send failed.'; });
  }

  // ── Files / Attachments ──────────────────────────────────────────────────────

  loadTemplateFiles() {
    if (!this.draftTemplate.id) return;
    this.isLoadingFiles = true;
    Promise.all([
      getTemplateFiles({ templateId: this.draftTemplate.id, fileType: 'image' }),
      getTemplateFiles({ templateId: this.draftTemplate.id, fileType: 'attachment' })
    ])
    .then(([images, attachments]) => {
      this.templateImages = images || [];
      this.templateAttachments = attachments || [];
    })
    .catch(() => {})
    .finally(() => { this.isLoadingFiles = false; });
  }

  handleImageUploadFinished() { this.loadTemplateFiles(); }
  handleAttachmentUploadFinished() { this.loadTemplateFiles(); }

  handleGetPublicUrl(event) {
    const contentVersionId = event.currentTarget.dataset.cvid;
    createPublicImageLink({ contentVersionId })
      .then(url => {
        navigator.clipboard?.writeText(url);
        this.dispatchEvent(new ShowToastEvent({ title: 'Copied!', message: 'Public image URL copied to clipboard.', variant: 'success' }));
      })
      .catch(err => { this.errorMessage = this.extractError(err); });
  }

  handleDeleteFile(event) {
    const contentDocumentId = event.currentTarget.dataset.cdid;
    if (!confirm('Delete this file? This cannot be undone.')) return;
    deleteTemplateFile({ contentDocumentId })
      .then(() => { this.loadTemplateFiles(); })
      .catch(err => { this.errorMessage = this.extractError(err); });
  }

  // ── Attachment Rules ─────────────────────────────────────────────────────────

  handleAddAttachmentRule() {
    const newRule = {
      id: null,
      localKey: nextKey(),
      active: true,
      displayOrder: (this.draftTemplate.attachments || []).length + 1,
      attachmentSource: 'Static File',
      staticContentDocumentId: '',
      linkedQueryId: null,
      linkedQueryName: '',
      _linkedQueryLocalKey: null,
      fileTitleFilter: '',
      maxAttachments: 5
    };
    this.draftTemplate = { ...this.draftTemplate, attachments: [...(this.draftTemplate.attachments || []), newRule] };
    this.selectedAttachmentRuleKey = newRule.localKey;
    this.isDirty = true;
  }

  handleSelectAttachmentRule(event) {
    const key = event.currentTarget.dataset.key;
    this.selectedAttachmentRuleKey = this.selectedAttachmentRuleKey === key ? null : key;
  }

  handleDeleteAttachmentRule(event) {
    event.stopPropagation();
    const key = event.currentTarget.dataset.key;
    const rule = (this.draftTemplate.attachments || []).find(ac => ac.localKey === key);
    const updated = (this.draftTemplate.attachments || []).filter(ac => ac.localKey !== key);
    const deletedIds = rule?.id ? [...(this.draftTemplate.deletedAttachmentIds || []), rule.id] : [...(this.draftTemplate.deletedAttachmentIds || [])];
    if (this.selectedAttachmentRuleKey === key) this.selectedAttachmentRuleKey = null;
    this.draftTemplate = { ...this.draftTemplate, attachments: updated, deletedAttachmentIds: deletedIds };
    this.isDirty = true;
  }

  handleAttachmentRuleChange(event) {
    const key = event.currentTarget.dataset.key;
    const field = event.currentTarget.dataset.field;
    const value = event.detail.value;
    this.draftTemplate = {
      ...this.draftTemplate,
      attachments: (this.draftTemplate.attachments || []).map(ac =>
        ac.localKey === key ? { ...ac, [field]: value } : ac
      )
    };
    this.isDirty = true;
  }

  handleAttachmentRuleNumberChange(event) {
    const key = event.currentTarget.dataset.key;
    const field = event.currentTarget.dataset.field;
    const value = Number(event.detail.value);
    this.draftTemplate = {
      ...this.draftTemplate,
      attachments: (this.draftTemplate.attachments || []).map(ac =>
        ac.localKey === key ? { ...ac, [field]: value } : ac
      )
    };
    this.isDirty = true;
  }

  handleAttachmentRuleChecked(event) {
    const key = event.currentTarget.dataset.key;
    const field = event.currentTarget.dataset.field;
    this.draftTemplate = {
      ...this.draftTemplate,
      attachments: (this.draftTemplate.attachments || []).map(ac =>
        ac.localKey === key ? { ...ac, [field]: event.target.checked } : ac
      )
    };
    this.isDirty = true;
  }

  handleAttachmentRuleLinkedQueryChange(event) {
    const key = event.currentTarget.dataset.key;
    const selectedKey = event.detail.value;
    const q = (this.draftTemplate.queries || []).find(x => x.localKey === selectedKey);
    this.draftTemplate = {
      ...this.draftTemplate,
      attachments: (this.draftTemplate.attachments || []).map(ac =>
        ac.localKey === key ? { ...ac, linkedQueryId: q?.id || null, linkedQueryName: q?.name || '', _linkedQueryLocalKey: selectedKey } : ac
      )
    };
    this.isDirty = true;
  }

  // ── Record Image Gallery handlers ────────────────────────────────────────────

  handleAddImageSource() {
    const n = (this.draftTemplate.imageSources || []).length + 1;
    const newSource = {
      id: null,
      localKey: nextKey(),
      imageApiName: 'Images' + n,
      displayOrder: n,
      imageSource: 'Source Record Files',
      linkedQueryId: null,
      linkedQueryName: '',
      _linkedQueryLocalKey: null,
      fileTitleFilter: '',
      maxImages: 10,
      imageLayout: 'Full Width',
      imageMaxWidth: 300,
      showCaptions: true,
      imageSort: 'Title A-Z'
    };
    this.draftTemplate = { ...this.draftTemplate, imageSources: [...(this.draftTemplate.imageSources || []), newSource] };
    this.selectedImageSourceKey = newSource.localKey;
    this.isDirty = true;
  }

  handleSelectImageSource(event) {
    const key = event.currentTarget.dataset.key;
    this.selectedImageSourceKey = this.selectedImageSourceKey === key ? null : key;
  }

  handleDeleteImageSource(event) {
    event.stopPropagation();
    const key = event.currentTarget.dataset.key;
    const src = (this.draftTemplate.imageSources || []).find(s => s.localKey === key);
    const updated = (this.draftTemplate.imageSources || []).filter(s => s.localKey !== key);
    const deletedIds = src?.id
      ? [...(this.draftTemplate.deletedImageSourceIds || []), src.id]
      : [...(this.draftTemplate.deletedImageSourceIds || [])];
    if (this.selectedImageSourceKey === key) this.selectedImageSourceKey = null;
    this.draftTemplate = { ...this.draftTemplate, imageSources: updated, deletedImageSourceIds: deletedIds };
    this.isDirty = true;
  }

  handleImageSourceChange(event) {
    const key = event.currentTarget.dataset.key;
    const field = event.currentTarget.dataset.field;
    const value = event.detail.value;
    this.draftTemplate = {
      ...this.draftTemplate,
      imageSources: (this.draftTemplate.imageSources || []).map(s =>
        s.localKey === key ? { ...s, [field]: value } : s
      )
    };
    this.isDirty = true;
  }

  handleImageSourceNumberChange(event) {
    const key = event.currentTarget.dataset.key;
    const field = event.currentTarget.dataset.field;
    const value = Number(event.detail.value);
    this.draftTemplate = {
      ...this.draftTemplate,
      imageSources: (this.draftTemplate.imageSources || []).map(s =>
        s.localKey === key ? { ...s, [field]: value } : s
      )
    };
    this.isDirty = true;
  }

  handleImageSourceChecked(event) {
    const key = event.currentTarget.dataset.key;
    const field = event.currentTarget.dataset.field;
    this.draftTemplate = {
      ...this.draftTemplate,
      imageSources: (this.draftTemplate.imageSources || []).map(s =>
        s.localKey === key ? { ...s, [field]: event.target.checked } : s
      )
    };
    this.isDirty = true;
  }

  handleImageSourceLinkedQueryChange(event) {
    const key = event.currentTarget.dataset.key;
    const selectedKey = event.detail.value;
    const q = (this.draftTemplate.queries || []).find(x => x.localKey === selectedKey);
    this.draftTemplate = {
      ...this.draftTemplate,
      imageSources: (this.draftTemplate.imageSources || []).map(s =>
        s.localKey === key ? { ...s, linkedQueryId: q?.id || null, linkedQueryName: q?.name || '', _linkedQueryLocalKey: selectedKey } : s
      )
    };
    this.isDirty = true;
  }

  handleCopyImageTag(event) {
    const key = event.currentTarget.dataset.key;
    const src = (this.draftTemplate.imageSources || []).find(s => s.localKey === key);
    const apiName = (src?.imageApiName || '').trim().replace(/[^A-Za-z0-9_]/g, '');
    const tag = '{{Images.' + (apiName || 'Images') + '}}';
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(tag);
    }
    this.dispatchEvent(new ShowToastEvent({
      title: 'Copied',
      message: tag + ' copied — paste it into any Body/Header/Footer component.',
      variant: 'success'
    }));
  }

  clearError() { this.errorMessage = null; }

  handleLicenseStatus(event) {
    this.licenseReadOnly = event.detail.readOnly === true;
  }

  extractError(err) {
    return err?.body?.message || err?.message || 'An unexpected error occurred.';
  }

  // ── Brand handlers ─────────────────────────────────────────────────────────

  handleSidebarNav(event) {
    const view = event.currentTarget.dataset.view;
    this.sidebarView = view;
    this.isEditing = false;
    this.isBrandEditing = false;
    this.errorMessage = null;
    if (view === 'brands') this._refreshBrands();
    if (view === 'templates') this._refreshTemplates();
    if (view === 'scheduler') this.loadSchedulerStatus();
    if (view === 'assets') this._refreshAssets();
  }

  _refreshBrands() {
    getBrands()
      .then(brands => {
        this.brands = (brands || []).map(b => ({
          ...b,
          primaryColorStyle: 'background-color:' + (b.primaryColor || '#ccc'),
          secondaryColorStyle: 'background-color:' + (b.secondaryColor || '#ccc'),
          lastModifiedDisplay: b.lastModifiedDate ? new Date(b.lastModifiedDate).toLocaleString() : '',
          statusPillClass: 'status-pill ' + ((b.status || '').toLowerCase() === 'active' ? 'status-pill_active' : 'status-pill_draft')
        }));
      })
      .catch(() => {});
  }

  handleNewBrand() {
    this.draftBrand = emptyBrand();
    this.brandHeaderEditorMode = 'Visual';
    this.brandFooterEditorMode = 'Visual';
    this.brandImages = [];
    this.brandActiveTab = 'identity';
    this.isBrandEditing = true;
  }

  handleEditBrand(event) {
    const brandId = event.currentTarget.dataset.id;
    this.isBrandLoading = true;
    this.isBrandEditing = true;
    loadBrand({ brandId })
      .then(brand => {
        this.draftBrand = { ...emptyBrand(), ...brand };
        this.brandHeaderEditorMode = brand.headerEditorMode || 'Visual';
        this.brandFooterEditorMode = brand.footerEditorMode || 'Visual';
        return getBrandFiles({ brandId });
      })
      .then(files => { this.brandImages = this._mapBrandFiles(files); })
      .catch(err => { this.showToast('Error', this.extractError(err), 'error'); this.isBrandEditing = false; })
      .finally(() => { this.isBrandLoading = false; });
  }

  /** "Edit brand header/footer →" link from the canvas designer's Header/Footer zone. */
  handleEditBrandFromCanvas(event) {
    const brandId = event.detail?.brandId;
    if (!brandId) return;
    this.sidebarView = 'brands';
    this.isBrandLoading = true;
    this.isBrandEditing = true;
    this.brandActiveTab = 'content';
    loadBrand({ brandId })
      .then(brand => {
        this.draftBrand = { ...emptyBrand(), ...brand };
        this.brandHeaderEditorMode = brand.headerEditorMode || 'Visual';
        this.brandFooterEditorMode = brand.footerEditorMode || 'Visual';
        return getBrandFiles({ brandId });
      })
      .then(files => { this.brandImages = this._mapBrandFiles(files); })
      .catch(err => { this.showToast('Error', this.extractError(err), 'error'); this.isBrandEditing = false; })
      .finally(() => { this.isBrandLoading = false; });
  }

  handleBackToBrandLibrary() {
    this.isBrandEditing = false;
    this.draftBrand = emptyBrand();
    this._refreshBrands();
  }

  handleBrandFieldChange(event) {
    const field = event.currentTarget.dataset.field;
    const value = event.detail ? event.detail.value : event.target.value;
    this.draftBrand = { ...this.draftBrand, [field]: value };
  }

  /**
   * Numeric brand fields. A number input hands back a string, and an empty one hands back ''
   * — which must become null, not 0, so Apex falls back to the built-in margin reservation.
   */
  handleBrandNumberChange(event) {
    const field = event.currentTarget.dataset.field;
    const raw = event.detail ? event.detail.value : event.target.value;
    const parsed = raw === '' || raw === null || raw === undefined ? null : parseFloat(raw);
    this.draftBrand = {
      ...this.draftBrand,
      [field]: parsed === null || isNaN(parsed) ? null : parsed
    };
  }

  handleBrandCheckboxChange(event) {
    const field = event.currentTarget.dataset.field;
    this.draftBrand = { ...this.draftBrand, [field]: event.target.checked };
  }

  /** Remembers which brand editor the user last clicked into, for image-chip insertion. */
  handleBrandEditorFocus(event) {
    const which = event.currentTarget.dataset.editor;
    if (which) this._lastBrandEditor = which;
  }

  handleBrandHeaderModeToggle() {
    this.brandHeaderEditorMode = this.brandHeaderEditorMode === 'Visual' ? 'HTML Source' : 'Visual';
    this.draftBrand = { ...this.draftBrand, headerEditorMode: this.brandHeaderEditorMode };
  }

  handleBrandFooterModeToggle() {
    this.brandFooterEditorMode = this.brandFooterEditorMode === 'Visual' ? 'HTML Source' : 'Visual';
    this.draftBrand = { ...this.draftBrand, footerEditorMode: this.brandFooterEditorMode };
  }

  handleBrandHeaderRichChange(event) {
    this.draftBrand = { ...this.draftBrand, headerHtml: event.detail.value };
  }

  handleBrandFooterRichChange(event) {
    this.draftBrand = { ...this.draftBrand, footerHtml: event.detail.value };
  }

  handleSaveBrand() {
    if (!this.draftBrand.name) { this.showToast('Error', 'Brand name is required.', 'error'); return; }
    this.isBrandLoading = true;
    saveBrand({ brandJson: JSON.stringify(this.draftBrand) })
      .then(saved => {
        this.draftBrand = { ...emptyBrand(), ...saved };
        this.brandHeaderEditorMode = saved.headerEditorMode || 'Visual';
        this.brandFooterEditorMode = saved.footerEditorMode || 'Visual';
        this._refreshBrands();
        this.showToast('Success', 'Brand saved.', 'success');
        return getBrandFiles({ brandId: saved.id });
      })
      .then(files => { this.brandImages = this._mapBrandFiles(files); })
      .catch(err => { this.showToast('Error', this.extractError(err), 'error'); })
      .finally(() => { this.isBrandLoading = false; });
  }

  handleDeleteBrand(event) {
    const brandId = event.currentTarget.dataset.id;
    deleteBrand({ brandId })
      .then(() => { this._refreshBrands(); this.showToast('Success', 'Brand deleted.', 'success'); })
      .catch(err => { this.showToast('Error', this.extractError(err), 'error'); });
  }

  _mapBrandFiles(files) {
    return (files || []).map(f => {
      if (!f.publicUrl) return f;
      const w = f.imgWidth || '600';
      const imgTag = `<img src="${f.publicUrl}" alt="${f.title}" width="${w}" style="max-width:100%;display:block;" />`;
      return { ...f, imgWidth: w, imgTag };
    });
  }

  // ── Brand AI Prompt Builder ──────────────────────────────────────────────────

  handleOpenBrandAiModal() {
    this.brandAiStep = 1;
    this.brandAiHeaderDesc = '';
    this.brandAiFooterDesc = '';
    this.brandPromptCopied = false;
    this.brandSfRulesExpanded = false;
    this.brandAiImages = (this.brandImages || [])
      .filter(img => img.publicUrl)
      .map(img => ({ ...img, width: 600, height: '', include: true }));
    this.showBrandAiModal = true;
  }

  handleCloseBrandAiModal() { this.showBrandAiModal = false; }
  handleBrandAiModalBackdropClick() { this.showBrandAiModal = false; }
  handleBrandAiModalInnerClick(event) { event.stopPropagation(); }

  handleBrandAiNext() {
    if (this.brandAiStep < 2) this.brandAiStep += 1;
  }
  handleBrandAiBack() {
    if (this.brandAiStep > 1) this.brandAiStep -= 1;
  }

  handleBrandAiHeaderDescChange(event) { this.brandAiHeaderDesc = event.detail.value; }
  handleBrandAiFooterDescChange(event) { this.brandAiFooterDesc = event.detail.value; }

  handleBrandAiImageWidthChange(event) {
    const idx = parseInt(event.currentTarget.dataset.idx, 10);
    const val = parseInt(event.target.value, 10) || 600;
    this.brandAiImages = this.brandAiImages.map((img, i) => i === idx ? { ...img, width: val } : img);
  }

  handleBrandAiImageHeightChange(event) {
    const idx = parseInt(event.currentTarget.dataset.idx, 10);
    const raw = event.target.value.trim();
    const val = raw === '' ? '' : (parseInt(raw, 10) || '');
    this.brandAiImages = this.brandAiImages.map((img, i) => i === idx ? { ...img, height: val } : img);
  }

  handleBrandAiImageToggle(event) {
    const idx = parseInt(event.currentTarget.dataset.idx, 10);
    const checked = event.target.checked;
    this.brandAiImages = this.brandAiImages.map((img, i) => i === idx ? { ...img, include: checked } : img);
  }

  handleCopyBrandPrompt() {
    const text = this.brandAiPrompt;
    navigator.clipboard.writeText(text).then(() => {
      this.brandPromptCopied = true;
      if (this._brandCopyTimer) clearTimeout(this._brandCopyTimer);
      this._brandCopyTimer = setTimeout(() => { this.brandPromptCopied = false; }, 2000);
    }).catch(() => {});
  }

  handleCopyBrandImageTag(event) {
    const idx = parseInt(event.currentTarget.dataset.idx, 10);
    const img = this.brandAiImages[idx];
    if (!img || !img.publicUrl) return;
    const hAttr = img.height ? ` height="${img.height}"` : '';
    const tag = `<img src="${img.publicUrl}" width="${img.width || 600}"${hAttr} alt="${img.title}" style="max-width:100%;display:block;">`;
    navigator.clipboard.writeText(tag).catch(() => {});
  }

  handleToggleBrandSfRules() { this.brandSfRulesExpanded = !this.brandSfRulesExpanded; }

  handleBrandTabClick(event) { this.brandActiveTab = event.currentTarget.dataset.tab; }
  handleBrandColorPickerChange(event) {
    const field = event.currentTarget.dataset.field;
    this.draftBrand = { ...this.draftBrand, [field]: event.target.value };
  }
  handleBrandFilterChange(event) { this.brandFilter = event.currentTarget.dataset.filter; this.brandPage = 1; }
  handleBrandSearch(event) { this.brandSearchTerm = event.detail.value; this.brandPage = 1; }

  handleSignerTagCopy(event) {
    const tag = event.currentTarget.dataset.tag;
    if (!tag) return;
    navigator.clipboard.writeText(tag).then(() => {
      this.copiedTag = tag;
      // eslint-disable-next-line @lwc/lwc/no-async-operation
      setTimeout(() => { this.copiedTag = null; }, 1800);
    }).catch(() => {
      this.showToast('Copy failed', 'Could not copy to clipboard.', 'error');
    });
  }

  handleBrandTagCopy(event) {
    const tag = event.currentTarget.dataset.tag;
    if (!tag) return;

    // On the Header & Footer tab, <img> chips append straight into the editor the user
    // last touched instead of going to the clipboard.
    if (tag.startsWith('<img') && this.brandActiveTab === 'content') {
      const isHeader = this._lastBrandEditor !== 'footer';
      if (isHeader) {
        this.draftBrand = { ...this.draftBrand, headerHtml: (this.draftBrand.headerHtml || '') + tag };
      } else {
        this.draftBrand = { ...this.draftBrand, footerHtml: (this.draftBrand.footerHtml || '') + tag };
      }
      this.insertedTag = tag;
      // eslint-disable-next-line @lwc/lwc/no-async-operation
      setTimeout(() => { this.insertedTag = null; }, 1800);
      return;
    }

    navigator.clipboard.writeText(tag).then(() => {
      this.copiedTag = tag;
      // eslint-disable-next-line @lwc/lwc/no-async-operation
      setTimeout(() => { this.copiedTag = null; }, 1800);
    }).catch(() => {
      this.showToast('Copy failed', 'Could not copy to clipboard.', 'error');
    });
  }

  handleBrandImageWidthChange(event) {
    const contentDocumentId = event.currentTarget.dataset.docId;
    const w = event.target.value || '600';
    this.brandImages = this.brandImages.map(img => {
      if (img.contentDocumentId !== contentDocumentId || !img.publicUrl) return img;
      const imgTag = `<img src="${img.publicUrl}" alt="${img.title}" width="${w}" style="max-width:100%;display:block;" />`;
      return { ...img, imgWidth: w, imgTag };
    });
  }

  handleCreateBrandPublicImageLink(event) {
    const contentVersionId = event.currentTarget.dataset.versionId;
    const brandId = this.draftBrand.id;
    if (!brandId || !contentVersionId) return;
    createBrandPublicImageLink({ brandId, contentVersionId })
      .then(url => {
        this.brandImages = this.brandImages.map(img => {
          if (img.contentVersionId !== contentVersionId) return img;
          const w = img.imgWidth || '600';
          const imgTag = `<img src="${url}" alt="${img.title}" width="${w}" style="max-width:100%;display:block;" />`;
          return { ...img, publicUrl: url, imgWidth: w, imgTag };
        });
        if (!this.draftBrand.logoUrl && !this.draftBrand.logoContentDocumentId) {
          const img = this.brandImages.find(i => i.contentVersionId === contentVersionId);
          if (img) {
            this.draftBrand = { ...this.draftBrand, logoUrl: url, logoContentDocumentId: img.contentDocumentId };
          }
        }
        this.showToast('Success', 'Public image link created.', 'success');
      })
      .catch(err => { this.showToast('Error', this.extractError(err), 'error'); });
  }

  handleDeleteBrandFile(event) {
    const contentDocumentId = event.currentTarget.dataset.docId;
    deleteBrandFile({ contentDocumentId })
      .then(() => {
        this.brandImages = this.brandImages.filter(img => img.contentDocumentId !== contentDocumentId);
        this.showToast('Success', 'File deleted.', 'success');
      })
      .catch(err => { this.showToast('Error', this.extractError(err), 'error'); });
  }

  handleTemplateBrandChange(event) {
    const brandId = event.detail.value || null;
    const brand = brandId ? (this.brands || []).find(b => b.id === brandId) : null;
    this.draftTemplate = {
      ...this.draftTemplate,
      brandId: brandId,
      brandName: brand ? (brand.displayName || brand.name) : null
    };
    this.isDirty = true;
    // Load full brand details so the AI prompt builder can use them
    if (brandId) {
      loadBrand({ brandId })
        .then(b => { this.draftBrand = { ...emptyBrand(), ...b }; })
        .catch(() => {
          // Fall back to summary fields already in the brands list
          if (brand) {
            this.draftBrand = { ...emptyBrand(), id: brand.id, displayName: brand.displayName || brand.name,
              primaryColor: brand.primaryColor || '', secondaryColor: brand.secondaryColor || '',
              logoUrl: brand.logoUrl || '' };
          }
        });
    } else {
      this.draftBrand = emptyBrand();
    }
  }

  showToast(title, message, variant) {
    this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
  }

  // ── Scheduler ────────────────────────────────────────────────────────────────

  loadSchedulerStatus() {
    this.isLoadingScheduler = true;
    getSchedulerStatus()
      .then(status => {
        this.schedulerStatus = status;
        if (status && status.frequency) {
          this.selectedFrequency = status.frequency;
        }
      })
      .catch(err => { this.errorMessage = this.extractError(err); })
      .finally(() => { this.isLoadingScheduler = false; });
  }

  handleSchedulerFrequencyChange(event) {
    this.selectedFrequency = event.detail.value;
  }

  handleActivateScheduler() {
    this.isTogglingScheduler = true;
    this.errorMessage = null;
    activateScheduler({ frequency: this.selectedFrequency })
      .then(status => {
        this.schedulerStatus = status;
        this.dispatchEvent(new ShowToastEvent({ title: 'Scheduler activated', message: 'The automated send job is now running.', variant: 'success' }));
      })
      .catch(err => { this.errorMessage = this.extractError(err); })
      .finally(() => { this.isTogglingScheduler = false; });
  }

  handleDeactivateScheduler() {
    this.isTogglingScheduler = true;
    this.errorMessage = null;
    deactivateScheduler()
      .then(() => {
        this.schedulerStatus = { isActive: false, jobId: null, cronExpression: null, nextFireTime: null, frequency: null };
        this.dispatchEvent(new ShowToastEvent({ title: 'Scheduler deactivated', message: 'The automated send job has been stopped.', variant: 'success' }));
      })
      .catch(err => { this.errorMessage = this.extractError(err); })
      .finally(() => { this.isTogglingScheduler = false; });
  }
}