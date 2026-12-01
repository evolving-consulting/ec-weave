@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexDoc,PMD.CyclomaticComplexity,PMD.ExcessivePublicCount')
@IsTest
private class WeavePdfCoverageTest {

    @TestSetup
    static void makeData() {
        User u = WeaveTestHelper.insertTestUser();
        System.runAs(u) {
            List<Weave_Template_Config__c> templates = new List<Weave_Template_Config__c>();
            for (String size : new List<String>{ 'Letter', 'Legal', 'A4', 'A3', 'A5', 'Custom' }) {
                templates.add(new Weave_Template_Config__c(
                    Name = 'Size ' + size, Status__c = 'Active',
                    Parent_Object_API_Name__c = 'Contact', Subject_Template__c = 'Subj ' + size,
                    Pdf_Page_Size__c = size,
                    Pdf_Page_Width_In__c = size == 'Custom' ? 5.0 : null,
                    Pdf_Page_Height_In__c = size == 'Custom' ? 7.0 : null
                ));
            }
            templates.add(new Weave_Template_Config__c(
                Name = 'Landscape A4', Status__c = 'Active',
                Parent_Object_API_Name__c = 'Contact', Subject_Template__c = 'Subj Land',
                Pdf_Page_Size__c = 'A4', Canvas_Orientation__c = 'Landscape'
            ));
            templates.add(new Weave_Template_Config__c(
                Name = 'Document Type', Status__c = 'Active',
                Parent_Object_API_Name__c = 'Contact', Subject_Template__c = 'Subj Doc',
                Template_Output_Type__c = 'Document'
            ));
            insert templates;

            Contact boss = new Contact(FirstName = 'Big', LastName = 'Boss', Email = 'boss@example.com');
            insert boss;
            insert new Contact(FirstName = 'Pdf', LastName = 'Cover', Email = 'cover@example.com', ReportsToId = boss.Id);
        }
    }

    private static Weave_Template_Config__c tpl(String name) {
        return [SELECT Id FROM Weave_Template_Config__c WHERE Name = :name LIMIT 1];
    }

    private static Contact child() {
        return [SELECT Id, ReportsToId FROM Contact WHERE LastName = 'Cover' LIMIT 1];
    }

    // ── WeavePdfService.generatePdf ──────────────────────────────────────────

    @IsTest
    static void generatePdf_allPageSizes_createContentVersions() {
        User u = WeaveTestHelper.getTestUser();
        Contact c = child();
        Set<Id> docIds = new Set<Id>();
        System.runAs(u) {
            Test.startTest();
            for (String name : new List<String>{ 'Size Letter', 'Size Legal', 'Size A4', 'Size A3', 'Size A5', 'Size Custom', 'Landscape A4', 'Document Type' }) {
                ContentVersion cv = WeavePdfService.generatePdf(tpl(name).Id, c.Id);
                System.assertNotEquals(null, cv.ContentDocumentId, 'Document id for ' + name);
                docIds.add(cv.ContentDocumentId);
            }
            Test.stopTest();
        }
        System.assertEquals(8, docIds.size(), 'One distinct document per template');
    }

