# Weave — Feature Overview

> **No loose threads. No data leaving the building.**
> Weave enables your team to send beautifully personalized emails, generate polished PDFs, collect eSignatures, and automate document workflows — all natively inside Salesforce, with no external tools and no data leaving your org.

---

## The Core Problem Weave Solves

Out of the box, Salesforce email templates are locked to a single object. You can't pull data from related records — no open opportunities, no recent cases, no line items. Weave removes that wall entirely.

**What Weave replaces:** Mailchimp exports, DocuSign subscriptions, and PDF-to-email workflows built on external APIs. Everything runs from the record page, inside Salesforce, governed by your existing sharing rules.

**Who it's for:** Admins configure it once using a visual builder. Sales reps, service agents, and ops teams then send with one click from any record — no training required.

---

## Dynamic Email Templates

Build templates once and let Weave automatically fill them with live Salesforce data — including related records that standard templates can't reach.

### Cross-Object Merge Fields
Standard email templates are locked to a single object. Weave lets you embed data from parent records, related lists, and child records directly into your email — open deals, recent cases, renewal dates, line items, whatever your message needs.

### Visual Template Builder
A step-by-step admin wizard for building email templates — no code, no HTML expertise required. Configure layout, content, and logic from a single interface.

### Dynamic Related Tables
Automatically generate HTML tables populated with related list data — open cases, product line items, upcoming meetings — all rendered live at send time.

### Brand Kits
Define your logo, colors, and standard header/footer HTML once in a Brand Kit. Every template automatically picks it up — no copy-pasting styles across templates.

### Editable Before Send
Optionally let senders personalize the email before it goes out — add a note, adjust details — without breaking the template's structure or design.

### Live Preview
Preview the rendered email — with real data filled in — before hitting send. What you see is exactly what your recipient receives.

### Three Ways to Author Content
Build document content your way: use the rich text editor for point-and-click formatting, paste raw HTML for full design control, or describe what you want and let AI generate the content for you.

---

## PDF & Document Generation

The same merge-field logic that powers your emails also generates polished PDFs — quotes, proposals, reports, renewal summaries — stored directly in Salesforce Files.

### One-Click PDF Generation
Generate a formatted PDF from any record with a single click. The file lands in Salesforce Files on that record — no exports, no email attachments to track down.

### Document Packets
Bundle multiple PDF templates into one delivery packet. Useful for onboarding kits, proposal packages, or any situation where multiple documents go to one recipient.

### Shareable Public Links
Generate a time-limited public link to any document so external parties can view it in a browser — no Salesforce login required. Revoke access at any time.

### Bulk Document Generation
Generate PDFs for an entire list of records at once — renewal notices, account summaries, batch reports — without touching each record individually.

### Auto-Attach to Records
Configure templates to automatically attach generated PDFs to the source record as a Salesforce File — keeping every document in the record it belongs to.

### Page Size & Orientation Control
Set document page size (Letter, A4, or custom dimensions) and orientation (Portrait or Landscape) per template.

---

## eSignature

Route documents for signature natively — no DocuSign subscription, no Acrobat, no data leaving your org. Signers get a branded link; their response writes back directly to Salesforce.

### Multi-Signer Routing
Define multiple signer roles on a document — customer, internal approver, witness — and route each to the right person automatically. Each gets their own branded signing link.

### PIN Verification
Optionally require signers to verify their identity with a PIN before accessing the document. Adds a layer of authentication without requiring a Salesforce login.

### Branded Signing Experience
Signers see your logo, your colors, and your document — not a generic third-party signing portal. The experience feels like yours from start to finish.

### Automatic Write-Back
When a signer completes a form field or submits their signature, the data writes back to the linked Salesforce record automatically — no manual data entry.

### Automated Reminders
Configure automatic reminder emails for outstanding signature requests. Set the interval, define the message, and Weave handles follow-up without manual nudging.

### Status Tracking
Track every signer's status (Pending, Signed, Declined) directly on the Salesforce record. See at a glance where each signature stands without digging into an external system.

---

## Sending & Automation

From one-off emails sent from a record to bulk campaigns triggered by a Flow, Weave handles every sending pattern your team needs.

### Scheduled Sends
Schedule any email or document to go out at a specific date and time — a renewal notice three days before expiry, a check-in a week after close. Set it and forget it.

### Bulk Sending
Select an object and a filter, and Weave sends a personalized copy to every matching record — each email individually rendered with that record's live data. No mail merge spreadsheets.

### Recipient Segments
Define reusable audience segments with filter logic — "All Active Contacts in California," "Contacts with open support cases" — and reuse them across any template or bulk send.

### Flow Integration
Trigger Weave templates from any Salesforce Flow. Stage change, case closed, contract signed — when the event happens in Salesforce, the communication goes out automatically.

### Recurring Sends
Set up templates that run on a cadence — weekly reports, monthly newsletters, quarterly check-ins — without rebuilding the send each time.

### From-Address Control
Send from any org-wide email address configured in Salesforce. Set a default sender per template so every communication comes from the right name and address.

---

## Post-Send Automation & Tracking

After an email goes out, Weave can automatically take follow-on actions in Salesforce — no Flows to build, no process builders to maintain.

### Post-Send Field Updates
Automatically update a field on the source record after an email is sent — stamp a "Last Contacted" date, check a checkbox, set a stage — without building a separate Flow.

### Auto-Create Tasks
Automatically create a follow-up activity on the record after send — assigned to the right person, with a due date and subject pulled from the template's configuration.

### Send History Log
Every email and document sent through Weave is logged to the source record. See who sent what, when, and to whom — a full audit trail without leaving Salesforce.

### Automatic File Attachment Rules
Configure templates to automatically pull and attach Salesforce Files from the source record when sending — no manual file selection every time.

### Merge Field Discovery Tool
A built-in helper that surfaces every available merge field for the template's object — no need to hunt through field API names or guess relationship paths.

---

## Governance & Security

Weave runs entirely inside your Salesforce org. There are no external API calls, no data syncs to a third-party server, and no additional credentials to manage.

### Zero External Callouts
Emails are sent via Salesforce's own email service. PDFs are generated natively. Signatures are collected via Salesforce Sites. No data ever leaves your org to reach a third-party renderer or delivery platform.

### Two-Tier Permission Model
Admins who build templates get full configuration rights. End users who send emails get access to send — and nothing else. No workarounds, no over-permissioning.

### Respects Sharing Rules
Every query Weave runs uses Salesforce's USER_MODE — meaning your existing sharing rules, field-level security, and object permissions are enforced automatically.

### Draft → Active Template Lifecycle
Templates live in Draft until an admin promotes them to Active. Only Active templates appear for end users — keeping work-in-progress off production sending.

### Unlocked Package — No Namespace Lock-In
Weave is delivered as a Salesforce Unlocked Package. Your Salesforce admin controls installation, upgrades, and removal — it integrates into your existing org management process.

### HTML Sanitization
All HTML entered into template components is sanitized before rendering. Rich content looks great and renders safely — protecting your recipients and your org.

---

*Built by Atlaz Consulting · Native Salesforce · No external dependencies*
