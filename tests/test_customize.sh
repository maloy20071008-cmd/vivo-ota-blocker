#!/usr/bin/env bash
set -uo pipefail

MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/module"
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODULE_VERSION="$(sed -n 's/^version=//p' "$MODULE_DIR/module.prop")"
fail=0

check() {
  local name="$1" expected="$2" actual="$3"
  if [ "$expected" = "$actual" ]; then
    printf 'PASS  %s\n' "$name"
  else
    printf 'FAIL  %s\n      expected: %s\n      actual:   %s\n' "$name" "$expected" "$actual"
    fail=1
  fi
}

assert_file_contains() {
  local file="$1" text="$2"
  if grep -Fqx "$text" "$file"; then
    printf 'PASS  %s contains %s\n' "$(basename "$file")" "$text"
  else
    printf 'FAIL  %s does not contain %s\n' "$(basename "$file")" "$text"
    fail=1
  fi
}

assert_file_lacks() {
  local file="$1" text="$2"
  if grep -Fqx "$text" "$file"; then
    printf 'FAIL  %s unexpectedly contains %s\n' "$(basename "$file")" "$text"
    fail=1
  else
    printf 'PASS  %s lacks %s\n' "$(basename "$file")" "$text"
  fi
}

assert_not_contains() {
  local file="$1" text="$2"
  if grep -Fq "$text" "$file"; then
    printf 'FAIL  %s still contains %s\n' "$(basename "$file")" "$text"
    fail=1
  else
    printf 'PASS  %s excludes %s\n' "$(basename "$file")" "$text"
  fi
}

assert_text_not_contains() {
  local text="$1" needle="$2"
  if printf '%s' "$text" | grep -Fq "$needle"; then
    printf 'FAIL  output unexpectedly contains %s\n' "$needle"
    fail=1
  else
    printf 'PASS  output excludes %s\n' "$needle"
  fi
}

assert_text_contains() {
  local text="$1" needle="$2"
  if printf '%s' "$text" | grep -Fq "$needle"; then
    printf 'PASS  output contains %s\n' "$needle"
  else
    printf 'FAIL  output does not contain %s\n' "$needle"
    fail=1
  fi
}

list_archive_entries() {
  local archive="$1" archive_path="$1"
  if command -v unzip >/dev/null 2>&1; then
    unzip -Z1 "$archive"
  elif command -v zipinfo >/dev/null 2>&1; then
    zipinfo -1 "$archive"
  elif [ -x /c/Windows/System32/tar.exe ]; then
    if command -v wslpath >/dev/null 2>&1; then
      archive_path=$(wslpath -w "$archive_path")
    fi
    /c/Windows/System32/tar.exe -tf "$archive_path"
  else
    printf '%s\n' '需要 unzip、zipinfo 或 Windows tar.exe 来读取 ZIP。' >&2
    return 1
  fi
}

