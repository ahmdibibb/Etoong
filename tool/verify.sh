#!/usr/bin/env bash
# One-command verification: static analysis, corruption guard, and tests.
# The Flutter tool on Windows needs these variables to reach the test runner;
# a bash `export` cannot carry the name that contains parentheses, so `env` is used.
set -u
cd "$(dirname "$0")/.." || exit 1
PF86="${PROGRAMFILES_X86:-C:\\Program Files (x86)}"
flt() {
  env "PROGRAMFILES(X86)=$PF86" \
      PROGRAMFILES="${PROGRAMFILES:-C:\\Program Files}" \
      USERPROFILE="${USERPROFILE:-C:\\Users\\ahmad}" \
      APPDATA="${APPDATA:-C:\\Users\\ahmad\\AppData\\Roaming}" \
      LOCALAPPDATA="${LOCALAPPDATA:-C:\\Users\\ahmad\\AppData\\Local}" \
      flutter "$@"
}
status=0
echo "== flutter analyze =="
flt analyze || status=1
echo "== redaction guard =="
bash tool/check_no_redaction.sh || status=1
echo "== design tokens ratchet =="
bash tool/check_design_tokens_test.sh || status=1
bash tool/check_design_tokens.sh || status=1
echo "== flutter test =="
flt test || status=1
exit $status
