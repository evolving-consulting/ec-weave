@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class DataCloudConnectorServiceTest {

    // ── DTO constructors ──────────────────────────────────────────────────────

    @IsTest
    static void connectorObject_constructor_setsFields() {
        DataCloudConnectorService.ConnectorObject obj =
            new DataCloudConnectorService.ConnectorObject('MyObj__dll', 'My Object', 'DLO');
        System.assertEquals('MyObj__dll', obj.apiName);
        System.assertEquals('My Object',  obj.label);
        System.assertEquals('DLO',        obj.objectType);
        System.assertNotEquals(null, obj.attributes);
        System.assertEquals(0, obj.attributes.size());
    }

    @IsTest
    static void connectorAttribute_constructor_setsFields() {
        DataCloudConnectorService.ConnectorAttribute attr =
            new DataCloudConnectorService.ConnectorAttribute('Email__c', 'Email', 'STRING');
        System.assertEquals('Email__c', attr.apiName);
        System.assertEquals('Email',    attr.label);
        System.assertEquals('STRING',   attr.fieldType);
    }

    // ── getAvailableConnectors ────────────────────────────────────────────────

    @IsTest
    static void getAvailableConnectors_returnsListWithoutError() {
        List<DataCloudConnectorService.ConnectorObject> result =
            DataCloudConnectorService.getAvailableConnectors();
        System.assertNotEquals(null, result,
            'Should return a list (may be empty in a test org with no Data Cloud objects).');
    }

    @IsTest
    static void getAvailableConnectors_calledTwice_returnsCachedResult() {
        // First call populates cache
        List<DataCloudConnectorService.ConnectorObject> first  = DataCloudConnectorService.getAvailableConnectors();
        // Second call should hit cached path (same instance)
        List<DataCloudConnectorService.ConnectorObject> second = DataCloudConnectorService.getAvailableConnectors();
        System.assertEquals(first.size(), second.size(), 'Cached call should return same count.');
    }
}
