#!/system/bin/sh
# App data is removed by PackageManager once the system APK is gone after reboot.
# The global Dolby effect goes back to the vendor defaults.
PKG=@APPID@
pm clear "$PKG" >/dev/null 2>&1
exit 0
