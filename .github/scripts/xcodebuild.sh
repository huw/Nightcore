#!/bin/bash
# Runs xcodebuild, printing only errors and warnings (and the end of the log if it fails).
set -uo pipefail

log=$(mktemp "${RUNNER_TEMP:-/tmp}/xcodebuild.XXXXXX")
status=0
xcodebuild "$@" > "$log" 2>&1 || status=$?

echo "Errors and warnings:"
grep -E '(^|: |^xcodebuild: )(fatal error|error|warning):|^\*\* [A-Z ]+ (SUCCEEDED|FAILED)|^The following build commands failed' \
  "$log" | awk '!seen[$0]++' || true
# Some failures print no "error:" line, so show the end of the log too.
if [ "$status" -ne 0 ]; then
  echo "Last 40 lines of the log:"
  tail -n 40 "$log"
fi
exit "$status"
