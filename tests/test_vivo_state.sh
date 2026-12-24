#!/usr/bin/env bash

set -u

TEST_DIR=$(mktemp -d)
MODDIR="$TEST_DIR/module"
TEST_BIN="$TEST_DIR/bin"
export MODDIR
VIVO_CONFIG_BACKEND=file
export VIVO_CONFIG_BACKEND
ORIGINAL_PATH=$PATH
export TEST_DIR

cleanup() {
  rm -rf "$TEST_DIR"
}
trap cleanup EXIT

mkdir -p "$MODDIR/lib" "$TEST_BIN"
cp "$(cd "$(dirname "$0")/.." && pwd)/module/lib/vivo-models.tsv" "$MODDIR/lib/vivo-models.tsv"
cat > "$MODDIR/module.prop" <<'EOF'
id=block_vivo_ota
name=vivo 屏蔽系统更新
versionCode=120
author=test author
description=original description
EOF
cat > "$TEST_BIN/ksud" <<'EOF'
#!/usr/bin/env bash

if [ "$1 $2 $3" = 'module config list' ]; then
  exit "${FAKE_KSUD_EXIT:-0}"
fi

if [ "$1 $2 $3" = 'module config get' ]; then
  if [ -z "${FAKE_KSUD_OUTPUT:-}" ]; then
    exit 1
  fi
  printf '%s' "$FAKE_KSUD_OUTPUT"
  exit "${FAKE_KSUD_EXIT:-0}"
fi

if [ "$1 $2 $3" = 'module config set' ]; then
  printf '%s|%s|%s|%s|%s|%s\n' "$KSU_MODULE" "$1" "$2" "$3" "$4" "$5" > "$FAKE_KSUD_LOG"
  exit "${FAKE_KSUD_EXIT:-0}"
fi

exit 1
EOF
chmod +x "$TEST_BIN/ksud"

passed=
oem=
seed=
rpmb=
verifiedbootstate=
veritymode=
product_market_name=
product_model=
product_brand=
product_model_codename=
product_version=
legacy_full_version=
legacy_system_version=
bbk_version=
carton_version=
default_version=
dyn_product_version=
dyn_software_version=
build_version_incremental=
build_version=
android_build_incremental=

getprop() {
  case "$1" in
    ro.vendor.seed.customize.passed) printf '%s' "$passed" ;;
    ro.vivo.oem.name) printf '%s' "$oem" ;;
    ro.vendor.seed.customize) printf '%s' "$seed" ;;
    ro.vendor.rpmb.customize) printf '%s' "$rpmb" ;;
    ro.boot.verifiedbootstate) printf '%s' "$verifiedbootstate" ;;
    ro.boot.veritymode) printf '%s' "$veritymode" ;;
    ro.vivo.market.name) printf '%s' "$product_market_name" ;;
    ro.product.model) printf '%s' "$product_model" ;;
    ro.product.brand) printf '%s' "$product_brand" ;;
    ro.product.model.bbk) printf '%s' "$product_model_codename" ;;
    ro.vivo.product.version.incremental) printf '%s' "$product_version" ;;
    ro.vivo.product.version) printf '%s' "$legacy_full_version" ;;
    ro.vivo.system.product.version) printf '%s' "$legacy_system_version" ;;
    ro.build.version.bbk) printf '%s' "$bbk_version" ;;
    ro.vivo.carton.version) printf '%s' "$carton_version" ;;
    ro.vivo.default.version) printf '%s' "$default_version" ;;
    ro.vivo.dyn.product.version) printf '%s' "$dyn_product_version" ;;
    ro.vivo.dyn.software.version) printf '%s' "$dyn_software_version" ;;
    ro.vivo.build.version.incremental) printf '%s' "$build_version_incremental" ;;
    ro.vivo.build.version) printf '%s' "$build_version" ;;
    ro.build.version.incremental) printf '%s' "$android_build_incremental" ;;
    *) return 1 ;;
  esac
}

