# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

**Weave** — a Salesforce Unlocked Package (package ID `0HoOK00000007Sv0AI`) that enables admins to build dynamic email templates driven by related list data, solving the long-standing Salesforce gap of cross-object merge fields in email templates.

Default target org alias: `ec-weave-dev` (set in `.sf/config.json`). API version: 66.0.

---

## Common Commands

```bash
# Deploy all source to default org
sf project deploy start

# Deploy specific component
sf project deploy start --source-dir force-app/main/default/classes/WeaveEmailSendService.cls

# Run all Apex tests
sf apex run test --test-level RunLocalTests --result-format human --wait 10

# Run a specific test class
sf apex run test --class-names WeaveTemplateBuilderServiceTest --result-format human --wait 10

# Execute anonymous Apex
sf apex run --file scripts/apex/hello.apex

# Open default org
sf org open

# Lint LWC
npm run lint

# Run LWC Jest tests
npm run test:unit

# Run LWC Jest in watch mode
npm run test:unit:watch

# Format all files
npm run prettier

# Check formatting without writing
npm run prettier:verify

# Retrieve metadata from org to local
sf project retrieve start --source-dir force-app
```

---

## Architecture Overview

### Two-layer component model

The codebase has two parallel naming conventions — an older `Generic`/`Dce` prefix layer and the current `Weave` prefix layer. The `Weave` classes are the active, maintained layer. The `Generic` and `Dce` prefixed classes either remain as lightweight wrappers/base types (e.g. `GenericEmailSendRequest`, `RecipientInputDTO`) or are legacy. When adding features, always work in the `Weave` namespace.

### Apex layer

The Apex layer follows a strict Controller → Service → Renderer/Resolver separation:

| Layer | Classes | Responsibility |
|---|---|---|
| Controllers | `WeaveTemplateBuilderController`, `WeaveEmailTemplateController` | `@AuraEnabled` methods only; thin pass-through to services |
| Services | `WeaveTemplateBuilderService`, `WeaveEmailSendService`, `WeaveScheduledEmailService`, `WeaveBrandService` | Business logic, DML, SOQL |
| Rendering | `WeaveEmailTemplateRenderer` | Assembles component HTML by region (Header/Body/Footer), executes queries, resolves merge tags |
| Resolution | `WeaveRecipientResolver`, `GenericMergeFieldResolver`, `WeaveAttachmentResolver` | Stateless resolvers used by both renderer and send service |
| Post-send | `WeavePostSendActionService` | Runs template-configured actions (field updates, task creation) after send |
| Async | `WeaveScheduledEmailJob`, `WeaveScheduledEmailExecutor`, `WeaveBulkEmailBatch` | Scheduled/batch execution of deferred sends |
| Invocable | `WeaveSendEmailAction` | Flow-callable action; category "Dynamic Communication Engine" |

**Transport object**: `GenericEmailSendRequest` is the canonical request struct passed between LWC → controller → send service. It is not a DTO; it carries no business logic.

**All DTOs** live in `WeaveBuilderDTOs` (single class with inner classes). Legacy standalone DTO classes (`DceBuilderTemplateDTO`, etc.) exist but are superseded.

### Custom objects (Weave namespace)

| Object | Purpose |
|---|---|
| `Weave_Template_Config__c` | Root template record |
| `Weave_Template_Component__c` | Per-region HTML components (Header/Body/Footer), linked to queries |
| `Weave_Template_Query__c` | SOQL query definitions for dynamic sections |
| `Weave_Template_Recipient__c` | Recipient rule configurations |
| `Weave_Template_Action__c` | Post-send actions (Update Field, Create Task) |
| `Weave_Template_Attachment__c` | Auto-attach file rules |
| `Weave_Brand__c` | Brand kit (logo, colors, header/footer HTML) |
| `Weave_Scheduled_Send__c` | Scheduled send records with status tracking |
| `Weave_Send_Log__c` | Email send history |

