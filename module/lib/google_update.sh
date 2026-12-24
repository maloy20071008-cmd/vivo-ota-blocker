#!/system/bin/sh
# Google Play system update blocker, merged from block_gpsu v1.7 (author: ThE GhOsT).
# Shared by service.sh (boot), webui-action.sh (toggle) and uninstall.sh (restore).

_gpsu_log_file() {
  printf '%s' "${GPSU_LOG:-/data/local/tmp/block_gpsu.log}"
}

_gpsu_components_file() {
  printf '%s' "${GPSU_COMPONENTS_FILE:-$MODDIR/lib/gpsu-components.txt}"
}

_gpsu_applied_file() {
  printf '%s' "${GPSU_APPLIED_FILE:-$MODDIR/gpsu-applied.list}"
}

_gpsu_ifw_dir() {
  printf '%s' "${GPSU_IFW_DIR:-/data/system/ifw}"
}

_gpsu_log() {
  [ -n "${GPSU_LOG_FILE:-}" ] || return 0
  printf '%s\n' "$*" >> "$GPSU_LOG_FILE" 2>/dev/null
}

_gpsu_record() {
  [ -n "${GPSU_APPLIED_TMP:-}" ] && [ "$GPSU_APPLIED_TMP" != /dev/null ] || return 0
  grep -Fqx "$1" "$GPSU_APPLIED_TMP" 2>/dev/null || printf '%s\n' "$1" >> "$GPSU_APPLIED_TMP"
}

_gpsu_disable_component() {
  comp=$1
  case "$comp" in
    *.fonts.update.*)
      _gpsu_log "KEEP $comp (excluded)"
      return
      ;;
  esac

  out=$(pm disable "$comp" 2>&1)
  case "$out" in
    *"new state: disabled"*)
      _gpsu_record "$comp"
      _gpsu_log "OK   $comp"
      return
      ;;
  esac

  out=$(pm disable-user --user 0 "$comp" 2>&1)
  case "$out" in
    *"new state: disabled"*)
      _gpsu_record "$comp"
      _gpsu_log "OK*  $comp (disable-user)"
      return
      ;;
  esac

  _gpsu_log "SKIP $comp (not present)"
}

_gpsu_disable_package() {
  pkg=$1
  if pm list packages 2>/dev/null | grep -q "^package:${pkg}$"; then
    if pm disable-user --user 0 "$pkg" >/dev/null 2>&1; then
      _gpsu_record "pkg:$pkg"
      _gpsu_log "OK   package $pkg"
    else
      _gpsu_log "SKIP package $pkg (disable failed)"
    fi
  else
    _gpsu_log "SKIP package $pkg (not installed)"
  fi
}

gpsu_apply() {
  GPSU_LOG_FILE=$(_gpsu_log_file)
  if ! { mkdir -p "$(dirname "$GPSU_LOG_FILE")" 2>/dev/null && : > "$GPSU_LOG_FILE"; } 2>/dev/null; then
    GPSU_LOG_FILE=/dev/null
  fi
  : > "$GPSU_LOG_FILE" 2>/dev/null || true
  _gpsu_log "--- $(date 2>/dev/null) ---"

  applied_file=$(_gpsu_applied_file)
  GPSU_APPLIED_TMP="${applied_file}.tmp.$$"
  : > "$GPSU_APPLIED_TMP" 2>/dev/null || GPSU_APPLIED_TMP=/dev/null

  components=$(_gpsu_components_file)
  if [ -f "$components" ]; then
    while IFS= read -r component; do
      case "$component" in
        ""|"#"*) continue ;;
      esac
      case "$component" in
        pkg:*)
          _gpsu_disable_package "${component#pkg:}"
          ;;
        *)
          _gpsu_disable_component "$component"
          ;;
      esac
    done < "$components"
  else
    _gpsu_log "WARN component list missing ($components)"
  fi

  # Auto-discover any other .update. component in GMS and GSF.
  for package in com.google.android.gms com.google.android.gsf; do
    discovered=$(dumpsys package "$package" 2>/dev/null \
      | grep -oE "${package}/[A-Za-z0-9_.\$]*\.update\.[A-Za-z0-9_.\$]*" \
      | sort -u)
    if [ -n "$discovered" ]; then
      printf '%s\n' "$discovered" | while IFS= read -r component; do
        [ -n "$component" ] || continue
        _gpsu_disable_component "$component"
      done
    fi
  done

  # Auto-discover Play Store system update activities.
  discovered=$(dumpsys package com.android.vending 2>/dev/null \
    | grep -ioE "com.android.vending/[A-Za-z0-9_.\$]*systemupdateactivity[A-Za-z0-9_.\$]*" \
    | sort -u)
  if [ -n "$discovered" ]; then
    printf '%s\n' "$discovered" | while IFS= read -r component; do
      [ -n "$component" ] || continue
      _gpsu_disable_component "$component"
    done
  fi

  # Abandon staged Mainline sessions (command name differs between ROMs).
  sessions=$(pm get-stagedsessions 2>&1)
  case "$sessions" in
    *"Unknown command"*) sessions=$(pm get-staged-sessions 2>&1) ;;
  esac
  _gpsu_log "Staged sessions: $sessions"
  printf '%s\n' "$sessions" | grep -oE 'sessionId ?= ?[0-9]+' | grep -oE '[0-9]+' | while IFS= read -r session_id; do
    [ -n "$session_id" ] || continue
    if pm abandon "$session_id" >/dev/null 2>&1; then
      _gpsu_log "Abandoned staged session $session_id"
    fi
  done

  # Intent Firewall: block the Play system update page even if Play Store re-enables components.
  ifw_dir=$(_gpsu_ifw_dir)
  if mkdir -p "$ifw_dir" 2>/dev/null; then
    cat > "$ifw_dir/block_gpsu.xml" <<'XML'
