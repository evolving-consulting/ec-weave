@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs,PMD.ApexDoc,PMD.NcssMethodCount')
@IsTest
private class WeaveEmailTemplateRendererCoverageTest {

    private static final String ACCT_NAME = 'Renderer Coverage Acct';

    @TestSetup
    static void makeData() {
        User u = WeaveTestHelper.insertTestUser();
        System.runAs(u) {
            Weave_Brand__c brand = new Weave_Brand__c(
                Name = 'Coverage Brand', Status__c = 'Active',
                Primary_Color__c = '#112233', Secondary_Color__c = '#445566',
                Logo_URL__c = 'https://example.com/logo.png', Display_Name__c = 'CovBrand',
                Physical_Address__c = '1 Main St',
                Unsubscribe_URL__c = 'https://example.com/unsub', Unsubscribe_Label__c = 'Opt out',
                Header_HTML__c = '<div class="bh" style="color:{{Brand.PrimaryColor}}">{{Brand.DisplayName}}|{{Brand.LogoUrl}}|{{Brand.SecondaryColor}}</div>',
                Footer_HTML__c = '<div class="bf">{{Brand.PhysicalAddress}} {{Brand.UnsubscribeLink}}</div>'
            );
            Weave_Brand__c inactiveBrand = new Weave_Brand__c(
                Name = 'Inactive Brand', Status__c = 'Inactive',
                Header_HTML__c = '<div class="inactive-hdr">X</div>',
                Footer_HTML__c = '<div class="inactive-ftr">Y</div>',
                Unsubscribe_URL__c = null
            );
            insert new List<Weave_Brand__c>{ brand, inactiveBrand };

            Account a = new Account(Name = ACCT_NAME);
            insert a;
            Contact c1 = new Contact(FirstName = 'Ann', LastName = 'Alpha', AccountId = a.Id, Email = 'ann@example.com');
            Contact c2 = new Contact(FirstName = 'Bob', LastName = 'Bravo', AccountId = a.Id, Email = 'bob@example.com');
            insert new List<Contact>{ c1, c2 };
            insert new Case(Subject = 'Alpha Case One', ContactId = c1.Id);

            // Group-rows fixtures: two states, one split further by country (multi-level grouping).
            insert new List<Contact>{
                new Contact(FirstName = 'Cara', LastName = 'Charlie', AccountId = a.Id, MailingState = 'CA', MailingCountry = 'USA'),
                new Contact(FirstName = 'Dana', LastName = 'Delta', AccountId = a.Id, MailingState = 'CA', MailingCountry = 'USA'),
                new Contact(FirstName = 'Eve', LastName = 'Echo', AccountId = a.Id, MailingState = 'CA', MailingCountry = 'Mexico'),
                new Contact(FirstName = 'Finn', LastName = 'Foxtrot', AccountId = a.Id, MailingState = 'NY', MailingCountry = 'USA')
            };

            // ── Main (active) template with brand + A/B subject ──
            Weave_Template_Config__c t = new Weave_Template_Config__c(
                Name = 'Renderer Main', Status__c = 'Active', Parent_Object_API_Name__c = 'Account',
                Subject_Template__c = 'Hello {{Parent.Name}}', Subject_Variant_B__c = 'Alt {{Parent.Name}}',
                Brand__c = brand.Id
            );
            Weave_Template_Config__c draft = new Weave_Template_Config__c(
                Name = 'Renderer Draft', Status__c = 'Draft', Parent_Object_API_Name__c = 'Account',
                Subject_Template__c = 'Draft Subject', Brand__c = inactiveBrand.Id
            );
            Weave_Template_Config__c badObj = new Weave_Template_Config__c(
                Name = 'Renderer BadObject', Status__c = 'Active', Parent_Object_API_Name__c = 'Nope_Not_Real__c',
                Subject_Template__c = 'X'
            );
            insert new List<Weave_Template_Config__c>{ t, draft, badObj };

            // Queries: top-level contacts (with child cases query)
            Weave_Template_Query__c qContacts = new Weave_Template_Query__c(
                Weave_Template_Config__c = t.Id, Query_API_Name__c = 'contacts',
                SOQL_Query__c = 'SELECT Id, LastName FROM Contact ORDER BY LastName',
                Parent_Lookup_Field__c = 'AccountId'
            );
            insert qContacts;
            Weave_Template_Query__c qCases = new Weave_Template_Query__c(
                Weave_Template_Config__c = t.Id, Query_API_Name__c = 'cases',
                SOQL_Query__c = 'SELECT Id, Subject, ContactId FROM Case',
                Parent_Lookup_Field__c = 'ContactId', Parent_Query__c = qContacts.Id
            );
            Weave_Template_Query__c qNoLookup = new Weave_Template_Query__c(
                Weave_Template_Config__c = draft.Id, Query_API_Name__c = 'nolookup',
                SOQL_Query__c = 'SELECT Id FROM Contact', Parent_Lookup_Field__c = null
            );
            insert new List<Weave_Template_Query__c>{ qCases, qNoLookup };

            List<Weave_Template_Component__c> comps = new List<Weave_Template_Component__c>();
            comps.add(comp(t.Id, 'Header', 1, 'HTML Block', '<h1>HDR {{Parent.Name}}</h1>'));
            comps.add(comp(t.Id, 'Body', 1, 'HTML Block', '<p>BODY {{Parent.Name}}</p>'));
            comps.add(comp(t.Id, 'Footer', 1, 'HTML Block', '<p>FTR {{Parent.Name}}</p>'));
            // Visibility: false -> skipped, true -> shown
            Weave_Template_Component__c hidden = comp(t.Id, 'Body', 2, 'HTML Block', '<p>HIDDEN-BLOCK</p>');
            hidden.Visibility_Condition__c = 'Parent.Name == \'Nope\'';
            comps.add(hidden);
            Weave_Template_Component__c shown = comp(t.Id, 'Body', 3, 'HTML Block', '<p>SHOWN-BLOCK</p>');
            shown.Visibility_Condition__c = 'Parent.Name == \'' + ACCT_NAME + '\'';
            comps.add(shown);
            // Conditional inside HTML
            comps.add(comp(t.Id, 'Body', 4, 'HTML Block',
                '{{#IF Parent.Name == \'' + ACCT_NAME + '\'}}<p>COND-YES</p>{{:else}}<p>COND-NO</p>{{/IF}}'));
            // Blank HTML block -> ''
            comps.add(comp(t.Id, 'Body', 5, 'HTML Block', null));
            // Related table with full table markup + child (grandchild) query section
            Weave_Template_Component__c rt = comp(t.Id, 'Body', 6, 'Related Table',
                '<table><thead><tr><th>Name</th></tr></thead><tbody><tr><td>ROW-{{LastName}}</td><td>{{Section.cases}}</td></tr></tbody></table>');
            rt.Linked_Query__c = qContacts.Id;
            comps.add(rt);
            // Related table without a linked query -> ''
            comps.add(comp(t.Id, 'Body', 7, 'Related Table', '<table><tbody><tr><td>NOQUERY</td></tr></tbody></table>'));
            // Inline section: matching query, unknown key, tag without row template, signer block
            comps.add(comp(t.Id, 'Body', 8, 'HTML Block',
                '<table><tr><th>H</th></tr>{{Section.contacts}}<tr><td>INLINE-{{LastName}}</td></tr></table>'));
            comps.add(comp(t.Id, 'Body', 9, 'HTML Block',
                '<table>{{Section.unknownkey}}<tr><td>KEEP-ROW</td></tr></table>'));
            comps.add(comp(t.Id, 'Body', 10, 'HTML Block', '<p>{{Section.contacts}}no rows here</p>'));
            comps.add(comp(t.Id, 'Body', 11, 'HTML Block', '<div>{{#Signers}}<p>{{Name}}</p>{{/Signers}}SIGNER-AFTER</div>'));
            insert comps;

            // Related table (simple row-only template, no tbody) on the draft template; linked query missing lookup
            Weave_Template_Component__c rtNoLookup = comp(draft.Id, 'Body', 1, 'Related Table', '<tr><td>x</td></tr>');
            rtNoLookup.Linked_Query__c = qNoLookup.Id;
            insert new List<Weave_Template_Component__c>{
                rtNoLookup,
                comp(draft.Id, 'Body', 2, 'HTML Block', '<p>DRAFT-BODY</p>')
            };

            // ── Group Rows templates (multi-level grouping + legacy single-level regression) ──
            Weave_Template_Config__c grouping = new Weave_Template_Config__c(
                Name = 'Renderer Grouping', Status__c = 'Active', Parent_Object_API_Name__c = 'Account',
                Subject_Template__c = 'Group {{Parent.Name}}'
            );
            Weave_Template_Config__c legacyGroup = new Weave_Template_Config__c(
                Name = 'Renderer GroupLegacy', Status__c = 'Active', Parent_Object_API_Name__c = 'Account',
                Subject_Template__c = 'Legacy {{Parent.Name}}'
            );
            insert new List<Weave_Template_Config__c>{ grouping, legacyGroup };

            Weave_Template_Query__c qGroupContacts = new Weave_Template_Query__c(
                Weave_Template_Config__c = grouping.Id, Query_API_Name__c = 'gcontacts',
                SOQL_Query__c = 'SELECT Id, LastName, MailingState, MailingCountry FROM Contact ' +
                    'WHERE MailingState != null ORDER BY MailingState, MailingCountry, LastName',
                Parent_Lookup_Field__c = 'AccountId'
            );
            Weave_Template_Query__c qLegacyContacts = new Weave_Template_Query__c(
                Weave_Template_Config__c = legacyGroup.Id, Query_API_Name__c = 'lcontacts',
                SOQL_Query__c = 'SELECT Id, LastName, MailingState FROM Contact ' +
                    'WHERE MailingState != null ORDER BY MailingState, LastName',
                Parent_Lookup_Field__c = 'AccountId'
            );
            insert new List<Weave_Template_Query__c>{ qGroupContacts, qLegacyContacts };

            // New multi-level grammar: outer level = MailingState, inner level = MailingCountry.
            Weave_Template_Component__c rtGroup = comp(grouping.Id, 'Body', 1, 'Related Table',
                '<table><thead><tr><th>State</th><th>Country</th><th>Name</th></tr></thead><tbody>'
                + '<tr data-weave-group-level="1"><td colspan="3">STATE:{{MailingState}}</td></tr>'
                + '<tr data-weave-group-level="2"><td colspan="3">COUNTRY:{{MailingCountry}}</td></tr>'
                + '<tr data-weave-group="MailingState|MailingCountry"><td></td><td></td><td>{{LastName}}</td></tr>'
                + '<tr data-weave-group-total data-weave-group-level="2"><td></td><td>CNT2:{{GroupAgg.gcontacts.COUNT}}</td><td></td></tr>'
                + '<tr data-weave-group-total data-weave-group-level="1"><td>CNT1:{{GroupAgg.gcontacts.COUNT}}</td><td></td><td></td></tr>'
                + '</tbody></table>');
            rtGroup.Linked_Query__c = qGroupContacts.Id;

            // Legacy single-level grammar: field marker on the heading <tr>, no level attribute.
            Weave_Template_Component__c rtLegacy = comp(legacyGroup.Id, 'Body', 1, 'Related Table',
                '<table><thead><tr><th>State</th><th>Name</th></tr></thead><tbody>'
                + '<tr data-weave-group="MailingState"><td colspan="2">STATE:{{MailingState}}</td></tr>'
                + '<tr><td></td><td>{{LastName}}</td></tr>'
                + '<tr data-weave-group-total><td>CNT:{{GroupAgg.lcontacts.COUNT}}</td><td></td></tr>'
                + '</tbody></table>');
            rtLegacy.Linked_Query__c = qLegacyContacts.Id;
            insert new List<Weave_Template_Component__c>{ rtGroup, rtLegacy };

            // ── Canvas template ──
            Weave_Template_Config__c canvas = new Weave_Template_Config__c(
                Name = 'Renderer Canvas', Status__c = 'Active', Parent_Object_API_Name__c = 'Account',
                Subject_Template__c = 'Canvas {{Parent.Name}}', Brand__c = brand.Id,
                Pdf_Page_Size__c = 'A4', Page_Orientation__c = 'Landscape'
            );
            Weave_Template_Config__c canvasNoSubject = new Weave_Template_Config__c(
                Name = 'Renderer Canvas NoSubject', Status__c = 'Active', Parent_Object_API_Name__c = 'Account'
            );
            insert new List<Weave_Template_Config__c>{ canvas, canvasNoSubject };

            Weave_Template_Component__c cv1 = comp(canvas.Id, 'Body', 1, 'HTML Block', '<span>CANVAS-P1 {{Parent.Name}}</span>');
            cv1.Canvas_Mode__c = true; cv1.Canvas_Page__c = 1;
            cv1.Canvas_X__c = 1; cv1.Canvas_Y__c = 2; cv1.Canvas_W__c = 3; cv1.Canvas_H__c = 1;
            Weave_Template_Component__c cv2 = comp(canvas.Id, 'Body', 2, 'HTML Block', '<span>CANVAS-P2</span>');
            cv2.Canvas_Mode__c = true; cv2.Canvas_Page__c = 2;
            Weave_Template_Component__c cv3 = comp(canvasNoSubject.Id, 'Body', 1, 'HTML Block', '<span>CANVAS-NS</span>');
            cv3.Canvas_Mode__c = true;
            insert new List<Weave_Template_Component__c>{ cv1, cv2, cv3 };
        }
    }

