import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:installed_apps/installed_apps.dart';
import 'package:installed_apps/app_info.dart';
import 'rust_bridge.dart';
import 'app_drawer.dart';
import 'settings_page.dart';
import 'root_fix.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with TickerProviderStateMixin, WidgetsBindingObserver {
  List<AppInfo> _dockApps = [];
  bool _loading = true;
  Timer? _clockTimer;
  DateTime _now = DateTime.now();

  // Launch animation state (Rust-driven spring)
  late final NativeSpring _launchSpring;
  late final Ticker _launchTicker;
  Duration _launchLast = Duration.zero;
  double _launchT = 0.0; // 0 = idle, 1 = fully expanded
  AppInfo? _launchApp;
  Rect _launchFrom = Rect.zero;
  bool _launching = false;

  static const _dockPackages = [
    'com.android.dialer',
    'com.google.android.dialer',
    'com.android.contacts',
    'com.google.android.apps.messaging',
    'com.android.mms',
    'com.miui.camera',
    'com.android.camera',
    'com.android.chrome',
    'com.miui.gallery',
    'com.android.settings',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _launchSpring = RustAnim.instance.createSpring(value: 0, target: 0, stiffness: 420, damping: 34);
    _launchTicker = createTicker(_tickLaunch);
    _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    _loadDock();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clockTimer?.cancel();
    _launchTicker.dispose();
    _launchSpring.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // When user returns to launcher, shrink animation back.
    if (state == AppLifecycleState.resumed) {
      _launching = false;
      _animateLaunchTo(0.0);
    }
  }

  void _tickLaunch(Duration elapsed) {
    final dt = (_launchLast == Duration.zero) ? 0.016 : (elapsed - _launchLast).inMicroseconds / 1000000.0;
    _launchLast = elapsed;
    final v = _launchSpring.step(dt).clamp(0.0, 1.2);
    if (mounted) setState(() => _launchT = v);
    if (_launchSpring.isSettled(posEps: 0.002, velEps: 0.002)) {
      _launchTicker.stop();
      _launchLast = Duration.zero;
      if (_launchSpring.value <= 0.01 && mounted) {
        setState(() {
          _launchT = 0.0;
          if (!_launching) _launchApp = null;
        });
      }
    }
  }

  void _animateLaunchTo(double target) {
    _launchSpring.setTarget(target);
    if (!_launchTicker.isActive) {
      _launchLast = Duration.zero;
      _launchTicker.start();
    }
  }

  Future<void> _loadDock() async {
    try {
      final apps = await InstalledApps.getInstalledApps(false, true);
      final byPkg = <String, AppInfo>{};
      for (final a in apps) {
        byPkg[a.packageName] = a;
      }
      final picked = <AppInfo>[];
      for (final pkg in _dockPackages) {
        final a = byPkg[pkg];
        if (a != null) picked.add(a);
        if (picked.length >= 5) break;
      }
      if (picked.isEmpty) picked.addAll(apps.take(5));
      if (mounted) setState(() { _dockApps = picked.take(5).toList(); _loading = false; });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openDrawer() {
    Navigator.of(context).push(PageRouteBuilder(
      opaque: false,
      barrierColor: Colors.black54,
      pageBuilder: (ctx, a1, a2) => FadeTransition(opacity: a1, child: const AppDrawer()),
      transitionDuration: const Duration(milliseconds: 220),
      reverseTransitionDuration: const Duration(milliseconds: 180),
    ));
  }

  void _openSettings() {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsPage()));
  }

  void _showHomeMenu() {
    HapticFeedback.mediumImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E2030),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 14),
            const Align(alignment: Alignment.centerLeft, child: Text('Hyperion', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600))),
            const SizedBox(height: 10),
            ListTile(leading: const Icon(Icons.tune, color: Colors.white70), title: const Text('Настройки лаунчера', style: TextStyle(color: Colors.white)),
              onTap: () { Navigator.pop(ctx); _openSettings(); }),
            ListTile(leading: const Icon(Icons.apps_rounded, color: Colors.white70), title: const Text('Все приложения', style: TextStyle(color: Colors.white)),
              onTap: () { Navigator.pop(ctx); _openDrawer(); }),
            ListTile(leading: const Icon(Icons.wallpaper, color: Colors.white70), title: const Text('Обои системы', style: TextStyle(color: Colors.white)),
              onTap: () { Navigator.pop(ctx); InstalledApps.startApp('com.android.settings'); }),
            ListTile(leading: const Icon(Icons.refresh, color: Colors.white70), title: const Text('Перезапустить SystemUI (root)', style: TextStyle(color: Colors.white)),
              onTap: () async { Navigator.pop(ctx); await HyperosGestureFix.runSu('pkill -f com.android.systemui'); }),
          ]),
        ),
      ),
    );
  }

  Future<void> _launchAppFrom(AppInfo app, Rect from) async {
    HapticFeedback.lightImpact();
    setState(() {
      _launchApp = app;
      _launchFrom = from;
      _launching = true;
    });
    _animateLaunchTo(1.0);
    // Let the expand animation be visible, then launch.
    await Future.delayed(const Duration(milliseconds: 140));
    try {
      await InstalledApps.startApp(app.packageName);
    } catch (_) {
      _launching = false;
      _animateLaunchTo(0.0);
    }
  }

  void _showAppMenu(AppInfo app, Rect from) {
    HapticFeedback.mediumImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E2030),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2))),
                const SizedBox(height: 14),
                Row(
                  children: [
                    if (app.icon != null)
                      ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(app.icon!, width: 44, height: 44))
                    else
                      const Icon(Icons.apps, color: Colors.white),
                    const SizedBox(width: 12),
                    Expanded(child: Text(app.name, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600))),
                  ],
                ),
                const SizedBox(height: 14),
                _menuTile(ctx, Icons.open_in_new, 'Открыть', () {
                  Navigator.pop(ctx);
                  _launchAppFrom(app, from);
                }),
                _menuTile(ctx, Icons.info_outline, 'О приложении', () {
                  Navigator.pop(ctx);
                  InstalledApps.openSettings(app.packageName);
                }),
                _menuTile(ctx, Icons.tune, 'Настройки лаунчера', () {
                  Navigator.pop(ctx);
                  _openSettings();
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _menuTile(BuildContext ctx, IconData icon, String label, VoidCallback onTap) {
    return ListTile(
      leading: Icon(icon, color: Colors.white70),
      title: Text(label, style: const TextStyle(color: Colors.white)),
      onTap: onTap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );
  }

  String _pad(int n) => n.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final now = _now;
    final time = '${_pad(now.hour)}:${_pad(now.minute)}';
    final date = '${now.day}.${_pad(now.month)}.${now.year}';
    final size = MediaQuery.of(context).size;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          // Wallpaper fallback
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF14172A), Color(0xFF2A1F3D), Color(0xFF0F1C2A)],
              ),
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragEnd: (d) { if ((d.primaryVelocity ?? 0) < -250) _openDrawer(); },
            onLongPress: _showHomeMenu,
            child: SafeArea(
              child: Column(
                children: [
                  const SizedBox(height: 56),
                  Text(time, style: const TextStyle(fontSize: 76, fontWeight: FontWeight.w200, color: Colors.white, height: 1.0, letterSpacing: -2)),
                  const SizedBox(height: 8),
                  Text(date, style: TextStyle(fontSize: 15, color: Colors.white.withOpacity(0.72), letterSpacing: 1)),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Column(
                      children: [
                        Icon(Icons.keyboard_arrow_up_rounded, color: Colors.white.withOpacity(0.45), size: 28),
                        Text('Свайп вверх — все приложения', style: TextStyle(color: Colors.white.withOpacity(0.40), fontSize: 12)),
                      ],
                    ),
                  ),
                  _buildDock(),
                  const SizedBox(height: 18),
                ],
              ),
            ),
          ),

          // Launch animation overlay (icon stretches to fill screen, shrinks back).
          if (_launchApp != null && _launchT > 0.001)
            _buildLaunchOverlay(size),
        ],
      ),
    );
  }

  Widget _buildLaunchOverlay(Size size) {
    final t = Curves.easeOutCubic.transform(_launchT.clamp(0.0, 1.0));
    final from = _launchFrom;
    final target = Rect.fromLTWH(0, 0, size.width, size.height);
    final rect = Rect.lerp(from, target, t)!;
    final radius = lerpDouble(18, 28, t)!;
    final bgOpacity = (0.15 + 0.85 * t).clamp(0.0, 1.0);
    return Positioned(
      left: rect.left,
      top: rect.top,
      width: rect.width,
      height: rect.height,
      child: IgnorePointer(
        child: Opacity(
          opacity: (0.3 + 0.7 * t).clamp(0.0, 1.0),
          child: Container(
            decoration: BoxDecoration(
              color: Color.lerp(const Color(0xFF2A2D45), const Color(0xFF14172A), t)!.withOpacity(bgOpacity),
              borderRadius: BorderRadius.circular(radius),
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.25 * t), blurRadius: 40 * t)],
            ),
            clipBehavior: Clip.antiAlias,
            child: Center(
              child: Opacity(
                opacity: (1.0 - t * 0.6).clamp(0.0, 1.0),
                child: SizedBox(
                  width: lerpDouble(from.width, size.width * 0.34, t),
                  height: lerpDouble(from.height, size.width * 0.34, t),
                  child: _launchApp?.icon != null
                      ? ClipRRect(borderRadius: BorderRadius.circular(lerpDouble(14, 36, t)!), child: Image.memory(_launchApp!.icon!, fit: BoxFit.cover))
                      : const Icon(Icons.apps, color: Colors.white),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  double? lerpDouble(double a, double b, double t) => a + (b - a) * t;

  Widget _buildDock() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 18),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.10),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Colors.white.withOpacity(0.10)),
      ),
      child: _loading
          ? const SizedBox(height: 64, child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))))
          : Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final app in _dockApps)
                  _DockIcon(
                    key: ValueKey(app.packageName),
                    app: app,
                    onTap: (rect) => _launchAppFrom(app, rect),
                    onLongPress: (rect) => _showAppMenu(app, rect),
                  ),
                _DrawerButton(onTap: _openDrawer),
              ],
            ),
    );
  }
}