assert_runtime_archive() {
  local archive="$PROJECT_ROOT/block_vivo_ota_${MODULE_VERSION}.zip"
  local legacy_archive="$PROJECT_ROOT/block_vivo_ota.zip"
  local expected actual

  rm -f "$archive"

  if ! BUILD_OUTPUT=$(bash "$PROJECT_ROOT/build.sh" 2>&1); then
    printf 'FAIL  build creates runtime archive\n      output: %s\n' "$BUILD_OUTPUT"
    fail=1
    return
  fi

  if ! cp "$archive" "$legacy_archive"; then
    printf 'FAIL  create stale unversioned archive\n'
    fail=1
    return
  fi

  if ! BUILD_OUTPUT=$(bash "$PROJECT_ROOT/build.sh" 2>&1); then
    printf 'FAIL  build replaces stale archive\n      output: %s\n' "$BUILD_OUTPUT"
    fail=1
    return
  fi

  if [ -e "$legacy_archive" ]; then
    printf 'FAIL  build does not create unversioned archive\n'
    fail=1
  else
    printf 'PASS  build does not create unversioned archive\n'
  fi

  if ! actual=$(list_archive_entries "$archive" 2>&1); then
    printf 'FAIL  archive is readable\n      output: %s\n' "$actual"
    fail=1
    return
  fi

  expected=$'META-INF/com/google/android/update-binary\nMETA-INF/com/google/android/updater-script\nconfig.prop\ncustomize.sh\nlib/google_update.sh\nlib/gpsu-components.txt\nlib/vivo-models.tsv\nlib/vivo_ota.sh\nlib/vivo_state.sh\nmodule.prop\nservice.sh\nsystem.prop\nuninstall.sh\nwebroot/assets/app.css\nwebroot/assets/app.js\nwebroot/assets/bg.jpg\nwebroot/assets/i18n.js\nwebroot/assets/kernelsu.js\nwebroot/assets/state.js\nwebroot/index.html\nwebui-action.sh\nzygisk/arm64-v8a.so'
  actual=$(printf '%s\n' "$actual" | tr -d '\r' | sed '/\/$/d' | LC_ALL=C sort)
  check 'archive contains exactly the runtime files' "$expected" "$actual"

  if printf '%s\n' "$actual" | grep -Eq '(^|/)(\.superpowers|tests)(/|$)|^module/'; then
    printf 'FAIL  archive excludes development paths\n'
    fail=1
  else
    printf 'PASS  archive excludes development paths\n'
  fi
}

assert_invalid_module_versions_are_rejected() {
  local original_prop case_name fixture output archive_pattern
  original_prop=$(mktemp)
  cp "$MODULE_DIR/module.prop" "$original_prop"
  archive_pattern="$PROJECT_ROOT/block_vivo_ota*.zip"

  assert_invalid_module_version() {
    case_name="$1"
    fixture="$2"
    rm -f "$PROJECT_ROOT"/block_vivo_ota_*.zip
    printf '%s\n' "$fixture" > "$MODULE_DIR/module.prop"

    if output=$(bash "$PROJECT_ROOT/build.sh" 2>&1); then
      printf 'FAIL  build rejects %s module version\n      output: %s\n' "$case_name" "$output"
      fail=1
    elif printf '%s' "$output" | grep -Fq 'invalid module version'; then
      printf 'PASS  build rejects %s module version\n' "$case_name"
    else
      printf 'FAIL  build identifies %s module version as invalid\n      output: %s\n' "$case_name" "$output"
      fail=1
    fi

    if compgen -G "$archive_pattern" >/dev/null; then
      printf 'FAIL  invalid %s module version creates an archive\n' "$case_name"
      fail=1
    else
      printf 'PASS  invalid %s module version creates no archive\n' "$case_name"
    fi
  }

  assert_invalid_module_version 'missing' $'id=block_vivo_ota\nname=test'
  assert_invalid_module_version 'empty' $'id=block_vivo_ota\nversion='
  assert_invalid_module_version 'duplicate' $'version=1.1\nversion=1.2'
  assert_invalid_module_version 'path traversal' 'version=../other'
  assert_invalid_module_version 'path separator' 'version=1/2'
  assert_invalid_module_version 'whitespace' 'version=1.1 beta'
  assert_invalid_module_version 'unexpected prefix' 'version=release1.1'
  assert_invalid_module_version 'unexpected suffix' 'version=v1.1rc1'

  mv "$original_prop" "$MODULE_DIR/module.prop"
}

archive_sha256() {
  sha256sum "$1" | awk '{print $1}'
}

