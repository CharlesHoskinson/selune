# Design: hearth-foundations

## Common MoonBit strategy

- Numbers. Bevy's f32 maps to MoonBit Float on both targets; f64 diagnostics values map to Double; u8, u16, u32 and usize map to Byte, UInt16 (or Int masked), UInt and Int with explicit wrapping where Bevy wraps (frame count). Behavioural parity is checked on values, not on Rust layouts.
- Determinism (math-scalar). Bevy offers a libm feature for cross-platform determinism. Hearth ports the libm algorithms used by bevy_math ops (crates/bevy_math/src/ops.rs) to pure MoonBit, so native and wasm-gc compute the same bits and neither target calls the host Math object. The exact rounding helpers (sqrt, floor, ceil, round, rem_euclid, copysign, abs, fract) use MoonBit core where it is IEEE exact.
- Vectors and matrices. glam types (Vec2, Vec3, Vec3A, Vec4, IVec2, UVec2, Quat, Mat2, Mat3, Mat3A, Mat4, Affine2, Affine3A) become MoonBit structs with operator traits (Add, Sub, Mul, Neg) and the glam methods the requirements use. Vec3A is the same as Vec3 in Hearth; the 16-byte alignment has no observable behaviour.
- Generic traits. VectorSpace, NormedVectorSpace, StableInterpolate, Ease, Curve[T], Mix, Luminance, Hue and the bounding traits become MoonBit traits with default methods. Associated constants (Gray BLACK and WHITE) become trait methods returning the constant.
- Type-erased curves (test curve_can_be_made_into_an_object, crates/bevy_curve/src/lib.rs:1055). A curve object is a MoonBit trait object &Curve[T]; the adaptors (MapCurve, ChainCurve, ...) are generic structs holding their inner curves, and CurveExt methods return them.
- Errors. thiserror enums become MoonBit suberror types or enums returned in Result; the error variants and their triggers follow Bevy.
- Derive macros (INVENTORY.md F1). Component, Resource, Message, Reflect and serde derives on Transform, GlobalTransform, input messages and FrameCount are produced by the pre-build generator of F1; hand-written impls are allowed for the first slice. Serialization of FrameCount as a plain number uses the generated ToJson and FromJson.
- Reflection (F6). The foundation types register reduced TypeInfo through the generator; no requirement here depends on dynamic patching.
- Send and Sync (F7). The gilrs static GILRS (crates/bevy_gilrs/src/lib.rs:42) and test world_is_truly_send exist only to keep a non-Send host context out of the world. Hearth runs one thread, so the backend owns the host context in a module-level Ref reached through its accessor; HFD requirement "Host gamepad state ownership" states the observable rule.
- Systems and messages (F2, F8). Input, transform, diagnostic and gamepad systems use the HRT phase-1 schedule and Messages[M] double buffers; run conditions are closures returning Bool.
- Iterators. Rust iterators (spaced_points, iter_samples, get_pressed) become MoonBit Iter[T].
- Random sampling. rand, rand_distr and getrandom are replaced by a Hearth Rng trait with a seeded generator supplied by the caller; the distributions follow the Bevy formulas (crates/bevy_math/src/sampling/standard.rs:42, crates/bevy_shape/src/sampling/shape_sampling.rs:54). Exact sample streams of Rust's StdRng are not observable behaviour; distribution and determinism for one seed are.

## Group math

Pure MoonBit, host-free. Direction types wrap a normalized vector and expose constructors with InvalidDirectionError. Rot2 stores cos and sin as Bevy does. Rect, IRect and URect follow the integer and float semantics of each type, including saturating behaviour of the unsigned rect.

## Group color

Pure MoonBit, host-free. Each color space is a struct with conversions routed as in Bevy (through linear RGB, XYZ or Oklab), so the reference test colors of crates/bevy_color/src/test_colors.rs reproduce within 1e-3. The palettes are generated constant tables checked against Bevy byte by byte. The optional wgpu-types and encase integrations (GPU color packing) are served by ColorToComponents and as_u32; no wgpu type is ported.

## Group curve

Pure MoonBit, host-free. Interval, cores, sample curves, easing, derivatives and splines follow Bevy's formulas. EaseFunction is an enum with Steps(Int, JumpAt) and Elastic(Float) payloads. Spline generators return Result with the Bevy error variants.

## Group shape

Pure MoonBit, host-free. Primitives are structs; Measured2d and Measured3d, Bounded2d and Bounded3d, ShapeSample and Inset are traits implemented per primitive. Ray casts store the reciprocal direction as Bevy does, so hit distances match bit for bit on both targets.

## Group transform

Transform and GlobalTransform are components; propagation runs in PostStartup and PostUpdate inside the transform propagate set. The static subtree optimization keeps the TransformTreeChanged marker as Bevy does. A hierarchy cycle stops propagation with the malformed hierarchy error (Bevy panics; MoonBit abort is the same observable stop, and the error text names the entity).

