import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:installed_apps/installed_apps.dart';
import 'package:installed_apps/app_info.dart';
import 'rust_bridge.dart';
import 'app_drawer.dart';
import 'settings_page.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with TickerProviderStateMixin {
  List<AppInfo> _dockApps = [];
  bool _loading = true;
  Timer? _clockTimer;
  DateTime _now = DateTime.now();

  // Favorites shown on dock (package names). Best-effort defaults.
  static const _dockPackages = [
    'com.android.dialer',
    'com.google.android.dialer',
    'com.android.contacts',
    'com.google.android.apps.messaging',
    'com.android.mms',
    'com.android.chrome',
    'com.android.camera',
    'com.miui.camera',
  ];

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    _loadDock();
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadDock() async {
    try {
      final apps = await InstalledApps.getInstalledApps(true, true);
      final picked = <AppInfo>[];
      for (final pkg in _dockPackages) {
        for (final a in apps) {
          if (a.packageName == pkg && !picked.contains(a)) {
            picked.add(a);
          }
        }
        if (picked.length >= 4) break;
      }
      // Fallback: first 4 apps if nothing matched.
      if (picked.isEmpty) {
        picked.addAll(apps.take(4));
      }
      if (mounted) {
        setState(() {
          _dockApps = picked.take(5).toList();
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openDrawer() {
    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black54,
        pageBuilder: (ctx, a1, a2) => FadeTransition(
          opacity: a1,
          child: const AppDrawer(),
        ),
        transitionDuration: const Duration(milliseconds: 250),
        reverseTransitionDuration: const Duration(milliseconds: 200),
      ),
    );
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const SettingsPage()),
    );
  }

  String _pad(int n) => n.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final time = '${_pad(_now.hour)}:${_pad(_now.minute)}';
    final date =
        '${_now.day}.${_pad(_now.month)}.${_now.year}';

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0) < -300) _openDrawer();
        },
        onLongPress: _openSettings,
        child: Stack(
          children: [
            // Wallpaper layer (system wallpaper shows through transparency on
            // a real launcher; here a gradient fallback for preview).
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF1A1C2E),
                    Color(0xFF2B1F3A),
                    Color(0xFF16222E),
                  ],
                ),
              ),
            ),
            // Subtle decorative glow (animated feel).
            Positioned(
              top: -80,
              right: -60,
              child: Container(
                width: 260,
                height: 260,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF7C8CFF).withOpacity(0.18),
                ),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  const SizedBox(height: 60),
                  // Clock
                  Text(
                    time,
                    style: const TextStyle(
                      fontSize: 72,
                      fontWeight: FontWeight.w200,
                      color: Colors.white,
                      height: 1.0,
                      letterSpacing: -2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    date,
                    style: TextStyle(
                      fontSize: 16,
                      color: Colors.white.withOpacity(0.75),
                      letterSpacing: 1,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Hyperion',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withOpacity(0.35),
                      letterSpacing: 3,
                    ),
                  ),
                  const Spacer(),
                  // Hint
                  Padding(
                    padding: const EdgeInsets.only(bottom: 18),
                    child: Column(
                      children: [
                        Icon(Icons.keyboard_arrow_up_rounded,
                            color: Colors.white.withOpacity(0.5), size: 28),
                        Text(
                          'Свайп вверх — все приложения',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.45),
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Долгое нажатие — настройки / root-фикс жестов',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.30),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Dock
                  _buildDock(),
                  const SizedBox(height: 18),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDock() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.10),
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: Colors.white.withOpacity(0.12)),
      ),
      child: _loading
          ? const SizedBox(
              height: 64,
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final app in _dockApps)
                  DockIcon(
                    app: app,
                    onTap: () => InstalledApps.startApp(app.packageName),
                  ),
                // Drawer button always present
                _DrawerButton(onTap: _openDrawer),
              ],
            ),
    );
  }
}

/// Dock icon with Rust-powered spring press animation.
class DockIcon extends StatefulWidget {
  final AppInfo app;
  final VoidCallback onTap;
  const DockIcon({super.key, required this.app, required this.onTap});

  @override
  State<DockIcon> createState() => _DockIconState();
}

class _DockIconState extends State<DockIcon>
    with SingleTickerProviderStateMixin {
  late final NativeSpring _spring;
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double _scale = 1.0;

  @override
  void initState() {
    super.initState();
    _spring = RustAnim.instance.createSpring(
      value: 1.0,
      target: 1.0,
      stiffness: 500,
      damping: 22,
    );
    _ticker = createTicker(_tick);
  }

  void _tick(Duration elapsed) {
    final dt = (_last == Duration.zero)
        ? 0.016
        : (elapsed - _last).inMicroseconds / 1000000.0;
    _last = elapsed;
    final v = _spring.step(dt);
    if (mounted) setState(() => _scale = v);
    if (_spring.isSettled(posEps: 0.001, velEps: 0.001)) {
      _ticker.stop();
      _last = Duration.zero;
    }
  }

  void _animateTo(double target) {
    _spring.setTarget(target);
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _spring.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => _animateTo(0.86),
      onTapUp: (_) {
        _animateTo(1.0);
        widget.onTap();
      },
      onTapCancel: () => _animateTo(1.0),
      child: Transform.scale(
        scale: _scale,
        child: SizedBox(
          width: 58,
          height: 58,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: widget.app.icon != null
                ? Image.memory(widget.app.icon!, fit: BoxFit.cover)
                : Container(
                    color: Colors.white24,
                    child: const Icon(Icons.apps, color: Colors.white),
                  ),
          ),
        ),
      ),
    );
  }
}

class _DrawerButton extends StatelessWidget {
  final VoidCallback onTap;
  const _DrawerButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 58,
        height: 58,
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.15),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Icon(Icons.apps_rounded, color: Colors.white, size: 30),
      ),
    );
  }
}
