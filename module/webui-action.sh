#!/system/bin/sh

MODDIR=${MODDIR:-"$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"}

# shellcheck source=lib/vivo_state.sh
. "$MODDIR/lib/vivo_state.sh" || exit 1
# shellcheck source=lib/google_update.sh
. "$MODDIR/lib/google_update.sh" || exit 1
# shellcheck source=lib/vivo_ota.sh
. "$MODDIR/lib/vivo_ota.sh" || exit 1
initialize_config_backend || exit 1

reject() {
  printf '%s\n' 'Invalid WebUI action' >&2
  exit 1
}

if [ "$#" -eq 1 ] && [ "$1" = status ]; then
  reconcile_device_state || {
    printf '%s\n' '同步设备状态失败' >&2
    exit 1
  }
  emit_status
  exit 0
fi

[ "$#" -eq 3 ] || reject
[ "$1" = set ] || reject

case "$2:$3" in
  ota:0|ota:1|space:0|space:1|device:0|device:1|integrity:0|integrity:1|e2ee:0|e2ee:1|gpsu:0|gpsu:1) ;;
  *) reject ;;
esac

reconcile_device_state || {
  printf '%s\n' '同步设备状态失败' >&2
  exit 1
}

case "$2:$3" in
  ota:0|ota:1)
    config_set ota_enabled "$3" || exit 1
    if [ "$3" = 1 ]; then
      vivo_ota_apply || exit 1
    else
      vivo_ota_restore || exit 1
    fi
    ;;
  space:0|space:1)
    config_set space_enabled "$3" || exit 1
    ;;
  device:0|device:1)
    [ "$(config_get device_ui_locked)" = 0 ] || reject
    [ "$(detect_device_status)" = abnormal ] || reject
    config_set device_enabled "$3" || exit 1
    ;;
  integrity:0|integrity:1)
    config_set integrity_enabled "$3" || exit 1
    ;;
  e2ee:0|e2ee:1)
    config_set e2ee_enabled "$3" || exit 1
    ;;
  gpsu:0|gpsu:1)
    config_set gpsu_enabled "$3" || exit 1
    if [ "$3" = 1 ]; then
      gpsu_apply || exit 1
    else
      gpsu_restore || exit 1
    fi
    ;;
esac

render_system_prop || {
  printf '%s\n' '写入 system.prop 失败' >&2
  exit 1
}
if [ -n "${VIVO_PROP_WARNING:-}" ]; then
  printf '%s\n' "$VIVO_PROP_WARNING" >&2
fi
refresh_description || {
  printf '%s\n' '更新模块描述失败' >&2
  exit 1
}
emit_status
