#!/bin/bash
# Picks the newest installed Xcode with an SDK of 27 (which Apple requires from April 2027) or later,
# and sets DEVELOPER_DIR for the following steps.
set -euo pipefail

best_version=0
best_app=
for app in /Applications/Xcode*.app; do
  [ -L "$app" ] && continue
  # Betas change too much to build with. Release candidates are fine.
  [[ "$app" == *[Bb]eta* ]] && continue
  developer="$app/Contents/Developer"
  sdk=$(DEVELOPER_DIR="$developer" xcrun --sdk iphonesimulator --show-sdk-version 2>/dev/null) || continue
  [ "$(printf '%s\n' 27 "$sdk" | sort -V | head -n 1)" = 27 ] || continue
  version=$(DEVELOPER_DIR="$developer" xcodebuild -version | awk '/^Xcode/ { print $2 }')
  if [ "$(printf '%s\n' "$best_version" "$version" | sort -V | tail -n 1)" = "$version" ]; then
    best_version=$version
    best_app=$app
  fi
done
if [ -z "$best_app" ]; then
  echo "::error::No installed Xcode has an iOS 27 or later SDK"
  exit 1
fi
echo "Using $best_app (Xcode $best_version)"
echo "DEVELOPER_DIR=$best_app/Contents/Developer" >> "$GITHUB_ENV"