check() {
  local label=$1 expected=$2 actual=$3
  if [ "$expected" != "$actual" ]; then
    printf 'FAIL: %s\n  expected: <%s>\n  actual:   <%s>\n' "$label" "$expected" "$actual" >&2
    failures=$((failures + 1))
  else
    printf 'PASS: %s\n' "$label"
  fi
}

failures=0

# shellcheck source=/dev/null
. "$(cd "$(dirname "$0")/.." && pwd)/module/lib/vivo_state.sh"

passed=yes oem=wrong seed=PD2057C_CN rpmb=PD2057C_CN
check "passed=yes wins OEM mismatch" normal "$(detect_device_status)"

passed= oem=PD2057C_CN seed=PD2057C_CN rpmb=PD2057C_CN
check "matched OEM values are normal" normal "$(detect_device_status)"

passed= oem=PD2057C_CN seed=PD2057C_CN rpmb=other
check "mismatched OEM values are abnormal" abnormal "$(detect_device_status)"

passed= oem= seed= rpmb=
check "missing OEM evidence is unknown" unknown "$(detect_device_status)"

verifiedbootstate=green veritymode=enforcing
check "green enforcing is normal" normal "$(detect_space_status)"

verifiedbootstate=orange veritymode=enforcing
check "orange enforcing is abnormal" abnormal "$(detect_space_status)"

verifiedbootstate=green veritymode=
check "single boot state is unknown" unknown "$(detect_space_status)"

check "normal status ignores a disabled saved rule" '∞' "$(description_symbol normal 0)"
check "normal status ignores an enabled saved rule" '∞' "$(description_symbol normal 1)"
check "abnormal status with an enabled rule is repaired" '✅' "$(description_symbol abnormal 1)"
check "abnormal status with a disabled rule is skipped" '❌' "$(description_symbol abnormal 0)"
check "unknown status is not repaired" '❌' "$(description_symbol unknown 1)"

check "newline is removed from model" "vivo X200 Pro" "$(sanitize_single_line $'vivo X200\nPro')"

check "long vivo version is lifted above future updates" "16.999.999.999" "$(transform_ota_version '16.3.13.0.W10.V000L1')"
check "forged vivo version transformation is idempotent" "16.999.999.999" "$(transform_ota_version '16.999.999.999')"
check "letter prefixed vivo version keeps its prefix" "PD2301B_A_16.999.999.999" "$(transform_ota_version 'PD2301B_A_16.3.13.0.W10.V000L1')"
check "version on .19 also blocks future updates" "16.999.999.999" "$(transform_ota_version '16.1.19.0.W30.V000L1')"
check "current Z10x/T4x version blocks future updates" "16.999.999.999" "$(transform_ota_version '16.1.20.1.W30.V000L1')"
check "prefixed forged version transformation is idempotent" "PD2301B_A_16.999.999.999" "$(transform_ota_version 'PD2301B_A_16.999.999.999')"
check "old Funtouch prefixed version keeps its prefix" "PD2054B_A_1.999.999.999" "$(transform_ota_version 'PD2054B_A_1.20.10')"
check "old Funtouch prefixed version has numeric form" "1.999.999.999" "$(transform_ota_version_numeric 'PD2054B_A_1.20.10')"
check "short legacy vivo version is lifted" "8.999.999.999" "$(transform_ota_version '8.70.9')"
check "recovery suffix version is lifted" "6.999.999.999" "$(transform_ota_version '6.17.3-forRecovery')"
for bad_tail in '16.1abc' '16.' '16.1..2' '16.1.'; do
  if transform_ota_version "$bad_tail" >/dev/null; then
    printf 'FAIL: malformed version %s was accepted\n' "$bad_tail" >&2
    failures=$((failures + 1))
  else
    printf 'PASS: malformed version %s is rejected\n' "$bad_tail"
  fi
done
if is_trusted_real_version '16.1.20.1.W30.V000L1'; then
  printf 'PASS: genuine vivo version is trusted as real\n'
