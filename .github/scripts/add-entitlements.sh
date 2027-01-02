#!/bin/bash
# Puts the entitlements into an unsigned archive, for the export to sign properly.
#
# Archiving with a development certificate would make a new one on every run, because each runs on a new
# Mac, until Apple says the account has too many. The export's own certificate is kept by Apple instead.
set -euo pipefail

app="$1/Products/Applications/Nightcore.app"
# Parts inside the app first, then the app around them.
for bundle in "$app"/PlugIns/*.appex "$app"; do
  entitlements="Config/$(basename "${bundle%.*}").entitlements"
  if [ -f "$entitlements" ]; then
    codesign --force --sign - --generate-entitlement-der --entitlements "$entitlements" "$bundle"
  else
    codesign --force --sign - "$bundle"
  fi
done
