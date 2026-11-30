///|
/// GENERATED FILE — DO NOT EDIT BY HAND.
/// Source: `libs/jenevelle/idl/jenevelle.webidl`
/// Generator: `libs/jenevelle/codegen` (`SWB-001`, `SWB-002`, `SWB-022`).

///|
#derive(Eq, Debug)
pub struct DomEl {
  priv handle : Int
}

///|
fn dom_el_from_handle(handle : Int) -> DomEl? {
  if handle > 0 {
    Some({ handle, })
  } else {
    None
  }
}

///|
#derive(Eq, Debug)
pub struct AudioContext {
  priv handle : Int
}

///|
fn audio_context_from_handle(handle : Int) -> AudioContext? {
  if handle > 0 {
    Some({ handle, })
  } else {
    None
  }
}

///|
#derive(Eq, Debug)
pub struct OscillatorNode {
  priv handle : Int
}

///|
fn oscillator_node_from_handle(handle : Int) -> OscillatorNode? {
  if handle > 0 {
    Some({ handle, })
  } else {
    None
  }
}

///|
#derive(Eq, Debug)
pub struct GainNode {
  priv handle : Int
}

///|
fn gain_node_from_handle(handle : Int) -> GainNode? {
  if handle > 0 {
    Some({ handle, })
  } else {
    None
  }
}

///|
#derive(Eq, Debug)
pub struct StereoPannerNode {
  priv handle : Int
}

///|
fn stereo_panner_node_from_handle(handle : Int) -> StereoPannerNode? {
  if handle > 0 {
    Some({ handle, })
  } else {
    None
  }
}

///|
#derive(Eq, Debug)
pub struct AudioDestinationNode {
  priv handle : Int
}

///|
fn audio_destination_node_from_handle(handle : Int) -> AudioDestinationNode? {
  if handle > 0 {
    Some({ handle, })
  } else {
    None
  }
}

///|
pub fn is_browser() -> Bool {
  false
}

///|
pub fn now_ms() -> Double {
  0.0
}

///|
pub fn set_timeout(cb : () -> Unit, delay_ms : Int) -> Int {
  ignore(cb)
  ignore(delay_ms)
  0
}

///|
pub fn clear_timeout(timer_id : Int) -> Unit {
  ignore(timer_id)
}

///|
pub fn request_animation_frame(cb : (Double) -> Unit) -> Int {
  ignore(cb)
  0
}

///|
pub fn cancel_animation_frame(raf_id : Int) -> Unit {
  ignore(raf_id)
}

///|
pub fn queue_microtask(cb : () -> Unit) -> Unit {
  ignore(cb)
}

///|
pub fn microtask_supported() -> Bool {
  false
}

///|
pub fn random_hex() -> String {
  ""
}

///|
pub fn storage_read_tagged(key : String) -> String {
  ignore(key)
  "U"
}

///|
pub fn storage_write_code(key : String, value : String) -> Int {
  ignore(key)
  ignore(value)
  3
}

///|
pub fn storage_remove_code(key : String) -> Int {
  ignore(key)
  3
}

///|
pub fn storage_len() -> Int {
  -1
}

///|
pub fn storage_key(index : Int) -> String? {
  ignore(index)
  None
}

///|
pub fn web_lock_supported() -> Bool {
  false
}

///|
pub fn web_lock_request(
  name : String,
  cb : (Result[Unit, TargetError]) -> Unit,
) -> AbortHandle {
  ignore(name)
  cb(Err(UnsupportedTarget("web_lock_request")))
  AbortHandle::noop()
}

///|
pub fn dom_head() -> DomEl? {
  dom_el_from_handle(0)
}

///|
pub fn dom_body() -> DomEl? {
  dom_el_from_handle(0)
}

///|
pub fn dom_get(id : String) -> DomEl? {
  ignore(id)
  dom_el_from_handle(0)
}

