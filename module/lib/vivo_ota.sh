#!/system/bin/sh
# vivo / iQOO OTA package and auto-update setting blocker.
# Complements the version property spoof so Funtouch / OriginOS devices with
# different updater package names or future firmware major versions stay blocked.

_vivo_ota_log_file() {
  printf '%s' "${VIVO_OTA_LOG:-/data/local/tmp/block_vivo_ota.log}"
}

_vivo_ota_packages_file() {
  printf '%s' "${VIVO_OTA_APPLIED_PACKAGES:-$MODDIR/ota-applied-packages.list}"
}

_vivo_ota_settings_dir() {
  printf '%s' "${VIVO_OTA_SETTINGS_DIR:-$MODDIR/ota-settings-backup}"
}

_vivo_ota_log() {
  [ -n "${VIVO_OTA_LOG_FILE:-}" ] || return 0
  printf '%s\n' "$*" >> "$VIVO_OTA_LOG_FILE" 2>/dev/null
}

_vivo_ota_open_log() {
  VIVO_OTA_LOG_FILE=$(_vivo_ota_log_file)
  if ! { mkdir -p "$(dirname "$VIVO_OTA_LOG_FILE")" 2>/dev/null && : >> "$VIVO_OTA_LOG_FILE"; } 2>/dev/null; then
    VIVO_OTA_LOG_FILE=/dev/null
  fi
}

_vivo_ota_list_packages() {
  _vivo_ota_all=$(pm list packages 2>/dev/null | tr -d '\r' | sed 's/^package://')
  [ -n "$_vivo_ota_all" ] || return 0

  for _vivo_ota_fixed in \
    com.bbk.updater com.vivo.cota com.vivo.updater com.vivo.ota \
    com.vivo.systemupdate com.vivo.updateservice com.bbk.upgrade \
    com.vivo.upgrade com.iqoo.updater com.iqoo.ota com.iqoo.update; do
    if printf '%s\n' "$_vivo_ota_all" | grep -Fqx "$_vivo_ota_fixed"; then
      printf '%s\n' "$_vivo_ota_fixed"
    fi
  done

  printf '%s\n' "$_vivo_ota_all" \
    | grep -E '^com\.(vivo|bbk|iqoo|android\.bbk)\.[A-Za-z0-9_.]*(updater|update|upgrade|ota|fota|cota|sysup)[A-Za-z0-9_.]*$' \
    | grep -vE 'appstore|safecenter|account|browser|cloud|push|configupdater'
}

_vivo_ota_list_users() {
  _vivo_ota_users=$(pm list users 2>/dev/null | tr -d '\r' | sed -n 's/.*UserInfo{\([0-9][0-9]*\):.*/\1/p')
  if [ -n "$_vivo_ota_users" ]; then
    printf '0\n%s\n' "$_vivo_ota_users" | sort -u
  else
    printf '0\n'
  fi
}

_vivo_ota_package_installed_for_user() {
  _vivo_ota_installed_user=$1
  _vivo_ota_installed_pkg=$2
  [ "$_vivo_ota_installed_user" = 0 ] && return 0
  pm list packages --user "$_vivo_ota_installed_user" 2>/dev/null \
    | tr -d '\r' | grep -Fqx "package:$_vivo_ota_installed_pkg"
}

_vivo_ota_package_disabled() {
  _vivo_ota_disabled_user=$1
  _vivo_ota_disabled_pkg=$2
  if pm list packages -d --user "$_vivo_ota_disabled_user" 2>/dev/null \
    | tr -d '\r' | grep -Fqx "package:$_vivo_ota_disabled_pkg"; then
    return 0
  fi
  if [ "$_vivo_ota_disabled_user" = 0 ] \
    && pm list packages -d 2>/dev/null | tr -d '\r' | grep -Fqx "package:$_vivo_ota_disabled_pkg"; then
    return 0
  fi
  return 1
}

_vivo_ota_record_package() {
  _vivo_ota_record_user=$1
  _vivo_ota_record_pkg=$2
  _vivo_ota_packages=$(_vivo_ota_packages_file)
  _vivo_ota_entry="$_vivo_ota_record_user|$_vivo_ota_record_pkg"
  if grep -Fqx "$_vivo_ota_entry" "$_vivo_ota_packages" 2>/dev/null; then
    return 0
  fi
  mkdir -p "$(dirname "$_vivo_ota_packages")" 2>/dev/null
  printf '%s\n' "$_vivo_ota_entry" >> "$_vivo_ota_packages" 2>/dev/null
}

