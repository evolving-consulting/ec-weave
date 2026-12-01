@SuppressWarnings('PMD.ApexDoc,PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveHtmlPolicyCoverageTest {

    @TestSetup
    static void makeData() {
        WeaveTestHelper.insertTestUser();
    }

    private static Boolean isRejected(String html) {
        try {
            DceHtmlPolicy.assertSafeTemplateHtml(html, 'Body');
            return false;
        } catch (AuraHandledException e) {
            return true;
        }
    }

    @IsTest
    static void assertSafe_allowsBlankAndEmailSafeMarkup() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            DceHtmlPolicy.assertSafeTemplateHtml(null, 'Body');
            DceHtmlPolicy.assertSafeTemplateHtml('   ', 'Body');
            DceHtmlPolicy.assertSafeUserHtml(null);
            DceHtmlPolicy.assertSafeUserHtml(
                '<table><tr><td colspan="2" style="color:#333">Tom &amp; Jerry &#39;s {{Parent.Name}}</td></tr></table>'
            );
            DceHtmlPolicy.assertSafeTemplateHtml('<p>Hello</p>', null);
            Test.stopTest();
            Assert.isTrue(true, 'Safe markup must not throw.');
        }
    }

    @IsTest
    static void assertSafe_rejectsEveryProhibitedTag() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            List<String> tags = new List<String>{
                'script', 'iframe', 'object', 'embed', 'form', 'input', 'button',
                'svg', 'math', 'video', 'audio', 'base', 'link',
                'style', 'noscript', 'template', 'details', 'summary', 'dialog',
                'meta', 'picture', 'source', 'head', 'html'
            };

            Integer rejected = 0;
            Test.startTest();
            for (String tag : tags) {
                if (isRejected('<' + tag + '>x</' + tag + '>')) {
                    rejected++;
                }
            }
            Boolean spacedTag = isRejected('< SCRIPT src=x>');
            Test.stopTest();

            Assert.areEqual(tags.size(), rejected, 'All prohibited tags must be rejected.');
            Assert.isTrue(spacedTag, 'Whitespace and case variants must be rejected.');
        }
    }

    @IsTest
    static void assertSafe_rejectsActiveContentPatterns() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            List<String> unsafe = new List<String>{
                '<p onclick="a()">x</p>',
                '<img src=x onerror=alert(1)>',
                '<a href="javascript:alert(1)">x</a>',
                '<a href="JaVaScRiPt : alert(1)">x</a>',
                '<a href="vbscript:msgbox(1)">x</a>',
                '<a href="data:text/html;base64,AAAA">x</a>',
                '<p srcdoc="x">x</p>',
                '<p style="width:expression(alert(1))">x</p>',
                '<p style="background:url(\'javascript:alert(1)\')">x</p>',
                '<p style="@import \'x.css\'">x</p>',
                '<p style="background:url(https://evil.example/x.png)">x</p>',
                '<p style="-moz-binding:url(x)">x</p>',
                '<p style="behavior:url(x.htc)">x</p>',
                '<a href="&#106;avascript:alert(1)">x</a>',
                'Text with null \u0000 byte'
            };

            Integer rejected = 0;
            Test.startTest();
            for (String html : unsafe) {
                if (isRejected(html)) {
                    rejected++;
                }
            }
            Boolean userHtmlRejected = false;
            try {
                DceHtmlPolicy.assertSafeUserHtml('<script>alert(1)</script>');
            } catch (AuraHandledException e) {
                userHtmlRejected = true;
            }
            Test.stopTest();

            Assert.areEqual(unsafe.size(), rejected, 'Every active-content pattern must be rejected.');
            Assert.isTrue(userHtmlRejected, 'User HTML must be validated with the same policy.');
        }
    }

    @IsTest
    static void sanitizeRichTextHtml_handlesBlankInput() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            String nullResult = DceHtmlPolicy.sanitizeRichTextHtml(null);
            String emptyResult = DceHtmlPolicy.sanitizeRichTextHtml('');
            String spacesResult = DceHtmlPolicy.sanitizeRichTextHtml('   ');
            Test.stopTest();

            Assert.areEqual('', nullResult);
            Assert.areEqual('', emptyResult);
            Assert.areEqual('   ', spacesResult);
        }
    }

    @IsTest
    static void sanitizeRichTextHtml_stripsUnsafeAttributesAndKeepsSafeOnes() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            String paragraph = DceHtmlPolicy.sanitizeRichTextHtml(
                '<p class="intro" style="color:red" data-x=\'1\' id=main>Hello</p>'
            );
            String image = DceHtmlPolicy.sanitizeRichTextHtml(
                '<img src="https://cdn.example.com/a.png" alt="Logo" width="10" height="5" class="x" loading=lazy />'
            );
            String anchor = DceHtmlPolicy.sanitizeRichTextHtml(
                '<a href="https://example.com" target="_blank" rel="noopener">Link</a>'
            );
            String cell = DceHtmlPolicy.sanitizeRichTextHtml(
                '<table><tr><td colspan="2" rowspan=\'3\' align="left">Cell</td></tr></table><br/>'
            );
            String plain = DceHtmlPolicy.sanitizeRichTextHtml('Just text, no tags.');
            Test.stopTest();

            Assert.isFalse(paragraph.contains('class='), paragraph);
            Assert.isFalse(paragraph.contains('style='), paragraph);
            Assert.isFalse(paragraph.contains('data-x'), paragraph);
            Assert.isFalse(paragraph.contains('id='), paragraph);
            Assert.isTrue(paragraph.contains('Hello'), paragraph);

            Assert.isTrue(image.contains('src="https://cdn.example.com/a.png"'), image);
            Assert.isTrue(image.contains('alt="Logo"'), image);
            Assert.isTrue(image.contains('width="10"'), image);
            Assert.isTrue(image.contains('height="5"'), image);
            Assert.isFalse(image.contains('class='), image);
            Assert.isFalse(image.contains('loading'), image);

            Assert.isTrue(anchor.contains('href="https://example.com"'), anchor);
            Assert.isFalse(anchor.contains('target='), anchor);
            Assert.isFalse(anchor.contains('rel='), anchor);

            Assert.isTrue(cell.contains('colspan="2"'), cell);
            Assert.isTrue(cell.contains('rowspan=\'3\''), cell);
            Assert.isFalse(cell.contains('align='), cell);
            Assert.isTrue(cell.contains('<br/>'), cell);

            Assert.areEqual('Just text, no tags.', plain);
        }
    }

    @IsTest
    static void sanitizeRichTextHtml_throwsForExecutableContent() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Boolean thrown = false;
            Test.startTest();
            try {
                DceHtmlPolicy.sanitizeRichTextHtml('<p onclick="alert(1)">x</p>');
            } catch (AuraHandledException e) {
                thrown = true;
            }
            Test.stopTest();
            Assert.isTrue(thrown, 'Rich text with executable content must be rejected.');
        }
    }
}