The older `Email_Template_*__c` objects are legacy and not used by the Weave layer.

### LWC layer

| Component | Role |
|---|---|
| `weaveTemplateBuilder` | Admin wizard: creates/edits templates step-by-step |
| `weaveEmailComposer` | End-user runtime: select template → recipients → preview → send / schedule |
| `weaveBuilderComponentCard` | Reusable card UI for individual template components in the builder |
| `weaveBuilderQueryEditor` | UI for configuring the SOQL queries attached to components |
| `weaveSignatureStatus` | Record page: signature requests for the record, with cancel |
| `weaveScheduledSends` | Record page: scheduled emails for the record, with cancel (Weave_User sees their own) |
| `dceTemplateBuilder` | Legacy builder (do not extend) |
| `genericEmailTemplateComposer` | Legacy composer (do not extend) |
| `dceBuilderSectionCard`, `dceBuilderQueryConfig` | Legacy sub-components |

### Rendering pipeline

`WeaveEmailTemplateRenderer.renderEmail(templateId, recordId)`:
1. Loads `Weave_Template_Config__c` and all `Weave_Template_Component__c` records
2. Loads parent SObject with fields needed by merge tags and components
3. Calls `assembleRegion` for Header, Body, Footer — each iterates components in sort order, executes linked `Weave_Template_Query__c` SOQL for Related Table components, resolves `{{merge.tags}}` via `GenericMergeFieldResolver`
4. Wraps in brand header/footer HTML from `Weave_Brand__c`
5. Subject supports A/B variant (`Subject_Variant_B__c` chosen randomly at 50%)
6. Returns `RenderedEmailDTO(subject, htmlBody, plainText)`

### Scheduled / bulk send

- **Individual scheduled send** (from `weaveEmailComposer`): creates `Weave_Scheduled_Send__c`, schedules `WeaveScheduledEmailJob` via `System.schedule` with a cron expression derived from the target datetime.
- **Bulk send** (from `WeaveTemplateBuilderController.createScheduledSend` with `sendType='Bulk'`): `WeaveScheduledEmailJob` dispatches `WeaveBulkEmailBatch`, which pages through filtered records and calls `WeaveEmailSendService` per record.
- **Flow send**: `WeaveSendEmailAction` is an `@InvocableMethod`; it renders, resolves recipients from template config, and sends — no UI required.

### Unsubscribe

`WeaveUnsubscribeController` is a Visualforce page controller (`without sharing`). It decodes a base64 token of `recordId:brandId`, sets `HasOptedOutOfEmail = true` on Contact/Lead. Token is generated by `WeaveUnsubscribeController.buildToken(recordId, brandId)` and embedded in outgoing emails by the send service.

### HTML sanitization

`DceHtmlPolicy` implements `SanitizationPolicy` and is used to sanitize rich-text content before rendering to prevent XSS in stored HTML components.

### Namespaced orgs

The package namespace is `atlazweave`. In a namespaced org (and subscriber orgs), SObjects returned from Apex arrive with prefixed keys (`atlazweave__Status__c`). LWCs that read raw SObject fields must normalize with `stripNamespaceAll` / `stripNamespace` from `c/weaveRecordUtils`. Prefer DTOs or plain maps from Apex; don't accept raw SObject parameters from LWC — take a `Map<String, Object>` and build the record with field tokens (see `WeaveRecipientSegmentController.saveSegmentData`).

### Security posture

All controllers and services use `with sharing`. All SOQL uses `WITH USER_MODE`. The exception is `WeaveUnsubscribeController` (`without sharing`) because it must process unsubscribe tokens from unauthenticated users.

---

## Key Design Conventions

