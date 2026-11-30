///|
/// Pure MoonBit non-JS raw glue stubs for `src/browser` (`native`, `wasm`, `wasm-gc`).
/// Mirrors the reduced SelûneCraft-specific externs in `web_api_js.mbt`;
/// shared WebIDL stubs come directly from `hoskinson/jenevelle/src` (`@web`).

///|
priv struct RawNode {
  id : String
}

///|
type DomEvent = Unit

///|
fn raw_random_f64() -> Double {
  0.0
}

///|
fn raw_doc_visibility_state() -> String {
  "visible"
}

///|
fn raw_pointer_locked() -> Bool {
  false
}

///|
fn raw_win_set_interval(_ms : Int32, _cb : () -> Unit) -> Unit {
  ()
}

///|
fn raw_doc_get_node(_id : String) -> RawNode {
  { id: "", }
}

///|
fn raw_node_is_null(el : RawNode) -> Bool {
  el.id.length() == 0
}

///|
fn raw_node_eq(a : RawNode, b : RawNode) -> Bool {
  a.id == b.id && a.id.length() > 0
}

///|
fn raw_node_parent(_el : RawNode) -> RawNode {
  { id: "", }
}

///|
fn raw_node_children_len(_el : RawNode) -> Int32 {
  0
}

///|
fn raw_node_child_at(_el : RawNode, _idx : Int32) -> RawNode {
  { id: "", }
}

///|
fn raw_node_query_selector(_el : RawNode, _sel : String) -> RawNode {
  { id: "", }
}

///|
fn raw_node_tag_name(_el : RawNode) -> String {
  ""
}

///|
fn raw_node_get_id(el : RawNode) -> String {
  el.id
}

///|
fn raw_node_has_class(_el : RawNode, _cls : String) -> Bool {
  false
}

///|
fn raw_node_has_attr(_el : RawNode, _k : String) -> Bool {
  false
}

///|
fn raw_node_get_attr(_el : RawNode, _k : String) -> String {
  ""
}

///|
fn raw_node_set_style(_el : RawNode, _prop : String, _val : String) -> Unit {
  ()
}

///|
fn raw_node_focus(_el : RawNode) -> Unit {
  ()
}

///|
fn raw_node_dispatch_mousedown(
  _el : RawNode,
  _button : Int32,
  _shift : Bool,
) -> Bool {
  false
}

///|
fn raw_node_add_listener(
  _el : RawNode,
  _ev_type : String,
  _capture : Bool,
  _cb : (DomEvent) -> Unit,
) -> Unit {
  ()
}

///|
fn raw_win_add_listener(
  _ev_type : String,
  _capture : Bool,
  _cb : (DomEvent) -> Unit,
) -> Unit {
  ()
}

///|
fn raw_doc_add_listener(
  _ev_type : String,
  _capture : Bool,
  _cb : (DomEvent) -> Unit,
) -> Unit {
  ()
}

///|
fn raw_ev_target(_ev : DomEvent) -> RawNode {
  { id: "", }
}

///|
fn raw_ev_prevent_default(_ev : DomEvent) -> Unit {
  ()
}

///|
fn raw_ev_stop_propagation(_ev : DomEvent) -> Unit {
  ()
}

///|
fn raw_ev_stop_immediate_propagation(_ev : DomEvent) -> Unit {
  ()
}

///|
fn raw_ev_code(_ev : DomEvent) -> String {
  ""
}

///|
fn raw_ev_key(_ev : DomEvent) -> String {
  ""
}

///|
fn raw_ev_repeat(_ev : DomEvent) -> Bool {
  false
}

///|
fn raw_ev_shift_key(_ev : DomEvent) -> Bool {
  false
}

///|
fn raw_ev_ctrl_key(_ev : DomEvent) -> Bool {
  false
}

///|
fn raw_ev_meta_key(_ev : DomEvent) -> Bool {
  false
}

///|
fn raw_ev_alt_key(_ev : DomEvent) -> Bool {
  false
}

