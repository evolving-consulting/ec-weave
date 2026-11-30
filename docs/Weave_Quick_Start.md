---
title: EC Weave — Quick Start
audience: all
description: 5 steps to your first Weave email.
version: 2.0
last_updated: 2026-11-28
---

# EC Weave — Quick Start

> **5 steps to your first Weave email**

---

## Step 1: Assign Permissions

| Role | Permission Set |
|---|---|
| Template builder / admin | `Weave_Builder_Access` |
| Email sender (end user) | `Weave_User` |

Go to: **Setup → Users → [User] → Permission Set Assignments**

---

## Step 2: Create a Brand Kit

1. Open the **EC Weave** app → **Brands** tab → **New Brand**
2. Set a **Display Name**, **Logo URL**, and **Primary Color** (hex)
3. Set the **Org-Wide Email Address** (must be verified in Setup → Email → Organization-Wide Addresses)
4. Save

> **Brand AI shortcut:** Click **Generate with AI** to auto-generate colors, header/footer HTML, and logo suggestions from your website URL.

---

## Step 3: Create Your First Template

1. Open the **EC Weave** app → **Templates** tab → **New Template**
2. Set:
   - **Parent Object API Name** — the Salesforce object this template runs on (e.g., `Opportunity`, `Contact`)
   - **Subject Template** — e.g., `Proposal for {{Parent.Name}}`
   - **Brand** — select the brand you created in Step 2
3. Click **Save & Continue**
4. Add a **Body** component with your HTML content
5. Use `{{Parent.FirstName}}` for personalization
6. Click **Preview** with a real Record ID to verify rendering
7. Set **Status** to **Active**

---

## Step 4: Add the Button to a Page Layout

1. Go to **Setup → Object Manager → [Object] → Page Layouts**
2. Open the layout your users are on
3. Find **Mobile & Lightning Actions** section
4. Drag **Weave Email** from the palette into the section
5. Click **Save**

> For objects other than Opportunity/Account/Contact/Lead/Case, you first need to deploy a Quick Action file. See [Admin Guide — Add Quick Action to Page Layouts](Weave_Admin_Guide.md#add-quick-action-to-page-layouts).

---

## Step 5: Send Your First Email

1. Open a record of the target object (e.g., an Opportunity)
2. Click **Send Weave Email** in the action bar
3. Select your Active template
4. Click **Preview** → **Send**

---

## Most Common Tasks

| Task | Where to Find It |
|---|---|
| Create / edit template | Weave app → Templates tab |
| Activate a template | Template record → Status = Active |
| Send email | Record → Send Weave Email action |
| Schedule a send | Email Composer → dropdown arrow on Send → Send Later |
| Create recipient segment | Weave app → Recipient Segments tab |
| View send history | Record → Activity Timeline |
| Bulk / scheduled send | Template Builder → Scheduled Sends tab |
| Generate PDF | Flow Action: Generate PDF (category: Dynamic Communication Engine) |
| Use in a Flow | Flow Action: Send Weave Email |
| Brand AI | Brands tab → New Brand → Generate with AI |
| AI content generator | Template Builder → component → Generate with AI |
| E-signature setup | Template Builder → Signer tab + Signature Settings |

---

## Merge Field Quick Reference

| Syntax | Resolves To |
|---|---|
| `{{Parent.Name}}` | Parent record field |
| `{{Parent.Account.Name}}` | Related field via lookup |
| `{{Parent.Owner.Email}}` | Record owner field |
| `{{QueryName.FieldApiName}}` | Related table row field |
| `{{#if FieldName}}…{{/if}}` | Conditional block |
| `{{@RoleName:Full}}` | E-signature field |

---

## Troubleshooting

| Symptom | Resolution |
|---|---|
| "No templates available" in the composer | No Active template for this object type — create and activate one |
| Button not visible on the record | Quick Action not on the page layout, or user lacks `Weave_User` permission set |
| Preview shows blank merge fields | Record field is empty, merge tag path is wrong, or FLS restricts access |
| Send fails with "From address error" | Org-Wide Email Address on the Brand is not verified in Salesforce Setup |
| Scheduled send didn't fire | Check Setup → Apex Jobs for `WeaveScheduledEmailJob`; re-schedule if missing |

---

*EC Weave by Evolving Consulting · [End User Guide](Weave_End_User_Guide.md) · [Admin Guide](Weave_Admin_Guide.md) · [Deployment Guide](Weave_Deployment_Guide.md)*
