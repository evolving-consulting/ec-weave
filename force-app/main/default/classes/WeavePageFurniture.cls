/**
 * Page furniture — the header and footer that belong to the *page*, not to the document flow.
 *
 * An author marks them anywhere in any component's HTML, or in the brand header/footer:
 *
 *     {{#PageHeader}}<table>…letterhead…</table>{{/PageHeader}}
 *     {{#PageFooter}}<div>CREDIT | ACME CORP</div>{{/PageFooter}}
 *
 * extract() lifts those blocks out of wherever they were authored and returns them separately
 * from the remaining body. The renderer then re-emits them wrapped in HEADER_CLASS /
 * FOOTER_CLASS divs: header first, footer last.
 *
 * That single piece of HTML then behaves correctly in both output channels:
 *  - Email: the divs are ordinary block elements in the right flow order, so the header reads
 *    at the top of the message and the footer at the bottom. Mail clients ignore position:fixed.
 *  - PDF: WeavePdfService's stylesheet makes both divs fixed and reserves @page margins for
 *    them, so they sit in the page margin and repeat on every page instead of floating in the
 *    middle of the content where the body happened to stop.
 *
 * Without the block tags nothing changes: a template that never writes them renders exactly as
 * it did before, with the brand header and footer inline at the top and bottom of the document.
 */
@SuppressWarnings('PMD.IfStmtsMustUseBraces,PMD.IfElseStmtsMustUseBraces,PMD.ApexDoc')
public with sharing class WeavePageFurniture {

    /** Wrapper class the PDF stylesheet pins to the top margin of every page. */
    public static final String HEADER_CLASS = 'weave-pdf-header';
    /** Wrapper class the PDF stylesheet pins to the bottom margin of every page. */
    public static final String FOOTER_CLASS = 'weave-pdf-footer';

    /**
     * Default page-margin reservation, in inches, when the brand leaves the height blank.
     * A header or footer taller than its reservation overlaps the body, which is why the
     * brand exposes Header_Height_In__c / Footer_Height_In__c as an override.
     */
    public static final Decimal DEFAULT_HEADER_HEIGHT_IN = 1.0;
    public static final Decimal DEFAULT_FOOTER_HEIGHT_IN = 0.75;

    private static final Pattern HEADER_BLOCK =
        Pattern.compile('(?is)\\{\\{#\\s*PageHeader\\s*\\}\\}(.*?)\\{\\{/\\s*PageHeader\\s*\\}\\}');
    private static final Pattern FOOTER_BLOCK =
        Pattern.compile('(?is)\\{\\{#\\s*PageFooter\\s*\\}\\}(.*?)\\{\\{/\\s*PageFooter\\s*\\}\\}');

    /** What extract() found: the body with the blocks removed, plus their contents. */
    public class Parts {
        public String body { get; set; }
        public String header { get; set; }
        public String footer { get; set; }

        public Parts(String body, String header, String footer) {
            this.body = body == null ? '' : body;
            this.header = header == null ? '' : header;
            this.footer = footer == null ? '' : footer;
        }

        public Boolean hasHeader() { return String.isNotBlank(this.header); }
        public Boolean hasFooter() { return String.isNotBlank(this.footer); }
    }

    /**
     * Pulls every {{#PageHeader}} / {{#PageFooter}} block out of html.
     *
     * Multiple blocks of the same kind concatenate in document order — a brand that declares a
     * letterhead and a component that adds a run of contact details both end up in the header,
     * in the order they were authored.
     */
    public static Parts extract(String html) {
        if (String.isBlank(html) || !html.contains('{{#')) {
            return new Parts(html, '', '');
        }

        List<String> headerParts = new List<String>();
        String body = collect(html, HEADER_BLOCK, headerParts);

        List<String> footerParts = new List<String>();
        body = collect(body, FOOTER_BLOCK, footerParts);

        return new Parts(body, String.join(headerParts, ''), String.join(footerParts, ''));
    }

    /** Removes every match of pattern from html, appending each block's inner HTML to sink. */
    private static String collect(String html, Pattern pattern, List<String> sink) {
        Matcher m = pattern.matcher(html);
        List<String> remaining = new List<String>();
        Integer cursor = 0;
        Boolean matched = false;
        while (m.find()) {
            matched = true;
            remaining.add(html.substring(cursor, m.start()));
            String blockContent = m.group(1);
            if (String.isNotBlank(blockContent)) sink.add(blockContent);
            cursor = m.end();
        }
        if (!matched) return html;
        remaining.add(html.substring(cursor));
        return String.join(remaining, '');
    }

    /**
     * Assembles the final document: header div, body, footer div.
     *
     * The footer goes last so that email — which ignores the fixed positioning — reads in the
     * right order. In PDF both divs leave the flow, so their position in the markup is moot.
     */
    public static String assemble(Parts parts) {
        if (parts == null) return '';
        String out = '';
        if (parts.hasHeader()) out += '<div class="' + HEADER_CLASS + '">' + parts.header + '</div>';
        out += parts.body;
        if (parts.hasFooter()) out += '<div class="' + FOOTER_CLASS + '">' + parts.footer + '</div>';
        return out;
    }

    /** True when html carries a pinned header div (i.e. the PDF must reserve a top margin). */
    public static Boolean hasPinnedHeader(String html) {
        return String.isNotBlank(html) && html.contains('class="' + HEADER_CLASS + '"');
    }

    /** True when html carries a pinned footer div (i.e. the PDF must reserve a bottom margin). */
    public static Boolean hasPinnedFooter(String html) {
        return String.isNotBlank(html) && html.contains('class="' + FOOTER_CLASS + '"');
    }

    /**
     * Moves the footer div to the front of the document, for the PDF path only.
     *
     * assemble() puts the footer last because email reads the markup in order. A CSS running
     * element, though, is only available to a page from the point it appears in the document,
     * so a footer written last prints on the last page alone. Moving it to the front makes it
     * available from page 1; it leaves the flow either way, so its position stops mattering
     * once the stylesheet claims it.
     *
     * Only the block assemble() wrote is moved: it is the tail of the string by construction.
     */
    public static String hoistFooterForPdf(String html) {
        if (!hasPinnedFooter(html)) return html;
        String open = '<div class="' + FOOTER_CLASS + '">';
        Integer start = html.lastIndexOf(open);
        if (start < 0 || !html.endsWith('</div>')) return html;
        return html.substring(start) + html.substring(0, start);
    }

    /** Strips the block tags without honouring them — for plain-text and preview-only paths. */
    public static String stripTags(String html) {
        if (String.isBlank(html) || !html.contains('{{#')) return html;
        return html
            .replaceAll('(?i)\\{\\{#\\s*Page(Header|Footer)\\s*\\}\\}', '')
            .replaceAll('(?i)\\{\\{/\\s*Page(Header|Footer)\\s*\\}\\}', '');
    }
}
