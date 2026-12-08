#!/system/bin/sh
# Hyperion gesture fix for HyperOS (runs at boot as root via Magisk).
# Adjusts settings so the system allows FSG gestures with a third-party launcher.

PKG="com.narezany.hyperion"
COMP="com.narezany.hyperion/com.narezany.hyperion.MainActivity"

# Wait for boot completed
until [ "$(getprop sys.boot_completed)" = "1" ]; do
  sleep 2
done
sleep 5

# Set as default home
cmd role add-role-holder --user 0 android.app.role.HOME "$PKG" 2>/dev/null
cmd package set-home-activity --user 0 "$COMP" 2>/dev/null

# Enable gesture navigation
settings put secure navigation_mode 2 2>/dev/null
settings put global force_fsg_nav_bar 1 2>/dev/null

# HyperOS / MIUI specific keys (harmless if unused)
settings put system system_launcher_package_name "$PKG" 2>/dev/null
settings put global default_launcher_package "$PKG" 2>/dev/null
settings put secure sysui_recent_apps_provider "$COMP" 2>/dev/null

# Grant useful permissions
pm grant "$PKG" android.permission.WRITE_SECURE_SETTINGS 2>/dev/null
pm grant "$PKG" android.permission.EXPAND_STATUS_BAR 2>/dev/null
