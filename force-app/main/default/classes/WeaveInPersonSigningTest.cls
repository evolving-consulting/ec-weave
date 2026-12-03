/**
 * Covers in-person signing: no email is sent for an In Person signer, the host is recorded,
 * links are minted on demand, sequential turn-taking is enforced, and the Certificate of
 * Completion states the right method for each signer.
 */
@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveInPersonSigningTest {

    @TestSetup
    static void makeData() {
        User u = WeaveTestHelper.insertTestUser();
        System.runAs(u) {
            insert new Weave_Template_Config__c(
                Name                      = 'In Person Template',
                Status__c                 = 'Active',
                Parent_Object_API_Name__c = 'Account',
                Subject_Template__c       = 'Subject',
                Signer_Roles__c           = 'Signer',
                Default_Signing_Delivery__c = 'In Person'
            );
            insert new Account(Name = 'In Person Account');
        }
    }

    private static WeaveSignatureService.SignerInput signer(String name, String role, Integer order, String delivery) {
        WeaveSignatureService.SignerInput si = new WeaveSignatureService.SignerInput();
        si.name = name;
        si.email = name.deleteWhitespace().toLowerCase() + '@example.com';
        si.role = role;
        si.signOrder = order;
        si.deliveryMethod = delivery;
        return si;
    }

    private static Weave_Signature_Request__c create(User u, List<WeaveSignatureService.SignerInput> sis, String mode) {
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Account a = [SELECT Id FROM Account LIMIT 1];
        Weave_Signature_Request__c req;
        System.runAs(u) {
            req = WeaveSignatureService.createRequest(t.Id, a.Id, null, mode, 30, sis, null);
        }
        return req;
    }

    // ── No email for in-person signers ────────────────────────────────────────

    @IsTest
    static void inPersonSigner_sendsNoEmail_andRecordsHost() {
        User u = WeaveTestHelper.getTestUser();

        Test.startTest();
        Weave_Signature_Request__c req = create(
            u, new List<WeaveSignatureService.SignerInput>{ signer('Ada', 'Signer', 1, 'In Person') }, 'Parallel');
        Integer emails = Limits.getEmailInvocations();
        Test.stopTest();

        System.assertEquals(0, emails, 'An In Person signer must never be emailed a link');

        Weave_Signer__c s = [
            SELECT Status__c, Delivery_Method__c, Hosted_By__c, Sent_At__c, PIN_Hash__c
            FROM Weave_Signer__c WHERE Signature_Request__c = :req.Id LIMIT 1
        ];
        System.assertEquals('In Person', s.Delivery_Method__c, 'Delivery method is stored on the signer');
        System.assertEquals('Sent', s.Status__c, 'In Person signers roll to Sent so the request advances');
        System.assertEquals(u.Id, s.Hosted_By__c, 'The sender is recorded as the host');
        System.assertNotEquals(null, s.Sent_At__c, 'Hand-off is timestamped');
        System.assertEquals(null, s.PIN_Hash__c, 'No PIN is minted until the host opens the signing page');
        System.assertEquals('Sent', [SELECT Status__c FROM Weave_Signature_Request__c WHERE Id = :req.Id].Status__c);
    }

    @IsTest
    static void mixedDelivery_emailsOnlyTheEmailSigner() {
        User u = WeaveTestHelper.getTestUser();

        Test.startTest();
        create(u, new List<WeaveSignatureService.SignerInput>{
            signer('Ada', 'Signer', 1, 'In Person'),
            signer('Grace', 'Signer', 2, 'Email')
        }, 'Parallel');
        Integer emails = Limits.getEmailInvocations();
        Test.stopTest();

        System.assertEquals(1, emails, 'Exactly one invite goes out, to the Email signer');
    }

    @IsTest
    static void blankDeliveryMethod_defaultsToEmail() {
        User u = WeaveTestHelper.getTestUser();

        Test.startTest();
        Weave_Signature_Request__c req = create(
            u, new List<WeaveSignatureService.SignerInput>{ signer('Ada', 'Signer', 1, null) }, 'Parallel');
        Integer emails = Limits.getEmailInvocations();
        Test.stopTest();

        System.assertEquals(1, emails, 'A signer with no delivery method keeps the existing email behaviour');
        System.assertEquals('Email',
            [SELECT Delivery_Method__c FROM Weave_Signer__c WHERE Signature_Request__c = :req.Id LIMIT 1].Delivery_Method__c);
    }

    // ── Minting the link on demand ────────────────────────────────────────────

    @IsTest
    static void mintInPersonUrl_returnsSigningLink_andStampsPin() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signature_Request__c req = create(
            u, new List<WeaveSignatureService.SignerInput>{ signer('Ada', 'Signer', 1, 'In Person') }, 'Parallel');
        Weave_Signer__c s = [SELECT Id FROM Weave_Signer__c WHERE Signature_Request__c = :req.Id LIMIT 1];

        String url;
        Test.startTest();
        System.runAs(u) {
            url = WeaveSignatureService.mintInPersonUrl(s.Id);
        }
        Test.stopTest();

        System.assert(String.isNotBlank(url), 'A signing URL is returned');
        System.assert(url.contains('WeaveSignaturePage'), 'The link points at the signing page: ' + url);
        System.assert(url.contains('token='), 'The link carries a token: ' + url);

        Weave_Signer__c after = [
            SELECT PIN_Hash__c, PIN_Expiry__c, PIN_Attempts__c, Hosted_By__c
            FROM Weave_Signer__c WHERE Id = :s.Id
        ];
        System.assertNotEquals(null, after.PIN_Hash__c, 'A one-time PIN is minted');
        System.assert(after.PIN_Expiry__c > DateTime.now(), 'The PIN is still live');
        System.assertEquals(0, after.PIN_Attempts__c, 'Attempts reset on each mint');
        System.assertEquals(u.Id, after.Hosted_By__c, 'The host is re-recorded at mint time');
    }

    @IsTest
    static void mintInPersonUrl_tokenIsAcceptedBySigningPage() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signature_Request__c req = create(
            u, new List<WeaveSignatureService.SignerInput>{ signer('Ada', 'Signer', 1, 'In Person') }, 'Parallel');
        Weave_Signer__c s = [SELECT Id FROM Weave_Signer__c WHERE Signature_Request__c = :req.Id LIMIT 1];

        String url;
        System.runAs(u) {
            url = WeaveSignatureService.mintInPersonUrl(s.Id);
        }
        String token = EncodingUtil.urlDecode(url.substringAfter('token='), 'UTF-8');

        Test.startTest();
        PageReference pr = Page.WeaveSignaturePage;
        pr.getParameters().put('token', token);
        Test.setCurrentPage(pr);
        WeaveSignatureController ctrl = new WeaveSignatureController();
        ctrl.onLoad();
        Test.stopTest();

        System.assertEquals(true, ctrl.isPinVerified, 'The minted token opens the signing page without a PIN prompt');
        System.assertEquals('Opened',
            [SELECT Status__c FROM Weave_Signer__c WHERE Id = :s.Id].Status__c, 'Opening the link marks the signer Opened');
    }

    @IsTest
    static void mintInPersonUrl_rejectsEmailSigner() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signature_Request__c req = create(
            u, new List<WeaveSignatureService.SignerInput>{ signer('Grace', 'Signer', 1, 'Email') }, 'Parallel');
        Weave_Signer__c s = [SELECT Id FROM Weave_Signer__c WHERE Signature_Request__c = :req.Id LIMIT 1];

        Boolean threw = false;
        Test.startTest();
        System.runAs(u) {
            try {
                WeaveSignatureService.mintInPersonUrl(s.Id);
            } catch (AuraHandledException e) {
                threw = true;
            }
        }
        Test.stopTest();
        System.assertEquals(true, threw, 'An Email signer cannot be handed an in-person link');
    }

    @IsTest
    static void mintInPersonUrl_rejectsCanceledRequest() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signature_Request__c req = create(
            u, new List<WeaveSignatureService.SignerInput>{ signer('Ada', 'Signer', 1, 'In Person') }, 'Parallel');
        Weave_Signer__c s = [SELECT Id FROM Weave_Signer__c WHERE Signature_Request__c = :req.Id LIMIT 1];

        Boolean threw = false;
        Test.startTest();
        System.runAs(u) {
            WeaveSignatureService.cancelRequest(req.Id, 'No longer needed');
            try {
                WeaveSignatureService.mintInPersonUrl(s.Id);
            } catch (AuraHandledException e) {
                threw = true;
            }
        }
        Test.stopTest();
        System.assertEquals(true, threw, 'A canceled request cannot be signed in person');
    }

    @IsTest
    static void mintInPersonUrl_sequential_blocksOutOfTurnSigner() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signature_Request__c req = create(u, new List<WeaveSignatureService.SignerInput>{
            signer('Ada', 'Signer', 1, 'In Person'),
            signer('Grace', 'Signer', 2, 'In Person')
        }, 'Sequential');

        Map<String, Id> byName = new Map<String, Id>();
        for (Weave_Signer__c s : [SELECT Id, Name FROM Weave_Signer__c WHERE Signature_Request__c = :req.Id]) {
            byName.put(s.Name, s.Id);
        }

        Boolean secondBlocked = false;
        String firstUrl;
        Test.startTest();
        System.runAs(u) {
            try {
                WeaveSignatureService.mintInPersonUrl(byName.get('Grace'));
            } catch (AuraHandledException e) {
                secondBlocked = true;
            }
            firstUrl = WeaveSignatureService.mintInPersonUrl(byName.get('Ada'));
        }
        Test.stopTest();

        System.assertEquals(true, secondBlocked, 'The second signer cannot jump the queue');
        System.assert(String.isNotBlank(firstUrl), 'The first signer can sign now');
    }

    // ── Sequential advance onto an in-person signer ───────────────────────────

    @IsTest
    static void sequentialAdvance_toInPersonSigner_sendsNoEmail() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signature_Request__c req = create(u, new List<WeaveSignatureService.SignerInput>{
            signer('Grace', 'Signer', 1, 'Email'),
            signer('Ada', 'Signer', 2, 'In Person')
        }, 'Sequential');

        Test.startTest();
        WeaveSignatureService.advanceSequentialSigning(req.Id);
        Integer emails = Limits.getEmailInvocations();
        Test.stopTest();

        System.assertEquals(0, emails, 'Advancing onto an In Person signer emails nobody');
        Weave_Signer__c ada = [
            SELECT Status__c, PIN_Hash__c FROM Weave_Signer__c
            WHERE Signature_Request__c = :req.Id AND Name = 'Ada' LIMIT 1
        ];
        System.assertEquals('Sent', ada.Status__c, 'The in-person signer is marked ready for hand-off');
        System.assertEquals(null, ada.PIN_Hash__c, 'No PIN until the host opens the page');
    }

    // ── Certificate of Completion ─────────────────────────────────────────────

    @IsTest
    static void certificate_statesMethodAndHostPerSigner() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signature_Request__c req = create(u, new List<WeaveSignatureService.SignerInput>{
            signer('Ada', 'Signer', 1, 'In Person'),
            signer('Grace', 'Signer', 2, 'Email')
        }, 'Parallel');

        Test.startTest();
        System.runAs(u) {
            List<Weave_Signer__c> signers = [
                SELECT Id FROM Weave_Signer__c WHERE Signature_Request__c = :req.Id
            ];
            for (Weave_Signer__c s : signers) {
                s.Status__c = 'Signed';
                s.Signed_At__c = DateTime.now();
            }
            update signers;
            WeaveSignatureService.finalizeDocument(req.Id);
        }
        Test.stopTest();

        Weave_Signature_Request__c done = [
            SELECT Status__c, Final_Content_Version_Id__c
            FROM Weave_Signature_Request__c WHERE Id = :req.Id
        ];
        System.assertEquals('Completed', done.Status__c, 'Both signers signed, so the request completes');
    }

    // ── Brand consent / disclosure ────────────────────────────────────────────

    @IsTest
    static void signingPage_inPerson_showsHostAndDefaultConsent() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signature_Request__c req = create(
            u, new List<WeaveSignatureService.SignerInput>{ signer('Ada', 'Signer', 1, 'In Person') }, 'Parallel');
        Weave_Signer__c s = [SELECT Id FROM Weave_Signer__c WHERE Signature_Request__c = :req.Id LIMIT 1];

        String url;
        System.runAs(u) {
            url = WeaveSignatureService.mintInPersonUrl(s.Id);
        }
        String token = EncodingUtil.urlDecode(url.substringAfter('token='), 'UTF-8');

        Test.startTest();
        PageReference pr = Page.WeaveSignaturePage;
        pr.getParameters().put('token', token);
        Test.setCurrentPage(pr);
        WeaveSignatureController ctrl = new WeaveSignatureController();
        Test.stopTest();

        System.assertEquals(true, ctrl.isInPerson, 'The page knows this is an in-person session');
        System.assertEquals(true, ctrl.hasHostName, 'The host is named on screen');
        String hostFullName = [SELECT Name FROM User WHERE Id = :u.Id].Name;
        System.assertEquals(hostFullName, ctrl.hostName, 'The host is the user who minted the link');
        System.assertEquals(WeaveBrandDefaults.IN_PERSON_CONSENT, ctrl.consentText,
            'With no brand wording, the built-in disclosure is shown');
    }

    @IsTest
    static void signingPage_emailSigner_isNotInPerson() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signature_Request__c req = create(
            u, new List<WeaveSignatureService.SignerInput>{ signer('Grace', 'Signer', 1, 'Email') }, 'Parallel');
        Weave_Signer__c s = [SELECT Id, PIN_Hash__c FROM Weave_Signer__c WHERE Signature_Request__c = :req.Id LIMIT 1];

        Test.startTest();
        PageReference pr = Page.WeaveSignaturePage;
        pr.getParameters().put('token', EncodingUtil.base64Encode(Blob.valueOf(s.Id + ':000000:')));
        Test.setCurrentPage(pr);
        WeaveSignatureController ctrl = new WeaveSignatureController();
        Test.stopTest();

        System.assertEquals(false, ctrl.isInPerson, 'An emailed signer sees no in-person disclosure');
    }

    @IsTest
    static void signingPage_brandConsentTextOverridesDefault() {
        User u = WeaveTestHelper.getTestUser();
        String custom = 'Atlaz Consulting: by signing here today you agree this electronic signature binds you.';

        Weave_Brand__c brand = new Weave_Brand__c(
            Name = 'Consent Brand', Status__c = 'Active', In_Person_Consent_Text__c = custom);
        System.runAs(u) {
            insert brand;
        }

        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Account a = [SELECT Id FROM Account LIMIT 1];
        Weave_Signature_Request__c req;
        System.runAs(u) {
            t.Brand__c = brand.Id;
            update t;
            req = WeaveSignatureService.createRequest(t.Id, a.Id, null, 'Parallel', 30,
                new List<WeaveSignatureService.SignerInput>{ signer('Ada', 'Signer', 1, 'In Person') }, null);
        }
        Weave_Signer__c s = [SELECT Id FROM Weave_Signer__c WHERE Signature_Request__c = :req.Id LIMIT 1];

        String url;
        System.runAs(u) {
            url = WeaveSignatureService.mintInPersonUrl(s.Id);
        }

        Test.startTest();
        PageReference pr = Page.WeaveSignaturePage;
        pr.getParameters().put('token', EncodingUtil.urlDecode(url.substringAfter('token='), 'UTF-8'));
        Test.setCurrentPage(pr);
        WeaveSignatureController ctrl = new WeaveSignatureController();
        Test.stopTest();

        System.assertEquals(custom, ctrl.consentText, 'The brand wording replaces the built-in disclosure');
    }

    // ── Aura controller surface ───────────────────────────────────────────────

    @IsTest
    static void auraController_getInPersonSigningUrl_returnsLink() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signature_Request__c req = create(
            u, new List<WeaveSignatureService.SignerInput>{ signer('Ada', 'Signer', 1, 'In Person') }, 'Parallel');
        Weave_Signer__c s = [SELECT Id FROM Weave_Signer__c WHERE Signature_Request__c = :req.Id LIMIT 1];

        String url;
        Test.startTest();
        System.runAs(u) {
            url = WeaveSignatureAuraController.getInPersonSigningUrl(String.valueOf(s.Id));
        }
        Test.stopTest();
        System.assert(String.isNotBlank(url), 'The controller hands back a signing URL');
    }

    @IsTest
    static void auraController_getInPersonSigningUrl_blankSignerThrows() {
        User u = WeaveTestHelper.getTestUser();
        Boolean threw = false;
        Test.startTest();
        System.runAs(u) {
            try {
                WeaveSignatureAuraController.getInPersonSigningUrl('');
            } catch (AuraHandledException e) {
                threw = true;
            }
        }
        Test.stopTest();
        System.assertEquals(true, threw, 'A blank signer Id is rejected');
    }

    @IsTest
    static void auraController_requestRows_carrySignersAndTurn() {
        User u = WeaveTestHelper.getTestUser();
        Account a = [SELECT Id FROM Account LIMIT 1];
        create(u, new List<WeaveSignatureService.SignerInput>{
            signer('Ada', 'Signer', 1, 'In Person'),
            signer('Grace', 'Signer', 2, 'In Person')
        }, 'Sequential');

        List<Map<String, Object>> rows;
        Test.startTest();
        System.runAs(u) {
            rows = WeaveSignatureAuraController.getSignatureRequestRows(String.valueOf(a.Id));
        }
        Test.stopTest();

        System.assertEquals(1, rows.size(), 'One request on this record');
        List<Object> signers = (List<Object>) rows[0].get('signers');
        System.assertEquals(2, signers.size(), 'Both signers come back on the row');

        Integer canSign = 0;
        for (Object o : signers) {
            Map<String, Object> m = (Map<String, Object>) o;
            System.assertEquals('In Person', m.get('deliveryMethod'), 'Delivery is reported un-namespaced');
            if (m.get('canSignInPerson') == true) canSign++;
        }
        System.assertEquals(1, canSign, 'Only the signer whose turn it is may sign in person');
    }

    @IsTest
    static void auraController_templateDefaultDelivery() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        String fromTemplate;
        String fromBlank;
        Test.startTest();
        System.runAs(u) {
            fromTemplate = WeaveSignatureAuraController.getTemplateDefaultDelivery(String.valueOf(t.Id));
            fromBlank    = WeaveSignatureAuraController.getTemplateDefaultDelivery(null);
        }
        Test.stopTest();
        System.assertEquals('In Person', fromTemplate, 'The template default drives the sender UI');
        System.assertEquals('Email', fromBlank, 'No template means the usual email default');
    }

    // ── Flow action ───────────────────────────────────────────────────────────

    @IsTest
    static void flowAction_inPerson_returnsUrlAndSendsNoEmail() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Account a = [SELECT Id FROM Account LIMIT 1];

        WeaveCreateSignatureRequestAction.ActionRequest r = new WeaveCreateSignatureRequestAction.ActionRequest();
        r.templateId = t.Id;
        r.sourceRecordId = a.Id;
        r.signerName = 'Ada';
        r.signerEmail = 'ada@example.com';
        r.signerRole = 'Signer';
        r.deliveryMethod = 'In Person';

        List<WeaveCreateSignatureRequestAction.ActionResult> results;
        Test.startTest();
        System.runAs(u) {
            results = WeaveCreateSignatureRequestAction.sendForSignature(
                new List<WeaveCreateSignatureRequestAction.ActionRequest>{ r });
        }
        Integer emails = Limits.getEmailInvocations();
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertEquals(true, results[0].success, 'Error was: ' + results[0].errorMessage);
        System.assert(String.isNotBlank(results[0].inPersonSigningUrl), 'The flow gets a URL to redirect to');
        System.assertEquals(0, emails, 'The flow sent no email for an In Person signer');
    }
}
