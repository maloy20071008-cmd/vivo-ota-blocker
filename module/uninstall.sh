#!/system/bin/sh
MODDIR=${0%/*}

# shellcheck source=lib/google_update.sh
. "$MODDIR/lib/google_update.sh" || exit 0
# shellcheck source=lib/vivo_ota.sh
. "$MODDIR/lib/vivo_ota.sh" || exit 0

gpsu_restore
vivo_ota_restore
exit 0
