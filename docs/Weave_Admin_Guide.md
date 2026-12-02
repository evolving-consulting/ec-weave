---
title: EC Weave — Admin Guide
audience: admin
description: Everything you need to build, configure, and deploy dynamic email templates in Salesforce.
version: 2.0
last_updated: 2026-11-28
sections:
  - id: getting-started
    label: Getting Started
  - id: building-templates
    label: Building Templates
  - id: setup-and-delivery
    label: Setup & Delivery
  - id: reference
    label: Reference
  - id: changelog
    label: What's New
---

# EC Weave — Admin Guide

> **For:** Salesforce administrators and template builders  
> **Permission set required:** `Weave_Builder_Access`

---

## Getting Started

### Admin Overview

> [!INFO]
> As an EC Weave admin, you create and maintain the email templates that end users send. This guide walks through every part of setup — from creating a template to adding the button to a page layout.

**The building blocks:**

| Object | What it is |
|---|---|
| `Weave_Template_Config__c` | Root template record — name, parent object, subject, brand, settings |
| `Weave_Template_Component__c` | HTML content blocks that make up the email body |
| `Weave_Template_Query__c` | SOQL query definitions that power Related Table components |
| `Weave_Template_Recipient__c` | Rules for who the email goes to, resolved at send time |
| `Weave_Template_Action__c` | Post-send automation — update a field or create a task |
| `Weave_Template_Attachment__c` | Rules for auto-attaching files linked to the source record |
| `Weave_Brand__c` | Brand kit — logo, colors, org-wide email, header/footer HTML, unsubscribe URL |
| `Weave_Recipient_Segment__c` | Reusable recipient group definitions |
| `Weave_Scheduled_Send__c` | Scheduled and bulk send records with status tracking |
| `Weave_Send_Log__c` | Email send history |

**The admin workflow:**

1. Create the template config (parent object, subject, brand, options)
2. Add queries if using related data (child object SOQL definitions)
3. Build components (Rich Text, Related Tables, HTML)
4. Configure recipients, post-send actions, and auto-attachments
5. Activate and test with a real record
6. Add the Quick Action button to relevant page layouts

> [!WARNING]
> You need the **`Weave_Builder_Access`** permission set to build templates. The **`Weave_User`** permission set is for end users who only send.

---

### Assign Permission Sets

**The two permission sets:**

| Permission Set | Who gets it | What it allows |
|---|---|---|
| `Weave_User` | Anyone who needs to send Weave emails | Read templates, send emails, view send logs |
| `Weave_Builder_Access` | Salesforce admins / template builders | Create/edit templates, queries, components, brands — everything in the Weave app |

**Steps — assigning a permission set:**

1. Go to **Setup → Users → Users**. Open the user record.
2. Click **Permission Set Assignments** on the user record.
3. Click **Edit Assignments**. Find `Weave_User` or `Weave_Builder_Access` in the Available Permission Sets list.
4. Move it to Enabled and click **Save**.

> [!INFO]
> You can also assign permission sets in bulk via the Permission Set detail page → **Manage Assignments**, which lets you add multiple users at once.

---

## Building Templates

### Create a New Template

> `[Admin]` `[10 min]`

> [!INFO]
> **Before you start:** Know which Salesforce object the template will be used on (e.g., Opportunity, Account, Contact). This cannot be changed after creation.

**Steps:**

1. **Open the Weave app**  
   Click the App Launcher (9-dot grid) and search for **EC Weave**. Navigate to the **Template Builder** tab.

2. **Click `New Template`**  
   The template builder wizard opens at Step 1.

3. **Fill in the template settings:**

   | Field | Description |
   |---|---|
   | **Template Name** | The internal name shown to admins |
   | **Parent Object API Name** | The object this template runs on (e.g., `Opportunity`) |
   | **Subject Template** | Email subject — supports merge fields like `{{Parent.Name}}` |
   | **Description** | Optional note shown in the composer template picker |
   | **Default From Email** | An org-wide email address to send from. Leave blank to use the sender's own email |
   | **Brand** | Link a Brand kit for consistent header/footer/colors |
   | **Allow User Edit Before Send** | If checked, end users can modify subject and body before sending |
   | **Store Email History** | If checked, a completed Email activity is logged on the record after each send |
   | **Subject Variant B** | Optional A/B test subject — randomly selected at 50% split at send time |

