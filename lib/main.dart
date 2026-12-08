import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'rust_bridge.dart';
import 'home_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Init Rust animation engine (falls back to pure Dart if .so missing).
  RustAnim.instance.init();

  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarIconBrightness: Brightness.light,
  ));

  runApp(const HyperionApp());
}

class HyperionApp extends StatelessWidget {
  const HyperionApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Hyperion',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorSchemeSeed: const Color(0xFF7C8CFF),
        useMaterial3: true,
        fontFamily: 'sans-serif',
      ),
      home: const HomeShell(),
    );
  }
}