assert_reproducible_archive() {
  local archive="$PROJECT_ROOT/block_vivo_ota_${MODULE_VERSION}.zip"
  local first_hash second_hash python3_hash wrapper_hash writer_dir

  touch -d '2020-01-01 00:00:00 UTC' "$MODULE_DIR/module.prop"
  bash "$PROJECT_ROOT/build.sh" >/dev/null || { printf 'FAIL  first deterministic build\n'; fail=1; return; }
  first_hash=$(archive_sha256 "$archive")
  touch -d '2025-12-31 23:59:58 UTC' "$MODULE_DIR/module.prop"
  bash "$PROJECT_ROOT/build.sh" >/dev/null || { printf 'FAIL  second deterministic build\n'; fail=1; return; }
  second_hash=$(archive_sha256 "$archive")
  check 'archive hash ignores source mtimes' "$first_hash" "$second_hash"

  if command -v python3 >/dev/null 2>&1; then
    writer_dir=$(mktemp -d)
    printf '#!/usr/bin/env bash\nexec python3 "$@"\n' > "$writer_dir/python-wrapper"
    chmod +x "$writer_dir/python-wrapper"
    VIVO_PYTHON=python3 bash "$PROJECT_ROOT/build.sh" >/dev/null
    python3_hash=$(archive_sha256 "$archive")
    VIVO_PYTHON="$writer_dir/python-wrapper" bash "$PROJECT_ROOT/build.sh" >/dev/null
    wrapper_hash=$(archive_sha256 "$archive")
    check 'all deterministic writer launcher branches are equivalent' "$python3_hash" "$wrapper_hash"
    rm -rf "$writer_dir"
  fi
}

assert_archive_reader_prefers_unzip() {
  local temp_dir marker
  temp_dir=$(mktemp -d)
  marker="$temp_dir/reader"
  printf '#!/usr/bin/env bash\nprintf "wrong reader" >&2\nexit 1\n' > "$temp_dir/tar.exe"
  chmod +x "$temp_dir/tar.exe"

  unzip() {
    printf 'unzip -Z1\n' > "$marker"
  }

  if ! PATH="$temp_dir:$PATH" list_archive_entries ignored.zip >/dev/null 2>&1; then
    printf 'FAIL  archive listing succeeds with unzip when tar.exe fails\n'
    fail=1
  elif [ "$(cat "$marker")" = 'unzip -Z1' ]; then
    printf 'PASS  archive listing prefers unzip -Z1\n'
  else
    printf 'FAIL  archive listing uses unzip -Z1\n'
    fail=1
  fi

  unset -f unzip
  rm -rf "$temp_dir"
}

assert_runtime_files_use_lf() {
  local path bad_files
  local -a runtime_files=(
    module.prop system.prop config.prop customize.sh service.sh uninstall.sh webui-action.sh
    lib/vivo_state.sh lib/google_update.sh lib/vivo_ota.sh lib/gpsu-components.txt
    lib/vivo-models.tsv webroot/index.html
    webroot/assets/app.css webroot/assets/app.js webroot/assets/i18n.js
    webroot/assets/kernelsu.js webroot/assets/state.js
    META-INF/com/google/android/update-binary
    META-INF/com/google/android/updater-script
  )

  if command -v powershell.exe >/dev/null 2>&1; then
    if ! bad_files=$(powershell.exe -NoProfile -Command '
      $moduleDir = Join-Path (Get-Location) "module"
      $files = @(
        "module.prop", "system.prop", "config.prop", "customize.sh", "service.sh", "uninstall.sh",
        "webui-action.sh", "lib/vivo_state.sh", "lib/google_update.sh", "lib/vivo_ota.sh",
        "lib/gpsu-components.txt", "lib/vivo-models.tsv",
        "webroot/index.html", "webroot/assets/app.css", "webroot/assets/app.js",
        "webroot/assets/i18n.js", "webroot/assets/kernelsu.js", "webroot/assets/state.js",
        "META-INF/com/google/android/update-binary", "META-INF/com/google/android/updater-script"
      )
      $bad = foreach ($file in $files) {
        if ([System.IO.File]::ReadAllBytes((Join-Path $moduleDir $file)) -contains 13) {
          $file
        }
      }
      if ($bad) {
        $bad
        exit 1
      }
    ' 2>&1); then
      printf 'FAIL  shipped files use LF line endings\n      CR bytes found in: %s\n' "$bad_files"
      fail=1
    else
      printf 'PASS  shipped files use LF line endings (PowerShell check)\n'
    fi
    return
  fi

  for path in "${runtime_files[@]}"; do
    if LC_ALL=C grep -q $'\r' "$MODULE_DIR/$path"; then
      printf 'FAIL  %s uses LF line endings\n' "$path"
      fail=1
    else
      printf 'PASS  %s uses LF line endings\n' "$path"
    fi
  done
}

getprop() {
  case "$1" in
    ro.vivo.product.version.incremental) printf '%s' "${PRODUCT_VERSION_FIXTURE:-16.3.13.0.W10.V000L1}" ;;
    ro.vivo.market.name) printf '%s' 'vivo X200 Pro' ;;
    ro.vendor.seed.customize.passed) printf '%s' "${DEVICE_FIXTURE:-}" ;;
    ro.boot.verifiedbootstate) printf '%s' "${SPACE_BOOT_FIXTURE:-}" ;;
    ro.boot.veritymode) printf '%s' "${SPACE_VERITY_FIXTURE:-}" ;;
    *) printf '%s' '' ;;
  esac
}
ui_print() { printf '%s\n' "$1"; }
abort() { printf 'ABORT: %s\n' "$1"; return 1; }