4. **Click `Save & Continue`**  
   The template is created in Draft status. You can now add queries, components, recipients, and actions.

> [!WARNING]
> New templates start in **Draft** status and are invisible to end users. Only set Status to **Active** after testing.

---

### Add Related Data Queries

> `[Admin]`

> [!INFO]
> Queries let you pull in related records (e.g., Opportunity Line Items, Cases under an Account) and display them as a table in the email. **Multi-level queries** let you traverse lookup relationships to show data from nested objects.

**Steps:**

1. Open your template in the Template Builder and go to the **Queries** tab. Click **Add Query**.

2. **Fill in the query fields:**

   | Field | Description |
   |---|---|
   | **Query Name** | Becomes the merge tag prefix. E.g., `LineItems` → use `{{LineItems.Quantity__c}}` in your component |
   | **Child Object API Name** | The related object to query (e.g., `OpportunityLineItem`) |
   | **Relationship Field** | The lookup field that links the child to the parent (e.g., `OpportunityId`) |
   | **Filter Clause** | Optional WHERE condition without the WHERE keyword (e.g., `IsActive__c = true`) |
   | **Fields to Include** | Comma-separated field API names. **Supports multi-level lookups** using dot notation (e.g., `Name, Account.Industry, Owner.Name`) |
   | **Sort By** | Optional ORDER BY clause (e.g., `Sort_Order__c ASC`) |

3. **Save and use in a Related Table component**  
   After saving, link this query to a Related Table component. Use `{{FieldApiName}}` merge tags to output each field per row, including multi-level lookups like `{{Account.Industry}}`.

**Multi-level query examples:**

| Child Object | Multi-level field | Resolves to |
|---|---|---|
| OpportunityLineItem | `Opportunity.Account.Name` | Name of the grandparent Account |
| Task | `Who.Email` | Email of the Contact/Lead assigned the task |
| CaseComment | `Parent.Account.Industry` | Industry of the Account that owns the Case |

> [!WARNING]
> Queries run with `WITH USER_MODE`, respecting field-level security. Multi-level lookups fail silently if any object or field in the chain is not accessible to the user.

---

### Build Template Components

> `[Admin]`

> [!INFO]
> The component builder has two modes: **Rich Text** (visual editor) and **HTML** (code editor). Both support inserting images, merge tags, and CTA buttons.

**Component types:**

| Type | When to use |
|---|---|
| **Rich Text** | Paragraphs, branded content, images, buttons with visual formatting |
| **Related Table** | Display rows from a child object with queries and merge tags |
| **Text Block** | Plain-text section, no HTML or formatting |

**Rich Text editor — inserting content:**

- **INSERT → Image** — select from existing files, upload a new one, or paste a public URL. Supports resizing with drag handles.
- **INSERT → Merge Tag** — select from available queries and parent object fields. Inserts `{{Parent.FieldApiName}}` or `{{QueryName.FieldApiName}}`.
- **INSERT → CTA Button** — set button label, then choose: static URL (with `{{merge tags}}`) or dynamic URL from a Salesforce field. Button styling inherited from your brand kit.

**HTML editor:**  
Click **`</> HTML`** at the top to switch to code mode. Write raw HTML with merge tags. HTML is sanitized before rendering — only standard tags (`p`, `table`, `ul`, `strong`, `a`, `img`, `div`, `section`, `article`, etc.) are allowed.

**Steps — adding a component:**

1. Go to the **Components** tab in the Template Builder and click **Add Component**.
2. Choose the component **type** and **region** (Header / Body / Footer). Email is assembled Header → Body → Footer. Brand header/footer HTML wraps the outside.
3. Set the **Sort Order** (components within the same region render in ascending order).
4. Write the content. For **Related Tables**: select a linked Query, then write a table template using `{{FieldApiName}}` for each column. The renderer repeats rows for each result.
5. **Save and preview** with a real record ID to verify rendering.

**Merge tag examples:**

| Syntax | Resolves to |
|---|---|
| `{{Parent.Name}}` | Parent record name |
| `{{Parent.Owner.Email}}` | Record owner email |
| `{{Parent.Account.Industry}}` | Parent's account industry (multi-level) |
| `{{QueryName.FieldApiName}}` | Field from a related table row (inside Related Table component only) |

**Conditional blocks (new):**

```html
{{#if FieldName}}
  Content shown only if the field has a value
{{/if}}

{{#unless FieldName}}
  Content shown only if the field is blank
{{/unless}}
```

