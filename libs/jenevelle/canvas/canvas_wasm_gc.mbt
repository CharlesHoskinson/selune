///|
/// Wasm-GC target `BrowserCanvasPort` adapter (`SWB3-001`, `SWB3-002`).
/// Defaults strictly to headless mode (`NotBootstrapped`) until explicit bootstrap,
/// exposing identical public `.mbti` to `native` and `js`.

///|
pub struct BrowserCanvasPort {
  priv canvas_id : String
  priv mut bootstrapped : Bool
  priv mut disposed : Bool
}

///|
pub fn BrowserCanvasPort::new_headless(canvas_id : String) -> BrowserCanvasPort {
  { canvas_id, bootstrapped: false, disposed: false }
}

///|
pub fn BrowserCanvasPort::bootstrap(self : BrowserCanvasPort) -> Unit {
  if !self.disposed {
    self.bootstrapped = true
  }
}

///|
pub impl CanvasPort for BrowserCanvasPort with is_live(self) {
  self.bootstrapped && !self.disposed
}

///|
pub impl CanvasPort for BrowserCanvasPort with apply_backing_size(
  self,
  _w,
  _h,
) {
  if self.disposed {
    return Err(Disposed)
  }
  if !self.bootstrapped {
    return Err(NotBootstrapped)
  }
  Err(HostUnavailable("wasm-gc host handle not attached: " + self.canvas_id))
}

///|
pub impl CanvasPort for BrowserCanvasPort with request_raf(self, _cb) {
  if self.disposed {
    return Err(Disposed)
  }
  if !self.bootstrapped {
    return Err(NotBootstrapped)
  }
  Err(HostUnavailable("wasm-gc rAF bridge not attached"))
}

///|
pub impl CanvasPort for BrowserCanvasPort with cancel_raf(_self, _id) {
  ()
}

///|
pub impl CanvasPort for BrowserCanvasPort with request_pointer_lock(self) {
  if self.disposed {
    return Err(Disposed)
  }
  if !self.bootstrapped {
    return Err(NotBootstrapped)
  }
  Err(HostUnavailable("wasm-gc pointer lock not attached"))
}

///|
pub impl CanvasPort for BrowserCanvasPort with exit_pointer_lock(_self) {
  ()
}

///|
pub impl CanvasPort for BrowserCanvasPort with dispose_port(self) {
  self.disposed = true
  self.bootstrapped = false
}

///|
pub fn host_is_browser() -> Bool {
  false
}

///|
pub fn host_now_ms() -> Double {
  0.0
}

///|
pub fn host_window_width() -> Int {
  1280
}

///|
pub fn host_window_height() -> Int {
  720
}

///|
pub fn host_window_dpr() -> Double {
  1.0
}

///|
pub fn host_query_param(_name : String) -> String {
  ""
}

///|
pub fn host_storage_get(_key : String) -> String {
  ""
}

///|
pub fn host_storage_set(_key : String, _val : String) -> Unit {
  ()
}

///|
pub fn host_el_set_text(_id : String, _text : String) -> Unit {
  ()
}

///|
pub fn host_el_set_hidden(_id : String, _hidden : Bool) -> Unit {
  ()
}

///|
pub fn host_el_set_attr(_id : String, _attr : String, _val : String) -> Unit {
  ()
}

///|
pub fn host_el_set_disabled(_id : String, _disabled : Bool) -> Unit {
  ()
}

///|
pub fn host_on_click(_id : String, _cb : () -> Unit) -> Unit {
  ()
}

///|
pub fn host_on_key_down(_cb : (String) -> Unit) -> Unit {
  ()
}

///|
pub fn host_on_key_up(_cb : (String) -> Unit) -> Unit {
  ()
}

///|
pub fn host_on_blur(_cb : () -> Unit) -> Unit {
  ()
}

///|
pub fn host_on_resize(_cb : (Int, Int, Double) -> Unit) -> Unit {
  ()
}

///|
pub fn host_on_pointer_down(
  _canvas_id : String,
  _cb : (Int, Double, Double) -> Unit,
) -> Unit {
  ()
}

///|
pub fn host_on_pointer_up(_cb : () -> Unit) -> Unit {
  ()
}

///|
pub fn host_on_pointer_move(
  _canvas_id : String,
  _cb : (Double, Double, Double, Double, Bool) -> Unit,
) -> Unit {
  ()
}

///|
pub fn host_set_interval(_ms : Int, _cb : () -> Unit) -> Int {
  0
}

///|
pub fn host_clear_interval(_id : Int) -> Unit {
  ()
}

///|
pub fn host_update_render_stats(
  _draw_calls : Int,
  _packed_subchunks : Int,
  _packed_draws : Int,
  _use_packed : Bool,
  _frames_rendered : Int,
) -> Unit {
  ()
}

///|
pub fn host_el_append_child(
  _parent_id : String,
  _tag : String,
  _id : String,
  _class_name : String,
  _text : String,
) -> Unit {
  ()
}

///|
pub fn host_el_set_class(
  _id : String,
  _class_name : String,
  _enabled : Bool,
) -> Unit {
  ()
}

///|
pub fn host_el_set_bg_color(_id : String, _color : String) -> Unit {
  ()
}

///|
pub fn host_on_wheel(_cb : (Double) -> Unit) -> Unit {
  ()
}

///|
pub fn host_expose_runtime_bridge(
  _is_playing_fn : () -> Bool,
  _enable_v3_fn : (Bool) -> Bool,
  _get_state_json_fn : () -> String,
  _get_yaw_fn : () -> Double,
  _get_pitch_fn : () -> Double,
  _select_slot_fn : (Int) -> Int,
  _is_chunk_pending_fn : (Int, Int) -> Bool,
  _break_block_fn : () -> Int,
  _place_block_fn : () -> Int,
  _load_chunk_fn : (Int, Int, (Bool, Double, Bytes) -> Unit) -> Unit,
  _save_world_fn : ((Int) -> Unit) -> Unit,
) -> Unit {
  ()
}
