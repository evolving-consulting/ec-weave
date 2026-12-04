/**
 * Merge tags that resolve the same way on every template, with no parent record involved:
 * dates, the running user, the org, and PDF page numbers.
 *
 * Two entry points, because merge resolution in Weave happens in two different ways:
 *  - applyTo(MergeContext) / values() for anything that runs through GenericMergeFieldResolver
 *  - resolve(String) for the brand header/footer passes, which never see the generic resolver
 *    (WeaveEmailTemplateRenderer concatenates them into the final HTML after region assembly)
 *
 * Page.Number / Page.Count become empty spans carrying PAGE_NUMBER_CLASS / PAGE_COUNT_CLASS.
 * WeavePdfService's stylesheet fills them from the CSS page counters, so a page number can be
 * styled as ordinary markup wherever it is written — inside a pinned footer, in a badge, next
 * to other text — instead of only in the brand's Page_Number_Format__c margin box. In email
 * the spans render as nothing, which is what a page number means outside a paged medium.
 */
@SuppressWarnings('PMD.IfStmtsMustUseBraces,PMD.IfElseStmtsMustUseBraces,PMD.CyclomaticComplexity')
public with sharing class WeaveGlobalMergeTags {

    @TestVisible
    private static final String PAGE_NUMBER_TAG = 'Page.Number';
    @TestVisible
    private static final String PAGE_COUNT_TAG = 'Page.Count';
    @TestVisible
    private static final String PAGE_BREAK_TAG = 'Page.Break';

    /** Span classes the PDF stylesheet fills with counter(page) / counter(pages). */
    public static final String PAGE_NUMBER_CLASS = 'weave-page-num';
    public static final String PAGE_COUNT_CLASS = 'weave-page-count';

    /** What {{Page.Number}} and {{Page.Count}} become: an empty span for the counter to fill. */
    public static final String PAGE_NUMBER_HTML =
        '<span class="' + PAGE_NUMBER_CLASS + '"></span>';
    public static final String PAGE_COUNT_HTML =
        '<span class="' + PAGE_COUNT_CLASS + '"></span>';

    /**
     * What {{Page.Break}} becomes. The class is also named in the PDF stylesheet, but the
     * inline style is what makes the break work in render paths that do not include it.
     * Email clients ignore page-break-before, and the div has no height, so it is inert there.
     */
    public static final String PAGE_BREAK_HTML =
        '<div class="weave-page-break" style="page-break-before:always;break-before:page;"></div>';

    // {{Today.Plus30}} / {{Today.Minus7}} — the placeholder regex in GenericMergeFieldResolver
    // only accepts word characters, so offsets cannot be written as {{Today+30}}.
    private static final Pattern DATE_OFFSET = Pattern.compile('(?i)^Today\\.(Plus|Minus)(\\d{1,4})$');

    private static Map<String, String> cachedValues;

    /** Tag key (without braces) → rendered value, for injection into MergeContext.aliasValues. */
    public static Map<String, String> values() {
        if (cachedValues != null) return cachedValues;

        Map<String, String> v = new Map<String, String>();
        Date today = Date.today();
        Datetime now = Datetime.now();

        v.put('Today', today.format());
        v.put('Today.Short', now.format('M/d/yyyy'));
        v.put('Today.Long', now.format('MMMM d, yyyy'));
        v.put('Today.ISO', String.valueOf(today));
        v.put('Now', now.format());
        v.put('Now.Time', now.format('h:mm a'));
        v.put('Year', String.valueOf(today.year()));
        v.put('Month', now.format('MMMM'));

        User u = currentUser();
        if (u != null) {
            v.put('User.FirstName', blankSafe(u.FirstName));
            v.put('User.LastName', blankSafe(u.LastName));
            v.put('User.FullName', blankSafe(u.Name));
            v.put('User.Name', blankSafe(u.Name));
            v.put('User.Email', blankSafe(u.Email));
            v.put('User.Phone', blankSafe(u.Phone));
            v.put('User.Title', blankSafe(u.Title));
            v.put('User.Address', formatAddress(u));
        }

        Organization o = currentOrg();
        if (o != null) {
            v.put('Org.Name', blankSafe(o.Name));
            v.put('Org.Id', String.valueOf(o.Id));
            v.put('Org.Address', formatAddress(o));
        }

        // Empty spans the PDF stylesheet fills from the page counters. Nothing to resolve here:
        // only the renderer knows what page a line of HTML landed on.
        v.put(PAGE_NUMBER_TAG, PAGE_NUMBER_HTML);
        v.put(PAGE_COUNT_TAG, PAGE_COUNT_HTML);
        // A page break, unlike a page number, is ordinary markup and works inline.
        v.put(PAGE_BREAK_TAG, PAGE_BREAK_HTML);

        cachedValues = v;
        return cachedValues;
    }

    /** Every global tag key, for merge-field validation and UI listings. */
    public static Set<String> tagKeys() {
        return values().keySet();
    }

    /** True for any tag this class owns, including the {{Today.PlusN}} offsets. */
    public static Boolean isGlobalTag(String key) {
        if (String.isBlank(key)) return false;
        String trimmed = key.trim();
        if (values().containsKey(trimmed)) return true;
        return DATE_OFFSET.matcher(trimmed).matches();
    }

    /** Merges the global tags into a context's aliasValues without clobbering existing entries. */
    public static void applyTo(GenericMergeFieldResolver.MergeContext ctx) {
        if (ctx == null) return;
        if (ctx.aliasValues == null) ctx.aliasValues = new Map<String, String>();
        for (String key : values().keySet()) {
            if (!ctx.aliasValues.containsKey(key)) ctx.aliasValues.put(key, values().get(key));
        }
    }

    /**
     * Direct string pass for HTML that never reaches GenericMergeFieldResolver — specifically
     * the brand header/footer, which are concatenated into the output after region assembly.
     */
    public static String resolve(String html) {
        if (String.isBlank(html) || !html.contains('{{')) return html;
        String result = html;
        for (String key : values().keySet()) {
            result = replaceTag(result, key, values().get(key));
        }
        // Date offsets are open-ended, so they are matched rather than enumerated.
        result = resolveDateOffsets(result);
        return result;
    }

    /** Resolves one tag key, tolerating whitespace inside the braces. */
    private static String replaceTag(String html, String key, String value) {
        String safeValue = value == null ? '' : value;
        if (html.contains('{{' + key + '}}')) html = html.replace('{{' + key + '}}', safeValue);
        if (!html.contains('{{')) return html;
        return html.replaceAll('(?i)\\{\\{\\s*' + Pattern.quote(key) + '\\s*\\}\\}', Matcher.quoteReplacement(safeValue));
    }

    private static String resolveDateOffsets(String html) {
        Matcher m = Pattern.compile('\\{\\{\\s*(?i:Today)\\.(?i:Plus|Minus)(\\d{1,4})\\s*\\}\\}').matcher(html);
        if (!m.find()) return html;
        m.reset();
        String result = html;
        Set<String> seen = new Set<String>();
        while (m.find()) {
            String whole = m.group(0);
            if (seen.contains(whole)) continue;
            seen.add(whole);
            result = result.replace(whole, resolveOffsetTag(innerKey(whole)));
        }
        return result;
    }

    /** '{{ Today.Plus30 }}' → 'Today.Plus30' */
    private static String innerKey(String tag) {
        return tag.substring(2, tag.length() - 2).trim();
    }

    /** 'Today.Plus30' → the formatted date 30 days from today. Returns '' if it is not an offset. */
    public static String resolveOffsetTag(String key) {
        if (String.isBlank(key)) return '';
        Matcher m = DATE_OFFSET.matcher(key.trim());
        if (!m.matches()) return '';
        Integer days = Integer.valueOf(m.group(2));
        Date target = m.group(1).equalsIgnoreCase('Minus')
            ? Date.today().addDays(-days)
            : Date.today().addDays(days);
        return target.format();
    }

    private static User currentUser() {
        List<User> users = [
            SELECT Id, Name, FirstName, LastName, Email, Phone, Title,
                   Street, City, State, PostalCode, Country
            FROM User WHERE Id = :UserInfo.getUserId() WITH USER_MODE LIMIT 1
        ];
        return users.isEmpty() ? null : users[0];
    }

    private static Organization currentOrg() {
        List<Organization> orgs = [
            SELECT Id, Name, Street, City, State, PostalCode, Country
            FROM Organization WITH USER_MODE LIMIT 1
        ];
        return orgs.isEmpty() ? null : orgs[0];
    }

    private static String blankSafe(String s) {
        return s == null ? '' : s;
    }

    /** 'Street, City, State PostalCode, Country' — blank parts dropped. */
    private static String formatAddress(SObject record) {
        if (record == null) return '';
        String street = fieldText(record, 'Street');
        String city = fieldText(record, 'City');
        String state = fieldText(record, 'State');
        String postal = fieldText(record, 'PostalCode');
        String country = fieldText(record, 'Country');

        String cityLine = city;
        if (String.isNotBlank(state)) cityLine += String.isBlank(cityLine) ? state : ', ' + state;
        if (String.isNotBlank(postal)) cityLine += String.isBlank(cityLine) ? postal : ' ' + postal;

        List<String> parts = new List<String>();
        if (String.isNotBlank(street)) parts.add(street);
        if (String.isNotBlank(cityLine)) parts.add(cityLine);
        if (String.isNotBlank(country)) parts.add(country);
        return String.join(parts, ', ');
    }

    private static String fieldText(SObject record, String field) {
        try {
            Object value = record.get(field);
            return value == null ? '' : String.valueOf(value);
        } catch (Exception ignored) {
            return '';
        }
    }

    /** Clears the per-transaction cache. Tests only. */
    @TestVisible
    private static void resetCache() {
        cachedValues = null;
    }
}