---

### Configure Recipients

> `[Admin]`

**Recipient source types:**

| Type | How it resolves | When to use |
|---|---|---|
| **Parent Field** | Follows a dot-notation path from the parent record (e.g., `Primary_Contact__r.Email`) | When the email address lives on a field of the record or a related record |
| **Related Records** | Runs a subquery to find related Contact/Lead records and uses their Email field | When you need to email multiple people from a child object |
| **Dynamic Segment** | Uses a named Recipient Segment definition | When you want reusable recipient groups across templates |
| **Manual** | End user types in the address at send time | Ad-hoc recipients; shown as an empty To/CC/BCC field in the composer |

**Steps — adding a recipient rule:**

1. Go to **Recipients** in the Template Builder and click **Add Recipient**.
2. Choose the recipient type and configure it:
   - **Parent Field**: Enter the dot-notation path to an email field (e.g., `Contact__r.Email`)
   - **Related Records**: Choose a child relationship and optionally add a filter
   - **Dynamic Segment**: Select a named segment from the Recipient Segments library
   - **Manual**: No configuration needed — just adds an empty field for the user to fill in
3. Set the **Required** flag. Required recipients cannot be removed by the end user. Optional ones are pre-checked but can be unchecked.
4. Set the **Recipient Field** (To / CC / BCC). Most go in To; CC/BCC are for manager or team copies.

> [!WARNING]
> Flow invocable sends skip **Manual** recipient types. Make sure Flow-triggered templates use only Parent Field, Related Records, or Dynamic Segment recipients.

---

### Create Recipient Segments

> `[Admin]`

> [!INFO]
> Segments let you define reusable recipient groups (e.g., "Primary Contacts", "Account Managers") once and apply them to any template.

**Steps — creating a segment:**

1. Open the EC Weave app and go to **Recipient Segments**. Click **New Segment**.
2. Fill in **Segment Name** (e.g., "Primary Contacts") and optional **Description**.
3. Add recipient rules — Parent Field or Related Records sources.
4. **Save**. The segment is now available to select in any template's recipient configuration.

**Using a segment in a template:**

1. Open a template's **Recipients** tab. Click **Add Segment**.
2. Choose the segment from the list. All rules in the segment are automatically applied.
3. You can still add or modify individual recipient rules on the template itself.

> [!SUCCESS]
> Segments save time and ensure consistency. Update a segment once, and all templates using it automatically get the updated recipients on their next send.

---

### Post-Send Actions

> `[Admin]`

> [!INFO]
> Post-send actions run **synchronously** immediately after a successful send. Keep them lightweight — a failed action adds a warning to the send result but does not roll back the email.

**Action types:**

| Type | What it does | Use case |
|---|---|---|
| **Update Field** | Sets a field on the source record to a specified value | Stamp a "Last Email Sent" date, update Status to "Contacted", set a checkbox |
| **Create Task** | Creates a new Task linked to the source record | Log a follow-up reminder |

**Steps:**

1. Go to **Actions** in the Template Builder and click **Add Action**.
2. Choose **Update Field** or **Create Task**.
3. Configure:
   - **Update Field**: Enter the Field API Name and the new Value
   - **Create Task**: Set Subject, Due Date, Status, Priority, and optional Description
4. Set **Run Order** (sequence when multiple actions exist) and **Active** flag.

> [!WARNING]
> Actions run as the sending user, respecting their field-level security and sharing rules. If a user doesn't have Edit access to the field or record, the action will fail and produce a warning.

---

### Activate and Test a Template

> `[Admin]`

> [!WARNING]
> Never activate a template without first previewing it with a real record. Merge tags that look correct in the builder may resolve to blank or unexpected values in production data.

**Steps:**

1. **Click `Preview` in the Template Builder**. Enter a real Record ID of the target object. The preview renders the email exactly as the end user will see it, with live data.

2. **Verify all merge fields resolved correctly**. Check for blank spaces where data should be. If a field is blank:
   - The record may not have that field populated
   - The merge tag path may be incorrect
   - Your user may not have FLS access to that field

3. **Click `Send Test Email`**. This sends the rendered email to your own Salesforce user email address. It bypasses the Active status check — this is intentional for testing Draft templates.

4. **Check the test email in your inbox**. Verify formatting, images, links (including the unsubscribe link), and that all data looks correct.

