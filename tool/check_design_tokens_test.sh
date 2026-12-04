#!/usr/bin/env bash
# Tests tool/check_design_tokens.sh: equal/lower passes; higher fails.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CHECK_SCRIPT="$SCRIPT_DIR/check_design_tokens.sh"

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

mkdir -p "$TMP_DIR/lib/config" "$TMP_DIR/lib/screens"

cat > "$TMP_DIR/lib/config/app_theme.dart" <<'EOF'
// Excluded file should not be counted
const c = Color(0xFF112233);
final r = BorderRadius.circular(12);
final l = AppColors.goldBase;
EOF

cat > "$TMP_DIR/lib/screens/sample.dart" <<'EOF'
const c1 = Color(0xFF112233);
const c2 = Color(0xFF445566);
final r1 = BorderRadius.circular(12);
final l1 = AppColors.goldBase;
EOF

cat > "$TMP_DIR/baseline.txt" <<'EOF'
literal_colors=2
literal_radii=1
legacy_tokens=1
EOF

# 1. Equal counts -> pass
bash "$CHECK_SCRIPT" --root "$TMP_DIR/lib" --baseline "$TMP_DIR/baseline.txt" >/dev/null

# 2. Lower counts -> pass
cat > "$TMP_DIR/baseline_higher.txt" <<'EOF'
literal_colors=3
literal_radii=2
legacy_tokens=2
EOF
bash "$CHECK_SCRIPT" --root "$TMP_DIR/lib" --baseline "$TMP_DIR/baseline_higher.txt" >/dev/null

# 3. Color increased -> fail
cat > "$TMP_DIR/baseline_low_color.txt" <<'EOF'
literal_colors=1
literal_radii=1
legacy_tokens=1
EOF
if bash "$CHECK_SCRIPT" --root "$TMP_DIR/lib" --baseline "$TMP_DIR/baseline_low_color.txt" >/dev/null 2>&1; then
  echo "FAIL: expected failure when literal_colors increased" >&2
  exit 1
fi

# 4. Radius increased -> fail
cat > "$TMP_DIR/baseline_low_radius.txt" <<'EOF'
literal_colors=2
literal_radii=0
legacy_tokens=1
EOF
if bash "$CHECK_SCRIPT" --root "$TMP_DIR/lib" --baseline "$TMP_DIR/baseline_low_radius.txt" >/dev/null 2>&1; then
  echo "FAIL: expected failure when literal_radii increased" >&2
  exit 1
fi

# 5. Legacy token increased -> fail
cat > "$TMP_DIR/baseline_low_legacy.txt" <<'EOF'
literal_colors=2
literal_radii=1
legacy_tokens=0
EOF
if bash "$CHECK_SCRIPT" --root "$TMP_DIR/lib" --baseline "$TMP_DIR/baseline_low_legacy.txt" >/dev/null 2>&1; then
  echo "FAIL: expected failure when legacy_tokens increased" >&2
  exit 1
fi

echo "OK: all check_design_tokens tests passed"