else
  printf 'FAIL: genuine vivo version is rejected\n' >&2
  failures=$((failures + 1))
fi
if is_trusted_real_version '16.3.13.999'; then
  printf 'FAIL: old forged .999 version is accepted as real\n' >&2
  failures=$((failures + 1))
else
  printf 'PASS: old forged .999 version is rejected\n'
fi
if is_trusted_real_version '16.999.999.999'; then
  printf 'FAIL: new forged max version is accepted as real\n' >&2
  failures=$((failures + 1))
else
  printf 'PASS: new forged max version is rejected\n'
fi
if is_trusted_real_version 'PD2054B_A_1.20.10'; then
  printf 'PASS: old Funtouch prefixed version is trusted as real\n'
else
  printf 'FAIL: old Funtouch prefixed version is rejected\n' >&2
  failures=$((failures + 1))
fi
if is_trusted_real_version 'PD2054B_A_1.999.999.999'; then
  printf 'FAIL: prefixed forged max version is accepted as real\n' >&2
  failures=$((failures + 1))
else
  printf 'PASS: prefixed forged max version is rejected\n'
fi
product_model=I2404
check "iQOO Z10x model is identified" "iQOO Z10x (I2404)" "$(get_device_model)"
product_model=V2437
check "vivo T4x 5G model is identified" "vivo T4x 5G (V2437)" "$(get_device_model)"
product_model=V2413 product_brand=vivo
check "catalog model resolves a vivo marketing name" "vivo X200 Pro (V2413)" "$(get_device_model)"
product_model=V2054A product_brand=iqoo
check "brand-specific iQOO model mapping is used" "iQOO U3x (V2054A)" "$(get_device_model)"
product_model=V2054A product_brand=vivo
check "brand-specific vivo model mapping is used" "vivo Y31s (V2054A)" "$(get_device_model)"
product_model= product_brand=iqoo product_model_codename=PD2445F_EX
check "codename fallback identifies iQOO Z10x" "iQOO Z10x (PD2445F_EX)" "$(get_device_model)"
product_model= product_brand=vivo product_model_codename=PD2445F_EX
check "codename fallback identifies vivo T4x 5G" "vivo T4x 5G (PD2445F_EX)" "$(get_device_model)"
product_model= product_brand= product_model_codename=
product_model='vivo X200 Pro'
check "unknown model falls back to the raw prop" "vivo X200 Pro" "$(get_device_model)"
product_model=

# 多代固件版本属性：主属性缺失或被旧版伪装时，从完整格式属性恢复真实版本。
product_version=
legacy_full_version=PD2054B_A_1.20.10
check "old Funtouch full version prop is discovered" "PD2054B_A_1.20.10" "$(read_reported_ota_version)"
check "install resolves real version from old Funtouch props" "PD2054B_A_1.20.10" "$(resolve_install_real_version '1.999.999.999')"
product_version=16.1.20.1.999
legacy_full_version=PD2445BF_EX_A_16.1.20.1.W30.V000L1
legacy_system_version=PD2445F_EX_A_16.1.20.1.W30
bbk_version=PD2445BF_EX_A_16.1.20.1.W30.V000L1
carton_version=PD2445BF_EX_A_16.1.20.1.W30.V000L1
default_version=PD2445F_EX_A_16.1.20.1.W30.V000L1
dyn_product_version=PD2445F_EX_A_16.1.20.1.W30
dyn_software_version=PD2445F_EX_A_16.1.20.1.W30
build_version_incremental=16.1.20.1.W30
build_version=PD2445BF_EX_A_16.1.20.1.W30
android_build_incremental=compiler261116112719
check "forged primary version falls back to full firmware prop" "PD2445BF_EX_A_16.1.20.1.W30.V000L1" "$(get_real_version)"
check "install resolves real version from full firmware prop" "PD2445BF_EX_A_16.1.20.1.W30.V000L1" "$(resolve_install_real_version '16.999.999.999')"

