---
title: EC Weave — End User Guide
audience: end-user
description: Learn how to send personalized, data-rich emails directly from Salesforce records.
version: 2.0
last_updated: 2026-11-28
sections:
  - id: getting-started
    label: Getting Started
  - id: sending-emails
    label: Sending Emails
  - id: working-with-results
    label: Working with Results
  - id: changelog
    label: What's New
---

# EC Weave — End User Guide

> **For:** Salesforce end users who send emails using EC Weave  
> **Permission set required:** `Weave_User`

---

## Getting Started

### What is EC Weave?

> [!INFO]
> EC Weave lets you send beautifully formatted, data-rich emails directly from any Salesforce record — without leaving the page.

EC Weave solves a classic Salesforce limitation: standard email templates cannot pull in data from related records (line items, contacts, opportunities linked to an account). EC Weave fills that gap.

| Feature | What it means for you |
|---|---|
| **Dynamic templates** | Emails automatically fill in data from the record you're on and its related records |
| **Quick Action button** | Send emails from any record detail page with a single click |
| **Schedule sends** | Compose now, deliver later — at any date and time you choose |
| **Automatic attachments** | Templates can auto-attach files linked to the record |
| **Email history** | Sends are logged as Activities on the record so your team stays in sync |
| **Document PDFs** | Generate and download PDF documents directly from records |

**When to use EC Weave:**
- Sending a proposal, quote, or order confirmation from an Opportunity or Order record
- Reaching out to a Contact or Lead with a personalized message that includes their account details
- Scheduling a follow-up email to go out at a specific time
- Any time you want to include a table of related records (line items, cases, tasks) in an email

---

### Before You Begin

**You will need:**

1. **The `Weave_User` permission set** assigned to your Salesforce account  
   If you don't see the **Send Weave Email** button on records, ask your Salesforce admin to assign this to you.

2. **At least one Active template** for your object  
   Templates are created by your admin. If the composer opens but shows "No templates available," contact your admin.

3. **The Send Weave Email Quick Action** on your page layout  
   Your admin adds this button to record page layouts. If you don't see it, ask your admin to add it to the objects you use.

> [!SUCCESS]
> **You're all set when:** You can see a **Send Weave Email** button on a record detail page.

---

## Sending Emails

### Send an Email from a Record

> `[End User]` `[5 min]`

**Steps:**

1. **Open the record you want to send from**  
   Navigate to the Opportunity, Contact, Account, or any other object where your admin has set up Weave templates.

2. **Click `Send Weave Email` in the action bar**  
   This button appears in the highlights panel action bar at the top of the record. The Weave composer panel opens.

3. **Choose a template**  
   Select from the list of available templates for this record type. Only Active templates appear. Click a template name to preview it.

4. **Review the preview**  
   The preview shows the fully rendered email with real data from the record. If the template allows editing, you'll see editable subject and body fields.

5. **Confirm recipients**  
   Recipients are pre-populated based on the template configuration. You can add or change addresses in the **To**, **CC**, and **BCC** fields if the template allows it.

6. **Click `Send`**  
   The email is sent immediately. A success banner confirms delivery. If **Store Email History** is enabled on the template, a completed Email activity is logged on the record automatically.

> [!SUCCESS]
> **You are done when:** You see an "Email sent successfully" confirmation and, if history is enabled, an Email activity in the record's Activity Timeline.

**Troubleshooting:**

| Symptom | What to do |
|---|---|
| I don't see the Send Weave Email button | The Quick Action hasn't been added to your page layout. Ask your admin to add "Send Weave Email" to the Mobile & Lightning Actions section of the relevant page layout. |
| The composer opens but shows no templates | No Active templates exist for this object type. Ask your admin to create a template with the matching Parent Object and set its Status to Active. |
| The preview shows blank fields where data should be | The merge fields reference fields that are either empty on this record, or your user doesn't have read access to them. Check the record for missing data, or ask your admin to verify the merge field paths. |

---

### Schedule an Email for Later

> `[End User]` `[5 min]`

> [!INFO]
> Scheduled emails must be at least **5 minutes** in the future. Scheduled emails are delivered by the Weave Scheduler, which an administrator must activate (Weave Builder → Scheduler). Delivery happens at the next scheduler run after the target time (hourly by default, or as often as the frequency the admin chose). If the Scheduler is inactive, the schedule tab shows a warning and emails stay Pending.

**Steps:**

1. Open the Weave composer and prepare your email (follow steps 1–5 of "Send an email from a record").

2. **Click the arrow next to `Send` and choose `Send Later`**  
   The send button has a dropdown arrow. Click the arrow and choose Send Later.

3. **Pick the date and time**  
   Use the date/time picker that appears. Times are in your Salesforce locale's timezone. The minimum is 5 minutes from now.

4. **Click `Schedule`**  
   The send is queued. A confirmation banner shows the scheduled time. The email will be delivered automatically — no further action needed.

> [!SUCCESS]
> **You are done when:** You see an "Email scheduled for [date/time]" confirmation.

**Troubleshooting:**

