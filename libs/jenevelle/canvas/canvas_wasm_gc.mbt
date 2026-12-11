///|
/// Wasm-GC target `BrowserCanvasPort` adapter (`SWB3-001`, `SWB3-002`, byte-identical `.mbti`).
/// Defaults strictly to headless mode (`NotBootstrapped`) until explicit `attach_wasm_bridge`
/// with a live `selune.web.v3` ABI v3 bridge instance and canvas handle.

///|
pub struct BrowserCanvasPort {
  priv canvas_id : String
  priv mut bootstrapped : Bool
  priv mut disposed : Bool
  priv mut wasm_inst : Int
  priv mut wasm_canvas : Int
  priv mut next_raf : Int
}

///|
pub fn BrowserCanvasPort::new_headless(canvas_id : String) -> BrowserCanvasPort {
  {
    canvas_id,
    bootstrapped: false,
    disposed: false,
    wasm_inst: 0,
    wasm_canvas: 0,
    next_raf: 1,
  }
}

///|
pub fn BrowserCanvasPort::bootstrap(self : BrowserCanvasPort) -> Unit {
  if !self.disposed {
    self.bootstrapped = true
  }
}

///|
pub fn BrowserCanvasPort::attach_wasm_bridge(
  self : BrowserCanvasPort,
  inst_id : Int,
  canvas_handle : Int,
) -> Unit {
  if !self.disposed && inst_id > 0 && canvas_handle > 0 {
    self.wasm_inst = inst_id
    self.wasm_canvas = canvas_handle
    self.bootstrapped = true
  }
}

///|
pub impl CanvasPort for BrowserCanvasPort with is_live(self) {
  self.bootstrapped && !self.disposed
}

