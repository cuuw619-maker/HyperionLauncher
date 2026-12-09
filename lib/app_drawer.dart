import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:installed_apps/installed_apps.dart';
import 'package:installed_apps/app_info.dart';
import 'rust_bridge.dart';

class AppDrawer extends StatefulWidget {
  const AppDrawer({super.key});

  @override
  State<AppDrawer> createState() => _AppDrawerState();
}

class _AppDrawerState extends State<AppDrawer> {
  List<AppInfo> _apps = [];
  List<AppInfo> _filtered = [];
  bool _loading = true;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
    _search.addListener(_applyFilter);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final apps = await InstalledApps.getInstalledApps(true, true);
      apps.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      if (mounted) {
        setState(() {
          _apps = apps;
          _filtered = apps;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _applyFilter() {
    final q = _search.text.trim().toLowerCase();
    setState(() {
      if (q.isEmpty) {
        _filtered = _apps;
      } else {
        _filtered = _apps
            .where((a) =>
                a.name.toLowerCase().contains(q) ||
                a.packageName.toLowerCase().contains(q))
            .toList();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xEE141622),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _search,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'Поиск приложений',
                        hintStyle:
                            TextStyle(color: Colors.white.withOpacity(0.4)),
                        prefixIcon: Icon(Icons.search,
                            color: Colors.white.withOpacity(0.5)),
                        filled: true,
                        fillColor: Colors.white.withOpacity(0.08),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(vertical: 0),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _loading ? 'Загрузка...' : '${_filtered.length} приложений',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.45),
                    fontSize: 12,
                  ),
                ),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 4,
                        mainAxisSpacing: 18,
                        crossAxisSpacing: 8,
                        childAspectRatio: 0.78,
                      ),
                      itemCount: _filtered.length,
                      itemBuilder: (context, i) {
                        final app = _filtered[i];
                        return _AppGridItem(app: app);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AppGridItem extends StatefulWidget {
  final AppInfo app;
  const _AppGridItem({required this.app});

  @override
  State<_AppGridItem> createState() => _AppGridItemState();
}

class _AppGridItemState extends State<_AppGridItem>
    with SingleTickerProviderStateMixin {
  late final NativeSpring _spring;
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double _scale = 1.0;

  @override
  void initState() {
    super.initState();
    // Rust spring: snappy but with a slight bounce on release.
    _spring = RustAnim.instance.createSpring(
      value: 1.0,
      target: 1.0,
      stiffness: 520,
      damping: 20,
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
    final app = widget.app;
    return GestureDetector(
      onTapDown: (_) => _animateTo(0.84),
      onTapCancel: () => _animateTo(1.0),
      onTapUp: (_) {
        _animateTo(1.0);
        InstalledApps.startApp(app.packageName);
      },
      onLongPress: () {
        _animateTo(1.0);
        InstalledApps.openSettings(app.packageName);
      },
      child: Transform.scale(
        scale: _scale,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 56,
              height: 56,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: app.icon != null
                    ? Image.memory(app.icon!, fit: BoxFit.cover)
                    : Container(
                        color: Colors.white12,
                        child:
                            const Icon(Icons.android, color: Colors.white70),
                      ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              app.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}
