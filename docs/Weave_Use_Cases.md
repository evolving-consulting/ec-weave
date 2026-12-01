# Weave — Use Cases by Industry

> Real scenarios, by industry — showing exactly how Weave replaces the manual work your team is doing today.

**Trigger types used below:**
- **Flow-triggered** — fires automatically when a Salesforce record or Flow condition is met
- **On demand** — a user clicks to generate or send from a record
- **Scheduled** — fires at a configured date and time
- **Bulk send** — one operation sends to many records simultaneously

---

## Field Service & Professional Services

Field service teams manage jobs across dozens of records every day. Weave automates the communication that happens around each one — confirmations, completions, invoices — without anyone needing to draft an email or export a document.

### Job Confirmation & Appointment Details
**Trigger:** Flow-triggered

**The situation:** When a Work Order is scheduled, the customer gets an email pulling the technician's name, appointment window, job type, and any parts being brought — all from the Work Order record.

**What Weave does:** Fires automatically when job status changes to Scheduled. No dispatcher writes this. No fields get missed. The customer has everything they need in one email.

---

### Job Completion Sign-Off
**Trigger:** On demand

**The situation:** The technician finishes the job. Before leaving site, they need the customer's signature on a completion report that lists the work performed, parts used, and total time.

**What Weave does:** Generates a branded PDF from the Work Order and sends a signing link to the customer's phone. When signed, the document attaches to the Work Order record automatically.

---

### Invoice Generation & Delivery
**Trigger:** On demand

**The situation:** Invoices are sitting in Salesforce but getting emailed as generic attachments built outside the system — in Word or a PDF tool — then uploaded back manually.

**What Weave does:** Generates a branded invoice PDF directly from the Work Order, including labor, parts, and totals pulled from related line items — then emails it to the billing contact in one click.

---

### Annual Service Reminder
**Trigger:** Scheduled

**The situation:** Equipment installed at customer sites is due for maintenance annually. Someone has to go through the accounts every month and manually remind customers — a task that slips.

**What Weave does:** A scheduled send fires automatically 30 days before each asset's service date, pulling the equipment model, serial number, and location from the asset record. No manual list-building.

---

### Post-Visit Follow-Up
**Trigger:** Flow-triggered

**The situation:** After every completed job, the team wants to send a follow-up with a satisfaction note and a link to book the next service. No one has time to do it manually per job.

**What Weave does:** Triggers automatically when job status changes to Completed. Updates a "Last Serviced" field on the account and creates a follow-up task for the account manager — all without anyone touching it.

---

### Emergency Notice to Affected Customers
**Trigger:** Bulk send

**The situation:** A product recall or service disruption affects a specific subset of customers. Reaching everyone quickly — with the right account-specific details — normally takes hours of mail merge work.

**What Weave does:** Filter by asset type, region, or service tier and send a personalized notice to every matching account in minutes. Each email includes the customer's specific equipment and contact details.

---

## Consulting

Consultants spend significant time generating client-facing documents that live in Salesforce but have to be manually formatted elsewhere. Weave closes that gap so your team delivers faster and more consistently.

### Proposal & Statement of Work
**Trigger:** On demand

**The situation:** Opportunity data — scope, fees, timeline, team — lives in Salesforce. But the actual proposal gets rebuilt from scratch in Word each time, then emailed as an attachment that's hard to track.

**What Weave does:** Generates a formatted PDF proposal directly from the Opportunity, pulling line items, client name, and scope details. Send it with a shareable link or attach it to a branded email — from the record, in one click.

---

### Engagement Letter with eSignature
**Trigger:** On demand

**The situation:** Before work starts, the client needs to sign an engagement letter. The process involves a Word template, manual name and date fills, PDF export, DocuSign, and then uploading the signed copy back to Salesforce.

**What Weave does:** Generates the engagement letter from the Account or Opportunity, routes it for signature, and stores the signed document on the record — with no external tools in the loop.

---

### Weekly Project Status Email
**Trigger:** Scheduled

**The situation:** Clients expect regular project updates. Someone has to compile milestone status, upcoming tasks, and open items from Salesforce every Friday and format them into an email.

**What Weave does:** A weekly email pulls live milestone data, task completion rates, and open risks directly from the project record — sent automatically every Friday with no manual prep.

---

### Client Onboarding Welcome Packet
**Trigger:** Flow-triggered

**The situation:** When a new engagement begins, the client needs an introduction to their team, the project plan, and next steps. Assembling and sending this takes a project coordinator hours the first week.

