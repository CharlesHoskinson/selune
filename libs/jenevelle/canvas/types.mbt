///|
/// Jenevelle v3 Canvas, Input Ownership Epoch, Monotonic Frame Clock, Pointer Lock,
/// Bounded DPR Resize, and 64-bit Coordinate Helpers (`SWB3-001`, `SWB3-007`..`SWB3-010`).
/// Identical public `.mbti` across `native`, `js`, and `wasm-gc`.

///|
pub const CANVAS_MAX_BACKING_DIM : Int = 4096

///|
pub const CANVAS_MIN_DPR : Double = 0.5

///|
pub const CANVAS_MAX_DPR : Double = 4.0

///|
pub const CANVAS_DEFAULT_MAX_DT_MS : Double = 100.0

///|
#derive(Eq, Debug)
pub(all) enum InputOwner {
  Canvas
  UnlockedDrag
  Menu
}

///|
#derive(Eq, Debug)
pub(all) enum PointerLockState {
  Unlocked
  Pending(Int)
  Locked
}

///|
#derive(Eq, Debug)
pub(all) struct ViewportSnapshot {
  css_width : Int
  css_height : Int
  dpr : Double
  backing_width : Int
  backing_height : Int
  snapshot_id : Int
}

///|
#derive(Eq, Debug)
pub(all) struct FrameTick {
  now_ms : Double
  dt_ms : Double
  seq : Int
}

///|
#derive(Eq, Debug)
pub(all) struct BackingPoint {
  x : Double
  y : Double
  snapshot_id : Int
}

///|
#derive(Eq, Debug)
pub(all) struct Coord64 {
  x : Int64
  y : Int
  z : Int64
}

///|
#derive(Eq, Debug)
pub(all) enum InputEvent {
  KeyDown(String)
  KeyUp(String)
  PointerDown(button~ : Int, css_x~ : Double, css_y~ : Double, trusted~ : Bool)
  PointerUp(button~ : Int)
  PointerMove(
    css_x~ : Double,
    css_y~ : Double,
    dx~ : Double,
    dy~ : Double,
    locked~ : Bool,
  )
  PointerLockGranted(epoch~ : Int)
  PointerLockDenied(epoch~ : Int)
  PointerLockLost
  MenuOpened
  MenuClosed
  FocusLost
  EscapePressed
}

///|
#derive(Eq, Debug)
pub(all) enum CanvasError {
  NotBootstrapped
  Disposed
  InvalidViewport(String)
  StaleEpoch(expected~ : Int, actual~ : Int)
  FrameAlreadyPending
  HostUnavailable(String)
}

///|
/// Host-agnostic Canvas/Input/rAF port implemented by `MockCanvasPort`, JS browser
/// adapter, and Wasm-GC ABI v3 adapter (`SWB3-001`, `SWB3-007`..`SWB3-010`).
pub(open) trait CanvasPort {
  is_live(Self) -> Bool
  apply_backing_size(Self, Int, Int) -> Result[Unit, CanvasError]
  request_raf(Self, (Double) -> Unit) -> Result[Int, CanvasError]
  cancel_raf(Self, Int) -> Unit
  request_pointer_lock(Self) -> Result[Unit, CanvasError]
  exit_pointer_lock(Self) -> Unit
  dispose_port(Self) -> Unit
}

///|
/// Exact mathematical floor division for signed 64-bit coordinates (negative-safe).
pub fn floor_div_i64(n : Int64, d : Int64) -> Int64 {
  if d <= 0L {
    return 0L
  }
  let q = n / d
  let r = n % d
  if r < 0L {
    q - 1L
  } else {
    q
  }
}

///|
/// Exact mathematical Euclidean modulo `[0, d)` for signed 64-bit coordinates.
pub fn floor_mod_i64(n : Int64, d : Int64) -> Int64 {
  if d <= 0L {
    return 0L
  }
  let r = n % d
  if r < 0L {
    r + d
  } else {
    r
  }
}

///|
/// Maps signed 64-bit world block coordinates `(wx, wz)` to chunk coordinates (16x16).
pub fn world_to_chunk_i64(wx : Int64, wz : Int64) -> (Int64, Int64) {
  (floor_div_i64(wx, 16L), floor_div_i64(wz, 16L))
}

///|
/// Maps signed 64-bit chunk coordinates `(cx, cz)` to OPFS 32x32 region coordinates.
pub fn chunk_to_region_i64(cx : Int64, cz : Int64) -> (Int64, Int64) {
  (floor_div_i64(cx, 32L), floor_div_i64(cz, 32L))
}

///|
/// Maps signed 64-bit world block coordinates `(wx, wz)` to local `[0..15]` chunk offsets.
pub fn chunk_local_i64(wx : Int64, wz : Int64) -> (Int, Int) {
  (floor_mod_i64(wx, 16L).to_int(), floor_mod_i64(wz, 16L).to_int())
}

///|
/// Computes a bounded canonical `ViewportSnapshot` (`SWB3-010`).
/// Rejects zero/negative/NaN/Inf CSS sizes or backing dimensions exceeding `CANVAS_MAX_BACKING_DIM`.
pub fn compute_viewport_snapshot(
  css_width : Int,
  css_height : Int,
  raw_dpr : Double,
  next_snapshot_id : Int,
) -> Result[ViewportSnapshot, CanvasError] {
  if css_width <= 0 || css_height <= 0 {
    return Err(InvalidViewport("non-positive css viewport dimensions"))
  }
  if raw_dpr.is_nan() || raw_dpr.is_inf() || raw_dpr <= 0.0 {
    return Err(InvalidViewport("invalid device pixel ratio"))
  }
  let dpr = if raw_dpr < CANVAS_MIN_DPR {
    CANVAS_MIN_DPR
  } else if raw_dpr > CANVAS_MAX_DPR {
    CANVAS_MAX_DPR
  } else {
    raw_dpr
  }
  let bw_d = (css_width.to_double() * dpr + 0.5).floor()
  let bh_d = (css_height.to_double() * dpr + 0.5).floor()
  if bw_d < 1.0 ||
    bh_d < 1.0 ||
    bw_d > CANVAS_MAX_BACKING_DIM.to_double() ||
    bh_d > CANVAS_MAX_BACKING_DIM.to_double() {
    return Err(InvalidViewport("backing dimensions out of bounds"))
  }
  Ok({
    css_width,
    css_height,
    dpr,
    backing_width: bw_d.to_int(),
    backing_height: bh_d.to_int(),
    snapshot_id: next_snapshot_id,
  })
}

///|
/// Projects CSS pointer coordinates `(css_x, css_y)` into backing pixels using one snapshot (`SWB3-010`).
pub fn ViewportSnapshot::css_to_backing(
  self : ViewportSnapshot,
  css_x : Double,
  css_y : Double,
) -> BackingPoint {
  let sx = if css_x.is_nan() || css_x.is_inf() {
    0.0
  } else if css_x < 0.0 {
    0.0
  } else if css_x > self.css_width.to_double() {
    self.css_width.to_double()
  } else {
    css_x
  }
  let sy = if css_y.is_nan() || css_y.is_inf() {
    0.0
  } else if css_y < 0.0 {
    0.0
  } else if css_y > self.css_height.to_double() {
    self.css_height.to_double()
  } else {
    css_y
  }
  let scale_x = self.backing_width.to_double() / self.css_width.to_double()
  let scale_y = self.backing_height.to_double() / self.css_height.to_double()
  { x: sx * scale_x, y: sy * scale_y, snapshot_id: self.snapshot_id }
}
