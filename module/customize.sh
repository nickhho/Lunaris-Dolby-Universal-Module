#!/system/bin/sh
# Lunaris Dolby Universal - installer (Magisk / KernelSU / APatch)
# By Yudharn

PKG=@APPID@
DAP_UUID="9d4921da-8225-4f29-aefa-39537a04bcaa"

ui_print " "
ui_print "  ╔══════════════════════════════════╗"
ui_print "  ║     Lunaris Dolby  Universal     ║"
ui_print "  ║           By Yudharn             ║"
ui_print "  ╚══════════════════════════════════╝"
ui_print "  Credits : kingD2N, Gurinbone, Ghosuto, Pong-Development,"
ui_print "            swiitch-OFF-Lab, Lunaris AOSP, Paranoid Android"
ui_print "  Version : $(grep_prop version "$MODPATH/module.prop")"
ui_print "  Device  : $(getprop ro.product.device) / Android $(getprop ro.build.version.release) (API $API)"
[ "$KSU" = "true" ] && ui_print "  Root    : KernelSU ($KSU_VER_CODE)"
[ "$APATCH" = "true" ] && ui_print "  Root    : APatch"
[ -z "$KSU$APATCH" ] && ui_print "  Root    : Magisk ($MAGISK_VER_CODE)"
ui_print " "

[ "$API" -lt 33 ] && abort "! Android 13 (API 33) or newer is required"
[ "$ARCH" != "arm64" ] && [ "$ARCH" != "arm" ] && ui_print "! Architecture $ARCH has not been tested"

# ---------------------------------------------------------------- volume keys
# return 0 = Vol+, 1 = Vol-, 2 = timeout
vol_key() {
  local start now ev
  start=$(date +%s)
  while :; do
    now=$(date +%s)
    [ $((now - start)) -ge "${1:-10}" ] && return 2
    ev="$(timeout 1 getevent -lqc 1 2>/dev/null)"
    case "$ev" in
      *KEY_VOLUMEUP*DOWN*)   return 0 ;;
      *KEY_VOLUMEDOWN*DOWN*) return 1 ;;
    esac
  done
}

# ---------------------------------------------------------------- Dolby DAP check
ui_print "- Looking for the Dolby DAP effect ($DAP_UUID)..."
DAP_CFG=""
for d in /vendor/etc /odm/etc /system/etc /system_ext/etc /product/etc /my_product/etc /vendor/etc/audio; do
  [ -d "$d" ] || continue
  f=$(find "$d" -maxdepth 3 \( -name '*.xml' -o -name '*.conf' \) -exec grep -lis "$DAP_UUID" {} + 2>/dev/null | head -n1)
  [ -n "$f" ] && { DAP_CFG="$f"; break; }
done
DAP_LIB=$(ls /vendor/lib64/soundfx/libswdap*.so /vendor/lib/soundfx/libswdap*.so \
              /odm/lib64/soundfx/libswdap*.so 2>/dev/null | head -n1)

if [ -n "$DAP_CFG" ]; then
  ui_print "  ✓ Registered in: $DAP_CFG"
  [ -n "$DAP_LIB" ] && ui_print "  ✓ Library      : $DAP_LIB"
else
  ui_print " "
  ui_print "  ✗ Dolby DAP effect NOT found in this device's audio effects."
  ui_print "    This module is only a UI/controller; without the Dolby"
  ui_print "    blobs in vendor the app has nothing to control."
  ui_print " "
  ui_print "    Vol+  = install anyway"
  ui_print "    Vol-  = cancel  (cancels automatically in 10 seconds)"
  vol_key 10
  [ $? -eq 0 ] || abort "! Installation cancelled"
  ui_print "  → Installing anyway"
fi
ui_print " "

# ---------------------------------------------------------------- other Dolby controllers
# Every app below drives the same global Dolby DAP effect. Running two of them at once makes
# them overwrite each other's settings (Dolby toggling by itself, EQ/profile jumping back).

LUNARIS_ROM=org.lunaris.dolby
DAX_UI=com.dolby.daxappui
DAX_SERVICE=com.dolby.daxservice
MISOUND=com.miui.misound

is_installed() { pm path "$1" >/dev/null 2>&1; }