**What Weave does:** When opportunity stage moves to Closed Won, a document packet fires automatically — a branded welcome email, the signed SOW, and the kickoff agenda, bundled and delivered to the client's primary contact.

---

### Monthly Invoice & Billing Statement
**Trigger:** On demand

**The situation:** Time-and-materials invoices need to be generated from project records, formatted professionally, and emailed to the billing contact — a process repeated every month for every active engagement.

**What Weave does:** Generates a branded invoice PDF from the project record and delivers it to the billing contact in a branded email — consistent every time, with no copy-paste from a spreadsheet.

---

### Renewal & Extension Outreach
**Trigger:** Flow-triggered

**The situation:** Engagement end dates are in Salesforce. But reaching out to renew — with the right terms and the right contact — depends on someone remembering to check the calendar every week.

**What Weave does:** Triggers 60 days before contract end. Sends a personalized renewal email to the economic buyer, creates a follow-up task for the account lead, and updates a "Renewal Outreach Sent" field — automatically.

---

## Legal & Law Firms

Legal teams handle sensitive, document-heavy workflows where accuracy and audit trails matter. Weave generates documents from matter data, routes them for signature, and keeps everything on the record — without data leaving Salesforce.

### New Client Intake & Conflict Check
**Trigger:** Flow-triggered

**The situation:** When a new matter is opened, the client needs to complete an intake form and sign a conflict-of-interest disclosure before work begins. This often involves email chains and manual tracking.

**What Weave does:** Automatically sends a branded intake document with eSignature routing the moment a new matter record is created. The signed form writes back to the record — no inbox management required.

---

### Engagement & Retainer Letter
**Trigger:** On demand

**The situation:** Every new client relationship requires a signed engagement letter that specifies scope, fees, and terms. Generating and routing this involves Word, email, and a separate eSignature platform.

**What Weave does:** Generates the engagement letter from the contact and matter record, routes it for client signature natively in Salesforce, and stores the executed copy on the matter — all without leaving the record.

---

### Deadline & Filing Reminder
**Trigger:** Scheduled

**The situation:** Critical case deadlines sit in Salesforce but clients don't have visibility. Reminding clients requires manually drafting emails — something that slips when attorneys are stretched thin.

**What Weave does:** Sends a branded reminder email to the client 7 and 2 days before each key deadline, pulling the matter name, deadline type, and required actions from the record. Nothing falls through the cracks.

---

### Matter Status Update
**Trigger:** Flow-triggered

**The situation:** Clients regularly ask "where are we?" Attorneys spend time drafting status emails that largely pull information already captured in Salesforce — case stage, recent activity, next steps.

**What Weave does:** When a matter milestone is reached, a status email fires automatically to the client — pulling the current stage, completed steps, and next actions from the matter record. Clients stay informed without anyone drafting an update.

---

### Document Packet for a Matter
**Trigger:** On demand

**The situation:** Closing a matter requires delivering a set of documents to the client — the executed agreement, closing letter, and any court filings — typically compiled and emailed manually.

**What Weave does:** Bundles multiple templates into one document packet and delivers everything to the client in a single branded communication. All documents are auto-attached to the matter record for the firm's records.

---

### Monthly Invoice to All Active Clients
**Trigger:** Bulk send

**The situation:** Billing is a monthly process across dozens or hundreds of active matters. Generating and emailing individual invoices takes significant staff time — and consistency suffers.

**What Weave does:** One bulk action generates and delivers a personalized invoice to every active matter's billing contact. Each invoice pulls that matter's hours, rate, and totals — formatted consistently, delivered in minutes.

---

## Non-Profits

Non-profit teams typically have fewer staff, higher communication volume, and a greater need to make every touchpoint feel personal. Weave helps them do more with what they already have in Salesforce — without additional platforms or manual effort.

### Donation Acknowledgment Letter
**Trigger:** Flow-triggered

**The situation:** Every donation requires a timely, IRS-compliant acknowledgment letter — with the donor's name, donation amount, date, and a statement that no goods or services were exchanged. Volume makes this hard to do personally.

**What Weave does:** Fires immediately when a donation record is created. Generates a personalized letter with the exact gift amount, date, and program designation — stored as a PDF on the donation record and emailed to the donor within minutes.

---

### Year-End Giving Statement
**Trigger:** Bulk send

**The situation:** Every January, donors need a summary of their annual giving for tax purposes. Generating individual statements for hundreds or thousands of donors is a week of manual work for a small team.

