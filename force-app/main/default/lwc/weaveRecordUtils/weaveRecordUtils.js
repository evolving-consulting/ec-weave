/**
 * Helpers for SObjects returned from Apex.
 *
 * In a namespaced org (or a subscriber org of a namespaced package) Apex serializes custom
 * fields with the package prefix, e.g. `atlazweave__Status__c`. Components read the plain
 * `Status__c` keys, so records are normalized here before use.
 */
const NS_FIELD_PREFIX = /^[A-Za-z][A-Za-z0-9]*__(?=[A-Za-z0-9_]+__[cr]$)/;

export function stripNamespaceKey(key) {
    return typeof key === 'string' ? key.replace(NS_FIELD_PREFIX, '') : key;
}

/** Returns a shallow copy of an SObject with namespace prefixes removed from custom field keys. */
export function stripNamespace(record) {
    if (!record || typeof record !== 'object' || Array.isArray(record)) return record;
    const out = {};
    Object.keys(record).forEach(key => {
        const value = record[key];
        const plainKey = stripNamespaceKey(key);
        // Relationship (__r) values are records too
        out[plainKey] = value && typeof value === 'object' && !Array.isArray(value) && plainKey.endsWith('__r')
            ? stripNamespace(value)
            : value;
    });
    return out;
}

export function stripNamespaceAll(records) {
    return (records || []).map(stripNamespace);
}