///|
pub fn dom_exists(id : String) -> Bool {
  ignore(id)
  false
}

///|
pub fn dom_create(tag : String) -> DomEl? {
  ignore(tag)
  dom_el_from_handle(0)
}

///|
pub fn dom_create_text(text : String) -> DomEl? {
  ignore(text)
  dom_el_from_handle(0)
}

///|
pub fn dom_release(el : DomEl) -> Unit {
  ignore(el)
}

///|
pub fn el_set_text(el : DomEl, text : String) -> Bool {
  ignore(el)
  ignore(text)
  false
}

///|
pub fn el_get_text(el : DomEl) -> String {
  ignore(el)
  ""
}

///|
pub fn el_set_class(el : DomEl, cls : String) -> Bool {
  ignore(el)
  ignore(cls)
  false
}

///|
pub fn el_set_attr(el : DomEl, name : String, value : String) -> Bool {
  ignore(el)
  ignore(name)
  ignore(value)
  false
}

///|
pub fn el_remove_attr(el : DomEl, name : String) -> Bool {
  ignore(el)
  ignore(name)
  false
}

///|
pub fn el_get_attr(el : DomEl, name : String) -> String? {
  ignore(el)
  ignore(name)
  None
}

///|
pub fn el_set_prop_str(el : DomEl, name : String, value : String) -> Bool {
  ignore(el)
  ignore(name)
  ignore(value)
  false
}

///|
pub fn el_get_prop_str(el : DomEl, name : String) -> String {
  ignore(el)
  ignore(name)
  ""
}

///|
pub fn el_set_prop_bool(el : DomEl, name : String, value : Bool) -> Bool {
  ignore(el)
  ignore(name)
  ignore(value)
  false
}

///|
pub fn el_get_prop_bool(el : DomEl, name : String) -> Bool {
  ignore(el)
  ignore(name)
  false
}

///|
pub fn el_append_child(parent : DomEl, child : DomEl) -> Bool {
  ignore(parent)
  ignore(child)
  false
}

///|
pub fn el_insert_before(
  parent : DomEl,
  child : DomEl,
  reference : DomEl?,
) -> Bool {
  ignore(parent)
  ignore(child)
  ignore(reference)
  false
}

///|
pub fn el_remove_child(parent : DomEl, child : DomEl) -> Bool {
  ignore(parent)
  ignore(child)
  false
}

///|
pub fn el_parent(el : DomEl) -> DomEl? {
  ignore(el)
  dom_el_from_handle(0)
}

///|
pub fn el_child_count(el : DomEl) -> Int {
  ignore(el)
  0
}

///|
pub fn el_child_at(el : DomEl, index : Int) -> DomEl? {
  ignore(el)
  ignore(index)
  dom_el_from_handle(0)
}

///|
pub fn el_node_type(el : DomEl) -> Int {
  ignore(el)
  0
}

///|
pub fn el_tag_name(el : DomEl) -> String {
  ignore(el)
  ""
}

///|
pub fn el_is_connected(el : DomEl) -> Bool {
  ignore(el)
  false
}

///|
pub fn el_matches_doc_id(el : DomEl, id : String) -> Bool {
  ignore(el)
  ignore(id)
  false
}

///|
pub fn el_attr_names_json(el : DomEl) -> String {
  ignore(el)
  "[]"
}

///|
pub fn el_same(a : DomEl, b : DomEl) -> Bool {
  ignore(a)
  ignore(b)
  false
}

///|
pub fn el_canonical(el : DomEl) -> DomEl? {
  ignore(el)
  dom_el_from_handle(0)
}

///|
pub fn el_remove(el : DomEl) -> Unit {
  ignore(el)
}

///|
pub fn el_click(el : DomEl) -> Unit {
  ignore(el)
}

///|
pub fn el_focus(el : DomEl) -> Unit {
  ignore(el)
}