    private static Weave_Template_Component__c comp(Id templateId, String region, Integer order, String type, String html) {
        return new Weave_Template_Component__c(
            Weave_Template_Config__c = templateId, Region__c = region, Display_Order__c = order,
            Component_Type__c = type, HTML_Output__c = html
        );
    }

    private static Id templateId(String name) {
        return [SELECT Id FROM Weave_Template_Config__c WHERE Name = :name LIMIT 1].Id;
    }

    private static Id acctId() {
        return [SELECT Id FROM Account WHERE Name = :ACCT_NAME LIMIT 1].Id;
    }

    // ── renderEmail: happy path ───────────────────────────────────────────────

    @IsTest
    static void renderEmail_assemblesRegionsBrandAndMergeTags() {
        User u = WeaveTestHelper.getTestUser();
        WeaveEmailTemplateRenderer.RenderedEmailDTO dto;
        System.runAs(u) {
            dto = WeaveEmailTemplateRenderer.renderEmail(templateId('Renderer Main'), acctId());
        }
        String html = dto.htmlBody;
        System.assert(html.contains('HDR ' + ACCT_NAME), 'Header merge tag should resolve.');
        System.assert(html.contains('BODY ' + ACCT_NAME), 'Body merge tag should resolve.');
        System.assert(html.contains('FTR ' + ACCT_NAME), 'Footer merge tag should resolve.');
        // Region ordering: header before body before footer
        System.assert(html.indexOf('HDR') < html.indexOf('BODY'), 'Header precedes body.');
        System.assert(html.indexOf('BODY') < html.indexOf('FTR'), 'Body precedes footer.');
        // Brand wrapping — the brand header and footer are page furniture with no tags written,
        // so they arrive inside the pinned divs rather than loose at either end of the flow.
        System.assert(
            html.startsWith(
                '<div class="' + WeavePageFurniture.HEADER_CLASS + '">'
                + '<div class="bh" style="color:#112233">CovBrand|https://example.com/logo.png|#445566</div>'
            ),
            'Brand header should be pinned and resolve brand tags. Got: ' + html.left(200)
        );
        System.assert(
            html.endsWith('</div>') && WeavePageFurniture.hasPinnedFooter(html),
            'Brand footer should be pinned. Got tail: ' + html.right(200)
        );
        System.assert(
            html.indexOf('class="' + WeavePageFurniture.FOOTER_CLASS + '"') > html.indexOf('FTR'),
            'Pinned footer comes after the Footer region, which stays in the flow.'
        );
        System.assert(html.contains('1 Main St'), 'Brand footer should include physical address.');
        System.assert(html.contains('<a href="https://example.com/unsub">Opt out</a>'), 'Unsubscribe link should render with label.');
        // Visibility
        System.assert(!html.contains('HIDDEN-BLOCK'), 'Component with false visibility is skipped.');
        System.assert(html.contains('SHOWN-BLOCK'), 'Component with true visibility is rendered.');
        // Conditionals
        System.assert(html.contains('COND-YES') && !html.contains('COND-NO'), 'IF/else should pick the true branch.');
        // Subject A or B
        System.assert(dto.subject == 'Hello ' + ACCT_NAME || dto.subject == 'Alt ' + ACCT_NAME,
            'Subject should be variant A or B, got: ' + dto.subject);
        // Plain text is tag-free
        System.assert(!dto.plainTextBody.contains('<h1>'), 'Plain text should have no tags.');
        System.assert(dto.plainTextBody.contains('HDR ' + ACCT_NAME));
    }

