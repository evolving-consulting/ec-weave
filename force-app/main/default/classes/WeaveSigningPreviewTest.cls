@IsTest
private class WeaveSigningPreviewTest {

    @IsTest
    static void ownTags_becomeClickableWithSubmitKeys() {
        String html = '<p>{{@Client:Full}} {{@Client:Initials}} {{@Client:DatePick}} {{@Client:Field:Proposal Notes}}</p>';
        String out = WeaveSignatureService.buildSigningPreview(html, 'Client');
        Assert.isTrue(out.contains('data-wv-key="client:full"'), 'Full key: ' + out);
        Assert.isTrue(out.contains('data-wv-key="client:initials"'), 'Initials key');
        Assert.isTrue(out.contains('data-wv-key="client:datepick"'), 'DatePick key');
        Assert.isTrue(out.contains('data-wv-key="proposal notes"'), 'Field key is the lower-cased label');
        Assert.isTrue(out.contains('data-wv-label="Proposal Notes"'), 'Field label kept for display');
        Assert.isFalse(out.contains('{{@'), 'No raw tags left');
    }

    @IsTest
    static void otherRolesAndAutoDate_areNotClickable() {
        String html = '{{@Vendor:Full}} {{@Client:Date}}';
        String out = WeaveSignatureService.buildSigningPreview(html, 'Client');
        Assert.isTrue(out.contains('class="wv-other">Awaiting Vendor<'), 'Other role placeholder: ' + out);
        Assert.isTrue(out.contains('class="wv-auto"'), 'Auto date placeholder');
        Assert.isFalse(out.contains('wv-tag'), 'Nothing clickable for other roles or auto date');
    }

    @IsTest
    static void signersBlockStripped_andLabelEscaped() {
        String html = '{{#Signers}}x{{/Signers}}{{@Client:Field:A<b>}}';
        String out = WeaveSignatureService.buildSigningPreview(html, 'Client');
        Assert.isFalse(out.contains('{{#Signers}}'), 'Signers block removed');
        Assert.isFalse(out.contains('<b>'), 'Label must be escaped: ' + out);
    }
}
