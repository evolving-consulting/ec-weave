/**
 * The merge tags that resolve the same way on every template, with no parent record.
 *
 * Mirrors WeaveGlobalMergeTags.cls — keep the two in step. Apex owns resolution; this
 * list only drives what the builder and canvas designer offer the admin.
 */

export const GLOBAL_TAG_GROUPS = [
    {
        key: 'dates',
        label: 'Date & Time',
        tags: [
            { key: 'Today',        tag: '{{Today}}',        label: "Today's date",      hint: 'e.g. 12/3/2026' },
            { key: 'TodayLong',    tag: '{{Today.Long}}',   label: 'Today — long',      hint: 'e.g. December 3, 2026' },
            { key: 'TodayShort',   tag: '{{Today.Short}}',  label: 'Today — short',     hint: 'e.g. 12/3/2026' },
            { key: 'TodayISO',     tag: '{{Today.ISO}}',    label: 'Today — ISO',       hint: 'e.g. 2026-12-03' },
            { key: 'TodayPlus',    tag: '{{Today.Plus30}}', label: 'Today + N days',    hint: 'Change 30 to any number, e.g. {{Today.Plus14}}' },
            { key: 'TodayMinus',   tag: '{{Today.Minus7}}', label: 'Today − N days',    hint: 'Change 7 to any number' },
            { key: 'Now',          tag: '{{Now}}',          label: 'Current date/time', hint: '' },
            { key: 'NowTime',      tag: '{{Now.Time}}',     label: 'Current time',      hint: '' },
            { key: 'Month',        tag: '{{Month}}',        label: 'Current month',     hint: 'e.g. December' },
            { key: 'Year',         tag: '{{Year}}',         label: 'Current year',      hint: 'e.g. 2026' }
        ]
    },
    {
        key: 'user',
        label: 'Sender (running user)',
        tags: [
            { key: 'UserFullName',  tag: '{{User.FullName}}',  label: 'Full name',  hint: '' },
            { key: 'UserFirstName', tag: '{{User.FirstName}}', label: 'First name', hint: '' },
            { key: 'UserLastName',  tag: '{{User.LastName}}',  label: 'Last name',  hint: '' },
            { key: 'UserEmail',     tag: '{{User.Email}}',     label: 'Email',      hint: '' },
            { key: 'UserPhone',     tag: '{{User.Phone}}',     label: 'Phone',      hint: '' },
            { key: 'UserTitle',     tag: '{{User.Title}}',     label: 'Title',      hint: '' },
            { key: 'UserAddress',   tag: '{{User.Address}}',   label: 'Address',    hint: '' }
        ]
    },
    {
        key: 'org',
        label: 'Organization',
        tags: [
            { key: 'OrgName',    tag: '{{Org.Name}}',    label: 'Org name', hint: '' },
            { key: 'OrgAddress', tag: '{{Org.Address}}', label: 'Org address', hint: '' }
        ]
    },
    {
        key: 'page',
        label: 'Pagination (PDF & documents only)',
        tags: [
            {
                key: 'PageBreak',
                tag: '{{Page.Break}}',
                label: 'Page break',
                hint: 'Starts a new page here. Ignored in email.'
            },
            {
                key: 'PageNumber',
                tag: '{{Page.Number}}',
                label: 'Page number',
                hint: 'Only in the Brand’s page-number format — blank elsewhere.'
            },
            {
                key: 'PageCount',
                tag: '{{Page.Count}}',
                label: 'Total pages',
                hint: 'Only in the Brand’s page-number format — blank elsewhere.'
            },
            {
                key: 'PageHeader',
                tag: '{{#PageHeader}}{{/PageHeader}}',
                label: 'Page header block',
                hint: 'Repeats at the top of every PDF page; sits at the top of the email.'
            },
            {
                key: 'PageFooter',
                tag: '{{#PageFooter}}{{/PageFooter}}',
                label: 'Page footer block',
                hint: 'Repeats at the bottom of every PDF page; sits at the end of the email.'
            }
        ]
    }
];

/** Flat list of every global tag, for chip rows and pickers. */
export const GLOBAL_TAGS = GLOBAL_TAG_GROUPS.reduce(
    (all, group) => all.concat(group.tags.map(t => ({ ...t, groupKey: group.key, groupLabel: group.label }))),
    []
);

/** Case-insensitive match on tag, label or group label. */
export function filterGlobalTags(term) {
    const t = (term || '').toLowerCase().trim();
    if (!t) return GLOBAL_TAGS;
    return GLOBAL_TAGS.filter(
        g =>
            g.tag.toLowerCase().includes(t) ||
            g.label.toLowerCase().includes(t) ||
            g.groupLabel.toLowerCase().includes(t)
    );
}

/** Groups with their tags filtered; empty groups dropped. For grouped pickers. */
export function filterGlobalTagGroups(term) {
    const t = (term || '').toLowerCase().trim();
    if (!t) return GLOBAL_TAG_GROUPS;
    return GLOBAL_TAG_GROUPS
        .map(group => ({
            ...group,
            tags: group.tags.filter(
                g => g.tag.toLowerCase().includes(t) || g.label.toLowerCase().includes(t)
            )
        }))
        .filter(group => group.tags.length > 0);
}

/** The literal a {{Page.Break}} resolves to, for previews and prompt text. */
export const PAGE_BREAK_HTML =
    '<div class="weave-page-break" style="page-break-before:always;break-before:page;"></div>';
