/** Proves every write/action entry point is blocked when the license is not usable, and reads stay open. */
@IsTest
@SuppressWarnings('PMD.ApexDoc,PMD.ApexUnitTestClassShouldHaveAsserts,PMD.CyclomaticComplexity,PMD.NcssMethodCount')
private class WeaveLicenseEnforcementTest {

    @TestSetup
    static void makeData() {
        WeaveTestHelper.insertTestUser();
    }

    private static void seed(String status, Integer hoursSinceCheck) {
        WeaveLicenseService.configOverride = new Weave_License_Config__mdt(
            Enforcement_Enabled__c = true, Grace_Hours__c = 72);
        insert new Weave_License_State__c(
            Status__c = status,
            Last_Checked__c = Datetime.now().addHours(-hoursSinceCheck),
            First_Seen__c = Datetime.now().addDays(-30));
    }

    /** One probe per guarded entry point; every call passes nulls/blank args because the gate runs first. */
    private class Probe implements Callable {
        public Object call(String action, Map<String, Object> args) {
            switch on action {
                when 'builder.saveTemplate' { WeaveTemplateBuilderController.saveTemplate('{}'); }
                when 'builder.deleteTemplate' { WeaveTemplateBuilderController.deleteTemplate(null); }
                when 'builder.cloneTemplate' { WeaveTemplateBuilderController.cloneTemplate(null, 'n', 'n', 'Email'); }
                when 'builder.createPublicImageLink' { WeaveTemplateBuilderController.createPublicImageLink(null); }
                when 'builder.deleteTemplateFile' { WeaveTemplateBuilderController.deleteTemplateFile(null); }
                when 'builder.saveBrand' { WeaveTemplateBuilderController.saveBrand('{}'); }
                when 'builder.deleteBrand' { WeaveTemplateBuilderController.deleteBrand(null); }
                when 'builder.createBrandPublicImageLink' { WeaveTemplateBuilderController.createBrandPublicImageLink(null, null); }
                when 'builder.deleteBrandFile' { WeaveTemplateBuilderController.deleteBrandFile(null); }
                when 'builder.sendTestEmail' { WeaveTemplateBuilderController.sendTestEmail(null, null); }
                when 'builder.createScheduledSend' { WeaveTemplateBuilderController.createScheduledSend(null, null, null, null, null, null); }
                when 'builder.cancelScheduledSend' { WeaveTemplateBuilderController.cancelScheduledSend(null); }
                when 'builder.sendScheduledSendNow' { WeaveTemplateBuilderController.sendScheduledSendNow(null); }
                when 'builder.createBulkSend' { WeaveTemplateBuilderController.createBulkSend('{}'); }
                when 'builder.activateScheduler' { WeaveTemplateBuilderController.activateScheduler('Daily'); }
                when 'builder.deactivateScheduler' { WeaveTemplateBuilderController.deactivateScheduler(); }
                when 'segment.save' { WeaveRecipientSegmentController.saveSegment(null); }
                when 'segment.delete' { WeaveRecipientSegmentController.deleteSegment(null); }
                when 'packet.save' { WeavePacketController.savePacket('{}'); }
                when 'packet.delete' { WeavePacketController.deletePacket(null); }
                when 'packet.generate' { WeavePacketController.generatePacket(null, null); }
                when 'pdf.generate' { WeavePdfController.generatePdf(null, null); }
                when 'pdf.preview' { WeavePdfController.previewPdfFromHtml('<p>x</p>', 't'); }
                when 'pdf.combined' { WeavePdfController.generateCombinedPdf(new List<Id>{ UserInfo.getUserId() }, new List<Id>{ UserInfo.getUserId() }, 't'); }
                when 'pdf.createPublicLink' { WeavePdfController.createPublicLink(null, 1); }
                when 'pdf.revokePublicLink' { WeavePdfController.revokePublicLink(null); }
                when 'sig.create' { WeaveSignatureAuraController.createSignatureRequest(null, null, null, null, null, '[]'); }
                when 'sig.cancel' { WeaveSignatureAuraController.cancelSignatureRequest(null, null); }
                when 'sig.upsertField' { WeaveSignatureAuraController.upsertSignerFormField('{}'); }
                when 'sig.deleteField' { WeaveSignatureAuraController.deleteSignerFormField(null); }
                when 'email.send' { WeaveEmailTemplateController.sendEmail(new GenericEmailSendRequest()); }
                when 'email.schedule' { WeaveEmailTemplateController.scheduleEmail(new GenericEmailSendRequest(), 1L); }
                when 'email.scheduleRecurring' { WeaveEmailTemplateController.scheduleRecurringEmail(new GenericEmailSendRequest(), '{}'); }
                when 'flow.cancelSignature' { WeaveCancelSignatureAction.cancelRequest(new List<WeaveCancelSignatureAction.ActionRequest>()); }
                when else { throw new IllegalArgumentException('Unknown probe ' + action); }
            }
            return null;
        }
    }