class _DockIcon extends StatefulWidget {
  final AppInfo app;
  final void Function(Rect rect) onTap;
  final void Function(Rect rect) onLongPress;
  const _DockIcon({super.key, required this.app, required this.onTap, required this.onLongPress});

  @override
  State<_DockIcon> createState() => _DockIconState();
}

class _DockIconState extends State<_DockIcon> with SingleTickerProviderStateMixin {
  late final NativeSpring _spring;
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double _scale = 1.0;
  final GlobalKey _key = GlobalKey();

  @override
  void initState() {
    super.initState();
    _spring = RustAnim.instance.createSpring(value: 1.0, target: 1.0, stiffness: 520, damping: 24);
    _ticker = createTicker(_tick);
  }

  void _tick(Duration elapsed) {
    final dt = (_last == Duration.zero) ? 0.016 : (elapsed - _last).inMicroseconds / 1000000.0;
    _last = elapsed;
    final v = _spring.step(dt);
    if (mounted) setState(() => _scale = v);
    if (_spring.isSettled(posEps: 0.001, velEps: 0.001)) {
      _ticker.stop();
      _last = Duration.zero;
    }
  }

  void _to(double target) {
    _spring.setTarget(target);
    if (!_ticker.isActive) { _last = Duration.zero; _ticker.start(); }
  }

  Rect _rect() {
    final ctx = _key.currentContext;
    if (ctx == null) return Rect.zero;
    final box = ctx.findRenderObject() as RenderBox;
    final pos = box.localToGlobal(Offset.zero);
    return pos & box.size;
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
      key: _key,
      onTapDown: (_) => _to(0.86),
      onTapCancel: () => _to(1.0),
      onTapUp: (_) { _to(1.0); widget.onTap(_rect()); },
      onLongPress: () { _to(1.0); widget.onLongPress(_rect()); },
      child: Transform.scale(
        scale: _scale,
        child: SizedBox(
          width: 58, height: 58,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: widget.app.icon != null
                ? Image.memory(widget.app.icon!, fit: BoxFit.cover)
                : Container(color: Colors.white24, child: const Icon(Icons.apps, color: Colors.white)),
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
        width: 58, height: 58,
        decoration: BoxDecoration(color: Colors.white.withOpacity(0.15), borderRadius: BorderRadius.circular(16)),
        child: const Icon(Icons.apps_rounded, color: Colors.white, size: 30),
      ),
    );
  }
}
