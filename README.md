# Hyperion Launcher

Лаунчер для Xiaomi HyperOS: Flutter/Dart UI + анимации на Rust (через FFI), с root-фиксом для жестовой навигации на стороннем лаунчере.

## Что внутри
- **Flutter/Dart** — домашний экран, док, список приложений, поиск, настройки.
- **Rust (`rust/`)** — пружинные анимации (spring physics) и вычисления для плавных переходов/масштаба иконок. Подключается через `dart:ffi` (`lib/rust_bridge.dart`).
- **Root-фикс HyperOS** — при запуске (и по кнопке в настройках) лаунчер выполняет `su`-команды, чтобы HyperOS разрешил жесты для стороннего лаунчера.

## Почему на HyperOS ломаются жесты
HyperOS блокирует полноэкранные жесты для сторонних лаунчеров, если лаунчер не признан системой. Root-фикс пытается:
- назначить Hyperion домашним по умолчанию (`cmd package set-home-activity` / `cmd role add-role-holder`);
- выставить режим навигации жестами (`settings put secure navigation_mode 2`, `settings put global force_fsg_nav_bar 1`);
- прописать пакет лаунчера в системные настройки, которые HyperOS читает для FSG-жестов;
- перезапустить системный UI/recents при необходимости.

Команды выполняются только с явного согласия (кнопка в настройках) и требуют root (Magisk).

## Сборка (на компьютере)
Нужны Flutter SDK, Android SDK/NDK, Rust + cargo-ndk.

```bash
# Rust targets для Android
rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
cargo install cargo-ndk

# Сборка нативной библиотеки
cd rust
cargo ndk -t arm64-v8a -t armeabi-v7a -o ../android/app/src/main/jniLibs build --release
cd ..

# APK
flutter pub get
flutter build apk --release
```

Готовый APK: `build/app/outputs/flutter-apk/app-release.apk`.

## Установка как системного (опционально, самый надёжный способ)
Если root-фикс не сработал на вашей версии HyperOS, можно установить как системный priv-app (на свой риск):

```bash
su -c 'mkdir -p /system/priv-app/Hyperion'
su -c 'cp /sdcard/Download/app-release.apk /system/priv-app/Hyperion/Hyperion.apk'
su -c 'chmod 644 /system/priv-app/Hyperion/Hyperion.apk'
su -c 'reboot'
```

(На A/B и новых HyperOS раздел system read-only — используйте Magisk-модуль вместо прямой копии.)

## Структура
- `lib/main.dart` — точка входа
- `lib/home_shell.dart` — домашний экран, страницы, док
- `lib/app_drawer.dart` — список приложений
- `lib/root_fix.dart` — root-фикс жестов HyperOS
- `lib/rust_bridge.dart` — FFI к Rust
- `lib/settings_page.dart` — настройки
- `rust/src/lib.rs` — пружинные анимации на Rust
- `android/` — манифест лаунчера
