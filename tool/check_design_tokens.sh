#!/usr/bin/env bash
# Ratchet check: counts literal Color(0x...), BorderRadius.circular(<num>), and
# legacy theme token references in lib/ (excluding config/app_theme.dart) and
# fails if any metric rises above tool/design_tokens_baseline.txt.
set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

ROOT_DIR="lib"
EXCLUDE_REL="config/app_theme.dart"
BASELINE_FILE="$REPO_ROOT/tool/design_tokens_baseline.txt"
PRINT_ONLY=0

while [ $# -gt 0 ]; do
  case "$1" in
    --root)
      ROOT_DIR="$2"
      shift 2
      ;;
    --exclude)
      EXCLUDE_REL="$2"
      shift 2
      ;;
    --baseline)
      BASELINE_FILE="$2"
      shift 2
      ;;
    --print)
      PRINT_ONLY=1
      shift
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 2
      ;;
  esac
done

case "$ROOT_DIR" in
  /*|[A-Za-z]:/*|[A-Za-z]:\\*) ;;
  *) ROOT_DIR="$REPO_ROOT/$ROOT_DIR" ;;
esac

EXCLUDE_PATH="$ROOT_DIR/$EXCLUDE_REL"

count_pattern() {
  local pattern="$1"
  local files
  files=$(find "$ROOT_DIR" -type f -name '*.dart' ! -path "$EXCLUDE_PATH" 2>/dev/null)
  if [ -z "$files" ]; then
    echo 0
    return
  fi
  find "$ROOT_DIR" -type f -name '*.dart' ! -path "$EXCLUDE_PATH" -exec grep -hoE "$pattern" {} + 2>/dev/null | wc -l | tr -d '[:space:]'
}

COLOR_PATTERN='Color\(0x[0-9a-fA-F]+\)'
RADIUS_PATTERN='BorderRadius\.circular\([0-9]+(\.[0-9]+)?\)'
LEGACY_PATTERN='\bAppColors\.(goldBase|goldLight|goldDark|bgDark|surfaceLight|borderLight|textMuted|successDim|infoDim|errorText|revenueGradient|accentLight|accentMuted|accentContainer|bgAccent|ink|inkMuted|warningOn|unpaid|unpaidSurface)\b|\bAppTheme\.(background|surface|surfaceDim|border|borderDark|textPrimary|textSecondary|textMuted|primary|primaryLight|primaryDark|primarySurface|navyDark|navyMedium|navyLight|success|successSurface|warning|warningSurface|error|errorSurface|info|infoSurface|chartPrimary|chartSecondary|chartGreen|chartPurple|chartPink)\b'

CUR_COLORS=$(count_pattern "$COLOR_PATTERN")
CUR_RADII=$(count_pattern "$RADIUS_PATTERN")
CUR_LEGACY=$(count_pattern "$LEGACY_PATTERN")

if [ "$PRINT_ONLY" -eq 1 ]; then
  echo "literal_colors=$CUR_COLORS"
  echo "literal_radii=$CUR_RADII"
  echo "legacy_tokens=$CUR_LEGACY"
  exit 0
fi

if [ ! -f "$BASELINE_FILE" ]; then
  echo "FAIL: baseline file not found: $BASELINE_FILE" >&2
  exit 1
fi

read_baseline() {
  local key="$1"
  tr -d '\r' < "$BASELINE_FILE" | awk -F= -v k="$key" '$1 == k { print $2; exit }'
}

BASE_COLORS=$(read_baseline "literal_colors")
BASE_RADII=$(read_baseline "literal_radii")
BASE_LEGACY=$(read_baseline "legacy_tokens")

if [ -z "$BASE_COLORS" ] || [ -z "$BASE_RADII" ] || [ -z "$BASE_LEGACY" ]; then
  echo "FAIL: invalid baseline file: $BASELINE_FILE" >&2
  exit 1
fi

FAILED=0

if [ "$CUR_COLORS" -gt "$BASE_COLORS" ]; then
  echo "FAIL: literal_colors increased ($CUR_COLORS > $BASE_COLORS)" >&2
  FAILED=1
fi
if [ "$CUR_RADII" -gt "$BASE_RADII" ]; then
  echo "FAIL: literal_radii increased ($CUR_RADII > $BASE_RADII)" >&2
  FAILED=1
fi
if [ "$CUR_LEGACY" -gt "$BASE_LEGACY" ]; then
  echo "FAIL: legacy_tokens increased ($CUR_LEGACY > $BASE_LEGACY)" >&2
  FAILED=1
fi

if [ "$FAILED" -ne 0 ]; then
  echo "Current: colors=$CUR_COLORS radii=$CUR_RADII legacy=$CUR_LEGACY" >&2
  echo "Baseline: colors=$BASE_COLORS radii=$BASE_RADII legacy=$BASE_LEGACY" >&2
  exit 1
fi

echo "OK: design tokens within baseline (colors: $CUR_COLORS/$BASE_COLORS, radii: $CUR_RADII/$BASE_RADII, legacy: $CUR_LEGACY/$BASE_LEGACY)"
exit 0