    @IsTest
    static void renderEmail_relatedTable_repeatsRowsAndRendersGrandchildSection() {
        User u = WeaveTestHelper.getTestUser();
        WeaveEmailTemplateRenderer.RenderedEmailDTO dto;
        System.runAs(u) {
            dto = WeaveEmailTemplateRenderer.renderEmail(templateId('Renderer Main'), acctId());
        }
        String html = dto.htmlBody;
        System.assert(html.contains('ROW-Alpha'), 'First child row rendered.');
        System.assert(html.contains('ROW-Bravo'), 'Second child row rendered.');
        System.assert(html.indexOf('ROW-Alpha') < html.indexOf('ROW-Bravo'), 'Query ORDER BY preserved.');
        System.assertEquals(1, html.countMatches('<thead><tr><th>Name</th></tr></thead>'), 'Table header emitted once.');
        // Grandchild (Case) section table rendered for Alpha only
        System.assert(html.contains('Alpha Case One'), 'Grandchild section should contain the case subject.');
        System.assert(html.contains('<th style="border:1px solid #ddd;padding:4px;text-align:left;">Subject</th>'),
            'Simple table header should be built for grandchild rows.');
        // Component without linked query contributes nothing
        System.assert(!html.contains('NOQUERY'), 'Related Table with no linked query renders empty.');
    }