- **Merge tag syntax**: `{{Parent.FieldName}}` for parent fields, `{{FieldName}}` for child record fields within a section, `{{Section.ApiName}}` for section references. Resolved by `GenericMergeFieldResolver`.
- **Page furniture**: `{{#PageHeader}}…{{/PageHeader}}` and `{{#PageFooter}}…{{/PageFooter}}` mark content that belongs to the *page* rather than the flow. `WeavePageFurniture.extract` lifts those blocks out of wherever they were authored and `assemble` re-emits them as `.weave-pdf-header` / `.weave-pdf-footer` divs — header first, footer last. A brand's `Header_HTML__c` / `Footer_HTML__c` are furniture automatically in **both** render paths and need no tags; the tags are for a component that wants to add to the furniture, or a template with no brand. In email the divs are ordinary blocks in the right order; in PDF, `WeavePdfService` turns them into CSS **running elements** (`position:running()` plus `@top-center`/`@bottom-center{content:element()}`) so they repeat on every page. `hoistFooterForPdf` moves the footer div to the front for the PDF only — a running element is unavailable to pages before the point it appears, so a footer left last prints on the last page alone. Margin reservation comes from `Weave_Brand__c.Header_Height_In__c` / `Footer_Height_In__c`, defaulting to 1.0 in / 0.75 in. A template that uses neither tag and has no brand renders exactly as before.
- **Do not use `position:fixed` in PDF CSS.** Salesforce's `Blob.toPdf` drops a fixed box positioned with `bottom` from the output silently, and fails outright ("PDF generation failed") on a negative `top`. Both were verified against the renderer. Running elements are the mechanism that works. `counter(page)` / `counter(pages)`, by contrast, *do* work in ordinary content, not only in margin boxes — which is what makes `{{Page.Number}}` resolve to a `.weave-page-num` span the stylesheet fills, so a page number can be styled like any other element.
- **Template status lifecycle**: `Draft` → `Active`. Only `Active` templates appear in the composer. Builder controller's `previewTemplate` bypasses the status check.
- **Post-send actions** run synchronously within `WeaveEmailSendService` via `WeavePostSendActionService.executeActions`. Keep actions lightweight.
- **All `@AuraEnabled` non-cacheable methods** that perform DML must catch `AuraHandledException` explicitly and re-throw; unexpected exceptions must be caught and re-thrown as `AuraHandledException` with a user-safe message (no stack traces to UI).
- **LWC Jest tests** are co-located under each component folder in `__tests__/`.
- **List-query methods called after mutations** must NOT use `cacheable=true`. Imperative calls to cacheable methods return stale LWC cache data, so the UI never refreshes after a save/delete. Only schema/metadata methods that never change with user actions (e.g. `getAvailableObjects`, `getFieldsForObject`) may use `cacheable=true`.

---

## UI / Branding Rules

**Brand identity**: Weave is built and maintained by **Atlaz Consulting** (parent company; formerly Evolving Consulting / EC). Current tagline: **"No loose threads. No data leaving the building."** The product scope is intentionally wider than the name suggests — beyond dynamic email templates, Weave also generates PDFs and routes eSignature requests, all natively inside Salesforce with no external callouts (that's the core differentiator — don't build anything that calls out to an external rendering/eSign service).