## Group input

ButtonInput[T], Axis[T], Touches and the gamepad components are resources and components fed by messages. On wasm-gc the host plugin turns KeyboardEvent, PointerEvent, WheelEvent and Gamepad API state into the Bevy messages; on native the host plugin uses the platform window library through a host extern. Key and code strings map one to one to KeyCode and Key variants (W3C UI Events tables), as winit does on the web.

## Group gilrs

The gamepad backend reads host gamepads: on native through a host extern over the platform gamepad API (evdev, XInput, IOKit) with the gilrs mappings, and on wasm-gc through a navigator.getGamepads poll op. Button and axis conversion follows crates/bevy_gilrs/src/converter.rs. Rumble converts 0..1 to 0..65535 with clamping (crates/bevy_gilrs/src/rumble.rs:47). gilrs 0.11 reports force feedback as unsupported on wasm32 (source not pinned); Bevy then logs the error. Hearth matches that behaviour until the owner accepts the gamepad vibration op below.

## Group diagnostics and log

Diagnostics are pure MoonBit over the HRT time and app layers. The system information plugin needs a native host extern for process and system statistics (sysinfo behaviour, source not pinned) and logs the unsupported warning on wasm-gc, as Bevy does. Logging is a Hearth facade with levels, a filter string parser compatible with the EnvFilter directives Bevy uses (target=level lists), a default formatter and custom sink and formatter factories; the sink is stderr on native and the console on wasm-gc.

## External crate boundary

| Crate | Version (Cargo.toml) | Requirements that depend on it | Port strategy |
| --- | --- | --- | --- |
| glam | 0.33.2 (bevy_math) | all math-*, shape-*, curve-*, transform-* | Port in MoonBit (vector, matrix, quaternion structs); source not pinned, documented behaviour |
| libm | 0.2 (bevy_math, optional) | math-scalar | Port in MoonBit (the functions used by ops.rs); source not pinned |
| rand | 0.10 (bevy_math, bevy_shape, optional) | Uniform random construction, Shape sampling | Replace with Hearth Rng trait; source not pinned |
| rand_distr | 0.6 (bevy_shape, optional) | Shape sampling | Replace (uniform distributions in MoonBit); source not pinned |
| getrandom | 0.4 (bevy_math, wasm) | Uniform random construction (entropy seeding only) | Replace: caller supplies the seed; no host entropy op needed |
| approx | 0.5 (optional) | tests of math, curve, shape | Replace with tolerance helpers in Hearth tests |
| thiserror | 2 | every requirement with an error variant | Replace with MoonBit suberror and enums |
| derive_more | 2 | none observable | Replace (hand-written or generated impls) |
| serde | 1 | Frame count (serialization), color and math serialization | Replace with generated ToJson and FromJson (F1) |
| variadics_please | 2.0 | none observable (tuple impls) | Replace with generated impls |
| bytemuck | 1 (bevy_color) | Component arrays and packed bytes, Linear RGB packing | Replace with explicit byte packing |
| wgpu-types | 30 (bevy_color, optional) | none in this change (GPU color interop) | Replace by array conversions; render crates own wgpu |
| encase | 0.12 (bevy_color, optional) | none in this change (shader layout) | Replace; render crates own shader layout |
| itertools | 0.14.0 (bevy_curve) | Curve sampling contract, Hermite and cardinal splines | Replace with MoonBit iterators |
| arrayvec | 0.7 (bevy_shape) | View frustum, primitive bounds | Replace with FixedArray |
| smol_str | 0.2 (bevy_input, optional) | Key codes and logical keys | Replace with String |
| log | 0.4 (bevy_input, bevy_diagnostic) | Logging diagnostics, System information diagnostics | Replace with the Hearth log facade |
| tracing | 0.1 (bevy_log, bevy_transform, bevy_gilrs) | Log plugin levels and filters | Replace with the Hearth log facade |
| tracing-subscriber | 0.3.20 (bevy_log) | Log plugin levels and filters, Custom and replacement log sinks | Replace: facade with filter parser, formatter and sink factories |
| tracing-log | 0.2.0 (bevy_log) | Log plugin levels and filters | Replace (one facade, no bridging needed) |
| tracing-wasm | 0.2.1 (bevy_log, wasm) | Log plugin levels and filters | Host extern through Jenevelle: console sink op (bridge gap) |
| tracing-oslog | 0.3 (bevy_log, iOS) | none (no iOS target) | Not needed on the Hearth targets |
| android_log-sys | 0.3.0 (bevy_log, Android) | none (no Android target) | Not needed on the Hearth targets |
| tracing-chrome | 0.7.0 (bevy_log, optional feature) | none in the coverage index | Host extern in a later change (file output on native) |
| tracing-tracy, tracy-client | 0.12.0, 0.19.0 (bevy_log, optional feature) | none in the coverage index | Host extern in a later change (native only) |
| tracing-error | 0.2.0 (bevy_log, optional feature) | none in the coverage index | Replace in a later change |
| winit (key event parsing) | Bevy bevy_winit dependency, not a bevy_input item | Key codes and logical keys (HFD-141) | External boundary: the host (browser KeyboardEvent code and key strings on wasm-gc, SDL3 or the native host on native) parses raw key events; HFD-141 states only the bevy_winit conversion of an already parsed event (crates/bevy_winit/src/converters.rs:18). Not pinned here |
| sysinfo | 0.39.5 (bevy_diagnostic, optional) | System information diagnostics | Host extern on native (C FFI over /proc, Win32, mach); none on wasm-gc |
| const-fnv1a-hash | 1.1.0 (bevy_diagnostic) | Diagnostic paths | Port in MoonBit (FNV-1a 64) |
| atomic-waker | 1 (bevy_diagnostic) | none observable | Replace (single thread) |
| gilrs | 0.11.0 (bevy_gilrs) | Host gamepad backend events, Host gamepad state ownership, Rumble playback | Host extern on native; Jenevelle bridge op on wasm-gc (gap); source not pinned |