    @IsTest
    static void renderEmail_multiLevelGrouping_nestsHeadersAndSubtotals() {
        User u = WeaveTestHelper.getTestUser();
        WeaveEmailTemplateRenderer.RenderedEmailDTO dto;
        System.runAs(u) {
            dto = WeaveEmailTemplateRenderer.renderEmail(templateId('Renderer Grouping'), acctId());
        }
        String html = dto.htmlBody;
        System.assert(html.contains('STATE:CA'), 'Outer group heading for CA missing.');
        System.assert(html.contains('STATE:NY'), 'Outer group heading for NY missing.');
        System.assert(html.contains('COUNTRY:USA'), 'Inner group heading for USA missing.');
        System.assert(html.contains('COUNTRY:Mexico'), 'Inner group heading for Mexico missing.');
        System.assert(html.contains('CNT2:2'), 'Inner subtotal for CA/USA should count 2 rows.');
        System.assert(html.contains('CNT1:3'), 'Outer subtotal for CA should count 3 rows (2 USA + 1 Mexico).');
        System.assert(html.contains('CNT1:1'), 'Outer subtotal for NY should count 1 row.');
        System.assert(
            html.contains('Charlie') && html.contains('Delta') && html.contains('Echo') && html.contains('Foxtrot'),
            'All grouped data rows should still render.'
        );
        System.assert(!html.contains('data-weave-group'), 'Group markers must never leak into rendered output.');
        // The CA group (with its nested USA/Mexico headings and both subtotals) must close
        // — via its own CNT1 subtotal — before the NY group starts.
        System.assert(html.indexOf('STATE:NY') > html.indexOf('CNT1:3'), 'Outer subtotal must close the CA group before NY starts.');
    }

