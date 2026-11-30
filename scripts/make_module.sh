#!/usr/bin/env bash
# Assemble the Magisk/KernelSU module zip from the built APK.
# Usage: scripts/make_module.sh <apk> <version> <versionCode> <outdir> [owner/repo]
set -euo pipefail

APK="${1:?apk}"; VERSION="${2:?version}"; VCODE="${3:?versionCode}"; OUT="${4:?outdir}"; REPO="${5:-}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_ID="$(grep '^dolby.applicationId=' "$ROOT/gradle.properties" | cut -d= -f2)"
APP_DIR="LunarisDolbyUniversal"

# Privileged permissions to whitelist (privapp-permissions).
PRIV_PERMS=(
  android.permission.PACKAGE_USAGE_STATS
)
# Permissions known to be NOT privileged (normal / plain signature / the app's own).
NON_PRIV_PERMS=(
  android.permission.RECEIVE_BOOT_COMPLETED
  android.permission.MODIFY_AUDIO_SETTINGS
  android.permission.QUERY_ALL_PACKAGES
  android.permission.BIND_NOTIFICATION_LISTENER_SERVICE
  android.permission.INTERNET
  android.permission.ACCESS_NETWORK_STATE
  android.permission.VIBRATE
  android.permission.WAKE_LOCK
  android.permission.FOREGROUND_SERVICE
  android.permission.POST_NOTIFICATIONS
  "$APP_ID.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION"
)

AAPT2="${AAPT2:-$(ls -d "${ANDROID_HOME:-$ANDROID_SDK_ROOT}"/build-tools/*/aapt2 | sort -V | tail -n1)}"
[ -x "$AAPT2" ] || { echo "!! aapt2 not found"; exit 1; }

# ---- permission guard: new permissions from upstream must be reviewed first
mapfile -t REQ < <("$AAPT2" dump permissions "$APK" | sed -n "s/^uses-permission: name='\([^']*\)'.*/\1/p" | sort -u)
unknown=()
for p in "${REQ[@]}"; do
  [[ " ${PRIV_PERMS[*]} ${NON_PRIV_PERMS[*]} " == *" $p "* ]] || unknown+=("$p")
done
if [ ${#unknown[@]} -gt 0 ]; then
  echo "!! Upstream requests permissions that are not classified yet:"
  printf '   - %s\n' "${unknown[@]}"
  echo "   Add them to PRIV_PERMS (if protectionLevel is privileged) or NON_PRIV_PERMS in $0."
  echo "   A privileged permission that is not whitelisted can cause a bootloop (ro.control_privapp_permissions=enforce)."
  exit 1
fi

# ---- staging
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp -r "$ROOT/module/." "$STAGE/"

if [ -n "$REPO" ]; then
  # Stable endpoint: the workflow commits the latest release info to update.json on main.
  UPDATEJSON="https://raw.githubusercontent.com/$REPO/main/update.json"
fi
for f in module.prop customize.sh service.sh uninstall.sh; do
  sed -i "s|@APPID@|$APP_ID|g; s|@VERSION@|$VERSION|g; s|@VERSIONCODE@|$VCODE|g" "$STAGE/$f"
done
if [ -n "${UPDATEJSON:-}" ]; then
  sed -i "s|@UPDATEJSON@|$UPDATEJSON|" "$STAGE/module.prop"
else
  sed -i '/^updateJson=/d' "$STAGE/module.prop"
fi

mkdir -p "$STAGE/system/priv-app/$APP_DIR" "$STAGE/system/etc/permissions" "$STAGE/system/etc/sysconfig"
cp "$APK" "$STAGE/system/priv-app/$APP_DIR/$APP_DIR.apk"

{
  echo '<?xml version="1.0" encoding="utf-8"?>'
  echo '<permissions>'
  echo "    <privapp-permissions package=\"$APP_ID\">"
  for p in "${PRIV_PERMS[@]}"; do echo "        <permission name=\"$p\"/>"; done
  echo '    </privapp-permissions>'
  echo '</permissions>'
} > "$STAGE/system/etc/permissions/privapp-permissions-$APP_ID.xml"

cat > "$STAGE/system/etc/sysconfig/preinstalled-packages-$APP_ID.xml" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<config>
    <install-in-user-type package="$APP_ID">
        <install-in user-type="FULL" />
        <install-in user-type="PROFILE" />
        <do-not-install-in user-type="android.os.usertype.profile.CLONE" />
        <do-not-install-in user-type="android.os.usertype.profile.PRIVATE" />
    </install-in-user-type>
    <!-- Keep the effect service exempt from Doze / battery restrictions -->
    <allow-in-power-save package="$APP_ID" />
</config>
EOF

mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"   # absolute, because zip runs from inside the staging folder
ZIP_NAME="LunarisDolby-Universal-$VERSION.zip"
rm -f "$OUT/$ZIP_NAME"
(cd "$STAGE" && find . -type f -exec touch -d '2026-01-01 00:00:00' {} + && zip -qr9X "$OUT/$ZIP_NAME" .)

if [ -n "$REPO" ]; then
  cat > "$OUT/update.json" <<EOF
{
  "version": "$VERSION",
  "versionCode": $VCODE,
  "zipUrl": "https://github.com/$REPO/releases/download/$VERSION/$ZIP_NAME",
  "changelog": "https://github.com/$REPO/releases/download/$VERSION/changelog.md"
}
EOF
fi

echo "== Module: $OUT/$ZIP_NAME"
(cd "$STAGE" && find . -type f | sort | sed 's/^\./   /')