    @IsTest
    static void generatePdf_nullTemplate_throws() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            try {
                WeavePdfService.generatePdf(null, child().Id);
                System.assert(false, 'Expected exception');
            } catch (AuraHandledException e) {
                System.assertNotEquals(null, e, 'AuraHandledException expected');
            }
        }
    }

    @IsTest
    static void generatePdf_nullRecord_throws() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            try {
                WeavePdfService.generatePdf(tpl('Size A4').Id, null);
                System.assert(false, 'Expected exception');
            } catch (AuraHandledException e) {
                System.assertNotEquals(null, e, 'AuraHandledException expected');
            }
        }
    }

    // ── previewPdf ───────────────────────────────────────────────────────────

    @IsTest
    static void previewPdf_withBgcolorHtml_createsPreviewVersion() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            Test.startTest();
            ContentVersion cv = WeavePdfService.previewPdf('<table><tr bgcolor="#112233"><td>x</td></tr></table>', '');
            Test.stopTest();
            ContentVersion saved = [SELECT Title, PathOnClient FROM ContentVersion WHERE Id = :cv.Id];
            System.assertEquals('[PREVIEW] Preview', saved.Title);
            System.assertEquals('Preview_preview.pdf', saved.PathOnClient);
        }
    }

    @IsTest
    static void previewPdf_longSpecialTitle_sanitized() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            String longTitle = '!!!'.repeat(120);
            ContentVersion cv = WeavePdfService.previewPdf('<p>hi</p>', longTitle);
            ContentVersion saved = [SELECT Title, PathOnClient FROM ContentVersion WHERE Id = :cv.Id];
            System.assert(saved.Title.length() <= 211, 'Title truncated');
            System.assertEquals('document_preview.pdf', saved.PathOnClient);
        }
    }

    @IsTest
    static void previewPdf_blankHtml_throws() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            try {
                WeavePdfService.previewPdf('  ', 'T');
                System.assert(false, 'Expected exception');
            } catch (AuraHandledException e) {
                System.assertNotEquals(null, e, 'AuraHandledException expected');
            }
        }
    }

    // ── generateCombinedPdf ──────────────────────────────────────────────────

    @IsTest
    static void generateCombinedPdf_blankTitle_usesDefault() {
        User u = WeaveTestHelper.getTestUser();
        Contact c = child();
        System.runAs(u) {
            ContentVersion cv = WeavePdfService.generateCombinedPdf(
                new List<Id>{ tpl('Size A4').Id, tpl('Document Type').Id }, new List<Id>{ c.Id, c.Id }, null);
            System.assertEquals('Combined Document', [SELECT Title FROM ContentVersion WHERE Id = :cv.Id].Title);
        }
    }

    @IsTest
    static void generateCombinedPdf_emptyTemplates_throws() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            try {
                WeavePdfService.generateCombinedPdf(new List<Id>(), new List<Id>(), 'T');
                System.assert(false, 'Expected exception');
            } catch (AuraHandledException e) {
                System.assertNotEquals(null, e, 'AuraHandledException expected');
            }
        }
    }

    // ── generatePacketPdf ────────────────────────────────────────────────────

    private static Weave_Document_Packet__c makePacket(String titleTemplate) {
        Weave_Document_Packet__c p = new Weave_Document_Packet__c(Name = 'Pkt', Title_Template__c = titleTemplate);
        insert p;
        return p;
    }

    @IsTest
    static void generatePacketPdf_allRecordSources_buildsSinglePdf() {
        User u = WeaveTestHelper.getTestUser();
        Contact c = child();
        System.runAs(u) {
            Weave_Document_Packet__c p = makePacket('Packet for {{LastName}}');
            Id t1 = tpl('Size A4').Id;
            insert new List<Weave_Packet_Item__c>{
                new Weave_Packet_Item__c(Weave_Document_Packet__c = p.Id, Template__c = t1, Display_Order__c = 1, Record_Source__c = 'Source Record'),
                new Weave_Packet_Item__c(Weave_Document_Packet__c = p.Id, Template__c = t1, Display_Order__c = 2, Record_Source__c = 'Static Record', Static_Record_Id__c = c.ReportsToId),
                new Weave_Packet_Item__c(Weave_Document_Packet__c = p.Id, Template__c = t1, Display_Order__c = 3, Record_Source__c = 'Parent Lookup Field', Parent_Lookup_Field__c = 'ReportsToId'),
                new Weave_Packet_Item__c(Weave_Document_Packet__c = p.Id, Template__c = tpl('Document Type').Id, Display_Order__c = 4, Record_Source__c = 'Source Record')
            };
            Test.startTest();
            ContentVersion cv = WeavePdfService.generatePacketPdf(p.Id, c.Id);
            Test.stopTest();
            System.assertEquals('Packet for Cover', [SELECT Title FROM ContentVersion WHERE Id = :cv.Id].Title, 'Merge tag in title resolved');
        }
    }

    @IsTest
    static void generatePacketPdf_noTitleTemplate_usesPacketName() {
        User u = WeaveTestHelper.getTestUser();
        Contact c = child();
        System.runAs(u) {
            Weave_Document_Packet__c p = makePacket(null);
            insert new Weave_Packet_Item__c(Weave_Document_Packet__c = p.Id, Template__c = tpl('Size A4').Id, Display_Order__c = 1);
            ContentVersion cv = WeavePdfService.generatePacketPdf(p.Id, c.Id);
            System.assertEquals('Pkt', [SELECT Title FROM ContentVersion WHERE Id = :cv.Id].Title);
        }
    }

    @IsTest
    static void generatePacketPdf_noRenderableItems_throws() {
        User u = WeaveTestHelper.getTestUser();
        Contact c = child();
        System.runAs(u) {
            Weave_Document_Packet__c p = makePacket('T');
            // Static source with blank id resolves to null and is skipped
            insert new Weave_Packet_Item__c(Weave_Document_Packet__c = p.Id, Template__c = tpl('Size A4').Id, Record_Source__c = 'Static Record');
            try {
                WeavePdfService.generatePacketPdf(p.Id, c.Id);
                System.assert(false, 'Expected exception');
            } catch (AuraHandledException e) {
                System.assertNotEquals(null, e, 'AuraHandledException expected');
            }
        }
    }

    @IsTest
    static void generatePacketPdf_lookupFieldBlank_skipsItem() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            Contact orphan = new Contact(LastName = 'Orphan');
            insert orphan;
            Weave_Document_Packet__c p = makePacket('T');
            insert new Weave_Packet_Item__c(Weave_Document_Packet__c = p.Id, Template__c = tpl('Size A4').Id,
                Record_Source__c = 'Parent Lookup Field', Parent_Lookup_Field__c = 'ReportsToId');
            try {
                WeavePdfService.generatePacketPdf(p.Id, orphan.Id);
                System.assert(false, 'Expected exception');
            } catch (AuraHandledException e) {
                System.assertNotEquals(null, e, 'AuraHandledException expected');
            }
        }
    }

    @IsTest
    static void generatePacketPdf_validation_throws() {
        User u = WeaveTestHelper.getTestUser();
        Contact c = child();
        System.runAs(u) {
            Weave_Document_Packet__c p = makePacket('T');
            Map<String, List<Id>> bad = new Map<String, List<Id>>{
                'Packet Id is required.' => new List<Id>{ null, c.Id },
                'Source Record Id is required.' => new List<Id>{ p.Id, null }
            };
            for (String msg : bad.keySet()) {
                try {
                    WeavePdfService.generatePacketPdf(bad.get(msg)[0], bad.get(msg)[1]);
                    System.assert(false, 'Expected ' + msg);
                } catch (AuraHandledException e) {
                    System.assertNotEquals(null, e, 'AuraHandledException expected');
                }
            }
            delete p;
            try {
                WeavePdfService.generatePacketPdf(p.Id, c.Id);
                System.assert(false, 'Expected not found');
            } catch (AuraHandledException e) {
                System.assertNotEquals(null, e, 'AuraHandledException expected');
            }
        }
    }

    // ── WeavePdfController ───────────────────────────────────────────────────

    @IsTest
    static void controller_previewPdfFromHtml_returnsDocumentId() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            String docId = WeavePdfController.previewPdfFromHtml('<p>Hello</p>', 'Ctl');
            System.assertNotEquals(null, docId);
        }
    }

    @IsTest
    static void controller_previewPdfFromHtml_blank_rethrowsAuraHandled() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            try {
                WeavePdfController.previewPdfFromHtml('', 'Ctl');
                System.assert(false, 'Expected exception');
            } catch (AuraHandledException e) {
                System.assertNotEquals(null, e);
            }
        }
    }

    @IsTest
    static void controller_generatePdf_unexpectedError_wrapsMessage() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            try {
                // Valid ids that do not resolve to a template trigger a non-Aura exception in the renderer
                WeavePdfController.generatePdf(child().Id, child().Id);
                System.assert(false, 'Expected exception');
            } catch (AuraHandledException e) {
                System.assertNotEquals(null, e);
            }
        }
    }

    @IsTest
    static void controller_publicLink_createAndRevoke() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            String docId = WeavePdfController.previewPdfFromHtml('<p>Share</p>', 'Share');
            WeaveContentSharingService.PublicLinkResult res = WeavePdfController.createPublicLink(docId, 7);
            System.assertNotEquals(null, res.distributionId, 'Distribution created');
            System.assertNotEquals(null, res.expiryDate, 'Expiry set when days > 0');
            WeavePdfController.revokePublicLink(res.distributionId);
            System.assertEquals(0, [SELECT COUNT() FROM ContentDistribution WHERE Id = :res.distributionId]);
        }
    }

    @IsTest
    static void controller_publicLink_noExpiry() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            String docId = WeavePdfController.previewPdfFromHtml('<p>Share</p>', 'Share');
            WeaveContentSharingService.PublicLinkResult res = WeavePdfController.createPublicLink(docId, null);
            System.assertEquals(null, res.expiryDate, 'No expiry when days is null');
        }
    }

    @IsTest
    static void controller_publicLink_badIds_wrapsMessages() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            try {
                WeavePdfController.createPublicLink(child().Id, 1);
                System.assert(false, 'Expected exception');
            } catch (AuraHandledException e) {
                System.assertNotEquals(null, e);
            }
            try {
                WeavePdfController.revokePublicLink(child().Id);
                System.assert(false, 'Expected exception');
            } catch (AuraHandledException e) {
                System.assertNotEquals(null, e);
            }
        }
    }

    @IsTest
    static void controller_generateCombinedPdf_emptyList_rethrows() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            try {
                WeavePdfController.generateCombinedPdf(new List<Id>(), new List<Id>(), 'T');
                System.assert(false, 'Expected exception');
            } catch (AuraHandledException e) {
                System.assertNotEquals(null, e);
            }
        }
    }
}
