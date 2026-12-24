#!/usr/bin/env bash
set -u

TEST_DIR=$(mktemp -d)
MODDIR="$TEST_DIR/module"
TEST_BIN="$TEST_DIR/bin"
PM_STATE="$TEST_DIR/pm-state"
SETTINGS_STATE="$TEST_DIR/settings-state"
PM_LOG="$TEST_DIR/pm.log"
SETTINGS_LOG="$TEST_DIR/settings.log"
VIVO_OTA_LOG="$TEST_DIR/vivo-ota.log"
VIVO_OTA_APPLIED_PACKAGES="$MODDIR/ota-applied-packages.list"
VIVO_OTA_SETTINGS_DIR="$MODDIR/ota-settings-backup"
export MODDIR TEST_BIN PM_STATE SETTINGS_STATE PM_LOG SETTINGS_LOG
export VIVO_OTA_LOG VIVO_OTA_APPLIED_PACKAGES VIVO_OTA_SETTINGS_DIR

cleanup() {
  rm -rf "$TEST_DIR"
}
trap cleanup EXIT

mkdir -p "$MODDIR" "$TEST_BIN" "$PM_STATE" "$SETTINGS_STATE"

cat > "$PM_STATE/packages" <<'EOF'
com.bbk.updater
com.vivo.cota
com.vivo.updateservice
com.vivo.updaterhelper
com.iqoo.fota
com.vivo.cloudupdate
com.vivo.appstore
com.vivo.customtool
com.google.android.configupdater
EOF
cat > "$PM_STATE/packages-999" <<'EOF'
com.vivo.cota
com.vivo.updateservice
com.iqoo.fota
com.vivo.appstore
EOF
printf '%s\n' '0|com.iqoo.fota' > "$PM_STATE/disabled"
: > "$PM_LOG"
: > "$SETTINGS_LOG"

cat > "$TEST_BIN/pm" <<'EOF'
#!/usr/bin/env bash
set -u
state=${PM_STATE:-}
log=${PM_LOG:-/dev/null}
printf 'pm %s\n' "$*" >> "$log"

action=${1:-}
shift || true
user=0
disabled_only=0
pkg=
args=("$@")
i=0
while [ "$i" -lt "${#args[@]}" ]; do
  case "${args[$i]}" in
    --user)
      i=$((i + 1))
      user=${args[$i]:-0}
      ;;
    -d)
      disabled_only=1
      ;;
    *)
      pkg=${args[$i]}
      ;;
  esac
  i=$((i + 1))
done

list_packages() {
  local list="$state/packages"
  if [ "$user" != 0 ] && [ -f "$state/packages-$user" ]; then
    list="$state/packages-$user"
  fi
  while IFS= read -r package; do
    [ -n "$package" ] || continue
    if [ "$disabled_only" = 1 ]; then
      if grep -Fqx "$user|$package" "$state/disabled"; then
        printf 'package:%s\n' "$package"
      fi
    else
      printf 'package:%s\n' "$package"
    fi
  done < "$list"
}

case "$action" in
  list)
    if [ "${1:-}" = users ]; then
      printf 'Users:\n\tUserInfo{0:Owner:4c13} running\n\tUserInfo{999:App clone:20001010} running\n'
    else
      list_packages
    fi
    ;;
  disable-user|disable)
    if [ "$action" = disable-user ] && [ "$user" = 999 ] \
      && [ "${FAKE_PM_FAIL_USER999_DISABLE_USER:-0}" = 1 ]; then
      printf 'Error: simulated disable-user failure\n' >&2
      exit 1
    fi
    if ! grep -Fqx "$user|$pkg" "$state/disabled"; then
      printf '%s|%s\n' "$user" "$pkg" >> "$state/disabled"
    fi
    printf 'Package %s new state: disabled-user\n' "$pkg"
    ;;
  enable)
    grep -Fvx "$user|$pkg" "$state/disabled" > "$state/disabled.tmp" || true
    mv "$state/disabled.tmp" "$state/disabled"
    printf 'Package %s new state: enabled\n' "$pkg"
    ;;
  *)
    printf 'fake pm: unsupported action %s\n' "$action" >&2
    exit 1
    ;;
