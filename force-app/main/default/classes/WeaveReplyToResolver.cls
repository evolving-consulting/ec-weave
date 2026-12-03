/**
 * Resolves a template's Reply_To__c into a real email address.
 *
 * Reply_To__c holds either a literal address ("support@acme.com") or one parent merge tag
 * ("{{Parent.Owner.Email}}", "{{Parent.Account_Manager_Email__c}}", "{{Parent.Account.Owner.Email}}").
 * Resolution never throws: a missing record, unreadable field or non-email value yields null,
 * so a misconfigured Reply-To never blocks a send (the email just replies to From).
 *
 * inherited sharing: normal sends call it from with-sharing services in USER_MODE; the
 * eSignature guest path calls it from WeaveSignatureSystemAccess in SYSTEM_MODE.
 */
@SuppressWarnings('PMD.ApexDoc,PMD.ApexCRUDViolation')
public inherited sharing class WeaveReplyToResolver {

    private static final Pattern TAG_PATTERN =
        Pattern.compile('^\\{\\{\\s*Parent\\.([A-Za-z0-9_]+(?:\\.[A-Za-z0-9_]+)*)\\s*\\}\\}$');
    private static final Pattern EMAIL_PATTERN =
        Pattern.compile('^[A-Za-z0-9._%+\'-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}$');

    public static Boolean isTag(String replyTo) {
        return String.isNotBlank(replyTo) && replyTo.trim().startsWith('{{');
    }

    /** Field path inside a valid "{{Parent.X}}" tag, else null. */
    public static String fieldPathOf(String replyTo) {
        if (String.isBlank(replyTo)) return null;
        Matcher m = TAG_PATTERN.matcher(replyTo.trim());
        return m.matches() ? m.group(1) : null;
    }

    public static Boolean isValidEmail(String value) {
        return String.isNotBlank(value) && EMAIL_PATTERN.matcher(value.trim()).matches();
    }

    /** Save-time check: blank, a valid email, or a single well-formed parent tag. Returns an error message or null. */
    public static String validate(String replyTo) {
        if (String.isBlank(replyTo)) return null;
        if (isTag(replyTo)) {
            return fieldPathOf(replyTo) != null
                ? null
                : 'Reply-To merge tag must be a single {{Parent.FieldName}} tag.';
        }
        return isValidEmail(replyTo) ? null : 'Reply-To must be a valid email address.';
    }

    public static String resolve(String replyTo, Id recordId, AccessLevel mode) {
        if (String.isBlank(replyTo)) return null;
        if (!isTag(replyTo)) return isValidEmail(replyTo) ? replyTo.trim() : null;
        if (recordId == null) return null;
        return resolveMany(replyTo, new Set<Id>{ recordId }, mode).get(recordId);
    }

    /** Bulk form: one query per call. All ids must be the same SObject type. */
    public static Map<Id, String> resolveMany(String replyTo, Set<Id> recordIds, AccessLevel mode) {
        Map<Id, String> out = new Map<Id, String>();
        if (String.isBlank(replyTo) || recordIds == null || recordIds.isEmpty()) return out;
        if (!isTag(replyTo)) {
            String literal = isValidEmail(replyTo) ? replyTo.trim() : null;
            for (Id rid : recordIds) out.put(rid, literal);
            return out;
        }
        String path = fieldPathOf(replyTo);
        if (path == null) return out;
        recordIds.remove(null);
        if (recordIds.isEmpty()) return out;
        try {
            String objectName = new List<Id>(recordIds)[0].getSObjectType().getDescribe().getName();
            String soql = 'SELECT Id, ' + path + ' FROM ' + objectName + ' WHERE Id IN :ids';
            for (SObject rec : Database.queryWithBinds(soql, new Map<String, Object>{ 'ids' => recordIds }, mode)) {
                Object v = valueAt(rec, path);
                String email = v == null ? null : String.valueOf(v).trim();
                out.put(rec.Id, isValidEmail(email) ? email : null);
            }
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN, 'Reply-To resolution failed (non-blocking): ' + e.getMessage());
        }
        return out;
    }

    private static Object valueAt(SObject rec, String path) {
        List<String> parts = path.split('\\.');
        SObject cur = rec;
        for (Integer i = 0; i < parts.size() - 1; i++) {
            if (cur == null) return null;
            cur = cur.getSObject(parts[i]);
        }
        return cur == null ? null : cur.get(parts[parts.size() - 1]);
    }
}
