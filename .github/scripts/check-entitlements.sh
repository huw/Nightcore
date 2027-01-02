#!/bin/bash
# Fails if the signed app lacks any entitlement it should have. It would install, but not work.
set -euo pipefail

folder=$(mktemp -d)
unzip -q "$1"/*.ipa -d "$folder"
app="$folder/Payload/Nightcore.app"
missing=0
for bundle in "$app" "$app"/PlugIns/*.appex; do
  name=$(basename "${bundle%.*}")
  codesign --verify --strict "$bundle"
  [ -f "Config/$name.entitlements" ] || continue
  codesign --display --entitlements - --xml "$bundle" > "$folder/signed.plist" 2> /dev/null
  python3 - "$name" "Config/$name.entitlements" "$folder/signed.plist" <<'PY' || missing=1
import plistlib
import sys

name, wanted, signed = sys.argv[1:]
with open(wanted, "rb") as file:
    wanted = plistlib.load(file)
with open(signed, "rb") as file:
    signed = plistlib.load(file)
bad = [key for key, value in wanted.items() if signed.get(key) != value]
print(f"{name}: " + (f"missing or different: {', '.join(bad)}" if bad else f"all {len(wanted)} entitlements"))
sys.exit(1 if bad else 0)
PY
done
exit "$missing"