    @IsTest
    static void renderEmail_legacySingleLevelGrouping_stillRendersHeaderAndSubtotal() {
        User u = WeaveTestHelper.getTestUser();
        WeaveEmailTemplateRenderer.RenderedEmailDTO dto;
        System.runAs(u) {
            dto = WeaveEmailTemplateRenderer.renderEmail(templateId('Renderer GroupLegacy'), acctId());
        }
        String html = dto.htmlBody;
        System.assert(html.contains('STATE:CA'), 'Legacy group heading for CA missing.');
        System.assert(html.contains('STATE:NY'), 'Legacy group heading for NY missing.');
        System.assert(html.contains('CNT:3'), 'Legacy subtotal for CA should count 3 rows.');
        System.assert(html.contains('CNT:1'), 'Legacy subtotal for NY should count 1 row.');
        System.assert(!html.contains('data-weave-group'), 'Group markers must never leak into rendered output.');
    }

    @IsTest
    static void renderEmail_inlineSections_handleMatchUnknownAndMissingRow() {
        User u = WeaveTestHelper.getTestUser();
        WeaveEmailTemplateRenderer.RenderedEmailDTO dto;
        System.runAs(u) {
            dto = WeaveEmailTemplateRenderer.renderEmail(templateId('Renderer Main'), acctId());
        }
        String html = dto.htmlBody;
        System.assert(html.contains('INLINE-Alpha') && html.contains('INLINE-Bravo'), 'Inline section repeats row per record.');
        System.assert(!html.contains('{{Section.'), 'No unresolved section tags should remain.');
        System.assert(html.contains('KEEP-ROW'), 'Unknown section key is stripped; row template stays.');
        System.assert(html.contains('no rows here'), 'Section tag with no row template is stripped.');
    }

    @IsTest
    static void renderEmail_signerBlockStrippedWhenNoSigners() {
        User u = WeaveTestHelper.getTestUser();
        WeaveEmailTemplateRenderer.RenderedEmailDTO dto;
        System.runAs(u) {
            dto = WeaveEmailTemplateRenderer.renderEmail(templateId('Renderer Main'), acctId());
        }
        System.assert(!dto.htmlBody.contains('{{#Signers}}'), 'Signer block removed.');
        System.assert(dto.htmlBody.contains('SIGNER-AFTER'), 'Content around the signer block remains.');
    }

    // ── renderEmail: draft / preview and guard clauses ────────────────────────

    @IsTest
    static void renderEmail_draftTemplate_enforceActiveThrows() {
        User u = WeaveTestHelper.getTestUser();
        Id tid = templateId('Renderer Draft');
        Id rid = acctId();
        Boolean threw = false;
        System.runAs(u) {
            try {
                WeaveEmailTemplateRenderer.renderEmail(tid, rid);
            } catch (AuraHandledException e) {
                threw = true;
            }
        }
        System.assert(threw, 'Inactive template must be rejected when enforceActive is true.');
    }