///|
fn raw_ev_button(_ev : DomEvent) -> Int32 {
  0
}

///|
fn raw_host_load_world_json(_json : String) -> Bool {
  false
}

///|
fn raw_host_enter_world(_request_lock : Bool) -> Unit {
  ()
}

///|
fn raw_host_stream_all() -> Unit {
  ()
}

///|
fn raw_host_open_screen(
  _name : String,
  _x : Int32,
  _y : Int32,
  _z : Int32,
) -> Unit {
  ()
}

///|
fn raw_host_close_screen() -> Unit {
  ()
}

///|
fn raw_host_audio_muted() -> Bool {
  false
}

///|
fn raw_expose_bridge(_name : String, _fn_ref : (String) -> String) -> Unit {
  ()
}

///|
fn raw_ev_is_composing(_ev : DomEvent) -> Bool {
  false
}

///|
fn raw_win_add_listener_h(
  _ev_type : String,
  _capture : Bool,
  _cb : (DomEvent) -> Unit,
) -> Int32 {
  0
}

///|
fn raw_doc_add_listener_h(
  _ev_type : String,
  _capture : Bool,
  _cb : (DomEvent) -> Unit,
) -> Int32 {
  0
}

///|
fn raw_node_add_listener_h(
  _el : RawNode,
  _ev_type : String,
  _capture : Bool,
  _cb : (DomEvent) -> Unit,
) -> Int32 {
  0
}

///|
fn raw_remove_listener_h(_id : Int32) -> Unit {
  ()
}

///|
fn raw_active_listener_count() -> Int32 {
  0
}

///|
fn raw_win_set_interval_h(_ms : Int32, _cb : () -> Unit) -> Int32 {
  0
}

///|
fn raw_win_clear_interval_h(_id : Int32) -> Unit {
  ()
}

///|
fn raw_active_interval_count() -> Int32 {
  0
}

///|
fn raw_node_set_inert(_el : RawNode, _inert : Bool) -> Unit {
  ()
}

///|
fn raw_active_element_is_editable() -> Bool {
  false
}

///|
fn raw_trigger_bytes_download(
  _filename : String,
  _mime : String,
  _data : Bytes,
) -> Bool {
  false
}

///|
fn raw_expose_async_bridge(
  _name : String,
  _fn_ref : (String, (String) -> Unit) -> Unit,
) -> Unit {
  ()
}

///|
fn raw_expose_bytes_bridge(
  _name : String,
  _fn_ref : (Bytes, String, (String) -> Unit) -> Unit,
) -> Unit {
  ()
}

///|
fn raw_expose_export_bridge(
  _name : String,
  _fn_ref : (String, (String, Bytes) -> Unit) -> Unit,
) -> Unit {
  ()
}

///|
fn raw_host_sync_loaded_world(
  _seed : String,
  _mode : String,
  _difficulty : String,
  _yaw : Double,
  _pitch : Double,
  _world_hash_hex : String,
) -> Unit {
  ()
}

///|
fn raw_host_unlock_audio_gesture() -> Unit {
  ()
}

///|
fn raw_host_show_pause_overlay(_as_title : Bool) -> Unit {
  ()
}

///|
fn raw_host_is_playing() -> Bool {
  false
}

///|
fn raw_host_is_session_active() -> Bool {
  false
}

///|
fn raw_host_set_session_active(_active : Bool) -> Unit {
  ()
}

///|
fn raw_host_clear_held_keys() -> Unit {
  ()
}

///|
fn raw_host_sync_resume_button(_has_saved : Bool) -> Unit {
  ()
}

///|
fn raw_host_is_container_open() -> Bool {
  false
}

///|
fn raw_host_request_pointer_lock() -> Unit {
  ()
}

///|
fn raw_host_exit_pointer_lock() -> Unit {
  ()
}

///|
fn raw_host_apply_settings(_settings_json : String) -> Unit {
  ()
}