esac
EOF
chmod +x "$TEST_BIN/pm"

cat > "$TEST_BIN/settings" <<'EOF'
#!/usr/bin/env bash
set -u
state=${SETTINGS_STATE:-}
log=${SETTINGS_LOG:-/dev/null}
printf 'settings %s\n' "$*" >> "$log"
action=${1:-}
ns=${2:-}
key=${3:-}
case "$action" in
  get)
    if [ -f "$state/$ns.$key" ]; then
      cat "$state/$ns.$key"
    else
      printf 'null\n'
    fi
    ;;
  put)
    printf '%s\n' "${4:-}" > "$state/$ns.$key"
    ;;
  delete)
    rm -f "$state/$ns.$key"
    ;;
  *)
    exit 1
    ;;
esac
EOF
chmod +x "$TEST_BIN/settings"

settings_put_initial() {
  printf '%s\n' "$3" > "$SETTINGS_STATE/$1.$2"
}
settings_put_initial global ota_disable_automatic_update 0
settings_put_initial global vivo_update_auto_download 0
settings_put_initial global delayed_boot_passive_update_available 1
settings_put_initial global process_active_update_available 0
settings_put_initial global process_passive_update_available 1
settings_put_initial system bbk_update_notice 1
settings_put_initial system upgrade_to_os4 1
settings_put_initial secure is_execute_upgrade 1
# delayed_boot_active_update_available is intentionally absent (null).

check() {
  local label=$1 expected=$2 actual=$3
  if [ "$expected" != "$actual" ]; then
    printf 'FAIL: %s\n  expected: <%s>\n  actual:   <%s>\n' "$label" "$expected" "$actual" >&2
    failures=$((failures + 1))
  else
    printf 'PASS: %s\n' "$label"
  fi
}

check_contains() {
  local label=$1 file=$2 text=$3
  if grep -Fqx "$text" "$file" 2>/dev/null; then
    printf 'PASS: %s\n' "$label"
  else
    printf 'FAIL: %s (missing <%s> in %s)\n' "$label" "$text" "$file" >&2
    failures=$((failures + 1))
  fi
}

check_not_exists() {
  if [ ! -e "$1" ]; then
    printf 'PASS: %s was removed\n' "$1"
  else
    printf 'FAIL: %s still exists\n' "$1" >&2
    failures=$((failures + 1))
  fi
}

failures=0
ORIGINAL_PATH=$PATH
PATH="$TEST_BIN:$ORIGINAL_PATH"
export PATH

# shellcheck source=/dev/null
. "$(cd "$(dirname "$0")/.." && pwd)/module/lib/vivo_ota.sh"

expected_packages=$'com.bbk.updater\ncom.iqoo.fota\ncom.vivo.cota\ncom.vivo.updaterhelper\ncom.vivo.updateservice'
check "discovered vivo/iQOO OTA packages exclude unrelated packages" \
  "$expected_packages" "$(_vivo_ota_list_packages | sort -u)"

check "users include system and app clone users" '0
999' "$(_vivo_ota_list_users)"

FAKE_PM_FAIL_USER999_DISABLE_USER=1 vivo_ota_apply

expected_packages_file=$'0|com.bbk.updater
0|com.vivo.cota
0|com.vivo.updaterhelper
0|com.vivo.updateservice
999|com.iqoo.fota
999|com.vivo.cota
999|com.vivo.updateservice'
check "applied package records cover both users and skip pre-disabled packages" \
  "$expected_packages_file" "$(LC_ALL=C sort "$VIVO_OTA_APPLIED_PACKAGES")"

expected_disabled=$'0|com.bbk.updater
0|com.iqoo.fota
0|com.vivo.cota
0|com.vivo.updaterhelper
0|com.vivo.updateservice
999|com.iqoo.fota
999|com.vivo.cota
999|com.vivo.updateservice'
check "OTA packages are disabled per installed user" \
  "$expected_disabled" "$(LC_ALL=C sort "$PM_STATE/disabled")"

check_contains "package disable falls back to pm disable on newer user" "$PM_LOG" "pm disable --user 999 com.vivo.cota"
check_contains "system user package uses disable-user" "$PM_LOG" "pm disable-user --user 0 com.bbk.updater"
if grep -Fq 'com.vivo.appstore' "$PM_LOG"; then
  printf 'FAIL: unrelated package appeared in disable commands\n' >&2
  failures=$((failures + 1))