    @IsTest
    static void renderEmail_draftTemplate_previewRendersAndSkipsInactiveBrand() {
        User u = WeaveTestHelper.getTestUser();
        WeaveEmailTemplateRenderer.RenderedEmailDTO dto;
        System.runAs(u) {
            dto = WeaveEmailTemplateRenderer.renderEmail(templateId('Renderer Draft'), acctId(), false);
        }
        System.assertEquals('Draft Subject', dto.subject);
        System.assert(dto.htmlBody.contains('DRAFT-BODY'), 'Draft body rendered in preview mode.');
        System.assert(dto.htmlBody.contains('inactive-hdr'), 'Inactive brand still applied when not enforcing active.');
        // Related table whose query lacks a lookup field renders nothing
        System.assert(!dto.htmlBody.contains('<td>x</td>'));
    }

    @IsTest
    static void renderEmail_nullArguments_throw() {
        User u = WeaveTestHelper.getTestUser();
        Id tid = templateId('Renderer Main');
        Id rid = acctId();
        Integer thrown = 0;
        System.runAs(u) {
            try { WeaveEmailTemplateRenderer.renderEmail(null, rid); } catch (AuraHandledException e) { thrown++; }
            try { WeaveEmailTemplateRenderer.renderEmail(tid, null); } catch (AuraHandledException e) { thrown++; }
            try { WeaveEmailTemplateRenderer.renderCanvas(null, rid); } catch (AuraHandledException e) { thrown++; }
            try { WeaveEmailTemplateRenderer.renderCanvas(tid, null); } catch (AuraHandledException e) { thrown++; }
        }
        System.assertEquals(4, thrown, 'Every null Id guard should throw.');
    }