_vivo_ota_disable_package() {
  _vivo_ota_pkg=$1
  _vivo_ota_user=$2

  if ! _vivo_ota_package_installed_for_user "$_vivo_ota_user" "$_vivo_ota_pkg"; then
    _vivo_ota_log "SKIP pkg $_vivo_ota_pkg (user $_vivo_ota_user not installed)"
    return 0
  fi
  if _vivo_ota_package_disabled "$_vivo_ota_user" "$_vivo_ota_pkg"; then
    _vivo_ota_log "KEEP pkg $_vivo_ota_pkg (user $_vivo_ota_user already disabled)"
    return 0
  fi

  _vivo_ota_out=$(pm disable-user --user "$_vivo_ota_user" "$_vivo_ota_pkg" 2>&1)
  case "$_vivo_ota_out" in
    *"new state: disabled"*)
      _vivo_ota_record_package "$_vivo_ota_user" "$_vivo_ota_pkg"
      _vivo_ota_log "OK   pkg $_vivo_ota_pkg (user $_vivo_ota_user)"
      return 0
      ;;
  esac

  _vivo_ota_out=$(pm disable --user "$_vivo_ota_user" "$_vivo_ota_pkg" 2>&1)
  case "$_vivo_ota_out" in
    *"new state: disabled"*)
      _vivo_ota_record_package "$_vivo_ota_user" "$_vivo_ota_pkg"
      _vivo_ota_log "OK   pkg $_vivo_ota_pkg (user $_vivo_ota_user, pm disable)"
      return 0
      ;;
  esac

  if [ "$_vivo_ota_user" = 0 ]; then
    _vivo_ota_out=$(pm disable-user "$_vivo_ota_pkg" 2>&1)
    case "$_vivo_ota_out" in
      *"new state: disabled"*)
        _vivo_ota_record_package 0 "$_vivo_ota_pkg"
        _vivo_ota_log "OK   pkg $_vivo_ota_pkg (user 0, pm disable-user)"
        return 0
        ;;
    esac
  fi

  _vivo_ota_log "SKIP pkg $_vivo_ota_pkg (user $_vivo_ota_user, disable failed)"
  return 0
}

_vivo_ota_apply_setting() {
  _vivo_ota_set_ns=$1
  _vivo_ota_set_key=$2
  _vivo_ota_set_value=$3
  _vivo_ota_dir=$(_vivo_ota_settings_dir)
  _vivo_ota_backup="$_vivo_ota_dir/$_vivo_ota_set_ns.$_vivo_ota_set_key"

  _vivo_ota_current=$(settings get "$_vivo_ota_set_ns" "$_vivo_ota_set_key" 2>/dev/null | tr -d '\r')
  [ "$_vivo_ota_current" = null ] && _vivo_ota_current=

  if [ -f "$_vivo_ota_backup" ] && [ "$_vivo_ota_current" = "$_vivo_ota_set_value" ]; then
    return 0
  fi

  _vivo_ota_made_backup=0
  if [ ! -f "$_vivo_ota_backup" ]; then
    case "$_vivo_ota_current" in
      "") _vivo_ota_old=__UNSET__ ;;
      "$_vivo_ota_set_value")
        # 设备原本就是目标值，不修改也不记录，卸载时保持原样。
        return 0
        ;;
      *) _vivo_ota_old=$_vivo_ota_current ;;
    esac
    if ! mkdir -p "$_vivo_ota_dir" 2>/dev/null; then
      _vivo_ota_log "WARN settings backup directory unavailable ($_vivo_ota_dir)"
      return 0
    fi
    if printf '%s\n' "$_vivo_ota_old" > "$_vivo_ota_backup.tmp.$$" 2>/dev/null \
      && mv "$_vivo_ota_backup.tmp.$$" "$_vivo_ota_backup" 2>/dev/null; then
      _vivo_ota_made_backup=1
    else
      rm -f "$_vivo_ota_backup.tmp.$$" 2>/dev/null
      _vivo_ota_log "WARN cannot record $_vivo_ota_set_ns/$_vivo_ota_set_key"
      return 0
    fi
  fi

  if settings put "$_vivo_ota_set_ns" "$_vivo_ota_set_key" "$_vivo_ota_set_value" >/dev/null 2>&1; then
    _vivo_ota_log "OK   setting $_vivo_ota_set_ns/$_vivo_ota_set_key=$_vivo_ota_set_value"
  else
    [ "$_vivo_ota_made_backup" = 1 ] && rm -f "$_vivo_ota_backup" 2>/dev/null
    _vivo_ota_log "SKIP setting $_vivo_ota_set_ns/$_vivo_ota_set_key (put failed)"
  fi
}

