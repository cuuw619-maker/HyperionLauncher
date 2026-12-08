import 'package:flutter/material.dart';
import 'rust_bridge.dart';
import 'root_fix.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool? _rootAvailable;
  bool _running = false;
  final List<String> _log = [];

  @override
  void initState() {
    super.initState();
    _checkRoot();
  }

  Future<void> _checkRoot() async {
    final ok = await HyperOsGestureFix.hasRoot();
    if (mounted) setState(() => _rootAvailable = ok);
  }

  Future<void> _applyFix() async {
    setState(() {
      _running = true;
      _log.clear();
      _log.add('Запуск root-фикса для HyperOS жестов...');
    });
    final lines = await HyperOsGestureFix.apply();
    if (mounted) {
      setState(() {
        _log.addAll(lines);
        _running = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final rustOk = RustAnim.instance.isLoaded;
    return Scaffold(
      backgroundColor: const Color(0xFF141622),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Настройки Hyperion'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _card(
            title: 'Движок анимаций',
            child: Row(
              children: [
                Icon(
                  rustOk ? Icons.check_circle : Icons.info_outline,
                  color: rustOk ? Colors.greenAccent : Colors.orangeAccent,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    rustOk
                        ? 'Rust (libhyperion_anim.so) загружен — анимации на Rust.'
                        : 'Нативная Rust-библиотека не найдена — используется Dart-fallback (та же физика). Соберите .so через cargo-ndk (см. README).',
                    style: const TextStyle(color: Colors.white70),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _card(
            title: 'Жесты HyperOS (root)',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'HyperOS блокирует жестовую навигацию на сторонних лаунчерах. '
                  'Эта кнопка применяет root-фикс (Magisk), чтобы жесты работали с Hyperion.',
                  style: TextStyle(color: Colors.white.withOpacity(0.75)),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(
                      _rootAvailable == null
                          ? Icons.hourglass_bottom
                          : (_rootAvailable!
                              ? Icons.verified_user
                              : Icons.gpp_bad),
                      color: _rootAvailable == null
                          ? Colors.grey
                          : (_rootAvailable!
                              ? Colors.greenAccent
                              : Colors.redAccent),
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _rootAvailable == null
                          ? 'Проверка root...'
                          : (_rootAvailable!
                              ? 'Root доступен'
                              : 'Root не найден (нужен Magisk)'),
                      style: const TextStyle(color: Colors.white70),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: _checkRoot,
                      child: const Text('Проверить'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: (_running) ? null : _applyFix,
                    icon: _running
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.auto_fix_high),
                    label: const Text('Применить фикс жестов (root)'),
                  ),
                ),
                if (_log.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.black45,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: SelectableText(
                      _log.join('\n'),
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        color: Colors.white70,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          _card(
            title: 'Как сделать лаунчером по умолчанию',
            child: const Text(
              '1. Нажмите кнопку фикса выше (или выберите Hyperion в системном выборе домашнего экрана).\n'
              '2. Настройки > Приложения > Приложения по умолчанию > Рабочий стол > Hyperion.\n'
              '3. Если HyperOS всё равно не даёт жесты — установите Hyperion как системный priv-app через Magisk-модуль (см. README).',
              style: TextStyle(color: Colors.white70, height: 1.5),
            ),
          ),
          const SizedBox(height: 14),
          _card(
            title: 'О Hyperion',
            child: const Text(
              'Hyperion Launcher\n'
              'UI: Flutter/Dart\n'
              'Анимации: Rust (spring physics через FFI)\n'
              'Цель: нормальные жесты на HyperOS для стороннего лаунчера.',
              style: TextStyle(color: Colors.white70, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card({required String title, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.06),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}