///|
pub fn el_blur(el : DomEl) -> Unit {
  ignore(el)
}

///|
pub fn el_set_selection(
  el : DomEl,
  start : Int,
  end : Int,
  backward : Bool,
) -> Bool {
  ignore(el)
  ignore(start)
  ignore(end)
  ignore(backward)
  false
}

///|
pub fn el_set_selection_dir(
  el : DomEl,
  start : Int,
  end : Int,
  direction : String,
) -> Bool {
  ignore(el)
  ignore(start)
  ignore(end)
  ignore(direction)
  false
}

///|
pub fn el_get_selection_start(el : DomEl) -> Int {
  ignore(el)
  -1
}

///|
pub fn el_get_selection_end(el : DomEl) -> Int {
  ignore(el)
  -1
}

///|
pub fn el_get_selection_direction(el : DomEl) -> String {
  ignore(el)
  "forward"
}

///|
pub fn el_scroll_into_view(el : DomEl, smooth : Bool) -> Unit {
  ignore(el)
  ignore(smooth)
}

///|
pub fn el_measure_rect_json(el : DomEl) -> String {
  ignore(el)
  ""
}

///|
pub fn el_show_modal(el : DomEl) -> Bool {
  ignore(el)
  false
}

///|
pub fn el_close_dialog(el : DomEl) -> Unit {
  ignore(el)
}

///|
pub fn el_show_popover(el : DomEl) -> Bool {
  ignore(el)
  false
}

///|
pub fn el_hide_popover(el : DomEl) -> Unit {
  ignore(el)
}

///|
pub fn doc_active_element() -> DomEl? {
  dom_el_from_handle(0)
}

///|
pub fn canvas_create(width : Int, height : Int) -> DomEl? {
  ignore(width)
  ignore(height)
  dom_el_from_handle(0)
}

///|
pub fn canvas_resize(el : DomEl, width : Int, height : Int) -> Bool {
  ignore(el)
  ignore(width)
  ignore(height)
  false
}

///|
pub fn el_add_event_listener(
  el : DomEl,
  event_type : String,
  capture : Bool,
  passive : Bool,
  cb : (String) -> Bool,
) -> Int {
  ignore(el)
  ignore(event_type)
  ignore(capture)
  ignore(passive)
  ignore(cb)
  0
}

///|
pub fn doc_add_event_listener(
  event_type : String,
  capture : Bool,
  passive : Bool,
  cb : (DomEl?, String) -> Bool,
) -> Int {
  ignore(event_type)
  ignore(capture)
  ignore(passive)
  ignore(cb)
  0
}

///|
pub fn el_remove_event_listener(listener_id : Int) -> Unit {
  ignore(listener_id)
}

///|
pub fn window_scroll_to(x : Int, y : Int) -> Unit {
  ignore(x)
  ignore(y)
}

///|
pub fn history_push_state(url : String) -> Bool {
  ignore(url)
  false
}

///|
pub fn history_replace_state(url : String) -> Bool {
  ignore(url)
  false
}

///|
pub fn location_href() -> String {
  ""
}

///|
pub fn location_origin() -> String {
  ""
}

///|
pub fn window_on_popstate(cb : (String) -> Unit) -> Int {
  ignore(cb)
  0
}

///|
pub fn window_on_storage(cb : (String, String) -> Unit) -> Int {
  ignore(cb)
  0
}

///|
pub fn window_remove_listener(listener_id : Int) -> Unit {
  ignore(listener_id)
}

///|
pub fn media_query_matches(query : String) -> Bool {
  ignore(query)
  false
}

///|
pub fn media_query_subscribe(query : String, cb : (Bool) -> Unit) -> Int {
  ignore(query)
  ignore(cb)
  0
}

///|
pub fn media_query_unsubscribe(listener_id : Int) -> Unit {
  ignore(listener_id)
}

///|
pub fn audio_unlock_supported() -> Bool {
  false
}

