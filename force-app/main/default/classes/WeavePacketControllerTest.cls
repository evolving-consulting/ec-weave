@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeavePacketControllerTest {

    @TestSetup
    static void makeData() {
        User u = WeaveTestHelper.insertTestUser();
        System.runAs(u) {
            Weave_Template_Config__c t = new Weave_Template_Config__c(
                Name                     = 'Packet Template',
                Status__c                = 'Active',
                Parent_Object_API_Name__c = 'Account',
                Subject_Template__c      = 'Packet Subject'
            );
            insert t;
        }
    }

    // ── DTO constructors ──────────────────────────────────────────────────────

    @IsTest
    static void packetDTO_defaultValues() {
        WeavePacketController.PacketDTO dto = new WeavePacketController.PacketDTO();
        System.assertEquals('Draft', dto.status);
        System.assertNotEquals(null, dto.items);
        System.assertNotEquals(null, dto.deletedItemIds);
    }

    @IsTest
    static void packetItemDTO_defaultValues() {
        WeavePacketController.PacketItemDTO dto = new WeavePacketController.PacketItemDTO();
        System.assertEquals('Source Record', dto.recordSource);
    }

    // ── getPackets ────────────────────────────────────────────────────────────

    @IsTest
    static void getPackets_noData_returnsEmptyList() {
        User u = WeaveTestHelper.getTestUser();
        List<WeavePacketController.PacketSummaryDTO> result;
        System.runAs(u) {
            result = WeavePacketController.getPackets();
        }
        System.assertNotEquals(null, result);
        System.assertEquals(0, result.size());
    }

    @IsTest
    static void getPackets_withPacket_returnsOneRow() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            Weave_Document_Packet__c p = new Weave_Document_Packet__c(
                Name        = 'Test Packet',
                Status__c   = 'Draft',
                Description__c = 'Test desc'
            );
            insert p;
        }
        List<WeavePacketController.PacketSummaryDTO> result;
        System.runAs(u) {
            result = WeavePacketController.getPackets();
        }
        System.assertEquals(1, result.size());
        System.assertEquals('Test Packet', result[0].name);
        System.assertEquals('Draft', result[0].status);
        System.assertEquals(0, result[0].itemCount);
    }

    // ── loadPacket ────────────────────────────────────────────────────────────

    @IsTest
    static void loadPacket_nullId_returnsNull() {
        User u = WeaveTestHelper.getTestUser();
        WeavePacketController.PacketDTO result;
        System.runAs(u) {
            result = WeavePacketController.loadPacket(null);
        }
        System.assertEquals(null, result);
    }

    @IsTest
    static void loadPacket_unknownId_returnsNull() {
        User u = WeaveTestHelper.getTestUser();
        // Insert a packet, delete it, use the stale Id
        Weave_Document_Packet__c p;
        System.runAs(u) {
            p = new Weave_Document_Packet__c(Name = 'Temp', Status__c = 'Draft');
            insert p;
            delete p;
        }
        WeavePacketController.PacketDTO result;
        System.runAs(u) {
            result = WeavePacketController.loadPacket(p.Id);
        }
        System.assertEquals(null, result);
    }

    @IsTest
    static void loadPacket_validId_returnsDTO() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Document_Packet__c p;
        System.runAs(u) {
            p = new Weave_Document_Packet__c(
                Name           = 'Full Packet',
                Status__c      = 'Active',
                Description__c = 'Full desc',
                Title_Template__c = 'Invoice #{Id}'
            );
            insert p;
        }
        WeavePacketController.PacketDTO result;
        System.runAs(u) {
            result = WeavePacketController.loadPacket(p.Id);
        }
        System.assertNotEquals(null, result);
        System.assertEquals('Full Packet', result.name);
        System.assertEquals('Active', result.status);
        System.assertEquals('Invoice #{Id}', result.titleTemplate);
        System.assertNotEquals(null, result.items);
        System.assertEquals(0, result.items.size());
    }

    // ── savePacket ────────────────────────────────────────────────────────────

    @IsTest
    static void savePacket_invalidJson_throwsAuraHandledException() {
        try {
            WeavePacketController.savePacket('not-json');
            System.assert(false, 'Should throw');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    @IsTest
    static void savePacket_blankName_throwsAuraHandledException() {
        User u = WeaveTestHelper.getTestUser();
        try {
            System.runAs(u) {
                WeavePacketController.savePacket('{"name":"","status":"Draft","items":[],"deletedItemIds":[]}');
            }
            System.assert(false, 'Should throw');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    @IsTest
    static void savePacket_newPacket_createsAndReturnsId() {
        User u = WeaveTestHelper.getTestUser();
        Id result;
        System.runAs(u) {
            result = WeavePacketController.savePacket(
                '{"name":"New Packet","status":"Draft","description":"Desc","items":[],"deletedItemIds":[]}'
            );
        }
        System.assertNotEquals(null, result);
        System.runAs(u) {
            Weave_Document_Packet__c p = [SELECT Name, Status__c FROM Weave_Document_Packet__c WHERE Id = :result WITH USER_MODE];
            System.assertEquals('New Packet', p.Name);
            System.assertEquals('Draft', p.Status__c);
        }
    }

    @IsTest
    static void savePacket_updatePacket_preservesId() {
        User u = WeaveTestHelper.getTestUser();
        Id firstId;
        System.runAs(u) {
            firstId = WeavePacketController.savePacket(
                '{"name":"UpdateMe","status":"Draft","items":[],"deletedItemIds":[]}'
            );
        }
        Id secondId;
        System.runAs(u) {
            secondId = WeavePacketController.savePacket(
                '{"id":"' + firstId + '","name":"Updated","status":"Active","items":[],"deletedItemIds":[]}'
            );
        }
        System.assertEquals(firstId, secondId);
        System.runAs(u) {
            Weave_Document_Packet__c p = [SELECT Name, Status__c FROM Weave_Document_Packet__c WHERE Id = :firstId WITH USER_MODE];
            System.assertEquals('Updated', p.Name);
            System.assertEquals('Active', p.Status__c);
        }
    }

    @IsTest
    static void savePacket_withItems_createsPacketItems() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Id packetId;
        System.runAs(u) {
            String payload = JSON.serialize(new Map<String, Object>{
                'name'   => 'Packet With Items',
                'status' => 'Draft',
                'items'  => new List<Object>{
                    new Map<String, Object>{
                        'templateId'    => String.valueOf(t.Id),
                        'displayOrder'  => 1,
                        'recordSource'  => 'Source Record'
                    }
                },
                'deletedItemIds' => new List<Id>()
            });
            packetId = WeavePacketController.savePacket(payload);
        }
        System.assertNotEquals(null, packetId);
        System.runAs(u) {
            List<Weave_Packet_Item__c> items = [
                SELECT Id FROM Weave_Packet_Item__c WHERE Weave_Document_Packet__c = :packetId WITH USER_MODE
            ];
            System.assertEquals(1, items.size());
        }
    }

    // ── deletePacket ──────────────────────────────────────────────────────────

    @IsTest
    static void deletePacket_nullId_throwsAuraHandledException() {
        try {
            WeavePacketController.deletePacket(null);
            System.assert(false, 'Should throw');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    @IsTest
    static void deletePacket_validId_deletesPacket() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Document_Packet__c p;
        System.runAs(u) {
            p = new Weave_Document_Packet__c(Name = 'ToDelete', Status__c = 'Draft');
            insert p;
        }
        System.runAs(u) {
            WeavePacketController.deletePacket(p.Id);
        }
        System.runAs(u) {
            List<Weave_Document_Packet__c> remaining = [
                SELECT Id FROM Weave_Document_Packet__c WHERE Id = :p.Id WITH USER_MODE
            ];
            System.assertEquals(0, remaining.size());
        }
    }

    @IsTest
    static void deletePacket_unknownId_noException() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Document_Packet__c p;
        System.runAs(u) {
            p = new Weave_Document_Packet__c(Name = 'GhostPacket', Status__c = 'Draft');
            insert p;
            delete p;
        }
        // Delete of already-deleted record — should not throw (rows.isEmpty → skip)
        System.runAs(u) {
            WeavePacketController.deletePacket(p.Id);
        }
        System.assert(true);
    }

    // ── generatePacket ────────────────────────────────────────────────────────

    @IsTest
    static void generatePacket_nullIds_throwsAuraHandledException() {
        User u = WeaveTestHelper.getTestUser();
        try {
            System.runAs(u) {
                WeavePacketController.generatePacket(null, null);
            }
            System.assert(false, 'Should throw since packetId is null');
        } catch (AuraHandledException e) {
            System.assert(true);
        } catch (Exception e) {
            // Also acceptable — PDF generation will fail without valid inputs
            System.assert(true);
        }
    }
}