## Bridge ops by requirement

Requirements not listed need no bridge op (host-free, native and wasm-gc). Op names are those of docs/jenevelle-wasm-gc/WIRING-GAPS.md.

| Requirement | Capability | Bridge ops |
| --- | --- | --- |
| HFD-140 Keyboard input to button state | input-devices | canvas_add_key_listener (KeyboardEvent code, key, repeat and text), canvas_remove_listener; window blur for focus lost is a bridge gap (design.md). |
| HFD-141 Key codes and logical keys | input-devices | canvas_add_key_listener (KeyboardEvent code and key strings). |
| HFD-142 Mouse buttons motion and wheel | input-devices | canvas_add_pointer_listener (PointerEvent button, movementX and movementY), canvas_request_pointer_lock, canvas_exit_pointer_lock, canvas_pointer_lock_active; wheel events are a bridge gap (design.md). |
| HFD-144 Touch records | input-devices | canvas_add_pointer_listener (PointerEvent pointerType touch, pointerId, pressure). |
| HFD-146 Gesture messages | input-devices | none in ABI v3: gesture events are a bridge gap (design.md); wasm-gc emits no gesture messages, as Bevy on the web. |
| HFD-155 Host gamepad backend events | input-gilrs | none in ABI v3: navigator.getGamepads polling is a bridge gap (design.md); native uses a host extern. |
| HFD-157 Rumble playback | input-gilrs | none in ABI v3: Gamepad vibrationActuator is a bridge gap (design.md). |
| HFD-162 Frame time diagnostics | diagnostics | raf_request (frame timestamp) on wasm-gc; native uses the host monotonic clock. |
| HFD-164 Logging diagnostics | diagnostics | none in ABI v3 for the wasm-gc console sink: console logging is a bridge gap (design.md). |
| HFD-165 System information diagnostics | diagnostics | none: native uses a host extern for process and memory statistics; wasm-gc needs only the console sink gap. |
| HFD-166 Log plugin levels and filters | logging | none in ABI v3 for the wasm-gc console sink: console logging is a bridge gap (design.md); native writes to stderr. |

## Bridge gaps

Ops the ABI v3 bridge does not have (WIRING-GAPS.md op table, 123 ops). Council ruling Q3 (run/council/DECISIONS.md) moves them to the separate hearth-bridge-ops change (HBR); this change does not edit it. No requirement here needs 2D canvas ops, which ruling Q4 dropped (JWG-008).

| Proposed op | Web API | Needed by | Notes |
| --- | --- | --- | --- |
| window_add_focus_listener | Window blur and focus events | Keyboard input to button state | Delivers KeyboardFocusLost so keys do not stay stuck |
| canvas_add_wheel_listener | WheelEvent (deltaX, deltaY, deltaMode) | Mouse buttons motion and wheel, Accumulated mouse motion and scroll | deltaMode maps to line or pixel units |
| gamepad_poll_arena | navigator.getGamepads, gamepadconnected and gamepaddisconnected | Host gamepad backend events, Gamepad connection lifecycle | Writes ids, buttons and axes into an arena each frame |
| gamepad_vibrate | Gamepad.vibrationActuator.playEffect | Rumble playback | Optional: Bevy on the web logs an error for rumble; the op would exceed parity and needs owner approval |
| console_log_arena | console.debug, info, warn, error | Log plugin levels and filters, Logging diagnostics, System information diagnostics | Replaces tracing-wasm output |
| none (check only) | PointerEvent pointercancel and pressure | Touch records, Touches resource state | Confirm canvas_add_pointer_listener forwards pointercancel and pressure; otherwise add them |

## Rendering on wasm-gc

None of the nine crates renders. Frame time on wasm-gc comes from the raf_request callback timestamp (requirement Frame time diagnostics).