**What Weave does:** Generates a personalized PDF giving statement for every donor — pulling their full gift history, total amount, and each transaction date from related donation records — and delivers them all in one bulk run.

---

### Grant Award or Decline Letter
**Trigger:** Flow-triggered

**The situation:** Grant applicants deserve a timely, professional response — whether funded or not. Drafting individual letters with the right program name, award amount, and contact details is tedious and inconsistent.

**What Weave does:** When a grant application record is updated to Awarded or Declined, a personalized letter fires automatically — pulling the organization name, program, award details, and next steps from the record.

---

### Volunteer Onboarding Welcome
**Trigger:** Flow-triggered

**The situation:** New volunteers need orientation materials, a schedule, their assignment details, and program contacts. Pulling this together for each new volunteer is time-consuming for program coordinators.

**What Weave does:** When a volunteer record is marked Active, a welcome document packet goes out automatically — including a personalized welcome email, their schedule pulled from related records, and any forms needing signature.

---

### Donor Impact Report
**Trigger:** Bulk send

**The situation:** Major donors give more when they can see what their gift accomplished. Generic mass emails don't cut it — but personalized impact emails take too long to produce at any scale.

**What Weave does:** Sends each donor a personalized impact email that references their specific giving total, the programs their dollars funded, and outcomes data from the program record. Genuine personalization, at scale.

---

### Lapsed Donor Re-Engagement
**Trigger:** Scheduled

**The situation:** Donors who haven't given in 12+ months are at risk of being lost. Identifying and personally reaching out to them is a job that falls off the priority list when the team is stretched.

**What Weave does:** A scheduled send targets donors whose last gift was over a year ago, pulling their last gift date, the program they supported, and their giving history into a personalized re-engagement email — sent on a cadence with no manual list-building.

---

## Any Business on Salesforce

These are the patterns that show up regardless of what your company does — anywhere you're building communication workflows around Salesforce data.

### Contract Renewal Outreach
**Trigger:** Flow-triggered

**The situation:** Renewal dates are in Salesforce. Getting the right email out to the right person — with the current contract terms, renewal pricing, and account history — before the date passes requires manual calendar watching.

**What Weave does:** Fires 90, 60, and 30 days before contract end. Each email pulls the account name, current terms, and the account owner's contact info so the customer always knows who to call. A task auto-creates for the account team at each touchpoint.

---

### New Customer Welcome
**Trigger:** Flow-triggered

**The situation:** The moment a deal closes is when customers are most excited and most receptive. Most teams intend to send a great welcome experience but end up with a generic template weeks late.

**What Weave does:** When opportunity stage moves to Closed Won, a personalized welcome email goes out within minutes — with the customer's name, their account team contacts, next steps, and any onboarding documents, automatically.

---

### Quote or Pricing Summary
**Trigger:** On demand

**The situation:** Sales reps build quotes in Salesforce but deliver them as manually formatted Word docs or PDFs exported from a spreadsheet — introducing errors and eating time before every proposal sent.

**What Weave does:** Generates a branded pricing PDF from the opportunity and its product line items — consistent formatting, accurate numbers, delivered from the record in one click. No copy-paste, no reformatting.

---

### Support Case Acknowledgment
**Trigger:** Flow-triggered

**The situation:** When a customer submits a support case, they want confirmation it was received — with their case number, what they reported, and when to expect a response. Standard Salesforce templates can't personalize this well.

**What Weave does:** Fires the moment a case is created. The confirmation email includes the customer's case number, their reported issue summary, assigned tier, and expected SLA window — all pulled from the case record.

---

### Targeted Customer Announcement
**Trigger:** Bulk send

**The situation:** Product updates, pricing changes, or policy notices need to reach specific customer segments — not everyone. Exporting lists to an email platform breaks data governance and loses Salesforce context.

**What Weave does:** Filter contacts by account type, region, product, or any Salesforce field and send each one a personalized message in one operation. Everything stays inside Salesforce — no exports, no syncs, no data risk.

---

### Agreement or Policy with eSignature
**Trigger:** On demand

**The situation:** Any contract, NDA, addendum, or policy update that needs a customer signature involves the same manual loop — draft, export, send via a separate tool, follow up, store the signed copy.

**What Weave does:** Generate and route any document for signature directly from Salesforce. When signed, the executed document stores on the record automatically. The whole loop — from generate to signed PDF — happens in Salesforce.

---

*Built by Atlaz Consulting · Native Salesforce · No external dependencies*