# Loading without MODPATH defines helpers but must not run an installation.
. "$MODULE_DIR/customize.sh"

check 'static module id' 'id=block_vivo_ota' "$(sed -n '1p' "$MODULE_DIR/module.prop")"
check 'static module name' 'name=vivo 系统更新屏蔽与异常修复' "$(sed -n '2p' "$MODULE_DIR/module.prop")"
if printf '%s' "$MODULE_VERSION" | grep -Eq '^v[0-9]+(\.[0-9]+)+$'; then
  printf 'PASS  module version format\n'
else
  printf 'FAIL  module version format: %s\n' "$MODULE_VERSION"
  fail=1
fi

expected_code=$(printf '%s' "${MODULE_VERSION#v}" | awk -F. '{n = $1 * 100 + $2 * 10; if (NF > 2) n += $3; print n}')
check 'versionCode matches version' "versionCode=$expected_code" "$(sed -n '4p' "$MODULE_DIR/module.prop")"
check 'module author is present' 'author' "$(sed -n '5p' "$MODULE_DIR/module.prop" | cut -d= -f1)"
check 'module description is present' 'description' "$(sed -n '6p' "$MODULE_DIR/module.prop" | cut -d= -f1)"
check 'module updateJson URL' 'updateJson=https://raw.githubusercontent.com/maloy20071008-cmd/vivo-ota-blocker/main/update.json' "$(sed -n '7p' "$MODULE_DIR/module.prop")"
if python3 "$PROJECT_ROOT/scripts/update_manifest.py" --check >/dev/null; then
  printf 'PASS  update.json matches module.prop\n'
else
  printf 'FAIL  update.json is missing or stale; run scripts/update_manifest.py\n'
  fail=1
fi
check 'default installer config' $'ota_enabled=1\nspace_enabled=0\ndevice_enabled=0\ndevice_ui_locked=0\nintegrity_enabled=1\ne2ee_enabled=1\ngpsu_enabled=1' "$(cat "$MODULE_DIR/config.prop")"

assert_not_contains "$MODULE_DIR/customize.sh" 'get_wechat_'
assert_not_contains "$MODULE_DIR/customize.sh" 'get_coolapk_'
assert_not_contains "$MODULE_DIR/customize.sh" 'get_github_user'
assert_not_contains "$MODULE_DIR/customize.sh" 'get_vivo_phone'
assert_not_contains "$MODULE_DIR/customize.sh" 'get_oplus_phone'
assert_not_contains "$MODULE_DIR/customize.sh" 'set_perm_recursive'
assert_not_contains "$MODULE_DIR/customize.sh" 'setprop '
assert_not_contains "$MODULE_DIR/META-INF/com/google/android/update-binary" 'find "$INSTALL_DIR"'
assert_not_contains "$MODULE_DIR/META-INF/com/google/android/update-binary" 'chmod 755'

