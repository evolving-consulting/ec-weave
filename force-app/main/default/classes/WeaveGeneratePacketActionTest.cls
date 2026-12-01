@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveGeneratePacketActionTest {

    @IsTest
    static void generatePacket_nullPacketId_returnsError() {
        WeaveGeneratePacketAction.ActionRequest req = new WeaveGeneratePacketAction.ActionRequest();
        req.packetId = null;
        req.sourceRecordId = UserInfo.getUserId();

        Test.startTest();
        List<WeaveGeneratePacketAction.ActionResult> results =
            WeaveGeneratePacketAction.generatePacket(new List<WeaveGeneratePacketAction.ActionRequest>{ req });
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertNotEquals(null, results[0].errorMessage, 'Should return an error for null packetId.');
    }

    @IsTest
    static void generatePacket_emptyList_returnsEmptyResults() {
        Test.startTest();
        List<WeaveGeneratePacketAction.ActionResult> results =
            WeaveGeneratePacketAction.generatePacket(new List<WeaveGeneratePacketAction.ActionRequest>());
        Test.stopTest();

        System.assertEquals(0, results.size());
    }
}
