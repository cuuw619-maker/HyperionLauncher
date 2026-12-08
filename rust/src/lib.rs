//! Hyperion animation engine (Rust).
//! Exposed as a C ABI for Flutter/Dart via dart:ffi.
//!
//! Provides spring physics used for icon press, page transitions and scroll.
//! The Dart side feeds dt (delta time) and reads back the current value.

use std::f64::consts::PI;

/// 1D spring state. Keeps velocity so animations feel physical.
#[repr(C)]
#[derive(Clone, Copy, Debug)]
pub struct Spring {
    pub value: f64,
    pub velocity: f64,
    pub target: f64,
    /// stiffness (k) - higher = snappier
    pub stiffness: f64,
    /// damping - higher = less bounce
    pub damping: f64,
    /// mass
    pub mass: f64,
}

impl Spring {
    fn new(value: f64, target: f64, stiffness: f64, damping: f64) -> Self {
        Self {
            value,
            velocity: 0.0,
            target,
            stiffness,
            damping,
            mass: 1.0,
        }
    }

    /// Advance the spring by `dt` seconds (semi-implicit Euler).
    /// Returns the new value.
    fn step(&mut self, dt: f64) -> f64 {
        // Clamp dt to avoid explosions on frame drops.
        let dt = dt.clamp(0.0, 0.064);
        let displacement = self.value - self.target;
        let spring_force = -self.stiffness * displacement;
        let damping_force = -self.damping * self.velocity;
        let acceleration = (spring_force + damping_force) / self.mass;
        self.velocity += acceleration * dt;
        self.value += self.velocity * dt;
        self.value
    }

    fn is_settled(&self, pos_eps: f64, vel_eps: f64) -> bool {
        (self.value - self.target).abs() < pos_eps && self.velocity.abs() < vel_eps
    }
}

// ---- 1D spring FFI -------------------------------------------------------

#[no_mangle]
pub extern "C" fn spring_new(value: f64, target: f64, stiffness: f64, damping: f64) -> *mut Spring {
    Box::into_raw(Box::new(Spring::new(value, target, stiffness, damping)))
}

#[no_mangle]
pub extern "C" fn spring_free(ptr: *mut Spring) {
    if ptr.is_null() {
        return;
    }
    unsafe {
        drop(Box::from_raw(ptr));
    }
}

#[no_mangle]
pub extern "C" fn spring_set_target(ptr: *mut Spring, target: f64) {
    if let Some(s) = unsafe { ptr.as_mut() } {
        s.target = target;
    }
}

#[no_mangle]
pub extern "C" fn spring_set_value(ptr: *mut Spring, value: f64) {
    if let Some(s) = unsafe { ptr.as_mut() } {
        s.value = value;
        s.velocity = 0.0;
    }
}

#[no_mangle]
pub extern "C" fn spring_set_params(ptr: *mut Spring, stiffness: f64, damping: f64) {
    if let Some(s) = unsafe { ptr.as_mut() } {
        s.stiffness = stiffness;
        s.damping = damping;
    }
}

/// Step the spring and return the new value.
#[no_mangle]
pub extern "C" fn spring_step(ptr: *mut Spring, dt: f64) -> f64 {
    match unsafe { ptr.as_mut() } {
        Some(s) => s.step(dt),
        None => 0.0,
    }
}

#[no_mangle]
pub extern "C" fn spring_value(ptr: *const Spring) -> f64 {
    match unsafe { ptr.as_ref() } {
        Some(s) => s.value,
        None => 0.0,
    }
}

#[no_mangle]
pub extern "C" fn spring_velocity(ptr: *const Spring) -> f64 {
    match unsafe { ptr.as_ref() } {
        Some(s) => s.velocity,
        None => 0.0,
    }
}

#[no_mangle]
pub extern "C" fn spring_is_settled(ptr: *const Spring, pos_eps: f64, vel_eps: f64) -> bool {
    match unsafe { ptr.as_ref() } {
        Some(s) => s.is_settled(pos_eps, vel_eps),
        None => true,
    }
}

