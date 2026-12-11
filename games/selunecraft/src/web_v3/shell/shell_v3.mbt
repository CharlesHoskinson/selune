///|
/// Pure-MoonBit Application Shell Foundation (`SWB3-002`, `SWB3-007`..`010`, `SWB3-065`).
/// Composes `hoskinson/jenevelle/canvas`, `hoskinson/jenevelle/wasm_bridge/arena`,
/// `web_v3/atlas`, and `web_v3/hud` to retire `games/selunecraft/web/main.js`'s
/// boot, input arbitration, rAF clock, DPR resize, and zero-alloc frame lifecycle.

///|
pub struct ShellV3 {
  priv canvas_ctrl : @canvas.CanvasController
  priv arena : @arena.StagingArena
  priv atlas : @atlas_v3.AtlasV3
  priv hud : @hud_v3.HudState
  priv mut bootstrapped : Bool
  priv mut frame_count : Int
  priv mut max_frame_allocs : Int
  priv mut last_tick : @canvas.FrameTick?
}

///|
/// Creates a strictly headless shell (`SWB3-002`: zero browser/GPU/DOM side effects until `bootstrap`).
pub fn ShellV3::new_headless(
  css_width? : Int = 1280,
  css_height? : Int = 720,
  dpr? : Double = 1.0,
  arena_bytes? : Int = @arena.ARENA_DEFAULT_BYTES,
) -> Result[ShellV3, String] {
  let canvas_ctrl = match
    @canvas.CanvasController::new(css_width~, css_height~, dpr~) {
    Ok(c) => c
    Err(_) => return Err("failed to initialize CanvasController")
  }
  let arena = match @arena.StagingArena::init(capacity_bytes=arena_bytes) {
    Ok(a) => a
    Err(_) => return Err("failed to initialize StagingArena")
  }
  Ok({
    canvas_ctrl,
    arena,
    atlas: @atlas_v3.AtlasV3::build(),
    hud: @hud_v3.HudState::new(),
    bootstrapped: false,
    frame_count: 0,
    max_frame_allocs: 0,
    last_tick: None,
  })
}

///|
pub fn ShellV3::is_bootstrapped(self : ShellV3) -> Bool {
  self.bootstrapped
}

///|
pub fn ShellV3::frame_count(self : ShellV3) -> Int {
  self.frame_count
}

///|
pub fn ShellV3::max_frame_allocs(self : ShellV3) -> Int {
  self.max_frame_allocs
}

///|
pub fn ShellV3::last_tick(self : ShellV3) -> @canvas.FrameTick? {
  self.last_tick
}

///|
pub fn ShellV3::controller(self : ShellV3) -> @canvas.CanvasController {
  self.canvas_ctrl
}

///|
pub fn ShellV3::arena(self : ShellV3) -> @arena.StagingArena {
  self.arena
}

///|
pub fn ShellV3::atlas(self : ShellV3) -> @atlas_v3.AtlasV3 {
  self.atlas
}

///|
pub fn ShellV3::hud(self : ShellV3) -> @hud_v3.HudState {
  self.hud
}

///|
/// Explicit browser bootstrap (`SWB3-002`): verifies `port.is_live()`, applies initial
/// viewport backing size, and stages the `256x256` RGBA8 atlas into `StagingArena`.
pub fn ShellV3::bootstrap(
  self : ShellV3,
  port : &@canvas.CanvasPort,
) -> Result[Int, String] {
  if self.canvas_ctrl.is_disposed() || self.arena.is_disposed() {
    return Err("shell already disposed")
  }
  if !port.is_live() {
    return Err("canvas port not bootstrapped")
  }
  let vp = self.canvas_ctrl.viewport()
  match port.apply_backing_size(vp.backing_width, vp.backing_height) {
    Err(_) => return Err("failed to apply initial backing viewport size")
    Ok(_) => ()
  }
  let staged_bytes = match self.atlas.stage_atlas_into_arena(self.arena) {
    Ok(n) => n
    Err(_) => return Err("failed to stage voxel atlas into StagingArena")
  }
  self.bootstrapped = true
  Ok(staged_bytes)
}

///|
/// Schedules one pending animation frame and executes `on_step(tick, look_dx, look_dy)`
/// inside a zero-alloc `StagingArena` frame window (`SWB3-008`, `SWB3-018`).
pub fn ShellV3::schedule_next_frame(
  self : ShellV3,
  port : &@canvas.CanvasPort,
  on_step : (@canvas.FrameTick, Double, Double) -> Unit,
) -> Result[Int, @canvas.CanvasError] {
  if !self.bootstrapped {
    return Err(NotBootstrapped)
  }
  self.canvas_ctrl.schedule_frame(port, fn(tick) {
    match self.arena.begin_frame() {
      Err(_) => return
      Ok(_) => ()
    }
    let (dx, dy) = self.canvas_ctrl.take_look_deltas()
    on_step(tick, dx, dy)
    let allocs = self.arena.end_frame()
    if allocs > self.max_frame_allocs {
      self.max_frame_allocs = allocs
    }
    self.frame_count = self.frame_count + 1
    self.last_tick = Some(tick)
  })
}

///|
pub fn ShellV3::dispatch_input(
  self : ShellV3,
  port : &@canvas.CanvasPort,
  ev : @canvas.InputEvent,
) -> Bool {
  if !self.bootstrapped {
    return false
  }
  self.canvas_ctrl.handle_input(port, ev)
}

///|
pub fn ShellV3::resize(
  self : ShellV3,
  port : &@canvas.CanvasPort,
  css_width : Int,
  css_height : Int,
  dpr : Double,
) -> Result[@canvas.ViewportSnapshot, @canvas.CanvasError] {
  if !self.bootstrapped {
    return Err(NotBootstrapped)
  }
  self.canvas_ctrl.resize(port, css_width, css_height, dpr)
}

///|
/// Disposes controller, port, and staging arena together (`SWB3-007`).
pub fn ShellV3::dispose(
  self : ShellV3,
  port : &@canvas.CanvasPort,
) -> Unit {
  self.bootstrapped = false
  self.canvas_ctrl.dispose(port)
  self.arena.dispose()
}