assert_runtime_archive
assert_reproducible_archive
assert_invalid_module_versions_are_rejected
assert_archive_reader_prefers_unzip
assert_runtime_files_use_lf

GETEVENT_TMP=$(mktemp -d)
make_getevent() {
  local text="$1"
  GETEVENT_BIN="$GETEVENT_TMP/getevent"
  printf '#!/usr/bin/env bash\nprintf "%%s" %q\n' "$text" > "$GETEVENT_BIN"
  chmod +x "$GETEVENT_BIN"
}

make_getevent 'KEY_VOLUMEUP'
check 'volume up repairs' repair "$(read_repair_choice)"
make_getevent 'KEY_VOLUMEDOWN'
check 'volume down skips' skip "$(read_repair_choice)"
make_getevent $'KEY_VOLUMEDOWN\nKEY_POWER'
check 'mixed volume down event defaults to repair' repair-unexpected "$(read_repair_choice)"
mkdir -p "$GETEVENT_TMP/module"
make_getevent 'KEY_VOLUMEDOWN'
check 'volume down skips without writable TMPDIR' skip "$(MODPATH="$GETEVENT_TMP/module" TMPDIR="$GETEVENT_TMP/missing-tmp" read_repair_choice)"
make_getevent ''
check 'empty getevent defaults to repair' repair-no-input "$(read_repair_choice)"
GETEVENT_BIN="$GETEVENT_TMP/missing-getevent"
check 'missing getevent defaults to repair' repair-unavailable "$(read_repair_choice)"
make_getevent 'KEY_POWER'
check 'unrelated getevent defaults to repair' repair-unexpected "$(read_repair_choice)"
GETEVENT_BIN="$GETEVENT_TMP/getevent"
printf '#!/usr/bin/env bash\nsleep 2\n' > "$GETEVENT_BIN"
chmod +x "$GETEVENT_BIN"
check 'getevent timeout defaults to repair' repair-timeout "$(INSTALL_DELAY=0.01 read_repair_choice)"

run_install() {
  local name="$1" device="$2" boot="$3" verity="$4" key="$5"
  local tmp="$CASE_ROOT/$name"
  mkdir -p "$tmp/lib"
  cp "$MODULE_DIR/module.prop" "$tmp/module.prop"
  cp "${CONFIG_FIXTURE:-$MODULE_DIR/config.prop}" "$tmp/config.prop"
  cp "$MODULE_DIR/system.prop" "$tmp/system.prop"
  cp "$MODULE_DIR/lib/vivo_state.sh" "$tmp/lib/vivo_state.sh"
  if [ "$key" = __timeout__ ]; then
    GETEVENT_BIN="$GETEVENT_TMP/getevent"
    printf '#!/usr/bin/env bash\nsleep 2\n' > "$GETEVENT_BIN"
    chmod +x "$GETEVENT_BIN"
  else
    make_getevent "$key"
  fi
  if ! INSTALL_OUTPUT=$(MODPATH="$tmp" MODDIR="$tmp" BOOTMODE=true INSTALL_DELAY=0.01 \
    DEVICE_FIXTURE="$device" SPACE_BOOT_FIXTURE="$boot" SPACE_VERITY_FIXTURE="$verity" \
    PRODUCT_VERSION_FIXTURE="${INSTALL_PRODUCT_VERSION:-16.3.13.0.W10.V000L1}" \
    VIVO_INSTALLED_MODULE_DIR="${INSTALL_PRIOR_MODULE_DIR:-$CASE_ROOT/no-installed-module}" \
    GETEVENT_BIN="$GETEVENT_BIN" KSU="${INSTALL_KSU:-false}" \
    MAGISK_VER_CODE="${INSTALL_MAGISK_VER_CODE:-}" PATH="${INSTALL_PATH:-$PATH}" \
    FAKE_KSUD_LOG="${FAKE_KSUD_LOG:-}" . "$MODULE_DIR/customize.sh"); then
    printf 'FAIL  %s installation failed\n' "$name"
    fail=1
    return 1
  fi
  CASE_DIR="$tmp"
}