vivo_ota_apply() {
  _vivo_ota_open_log
  _vivo_ota_log "--- vivo ota $(date 2>/dev/null) ---"

  if command -v pm >/dev/null 2>&1; then
    _vivo_ota_packages=$(_vivo_ota_list_packages | sort -u)
    _vivo_ota_users=$(_vivo_ota_list_users)
    for _vivo_ota_pkg in $_vivo_ota_packages; do
      for _vivo_ota_user in $_vivo_ota_users; do
        _vivo_ota_disable_package "$_vivo_ota_pkg" "$_vivo_ota_user"
      done
    done
  else
    _vivo_ota_log "WARN pm unavailable"
  fi

  if command -v settings >/dev/null 2>&1; then
    _vivo_ota_apply_setting global ota_disable_automatic_update 1
    _vivo_ota_apply_setting global vivo_update_auto_download 0
    _vivo_ota_apply_setting global delayed_boot_active_update_available 0
    _vivo_ota_apply_setting global delayed_boot_passive_update_available 0
    _vivo_ota_apply_setting global process_active_update_available 0
    _vivo_ota_apply_setting global process_passive_update_available 0
    _vivo_ota_apply_setting system bbk_update_notice 0
    _vivo_ota_apply_setting system upgrade_to_os4 0
    _vivo_ota_apply_setting secure is_execute_upgrade 0
  else
    _vivo_ota_log "WARN settings unavailable"
  fi

  _vivo_ota_log "Done."
  return 0
}

vivo_ota_restore() {
  _vivo_ota_open_log
  _vivo_ota_log "--- vivo ota restore $(date 2>/dev/null) ---"

  _vivo_ota_packages=$(_vivo_ota_packages_file)
  if [ -f "$_vivo_ota_packages" ]; then
    while IFS='|' read -r _vivo_ota_user _vivo_ota_pkg; do
      [ -n "$_vivo_ota_pkg" ] || continue
      if pm enable --user "$_vivo_ota_user" "$_vivo_ota_pkg" >/dev/null 2>&1 \
        || pm enable "$_vivo_ota_pkg" >/dev/null 2>&1; then
        _vivo_ota_log "ENABLE pkg $_vivo_ota_pkg (user $_vivo_ota_user)"
      else
        _vivo_ota_log "SKIP enable pkg $_vivo_ota_pkg (user $_vivo_ota_user)"
      fi
    done < "$_vivo_ota_packages"
    rm -f "$_vivo_ota_packages" 2>/dev/null
  fi

  _vivo_ota_dir=$(_vivo_ota_settings_dir)
  if [ -d "$_vivo_ota_dir" ]; then
    for _vivo_ota_backup in "$_vivo_ota_dir"/*; do
      [ -f "$_vivo_ota_backup" ] || continue
      _vivo_ota_name=${_vivo_ota_backup##*/}
      _vivo_ota_ns=${_vivo_ota_name%%.*}
      _vivo_ota_key=${_vivo_ota_name#*.}
      [ -n "$_vivo_ota_ns" ] && [ -n "$_vivo_ota_key" ] || continue
      _vivo_ota_old=$(sed -n '1p' "$_vivo_ota_backup" 2>/dev/null | tr -d '\r')
      if [ "$_vivo_ota_old" = "__UNSET__" ]; then
        settings delete "$_vivo_ota_ns" "$_vivo_ota_key" >/dev/null 2>&1
        _vivo_ota_log "DELETE setting $_vivo_ota_ns/$_vivo_ota_key"
      else
        settings put "$_vivo_ota_ns" "$_vivo_ota_key" "$_vivo_ota_old" >/dev/null 2>&1
        _vivo_ota_log "RESTORE setting $_vivo_ota_ns/$_vivo_ota_key=$_vivo_ota_old"
      fi
    done
    rm -rf "$_vivo_ota_dir" 2>/dev/null
  fi

  _vivo_ota_log "Restored vivo update packages and settings"
  return 0
}