# Directory of the *system* copy of a package (also when it was updated into /data)
system_dir() {
  local p
  for p in $(pm path "$1" 2>/dev/null | sed 's/^package://') \
           $(dumpsys package "$1" 2>/dev/null | sed -n 's/^ *codePath=//p'); do
    case "$p" in /data/*) continue ;; esac
    [ "${p%.apk}" != "$p" ] && p=${p%/*}
    echo "$p"; return 0
  done
  return 1
}

hide_rom_app() {
  local dir target
  dir=$(system_dir "$1") || { ui_print "  ! $1 is not a system app, skipping"; return 1; }
  case "$dir" in
    /system/*)     target="$MODPATH$dir" ;;
    /system_ext/*|/product/*|/vendor/*) target="$MODPATH/system$dir" ;;
    *) ui_print "  ! Unknown location $dir, skipping"; return 1 ;;
  esac
  mkdir -p "$target" && touch "$target/.replace"
  ui_print "  → $1 ($dir) will be hidden"
  # Drop a leftover user update so the hidden system copy really goes away
  case "$(pm path "$1" 2>/dev/null | head -n1)" in
    package:/data/*) pm uninstall-system-updates "$1" >/dev/null 2>&1 \
                       && ui_print "  → removed $1 updates from /data" ;;
  esac
}

# 1) LunarisDolby shipped by the ROM
if is_installed $LUNARIS_ROM; then
  ui_print "- This ROM already ships LunarisDolby ($LUNARIS_ROM)."
  ui_print "    Vol+  = hide the ROM version (recommended)"
  ui_print "    Vol-  = keep both"
  vol_key 10
  case $? in
    1) ui_print "  → Keeping the ROM version" ;;
    *) hide_rom_app $LUNARIS_ROM ;;
  esac
  ui_print " "
fi

# 2) MiSound (HyperOS/MIUI or ports) - it drives Dolby through DaxService
HAS_MISOUND=false
if is_installed $MISOUND; then
  HAS_MISOUND=true
  ui_print "- MiSound ($MISOUND) detected."
  ui_print "  It also controls Dolby (through $DAX_SERVICE)."
  ui_print "  MiSound is NOT hidden: it also handles other Xiaomi audio features."
  ui_print "  → Turn OFF Dolby Atmos inside MiSound to avoid conflicts."
  if [ -n "$(getprop ro.mi.os.version.name)$(getprop ro.miui.ui.version.name)" ]; then
    ui_print "  ! This looks like stock HyperOS/MIUI, which already has Dolby built in."
    ui_print "    This module is meant for ROMs without a Dolby UI."
  fi
  ui_print " "
fi

# 3) Stock Dolby UI / service (common on custom ROMs that bundle stock Dolby)
DAX_FOUND=""
is_installed $DAX_UI && DAX_FOUND="$DAX_FOUND $DAX_UI"
is_installed $DAX_SERVICE && DAX_FOUND="$DAX_FOUND $DAX_SERVICE"
if [ -n "$DAX_FOUND" ]; then
  ui_print "- Stock Dolby detected:$DAX_FOUND"
  if [ "$HAS_MISOUND" = "true" ]; then
    # MiSound depends on DaxService -> never hide it automatically
    ui_print "  Kept, because MiSound depends on it."
  else
    ui_print "    Vol+  = hide stock Dolby (recommended)"
    ui_print "    Vol-  = keep it (settings may fight each other)"
    vol_key 10
    case $? in
      1) ui_print "  → Keeping stock Dolby" ;;
      *) for p in $DAX_FOUND; do hide_rom_app "$p"; done ;;
    esac
  fi
  ui_print " "
fi

# ---------------------------------------------------------------- permissions
ui_print "- Setting permissions"
set_perm_recursive "$MODPATH" 0 0 0755 0644
for s in service.sh uninstall.sh; do
  [ -f "$MODPATH/$s" ] && set_perm "$MODPATH/$s" 0 0 0755
done

ui_print "- Done. Reboot, then open 'Dolby Atmos' from the launcher,"
ui_print "  Settings > Sound, or the Quick Settings tile."
[ "$KSU" = "true" ] && ui_print "  (Newer KernelSU: make sure a mount metamodule, e.g. meta-overlayfs, is installed)"
ui_print " "
