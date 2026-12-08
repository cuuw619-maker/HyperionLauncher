import 'dart:ffi';
import 'dart:io' show Platform;
import 'dart:math' as math;

/// FFI bridge to the Rust animation engine (`libhyperion_anim.so`).
///
/// If the native library is not available (e.g. running on desktop during dev),
/// a pure-Dart fallback is used so the UI still works.
class RustAnim {
  RustAnim._();

  static final RustAnim instance = RustAnim._();

  DynamicLibrary? _lib;
  bool _loaded = false;
  bool get isLoaded => _loaded;

  // Native function pointers (1D spring)
  late final Pointer<Void> Function(double, double, double, double) _springNew;
  late final void Function(Pointer<Void>) _springFree;
  late final void Function(Pointer<Void>, double) _springSetTarget;
  late final void Function(Pointer<Void>, double) _springSetValue;
  late final double Function(Pointer<Void>, double) _springStep;
  late final double Function(Pointer<Void>) _springValue;
  late final double Function(Pointer<Void>) _springVelocity;
  late final bool Function(Pointer<Void>, double, double) _springIsSettled;
  late final double Function(double) _easeOutCubic;
  late final double Function(double) _easeOutBack;
  late final double Function(double) _iconPressScale;
  late final double Function(double, double, double) _lerp;

  void init() {
    if (_loaded) return;
    try {
      final lib = _open();
      _springNew = lib
          .lookup<NativeFunction<Pointer<Void> Function(Double, Double, Double, Double)>>(
              'spring_new')
          .asFunction();
      _springFree = lib
          .lookup<NativeFunction<Void Function(Pointer<Void>)>>('spring_free')
          .asFunction();
      _springSetTarget = lib
          .lookup<NativeFunction<Void Function(Pointer<Void>, Double)>>(
              'spring_set_target')
          .asFunction();
      _springSetValue = lib
          .lookup<NativeFunction<Void Function(Pointer<Void>, Double)>>(
              'spring_set_value')
          .asFunction();
      _springStep = lib
          .lookup<NativeFunction<Double Function(Pointer<Void>, Double)>>(
              'spring_step')
          .asFunction();
      _springValue = lib
          .lookup<NativeFunction<Double Function(Pointer<Void>)>>('spring_value')
          .asFunction();
      _springVelocity = lib
          .lookup<NativeFunction<Double Function(Pointer<Void>)>>(
              'spring_velocity')
          .asFunction();
      _springIsSettled = lib
          .lookup<NativeFunction<Bool Function(Pointer<Void>, Double, Double)>>(
              'spring_is_settled')
          .asFunction();
      _easeOutCubic = lib
          .lookup<NativeFunction<Double Function(Double)>>('ease_out_cubic')
          .asFunction();
      _easeOutBack = lib
          .lookup<NativeFunction<Double Function(Double)>>('ease_out_back')
          .asFunction();
      _iconPressScale = lib
          .lookup<NativeFunction<Double Function(Double)>>('icon_press_scale')
          .asFunction();
      _lerp = lib
          .lookup<NativeFunction<Double Function(Double, Double, Double)>>('lerp')
          .asFunction();
      _lib = lib;
      _loaded = true;
    } catch (_) {
      _loaded = false;
    }
  }

  DynamicLibrary _open() {
    if (Platform.isAndroid || Platform.isLinux) {
      return DynamicLibrary.open('libhyperion_anim.so');
    }
    if (Platform.isMacOS) {
      return DynamicLibrary.open('libhyperion_anim.dylib');
    }
    if (Platform.isWindows) {
      return DynamicLibrary.open('hyperion_anim.dll');
    }
    throw UnsupportedError('Unsupported platform');
  }

  // ---- Public API with Dart fallback ------------------------------------

  NativeSpring createSpring({
    double value = 0,
    double target = 0,
    double stiffness = 400,
    double damping = 28,
  }) {
    if (_loaded) {
      final ptr = _springNew(value, target, stiffness, damping);
      return NativeSpring._(this, ptr);
    }
    return NativeSpring._dart(value, target, stiffness, damping);
  }

  double easeOutCubic(double t) {
    if (_loaded) return _easeOutCubic(t);
    final x = t.clamp(0.0, 1.0);
    return 1 - math.pow(1 - x, 3).toDouble();
  }

  double easeOutBack(double t) {
    if (_loaded) return _easeOutBack(t);
    final x = t.clamp(0.0, 1.0);
    const c1 = 1.70158;
    const c3 = c1 + 1.0;
    return 1 + c3 * math.pow(x - 1, 3).toDouble() + c1 * math.pow(x - 1, 2).toDouble();
  }

  double iconPressScale(double press) {
    if (_loaded) return _iconPressScale(press);
    final p = press.clamp(0.0, 1.0);
    return 1.0 - 0.14 * easeOutCubic(p);
  }

  double lerp(double a, double b, double t) {
    if (_loaded) return _lerp(a, b, t);
    return a + (b - a) * t;
  }
}

/// Handle to a 1D spring. Either backed by Rust or a pure-Dart fallback.
class NativeSpring {
  final RustAnim? _owner;
  final Pointer<Void>? _ptr;
  // Dart fallback state
  double _v = 0;
  double _vel = 0;
  double _target = 0;
  double _stiffness = 400;
  double _damping = 28;
  final bool _native;

  NativeSpring._(this._owner, this._ptr) : _native = true;

  NativeSpring._dart(double value, double target, double stiffness, double damping)
      : _owner = null,
        _ptr = null,
        _native = false,
        _v = value,
        _target = target,
        _stiffness = stiffness,
        _damping = damping;

  void setTarget(double target) {
    if (_native) {
      _owner!._springSetTarget(_ptr!, target);
    } else {
      _target = target;
    }
  }

  void setValue(double value) {
    if (_native) {
      _owner!._springSetValue(_ptr!, value);
    } else {
      _v = value;
      _vel = 0;
    }
  }

  double step(double dt) {
    if (_native) return _owner!._springStep(_ptr!, dt);
    // Pure-Dart fallback (same math as Rust).
    final clamped = dt.clamp(0.0, 0.064);
    final displacement = _v - _target;
    final springForce = -_stiffness * displacement;
    final dampingForce = -_damping * _vel;
    final acc = (springForce + dampingForce);
    _vel += acc * clamped;
    _v += _vel * clamped;
    return _v;
  }

  double get value => _native ? _owner!._springValue(_ptr!) : _v;
  double get velocity => _native ? _owner!._springVelocity(_ptr!) : _vel;

  bool isSettled({double posEps = 0.01, double velEps = 0.01}) {
    if (_native) return _owner!._springIsSettled(_ptr!, posEps, velEps);
    return (_v - _target).abs() < posEps && _vel.abs() < velEps;
  }

  void dispose() {
    if (_native) {
      _owner!._springFree(_ptr!);
    }
  }
}