///|
pub fn audio_context_create() -> AudioContext? {
  audio_context_from_handle(0)
}

///|
pub fn audio_context_state(ctx : AudioContext) -> String {
  ignore(ctx)
  ""
}

///|
pub fn audio_context_current_time(ctx : AudioContext) -> Double {
  ignore(ctx)
  0.0
}

///|
pub fn audio_context_destination(ctx : AudioContext) -> AudioDestinationNode? {
  ignore(ctx)
  audio_destination_node_from_handle(0)
}

///|
pub fn audio_context_resume(
  ctx : AudioContext,
  cb : (Result[Unit, TargetError]) -> Unit,
) -> AbortHandle {
  ignore(ctx)
  cb(Err(UnsupportedTarget("audio_context_resume")))
  AbortHandle::noop()
}

///|
pub fn audio_context_create_oscillator(ctx : AudioContext) -> OscillatorNode? {
  ignore(ctx)
  oscillator_node_from_handle(0)
}

///|
pub fn audio_context_create_gain(ctx : AudioContext) -> GainNode? {
  ignore(ctx)
  gain_node_from_handle(0)
}

///|
pub fn audio_context_create_stereo_panner(
  ctx : AudioContext,
) -> StereoPannerNode? {
  ignore(ctx)
  stereo_panner_node_from_handle(0)
}

///|
pub fn oscillator_set_frequency(
  osc : OscillatorNode,
  freq_hz : Double,
) -> Bool {
  ignore(osc)
  ignore(freq_hz)
  false
}

///|
pub fn gain_set_value(gain : GainNode, value : Double) -> Bool {
  ignore(gain)
  ignore(value)
  false
}

///|
pub fn stereo_panner_set_pan(panner : StereoPannerNode, pan : Double) -> Bool {
  ignore(panner)
  ignore(pan)
  false
}

///|
pub fn oscillator_connect_gain(osc : OscillatorNode, dst : GainNode) -> Bool {
  ignore(osc)
  ignore(dst)
  false
}

///|
pub fn gain_connect_panner(gain : GainNode, dst : StereoPannerNode) -> Bool {
  ignore(gain)
  ignore(dst)
  false
}

///|
pub fn gain_connect_destination(
  gain : GainNode,
  dst : AudioDestinationNode,
) -> Bool {
  ignore(gain)
  ignore(dst)
  false
}

///|
pub fn panner_connect_destination(
  panner : StereoPannerNode,
  dst : AudioDestinationNode,
) -> Bool {
  ignore(panner)
  ignore(dst)
  false
}

///|
pub fn oscillator_start(osc : OscillatorNode) -> Bool {
  ignore(osc)
  false
}

///|
pub fn oscillator_stop_at(osc : OscillatorNode, when_sec : Double) -> Bool {
  ignore(osc)
  ignore(when_sec)
  false
}

///|
pub fn audio_context_release(ctx : AudioContext) -> Unit {
  ignore(ctx)
}

///|
pub fn oscillator_release(osc : OscillatorNode) -> Unit {
  ignore(osc)
}

///|
pub fn gain_release(gain : GainNode) -> Unit {
  ignore(gain)
}

///|
pub fn stereo_panner_release(panner : StereoPannerNode) -> Unit {
  ignore(panner)
}

///|
pub fn audio_destination_release(dst : AudioDestinationNode) -> Unit {
  ignore(dst)
}

///|
pub fn blob_create_url(content : String, mime_type : String) -> String {
  ignore(content)
  ignore(mime_type)
  ""
}

///|
pub fn blob_revoke_url(url : String) -> Unit {
  ignore(url)
}

///|
pub fn file_read_text_async(
  name : String,
  cb : (Result[String, TargetError]) -> Unit,
) -> AbortHandle {
  ignore(name)
  cb(Err(UnsupportedTarget("file_read_text_async")))
  AbortHandle::noop()
}