| Symptom | What to do |
|---|---|
| I don't see a Send Later option | Make sure you're clicking the small dropdown arrow beside the Send button, not the button itself. |
| I need to cancel a scheduled email | Contact your Salesforce admin. They can find the `Weave_Scheduled_Send__c` record and update its Status to Cancelled before the scheduled time. |

---

### Adding Attachments

> `[End User]`

**Two sources of attachments:**

| Source | How it works |
|---|---|
| **Auto-attached by template** | Your admin configured the template to automatically attach specific files. These appear pre-selected and typically cannot be changed. |
| **Files linked to the record** | All files in the Notes & Attachments / Files related list of the record appear as options. Check the boxes to include them. |

**Steps:**

1. Open the Weave composer and choose your template. Scroll down to the **Attachments** section.
2. Review auto-attached files (shown with a checkmark — these are usually mandatory).
3. Check any additional files from the record's file list. File name, type, and size are shown.
4. Send as normal. All checked attachments are included.

> [!WARNING]
> Salesforce limits total attachment size per email to **25 MB**. If your files exceed this, the send will fail. Split the send or reduce the attachment selection.

---

### Managing Recipients

> `[End User]`

Templates are configured by your admin to automatically resolve recipients — for example, pulling the Primary Contact email from an Opportunity. These appear pre-filled when you open the composer.

| Recipient type | What it means |
|---|---|
| **Required** | Pre-populated and cannot be removed |
| **Optional** | Pre-populated but can be unchecked |
| **Manual** | You type the email address yourself |

**Adding a recipient:**

1. Click in the **To**, **CC**, or **BCC** field. An input area opens.
2. Type the email address and press `Enter` or `,` to add it as a tag.
3. Invalid email formats are flagged in red. Duplicate addresses across To/CC/BCC are automatically removed.

> [!INFO]
> Salesforce limits emails to **150 total recipients** (To + CC + BCC combined).

---

## Working with Results

### View Email History

> `[End User]`

**Where to find sent emails:**

1. **Check the record's Activity Timeline**  
   If **Store Email History** was enabled on the template, each send creates a completed Email activity on the record.

2. **Open the activity to see details**  
   Click the activity to expand it. You'll see the recipients (To, CC, BCC) and the plain-text version of the email body.

> [!INFO]
> Not all templates log history — your admin controls this per template. If you don't see an activity after sending, the template may have history logging disabled.

---

### If Something Goes Wrong

> `[End User]`

| Error message | What it means | What to do |
|---|---|---|
| "Template is not active" | The template has been deactivated | Ask your admin to reactivate it |
| "Email recipient count exceeds the Salesforce limit of 150" | Too many recipients | Remove some recipients or ask your admin about bulk send |
| "Sending to more than 10 recipients requires the DCE Bulk Send permission" | Your user lacks the `DCE_Bulk_Send` custom permission | Ask your admin to grant it (included in Weave Builder Access) |
| "You have reached your daily email send limit of 200" | Daily limit hit | Limit resets at midnight in your org's timezone |
| "At least one To recipient is required" | To field is empty | Add at least one valid email address |
| "Invalid email address: [email]" | Bad email format | Check for typos — common issue is a missing dot in the domain |
| "Unable to send email. Please contact your administrator." | Unexpected error | Contact your admin with the time and record you were on |

---

## What's New

For the full release history, see [CHANGELOG.md](../CHANGELOG.md).

### Latest Highlights (2026-11-27)

- **Multi-brand signing site** — the signing page now reflects the brand of the email template used to trigger the request
- **Signature email templates** — per-brand request and reminder email templates with subject, body, logo, and footer overrides
- **Signer Roles & Signing Order** — multi-signer workflows with role-specific tag chips (Sig / Init / Date) in the Template Builder

### 2026-11-26

- **Native e-signature** — PIN-based signing flow; supports `{{@Role:Full}}`, `{{@Role:Initials}}`, `{{@Role:Date}}`, and `{{@Role:Field:Label}}` tags
- **PDF page size variants** — Legal, A3, A5, and Custom (W×H) options added
- **Public link sharing** — PDF outputs shareable via Salesforce ContentDistribution public links
- **Document Packets** — multiple templates merged into a single PDF and sent as one unit
- **Conditional blocks** — `{{#if FieldName}}…{{/if}}` syntax for conditional content in templates

### 2026-11-25

- **Brand AI — Generate with AI** — one-click brand kit generation from a URL or description
- **AI Prompt Builder** — guided 4-step wizard for generating template content via ChatGPT, Claude, etc.

### Earlier Releases

- **Canvas Designer** — drag-and-drop and HTML mode for Document-type templates
- **Recipient Segments** — reusable recipient groups configurable by admins
- **Scheduled Sends tab** — recurring bulk send support with output type selection (Email / PDF / Email+PDF)
- **Send Later** — date/time scheduling from the email composer

---

*EC Weave by Evolving Consulting · [Admin Guide](Weave_Admin_Guide.md) · [Deployment Guide](Weave_Deployment_Guide.md)*
