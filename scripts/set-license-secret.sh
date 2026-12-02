#!/usr/bin/env bash
# Sets the Weave license signing secret (and turns enforcement on) in ONE target org, then runs a live check.
# The secret is read from the environment, written to a gitignored temp folder, deployed, and deleted.
#
#   export WEAVE_LICENSE_SECRET='...'      # never commit or paste this into files
#   ./scripts/set-license-secret.sh [org-alias]     # default: AtlazConsulting_WeaveDev
#
# Test/dev orgs only. The committed config record keeps enforcement off and the secret blank.
set -euo pipefail

: "${WEAVE_LICENSE_SECRET:?Set WEAVE_LICENSE_SECRET first (export WEAVE_LICENSE_SECRET=...)}"
ORG="${1:-AtlazConsulting_WeaveDev}"
cd "$(dirname "$0")/.."

TMP=".local-secrets/mdapi"
trap 'rm -rf .local-secrets' EXIT
rm -rf .local-secrets
mkdir -p "$TMP/customMetadata"

# XML-escape the secret
ESCAPED=$(printf '%s' "$WEAVE_LICENSE_SECRET" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g')

cat > "$TMP/package.xml" <<'XML'
<?xml version="1.0" encoding="UTF-8"?>
<Package xmlns="http://soap.sforce.com/2006/04/metadata"><types><members>Weave_License_Config.Default</members><name>CustomMetadata</name></types><version>66.0</version></Package>
XML

cat > "$TMP/customMetadata/Weave_License_Config.Default.md" <<XML
<?xml version="1.0" encoding="UTF-8"?>
<CustomMetadata xmlns="http://soap.sforce.com/2006/04/metadata" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns:xsd="http://www.w3.org/2001/XMLSchema">
    <label>Default</label>
    <protected>true</protected>
    <values><field>Endpoint_URL__c</field><value xsi:type="xsd:string">https://atlazconsultinginc.my.salesforce-sites.com/license/services/apexrest/license/v1/check</value></values>
    <values><field>Enforcement_Enabled__c</field><value xsi:type="xsd:boolean">true</value></values>
    <values><field>Grace_Hours__c</field><value xsi:type="xsd:double">72.0</value></values>
    <values><field>Product_Code__c</field><value xsi:type="xsd:string">WEAVE</value></values>
    <values><field>Signing_Secret__c</field><value xsi:type="xsd:string">${ESCAPED}</value></values>
</CustomMetadata>
XML

echo "Deploying license config to ${ORG} ..."
sf project deploy start --metadata-dir "$TMP" --target-org "$ORG" --wait 20 --json \
  | python3 -c "import sys,json; raw=sys.stdin.read(); d=json.loads(raw[raw.find('{'):]); r=d.get('result',d); print('deploy success:', r.get('success'), '| errors:', r.get('numberComponentErrors'))"

rm -rf .local-secrets
echo "Temp secret files removed."

echo "Running one live license check ..."
sf apex run --file .sfdx/tmp/anon-license-check.apex --target-org "$ORG" --json \
  | python3 -c "
import sys,json; raw=sys.stdin.read(); d=json.loads(raw[raw.find('{'):]); r=d.get('result',{})
print('compiled:', r.get('compiled'), '| success:', r.get('success'))
for l in (r.get('logs') or '').splitlines():
    if 'USER_DEBUG' in l: print(l.split('DEBUG|',1)[-1])"
