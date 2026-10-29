#!/usr/bin/env bash
# Menjalankan seluruh tes Flutter.
#
# Di Windows, `flutter test` membaca `LOCALAPPDATA` (dipakai package:test untuk
# menyimpan config global) dan `PROGRAMFILES(X86)`. Sebagian shell — Git Bash
# dari launcher non-standar, CI, atau sandbox — tidak mewarisi variabel itu,
# sehingga `flutter test` mati dengan `_TypeError` di test_core, bukan karena
# ada tes yang merah. Skrip ini mengisi nilai bawaan Windows bila kosong;
# nilai yang sudah ada tidak diubah.
set -euo pipefail

cd "$(dirname "$0")/.."

pf86="$(printenv 'PROGRAMFILES(X86)' || true)"
localapp="$(printenv LOCALAPPDATA || true)"
home_dir="${USERPROFILE:-$HOME}"

exec env \
  "PROGRAMFILES(X86)=${pf86:-C:\\Program Files (x86)}" \
  "LOCALAPPDATA=${localapp:-$home_dir\\AppData\\Local}" \
  "PROGRAMFILES=${PROGRAMFILES:-C:\\Program Files}" \
  flutter test "$@"