5. **Change Status to `Active`** on the template config record. The template now appears in the end-user composer for the matching parent object.

> [!SUCCESS]
> **You are done when:** An end user can open the composer on a record of the target object type and see this template in the list.

---

### Document PDF Generation

> `[Admin]`

> [!INFO]
> EC Weave can generate a PDF from any template and automatically attach it to the parent record. Use the same Rich Text/HTML builder as emails — images, merge tags, CTA buttons all work. Triggered via Flow or manually from a custom action.

**Setup — Creating a PDF template:**

1. Use the Template Builder just like an email template. Set up components, queries, merge tags. Mark the template **Active** when ready.
2. In a Flow, add an **Action** element and search for **Generate PDF** (category: Dynamic Communication Engine).
3. Map the inputs: **Template Id** and **Record Id** (the PDF will be attached to this record's file library).

**What happens when a PDF is generated:**

| Step | What happens |
|---|---|
| Template rendered | EC Weave renders the template with live merge tags and query data |
| PDF generated | The HTML output is converted to PDF |
| File created | A new ContentDocument is created in Salesforce |
| Attached to record | The PDF is linked via ContentDocumentLink |
| Flow continues | The Flow has access to the File/Content Document ID in outputs |

**Supported page sizes:** Letter, A4, Legal, A3, A5, Custom (W×H)

> [!INFO]
> Use PDFs for proposals, quotes, contracts, and reports. Users can download them from the record's Files section and email them separately, or they're auto-attached when sent via email template.

---

### Generate Content with AI

> `[Admin]`

> [!INFO]
> The AI content generator guides you through building a prompt to use with your preferred AI tool (ChatGPT, Claude, etc.). You describe your document, select data sources, choose brand styling, and get a ready-to-paste prompt.

**The 4-step AI prompt builder:**

1. **Step 1 — Describe your document**  
   Write a brief description of what you want to generate. Example: "A professional proposal showing opportunity details with a table of related contacts and a CTA button linking to the record."

2. **Step 2 — Select Data sources**  
   Choose which queries and parent fields you want available to the AI. The prompt includes these field names and merge tag syntax.

3. **Step 3 — Brand**  
   Choose a brand from your template (or select "Custom" to skip brand styling). The brand colors, fonts, and style guidelines are added to the prompt so the AI can suggest styled HTML.

4. **Step 4 — Review prompt**  
   Review the generated prompt. It includes your description, available fields, merge tag syntax, brand guidelines, and instructions for HTML formatting. Click **Copy** to copy the entire prompt.

**What to do with the prompt:**
1. Open your AI tool (ChatGPT, Claude, etc.) and paste the prompt.
2. Review the AI output — check that merge tags are correct, images are referenced properly, and HTML is valid.
3. Copy the AI-generated HTML and paste it into the **HTML** editor on a component. Test with a real record before saving.

> [!WARNING]
> AI-generated content needs review. Check that all merge tags are correct, sensitive information is not exposed, and the layout looks professional. Test with a real record before sending.

---

## Setup & Delivery

### Brand Kit Setup

> `[Admin]`

> [!INFO]
> A Brand kit wraps every email from templates linked to it with a consistent header, footer, colors, and unsubscribe link. Create one Brand per sending identity (e.g., one per product line or region).

**Steps — creating a brand:**

1. Navigate to the **Brands** tab in the EC Weave app and click **New Brand**.

2. Fill in the brand details:

   | Field | Description |
   |---|---|
   | **Display Name** | The brand name shown on the unsubscribe page |
   | **Logo URL** | A publicly accessible URL to your logo image |
   | **Primary Color** | Hex color for brand accent elements |
   | **Secondary Color** | Hex color for button hover, secondary accents |
   | **Contact Email** | Brand contact email (new) |
   | **Contact Phone** | Brand contact phone (new) |
   | **Org-Wide Email Address** | The From address for all templates using this brand. Must match a verified address in Setup → Email → Organization-Wide Addresses |
   | **Header HTML** | Custom HTML for the top of every email (logo, navigation bar, banner) |
   | **Footer HTML** | Custom HTML for the bottom (address, legal, social links) |
   | **Unsubscribe URL** | URL to your WeaveUnsubscribe Visualforce page; auto-appended to outgoing emails |
   | **Unsubscribe Label** | Link text, defaults to "Unsubscribe" |

3. Save and link to templates — open each template config and set the **Brand** lookup to this brand record.

**Brand AI — Generate with AI (new):**  
Click **Generate with AI** on a brand record to auto-generate logo suggestions, color palette, and header/footer HTML from a URL or description of your brand. Includes W×H image sizing and actual brand colors in the preview step.

> [!WARNING]
> The **Org-Wide Email Address** on the brand must be verified in Salesforce Setup before EC Weave can use it as the From address. Unverified addresses will cause send failures.

---

### E-Signature Setup

> `[Admin]`

EC Weave includes a native PIN-based e-signature system for documents sent as PDFs.

**Setup steps:**

1. **Configure the signature settings** — open the **Weave Builder → Signature Settings** tab:
   - Set the **Site URL** (your WeaveSignature Visualforce site)
   - Set link **Expiry** in days
   - Toggle **Reminders** on/off and set the reminder interval

2. **Configure per-brand email templates** — in Signature Settings, select each brand and customize:
   - Request email subject and body
   - Reminder email subject and body
   - Logo URL, brand color, logo height, footer text
   - Or click **Reset to Default** to use org-wide templates

3. **Define Signer Roles in a template** — open a template in the Template Builder and go to the **Signer** tab:
   - Add named roles (e.g., "Buyer", "Seller", "Witness")
   - Set the signing order (sequential or parallel)
   - Use the per-role copy chips for `{{@Buyer:Full}}`, `{{@Buyer:Initials}}`, `{{@Buyer:Date}}` tags

4. **Configure Signer Form Fields** — go to the **Write Back** tab:
   - Add fields for each signer role (Tag Label, Field Type, Signer Role, Display Order)
   - Set Target Field (write-back), Required flag, and Show on Certificate
   - Fields appear on the signing page for the signer to fill in

5. **Insert e-signature tags into document body** — use `{{@RoleName:Full}}` tags in your document component HTML where signatures should appear.

---

### Add Quick Action to Page Layouts

> `[Admin]`

> [!INFO]
> EC Weave ships with pre-built buttons for **Opportunity, Account, Contact, Lead, and Case**. For any other object — standard or custom — you create a one-file Quick Action and deploy it.

**Pre-built objects — skip to Step 2** if your object is Opportunity, Account, Contact, Lead, or Case.

**Step 1 — Create the button for a new object:**

1. In your Salesforce project, create a new file inside `force-app/main/default/quickActions/` named:  
   `ObjectApiName.WeaveEmailComposer.quickAction-meta.xml`

2. Paste this content:
   ```xml
   <?xml version="1.0" encoding="UTF-8"?>
   <QuickAction xmlns="http://soap.sforce.com/2006/04/metadata">
       <label>Weave Email</label>
       <lightningWebComponent>weaveEmailComposer</lightningWebComponent>
       <optionsCreateFeedItem>false</optionsCreateFeedItem>
       <type>LightningWebComponent</type>
   </QuickAction>
   ```

3. Deploy the file:
   ```bash
   sf project deploy start --source-dir force-app/main/default/quickActions/ObjectApiName.WeaveEmailComposer.quickAction-meta.xml
   ```

**Step 2 — Add the button to a page layout:**

1. Go to **Setup → Object Manager → [Object] → Page Layouts**.
2. Open the relevant layout. Find the **Mobile & Lightning Actions** section.
3. Drag **Weave Email** from the Quick Actions palette into the section.
4. Click **Save**.

> [!SUCCESS]
> **You are done when:** The **Weave Email** button appears in the action bar on a record of this object type.

> [!INFO]
> Users without the `Weave_User` or `Weave_Builder_Access` permission set will get an access error when they click the button. Consider using a separate page layout for those profiles to hide it.

---

### Use in a Flow

> `[Admin]`

> [!INFO]
> The `WeaveSendEmailAction` invocable method lets you send a Weave email from any Flow — record-triggered, scheduled, screen flow, or autolaunched — without any user interaction.

**Steps:**

1. Open **Flow Builder** and add an **Action** element at the point where you want to send.
2. Search for **Send Weave Email**. Filter by Category: **Dynamic Communication Engine**.
3. Map the input variables:
   - **Template Id** (required) — ID of the `Weave_Template_Config__c` record
   - **Record Id** (required) — ID of the source record (e.g., `{!$Record.Id}`)
4. Store the output variables:
   - **success** — Boolean, true if the email was sent
   - **errorMessage** — String, populated if success is false
   - **warnings** — String collection, non-fatal issues
5. Add a **Fault path** from the action element. If the email fails, the fault path runs.
6. The template must be in **Active** status before Flow sends will work.

> [!WARNING]
> Flow invocable sends skip **Manual** recipient types. Ensure templates used in Flows use only Parent Field or Related Records recipient configurations.

---

### Bulk Scheduled Sends

> `[Admin]`

> [!INFO]
> Bulk scheduled sends let you send an email to multiple records (filtered by a query) on a schedule. Set up once, it runs automatically on the schedule you choose — daily, weekly, or one-time.

**When to use bulk sends:**

| Scenario | Example |
|---|---|
| **Recurring digest** | Send a weekly summary of new leads to the sales team |
| **Bulk outreach** | Send a campaign email to all opportunities in a specific stage |
| **Scheduled batch** | Send a one-time reminder to all overdue tasks on a specific date |
| **Automated follow-up** | Send a follow-up email to closed opportunities every Friday |

**Steps — setting up a bulk send:**

1. Open the Template Builder and go to **Scheduled Sends** (or access from the main app). Click **New Bulk Send**.

2. Select the template and configure the filter:
   - **Template** — the email template to send
   - **Object API Name** — which object records to target (must match the template's parent object)
   - **Filter Clause** — SOQL WHERE condition (e.g., `StageName = 'Closed Won' AND CreatedDate = THIS_WEEK`)
   - **Output Type** — Email, PDF, or Email+PDF (new)

3. Set the schedule:
   - **Send Type** — One-time or Recurring
   - **Start Date/Time** — when to send the first batch
   - **Recurrence** — select days of the week (5-min and 10-min frequency options available)
   - **Stop Date** — when to stop recurring sends (optional)

4. Review and save. The bulk send is scheduled and runs automatically.

**Monitoring bulk sends:**

| Metric | What it means |
|---|---|
| **Status** | Pending, Sent, Cancelled, or Failed |
| **Records Targeted** | Number of records matched by the filter query |
| **Records Sent** | Emails successfully delivered |
| **Records Failed** | Skipped due to validation errors (invalid email, permission denied) |

> [!WARNING]
> **Scheduler required.** "Send Later" and bulk sends stay Pending until the Scheduler is activated under **Weave Builder → Scheduler**. The default frequency is hourly; pick a shorter interval for faster delivery.

> **Recipient threshold.** A single send to more than 10 recipients needs the `DCE_Bulk_Send` custom permission (granted by `Weave_Builder_Access`). Salesforce's own cap is 150 recipients per email.

> Bulk sends respect the 200-email-per-user limit. If a send hits a limit, it pauses and retries later. Monitor the status to ensure all records were sent.

---

## Reference

### Merge Field Syntax Reference

> `[Admin]` `[Reference]`

**Parent record fields:**

| Pattern | Example | Resolves to |
|---|---|---|
| `{{Parent.FieldApiName}}` | `{{Parent.Name}}` | Direct field on the parent record |
| `{{Parent.Owner.Name}}` | `{{Parent.Owner.Email}}` | Field on the record owner (User) |
| `{{Parent.LookupField__r.ChildField}}` | `{{Parent.Account.Name}}` | Field on a standard lookup relationship |
| `{{Parent.Custom__r.Field__c}}` | `{{Parent.Primary_Contact__r.Email}}` | Custom lookup relationship field |

**Child record context (Related Table components):**

| Pattern | Example | Resolves to |
|---|---|---|
| `{{FieldApiName}}` | `{{Name}}`, `{{UnitPrice}}` | Field on each child row from the linked query |
| `{{Lookup.Field}}` | `{{Opportunity.Account.Name}}` | Multi-level lookup within query rows |

**E-signature tags (Document-type templates):**

| Tag | Renders as |
|---|---|
| `{{@RoleName:Full}}` | Full signature field for this role |
| `{{@RoleName:Initials}}` | Initials field for this role |
| `{{@RoleName:Date}}` | Date field (auto-populated at signing time) |
| `{{@RoleName:DatePick}}` | Date picker for the signer to choose a date |
| `{{@RoleName:Field:Label}}` | Custom form field for the signer |

**Conditional blocks:**

```
{{#if FieldApiName}}
  Rendered when FieldApiName has a value
{{/if}}

{{#unless FieldApiName}}
  Rendered when FieldApiName is blank
{{/unless}}
```

**Subject line:** Supports `{{Parent.FieldApiName}}` patterns.  
**Subject A/B testing:** Fill in both **Subject Template** (Variant A) and **Subject Variant B** on the template config — randomly selected at a 50% split at send time.

**Not supported:**
- Multi-hop lookups beyond three levels in a single path
- Current user fields in the email body
- Date/number formatting — values are rendered as-is from Salesforce

> [!INFO]
> Merge tags that resolve to blank simply output nothing — there is no error. Test with records that have all fields populated to verify which tags are working.

---

## What's New

For the full release history, see [CHANGELOG.md](../CHANGELOG.md).

### Latest (2026-11-27)

- **Multi-brand signing site** — the Visualforce signing page now reflects the brand of the email template used to trigger the request; primary and secondary colors drive CSS variables, and the brand logo replaces the Weave lettermark when set
- **Brand token in signing link** — `WeaveSignatureService` encodes `brandId` as a third segment in the signing token; backward-compatible with existing 2-part tokens
- **Signature email templates** (`Weave_Signature_Email_Template__c`) — new object for per-brand request and reminder email templates; falls back to org-default template then hardcoded defaults
- **Signature config** (`Weave_Signature_Config__c`) — new singleton config object for site URL, link expiry, reminders toggle & interval, email verification, and signer email prefill settings
- **`weaveSignatureSettings` LWC** — admin settings panel in the Weave Builder for site config and per-brand email template customization
- **Tab reorder** — editor tabs now follow: Settings → Queries → Files → Signer → Write Back → Body Builder → Recipients → Actions → Preview
- **Signer Roles** — multi-signer role configuration directly in the Template Builder's Signer tab; roles stored as JSON on `Signer_Roles__c`
- **Role-specific tag chips** — per-role Sig / Init / Date click-to-copy chips in the builder; tags pre-formatted with the role name

### 2026-11-26

- **Native e-signature sub-system** — PIN-based signing flow via `WeaveSignatureService`
- **PDF page size variants** — Legal, A3, A5, and Custom (W×H) added
- **Public link sharing** — PDF outputs shareable via Salesforce ContentDistribution public links
- **Document Packets** — named collections of multiple templates merged into a single PDF
- **Output Type on bulk sends** — scheduled bulk sends now support Email, PDF, or Email+PDF
- **Conditional blocks** — `{{#if}}…{{/if}}` and `{{#unless}}…{{/unless}}` syntax
- **Filter condition builder** — visual AND/OR filter builder added to the query editor; supports Owner, CreatedBy, and LastModifiedBy field traversal
- **Scheduler fix** — replaced comma-separated cron minutes with separate scheduled jobs per interval; added 5-minute and 10-minute frequency options
- **Resources section** — Help / documentation links panel added to the Weave sidebar
- **Segment modal redesign** — restructured into 3 sections (Source, Filters, Preview) with field-insert shortcuts and inline record preview

### 2026-11-25

- **Brand AI — Generate with AI** — one-click brand kit generation from a URL or description
- **AI Prompt Builder — PDF guardrails** — Document-type templates include Salesforce HTML sanitizer constraints in the AI prompt
- **AI Prompt Builder — Salesforce rules badge** — permanent badge in the Review Prompt step lists all tags disallowed by `DceHtmlPolicy`
- **AI Prompt Builder — brand auto-load** — brand details injected into the prompt automatically when a template opens or when the brand selection changes
- **Brand fields** — added Contact Email and Contact Phone to `Weave_Brand__c`

### Earlier Releases

- **Canvas Designer** (`weaveCanvasDesigner`) — dual modes: Builder Blocks (drag-and-drop) and HTML Mode; routes Document-type templates through canvas rendering for PDF output
- **Recipient Segments** — `weaveRecipientSegment` LWC with smart object/field pickers; Dynamic Segment source type for recipients
- **Scheduled Sends tab** — moved schedule-send UI to a dedicated tab; added recurring bulk send support
- **Send Later** — date/time scheduling from the email composer via `Weave_Scheduled_Send__c`
- **Template Builder v1** — full wizard-based LWC for admins with dynamic sections, tables, merge fields, recipient rules, header/footer branding, and live preview

---

*EC Weave by Evolving Consulting · [End User Guide](Weave_End_User_Guide.md) · [Deployment Guide](Weave_Deployment_Guide.md)*