assert_config() {
  local ota="$1" space="$2" device="$3" locked="$4"
  check "$(basename "$CASE_DIR") ota config" "$ota" "$(sed -n 's/^ota_enabled=//p' "$CASE_DIR/config.prop")"
  check "$(basename "$CASE_DIR") space config" "$space" "$(sed -n 's/^space_enabled=//p' "$CASE_DIR/config.prop")"
  check "$(basename "$CASE_DIR") device config" "$device" "$(sed -n 's/^device_enabled=//p' "$CASE_DIR/config.prop")"
  check "$(basename "$CASE_DIR") ui lock config" "$locked" "$(sed -n 's/^device_ui_locked=//p' "$CASE_DIR/config.prop")"
}

CASE_ROOT=$(mktemp -d)
INTEGRITY_OFF_CONFIG="$CASE_ROOT/config-integrity-off.prop"
sed 's/^integrity_enabled=.*/integrity_enabled=0/' "$MODULE_DIR/config.prop" > "$INTEGRITY_OFF_CONFIG"
CONFIG_FIXTURE="$INTEGRITY_OFF_CONFIG"
run_install normal_normal yes green enforcing ''
assert_config 1 0 0 1
assert_file_contains "$CASE_DIR/system.prop" 'ro.vivo.product.version.incremental=16.999.999.999'
check 'normal install preserves real version for display' '16.3.13.0.W10.V000L1' "$(cat "$CASE_DIR/real-version")"
assert_file_contains "$CASE_DIR/module.prop" 'description=当前机型: vivo X200 Pro | 系统版本: 16.3.13.0.W10.V000L1 | OTA屏蔽: ✅ | 数据空间屏蔽: ∞ | 设备异常屏蔽: ∞ | 完整性伪装: ❌ | e2ee强开: ✅ | Google更新屏蔽: ✅'
assert_file_lacks "$CASE_DIR/system.prop" 'ro.vendor.seed.notification.isEnable_1=0'
assert_file_lacks "$CASE_DIR/system.prop" 'ro.vendor.seed.notification.isEnable_3=0'
assert_not_contains "$CASE_DIR/module.prop" 'OriginOS 3-7 通用'
assert_not_contains "$CASE_DIR/module.prop" '已启用'
assert_not_contains "$CASE_DIR/module.prop" '未启用'
assert_text_not_contains "$INSTALL_OUTPUT" '修复选择'
assert_text_contains "$INSTALL_OUTPUT" '设备异常检查: ✓'
assert_text_contains "$INSTALL_OUTPUT" '数据空间检查: ✓'
assert_text_not_contains "$INSTALL_OUTPUT" '音量+：修复[推荐]'

PRIOR_MODULE_DIR="$CASE_ROOT/installed-block-vivo-ota"
mkdir -p "$PRIOR_MODULE_DIR"
printf '%s\n' '16.3.13.0.W10.V000L1' > "$PRIOR_MODULE_DIR/real-version"
INSTALL_PRODUCT_VERSION=16.999.999.999
INSTALL_PRIOR_MODULE_DIR="$PRIOR_MODULE_DIR"
run_install update_after_reboot yes green enforcing ''
check 'module update preserves the installed trusted real version' '16.3.13.0.W10.V000L1' "$(cat "$CASE_DIR/real-version")"
assert_file_contains "$CASE_DIR/system.prop" 'ro.vivo.product.version.incremental=16.999.999.999'
assert_file_contains "$CASE_DIR/module.prop" 'description=当前机型: vivo X200 Pro | 系统版本: 16.3.13.0.W10.V000L1 | OTA屏蔽: ✅ | 数据空间屏蔽: ∞ | 设备异常屏蔽: ∞ | 完整性伪装: ❌ | e2ee强开: ✅ | Google更新屏蔽: ✅'
assert_text_contains "$INSTALL_OUTPUT" '版本：16.3.13.0.W10.V000L1'
unset INSTALL_PRODUCT_VERSION INSTALL_PRIOR_MODULE_DIR