else
  printf 'PASS: unrelated package stayed untouched\n'
fi

check "all auto-update settings are written" '1
0
0
0
0
0
0
0' "$(for entry in \
  global.ota_disable_automatic_update \
  global.vivo_update_auto_download \
  global.delayed_boot_active_update_available \
  global.delayed_boot_passive_update_available \
  global.process_active_update_available \
  global.process_passive_update_available \
  system.bbk_update_notice \
  secure.is_execute_upgrade; do cat "$SETTINGS_STATE/$entry"; done)"

check_contains "original setting value is backed up" "$VIVO_OTA_SETTINGS_DIR/global.ota_disable_automatic_update" '0'
check_contains "missing setting is backed up as unset" "$VIVO_OTA_SETTINGS_DIR/global.delayed_boot_active_update_available" '__UNSET__'
check_not_exists "$VIVO_OTA_SETTINGS_DIR/global.vivo_update_auto_download"
check_not_exists "$VIVO_OTA_SETTINGS_DIR/global.process_active_update_available"

cp "$VIVO_OTA_APPLIED_PACKAGES" "$TEST_DIR/applied.before"
: > "$PM_LOG"
: > "$SETTINGS_LOG"
vivo_ota_apply
check "repeated apply keeps package records unchanged" \
  "$(cat "$TEST_DIR/applied.before")" "$(cat "$VIVO_OTA_APPLIED_PACKAGES")"
check_contains "repeated apply keeps already disabled package" "$VIVO_OTA_LOG" "KEEP pkg com.vivo.cota (user 0 already disabled)"
if grep -Eq '^settings (put|delete) ' "$SETTINGS_LOG"; then
  printf 'FAIL: repeated apply rewrote already forced settings\n' >&2
  failures=$((failures + 1))
else
  printf 'PASS: repeated apply does not rewrite already forced settings\n'
fi
if grep -Fq 'disable-user --user 0 com.vivo.cota' "$PM_LOG"; then
  printf 'FAIL: repeated apply disabled a package twice\n' >&2
  failures=$((failures + 1))
else
  printf 'PASS: repeated apply skips already disabled packages\n'
fi

: > "$PM_LOG"
: > "$SETTINGS_LOG"
vivo_ota_restore
check "restore enables only packages disabled by this module" '0|com.iqoo.fota' "$(cat "$PM_STATE/disabled")"
check_contains "restore enables clone user package" "$PM_LOG" "pm enable --user 999 com.iqoo.fota"
check_contains "restore enables system user package" "$PM_LOG" "pm enable --user 0 com.bbk.updater"
check_not_exists "$VIVO_OTA_APPLIED_PACKAGES"
check_not_exists "$VIVO_OTA_SETTINGS_DIR"

check "restored settings match original values" '0
0
null
1
0
1
1
1' "$(for entry in \
  global.ota_disable_automatic_update \
  global.vivo_update_auto_download \
  global.delayed_boot_active_update_available \
  global.delayed_boot_passive_update_available \
  global.process_active_update_available \
  global.process_passive_update_available \
  system.bbk_update_notice \
  secure.is_execute_upgrade; do if [ -f "$SETTINGS_STATE/$entry" ]; then cat "$SETTINGS_STATE/$entry"; else printf 'null\n'; fi; done)"
check_contains "restore logs old setting value" "$VIVO_OTA_LOG" "RESTORE setting global/ota_disable_automatic_update=0"
check_contains "restore deletes previously unset setting" "$VIVO_OTA_LOG" "DELETE setting global/delayed_boot_active_update_available"

: > "$PM_LOG"
: > "$SETTINGS_LOG"
vivo_ota_restore
check "second restore is a no-op for packages" '' "$(cat "$PM_LOG")"
check "second restore is a no-op for settings" '' "$(cat "$SETTINGS_LOG")"

PATH=$ORIGINAL_PATH
if [ "$failures" -ne 0 ]; then
  printf '%s test(s) failed\n' "$failures" >&2
  exit 1
fi
printf 'All vivo OTA package blocker tests passed\n'
