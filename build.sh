#!/usr/bin/env bash
# 将 module/ 确定性打包为带版本号的 ZIP（ZIP 根目录下需有 module.prop）
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
MODULE_VERSION_LINES=()
mapfile -t MODULE_VERSION_LINES < <(sed -n 's/^version=//p' "$ROOT/module/module.prop")

if [ "${#MODULE_VERSION_LINES[@]}" -ne 1 ] || [ -z "${MODULE_VERSION_LINES[0]}" ] || ! [[ "${MODULE_VERSION_LINES[0]}" =~ ^v?[0-9]+(\.[0-9]+)*$ ]]; then
  printf '%s\n' 'invalid module version' >&2
  exit 1
fi

MODULE_VERSION="${MODULE_VERSION_LINES[0]}"
PYTHON_BIN=${VIVO_PYTHON:-}

if [ -z "$PYTHON_BIN" ]; then
  for candidate in python3 python; do
    if command -v "$candidate" >/dev/null 2>&1 && "$candidate" --version >/dev/null 2>&1; then
      PYTHON_BIN=$candidate
      break
    fi
  done
fi

if [ -z "$PYTHON_BIN" ]; then
  printf '%s\n' '需要 Python 3 来创建可重复的 ZIP。' >&2
  exit 1
fi

rm -f -- "$ROOT/block_vivo_ota.zip"

"$PYTHON_BIN" "$ROOT/scripts/deterministic_zip.py" \
  "$ROOT/module" "$ROOT/block_vivo_ota_${MODULE_VERSION}.zip"