product_version=16.1.20.1.W30.V000L1
config_set ota_enabled 1
config_set space_enabled 0
config_set device_enabled 0
config_set e2ee_enabled 0
render_system_prop '16.1.20.1.W30.V000L1'
expected_multi_prop='ro.vivo.product.version.incremental=16.999.999.999
ro.vivo.product.version=PD2445BF_EX_A_16.999.999.999
ro.vivo.system.product.version=PD2445F_EX_A_16.999.999.999
ro.build.version.bbk=PD2445BF_EX_A_16.999.999.999
ro.vivo.carton.version=PD2445BF_EX_A_16.999.999.999
ro.vivo.default.version=PD2445F_EX_A_16.999.999.999
ro.vivo.dyn.product.version=PD2445F_EX_A_16.999.999.999
ro.vivo.dyn.software.version=PD2445F_EX_A_16.999.999.999
ro.vivo.build.version.incremental=16.999.999.999
ro.vivo.build.version=PD2445BF_EX_A_16.999.999.999'
check "all present vivo firmware props are spoofed in their original format" "$expected_multi_prop" "$(cat "$MODDIR/system.prop")"

product_version=
legacy_full_version=PD2054B_A_1.20.10
legacy_system_version=
bbk_version=PD2054B_A_1.20.10
carton_version=
default_version=
dyn_product_version=
dyn_software_version=
build_version_incremental=1.20.10
build_version=
android_build_incremental=
render_system_prop 'PD2054B_A_1.20.10'
expected_old_prop='ro.vivo.product.version.incremental=1.999.999.999
ro.vivo.product.version=PD2054B_A_1.999.999.999
ro.build.version.bbk=PD2054B_A_1.999.999.999
ro.vivo.build.version.incremental=1.999.999.999'
check "old Funtouch device writes numeric primary and prefixed extra props" "$expected_old_prop" "$(cat "$MODDIR/system.prop")"
product_version=
legacy_full_version=
legacy_system_version=
bbk_version=
carton_version=
default_version=
dyn_product_version=
dyn_software_version=
build_version_incremental=
build_version=
android_build_incremental=
config_set ota_enabled 0
config_set space_enabled 0
config_set device_enabled 0
config_set e2ee_enabled 1

if transform_ota_version 'invalid-version' >/dev/null; then
  printf 'FAIL: invalid vivo version transformation is rejected\n' >&2
  failures=$((failures + 1))
else
  printf 'PASS: invalid vivo version transformation is rejected\n'
fi

config_set ota_enabled 1
config_set space_enabled 1
config_set device_enabled 1
expected_system_prop='ro.vivo.product.version.incremental=16.999.999.999
ro.vendor.seed.notification.isEnable_2=0
ro.vendor.seed.notification.isEnable_1=0
ro.vendor.seed.notification.isEnable_3=0
persist.vivo.e2ee_force=1'
render_system_prop '16.3.13.0.W10.V000L1'
check "enabled options render exact system.prop" "$expected_system_prop" "$(cat "$MODDIR/system.prop")"

config_set ota_enabled 0
config_set space_enabled 0
config_set device_enabled 0
config_set e2ee_enabled 0
render_system_prop '16.3.13.999'
check "disabled options render empty system.prop" '' "$(cat "$MODDIR/system.prop")"
config_set e2ee_enabled 1

printf 'sentinel\n' > "$MODDIR/system.prop"
mkdir "$MODDIR/.system.prop.tmp.$$"
if render_system_prop '16.3.13.999'; then
  printf 'FAIL: render failure is reported\n' >&2
  failures=$((failures + 1))
else
  printf 'PASS: render failure is reported\n'
fi
check "failed render preserves previous system.prop" sentinel "$(cat "$MODDIR/system.prop")"
rmdir "$MODDIR/.system.prop.tmp.$$"

if config_set unknown_key 1; then
  printf 'FAIL: unknown config key is rejected\n' >&2
  failures=$((failures + 1))
else
  printf 'PASS: unknown config key is rejected\n'
fi
if config_set ota_enabled invalid; then
  printf 'FAIL: invalid config value is rejected\n' >&2
  failures=$((failures + 1))