<rules>
  <activity block="true" log="true">
    <action name="android.settings.MODULE_UPDATE_SETTINGS" />
  </activity>
  <activity block="true" log="true">
    <component-filter name="com.android.vending/com.google.android.finsky.systemupdateactivity.SystemUpdateActivityV2Alias" />
  </activity>
  <activity block="true" log="true">
    <component-filter name="com.android.vending/com.google.android.finsky.systemupdateactivity.SystemUpdateActivityV2" />
  </activity>
  <activity block="true" log="true">
    <component-filter name="com.android.vending/com.google.android.finsky.systemupdateactivity.SystemUpdateActivity" />
  </activity>
</rules>
XML
    command -v chown >/dev/null 2>&1 && chown system:system "$ifw_dir" "$ifw_dir/block_gpsu.xml" 2>/dev/null
    chmod 771 "$ifw_dir" 2>/dev/null
    chmod 644 "$ifw_dir/block_gpsu.xml" 2>/dev/null
    command -v restorecon >/dev/null 2>&1 && restorecon -R "$ifw_dir" 2>/dev/null
    _gpsu_log "OK   intent firewall rule written ($ifw_dir/block_gpsu.xml)"
  else
    _gpsu_log "WARN intent firewall directory unavailable ($ifw_dir)"
  fi

  if [ "$GPSU_APPLIED_TMP" != /dev/null ]; then
    mv "$GPSU_APPLIED_TMP" "$applied_file" 2>/dev/null || rm -f "$GPSU_APPLIED_TMP" 2>/dev/null
  fi
  unset GPSU_APPLIED_TMP
  _gpsu_log "Done."
  return 0
}

gpsu_restore() {
  GPSU_LOG_FILE=$(_gpsu_log_file)
  if ! { mkdir -p "$(dirname "$GPSU_LOG_FILE")" 2>/dev/null && : >> "$GPSU_LOG_FILE"; } 2>/dev/null; then
    GPSU_LOG_FILE=/dev/null
  fi
  _gpsu_log "--- restore $(date 2>/dev/null) ---"

  components=$(_gpsu_components_file)
  applied_file=$(_gpsu_applied_file)
  entries=""
  if [ -f "$components" ]; then
    entries=$(cat "$components" 2>/dev/null)
  fi
  if [ -f "$applied_file" ]; then
    entries=$(printf '%s\n%s\n' "$entries" "$(cat "$applied_file" 2>/dev/null)")
  fi

  while IFS= read -r component; do
    case "$component" in
      ""|"#"*) continue ;;
    esac
    case "$component" in
      pkg:*)
        pkg=${component#pkg:}
        if pm enable "$pkg" >/dev/null 2>&1; then
          _gpsu_log "ENABLE package $pkg"
        fi
        ;;
      *)
        if pm enable "$component" >/dev/null 2>&1; then
          _gpsu_log "ENABLE $component"
        fi
        ;;
    esac
  done <<EOF
$(printf '%s\n' "$entries" | sort -u)
EOF

  rm -f "$(_gpsu_ifw_dir)/block_gpsu.xml" 2>/dev/null
  rm -f "$applied_file" 2>/dev/null
  _gpsu_log "Restored Google update components"
  return 0
}
