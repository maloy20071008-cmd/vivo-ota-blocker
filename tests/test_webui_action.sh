#!/usr/bin/env bash

set -uo pipefail

MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/module"
TMP=$(mktemp -d)
TEST_BIN="$TMP/bin"
OUTPUT=
STATUS=0

cleanup() {
  rm -rf "$TMP"
}
trap cleanup EXIT

mkdir -p "$TEST_BIN"
cp -R "$MODULE_DIR" "$TMP/module"
TMP="$TMP/module"
sed -i 's/^integrity_enabled=.*/integrity_enabled=0/' "$TMP/config.prop"

cat > "$TEST_BIN/getprop" <<'EOF'
#!/usr/bin/env bash

case "$1" in
  ro.vivo.market.name) printf '%s' 'vivo X200 Pro' ;;
  ro.vivo.product.version.incremental) printf '%s' "${PRODUCT_VERSION:-16.3.13.0.W10.V000L1}" ;;
  ro.vendor.seed.customize.passed) printf '%s' "${DEVICE_PASSED:-}" ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$TEST_BIN/getprop"

failures=0

fail() {
  printf 'FAIL: %s\n' "$1" >&2
  failures=$((failures + 1))
}

assert_line() {
  local expected=$1 actual=$2
  if printf '%s\n' "$actual" | grep -Fqx "$expected"; then
    printf 'PASS: output contains %s\n' "$expected"
  else
    fail "output does not contain <$expected>"
  fi
}

assert_equal() {
  local label=$1 expected=$2 actual=$3
  if [ "$expected" = "$actual" ]; then
    printf 'PASS: %s\n' "$label"
  else
    printf 'FAIL: %s\n  expected: <%s>\n  actual:   <%s>\n' "$label" "$expected" "$actual" >&2
    failures=$((failures + 1))
  fi
}

assert_nonzero() {
  if [ "$STATUS" -ne 0 ]; then
    printf 'PASS: action was rejected\n'
  else
    fail 'action unexpectedly succeeded'
  fi
}

assert_not_exists() {
  if [ ! -e "$1" ]; then
    printf 'PASS: %s was not created\n' "$1"
  else
    fail "$1 was created"
  fi
}

assert_file_contains() {
  local file=$1 text=$2
  if grep -Fqx "$text" "$file"; then
    printf 'PASS: %s contains %s\n' "$(basename "$file")" "$text"
  else
    fail "$file does not contain <$text>"
  fi
}

assert_file_lacks() {
  local file=$1 text=$2
  if grep -Fqx "$text" "$file"; then
    fail "$file unexpectedly contains <$text>"
  else
    printf 'PASS: %s lacks %s\n' "$(basename "$file")" "$text"
  fi
}

run_action() {
  set +e
  OUTPUT=$(MODDIR="$TMP" VIVO_CONFIG_BACKEND=file PATH="$TEST_BIN:$PATH" \
    GPSU_LOG="$TMP/block_gpsu.log" GPSU_IFW_DIR="$TMP/ifw" \
    VIVO_OTA_LOG="$TMP/block_vivo_ota.log" \
    VIVO_OTA_APPLIED_PACKAGES="$TMP/ota-applied-packages.list" \
    VIVO_OTA_SETTINGS_DIR="$TMP/ota-settings-backup" \
    bash "$TMP/webui-action.sh" "$@" 2>&1)
  STATUS=$?
  set -e
}

run_action status
assert_equal 'status exits successfully' 0 "$STATUS"
assert_equal 'status protocol is exactly twelve fixed lines' $'model=vivo X200 Pro\nversion=16.3.13.0.W10.V000L1\nroot=Unknown\nota=1\nspace=0\nspace_status=unknown\ndevice=0\ndevice_status=unknown\ndevice_ui_locked=1\nintegrity=0\ne2ee=1\ngpsu=1' "$OUTPUT"
assert_line 'ota=1' "$OUTPUT"

printf '%s\n' '16.3.13.0.W10.V000L1' > "$TMP/real-version"
export PRODUCT_VERSION=16.999.999.999

run_action set ota 0
assert_equal 'ota set exits successfully' 0 "$STATUS"
assert_line 'ota=0' "$OUTPUT"
assert_file_contains "$TMP/block_vivo_ota.log" 'Restored vivo update packages and settings'

run_action set ota 1
assert_equal 'ota re-enable exits successfully after reboot override' 0 "$STATUS"
assert_file_contains "$TMP/system.prop" 'ro.vivo.product.version.incremental=16.999.999.999'
assert_line 'version=16.3.13.0.W10.V000L1' "$OUTPUT"
assert_file_contains "$TMP/block_vivo_ota.log" 'Done.'