else
  printf 'PASS: invalid config value is rejected\n'
fi
check "stored configuration is readable" 0 "$(config_get ota_enabled)"

VIVO_CONFIG_BACKEND=ksu
export FAKE_KSUD_OUTPUT FAKE_KSUD_EXIT
PATH="$TEST_DIR/no-ksud:$ORIGINAL_PATH"
check "missing KSU config defaults to zero" 0 "$(config_get ota_enabled)"

PATH="$TEST_BIN:$ORIGINAL_PATH"
FAKE_KSUD_OUTPUT=1 FAKE_KSUD_EXIT=0
check "valid KSU config is read" 1 "$(config_get ota_enabled)"

FAKE_KSUD_OUTPUT=1 FAKE_KSUD_EXIT=1
check "failed KSU config defaults to zero" 0 "$(config_get ota_enabled)"

FAKE_KSUD_OUTPUT= FAKE_KSUD_EXIT=0
check "empty KSU config defaults to zero" 0 "$(config_get ota_enabled)"

FAKE_KSUD_OUTPUT=not-a-flag FAKE_KSUD_EXIT=0
check "malformed KSU config defaults to zero" 0 "$(config_get ota_enabled)"

VIVO_CONFIG_BACKEND=file
PATH=$ORIGINAL_PATH
product_model=$'vivo X200\r\ninjected=model'
product_version=$'16.3\r\ninjected=version'
passed=yes
verifiedbootstate=green veritymode=enforcing
preserve_real_version "$product_version"
config_set ota_enabled 1
config_set space_enabled 0
config_set device_enabled 1
refresh_description
expected_module_prop='id=block_vivo_ota
name=vivo 屏蔽系统更新
versionCode=120
author=test author
description=当前机型: vivo X200 injected=model | 系统版本: 16.3 injected=version | OTA屏蔽: ✅ | 数据空间屏蔽: ∞ | 设备异常屏蔽: ∞ | 完整性伪装: ❌ | e2ee强开: ✅ | Google更新屏蔽: ✅'
check "description only changes its own sanitized line" "$expected_module_prop" "$(cat "$MODDIR/module.prop")"

product_version=16.3.13.999
check "stored real version survives the OTA property override" '16.3 injected=version' "$(get_real_version)"

product_model='vivo\X200'
product_version='16.3\13'
preserve_real_version "$product_version"
refresh_description
check "description preserves literal backslashes" 'description=当前机型: vivo\X200 | 系统版本: 16.3\13 | OTA屏蔽: ✅ | 数据空间屏蔽: ∞ | 设备异常屏蔽: ∞ | 完整性伪装: ❌ | e2ee强开: ✅ | Google更新屏蔽: ✅' "$(tail -n 1 "$MODDIR/module.prop")"

VIVO_CONFIG_BACKEND=ksu
PATH="$TEST_BIN:$ORIGINAL_PATH"
FAKE_KSUD_LOG="$TEST_DIR/ksud.log"
export FAKE_KSUD_LOG
FAKE_KSUD_EXIT=0
FAKE_KSUD_OUTPUT=1
refresh_description
check "KSU description override is stored" 'block_vivo_ota|module|config|set|override.description|当前机型: vivo\X200 | 系统版本: 16.3\13 | OTA屏蔽: ✅ | 数据空间屏蔽: ∞ | 设备异常屏蔽: ∞ | 完整性伪装: ✅ | e2ee强开: ✅ | Google更新屏蔽: ✅' "$(cat "$FAKE_KSUD_LOG")"

FAKE_KSUD_OUTPUT=not-a-flag
passed= oem= seed= rpmb=
expected_status='model=vivo\X200
version=16.3\13
root=KernelSU
ota=1
space=0
space_status=normal
device=1
device_status=unknown
device_ui_locked=0
integrity=0
e2ee=1
gpsu=1'
check "malformed KSU status uses the synchronized file fallback" "$expected_status" "$(emit_status)"
VIVO_CONFIG_BACKEND=file
PATH=$ORIGINAL_PATH

