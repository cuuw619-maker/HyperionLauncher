import 'dart:io';
import 'package:flutter/services.dart';

/// Applies root-based workarounds so HyperOS allows gesture navigation
/// on this third-party launcher.
///
/// Needs Magisk/root. The user must grant the su prompt.
class HyperOsGestureFix {
  static const _channel = MethodChannel('com.narezany.hyperion/root');

  /// Package/activity of this launcher.
  static const String packageName = 'com.narezany.hyperion';
  static const String activityName =
      'com.narezany.hyperion.MainActivity';
  static const String component = '$packageName/$activityName';

  /// Run a single command as root. Returns (exitCode, output).
  static Future<RootResult> _su(String command) async {
    // Prefer platform channel (reliable on Android).
    try {
      final res = await _channel.invokeMethod<Map>('su', {'cmd': command});
      if (res != null) {
        return RootResult(
          code: (res['code'] as num?)?.toInt() ?? -1,
          out: (res['out'] ?? '').toString(),
        );
      }
    } catch (_) {
      // fall through to Process.run
    }
    try {
      final p = await Process.run('su', ['-c', command]);
      return RootResult(
        code: p.exitCode,
        out: '${p.stdout}${p.stderr}'.trim(),
      );
    } catch (e) {
      return RootResult(code: -1, out: 'su not available: $e');
    }
  }

  /// Check if root is available.
  static Future<bool> hasRoot() async {
    final r = await _su('id');
    return r.code == 0 && r.out.contains('uid=0');
  }

  /// Restart SystemUI so it re-reads the navigation settings.
  /// The screen may blink and hide for a couple of seconds.
  static Future<bool> restartSystemUi() async {
    final a = await _su('killall com.android.systemui');
    if (a.code == 0) return true;
    final b = await _su('pkill -f com.android.systemui');
    return b.code == 0;
  }

  /// Apply all known HyperOS gesture fixes. Returns a log of steps.
  static Future<List<String>> apply() async {
    final log = <String>[];

    Future<void> step(String label, String cmd) async {
      final r = await _su(cmd);
      final ok = r.code == 0;
      log.add('${ok ? "OK" : "ERR(${"${r.code}"})"}  $label');
      if (r.out.isNotEmpty) {
        // keep log short
        final tail = r.out.length > 200 ? r.out.substring(0, 200) : r.out;
        log.add('    -> $tail');
      }
    }

    // 1. Make sure we are the default home.
    await step(
      'Set default HOME (role)',
      'cmd role add-role-holder --user 0 android.app.role.HOME $packageName',
    );
    await step(
      'Set default HOME (package)',
      'cmd package set-home-activity --user 0 $component',
    );

    // 2. Force gesture navigation mode (Android 10+ / HyperOS).
    await step(
      'Enable gesture nav (secure)',
      'settings put secure navigation_mode 2',
    );
    await step(
      'Enable gesture nav (global)',
      'settings put global navigation_mode 2',
    );
    await step(
      'Enable gesture nav (system)',
      'settings put system navigation_mode 2',
    );
    await step(
      'Force FSG nav bar (global)',
      'settings put global force_fsg_nav_bar 1',
    );
    await step(
      'Force FSG nav bar (system)',
      'settings put system force_fsg_nav_bar 1',
    );
    await step(
      'Force FSG nav bar (secure)',
      'settings put secure force_fsg_nav_bar 1',
    );
    await step(
      'Hide gesture line (global)',
      'settings put global hide_gesture_line 1',
    );
    await step(
      'Disable nav bar policy control',
      'settings put global policy_control null',
    );
    await step(
      'Overscan reset',
      'wm overscan 0,0,0,0',
    );

    // 3. HyperOS-specific: tell system which launcher owns the gesture recents.
    // Different HyperOS versions read different keys; we set the common ones.
    await step(
      'HyperOS launcher package (system)',
      'settings put system system_launcher_package_name $packageName',
    );
    await step(
      'HyperOS launcher package (global)',
      'settings put global default_launcher_package $packageName',
    );
    await step(
      'MIUI/HyperOS recents component',
      'settings put secure sysui_recent_apps_provider $component',
    );

    // 4. Grant permissions that help a launcher behave like system.
    final perms = [
      'android.permission.WRITE_SECURE_SETTINGS',
      'android.permission.READ_LOGS',
      'android.permission.STATUS_BAR',
      'android.permission.EXPAND_STATUS_BAR',
    ];
    for (final p in perms) {
      await step('Grant $p', 'pm grant $packageName $p');
    }

    // 5. Make our recents/overview work: set as resolution activity.
    await step(
      'Set HOME resolution',
      'pm resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME',
    );

    // 6. Restart SystemUI / launcher to pick up changes (soft).
    await step(
      'Restart SystemUI',
      'killall com.android.systemui',
    );
    await step(
      'Force-stop MIUI launcher',
      'am force-stop com.miui.home',
    );
    await step(
      'Force-stop POCO launcher',
      'am force-stop com.mi.android.globallauncher',
    );

    log.add('');
    log.add('Готово. Если жесты не появились:');
    log.add('- Открой Настройки > Рабочий стол > Системный лаунчер и выбери Hyperion.');
    log.add('- Убедись, что выбрана навигация "Жесты".');
    log.add('- На некоторых HyperOS нужна перезагрузка после фикса.');
    log.add('- Самый надёжный вариант: установить Hyperion как системный (Magisk-модуль / priv-app).');
    return log;
  }
}

class RootResult {
  final int code;
  final String out;
  const RootResult({required this.code, required this.out});
}