The logo mark is two crossing "threads": one in the brand gradient (`#00CFD8` → `#2261D5` → `#5948F1`, matching Atlaz's own "A" mark), the other solid ink (`#121214`), passing visibly under the gradient thread. **The wordmark stands alone — never add an "EC" or "Atlaz" badge/chip next to it anywhere in the product UI.** This was explicitly decided and removed from the brand mark; if you see a parent-brand chip anywhere in the sidebar or header, it's stale and should come out.

**Brand assets** live in `branding/` at the repo root — reference material, not deployable Salesforce metadata, so it stays out of any `force-app` deploy:
- `branding/weave-logo-light.html`, `branding/weave-logo-dark.html` — fixed-theme (non-`prefers-color-scheme`) standalone copies of the logo for reuse outside the app: docs, decks, favicon source.
- `branding/Main-html/` — the exported brand concept board (`Main.dc.html`, `README.md`, `support.js`, `vendor/`). This is the source presentation artifact the palette and tagline above were decided from, kept for reference/history. `vendor/` here is the exported artifact's own bundled assets, not an npm dependency tree — don't run package tooling against it or mistake it for part of the LWC build.

When the design tokens in the table below drift from what's actually in `weaveTemplateBuilder.css`, `branding/` is the source of truth to reconcile against, not the other way around.

All Weave LWC components must follow the visual language established in `weaveTemplateBuilder`. Do not introduce new color systems, button styles, or layout patterns — extend what already exists.

### Design system (Atlaz-aligned)

Source of truth for visuals: approved mockups in `branding/ui-system/*.png` (rules 01–05, screens 10–27); generator in `branding/ui-system/src/`. Values come from `atlaz-website/src/styles/global.css`. Every new or changed LWC must match these mockups. Rules are CSS/markup-class only: never change JS handlers, `data-*`, or `if:true` structure for styling.

### Design tokens (defined in each component's `:host`, source of truth `weaveTemplateBuilder.css`)

| Token | Value | Usage |
|---|---|---|
| `--weave-gradient` | `linear-gradient(135deg, #00CFD8 0%, #2261D5 55%, #5948F1 100%)` | Logo mark only — never buttons, banners, fills |
| `--weave-ink` | `#0f1d2e` | Primary text, dark button, active filter tab |
| `--weave-ink-2` | `#33445a` | Secondary text, form labels |
| `--weave-muted` | `#5b6270` | Table heads, hints, placeholders |
| `--weave-line` | `#d9dedf` | Borders, dividers |
| `--weave-paper` / `--weave-paper-2` | `#f2f4f4` / `#e6e9ea` | App background / table head, chips |
| `--weave-card` | `#fbfcfc` | Cards, panels |
| `--weave-navy` | `#1f3550` | Sidebar |
| `--weave-accent` | `#2a48c4` | Links, eyebrows, CTA text, active underline (Atlaz `--accent-ink`) |
| `--weave-accent-hover` | `#1f3aa8` | Hover |
| `--weave-accent-light` | `#3b5ae6` | Hover borders (Atlaz `--accent`) |
| `--weave-accent-bg` / `-border` | `#eef2fb` / `#cfd9f5` | Info banner, `.edit-panel` |
| `--weave-sea` / `--weave-sea-hover` | `#dcecf1` / `#cbe2eb` | Primary button, chips |
| `--weave-focus` | `#2f6fe0` | Focus ring (3px, offset 3px) |
| Error | `#fef2f2` / `#fca5a5` / `#991b1b` | Error banners only |

Shape: pill (999px) for buttons, tabs, pills, chips, nav items; cards/panels/tables 14px with `--weave-shadow-card`; inputs 10px; modals 18px.
Type: display (page title, section/modal title, wordmark) = `--weave-font-display` (Newsreader → Georgia); everything else `--weave-font-body` (Plus Jakarta Sans → system-ui). Webfont files are not bundled yet; fallbacks apply until a Static Resource is added.

### Layout

- **Shell**: `display: flex; height: 100vh; overflow: hidden` — sidebar + main panel side by side.
- **Sidebar**: fixed width `220px`, `--weave-navy` background, pill nav items, holds the Weave logo mark + wordmark + nav items + footer credit. No chip, badge, or parent-brand mark next to the wordmark.
- **Main panel**: `flex: 1`, white/light-gray background, scrollable vertically.
- **Page header**: eyebrow (`WEAVE`, `--weave-accent`, 11px 600-weight all-caps, .14em, Atlaz line-glyph) + h1 title (display serif, ink, 32px) on the left; primary action button on the right. `padding: 28px 0 20px`.
- **Content padding**: `0 32px 32px` on the library/list view.

### Buttons — seven variants only

| Variant | Style | Use |
|---|---|---|
| `.btn-primary` | Sea bg `--weave-sea`, `--weave-accent` text, 1.5px `rgba(42,72,196,.22)` border, pill, 13px 600 | Create / save / next. One per view |
| `.btn-dark` | `--weave-ink` bg, white text, pill | Commit actions: Send, Activate, Schedule |
| `.btn-ghost` | Transparent, 1.5px ink border, pill | Cancel, Back, Preview, secondary |
| `.btn-danger` | Transparent, red text, `#f3b4b4` border (solid red only inside a confirm modal) | Delete |
| `.btn-link` | Accent text, underline | Inline row/table actions |
| `.btn-icon` | 32px circle, 1.5px line border | Reorder/edit/copy/remove icons |
| `.btn-chip` | `--weave-paper-2`, 1px line, pill 12px | Merge-tag / field insert |

Disabled = 45–55% opacity + not-allowed. Placement: header top-right = one primary; form footer Cancel left / Save right; wizard Back left / Next right; table row = Edit (link), Preview/Clone (muted), Delete (red). Legacy class names (`btn-new-template`, `btn-save-template`, `btn-activate-template`, `btn-cancel`, `btn-secondary`, `btn-add-item`, `col-btn`, `toolbar-btn` …) are aliased to these variants in each component's "Atlaz alignment" CSS block. New code uses the seven names above. Jest tests query some legacy classes — do not rename without updating tests.

| Filter tab | Inactive: 1.5px line border, pill, muted. Active: `--weave-ink` fill, white text. |
|---|---|

### Banners

- **Error**: red strip at top of main panel (`#fef2f2` bg, `#fca5a5` border). Always includes a dismiss (`✕`) button.
- **Info**: accent-tinted (`--weave-accent-bg` bg, `--weave-accent-border` border, `--weave-accent` text). Dismissable. Use for first-run guidance only.
- **Success feedback**: use `ShowToastEvent` with `variant: 'success'` — do not build custom success banners.

### Post-mutation page refresh

After any save or delete operation, **always reload the list immediately** in the same `.then()` handler before resolving the promise. Never rely on `cacheable=true` list methods to auto-refresh (see design conventions above). Pattern:

```js
saveRecord({ ... })
  .then(() => {
    this.dispatchEvent(new ShowToastEvent({ title: 'Saved', message: '...', variant: 'success' }));
    this.isEditing = false;
    this.loadItems(); // ← always call the list reload here
  })
```

### Tables

**Always use a custom `slds-table`, never `<lightning-datatable>`.** The `lightning-datatable` component renders its own UI chrome (checkboxes, sort arrows, header rows) that cannot be styled to match the Weave brand.

Pattern:
```html
<table class="slds-table slds-table_cell-buffer slds-table_bordered">
  <thead>
    <tr class="slds-line-height_reset">
      <th scope="col"><span class="slds-truncate">NAME</span></th>
      <th scope="col"><span class="slds-truncate">STATUS</span></th>
      <th scope="col"><span class="slds-truncate">ACTIONS</span></th>
    </tr>
  </thead>
  <tbody>
    <template for:each={items} for:item="row">
      <tr key={row.Id} class="slds-hint-parent">
        <td><button class="row-name-link" data-id={row.Id} onclick={handleEdit}>{row.Name}</button></td>
        <td><span class={row.statusClass}>{row.Status__c}</span></td>
        <td>
          <span class="action-links">
            <button class="action-link edit-link" data-id={row.Id} onclick={handleEdit}>Edit</button>
            <button class="action-link delete-link" data-id={row.Id} onclick={handleDelete}>Delete</button>
          </span>
        </td>
      </tr>
    </template>
  </tbody>
</table>
```

CSS rules:
- Table sits in a 14px card (`--weave-card`, 1px line, `--weave-shadow-card`)
- `th`: `background: var(--weave-paper-2)`, `color: var(--weave-muted)`, `font-size: 11px`, `font-weight: 700`, `letter-spacing: 0.1em`, uppercase
- `td`: `color: var(--weave-ink)`, `font-size: 13px`
- Row hover: `background: #f7f9f9`
- `.row-name-link`: `color: var(--weave-accent)`, no border/bg, underline on hover
- `.edit-link`: accent color, underline on hover
- `.delete-link`: `#dc2626`, underline on hover
- `.preview-link` / `.action-link`: muted, `color: var(--weave-ink)` on hover

**Filter row** (always above the table):
```html
<div class="filter-row">
  <div class="filter-tabs">
    <button class={filterTabAll} data-status="All" onclick={handleStatusFilter}>All</button>
    <button class={filterTabActive} data-status="Active" onclick={handleStatusFilter}>Active</button>
    <button class={filterTabInactive} data-status="Inactive" onclick={handleStatusFilter}>Inactive</button>
  </div>
  <lightning-input type="search" placeholder="Search…" value={searchTerm} onchange={handleSearch} variant="label-hidden"></lightning-input>
</div>
```

**Status pills** — add `statusClass` to each row object when loading results (never compute in the template):
```js
this.items = result.map(r => ({
  ...r,
  statusClass: r.Status__c === 'Active' ? 'status-pill status-pill_active'
             : r.Status__c === 'Inactive' ? 'status-pill status-pill_inactive'
             : 'status-pill status-pill_draft'
}));
```

| Pill variant | Background | Text color |
|---|---|---|
| `status-pill_active` | `#d9f0e8` | `#167a5a` |
| `status-pill_inactive` | `#e6e9ea` | `var(--weave-muted)` |
| `status-pill_draft` | `#fef3c7` | `#92400e` |

**Empty state** — centered container with SVG icon (40–48px teal), title (15px 600-weight ink), body text (13px muted), and a CTA primary button. `padding: 3rem 1rem`.

### Forms (edit panels)

Inline edit forms (without a full view switch) use the `.edit-panel` card:

```html
<div class="edit-panel">
  <div class="edit-panel-header">
    <p class="edit-panel-title">Edit Record</p>
    <button class="edit-panel-close" onclick={handleCancel}>&#x2715;</button>
  </div>
  <!-- form fields here -->
  <div class="form-actions">
    <button class="btn-cancel" onclick={handleCancel}>Cancel</button>
    <button class="btn-primary" onclick={handleSave} disabled={isLoading}>Save</button>
  </div>
</div>
```

- `.edit-panel`: `background: var(--weave-accent-bg)`, `border: 1px solid var(--weave-accent-border)`, `border-radius: 8px`, `padding: 1.25rem`, `margin-bottom: 1rem`
- `.edit-panel-header`: flex row, space-between, with title on left and `✕` close button on right
- `.edit-panel-title`: 13px, 600-weight, accent color, uppercase, letter-spacing 0.04em
- `.edit-panel-close`: no bg/border, muted color, hover → ink
- `.form-row`: `margin-bottom: 0.75rem`
- `.field-hint`: 11px muted text below an input
- `.form-actions`: flex row, `gap: 8px`, `margin-top: 1rem`; Cancel on left, primary Save on right

Always use `<lightning-input>`, `<lightning-combobox>`, `<lightning-textarea>` — no custom inputs.

**Exception — rich text:** use `c-weave-rich-text-editor` (`weaveRichTextEditor`), never `<lightning-input-rich-text>`. The standard editor only keeps a small tag/attribute whitelist, so editing HTML-authored content (tables, styled divs, layout markup) strips it — the bug this replaced. The Weave editor edits the existing DOM in place and keeps the same API (`value`, `label`, `placeholder`, `disabled`, `required`, `insertTextAtCursor()`, `change` event with `detail.value`). Used by the builder's component editor, brand header/footer, and the composer body.

### Typography

- Font stacks: see Design tokens (`--weave-font-body`, `--weave-font-display`)
- Eyebrow labels: 11px, 800-weight, letter-spacing 0.1em, all-caps, `--weave-accent` color
- Section headings: 13–14px, 600-weight, muted or ink color
- Body / table cells: 13px, 400–500-weight

### Spinner

Always use `<lightning-spinner alternative-text="Loading" size="medium">` wrapped in `<template if:true={isLoading}>`. Do not build custom loading states.

---

## Permission Set Rules

There are exactly two permission sets. All Weave access must be granted through one of these — do not create additional permission sets.

### `Weave_Builder_Access` — admin / template configurator

Grants full configuration rights. Assign to users who build and manage templates.

| Object | Access |
|---|---|
| `Weave_Template_Config__c` | CRUD + Modify All + View All |
| `Weave_Template_Component__c` | CRUD + Modify All + View All |
| `Weave_Template_Query__c` | CRUD + Modify All + View All |
| `Weave_Template_Recipient__c` | CRUD + Modify All + View All |
| `Weave_Template_Action__c` | CRUD + Modify All + View All |
| `Weave_Template_Attachment__c` | CRUD + Modify All + View All |
| `Weave_Brand__c` | CRUD + Modify All + View All |
| `Weave_Recipient_Segment__c` | CRUD + Modify All + View All |
| `Weave_Scheduled_Send__c` | CRUD + Modify All + View All |
| `Weave_Send_Log__c` | Create + Read + View All |
| All fields on above objects | Editable |
| Custom permission `Weave_Manage_Templates` | Enabled |
| App `Weave` | Visible |
| Builder tab (`weaveTemplateBuilder`) | Visible |

### `Weave_User` — end user / sender

Can do everything at runtime: send emails, schedule emails, generate documents and packets, create public links, send and cancel signature requests (from the UI or from Flow). The only thing it cannot do is open the Weave Builder or change configuration. Assign to anyone who sends through Weave.

| Object | Access |
|---|---|
| Configuration objects (`Weave_Template_*__c`, `Weave_Brand__c`, `Weave_Recipient_Segment__c`, `Weave_Document_Packet__c`, `Weave_Packet_Item__c`, `Weave_Signature_Config__c`, `Weave_Signature_Email_Template__c`, `Weave_Signature_Form_Field__c`) | Read + View All; fields read-only |
| `Weave_Signature_Request__c`, `Weave_Signer__c`, `Weave_Signature_Placement__c` | Create + Read + Edit + View All; all fields editable |
| `Weave_Scheduled_Send__c` | Create + Read + Edit (own records, so they can cancel); all fields editable |
| `Weave_Send_Log__c` | Create + Read (own records); all fields editable |
| Apex classes | Runtime controllers (`WeaveEmailTemplateController`, `WeavePdfController`, `WeavePacketController`, `WeaveSignatureAuraController`, `WeaveRecipientSegmentController`, `WeaveLicenseController`) and the Flow actions (`WeaveSendEmailAction`, `WeaveGeneratePdfAction`, `WeaveGeneratePacketAction`, `WeaveCreatePublicLinkAction`, `WeaveCreateSignatureRequestAction`, `WeaveCancelSignatureAction`) |
| `WeaveTemplateBuilderController`, `WeaveScheduleBulkDocumentAction` | **Not granted** (builder / bulk only) |
| Custom permissions `Weave_Manage_Templates`, `DCE_Bulk_Send` | **Not granted** |
| App `Weave` | Visible |
| Builder tab (`weaveTemplateBuilder`) | **Not visible** |
| Send Log + Scheduled Send tabs | Visible |

`WeaveUserAccessTest` runs as a Standard User with only `Weave_User` and must keep passing.

**Rule of thumb**: if a field or object is part of configuration (how an email/document is built), `Weave_User` gets read-only. If it's a runtime record created while sending (signature requests, signers, placements, scheduled sends, logs), `Weave_User` gets create + read and edit on every field. When you add a field to a runtime object, add it to `Weave_User` as editable; when you add a Flow action or runtime `@AuraEnabled` class, grant it to both permission sets.
