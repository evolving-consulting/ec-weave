---
title: EC Weave — Production Deployment Guide
audience: admin
description: Pre-flight checklist, deployment steps, rollback procedures, and post-deployment validation for EC Weave.
version: 2.0
last_updated: 2026-11-28
---

# EC Weave — Production Deployment Guide

> **For:** Salesforce administrators deploying EC Weave to production  
> **Package ID:** `0HoOK00000007Sv0AI`  
> **API Version:** 66.0

---

## Pre-Flight Checklist

Before deploying to production, verify every item below in your **full sandbox**:

### Org Configuration
- [ ] Email deliverability set to **All Email** in production
- [ ] Org-Wide Email Address configured and verified for Weave sends
- [ ] Remote Site Setting for any external resources added
- [ ] Salesforce Sites configured for the WeaveUnsubscribe and WeaveSignature VF pages (if using e-signature)

### Permissions
- [ ] `Weave_Builder_Access` permission set assigned to all admins
- [ ] `Weave_User` permission set assigned to all end users
- [ ] Custom permission `Weave_Manage_Templates` verified on `Weave_Builder_Access`

### Data
- [ ] At least one `Weave_Brand__c` record created with valid Org-Wide Email Address
- [ ] At least one `Weave_Template_Config__c` with Status = Active
- [ ] Template tested against a real record via Preview + Send Test Email

---

## Deployment Strategy

Deploy components in this order. Each step depends on the previous.

### Step 1: Deploy All Source

```bash
# Deploy the full package source to default org
sf project deploy start

# Or deploy to a specific org
sf project deploy start --target-org <org-alias>
```

**Post-deploy validation:**
- Confirm custom objects visible in Setup > Object Manager (look for `Weave_` prefix objects)
- Run all Apex tests: `sf apex run test --test-level RunLocalTests --result-format human --wait 10`
- Verify all tests pass (100% coverage target)

---

### Step 2: Assign Permission Sets

```bash
# Use the permission set assignment skill, or assign manually in Setup
sf project deploy start --source-dir force-app/main/default/permissionsets
```

Or assign via Setup → Users for each user.

---

### Step 3: Configure the Weave App

1. Open the **EC Weave** app in Salesforce.
2. Create at least one Brand record (Brands tab → New Brand).
3. Create at least one template (Templates tab → New Template).
4. Add the **Weave Email** Quick Action to relevant page layouts.

---

### Step 4: Configure E-Signature (if using)

1. Set up a Salesforce Site for the Visualforce signing page.
2. Open **Weave Builder → Signature Settings**:
   - Set the **Site URL** to your Visualforce site URL
   - Set **Link Expiry**, **Reminders** toggle, and reminder interval
3. Configure per-brand signature email templates.

---

### Step 5: Configure Scheduled Jobs (if using bulk sends)

Run in Anonymous Apex to verify no existing Weave scheduled jobs are stuck:

```apex
for (CronTrigger ct : [SELECT Id, CronJobDetail.Name, State FROM CronTrigger WHERE CronJobDetail.Name LIKE 'Weave%']) {
    System.debug(ct.CronJobDetail.Name + ' — ' + ct.State);
}
```

Bulk send scheduled jobs are created automatically when admins set up Scheduled Sends in the UI. No manual scheduling needed.

---

## Post-Deployment Validation

Complete within 48 hours of production deployment:

- [ ] Send 5 test emails to internal addresses — confirm delivery
- [ ] Check `Weave_Send_Log__c` — all records show `Status = Sent`
- [ ] Open a record of each object type with templates — confirm **Weave Email** button appears
- [ ] Verify template preview works with a real record
- [ ] If using bulk sends: create a test Scheduled Send with a narrow filter — confirm it fires and logs correctly
- [ ] If using e-signature: send a test signature request — confirm signing page loads with correct branding
- [ ] If using PDF generation: trigger the Flow and confirm PDF appears in the record's Files

---

## Rollback Procedure

If a critical issue is found in production:

### Option A: Deactivate templates (non-destructive, fastest)

```apex
List<Weave_Template_Config__c> templates = [
    SELECT Id, Status__c FROM Weave_Template_Config__c
    WHERE Status__c = 'Active'
];
for (Weave_Template_Config__c t : templates) {
    t.Status__c = 'Draft';
}
update templates;
```

This hides all templates from end users immediately without touching metadata.

### Option B: Remove Quick Action from page layouts

1. Go to **Setup → Object Manager → [Object] → Page Layouts**
2. Remove the **Weave Email** action from Mobile & Lightning Actions
3. Save

This prevents end users from accessing the composer without removing the package.

### Option C: Full package removal

> **Warning:** This destroys all Weave data. Back up all `Weave_*` records first.

1. Cancel all pending `Weave_Scheduled_Send__c` records (update `Status__c = 'Cancelled'`)
2. Remove all EC Weave Quick Actions from page layouts
3. Remove the EC Weave app from user profiles/permission sets
4. Uninstall the package via **Setup → Installed Packages**

---

## Troubleshooting

| Symptom | Root Cause | Resolution |
|---|---|---|
| "From address not allowed" on send | Org-Wide Email Address not verified | Go to Setup → Email → Organization-Wide Addresses and verify the address |
| Template not visible in composer | Template Status is Draft | Set Status to Active on the template record |
| "No templates found" for an object | Template Parent Object doesn't match record's object | Check `Parent_Object_API_Name__c` on the template matches the record's SObject API name |
| Send log shows failed sends | Recipient email field is blank | Check the recipient rule field path on the template; verify the record has the email field populated |
| PDF not attaching to record | ContentDocumentLink creation failed | Verify the running user has Create access on ContentDocumentLink via their permission set |
| Signing page shows wrong brand | Brand token not in link | Ensure the template has a Brand assigned; `WeaveSignatureService` encodes the brand ID into the signing token |
| Scheduled send didn't fire | Scheduled job didn't get created | Delete the `Weave_Scheduled_Send__c` record and recreate the scheduled send in the UI |
| Scheduled send fired but sent 0 emails | Filter clause matched 0 records | Test the filter SOQL in Developer Console before saving the scheduled send |
| E-signature email not delivered | Email deliverability set to System Only | Set to All Email in production org settings |

---

## Common Deployment Commands Reference

```bash
# Deploy all source
sf project deploy start

# Deploy specific component
sf project deploy start --source-dir force-app/main/default/classes/WeaveEmailSendService.cls

# Run all Apex tests
sf apex run test --test-level RunLocalTests --result-format human --wait 10

# Run specific test class
sf apex run test --class-names WeaveTemplateBuilderServiceTest --result-format human --wait 10

# Execute anonymous Apex
sf apex run --file scripts/apex/hello.apex

# Open default org
sf org open

# Check deployment status
sf project deploy report

# Retrieve metadata from org to local
sf project retrieve start --source-dir force-app
```

---

## Org Settings Reference

| Setting | Location | Required Value |
|---|---|---|
| Email Deliverability | Setup → Deliverability | All Email |
| Org-Wide Email Address | Setup → Email → Organization-Wide Addresses | Verified address matching Brand |
| Apex Jobs | Setup → Apex Jobs | No stuck Weave jobs |
| Sites | Setup → Sites | Active site for signature VF page (if using e-signature) |

---

*EC Weave by Evolving Consulting · [Admin Guide](Weave_Admin_Guide.md) · [Quick Start](Weave_Quick_Start.md)*