PRIOR_PROP_MODULE_DIR="$CASE_ROOT/installed-block-vivo-ota-prop-only"
mkdir -p "$PRIOR_PROP_MODULE_DIR"
cat > "$PRIOR_PROP_MODULE_DIR/module.prop" <<'EOF'
id=block_vivo_ota
name=vivo 系统更新屏蔽与异常修复
version=v1.2
versionCode=120
author=酷安@酷狗贼 | 刷机|ROOT 加群 1039639227
description=当前机型: vivo X200 Pro | 系统版本: 16.3.13.0.W10.V000L1 | OTA屏蔽: ✅ | 数据空间屏蔽: ∞ | 设备异常屏蔽: ∞
EOF
INSTALL_PRODUCT_VERSION=16.999.999.999
INSTALL_PRIOR_MODULE_DIR="$PRIOR_PROP_MODULE_DIR"
run_install update_from_prior_module_prop yes green enforcing ''
check 'module update reads real version from prior module.prop' '16.3.13.0.W10.V000L1' "$(cat "$CASE_DIR/real-version")"
assert_file_contains "$CASE_DIR/system.prop" 'ro.vivo.product.version.incremental=16.999.999.999'
assert_text_contains "$INSTALL_OUTPUT" '版本：16.3.13.0.W10.V000L1'
unset INSTALL_PRODUCT_VERSION INSTALL_PRIOR_MODULE_DIR

run_install abnormal_normal no green enforcing KEY_VOLUMEUP
assert_config 1 0 1 0
assert_file_contains "$CASE_DIR/system.prop" 'ro.vendor.seed.notification.isEnable_1=0'
assert_file_contains "$CASE_DIR/system.prop" 'ro.vendor.seed.notification.isEnable_3=0'
assert_text_contains "$INSTALL_OUTPUT" '设备异常检查: 异常'
assert_text_contains "$INSTALL_OUTPUT" '数据空间检查: ✓'
assert_text_contains "$INSTALL_OUTPUT" '音量+：修复[推荐]'
assert_text_contains "$INSTALL_OUTPUT" '音量-：跳过修复'
assert_text_contains "$INSTALL_OUTPUT" '选择结果: 修复'
assert_text_contains "$INSTALL_OUTPUT" '正在修复…'
assert_text_contains "$INSTALL_OUTPUT" '修复完成'
assert_text_not_contains "$INSTALL_OUTPUT" 'ro.vendor.seed.notification'

run_install normal_abnormal yes orange enforcing KEY_VOLUMEUP
assert_config 1 1 0 1
assert_file_contains "$CASE_DIR/system.prop" 'ro.vendor.seed.notification.isEnable_2=0'
assert_text_contains "$INSTALL_OUTPUT" '设备异常检查: ✓'
assert_text_contains "$INSTALL_OUTPUT" '数据空间检查: 异常'

run_install abnormal_abnormal no orange enforcing KEY_VOLUMEDOWN
assert_config 1 0 0 0
assert_file_lacks "$CASE_DIR/system.prop" 'ro.vendor.seed.notification.isEnable_2=0'
assert_file_lacks "$CASE_DIR/system.prop" 'ro.vendor.seed.notification.isEnable_1=0'
assert_text_contains "$INSTALL_OUTPUT" '设备异常检查: 异常'
assert_text_contains "$INSTALL_OUTPUT" '数据空间检查: 异常'
assert_text_contains "$INSTALL_OUTPUT" '选择结果: 跳过修复'
assert_text_contains "$INSTALL_OUTPUT" '已跳过修复'
assert_text_not_contains "$INSTALL_OUTPUT" '正在修复…'