    private static final List<String> ACTIONS = new List<String>{
        'builder.saveTemplate', 'builder.deleteTemplate', 'builder.cloneTemplate', 'builder.createPublicImageLink',
        'builder.deleteTemplateFile', 'builder.saveBrand', 'builder.deleteBrand', 'builder.createBrandPublicImageLink',
        'builder.deleteBrandFile', 'builder.sendTestEmail', 'builder.createScheduledSend', 'builder.cancelScheduledSend',
        'builder.sendScheduledSendNow', 'builder.createBulkSend', 'builder.activateScheduler', 'builder.deactivateScheduler',
        'segment.save', 'segment.delete', 'packet.save', 'packet.delete', 'packet.generate',
        'pdf.generate', 'pdf.preview', 'pdf.combined', 'pdf.createPublicLink', 'pdf.revokePublicLink',
        'sig.create', 'sig.cancel', 'sig.upsertField', 'sig.deleteField',
        'email.send', 'email.schedule', 'email.scheduleRecurring', 'flow.cancelSignature'
    };

    private static void assertEverythingBlocked() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        System.runAs(u) {
            for (String action : ACTIONS) {
                Exception caught;
                try {
                    new Probe().call(action, null);
                } catch (Exception e) {
                    caught = e;
                }
                Assert.isNotNull(caught, action + ' must be blocked');
                Assert.isTrue(String.valueOf(caught.getMessage()).contains('read-only'),
                    action + ' threw the wrong error: ' + caught.getMessage());
            }
        }
    }

    @IsTest static void expiredBlocksEveryWriteEntryPoint() { seed('Expired', 1); assertEverythingBlocked(); }
    @IsTest static void revokedBlocksEveryWriteEntryPoint() { seed('Revoked', 1); assertEverythingBlocked(); }
    @IsTest static void unverifiedBlocksEveryWriteEntryPoint() { seed('Active', 100); assertEverythingBlocked(); }

    @IsTest
    static void flowActionsReturnTheLicenseMessageInsteadOfWorking() {
        seed('Expired', 1);
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            WeaveGeneratePacketAction.ActionRequest pr = new WeaveGeneratePacketAction.ActionRequest();
            List<WeaveGeneratePacketAction.ActionResult> packets = WeaveGeneratePacketAction.generatePacket(
                new List<WeaveGeneratePacketAction.ActionRequest>{ pr });
            Assert.isTrue(packets[0].errorMessage.contains('read-only'), packets[0].errorMessage);

            WeaveCreatePublicLinkAction.ActionRequest lr = new WeaveCreatePublicLinkAction.ActionRequest();
            List<WeaveCreatePublicLinkAction.ActionResult> links = WeaveCreatePublicLinkAction.createPublicLink(
                new List<WeaveCreatePublicLinkAction.ActionRequest>{ lr });
            Assert.isTrue(links[0].errorMessage.contains('read-only'), links[0].errorMessage);

            WeaveScheduleBulkDocumentAction.ActionRequest br = new WeaveScheduleBulkDocumentAction.ActionRequest();
            List<WeaveScheduleBulkDocumentAction.ActionResult> bulks = WeaveScheduleBulkDocumentAction.scheduleBulkSend(
                new List<WeaveScheduleBulkDocumentAction.ActionRequest>{ br });
            Assert.isTrue(bulks[0].errorMessage.contains('read-only'), bulks[0].errorMessage);

            WeaveSendEmailAction.SendRequest er = new WeaveSendEmailAction.SendRequest();
            List<WeaveSendEmailAction.SendResult> emails = WeaveSendEmailAction.sendEmail(
                new List<WeaveSendEmailAction.SendRequest>{ er });
            Assert.isFalse(emails[0].success);
            Assert.isTrue(String.valueOf(emails[0].errorMessage).contains('read-only'), emails[0].errorMessage);

            WeaveGeneratePdfAction.GeneratePdfRequest gr = new WeaveGeneratePdfAction.GeneratePdfRequest();
            List<WeaveGeneratePdfAction.GeneratePdfResult> pdfs = WeaveGeneratePdfAction.generatePdf(
                new List<WeaveGeneratePdfAction.GeneratePdfRequest>{ gr });
            Assert.isFalse(pdfs[0].success);
            Assert.isTrue(String.valueOf(pdfs[0].errorMessage).contains('read-only'), pdfs[0].errorMessage);
        }
    }

    @IsTest
    static void signersCannotSignOrDeclineWhenBlocked() {
        seed('Revoked', 1);
        Assert.isTrue(WeaveSignatureController.submitSignatures('', '', '').startsWith('Error:'));
        Assert.isTrue(WeaveSignatureController.submitSignatures('', '', '').contains('read-only'));
        Assert.isTrue(WeaveSignatureController.declineRequest('', 'x').contains('read-only'));
    }

    @IsTest
    static void readsStayOpenWhenBlocked() {
        seed('Expired', 1);
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        System.runAs(u) {
            // None of these may throw a license error.
            WeaveTemplateBuilderController.getTemplates();
            WeaveTemplateBuilderController.getBrands();
            WeaveEmailTemplateController.getAvailableTemplates('Contact');
            Assert.isTrue(WeaveLicenseGate.isAllowed('READ'));
        }
    }

    @IsTest
    static void licensedOrgIsNotBlockedAnywhere() {
        seed('Active', 1);
        Assert.isTrue(WeaveLicenseGate.isAllowed('WRITE'));
        Assert.isTrue(WeaveLicenseGate.isAllowed('PDF'));
        WeaveLicenseGate.assertAllowedForUI('BULK');
    }
}