run_action set space 1
assert_equal 'space set exits successfully' 0 "$STATUS"
assert_file_contains "$TMP/system.prop" 'ro.vendor.seed.notification.isEnable_2=0'

DEVICE_PASSED=no run_action set device 1
assert_equal 'abnormal device set exits successfully' 0 "$STATUS"
assert_file_contains "$TMP/system.prop" 'ro.vendor.seed.notification.isEnable_1=0'

DEVICE_PASSED=yes run_action status
assert_equal 'abnormal to normal reconciliation succeeds' 0 "$STATUS"
assert_line 'device=0' "$OUTPUT"
assert_line 'device_ui_locked=1' "$OUTPUT"
assert_file_lacks "$TMP/system.prop" 'ro.vendor.seed.notification.isEnable_1=0'
assert_file_lacks "$TMP/system.prop" 'ro.vendor.seed.notification.isEnable_3=0'
assert_file_contains "$TMP/module.prop" 'description=当前机型: vivo X200 Pro | 系统版本: 16.3.13.0.W10.V000L1 | OTA屏蔽: ✅ | 数据空间屏蔽: ❌ | 设备异常屏蔽: ∞ | 完整性伪装: ❌ | e2ee强开: ✅ | Google更新屏蔽: ✅'

DEVICE_PASSED=yes run_action set device 0
assert_nonzero
assert_equal 'normal device keeps repaired setting cleared' 0 "$(sed -n 's/^device_enabled=//p' "$TMP/config.prop")"

DEVICE_PASSED=no run_action status
assert_equal 'normal to abnormal reconciliation succeeds' 0 "$STATUS"
assert_line 'device=0' "$OUTPUT"
assert_line 'device_ui_locked=0' "$OUTPUT"
DEVICE_PASSED=no run_action set device 1
assert_equal 'transitioned abnormal device becomes editable' 0 "$STATUS"

DEVICE_PASSED= run_action status
assert_equal 'abnormal to unknown reconciliation succeeds' 0 "$STATUS"
assert_line 'device=0' "$OUTPUT"
assert_line 'device_ui_locked=1' "$OUTPUT"
assert_file_lacks "$TMP/system.prop" 'ro.vendor.seed.notification.isEnable_1=0'
DEVICE_PASSED= run_action set device 1
assert_nonzero

DEVICE_PASSED=no run_action status
assert_line 'device_ui_locked=0' "$OUTPUT"

run_action set integrity 1
assert_equal 'integrity set exits successfully' 0 "$STATUS"
assert_line 'integrity=1' "$OUTPUT"
assert_file_contains "$TMP/system.prop" 'ro.boot.verifiedbootstate=green'
assert_file_contains "$TMP/system.prop" 'persist.sys.is_root=0'
run_action set integrity 0
assert_equal 'integrity clear exits successfully' 0 "$STATUS"
assert_file_lacks "$TMP/system.prop" 'ro.boot.verifiedbootstate=green'

run_action set e2ee 0
assert_equal 'e2ee clear exits successfully' 0 "$STATUS"
assert_line 'e2ee=0' "$OUTPUT"
assert_file_lacks "$TMP/system.prop" 'persist.vivo.e2ee_force=1'
run_action set e2ee 1
assert_file_contains "$TMP/system.prop" 'persist.vivo.e2ee_force=1'

run_action set gpsu 0
assert_equal 'gpsu clear exits successfully' 0 "$STATUS"
assert_line 'gpsu=0' "$OUTPUT"
assert_file_contains "$TMP/config.prop" 'gpsu_enabled=0'
run_action set gpsu 1
assert_equal 'gpsu enable exits successfully' 0 "$STATUS"
assert_line 'gpsu=1' "$OUTPUT"
assert_file_contains "$TMP/config.prop" 'gpsu_enabled=1'
assert_file_contains "$TMP/block_gpsu.log" 'Done.'
assert_file_contains "$TMP/ifw/block_gpsu.xml" '<rules>'

run_action set rogue 1
assert_nonzero

run_action set ota 2
assert_nonzero

run_action set ota 1 extra
assert_nonzero

run_action "status; touch $TMP/pwned"
assert_nonzero
assert_not_exists "$TMP/pwned"

if [ "$failures" -ne 0 ]; then
  printf '%s test(s) failed\n' "$failures" >&2
  exit 1
fi

printf 'All webui action tests passed\n'