run_install unknown_unknown '' '' '' KEY_VOLUMEDOWN
assert_config 1 0 0 1
assert_text_not_contains "$INSTALL_OUTPUT" '修复选择'
assert_text_contains "$INSTALL_OUTPUT" '设备异常检查: 状态无法确认'
assert_text_contains "$INSTALL_OUTPUT" '数据空间检查: 状态无法确认'

run_install timeout_defaults_to_repair no green enforcing __timeout__
assert_config 1 0 1 0
assert_text_contains "$INSTALL_OUTPUT" '等待超时，已默认选择修复'
assert_text_contains "$INSTALL_OUTPUT" '正在修复…'
assert_text_contains "$INSTALL_OUTPUT" '修复完成'

run_install no_input_defaults_to_repair no green enforcing ''
assert_config 1 0 1 0
assert_text_contains "$INSTALL_OUTPUT" '未读取到有效按键，已默认选择修复'
assert_text_contains "$INSTALL_OUTPUT" '选择结果: 修复（默认）'

CONFIG_FIXTURE=
run_install integrity_defaults yes green enforcing ''
assert_config 1 0 0 1
assert_file_contains "$CASE_DIR/system.prop" 'ro.boot.verifiedbootstate=green'
assert_file_contains "$CASE_DIR/system.prop" 'ro.boot.veritymode=enforcing'
assert_file_contains "$CASE_DIR/system.prop" 'persist.sys.is_root=0'
assert_file_contains "$CASE_DIR/system.prop" 'ro.vendor.seed.notification.isEnable_1=0'
assert_file_contains "$CASE_DIR/system.prop" 'ro.vendor.seed.notification.isEnable_2=0'
assert_file_contains "$CASE_DIR/system.prop" 'persist.vivo.e2ee_force=1'
assert_file_contains "$CASE_DIR/module.prop" 'description=当前机型: vivo X200 Pro | 系统版本: 16.3.13.0.W10.V000L1 | OTA屏蔽: ✅ | 数据空间屏蔽: ∞ | 设备异常屏蔽: ∞ | 完整性伪装: ✅ | e2ee强开: ✅ | Google更新屏蔽: ✅'

KSU_TEST_BIN="$CASE_ROOT/ksu-bin"
FAKE_KSUD_LOG="$CASE_ROOT/ksud.log"
mkdir -p "$KSU_TEST_BIN"
cat > "$KSU_TEST_BIN/ksud" <<'EOF'
#!/usr/bin/env bash
if [ "$1 $2 $3" = 'module config list' ]; then
  exit 0
fi
if [ "$1 $2 $3" = 'module config get' ]; then
  exit 1
fi
if [ "$1 $2 $3" = 'module config set' ]; then
  printf '%s=%s\n' "$4" "$5" >> "$FAKE_KSUD_LOG"
  exit 0
fi
exit 1
EOF
chmod +x "$KSU_TEST_BIN/ksud"
INSTALL_KSU=true
INSTALL_MAGISK_VER_CODE=25200
INSTALL_PATH="$KSU_TEST_BIN:$PATH"
export FAKE_KSUD_LOG
run_install kernelsu_backend yes green enforcing ''
assert_config 1 0 0 1
assert_file_contains "$FAKE_KSUD_LOG" 'ota_enabled=1'
assert_file_contains "$FAKE_KSUD_LOG" 'override.description=当前机型: vivo X200 Pro | 系统版本: 16.3.13.0.W10.V000L1 | OTA屏蔽: ✅ | 数据空间屏蔽: ∞ | 设备异常屏蔽: ∞ | 完整性伪装: ✅ | e2ee强开: ✅ | Google更新屏蔽: ✅'
unset INSTALL_KSU INSTALL_MAGISK_VER_CODE INSTALL_PATH FAKE_KSUD_LOG

rm -rf "$GETEVENT_TMP" "$CASE_ROOT"
exit "$fail"
