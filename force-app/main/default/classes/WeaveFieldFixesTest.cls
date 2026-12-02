@IsTest
private class WeaveFieldFixesTest {
    private static GenericMergeFieldResolver.MergeContext ctxFor(Account a) {
        GenericMergeFieldResolver.MergeContext ctx = new GenericMergeFieldResolver.MergeContext();
        ctx.parentRecord = a;
        return ctx;
    }

    @IsTest
    static void failReturnsAuraExceptionInAuraContext() {
        WeaveErrors.forceAuraContext = true;
        Exception e = WeaveErrors.fail('boom');
        Assert.isTrue(e instanceof AuraHandledException);
        Assert.areEqual('boom', e.getMessage());
    }

    @IsTest
    static void failReturnsCatchableExceptionOutsideAura() {
        WeaveErrors.forceAuraContext = false;
        try {
            throw WeaveErrors.fail('flow failure');
        } catch (WeaveErrors.WeaveException e) {
            Assert.areEqual('flow failure', e.getMessage());
        }
    }

    @IsTest
    static void sendActionReturnsErrorMessageInsteadOfThrowing() {
        WeaveErrors.forceAuraContext = false;
        WeaveSendEmailAction.SendRequest req = new WeaveSendEmailAction.SendRequest();
        List<WeaveSendEmailAction.SendResult> results = WeaveSendEmailAction.sendEmail(
            new List<WeaveSendEmailAction.SendRequest>{ req }
        );
        Assert.areEqual(1, results.size());
        Assert.isFalse(results[0].success);
    }

    @IsTest
    static void lowercaseIfAndUnlessAreResolved() {
        Account a = new Account(Name = 'Acme');
        GenericMergeFieldResolver.MergeContext ctx = ctxFor(a);
        Assert.areEqual('Y', GenericMergeFieldResolver.resolveConditionals('{{#if Parent.Name}}Y{{/if}}', ctx));
        Assert.areEqual('', GenericMergeFieldResolver.resolveConditionals('{{#unless Parent.Name}}Y{{/unless}}', ctx));
        Assert.areEqual('N', GenericMergeFieldResolver.resolveConditionals('{{#unless Parent.Name}}Y{{:else}}N{{/unless}}', ctx));
        Assert.areEqual('Y', GenericMergeFieldResolver.resolveConditionals('{{#IF Parent.Name}}Y{{:else}}N{{/IF}}', ctx));
    }

    @IsTest
    static void unlessShowsContentWhenFieldBlank() {
        GenericMergeFieldResolver.MergeContext ctx = ctxFor(new Account(Name = 'Acme', Description = null));
        Assert.areEqual('empty', GenericMergeFieldResolver.resolveConditionals('{{#unless Parent.Description}}empty{{/unless}}', ctx));
    }

    @IsTest
    static void segmentFilterRejectsParenthesisBreakout() {
        WeaveErrors.forceAuraContext = true;
        WeaveRecipientSegmentController.assertBalancedFilter('Email != null AND (Name = \'a)\')');
        for (String bad : new List<String>{ 'Email != null) OR (Id != null', '(Email != null', 'Name = \'x\'; DELETE', 'Name = \'x' }) {
            try {
                WeaveRecipientSegmentController.assertBalancedFilter(bad);
                Assert.fail('Expected rejection for: ' + bad);
            } catch (AuraHandledException e) {
                Assert.isNotNull(e.getMessage());
            }
        }
    }

    @IsTest
    static void caseAndWorkOrderHaveNoNameField() {
        Assert.isFalse(GenericDynamicQueryService.isValidField('Case', 'Name'));
        Assert.isTrue(GenericDynamicQueryService.isValidField('Account', 'Name'));
    }

    @IsTest
    static void nameFieldIsResolvedFromSchema() {
        Assert.areEqual('Name', GenericDynamicQueryService.getNameFieldApiName('Account'));
        Assert.areEqual('CaseNumber', GenericDynamicQueryService.getNameFieldApiName('Case'));
        Assert.isNull(GenericDynamicQueryService.getNameFieldApiName('Not_An_Object__c'));
        Assert.isTrue(GenericDynamicQueryService.isReadableField('Account', 'OwnerId'));
        Assert.isFalse(GenericDynamicQueryService.isReadableField('Case', 'Name'));
    }

    @IsTest
    static void parentNameMergeTagFallsBackToObjectNameField() {
        Case c = new Case(Subject = 'Printer down');
        insert c;
        Case loaded = [SELECT Id, CaseNumber FROM Case WHERE Id = :c.Id];
        GenericMergeFieldResolver.MergeContext ctx = new GenericMergeFieldResolver.MergeContext();
        ctx.parentRecord = loaded;
        String out = GenericMergeFieldResolver.resolveTemplate('Case {{Parent.Name}}', ctx);
        Assert.isTrue(out.contains(loaded.CaseNumber), 'Expected CaseNumber fallback but got: ' + out);
    }
}
