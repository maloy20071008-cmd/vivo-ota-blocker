#!/system/bin/sh
MODDIR=${0%/*}

# shellcheck source=lib/vivo_state.sh
. "$MODDIR/lib/vivo_state.sh" || exit 1
# shellcheck source=lib/google_update.sh
. "$MODDIR/lib/google_update.sh" || exit 1
# shellcheck source=lib/vivo_ota.sh
. "$MODDIR/lib/vivo_ota.sh" || exit 1

# Wait for boot to complete before touching package manager state.
i=0
while [ "$(getprop sys.boot_completed 2>/dev/null)" != "1" ] && [ "$i" -lt 120 ]; do
  sleep 2
  i=$((i + 1))
done
sleep 15

if [ "$(config_get ota_enabled)" = 1 ]; then
  vivo_ota_apply
fi
if [ "$(config_get gpsu_enabled)" = 1 ]; then
  gpsu_apply
fi
exit 0
