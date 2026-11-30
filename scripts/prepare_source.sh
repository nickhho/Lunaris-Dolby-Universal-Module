#!/usr/bin/env bash
# Copy the LunarisDolby source (packages_apps_DolbyUI) into app/src/main and patch the copy
# so it builds with Gradle and installs as a regular priv-app (no platform key).
# The upstream checkout itself is never modified.
#
# Usage: scripts/prepare_source.sh <path to a packages_apps_DolbyUI clone>
set -euo pipefail

UPSTREAM="${1:?path to upstream DolbyUI}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$UPSTREAM/LunarisDolby"
DST="$ROOT/app/src/main"
APP_ID="$(grep '^dolby.applicationId=' "$ROOT/gradle.properties" | cut -d= -f2)"

[ -f "$SRC/AndroidManifest.xml" ] || { echo "!! $SRC/AndroidManifest.xml not found"; exit 1; }

rm -rf "$DST"
mkdir -p "$DST/java"
cp -r "$SRC/src/." "$DST/java/"
cp -r "$SRC/res" "$DST/res"
cp "$SRC/AndroidManifest.xml" "$DST/AndroidManifest.xml"

# Replacement/extra files (reflection-based DolbyAudioEffect, compat helpers, ...)
cp -r "$ROOT/overlay/java/." "$DST/java/"

M="$DST/AndroidManifest.xml"
# 1) AGP uses the namespace, not the package attribute
sed -i 's/[[:space:]]*package="org\.lunaris\.dolby"//' "$M"
# 2) sharedUserId system is impossible without the platform key
sed -i 's/[[:space:]]*android:sharedUserId="android\.uid\.system"//' "$M"
# 3) The global effect (session 0) needs MODIFY_AUDIO_SETTINGS; the system uid used to get it for free
sed -i 's#\(<uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED" />\)#\1\n    <uses-permission android:name="android.permission.MODIFY_AUDIO_SETTINGS" />#' "$M"
# 4) Authorities follow the applicationId so they don't clash with the ROM's built-in Dolby
sed -i 's/org\.lunaris\.dolby\.fileprovider/${applicationId}.fileprovider/; s/org\.lunaris\.dolby\.summary/${applicationId}.summary/g' "$M"

# 5) Extra Application class (opens hidden-API access as soon as the process starts)
sed -i '0,/<application\b/s##<application android:name=".DolbyUniversalApp"#' "$M"

# 6) @hide constants missing from the public SDK (static constants can't be extensions)
#    VibrationEffect.EFFECT_TEXTURE_TICK = 21
grep -rl 'VibrationEffect\.EFFECT_TEXTURE_TICK' "$DST/java" | xargs -r sed -i 's/VibrationEffect\.EFFECT_TEXTURE_TICK/21 \/* VibrationEffect.EFFECT_TEXTURE_TICK (@hide) *\//g'

# 7) Upstream bug: with "per-device audio memory" on, restoreSnapshot() re-applied the snapshot's
#    on/off state. The snapshot is only saved on device change / clean service stop (not on
#    reboot), so a stale OFF snapshot switched Dolby off on every boot and overwrote dolby_enable.
#    Keep on/off global (dolby_enable); the snapshot still restores profile, EQ and other settings.
DSM="$DST/java/org/lunaris/dolby/data/DeviceStateManager.kt"
if [ -f "$DSM" ]; then
  sed -i 's#repository\.setDolbyEnabled(enabled)#repository.applySavedState() /* universal: on/off stays global */#' "$DSM"
fi

# Verification: fail hard if upstream changed and a patch no longer applies
fail=0
grep -q 'sharedUserId' "$M" && { echo "!! sharedUserId is still present"; fail=1; }
grep -q 'package="' "$M" && { echo "!! package attribute is still present"; fail=1; }
grep -q 'MODIFY_AUDIO_SETTINGS' "$M" || { echo "!! failed to insert MODIFY_AUDIO_SETTINGS"; fail=1; }
grep -q 'org\.lunaris\.dolby\.\(summary\|fileprovider\)' "$M" && { echo "!! authorities were not replaced"; fail=1; }
[ "$(grep -c 'DolbyUniversalApp' "$M")" = 1 ] || { echo "!! failed to insert the Application android:name"; fail=1; }
if [ -f "$DSM" ]; then
  grep -q 'repository\.setDolbyEnabled(enabled)' "$DSM" && { echo "!! DeviceStateManager on/off patch not applied"; fail=1; }
  grep -q 'universal: on/off stays global' "$DSM" || echo "-- info: DeviceStateManager.restoreSnapshot changed upstream, on/off patch skipped"
fi
grep -q 'getDevicesForAttributes\|\.isActive' "$DST/java" -r || echo "-- info: upstream no longer uses the audio @SystemApi calls (compat extensions unused)"
[ "$fail" = 0 ] || exit 1

echo "== Source ready: $DST (applicationId=$APP_ID)"
grep -o 'android.permission\.[A-Z_]*' "$M" | sort -u | sed 's/^/   uses-permission: /'