unset VIVO_CONFIG_BACKEND
KSU=true
MAGISK_VER_CODE=25200
PATH="$TEST_BIN:$ORIGINAL_PATH"
FAKE_KSUD_EXIT=0
FAKE_KSUD_OUTPUT=
select_config_backend
check "official KernelSU installer compatibility variables still select KSU backend" ksu "$VIVO_CONFIG_BACKEND"

unset VIVO_CONFIG_BACKEND
PATH="$TEST_DIR/no-ksud:$ORIGINAL_PATH"
select_config_backend
check "KernelSU without ksud falls back to file backend" file "$VIVO_CONFIG_BACKEND"

unset VIVO_CONFIG_BACKEND
PATH="$TEST_BIN:$ORIGINAL_PATH"
FAKE_KSUD_EXIT=1
select_config_backend
check "failing ksud falls back to file backend" file "$VIVO_CONFIG_BACKEND"

unset VIVO_CONFIG_BACKEND
KSU=false
MAGISK_VER_CODE=27000
FAKE_KSUD_EXIT=0
select_config_backend
check "Magisk selects file backend even when ksud is on PATH" file "$VIVO_CONFIG_BACKEND"

unset MAGISK_VER_CODE
KSU=true
unset VIVO_CONFIG_BACKEND
PATH="$TEST_BIN:$ORIGINAL_PATH"
FAKE_KSUD_EXIT=0
FAKE_KSUD_OUTPUT=1
select_config_backend
config_set ota_enabled 0
check "successful KSU writes keep a file fallback in sync" 0 "$(sed -n 's/^ota_enabled=//p' "$MODDIR/config.prop")"

PERSIST_MODDIR="$TEST_DIR/persistent-fallback-module"
PERSIST_BIN="$TEST_DIR/persistent-fallback-bin"
STATE_LIB="$(cd "$(dirname "$0")/.." && pwd)/module/lib/vivo_state.sh"
mkdir -p "$PERSIST_MODDIR" "$PERSIST_BIN"
cat > "$PERSIST_MODDIR/config.prop" <<'EOF'
ota_enabled=1
space_enabled=0
device_enabled=0
device_ui_locked=0
EOF
cat > "$PERSIST_BIN/ksud" <<'EOF'
#!/usr/bin/env bash
if [ "$1 $2 $3" = 'module config list' ]; then
  exit 0
fi
if [ "$1 $2 $3" = 'module config get' ]; then
  case "$4" in
    ota_enabled) printf 1 ;;
    *) printf 0 ;;
  esac
  exit 0
fi
if [ "$1 $2 $3" = 'module config set' ]; then
  exit 1
fi
exit 1
EOF
chmod +x "$PERSIST_BIN/ksud"

first_fallback_value=$(MODDIR="$PERSIST_MODDIR" VIVO_CONFIG_BACKEND= PATH="$PERSIST_BIN:$ORIGINAL_PATH" KSU=true STATE_LIB="$STATE_LIB" \
  bash -c '. "$STATE_LIB"; initialize_config_backend && config_set ota_enabled 0 && config_get ota_enabled')
check "failed KSU setter writes the requested file fallback" 0 "$first_fallback_value"

next_process_value=$(MODDIR="$PERSIST_MODDIR" VIVO_CONFIG_BACKEND= PATH="$PERSIST_BIN:$ORIGINAL_PATH" KSU=true STATE_LIB="$STATE_LIB" \
  bash -c '. "$STATE_LIB"; initialize_config_backend && config_get ota_enabled')
check "file fallback remains authoritative after a new process re-sources the library" 0 "$next_process_value"

unset KSU
VIVO_CONFIG_BACKEND=file
PATH=$ORIGINAL_PATH

if [ "$failures" -ne 0 ]; then
  printf '%s test(s) failed\n' "$failures" >&2
  exit 1
fi

printf 'All vivo state tests passed\n'
