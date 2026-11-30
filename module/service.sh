#!/system/bin/sh
# Lunaris Dolby Universal - late start service (By Yudharn)
# Grants the access the app used to get for free when it ran as the system uid.

MODDIR=${0%/*}
PKG=@APPID@
LOG=$MODDIR/service.log

until [ "$(getprop sys.boot_completed)" = "1" ]; do sleep 2; done
sleep 5

{
  echo "== $(date) boot"
  if ! pm path "$PKG" >/dev/null 2>&1; then
    echo "! $PKG is not registered in PackageManager"
    exit 0
  fi

  # Per-app profiles need UsageStats
  appops set "$PKG" GET_USAGE_STATS allow && echo "appops GET_USAGE_STATS: allow"

  # Media/HDR detection uses a notification listener
  cmd notification allow_listener "$PKG/org.lunaris.dolby.service.DolbyNotificationListener" \
    && echo "notification listener: allowed"

  # Don't restrict battery (the effect service must stay alive)
  cmd deviceidle whitelist "+$PKG" >/dev/null 2>&1 && echo "deviceidle whitelist: ok"
  cmd appops set "$PKG" RUN_ANY_IN_BACKGROUND allow >/dev/null 2>&1

  # Make sure the effect service is running even if BOOT_COMPLETED was missed
  # (the app itself uses a plain startService, so don't use start-foreground-service)
  am startservice -n "$PKG/org.lunaris.dolby.service.DolbyEffectService" >/dev/null 2>&1 \
    && echo "DolbyEffectService: started"
  echo "done"
} > "$LOG" 2>&1
