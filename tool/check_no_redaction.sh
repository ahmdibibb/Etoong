#!/usr/bin/env bash
# Guard: fails if a source file still contains the tool's redaction marker,
# which would mean a real source line got replaced and the file no longer parses.
set -u
MARKER="credential-bearing line"
cd "$(dirname "$0")/.." || exit 1
hits=$(grep -rIl --exclude=check_no_redaction.sh "$MARKER" lib test supabase docs tool 2>/dev/null)
if [ -n "$hits" ]; then
  echo "FAIL: redacted source lines found:"
  echo "$hits"
  exit 1
fi
echo "OK: no redacted source lines"
