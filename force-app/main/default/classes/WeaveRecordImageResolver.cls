/**
 * Resolves record-attached images for a Weave template's Image Sources and renders them
 * as an email/PDF-safe figure grid. Dropped into component HTML via {{Images.ApiName}} tags
 * and expanded by WeaveEmailTemplateRenderer at render/send time.
 *
 * Images are standard ContentDocuments linked to the source record (or a related record,
 * via a linked query). Each image is published through a reused ContentDistribution so the
 * same public download URL serves both the HTML email and the Blob.toPdf()-rendered PDF.
 */
@SuppressWarnings('PMD.IfStmtsMustUseBraces,PMD.IfElseStmtsMustUseBraces,PMD.CyclomaticComplexity,PMD.CognitiveComplexity,PMD.ApexDoc,PMD.ApexSOQLInjection')
public with sharing class WeaveRecordImageResolver {

    private static final Set<String> IMAGE_TYPES = new Set<String>{
        'png', 'jpg', 'jpeg', 'gif', 'svg', 'webp', 'bmp'
    };

    /** One resolved image: its public URL and the file title (used for alt text / caption). */
    public class ResolvedImage {
        public String url;
        public String title;
        public ResolvedImage(String url, String title) {
            this.url = url;
            this.title = title;
        }
    }

    /**
     * Returns a map of lower-cased Image_API_Name__c → rendered gallery HTML for every
     * active image source on the template, resolved against the given record.
     */
    public static Map<String, String> renderGalleries(Id templateId, Id recordId) {
        Map<String, String> htmlByKey = new Map<String, String>();
        if (templateId == null || recordId == null) return htmlByKey;

        for (Weave_Template_Image_Source__c src : loadSources(templateId)) {
            if (String.isBlank(src.Image_API_Name__c)) continue;
            List<ResolvedImage> images = resolveImages(src, recordId);
            htmlByKey.put(src.Image_API_Name__c.toLowerCase(), buildGalleryHtml(images, src));
        }
        return htmlByKey;
    }

    private static List<Weave_Template_Image_Source__c> loadSources(Id templateId) {
        return [
            SELECT Image_API_Name__c, Image_Source__c, Linked_Query__c,
                   Linked_Query__r.SOQL_Query__c, Linked_Query__r.Parent_Lookup_Field__c,
                   File_Title_Filter__c, Max_Images__c, Image_Layout__c,
                   Image_Max_Width__c, Show_Captions__c, Image_Sort__c
            FROM Weave_Template_Image_Source__c
            WHERE Weave_Template_Config__c = :templateId
            WITH USER_MODE
            ORDER BY Display_Order__c ASC NULLS LAST, Name ASC
        ];
    }

    // ── Image resolution ──────────────────────────────────────────────────────

    private static List<ResolvedImage> resolveImages(Weave_Template_Image_Source__c src, Id recordId) {
        Id entityId = src.Image_Source__c == 'Related Record Files'
            ? resolveRelatedRecordId(src, recordId)
            : recordId;
        if (entityId == null) return new List<ResolvedImage>();

        List<ContentDocumentRow> docs = queryImageDocs(entityId, src.File_Title_Filter__c);
        sortDocs(docs, src.Image_Sort__c);

        Integer cap = src.Max_Images__c != null ? src.Max_Images__c.intValue() : 10;
        List<ResolvedImage> result = new List<ResolvedImage>();
        for (ContentDocumentRow d : docs) {
            if (result.size() >= cap) break;
            String url = publicUrlForVersion(d.versionId);
            if (String.isNotBlank(url)) result.add(new ResolvedImage(url, d.title));
        }
        return result;
    }

    private static Id resolveRelatedRecordId(Weave_Template_Image_Source__c src, Id sourceRecordId) {
        if (src.Linked_Query__c == null
                || String.isBlank(src.Linked_Query__r.SOQL_Query__c)
                || String.isBlank(src.Linked_Query__r.Parent_Lookup_Field__c)) {
            return null;
        }
        try {
            String soql = src.Linked_Query__r.SOQL_Query__c;
            String parentField = src.Linked_Query__r.Parent_Lookup_Field__c;
            GenericDynamicQueryService.assertValidField(extractObjectName(soql), parentField);
            String lower = soql.toLowerCase();
            soql = lower.contains(' where ')
                ? soql + ' AND ' + parentField + ' = :sourceRecordId LIMIT 1'
                : soql + ' WHERE ' + parentField + ' = :sourceRecordId LIMIT 1';
            List<SObject> related = Database.query(soql);
            return related.isEmpty() ? null : related[0].Id;
        } catch (Exception e) {
            return null;
        }
    }

    /** Lightweight struct so we can sort in Apex (ContentDocumentLink ORDER BY on the
        related ContentDocument is unreliable) and filter to image file types before capping. */
    private class ContentDocumentRow {
        Id versionId;
        String title;
        Datetime created;
    }

    private static List<ContentDocumentRow> queryImageDocs(Id entityId, String titleFilter) {
        List<ContentDocumentLink> links;
        if (String.isBlank(titleFilter)) {
            links = [
                SELECT ContentDocument.Title, ContentDocument.FileType,
                       ContentDocument.LatestPublishedVersionId, ContentDocument.CreatedDate
                FROM ContentDocumentLink
                WHERE LinkedEntityId = :entityId
                WITH USER_MODE
            ];
        } else {
            String filter = '%' + titleFilter + '%';
            links = [
                SELECT ContentDocument.Title, ContentDocument.FileType,
                       ContentDocument.LatestPublishedVersionId, ContentDocument.CreatedDate
                FROM ContentDocumentLink
                WHERE LinkedEntityId = :entityId
                AND ContentDocument.Title LIKE :filter
                WITH USER_MODE
            ];
        }
        List<ContentDocumentRow> rows = new List<ContentDocumentRow>();
        Set<Id> seenVersions = new Set<Id>();
        for (ContentDocumentLink cdl : links) {
            String fileType = (cdl.ContentDocument.FileType ?? '').toLowerCase();
            if (!IMAGE_TYPES.contains(fileType)) continue;
            Id versionId = cdl.ContentDocument.LatestPublishedVersionId;
            if (versionId == null || seenVersions.contains(versionId)) continue;
            seenVersions.add(versionId);
            ContentDocumentRow row = new ContentDocumentRow();
            row.versionId = versionId;
            row.title = cdl.ContentDocument.Title;
            row.created = cdl.ContentDocument.CreatedDate;
            rows.add(row);
        }
        return rows;
    }

    private static void sortDocs(List<ContentDocumentRow> rows, String sortPref) {
        String pref = String.isBlank(sortPref) ? 'Title A-Z' : sortPref;
        if (pref == 'Newest') {
            rows.sort(new ByCreated(true));
        } else if (pref == 'Oldest') {
            rows.sort(new ByCreated(false));
        } else {
            rows.sort(new ByTitle());
        }
    }

    private class ByTitle implements Comparator<ContentDocumentRow> {
        public Integer compare(ContentDocumentRow a, ContentDocumentRow b) {
            String ta = (a.title ?? '').toLowerCase();
            String tb = (b.title ?? '').toLowerCase();
            return ta.compareTo(tb);
        }
    }

    private class ByCreated implements Comparator<ContentDocumentRow> {
        private Boolean descending;
        ByCreated(Boolean descending) { this.descending = descending; }
        public Integer compare(ContentDocumentRow a, ContentDocumentRow b) {
            Datetime da = a.created;
            Datetime db = b.created;
            if (da == db) return 0;
            if (da == null) return 1;
            if (db == null) return -1;
            Integer cmp = da > db ? 1 : -1;
            return descending ? -cmp : cmp;
        }
    }

    // ── Public URL (reused ContentDistribution) ───────────────────────────────

    private static Map<Id, String> urlCache = new Map<Id, String>();

    private static String publicUrlForVersion(Id contentVersionId) {
        if (contentVersionId == null) return null;
        if (urlCache.containsKey(contentVersionId)) return urlCache.get(contentVersionId);

        String url = null;
        try {
            List<ContentDistribution> existing = [
                SELECT ContentDownloadUrl FROM ContentDistribution
                WHERE ContentVersionId = :contentVersionId
                WITH USER_MODE LIMIT 1
            ];
            if (!existing.isEmpty() && String.isNotBlank(existing[0].ContentDownloadUrl)) {
                url = existing[0].ContentDownloadUrl;
            } else {
                ContentDistribution cd = new ContentDistribution();
                cd.Name = 'Weave Record Image';
                cd.ContentVersionId = contentVersionId;
                cd.PreferencesAllowViewInBrowser = true;
                cd.PreferencesLinkLatestVersion = true;
                cd.PreferencesNotifyOnVisit = false;
                cd.PreferencesPasswordRequired = false;
                insert as user cd;
                cd = [SELECT ContentDownloadUrl FROM ContentDistribution WHERE Id = :cd.Id WITH USER_MODE LIMIT 1];
                url = cd.ContentDownloadUrl;
            }
        } catch (Exception e) {
            url = null;
        }
        urlCache.put(contentVersionId, url);
        return url;
    }

    // ── Gallery HTML ──────────────────────────────────────────────────────────

    @TestVisible
    private static String buildGalleryHtml(List<ResolvedImage> images, Weave_Template_Image_Source__c src) {
        if (images == null || images.isEmpty()) return '';

        String layout = String.isBlank(src.Image_Layout__c) ? 'Full Width' : src.Image_Layout__c;
        Boolean showCaptions = src.Show_Captions__c == true;
        Integer maxWidth = src.Image_Max_Width__c != null ? src.Image_Max_Width__c.intValue() : 300;

        Integer cols = 1;
        String imgWidthStyle = 'width:100%;';
        if (layout == '2 Columns') {
            cols = 2;
        } else if (layout == '3 Columns') {
            cols = 3;
        } else if (layout == 'Fixed Width') {
            cols = 1;
            imgWidthStyle = 'width:' + maxWidth + 'px;max-width:100%;';
        } else {
            // Full Width — cap at max width when provided
            imgWidthStyle = src.Image_Max_Width__c != null
                ? 'width:100%;max-width:' + maxWidth + 'px;'
                : 'width:100%;';
        }

        String cellWidth = cols > 1 ? String.valueOf((100 / cols)) + '%' : '100%';
        String html = '<table role="presentation" cellpadding="0" cellspacing="0" '
                    + 'style="width:100%;border-collapse:collapse;margin:12px 0;">';

        Integer i = 0;
        while (i < images.size()) {
            html += '<tr>';
            for (Integer c = 0; c < cols; c++) {
                html += '<td style="width:' + cellWidth + ';padding:6px;text-align:center;vertical-align:top;">';
                if (i < images.size()) {
                    ResolvedImage img = images[i];
                    String alt = escAttr(img.title);
                    html += '<img src="' + escAttr(img.url) + '" alt="' + alt + '" '
                          + 'style="' + imgWidthStyle + 'height:auto;display:block;margin:0 auto;'
                          + 'border:1px solid #d9dedf;border-radius:6px;" />';
                    if (showCaptions && String.isNotBlank(img.title)) {
                        html += '<div style="font-size:12px;color:#5b6270;margin-top:4px;'
                              + 'font-family:Arial,Helvetica,sans-serif;">' + escHtml(img.title) + '</div>';
                    }
                }
                html += '</td>';
                i++;
            }
            html += '</tr>';
        }
        html += '</table>';
        return html;
    }

    private static String escHtml(String s) {
        return s != null ? s.escapeHtml4() : '';
    }

    private static String escAttr(String s) {
        if (s == null) return '';
        return s.escapeHtml4().replace('"', '&quot;');
    }

    private static String extractObjectName(String soql) {
        if (String.isBlank(soql)) return null;
        Matcher m = Pattern.compile('(?i)\\bFROM\\s+(\\w+)').matcher(soql);
        return m.find() ? m.group(1) : null;
    }
}