// ---- 2D spring (for position/scale combos) --------------------------------

#[repr(C)]
#[derive(Clone, Copy, Debug)]
pub struct Spring2D {
    pub x: Spring,
    pub y: Spring,
}

#[no_mangle]
pub extern "C" fn spring2d_new(
    x: f64,
    y: f64,
    tx: f64,
    ty: f64,
    stiffness: f64,
    damping: f64,
) -> *mut Spring2D {
    Box::into_raw(Box::new(Spring2D {
        x: Spring::new(x, tx, stiffness, damping),
        y: Spring::new(y, ty, stiffness, damping),
    }))
}

#[no_mangle]
pub extern "C" fn spring2d_free(ptr: *mut Spring2D) {
    if !ptr.is_null() {
        unsafe {
            drop(Box::from_raw(ptr));
        }
    }
}

#[no_mangle]
pub extern "C" fn spring2d_set_target(ptr: *mut Spring2D, tx: f64, ty: f64) {
    if let Some(s) = unsafe { ptr.as_mut() } {
        s.x.target = tx;
        s.y.target = ty;
    }
}

#[no_mangle]
pub extern "C" fn spring2d_step(ptr: *mut Spring2D, dt: f64) {
    if let Some(s) = unsafe { ptr.as_mut() } {
        s.x.step(dt);
        s.y.step(dt);
    }
}

#[no_mangle]
pub extern "C" fn spring2d_x(ptr: *const Spring2D) -> f64 {
    unsafe { ptr.as_ref().map(|s| s.x.value).unwrap_or(0.0) }
}

#[no_mangle]
pub extern "C" fn spring2d_y(ptr: *const Spring2D) -> f64 {
    unsafe { ptr.as_ref().map(|s| s.y.value).unwrap_or(0.0) }
}

// ---- Stateless easing helpers (useful for one-shot transitions) -----------

/// Smooth ease-out cubic: fast start, gentle stop. t in [0,1].
#[no_mangle]
pub extern "C" fn ease_out_cubic(t: f64) -> f64 {
    let t = t.clamp(0.0, 1.0);
    1.0 - (1.0 - t).powi(3)
}

/// Ease-out back: slight overshoot, good for icon pop.
#[no_mangle]
pub extern "C" fn ease_out_back(t: f64) -> f64 {
    let t = t.clamp(0.0, 1.0);
    let c1 = 1.70158;
    let c3 = c1 + 1.0;
    1.0 + c3 * (t - 1.0).powi(3) + c1 * (t - 1.0).powi(2)
}

/// Elastic out: bouncy, for playful icon settle.
#[no_mangle]
pub extern "C" fn ease_out_elastic(t: f64) -> f64 {
    let t = t.clamp(0.0, 1.0);
    if t == 0.0 || t == 1.0 {
        return t;
    }
    let c4 = (2.0 * PI) / 3.0;
    2f64.powf(-10.0 * t) * ((t * 10.0 - 0.75) * c4).sin() + 1.0
}

/// Linear interpolation.
#[no_mangle]
pub extern "C" fn lerp(a: f64, b: f64, t: f64) -> f64 {
    a + (b - a) * t
}

/// Clamp helper exposed for convenience.
#[no_mangle]
pub extern "C" fn clamp01(v: f64) -> f64 {
    v.clamp(0.0, 1.0)
}

/// Compute icon press scale for a given press progress [0..1] and release progress.
/// press: 0 = resting, 1 = fully pressed. Returns scale (e.g. 0.88..1.0).
#[no_mangle]
pub extern "C" fn icon_press_scale(press: f64) -> f64 {
    let p = press.clamp(0.0, 1.0);
    // Press down to 0.86 with ease-out, feels responsive.
    1.0 - 0.14 * ease_out_cubic(p)
}