    @IsTest
    static void renderEmail_missingTemplate_throws() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c tmp = new Weave_Template_Config__c(
            Name = 'Temp', Status__c = 'Active', Parent_Object_API_Name__c = 'Account', Subject_Template__c = 's'
        );
        Id rid = acctId();
        Id deletedId;
        System.runAs(u) {
            insert tmp;
            deletedId = tmp.Id;
            delete tmp;
        }
        Integer thrown = 0;
        System.runAs(u) {
            try { WeaveEmailTemplateRenderer.renderEmail(deletedId, rid); } catch (AuraHandledException e) { thrown++; }
            try { WeaveEmailTemplateRenderer.renderEmail(deletedId, rid, false); } catch (AuraHandledException e) { thrown++; }
        }
        System.assertEquals(2, thrown, 'Missing template should throw for active and preview paths.');
    }

    @IsTest
    static void renderEmail_invalidParentObject_throws() {
        User u = WeaveTestHelper.getTestUser();
        Id tid = templateId('Renderer BadObject');
        Id rid = acctId();
        Integer thrown = 0;
        System.runAs(u) {
            try { WeaveEmailTemplateRenderer.renderEmail(tid, rid); } catch (Exception e) { thrown++; }
            try { WeaveEmailTemplateRenderer.renderEmail(tid, rid, false); } catch (Exception e) { thrown++; }
        }
        System.assertEquals(2, thrown, 'Invalid parent object should be rejected in both modes.');
    }

    // ── renderCanvas ──────────────────────────────────────────────────────────

    @IsTest
    static void renderCanvas_buildsPagesWithBrandWrappers() {
        User u = WeaveTestHelper.getTestUser();
        WeaveEmailTemplateRenderer.RenderedEmailDTO dto;
        System.runAs(u) {
            dto = WeaveEmailTemplateRenderer.renderCanvas(templateId('Renderer Canvas'), acctId());
        }
        String html = dto.htmlBody;
        System.assertEquals('Canvas ' + ACCT_NAME, dto.subject);
        System.assert(html.contains('CANVAS-P1 ' + ACCT_NAME), 'Page 1 component rendered with merge tags.');
        System.assert(html.contains('CANVAS-P2'), 'Page 2 component rendered.');
        System.assert(html.contains('weave-page-break'), 'Page break inserted between pages.');
        // Pdf_Page_Size__c / Page_Orientation__c are the unified page-geometry fields — the same
        // ones WeavePdfService.resolvePageSizeProperty() reads — so A4 Landscape here (8.27x11.69
        // portrait, swapped) must match what the PDF path would also produce for this template.
        System.assert(html.contains('width:11.69in;height:8.27in'), 'A4 landscape applied. Got: ' + html.left(300));
        // Absolute positioning from coordinates; defaults on page 2
        // Decimal formatting depends on field scale (e.g. "1" vs "1.00"), so match prefixes only.
        System.assert(html.contains('position:absolute;left:1') && html.contains('in;top:2') && html.contains('in;width:3'),
            'Explicit canvas box style applied. Got: ' + html.left(900));
        System.assert(html.contains('position:absolute;left:0') && html.contains('in;top:0') && html.contains('in;width:1'),
            'Default canvas box style applied.');
        // Brand wrapped in PDF header/footer classes
        System.assert(html.contains('<div class="weave-pdf-header">'), 'Brand header wrapped.');
        System.assert(html.contains('<div class="weave-pdf-footer">'), 'Brand footer wrapped.');
    }

    @IsTest
    static void renderCanvas_blankSubject_fallsBackToTemplateName_defaultsLetterPortrait() {
        User u = WeaveTestHelper.getTestUser();
        WeaveEmailTemplateRenderer.RenderedEmailDTO dto;
        System.runAs(u) {
            dto = WeaveEmailTemplateRenderer.renderCanvas(templateId('Renderer Canvas NoSubject'), acctId());
        }
        System.assertEquals('Renderer Canvas NoSubject', dto.subject, 'Blank subject falls back to template name.');
        System.assert(dto.htmlBody.contains('CANVAS-NS'));
        System.assert(dto.htmlBody.contains('width:8.5in;height:11.0in'), 'Letter portrait default.');
        System.assert(!dto.htmlBody.contains('weave-pdf-header'), 'No brand means no header wrapper.');
    }

    @IsTest
    static void renderCanvas_noCanvasComponents_fallsBackToEmailRendering() {
        User u = WeaveTestHelper.getTestUser();
        WeaveEmailTemplateRenderer.RenderedEmailDTO dto;
        System.runAs(u) {
            dto = WeaveEmailTemplateRenderer.renderCanvas(templateId('Renderer Main'), acctId());
        }
        System.assert(dto.htmlBody.contains('BODY ' + ACCT_NAME), 'Falls back to the email renderer when no canvas components exist.');
    }

    // ── resolveSignerBlock (pure) ─────────────────────────────────────────────

    @IsTest
    static void resolveSignerBlock_blankOrNoBlock_returnsInput() {
        System.assertEquals(null, WeaveEmailTemplateRenderer.resolveSignerBlock(null, null));
        System.assertEquals('', WeaveEmailTemplateRenderer.resolveSignerBlock('', null));
        System.assertEquals('<p>plain</p>', WeaveEmailTemplateRenderer.resolveSignerBlock('<p>plain</p>', null));
    }

    @IsTest
    static void resolveSignerBlock_repeatsPerSignerAndEscapesHtml() {
        Weave_Signer__c s1 = new Weave_Signer__c(
            Name = 'Ann <b>', Role__c = 'Buyer', Email__c = 'ann@example.com',
            Status__c = 'Signed', Signed_At__c = Datetime.newInstance(2026, 1, 15, 14, 30, 0), IP_Address__c = '1.2.3.4'
        );
        Weave_Signer__c s2 = new Weave_Signer__c(Name = 'Bob', Role__c = null, Email__c = null, Status__c = 'Pending');
        String tpl = 'A{{#Signers}}[{{Name}}|{{Role}}|{{Email}}|{{Status}}|{{SignedDate}}|{{IP}}]{{/Signers}}Z';

        String withSigners = WeaveEmailTemplateRenderer.resolveSignerBlock(tpl, new List<Weave_Signer__c>{ s1, s2 });
        System.assert(withSigners.startsWith('A[Ann &lt;b&gt;|Buyer|ann@example.com|Signed|'), 'First signer rendered and escaped: ' + withSigners);
        System.assert(withSigners.contains('Jan 15, 2026'), 'Signed date formatted.');
        System.assert(withSigners.contains('|1.2.3.4]'), 'IP rendered.');
        System.assert(withSigners.contains('[Bob|||Pending||]'), 'Null fields render as empty strings. Got: ' + withSigners);
        System.assert(withSigners.endsWith('Z'));

        System.assertEquals('AZ', WeaveEmailTemplateRenderer.resolveSignerBlock(tpl, null), 'No signers strips the block.');
        System.assertEquals('AZ', WeaveEmailTemplateRenderer.resolveSignerBlock(tpl, new List<Weave_Signer__c>()), 'Empty signers strips the block.');
    }

    // ── Brand Rule resolution + ActiveBrand (Phase 4 consistency audit: §4, §8) ─

    /**
     * One record, two Brand Rules, one Default Brand: confirms renderEmail resolves through
     * WeaveBrandService.resolveBrandForRecord — the single method both the email path (here)
     * and the PDF path (WeavePdfService, via RenderedEmailDTO.resolvedBrandId) consume — so
     * the two channels can never disagree about which brand a given record renders with.
     * Also exercises a component's Visibility_Condition__c branching on {{ActiveBrand}}.
     */
    @IsTest
    static void renderEmail_brandRuleResolution_andActiveBrandVisibility() {
        Id templateId;
        Id matchingAcctId;
        Id nonMatchingAcctId;
        Id defaultBrandId;
        Id ruleBrandId;

        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            Weave_Brand__c defaultBrand = new Weave_Brand__c(
                Name = 'Audit Default Brand', API_Name__c = 'audit_default_brand', Status__c = 'Active',
                Header_HTML__c = '<div class="default-hdr">Default</div>'
            );
            Weave_Brand__c ruleBrand = new Weave_Brand__c(
                Name = 'Audit Rule Brand', API_Name__c = 'audit_rule_brand', Status__c = 'Active',
                Header_HTML__c = '<div class="rule-hdr">Rule</div>'
            );
            insert new List<Weave_Brand__c>{ defaultBrand, ruleBrand };
            defaultBrandId = defaultBrand.Id;
            ruleBrandId = ruleBrand.Id;

            Weave_Template_Config__c t = new Weave_Template_Config__c(
                Name = 'Renderer Brand Rule Audit', Status__c = 'Active', Parent_Object_API_Name__c = 'Account',
                Subject_Template__c = 'Audit {{Parent.Name}}', Brand__c = defaultBrandId
            );
            insert t;
            templateId = t.Id;

            insert new Weave_Template_Brand_Rule__c(
                Weave_Template_Config__c = templateId, Brand__c = ruleBrandId,
                Condition__c = 'Industry == \'Healthcare\'', Display_Order__c = 1
            );

            // Visible only when the rule-matched brand ("audit_rule_brand") is active.
            insert comp(templateId, 'Body', 1, 'Text',
                '<span class="rule-only">RULE-BRAND-ONLY</span>');
            Weave_Template_Component__c conditional = comp(templateId, 'Body', 2, 'Text',
                '<span class="cond">CONDITIONAL</span>');
            conditional.Visibility_Condition__c = 'ActiveBrand == \'audit_rule_brand\'';
            insert conditional;

            Account matching = new Account(Name = 'Audit Healthcare Acct', Industry = 'Healthcare');
            Account nonMatching = new Account(Name = 'Audit Other Acct', Industry = 'Technology');
            insert new List<Account>{ matching, nonMatching };
            matchingAcctId = matching.Id;
            nonMatchingAcctId = nonMatching.Id;
        }

        WeaveEmailTemplateRenderer.RenderedEmailDTO matchedDto;
        WeaveEmailTemplateRenderer.RenderedEmailDTO unmatchedDto;
        System.runAs(u) {
            matchedDto = WeaveEmailTemplateRenderer.renderEmail(templateId, matchingAcctId);
            unmatchedDto = WeaveEmailTemplateRenderer.renderEmail(templateId, nonMatchingAcctId);
        }

        // The record whose Industry matches the rule resolves to the rule's brand, not the default.
        System.assertEquals(ruleBrandId, matchedDto.resolvedBrandId, 'Rule-matched record resolves to the rule brand.');
        System.assert(matchedDto.htmlBody.contains('rule-hdr'), 'Rule brand header rendered: ' + matchedDto.htmlBody);
        System.assert(!matchedDto.htmlBody.contains('default-hdr'), 'Default brand header did not also render.');
        System.assert(matchedDto.htmlBody.contains('CONDITIONAL'), 'ActiveBrand-conditioned component shows for the matched brand.');

        // The non-matching record falls back to the template's configured Default Brand.
        System.assertEquals(defaultBrandId, unmatchedDto.resolvedBrandId, 'Non-matching record falls back to the Default Brand.');
        System.assert(unmatchedDto.htmlBody.contains('default-hdr'), 'Default brand header rendered: ' + unmatchedDto.htmlBody);
        System.assert(!unmatchedDto.htmlBody.contains('rule-hdr'), 'Rule brand header did not render for the non-matching record.');
        System.assert(!unmatchedDto.htmlBody.contains('CONDITIONAL'), 'ActiveBrand-conditioned component hides for the default brand.');

        // Both records' unconditional component rendered regardless of which brand won.
        System.assert(matchedDto.htmlBody.contains('RULE-BRAND-ONLY') && unmatchedDto.htmlBody.contains('RULE-BRAND-ONLY'),
            'Unconditional content renders the same either way.');

        // The same resolution WeavePdfService consumes via RenderedEmailDTO.resolvedBrandId —
        // calling the shared resolver directly for the same template/record must agree with
        // what renderEmail already resolved, so the email and PDF channels can never diverge.
        System.runAs(u) {
            Account matchingRecord = [SELECT Id, Industry FROM Account WHERE Id = :matchingAcctId];
            Id independentlyResolved = WeaveBrandService.resolveBrandForRecord(templateId, defaultBrandId, matchingRecord);
            System.assertEquals(matchedDto.resolvedBrandId, independentlyResolved,
                'The shared resolver, called directly, agrees with what renderEmail already resolved.');
        }
    }
}