///|
pub impl CanvasPort for BrowserCanvasPort with apply_backing_size(self, w, h) {
  if self.disposed {
    return Err(Disposed)
  }
  if !self.bootstrapped {
    return Err(NotBootstrapped)
  }
  if self.wasm_inst > 0 && self.wasm_canvas > 0 && w > 0 && h > 0 {
    return Ok(())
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
  if self.wasm_inst > 0 {
    let id = self.next_raf
    self.next_raf = self.next_raf + 1
    return Ok(id)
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
  if self.wasm_inst > 0 && self.wasm_canvas > 0 {
    return Ok(())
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
  self.wasm_inst = 0
  self.wasm_canvas = 0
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
pub fn host_perf_now_ms() -> Double {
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
pub fn host_storage_set_checked(_key : String, _val : String) -> Bool {
  true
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
pub fn host_el_clear_children(_id : String) -> Unit {
  ()
}

///|
pub fn host_el_get_value(_id : String) -> String {
  ""
}

///|
pub fn host_el_set_value(_id : String, _val : String) -> Unit {
  ()
}

///|
pub fn host_el_get_checked(_id : String) -> Bool {
  false
}

///|
pub fn host_el_set_checked(_id : String, _checked : Bool) -> Unit {
  ()
}

///|
pub fn host_on_click(_id : String, _cb : () -> Unit) -> Unit {
  ()
}

///|
pub fn host_on_input(_id : String, _cb : (String) -> Unit) -> Unit {
  ()
}

///|
pub fn host_on_change(_id : String, _cb : (String) -> Unit) -> Unit {
  ()
}

///|
pub fn host_on_checked_change(_id : String, _cb : (Bool) -> Unit) -> Unit {
  ()
}

///|
pub fn host_on_click_selector(
  _selector : String,
  _attr : String,
  _cb : (String, String) -> Unit,
) -> Unit {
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
pub fn host_on_pointer_lock_change(
  _canvas_id : String,
  _cb : (Bool) -> Unit,
) -> Unit {
  ()
}

///|
pub fn host_on_file_import(_input_id : String, _cb : (String) -> Unit) -> Unit {
  ()
}

///|
pub fn host_trigger_click(_id : String) -> Unit {
  ()
}

///|
pub fn host_download_text(_filename : String, _content : String) -> Unit {
  ()
}

///|
/// No canvas PNG capture on this target: always empty.
pub fn host_capture_canvas_png_data_url(_canvas_id : String) -> String {
  ""
}

///|
/// No browser debug-snap transport on this target.
pub fn host_save_debug_snap_payload(
  _base : String,
  _png_data_url : String,
  _json_text : String,
  on_done : (String) -> Unit,
) -> Unit {
  on_done("Saved state JSON (screenshot not available)")
}

///|
/// No canvas download on this target: always false.
pub fn host_capture_canvas_png_download(
  _canvas_id : String,
  _filename : String,
) -> Bool {
  false
}

///|
pub fn host_page_info_json() -> String {
  "{}"
}

///|
pub fn host_fetch_bytes(
  _url : String,
  on_done : (Bool, Bytes) -> Unit,
) -> Unit {
  on_done(false, Bytes::make(0, b'\x00'))
}

///|
pub fn host_fetch_text(
  _url : String,
  on_done : (Bool, String) -> Unit,
) -> Unit {
  on_done(false, "")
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
pub fn host_set_timeout(_ms : Int, _cb : () -> Unit) -> Int {
  0
}

///|
pub fn host_clear_timeout(_id : Int) -> Unit {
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
  _global_name : String,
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
  _dispatch_sync_fn : (String, String) -> String,
) -> Unit {
  ()
}

///|
pub fn host_bind_api_method(
  _global_name : String,
  _method_name : String,
  _op_name : String,
) -> Unit {
  ()
}

///|
pub fn host_bind_window_getter(
  _global_name : String,
  _prop_name : String,
  _op_name : String,
) -> Unit {
  ()
}

///|
pub fn host_cpu_cores() -> Int {
  0
}

///|
pub fn host_heap_used_kib() -> Int {
  -1
}

///|
pub fn host_heap_total_kib() -> Int {
  -1
}

///|
pub fn host_heap_limit_kib() -> Int {
  -1
}

///|
pub fn host_is_wasm_gc_preview() -> Bool {
  false
}

///|
pub fn host_request_pointer_lock_opts(
  _id : String,
  _unadjusted : Bool,
  _on_ok : () -> Unit,
  _on_err : (String) -> Unit,
) -> Int {
  0
}

///|
pub fn host_exit_pointer_lock() -> Bool {
  false
}

///|
pub fn host_is_pointer_locked(_id : String) -> Bool {
  false
}

///|
pub fn host_on_pointer_lock_error(_cb : () -> Unit) -> Unit {
  ()
}

///|
pub fn host_has_focus() -> Bool {
  true
}

///|
pub fn host_is_doc_hidden() -> Bool {
  false
}

///|
pub fn host_user_activation_active() -> Bool {
  false
}

///|
pub fn host_is_linux_platform() -> Bool {
  false
}

///|
pub fn host_el_focus(_id : String) -> Unit {
  ()
}

///|
pub fn host_blur_active_button(_canvas_id : String) -> Unit {
  ()
}

///|
pub fn host_active_element_is_editable() -> Bool {
  false
}

///|
pub fn host_active_element_id() -> String {
  ""
}

///|
pub fn host_active_element_in_hud(_canvas_id : String) -> Bool {
  false
}

///|
pub fn host_on_visibility_change(_cb : (Bool) -> Unit) -> Unit {
  ()
}

///|
pub fn host_on_pagehide(_cb : () -> Unit) -> Unit {
  ()
}

///|
pub fn host_on_focusin(_cb : () -> Unit) -> Unit {
  ()
}

///|
pub fn host_on_focusout(_cb : (Bool) -> Unit) -> Unit {
  ()
}

///|
pub fn host_queue_microtask(_cb : () -> Unit) -> Unit {
  ()
}

///|
pub fn host_on_pointer_down_full(
  _id : String,
  _cb : (Int, Int, Int, Double, Double, Bool, Bool) -> Unit,
) -> Unit {
  ()
}

///|
pub fn host_on_pointer_move_full(
  _id : String,
  _cb : (Int, Int, Double, Double, Double, Double, Bool, Bool) -> Unit,
) -> Unit {
  ()
}

///|
pub fn host_on_pointer_up_full(_cb : (Int, Int, Bool) -> Unit) -> Unit {
  ()
}

///|
pub fn host_on_pointer_cancel(_cb : (Int) -> Unit) -> Unit {
  ()
}

///|
pub fn host_on_lost_pointer_capture(_id : String, _cb : (Int) -> Unit) -> Unit {
  ()
}

///|
pub fn host_set_pointer_capture(_id : String, _pid : Int) -> Bool {
  false
}

///|
pub fn host_release_pointer_capture(_id : String, _pid : Int) -> Unit {
  ()
}

///|
pub fn host_on_key_down_capture(
  _cb : (String, Bool, Bool, Bool, Bool) -> Bool,
) -> Unit {
  ()
}

///|
pub fn host_on_key_down_ex(
  _cb : (String, Bool, Bool, Bool, Bool) -> Bool,
) -> Unit {
  ()
}

///|
pub fn host_el_set_svg_markup(_id : String, _markup : String) -> Unit {
  ()
}

///|
pub fn host_el_set_pixel_icon(
  _id : String,
  _rgba : Bytes,
  _w : Int,
  _h : Int,
) -> Unit {
  ()
}

///|
pub fn host_el_set_style_prop(
  _id : String,
  _prop : String,
  _val : String,
) -> Unit {
  ()
}

///|
pub fn host_on_parent_exit_request(_on_req : (String, Bool) -> Unit) -> Unit {
  ()
}

///|
pub fn host_call_mbt_async(
  _method_name : String,
  _arg_json : String,
  _on_done : (Bool, String) -> Unit,
) -> Unit {
  ()
}

///|
pub fn host_post_parent_exit_ready(
  _req_id_json : String,
  _outcome : String,
  _saved : Bool,
  _save_rev : Int,
  _err : String,
) -> Unit {
  ()
}
