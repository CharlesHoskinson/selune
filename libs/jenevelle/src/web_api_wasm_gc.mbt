///|
/// GENERATED FILE — DO NOT EDIT BY HAND.
/// Source: `libs/jenevelle/idl/jenevelle.webidl`
/// Generator: `libs/jenevelle/codegen` (`SWB2-001`, `SWB2-002`, `SWB2-003`).
/// Target: `wasm-gc` only. Exposes exact v1 public `.mbti` parity, defaults to
/// headless unsupported mode until explicit `bootstrap_wasm_gc_bridge(...)`, and
/// contains ZERO `String`-typed raw `extern "wasm"` imports.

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
fn decode_tagged_opt(raw : String) -> String? {
  match raw.strip_prefix("F:") {
    Some(view) => Some(view.to_owned())
    None => None
  }
}

///|
fn decode_target_error(code : Int, msg : String) -> TargetError {
  if code == 0 {
    UnsupportedTarget(msg)
  } else if code == 1 {
    Aborted(msg)
  } else {
    HostError(msg)
  }
}

///|
fn wasm_decode_str_or(
  bridge : WasmBridgeInstance,
  sid : Int,
  fallback : String,
) -> String {
  match bridge.decode_string(sid) {
    Ok(s) => s
    Err(_) => fallback
  }
}

///|
pub fn is_browser() -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        return false
      } else {
        inst
      }
    None => {
      return false
    }
  }
  (bridge.transport().is_browser)(bridge.host_instance_id())
}

///|
pub fn now_ms() -> Double {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        return 0.0
      } else {
        inst
      }
    None => {
      return 0.0
    }
  }
  (bridge.transport().now_ms)(bridge.host_instance_id())
}

///|
pub fn set_timeout(cb : () -> Unit, delay_ms : Int) -> Int {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(cb)
        ignore(delay_ms)
        return 0
      } else {
        inst
      }
    None => {
      ignore(cb)
      ignore(delay_ms)
      return 0
    }
  }
  (bridge.transport().set_timeout)(bridge.host_instance_id(), fn() { if !bridge.is_disposed() { cb() } }, delay_ms)
}

///|
pub fn clear_timeout(timer_id : Int) -> Unit {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(timer_id)
        return
      } else {
        inst
      }
    None => {
      ignore(timer_id)
      return
    }
  }
  (bridge.transport().clear_timeout)(bridge.host_instance_id(), timer_id)
}

///|
pub fn request_animation_frame(cb : (Double) -> Unit) -> Int {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(cb)
        return 0
      } else {
        inst
      }
    None => {
      ignore(cb)
      return 0
    }
  }
  (bridge.transport().request_animation_frame)(bridge.host_instance_id(), fn(ts) { if !bridge.is_disposed() { cb(ts) } })
}

///|
pub fn cancel_animation_frame(raf_id : Int) -> Unit {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(raf_id)
        return
      } else {
        inst
      }
    None => {
      ignore(raf_id)
      return
    }
  }
  (bridge.transport().cancel_animation_frame)(bridge.host_instance_id(), raf_id)
}

///|
pub fn queue_microtask(cb : () -> Unit) -> Unit {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(cb)
        return
      } else {
        inst
      }
    None => {
      ignore(cb)
      return
    }
  }
  (bridge.transport().queue_microtask)(bridge.host_instance_id(), fn() { if !bridge.is_disposed() { cb() } })
}

///|
pub fn microtask_supported() -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        return false
      } else {
        inst
      }
    None => {
      return false
    }
  }
  (bridge.transport().microtask_supported)(bridge.host_instance_id())
}

///|
pub fn random_hex() -> String {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        return ""
      } else {
        inst
      }
    None => {
      return ""
    }
  }
  wasm_decode_str_or(bridge, (bridge.transport().random_hex)(bridge.host_instance_id()), "")
}

///|
pub fn storage_read_tagged(key : String) -> String {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(key)
        return "U"
      } else {
        inst
      }
    None => {
      ignore(key)
      return "U"
    }
  }
  let key_sid = match bridge.encode_string(key) {
    Ok(sid) => sid
    Err(_) => {
      return "U"
    }
  }
  wasm_decode_str_or(bridge, (bridge.transport().storage_read_tagged)(bridge.host_instance_id(), key_sid), "U")
}

///|
pub fn storage_write_code(key : String, value : String) -> Int {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(key)
        ignore(value)
        return 3
      } else {
        inst
      }
    None => {
      ignore(key)
      ignore(value)
      return 3
    }
  }
  let key_sid = match bridge.encode_string(key) {
    Ok(sid) => sid
    Err(_) => {
      return 3
    }
  }
  let value_sid = match bridge.encode_string(value) {
    Ok(sid) => sid
    Err(_) => {
      bridge.drop_string(key_sid)
      return 3
    }
  }
  (bridge.transport().storage_write_code)(bridge.host_instance_id(), key_sid, value_sid)
}

///|
pub fn storage_remove_code(key : String) -> Int {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(key)
        return 3
      } else {
        inst
      }
    None => {
      ignore(key)
      return 3
    }
  }
  let key_sid = match bridge.encode_string(key) {
    Ok(sid) => sid
    Err(_) => {
      return 3
    }
  }
  (bridge.transport().storage_remove_code)(bridge.host_instance_id(), key_sid)
}

///|
pub fn storage_len() -> Int {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        return -1
      } else {
        inst
      }
    None => {
      return -1
    }
  }
  (bridge.transport().storage_len)(bridge.host_instance_id())
}

///|
pub fn storage_key(index : Int) -> String? {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(index)
        return None
      } else {
        inst
      }
    None => {
      ignore(index)
      return None
    }
  }
  decode_tagged_opt(wasm_decode_str_or(bridge, (bridge.transport().storage_key)(bridge.host_instance_id(), index), ""))
}

///|
pub fn web_lock_supported() -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        return false
      } else {
        inst
      }
    None => {
      return false
    }
  }
  (bridge.transport().web_lock_supported)(bridge.host_instance_id())
}

///|
pub fn web_lock_request(
  name : String,
  cb : (Result[Unit, TargetError]) -> Unit,
) -> AbortHandle {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(name)
        cb(Err(Aborted("disposed")))
        return AbortHandle::noop()
      } else {
        inst
      }
    None => {
      ignore(name)
      cb(Err(UnsupportedTarget("web_lock_request")))
      return AbortHandle::noop()
    }
  }
  let name_sid = match bridge.encode_string(name) {
    Ok(sid) => sid
    Err(err) => {
      cb(Err(HostError(err.format())))
      return AbortHandle::noop()
    }
  }
  let op_id = bridge.register_async_op()
  if op_id <= 0 {
    bridge.drop_string(name_sid)
    cb(Err(Aborted("disposed")))
    return AbortHandle::noop()
  }
  let host_cid = (bridge.transport().web_lock_request)(
    bridge.host_instance_id(),
    name_sid,
    fn() {
      if bridge.complete_async_op(op_id) {
        cb(Ok(()))
      }
    },
    fn(code, msg_sid) {
      let msg = wasm_decode_str_or(bridge, msg_sid, "async_error")
      if bridge.complete_async_op(op_id) {
        cb(Err(decode_target_error(code, msg)))
      }
    },
  )
  bridge.bind_async_host_id(op_id, host_cid)
  AbortHandle::new(fn() { bridge.cancel_async_op(op_id) })
}

///|
pub fn dom_head() -> DomEl? {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        return dom_el_from_handle(0)
      } else {
        inst
      }
    None => {
      return dom_el_from_handle(0)
    }
  }
  let raw_ref = (bridge.transport().dom_head)(bridge.host_instance_id())
  dom_el_from_handle(bridge.alloc_public_handle(DomElKind, Retained, raw_ref))
}

///|
pub fn dom_body() -> DomEl? {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        return dom_el_from_handle(0)
      } else {
        inst
      }
    None => {
      return dom_el_from_handle(0)
    }
  }
  let raw_ref = (bridge.transport().dom_body)(bridge.host_instance_id())
  dom_el_from_handle(bridge.alloc_public_handle(DomElKind, Retained, raw_ref))
}

///|
pub fn dom_get(id : String) -> DomEl? {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(id)
        return dom_el_from_handle(0)
      } else {
        inst
      }
    None => {
      ignore(id)
      return dom_el_from_handle(0)
    }
  }
  let id_sid = match bridge.encode_string(id) {
    Ok(sid) => sid
    Err(_) => {
      return dom_el_from_handle(0)
    }
  }
  let raw_ref = (bridge.transport().dom_get)(bridge.host_instance_id(), id_sid)
  dom_el_from_handle(bridge.alloc_public_handle(DomElKind, Retained, raw_ref))
}

///|
pub fn dom_exists(id : String) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(id)
        return false
      } else {
        inst
      }
    None => {
      ignore(id)
      return false
    }
  }
  let id_sid = match bridge.encode_string(id) {
    Ok(sid) => sid
    Err(_) => {
      return false
    }
  }
  (bridge.transport().dom_exists)(bridge.host_instance_id(), id_sid)
}

///|
pub fn dom_create(tag : String) -> DomEl? {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(tag)
        return dom_el_from_handle(0)
      } else {
        inst
      }
    None => {
      ignore(tag)
      return dom_el_from_handle(0)
    }
  }
  let tag_sid = match bridge.encode_string(tag) {
    Ok(sid) => sid
    Err(_) => {
      return dom_el_from_handle(0)
    }
  }
  let raw_ref = (bridge.transport().dom_create)(bridge.host_instance_id(), tag_sid)
  dom_el_from_handle(bridge.alloc_public_handle(DomElKind, Retained, raw_ref))
}

///|
pub fn dom_create_text(text : String) -> DomEl? {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(text)
        return dom_el_from_handle(0)
      } else {
        inst
      }
    None => {
      ignore(text)
      return dom_el_from_handle(0)
    }
  }
  let text_sid = match bridge.encode_string(text) {
    Ok(sid) => sid
    Err(_) => {
      return dom_el_from_handle(0)
    }
  }
  let raw_ref = (bridge.transport().dom_create_text)(bridge.host_instance_id(), text_sid)
  dom_el_from_handle(bridge.alloc_public_handle(DomElKind, Retained, raw_ref))
}

///|
pub fn dom_release(el : DomEl) -> Unit {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        return
      } else {
        inst
      }
    None => {
      ignore(el)
      return
    }
  }
  bridge.release_public_handle(el.handle, DomElKind)
}

///|
pub fn el_set_text(el : DomEl, text : String) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        ignore(text)
        return false
      } else {
        inst
      }
    None => {
      ignore(el)
      ignore(text)
      return false
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return false
  }
  let text_sid = match bridge.encode_string(text) {
    Ok(sid) => sid
    Err(_) => {
      return false
    }
  }
  (bridge.transport().el_set_text)(bridge.host_instance_id(), el_href, text_sid)
}

///|
pub fn el_get_text(el : DomEl) -> String {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        return ""
      } else {
        inst
      }
    None => {
      ignore(el)
      return ""
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return ""
  }
  wasm_decode_str_or(bridge, (bridge.transport().el_get_text)(bridge.host_instance_id(), el_href), "")
}

///|
pub fn el_set_class(el : DomEl, cls : String) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        ignore(cls)
        return false
      } else {
        inst
      }
    None => {
      ignore(el)
      ignore(cls)
      return false
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return false
  }
  let cls_sid = match bridge.encode_string(cls) {
    Ok(sid) => sid
    Err(_) => {
      return false
    }
  }
  (bridge.transport().el_set_class)(bridge.host_instance_id(), el_href, cls_sid)
}

///|
pub fn el_set_attr(el : DomEl, name : String, value : String) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        ignore(name)
        ignore(value)
        return false
      } else {
        inst
      }
    None => {
      ignore(el)
      ignore(name)
      ignore(value)
      return false
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return false
  }
  let name_sid = match bridge.encode_string(name) {
    Ok(sid) => sid
    Err(_) => {
      return false
    }
  }
  let value_sid = match bridge.encode_string(value) {
    Ok(sid) => sid
    Err(_) => {
      bridge.drop_string(name_sid)
      return false
    }
  }
  (bridge.transport().el_set_attr)(bridge.host_instance_id(), el_href, name_sid, value_sid)
}

///|
pub fn el_remove_attr(el : DomEl, name : String) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        ignore(name)
        return false
      } else {
        inst
      }
    None => {
      ignore(el)
      ignore(name)
      return false
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return false
  }
  let name_sid = match bridge.encode_string(name) {
    Ok(sid) => sid
    Err(_) => {
      return false
    }
  }
  (bridge.transport().el_remove_attr)(bridge.host_instance_id(), el_href, name_sid)
}

///|
pub fn el_get_attr(el : DomEl, name : String) -> String? {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        ignore(name)
        return None
      } else {
        inst
      }
    None => {
      ignore(el)
      ignore(name)
      return None
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return None
  }
  let name_sid = match bridge.encode_string(name) {
    Ok(sid) => sid
    Err(_) => {
      return None
    }
  }
  decode_tagged_opt(wasm_decode_str_or(bridge, (bridge.transport().el_get_attr)(bridge.host_instance_id(), el_href, name_sid), ""))
}

///|
pub fn el_set_prop_str(el : DomEl, name : String, value : String) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        ignore(name)
        ignore(value)
        return false
      } else {
        inst
      }
    None => {
      ignore(el)
      ignore(name)
      ignore(value)
      return false
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return false
  }
  let name_sid = match bridge.encode_string(name) {
    Ok(sid) => sid
    Err(_) => {
      return false
    }
  }
  let value_sid = match bridge.encode_string(value) {
    Ok(sid) => sid
    Err(_) => {
      bridge.drop_string(name_sid)
      return false
    }
  }
  (bridge.transport().el_set_prop_str)(bridge.host_instance_id(), el_href, name_sid, value_sid)
}

///|
pub fn el_get_prop_str(el : DomEl, name : String) -> String {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        ignore(name)
        return ""
      } else {
        inst
      }
    None => {
      ignore(el)
      ignore(name)
      return ""
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return ""
  }
  let name_sid = match bridge.encode_string(name) {
    Ok(sid) => sid
    Err(_) => {
      return ""
    }
  }
  wasm_decode_str_or(bridge, (bridge.transport().el_get_prop_str)(bridge.host_instance_id(), el_href, name_sid), "")
}

///|
pub fn el_set_prop_bool(el : DomEl, name : String, value : Bool) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        ignore(name)
        ignore(value)
        return false
      } else {
        inst
      }
    None => {
      ignore(el)
      ignore(name)
      ignore(value)
      return false
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return false
  }
  let name_sid = match bridge.encode_string(name) {
    Ok(sid) => sid
    Err(_) => {
      return false
    }
  }
  (bridge.transport().el_set_prop_bool)(bridge.host_instance_id(), el_href, name_sid, value)
}

///|
pub fn el_get_prop_bool(el : DomEl, name : String) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        ignore(name)
        return false
      } else {
        inst
      }
    None => {
      ignore(el)
      ignore(name)
      return false
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return false
  }
  let name_sid = match bridge.encode_string(name) {
    Ok(sid) => sid
    Err(_) => {
      return false
    }
  }
  (bridge.transport().el_get_prop_bool)(bridge.host_instance_id(), el_href, name_sid)
}

///|
pub fn el_append_child(parent : DomEl, child : DomEl) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(parent)
        ignore(child)
        return false
      } else {
        inst
      }
    None => {
      ignore(parent)
      ignore(child)
      return false
    }
  }
  let parent_href = bridge.resolve_public_handle(parent.handle, DomElKind)
  if parent_href <= 0 {
    return false
  }
  let child_href = bridge.resolve_public_handle(child.handle, DomElKind)
  if child_href <= 0 {
    return false
  }
  (bridge.transport().el_append_child)(bridge.host_instance_id(), parent_href, child_href)
}

///|
pub fn el_insert_before(
  parent : DomEl,
  child : DomEl,
  reference : DomEl?,
) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(parent)
        ignore(child)
        ignore(reference)
        return false
      } else {
        inst
      }
    None => {
      ignore(parent)
      ignore(child)
      ignore(reference)
      return false
    }
  }
  let parent_href = bridge.resolve_public_handle(parent.handle, DomElKind)
  if parent_href <= 0 {
    return false
  }
  let child_href = bridge.resolve_public_handle(child.handle, DomElKind)
  if child_href <= 0 {
    return false
  }
  let reference_href = match reference {
    Some(e) => {
      let r = bridge.resolve_public_handle(e.handle, DomElKind)
      if r <= 0 {
        return false
      }
      r
    }
    None => 0
  }
  (bridge.transport().el_insert_before)(bridge.host_instance_id(), parent_href, child_href, reference_href)
}

///|
pub fn el_remove_child(parent : DomEl, child : DomEl) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(parent)
        ignore(child)
        return false
      } else {
        inst
      }
    None => {
      ignore(parent)
      ignore(child)
      return false
    }
  }
  let parent_href = bridge.resolve_public_handle(parent.handle, DomElKind)
  if parent_href <= 0 {
    return false
  }
  let child_href = bridge.resolve_public_handle(child.handle, DomElKind)
  if child_href <= 0 {
    return false
  }
  (bridge.transport().el_remove_child)(bridge.host_instance_id(), parent_href, child_href)
}

///|
pub fn el_parent(el : DomEl) -> DomEl? {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        return dom_el_from_handle(0)
      } else {
        inst
      }
    None => {
      ignore(el)
      return dom_el_from_handle(0)
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return dom_el_from_handle(0)
  }
  let raw_ref = (bridge.transport().el_parent)(bridge.host_instance_id(), el_href)
  dom_el_from_handle(bridge.alloc_public_handle(DomElKind, Borrowed, raw_ref))
}

///|
pub fn el_child_count(el : DomEl) -> Int {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        return 0
      } else {
        inst
      }
    None => {
      ignore(el)
      return 0
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return 0
  }
  (bridge.transport().el_child_count)(bridge.host_instance_id(), el_href)
}

///|
pub fn el_child_at(el : DomEl, index : Int) -> DomEl? {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        ignore(index)
        return dom_el_from_handle(0)
      } else {
        inst
      }
    None => {
      ignore(el)
      ignore(index)
      return dom_el_from_handle(0)
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return dom_el_from_handle(0)
  }
  let raw_ref = (bridge.transport().el_child_at)(bridge.host_instance_id(), el_href, index)
  dom_el_from_handle(bridge.alloc_public_handle(DomElKind, Retained, raw_ref))
}

///|
pub fn el_node_type(el : DomEl) -> Int {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        return 0
      } else {
        inst
      }
    None => {
      ignore(el)
      return 0
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return 0
  }
  (bridge.transport().el_node_type)(bridge.host_instance_id(), el_href)
}

///|
pub fn el_tag_name(el : DomEl) -> String {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        return ""
      } else {
        inst
      }
    None => {
      ignore(el)
      return ""
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return ""
  }
  wasm_decode_str_or(bridge, (bridge.transport().el_tag_name)(bridge.host_instance_id(), el_href), "")
}

///|
pub fn el_is_connected(el : DomEl) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        return false
      } else {
        inst
      }
    None => {
      ignore(el)
      return false
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return false
  }
  (bridge.transport().el_is_connected)(bridge.host_instance_id(), el_href)
}

///|
pub fn el_matches_doc_id(el : DomEl, id : String) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        ignore(id)
        return false
      } else {
        inst
      }
    None => {
      ignore(el)
      ignore(id)
      return false
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return false
  }
  let id_sid = match bridge.encode_string(id) {
    Ok(sid) => sid
    Err(_) => {
      return false
    }
  }
  (bridge.transport().el_matches_doc_id)(bridge.host_instance_id(), el_href, id_sid)
}

///|
pub fn el_attr_names_json(el : DomEl) -> String {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        return "[]"
      } else {
        inst
      }
    None => {
      ignore(el)
      return "[]"
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return "[]"
  }
  wasm_decode_str_or(bridge, (bridge.transport().el_attr_names_json)(bridge.host_instance_id(), el_href), "[]")
}

///|
pub fn el_same(a : DomEl, b : DomEl) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(a)
        ignore(b)
        return false
      } else {
        inst
      }
    None => {
      ignore(a)
      ignore(b)
      return false
    }
  }
  let a_href = bridge.resolve_public_handle(a.handle, DomElKind)
  if a_href <= 0 {
    return false
  }
  let b_href = bridge.resolve_public_handle(b.handle, DomElKind)
  if b_href <= 0 {
    return false
  }
  (bridge.transport().el_same)(bridge.host_instance_id(), a_href, b_href)
}

///|
pub fn el_canonical(el : DomEl) -> DomEl? {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        return dom_el_from_handle(0)
      } else {
        inst
      }
    None => {
      ignore(el)
      return dom_el_from_handle(0)
    }
  }
  let href = bridge.resolve_public_handle(el.handle, DomElKind)
  if href <= 0 {
    return dom_el_from_handle(0)
  }
  let canon = (bridge.transport().el_canonical)(bridge.host_instance_id(), href)
  dom_el_from_handle(bridge.public_handle_for_canonical(canon))
}

///|
pub fn el_remove(el : DomEl) -> Unit {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        return
      } else {
        inst
      }
    None => {
      ignore(el)
      return
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return
  }
  (bridge.transport().el_remove)(bridge.host_instance_id(), el_href)
}

///|
pub fn el_click(el : DomEl) -> Unit {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        return
      } else {
        inst
      }
    None => {
      ignore(el)
      return
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return
  }
  (bridge.transport().el_click)(bridge.host_instance_id(), el_href)
}

///|
pub fn el_focus(el : DomEl) -> Unit {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        return
      } else {
        inst
      }
    None => {
      ignore(el)
      return
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return
  }
  (bridge.transport().el_focus)(bridge.host_instance_id(), el_href)
}

///|
pub fn el_blur(el : DomEl) -> Unit {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        return
      } else {
        inst
      }
    None => {
      ignore(el)
      return
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return
  }
  (bridge.transport().el_blur)(bridge.host_instance_id(), el_href)
}

///|
pub fn el_set_selection(
  el : DomEl,
  start : Int,
  end : Int,
  backward : Bool,
) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        ignore(start)
        ignore(end)
        ignore(backward)
        return false
      } else {
        inst
      }
    None => {
      ignore(el)
      ignore(start)
      ignore(end)
      ignore(backward)
      return false
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return false
  }
  (bridge.transport().el_set_selection)(bridge.host_instance_id(), el_href, start, end, backward)
}

///|
pub fn el_set_selection_dir(
  el : DomEl,
  start : Int,
  end : Int,
  direction : String,
) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        ignore(start)
        ignore(end)
        ignore(direction)
        return false
      } else {
        inst
      }
    None => {
      ignore(el)
      ignore(start)
      ignore(end)
      ignore(direction)
      return false
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return false
  }
  let direction_sid = match bridge.encode_string(direction) {
    Ok(sid) => sid
    Err(_) => {
      return false
    }
  }
  (bridge.transport().el_set_selection_dir)(bridge.host_instance_id(), el_href, start, end, direction_sid)
}

///|
pub fn el_get_selection_start(el : DomEl) -> Int {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        return -1
      } else {
        inst
      }
    None => {
      ignore(el)
      return -1
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return -1
  }
  (bridge.transport().el_get_selection_start)(bridge.host_instance_id(), el_href)
}

///|
pub fn el_get_selection_end(el : DomEl) -> Int {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        return -1
      } else {
        inst
      }
    None => {
      ignore(el)
      return -1
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return -1
  }
  (bridge.transport().el_get_selection_end)(bridge.host_instance_id(), el_href)
}

///|
pub fn el_get_selection_direction(el : DomEl) -> String {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        return "forward"
      } else {
        inst
      }
    None => {
      ignore(el)
      return "forward"
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return "forward"
  }
  wasm_decode_str_or(bridge, (bridge.transport().el_get_selection_direction)(bridge.host_instance_id(), el_href), "forward")
}

///|
pub fn el_scroll_into_view(el : DomEl, smooth : Bool) -> Unit {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        ignore(smooth)
        return
      } else {
        inst
      }
    None => {
      ignore(el)
      ignore(smooth)
      return
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return
  }
  (bridge.transport().el_scroll_into_view)(bridge.host_instance_id(), el_href, smooth)
}

///|
pub fn el_measure_rect_json(el : DomEl) -> String {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        return ""
      } else {
        inst
      }
    None => {
      ignore(el)
      return ""
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return ""
  }
  wasm_decode_str_or(bridge, (bridge.transport().el_measure_rect_json)(bridge.host_instance_id(), el_href), "")
}

///|
pub fn el_show_modal(el : DomEl) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        return false
      } else {
        inst
      }
    None => {
      ignore(el)
      return false
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return false
  }
  (bridge.transport().el_show_modal)(bridge.host_instance_id(), el_href)
}

///|
pub fn el_close_dialog(el : DomEl) -> Unit {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        return
      } else {
        inst
      }
    None => {
      ignore(el)
      return
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return
  }
  (bridge.transport().el_close_dialog)(bridge.host_instance_id(), el_href)
}

///|
pub fn el_show_popover(el : DomEl) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        return false
      } else {
        inst
      }
    None => {
      ignore(el)
      return false
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return false
  }
  (bridge.transport().el_show_popover)(bridge.host_instance_id(), el_href)
}

///|
pub fn el_hide_popover(el : DomEl) -> Unit {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        return
      } else {
        inst
      }
    None => {
      ignore(el)
      return
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return
  }
  (bridge.transport().el_hide_popover)(bridge.host_instance_id(), el_href)
}

///|
pub fn doc_active_element() -> DomEl? {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        return dom_el_from_handle(0)
      } else {
        inst
      }
    None => {
      return dom_el_from_handle(0)
    }
  }
  let raw_ref = (bridge.transport().doc_active_element)(bridge.host_instance_id())
  dom_el_from_handle(bridge.alloc_public_handle(DomElKind, Borrowed, raw_ref))
}

///|
pub fn canvas_create(width : Int, height : Int) -> DomEl? {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(width)
        ignore(height)
        return dom_el_from_handle(0)
      } else {
        inst
      }
    None => {
      ignore(width)
      ignore(height)
      return dom_el_from_handle(0)
    }
  }
  let raw_ref = (bridge.transport().canvas_create)(bridge.host_instance_id(), width, height)
  dom_el_from_handle(bridge.alloc_public_handle(DomElKind, Retained, raw_ref))
}

///|
pub fn canvas_resize(el : DomEl, width : Int, height : Int) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        ignore(width)
        ignore(height)
        return false
      } else {
        inst
      }
    None => {
      ignore(el)
      ignore(width)
      ignore(height)
      return false
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return false
  }
  (bridge.transport().canvas_resize)(bridge.host_instance_id(), el_href, width, height)
}

///|
pub fn el_add_event_listener(
  el : DomEl,
  event_type : String,
  capture : Bool,
  passive : Bool,
  cb : (String) -> Bool,
) -> Int {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(el)
        ignore(event_type)
        ignore(capture)
        ignore(passive)
        ignore(cb)
        return 0
      } else {
        inst
      }
    None => {
      ignore(el)
      ignore(event_type)
      ignore(capture)
      ignore(passive)
      ignore(cb)
      return 0
    }
  }
  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)
  if el_href <= 0 {
    return 0
  }
  let ev_sid = match bridge.encode_string(event_type) {
    Ok(sid) => sid
    Err(_) => return 0
  }
  let lid = bridge.register_listener(0)
  if lid <= 0 {
    bridge.drop_string(ev_sid)
    return 0
  }
  let hlid = (bridge.transport().el_add_event_listener)(
    bridge.host_instance_id(),
    el_href,
    ev_sid,
    capture,
    passive,
    fn(raw_sid) {
      if !bridge.is_listener_active(lid) {
        bridge.drop_string(raw_sid)
        false
      } else {
        let raw = wasm_decode_str_or(bridge, raw_sid, "{}")
        cb(raw)
      }
    },
  )
  bridge.bind_listener_host_id(lid, hlid)
}

///|
pub fn doc_add_event_listener(
  event_type : String,
  capture : Bool,
  passive : Bool,
  cb : (DomEl?, String) -> Bool,
) -> Int {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(event_type)
        ignore(capture)
        ignore(passive)
        ignore(cb)
        return 0
      } else {
        inst
      }
    None => {
      ignore(event_type)
      ignore(capture)
      ignore(passive)
      ignore(cb)
      return 0
    }
  }
  let ev_sid = match bridge.encode_string(event_type) {
    Ok(sid) => sid
    Err(_) => return 0
  }
  let lid = bridge.register_listener(0)
  if lid <= 0 {
    bridge.drop_string(ev_sid)
    return 0
  }
  let hlid = (bridge.transport().doc_add_event_listener)(
    bridge.host_instance_id(),
    ev_sid,
    capture,
    passive,
    fn(th_ref, raw_sid) {
      if !bridge.is_listener_active(lid) {
        bridge.drop_string(raw_sid)
        false
      } else {
        let raw = wasm_decode_str_or(bridge, raw_sid, "{}")
        let tpid = if th_ref > 0 {
          bridge.alloc_public_handle(DomElKind, Borrowed, th_ref)
        } else {
          0
        }
        let prevent = cb(dom_el_from_handle(tpid), raw)
        if tpid > 0 {
          match bridge.token_for_public_handle(tpid) {
            Some(tok) =>
              if tok.lifetime == Borrowed {
                bridge.release_public_handle(tpid, DomElKind)
              }
            None => ()
          }
        }
        prevent
      }
    },
  )
  bridge.bind_listener_host_id(lid, hlid)
}

///|
pub fn el_remove_event_listener(listener_id : Int) -> Unit {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(listener_id)
        return
      } else {
        inst
      }
    None => {
      ignore(listener_id)
      return
    }
  }
  bridge.remove_listener(listener_id)
}

///|
pub fn window_scroll_to(x : Int, y : Int) -> Unit {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(x)
        ignore(y)
        return
      } else {
        inst
      }
    None => {
      ignore(x)
      ignore(y)
      return
    }
  }
  (bridge.transport().window_scroll_to)(bridge.host_instance_id(), x, y)
}

///|
pub fn history_push_state(url : String) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(url)
        return false
      } else {
        inst
      }
    None => {
      ignore(url)
      return false
    }
  }
  let url_sid = match bridge.encode_string(url) {
    Ok(sid) => sid
    Err(_) => {
      return false
    }
  }
  (bridge.transport().history_push_state)(bridge.host_instance_id(), url_sid)
}

///|
pub fn history_replace_state(url : String) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(url)
        return false
      } else {
        inst
      }
    None => {
      ignore(url)
      return false
    }
  }
  let url_sid = match bridge.encode_string(url) {
    Ok(sid) => sid
    Err(_) => {
      return false
    }
  }
  (bridge.transport().history_replace_state)(bridge.host_instance_id(), url_sid)
}

///|
pub fn location_href() -> String {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        return ""
      } else {
        inst
      }
    None => {
      return ""
    }
  }
  wasm_decode_str_or(bridge, (bridge.transport().location_href)(bridge.host_instance_id()), "")
}

///|
pub fn location_origin() -> String {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        return ""
      } else {
        inst
      }
    None => {
      return ""
    }
  }
  wasm_decode_str_or(bridge, (bridge.transport().location_origin)(bridge.host_instance_id()), "")
}

///|
pub fn window_on_popstate(cb : (String) -> Unit) -> Int {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(cb)
        return 0
      } else {
        inst
      }
    None => {
      ignore(cb)
      return 0
    }
  }
  let lid = bridge.register_listener(1)
  if lid <= 0 {
    return 0
  }
  let hlid = (bridge.transport().window_on_popstate)(bridge.host_instance_id(), fn(url_sid) {
    if !bridge.is_listener_active(lid) {
      bridge.drop_string(url_sid)
    } else {
      cb(wasm_decode_str_or(bridge, url_sid, ""))
    }
  })
  bridge.bind_listener_host_id(lid, hlid)
}

///|
pub fn window_on_storage(cb : (String, String) -> Unit) -> Int {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(cb)
        return 0
      } else {
        inst
      }
    None => {
      ignore(cb)
      return 0
    }
  }
  let lid = bridge.register_listener(1)
  if lid <= 0 {
    return 0
  }
  let hlid = (bridge.transport().window_on_storage)(bridge.host_instance_id(), fn(k_sid, v_sid) {
    if !bridge.is_listener_active(lid) {
      bridge.drop_string(k_sid)
      bridge.drop_string(v_sid)
    } else {
      let k = wasm_decode_str_or(bridge, k_sid, "")
      let v = wasm_decode_str_or(bridge, v_sid, "A")
      cb(k, v)
    }
  })
  bridge.bind_listener_host_id(lid, hlid)
}

///|
pub fn window_remove_listener(listener_id : Int) -> Unit {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(listener_id)
        return
      } else {
        inst
      }
    None => {
      ignore(listener_id)
      return
    }
  }
  bridge.remove_listener(listener_id)
}

///|
pub fn media_query_matches(query : String) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(query)
        return false
      } else {
        inst
      }
    None => {
      ignore(query)
      return false
    }
  }
  let query_sid = match bridge.encode_string(query) {
    Ok(sid) => sid
    Err(_) => {
      return false
    }
  }
  (bridge.transport().media_query_matches)(bridge.host_instance_id(), query_sid)
}

///|
pub fn media_query_subscribe(query : String, cb : (Bool) -> Unit) -> Int {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(query)
        ignore(cb)
        return 0
      } else {
        inst
      }
    None => {
      ignore(query)
      ignore(cb)
      return 0
    }
  }
  let q_sid = match bridge.encode_string(query) {
    Ok(sid) => sid
    Err(_) => return 0
  }
  let lid = bridge.register_listener(2)
  if lid <= 0 {
    bridge.drop_string(q_sid)
    return 0
  }
  let hlid = (bridge.transport().media_query_subscribe)(bridge.host_instance_id(), q_sid, fn(m) {
    if bridge.is_listener_active(lid) {
      cb(m)
    }
  })
  bridge.bind_listener_host_id(lid, hlid)
}

///|
pub fn media_query_unsubscribe(listener_id : Int) -> Unit {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(listener_id)
        return
      } else {
        inst
      }
    None => {
      ignore(listener_id)
      return
    }
  }
  bridge.remove_listener(listener_id)
}

///|
pub fn audio_unlock_supported() -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        return false
      } else {
        inst
      }
    None => {
      return false
    }
  }
  (bridge.transport().audio_unlock_supported)(bridge.host_instance_id())
}

///|
pub fn audio_context_create() -> AudioContext? {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        return audio_context_from_handle(0)
      } else {
        inst
      }
    None => {
      return audio_context_from_handle(0)
    }
  }
  let raw_ref = (bridge.transport().audio_context_create)(bridge.host_instance_id())
  audio_context_from_handle(bridge.alloc_public_handle(AudioContextKind, Retained, raw_ref))
}

///|
pub fn audio_context_state(ctx : AudioContext) -> String {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(ctx)
        return ""
      } else {
        inst
      }
    None => {
      ignore(ctx)
      return ""
    }
  }
  let ctx_href = bridge.resolve_public_handle(ctx.handle, AudioContextKind)
  if ctx_href <= 0 {
    return ""
  }
  wasm_decode_str_or(bridge, (bridge.transport().audio_context_state)(bridge.host_instance_id(), ctx_href), "")
}

///|
pub fn audio_context_current_time(ctx : AudioContext) -> Double {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(ctx)
        return 0.0
      } else {
        inst
      }
    None => {
      ignore(ctx)
      return 0.0
    }
  }
  let ctx_href = bridge.resolve_public_handle(ctx.handle, AudioContextKind)
  if ctx_href <= 0 {
    return 0.0
  }
  (bridge.transport().audio_context_current_time)(bridge.host_instance_id(), ctx_href)
}

///|
pub fn audio_context_destination(ctx : AudioContext) -> AudioDestinationNode? {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(ctx)
        return audio_destination_node_from_handle(0)
      } else {
        inst
      }
    None => {
      ignore(ctx)
      return audio_destination_node_from_handle(0)
    }
  }
  let ctx_href = bridge.resolve_public_handle(ctx.handle, AudioContextKind)
  if ctx_href <= 0 {
    return audio_destination_node_from_handle(0)
  }
  let raw_ref = (bridge.transport().audio_context_destination)(bridge.host_instance_id(), ctx_href)
  audio_destination_node_from_handle(bridge.alloc_public_handle(AudioDestinationNodeKind, Retained, raw_ref))
}

///|
pub fn audio_context_resume(
  ctx : AudioContext,
  cb : (Result[Unit, TargetError]) -> Unit,
) -> AbortHandle {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(ctx)
        cb(Err(Aborted("disposed")))
        return AbortHandle::noop()
      } else {
        inst
      }
    None => {
      ignore(ctx)
      cb(Err(UnsupportedTarget("audio_context_resume")))
      return AbortHandle::noop()
    }
  }
  let ctx_href = bridge.resolve_public_handle(ctx.handle, AudioContextKind)
  if ctx_href <= 0 {
    cb(Err(HostError("invalid handle")))
    return AbortHandle::noop()
  }
  let op_id = bridge.register_async_op()
  if op_id <= 0 {
    cb(Err(Aborted("disposed")))
    return AbortHandle::noop()
  }
  let host_cid = (bridge.transport().audio_context_resume)(
    bridge.host_instance_id(),
    ctx_href,
    fn() {
      if bridge.complete_async_op(op_id) {
        cb(Ok(()))
      }
    },
    fn(code, msg_sid) {
      let msg = wasm_decode_str_or(bridge, msg_sid, "async_error")
      if bridge.complete_async_op(op_id) {
        cb(Err(decode_target_error(code, msg)))
      }
    },
  )
  bridge.bind_async_host_id(op_id, host_cid)
  AbortHandle::new(fn() { bridge.cancel_async_op(op_id) })
}

///|
pub fn audio_context_create_oscillator(ctx : AudioContext) -> OscillatorNode? {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(ctx)
        return oscillator_node_from_handle(0)
      } else {
        inst
      }
    None => {
      ignore(ctx)
      return oscillator_node_from_handle(0)
    }
  }
  let ctx_href = bridge.resolve_public_handle(ctx.handle, AudioContextKind)
  if ctx_href <= 0 {
    return oscillator_node_from_handle(0)
  }
  let raw_ref = (bridge.transport().audio_context_create_oscillator)(bridge.host_instance_id(), ctx_href)
  oscillator_node_from_handle(bridge.alloc_public_handle(OscillatorNodeKind, Retained, raw_ref))
}

///|
pub fn audio_context_create_gain(ctx : AudioContext) -> GainNode? {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(ctx)
        return gain_node_from_handle(0)
      } else {
        inst
      }
    None => {
      ignore(ctx)
      return gain_node_from_handle(0)
    }
  }
  let ctx_href = bridge.resolve_public_handle(ctx.handle, AudioContextKind)
  if ctx_href <= 0 {
    return gain_node_from_handle(0)
  }
  let raw_ref = (bridge.transport().audio_context_create_gain)(bridge.host_instance_id(), ctx_href)
  gain_node_from_handle(bridge.alloc_public_handle(GainNodeKind, Retained, raw_ref))
}

///|
pub fn audio_context_create_stereo_panner(
  ctx : AudioContext,
) -> StereoPannerNode? {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(ctx)
        return stereo_panner_node_from_handle(0)
      } else {
        inst
      }
    None => {
      ignore(ctx)
      return stereo_panner_node_from_handle(0)
    }
  }
  let ctx_href = bridge.resolve_public_handle(ctx.handle, AudioContextKind)
  if ctx_href <= 0 {
    return stereo_panner_node_from_handle(0)
  }
  let raw_ref = (bridge.transport().audio_context_create_stereo_panner)(bridge.host_instance_id(), ctx_href)
  stereo_panner_node_from_handle(bridge.alloc_public_handle(StereoPannerNodeKind, Retained, raw_ref))
}

///|
pub fn oscillator_set_frequency(
  osc : OscillatorNode,
  freq_hz : Double,
) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(osc)
        ignore(freq_hz)
        return false
      } else {
        inst
      }
    None => {
      ignore(osc)
      ignore(freq_hz)
      return false
    }
  }
  let osc_href = bridge.resolve_public_handle(osc.handle, OscillatorNodeKind)
  if osc_href <= 0 {
    return false
  }
  (bridge.transport().oscillator_set_frequency)(bridge.host_instance_id(), osc_href, freq_hz)
}

///|
pub fn gain_set_value(gain : GainNode, value : Double) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(gain)
        ignore(value)
        return false
      } else {
        inst
      }
    None => {
      ignore(gain)
      ignore(value)
      return false
    }
  }
  let gain_href = bridge.resolve_public_handle(gain.handle, GainNodeKind)
  if gain_href <= 0 {
    return false
  }
  (bridge.transport().gain_set_value)(bridge.host_instance_id(), gain_href, value)
}

///|
pub fn stereo_panner_set_pan(panner : StereoPannerNode, pan : Double) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(panner)
        ignore(pan)
        return false
      } else {
        inst
      }
    None => {
      ignore(panner)
      ignore(pan)
      return false
    }
  }
  let panner_href = bridge.resolve_public_handle(panner.handle, StereoPannerNodeKind)
  if panner_href <= 0 {
    return false
  }
  (bridge.transport().stereo_panner_set_pan)(bridge.host_instance_id(), panner_href, pan)
}

///|
pub fn oscillator_connect_gain(osc : OscillatorNode, dst : GainNode) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(osc)
        ignore(dst)
        return false
      } else {
        inst
      }
    None => {
      ignore(osc)
      ignore(dst)
      return false
    }
  }
  let osc_href = bridge.resolve_public_handle(osc.handle, OscillatorNodeKind)
  if osc_href <= 0 {
    return false
  }
  let dst_href = bridge.resolve_public_handle(dst.handle, GainNodeKind)
  if dst_href <= 0 {
    return false
  }
  (bridge.transport().oscillator_connect_gain)(bridge.host_instance_id(), osc_href, dst_href)
}

///|
pub fn gain_connect_panner(gain : GainNode, dst : StereoPannerNode) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(gain)
        ignore(dst)
        return false
      } else {
        inst
      }
    None => {
      ignore(gain)
      ignore(dst)
      return false
    }
  }
  let gain_href = bridge.resolve_public_handle(gain.handle, GainNodeKind)
  if gain_href <= 0 {
    return false
  }
  let dst_href = bridge.resolve_public_handle(dst.handle, StereoPannerNodeKind)
  if dst_href <= 0 {
    return false
  }
  (bridge.transport().gain_connect_panner)(bridge.host_instance_id(), gain_href, dst_href)
}

///|
pub fn gain_connect_destination(
  gain : GainNode,
  dst : AudioDestinationNode,
) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(gain)
        ignore(dst)
        return false
      } else {
        inst
      }
    None => {
      ignore(gain)
      ignore(dst)
      return false
    }
  }
  let gain_href = bridge.resolve_public_handle(gain.handle, GainNodeKind)
  if gain_href <= 0 {
    return false
  }
  let dst_href = bridge.resolve_public_handle(dst.handle, AudioDestinationNodeKind)
  if dst_href <= 0 {
    return false
  }
  (bridge.transport().gain_connect_destination)(bridge.host_instance_id(), gain_href, dst_href)
}

///|
pub fn panner_connect_destination(
  panner : StereoPannerNode,
  dst : AudioDestinationNode,
) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(panner)
        ignore(dst)
        return false
      } else {
        inst
      }
    None => {
      ignore(panner)
      ignore(dst)
      return false
    }
  }
  let panner_href = bridge.resolve_public_handle(panner.handle, StereoPannerNodeKind)
  if panner_href <= 0 {
    return false
  }
  let dst_href = bridge.resolve_public_handle(dst.handle, AudioDestinationNodeKind)
  if dst_href <= 0 {
    return false
  }
  (bridge.transport().panner_connect_destination)(bridge.host_instance_id(), panner_href, dst_href)
}

///|
pub fn oscillator_start(osc : OscillatorNode) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(osc)
        return false
      } else {
        inst
      }
    None => {
      ignore(osc)
      return false
    }
  }
  let osc_href = bridge.resolve_public_handle(osc.handle, OscillatorNodeKind)
  if osc_href <= 0 {
    return false
  }
  (bridge.transport().oscillator_start)(bridge.host_instance_id(), osc_href)
}

///|
pub fn oscillator_stop_at(osc : OscillatorNode, when_sec : Double) -> Bool {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(osc)
        ignore(when_sec)
        return false
      } else {
        inst
      }
    None => {
      ignore(osc)
      ignore(when_sec)
      return false
    }
  }
  let osc_href = bridge.resolve_public_handle(osc.handle, OscillatorNodeKind)
  if osc_href <= 0 {
    return false
  }
  (bridge.transport().oscillator_stop_at)(bridge.host_instance_id(), osc_href, when_sec)
}

///|
pub fn audio_context_release(ctx : AudioContext) -> Unit {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(ctx)
        return
      } else {
        inst
      }
    None => {
      ignore(ctx)
      return
    }
  }
  bridge.release_public_handle(ctx.handle, AudioContextKind)
}

///|
pub fn oscillator_release(osc : OscillatorNode) -> Unit {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(osc)
        return
      } else {
        inst
      }
    None => {
      ignore(osc)
      return
    }
  }
  bridge.release_public_handle(osc.handle, OscillatorNodeKind)
}

///|
pub fn gain_release(gain : GainNode) -> Unit {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(gain)
        return
      } else {
        inst
      }
    None => {
      ignore(gain)
      return
    }
  }
  bridge.release_public_handle(gain.handle, GainNodeKind)
}

///|
pub fn stereo_panner_release(panner : StereoPannerNode) -> Unit {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(panner)
        return
      } else {
        inst
      }
    None => {
      ignore(panner)
      return
    }
  }
  bridge.release_public_handle(panner.handle, StereoPannerNodeKind)
}

///|
pub fn audio_destination_release(dst : AudioDestinationNode) -> Unit {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(dst)
        return
      } else {
        inst
      }
    None => {
      ignore(dst)
      return
    }
  }
  bridge.release_public_handle(dst.handle, AudioDestinationNodeKind)
}

///|
pub fn blob_create_url(content : String, mime_type : String) -> String {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(content)
        ignore(mime_type)
        return ""
      } else {
        inst
      }
    None => {
      ignore(content)
      ignore(mime_type)
      return ""
    }
  }
  let content_sid = match bridge.encode_string(content) {
    Ok(sid) => sid
    Err(_) => {
      return ""
    }
  }
  let mime_type_sid = match bridge.encode_string(mime_type) {
    Ok(sid) => sid
    Err(_) => {
      bridge.drop_string(content_sid)
      return ""
    }
  }
  wasm_decode_str_or(bridge, (bridge.transport().blob_create_url)(bridge.host_instance_id(), content_sid, mime_type_sid), "")
}

///|
pub fn blob_revoke_url(url : String) -> Unit {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(url)
        return
      } else {
        inst
      }
    None => {
      ignore(url)
      return
    }
  }
  let url_sid = match bridge.encode_string(url) {
    Ok(sid) => sid
    Err(_) => {
      return
    }
  }
  (bridge.transport().blob_revoke_url)(bridge.host_instance_id(), url_sid)
}

///|
pub fn file_read_text_async(
  name : String,
  cb : (Result[String, TargetError]) -> Unit,
) -> AbortHandle {
  let bridge = match active_wasm_gc_bridge() {
    Some(inst) =>
      if inst.is_disposed() {
        ignore(name)
        cb(Err(Aborted("disposed")))
        return AbortHandle::noop()
      } else {
        inst
      }
    None => {
      ignore(name)
      cb(Err(UnsupportedTarget("file_read_text_async")))
      return AbortHandle::noop()
    }
  }
  let name_sid = match bridge.encode_string(name) {
    Ok(sid) => sid
    Err(err) => {
      cb(Err(HostError(err.format())))
      return AbortHandle::noop()
    }
  }
  let op_id = bridge.register_async_op()
  if op_id <= 0 {
    bridge.drop_string(name_sid)
    cb(Err(Aborted("disposed")))
    return AbortHandle::noop()
  }
  let host_cid = (bridge.transport().file_read_text_async)(
    bridge.host_instance_id(),
    name_sid,
    fn(val_sid) {
      let val = wasm_decode_str_or(bridge, val_sid, "")
      if bridge.complete_async_op(op_id) {
        cb(Ok(val))
      }
    },
    fn(code, msg_sid) {
      let msg = wasm_decode_str_or(bridge, msg_sid, "async_error")
      if bridge.complete_async_op(op_id) {
        cb(Err(decode_target_error(code, msg)))
      }
    },
  )
  bridge.bind_async_host_id(op_id, host_cid)
  AbortHandle::new(fn() { bridge.cancel_async_op(op_id) })
}

///|
extern "wasm" fn raw_wasm_bridge_handshake(expected_abi : Int, string_mode : Int) -> Int = "selune.web.v2" "bridge_handshake"

///|
extern "wasm" fn raw_wasm_bridge_dispose(inst : Int) -> Unit = "selune.web.v2" "bridge_dispose"

///|
extern "wasm" fn raw_wasm_handle_release(inst : Int, host_ref : Int) -> Unit = "selune.web.v2" "handle_release"

///|
extern "wasm" fn raw_wasm_handle_retain(inst : Int, host_ref : Int) -> Int = "selune.web.v2" "handle_retain"

///|
extern "wasm" fn raw_wasm_cancel_async(inst : Int, cancel_id : Int) -> Unit = "selune.web.v2" "cancel_async"

///|
extern "wasm" fn raw_wasm_str_drop(inst : Int, sid : Int) -> Unit = "selune.web.v2" "str_drop"

///|
extern "wasm" fn raw_wasm_is_browser(
  inst : Int,
) -> Bool = "selune.web.v2" "is_browser"

///|
extern "wasm" fn raw_wasm_now_ms(
  inst : Int,
) -> Double = "selune.web.v2" "now_ms"

///|
extern "wasm" fn raw_wasm_set_timeout(
  inst : Int,
  cb : () -> Unit,
  delay_ms : Int,
) -> Int = "selune.web.v2" "set_timeout"

///|
extern "wasm" fn raw_wasm_clear_timeout(
  inst : Int,
  timer_id : Int,
) -> Unit = "selune.web.v2" "clear_timeout"

///|
extern "wasm" fn raw_wasm_request_animation_frame(
  inst : Int,
  cb : (Double) -> Unit,
) -> Int = "selune.web.v2" "request_animation_frame"

///|
extern "wasm" fn raw_wasm_cancel_animation_frame(
  inst : Int,
  raf_id : Int,
) -> Unit = "selune.web.v2" "cancel_animation_frame"

///|
extern "wasm" fn raw_wasm_queue_microtask(
  inst : Int,
  cb : () -> Unit,
) -> Unit = "selune.web.v2" "queue_microtask"

///|
extern "wasm" fn raw_wasm_microtask_supported(
  inst : Int,
) -> Bool = "selune.web.v2" "microtask_supported"

///|
extern "wasm" fn raw_wasm_random_hex(
  inst : Int,
) -> Int = "selune.web.v2" "random_hex"

///|
extern "wasm" fn raw_wasm_storage_read_tagged(
  inst : Int,
  key : Int,
) -> Int = "selune.web.v2" "storage_read_tagged"

///|
extern "wasm" fn raw_wasm_storage_write_code(
  inst : Int,
  key : Int,
  value : Int,
) -> Int = "selune.web.v2" "storage_write_code"

///|
extern "wasm" fn raw_wasm_storage_remove_code(
  inst : Int,
  key : Int,
) -> Int = "selune.web.v2" "storage_remove_code"

///|
extern "wasm" fn raw_wasm_storage_len(
  inst : Int,
) -> Int = "selune.web.v2" "storage_len"

///|
extern "wasm" fn raw_wasm_storage_key(
  inst : Int,
  index : Int,
) -> Int = "selune.web.v2" "storage_key"

///|
extern "wasm" fn raw_wasm_web_lock_supported(
  inst : Int,
) -> Bool = "selune.web.v2" "web_lock_supported"

///|
extern "wasm" fn raw_wasm_web_lock_request(
  inst : Int,
  name : Int,
  on_ok : () -> Unit,
  on_err : (Int, Int) -> Unit,
) -> Int = "selune.web.v2" "web_lock_request"

///|
extern "wasm" fn raw_wasm_dom_head(
  inst : Int,
) -> Int = "selune.web.v2" "dom_head"

///|
extern "wasm" fn raw_wasm_dom_body(
  inst : Int,
) -> Int = "selune.web.v2" "dom_body"

///|
extern "wasm" fn raw_wasm_dom_get(
  inst : Int,
  id : Int,
) -> Int = "selune.web.v2" "dom_get"

///|
extern "wasm" fn raw_wasm_dom_exists(
  inst : Int,
  id : Int,
) -> Bool = "selune.web.v2" "dom_exists"

///|
extern "wasm" fn raw_wasm_dom_create(
  inst : Int,
  tag : Int,
) -> Int = "selune.web.v2" "dom_create"

///|
extern "wasm" fn raw_wasm_dom_create_text(
  inst : Int,
  text : Int,
) -> Int = "selune.web.v2" "dom_create_text"

///|
extern "wasm" fn raw_wasm_dom_release(
  inst : Int,
  el : Int,
) -> Unit = "selune.web.v2" "dom_release"

///|
extern "wasm" fn raw_wasm_el_set_text(
  inst : Int,
  el : Int,
  text : Int,
) -> Bool = "selune.web.v2" "el_set_text"

///|
extern "wasm" fn raw_wasm_el_get_text(
  inst : Int,
  el : Int,
) -> Int = "selune.web.v2" "el_get_text"

///|
extern "wasm" fn raw_wasm_el_set_class(
  inst : Int,
  el : Int,
  cls : Int,
) -> Bool = "selune.web.v2" "el_set_class"

///|
extern "wasm" fn raw_wasm_el_set_attr(
  inst : Int,
  el : Int,
  name : Int,
  value : Int,
) -> Bool = "selune.web.v2" "el_set_attr"

///|
extern "wasm" fn raw_wasm_el_remove_attr(
  inst : Int,
  el : Int,
  name : Int,
) -> Bool = "selune.web.v2" "el_remove_attr"

///|
extern "wasm" fn raw_wasm_el_get_attr(
  inst : Int,
  el : Int,
  name : Int,
) -> Int = "selune.web.v2" "el_get_attr"

///|
extern "wasm" fn raw_wasm_el_set_prop_str(
  inst : Int,
  el : Int,
  name : Int,
  value : Int,
) -> Bool = "selune.web.v2" "el_set_prop_str"

///|
extern "wasm" fn raw_wasm_el_get_prop_str(
  inst : Int,
  el : Int,
  name : Int,
) -> Int = "selune.web.v2" "el_get_prop_str"

///|
extern "wasm" fn raw_wasm_el_set_prop_bool(
  inst : Int,
  el : Int,
  name : Int,
  value : Bool,
) -> Bool = "selune.web.v2" "el_set_prop_bool"

///|
extern "wasm" fn raw_wasm_el_get_prop_bool(
  inst : Int,
  el : Int,
  name : Int,
) -> Bool = "selune.web.v2" "el_get_prop_bool"

///|
extern "wasm" fn raw_wasm_el_append_child(
  inst : Int,
  parent : Int,
  child : Int,
) -> Bool = "selune.web.v2" "el_append_child"

///|
extern "wasm" fn raw_wasm_el_insert_before(
  inst : Int,
  parent : Int,
  child : Int,
  reference : Int,
) -> Bool = "selune.web.v2" "el_insert_before"

///|
extern "wasm" fn raw_wasm_el_remove_child(
  inst : Int,
  parent : Int,
  child : Int,
) -> Bool = "selune.web.v2" "el_remove_child"

///|
extern "wasm" fn raw_wasm_el_parent(
  inst : Int,
  el : Int,
) -> Int = "selune.web.v2" "el_parent"

///|
extern "wasm" fn raw_wasm_el_child_count(
  inst : Int,
  el : Int,
) -> Int = "selune.web.v2" "el_child_count"

///|
extern "wasm" fn raw_wasm_el_child_at(
  inst : Int,
  el : Int,
  index : Int,
) -> Int = "selune.web.v2" "el_child_at"

///|
extern "wasm" fn raw_wasm_el_node_type(
  inst : Int,
  el : Int,
) -> Int = "selune.web.v2" "el_node_type"

///|
extern "wasm" fn raw_wasm_el_tag_name(
  inst : Int,
  el : Int,
) -> Int = "selune.web.v2" "el_tag_name"

///|
extern "wasm" fn raw_wasm_el_is_connected(
  inst : Int,
  el : Int,
) -> Bool = "selune.web.v2" "el_is_connected"

///|
extern "wasm" fn raw_wasm_el_matches_doc_id(
  inst : Int,
  el : Int,
  id : Int,
) -> Bool = "selune.web.v2" "el_matches_doc_id"

///|
extern "wasm" fn raw_wasm_el_attr_names_json(
  inst : Int,
  el : Int,
) -> Int = "selune.web.v2" "el_attr_names_json"

///|
extern "wasm" fn raw_wasm_el_same(
  inst : Int,
  a : Int,
  b : Int,
) -> Bool = "selune.web.v2" "el_same"

///|
extern "wasm" fn raw_wasm_el_canonical(
  inst : Int,
  el : Int,
) -> Int = "selune.web.v2" "el_canonical"

///|
extern "wasm" fn raw_wasm_el_remove(
  inst : Int,
  el : Int,
) -> Unit = "selune.web.v2" "el_remove"

///|
extern "wasm" fn raw_wasm_el_click(
  inst : Int,
  el : Int,
) -> Unit = "selune.web.v2" "el_click"

///|
extern "wasm" fn raw_wasm_el_focus(
  inst : Int,
  el : Int,
) -> Unit = "selune.web.v2" "el_focus"

///|
extern "wasm" fn raw_wasm_el_blur(
  inst : Int,
  el : Int,
) -> Unit = "selune.web.v2" "el_blur"

///|
extern "wasm" fn raw_wasm_el_set_selection(
  inst : Int,
  el : Int,
  start : Int,
  end : Int,
  backward : Bool,
) -> Bool = "selune.web.v2" "el_set_selection"

///|
extern "wasm" fn raw_wasm_el_set_selection_dir(
  inst : Int,
  el : Int,
  start : Int,
  end : Int,
  direction : Int,
) -> Bool = "selune.web.v2" "el_set_selection_dir"

///|
extern "wasm" fn raw_wasm_el_get_selection_start(
  inst : Int,
  el : Int,
) -> Int = "selune.web.v2" "el_get_selection_start"

///|
extern "wasm" fn raw_wasm_el_get_selection_end(
  inst : Int,
  el : Int,
) -> Int = "selune.web.v2" "el_get_selection_end"

///|
extern "wasm" fn raw_wasm_el_get_selection_direction(
  inst : Int,
  el : Int,
) -> Int = "selune.web.v2" "el_get_selection_direction"

///|
extern "wasm" fn raw_wasm_el_scroll_into_view(
  inst : Int,
  el : Int,
  smooth : Bool,
) -> Unit = "selune.web.v2" "el_scroll_into_view"

///|
extern "wasm" fn raw_wasm_el_measure_rect_json(
  inst : Int,
  el : Int,
) -> Int = "selune.web.v2" "el_measure_rect_json"

///|
extern "wasm" fn raw_wasm_el_show_modal(
  inst : Int,
  el : Int,
) -> Bool = "selune.web.v2" "el_show_modal"

///|
extern "wasm" fn raw_wasm_el_close_dialog(
  inst : Int,
  el : Int,
) -> Unit = "selune.web.v2" "el_close_dialog"

///|
extern "wasm" fn raw_wasm_el_show_popover(
  inst : Int,
  el : Int,
) -> Bool = "selune.web.v2" "el_show_popover"

///|
extern "wasm" fn raw_wasm_el_hide_popover(
  inst : Int,
  el : Int,
) -> Unit = "selune.web.v2" "el_hide_popover"

///|
extern "wasm" fn raw_wasm_doc_active_element(
  inst : Int,
) -> Int = "selune.web.v2" "doc_active_element"

///|
extern "wasm" fn raw_wasm_canvas_create(
  inst : Int,
  width : Int,
  height : Int,
) -> Int = "selune.web.v2" "canvas_create"

///|
extern "wasm" fn raw_wasm_canvas_resize(
  inst : Int,
  el : Int,
  width : Int,
  height : Int,
) -> Bool = "selune.web.v2" "canvas_resize"

///|
extern "wasm" fn raw_wasm_el_add_event_listener(
  inst : Int,
  el : Int,
  event_type : Int,
  capture : Bool,
  passive : Bool,
  cb : (Int) -> Bool,
) -> Int = "selune.web.v2" "el_add_event_listener"

///|
extern "wasm" fn raw_wasm_doc_add_event_listener(
  inst : Int,
  event_type : Int,
  capture : Bool,
  passive : Bool,
  cb : (Int, Int) -> Bool,
) -> Int = "selune.web.v2" "doc_add_event_listener"

///|
extern "wasm" fn raw_wasm_el_remove_event_listener(
  inst : Int,
  listener_id : Int,
) -> Unit = "selune.web.v2" "el_remove_event_listener"

///|
extern "wasm" fn raw_wasm_window_scroll_to(
  inst : Int,
  x : Int,
  y : Int,
) -> Unit = "selune.web.v2" "window_scroll_to"

///|
extern "wasm" fn raw_wasm_history_push_state(
  inst : Int,
  url : Int,
) -> Bool = "selune.web.v2" "history_push_state"

///|
extern "wasm" fn raw_wasm_history_replace_state(
  inst : Int,
  url : Int,
) -> Bool = "selune.web.v2" "history_replace_state"

///|
extern "wasm" fn raw_wasm_location_href(
  inst : Int,
) -> Int = "selune.web.v2" "location_href"

///|
extern "wasm" fn raw_wasm_location_origin(
  inst : Int,
) -> Int = "selune.web.v2" "location_origin"

///|
extern "wasm" fn raw_wasm_window_on_popstate(
  inst : Int,
  cb : (Int) -> Unit,
) -> Int = "selune.web.v2" "window_on_popstate"

///|
extern "wasm" fn raw_wasm_window_on_storage(
  inst : Int,
  cb : (Int, Int) -> Unit,
) -> Int = "selune.web.v2" "window_on_storage"

///|
extern "wasm" fn raw_wasm_window_remove_listener(
  inst : Int,
  listener_id : Int,
) -> Unit = "selune.web.v2" "window_remove_listener"

///|
extern "wasm" fn raw_wasm_media_query_matches(
  inst : Int,
  query : Int,
) -> Bool = "selune.web.v2" "media_query_matches"

///|
extern "wasm" fn raw_wasm_media_query_subscribe(
  inst : Int,
  query : Int,
  cb : (Bool) -> Unit,
) -> Int = "selune.web.v2" "media_query_subscribe"

///|
extern "wasm" fn raw_wasm_media_query_unsubscribe(
  inst : Int,
  listener_id : Int,
) -> Unit = "selune.web.v2" "media_query_unsubscribe"

///|
extern "wasm" fn raw_wasm_audio_unlock_supported(
  inst : Int,
) -> Bool = "selune.web.v2" "audio_unlock_supported"

///|
extern "wasm" fn raw_wasm_audio_context_create(
  inst : Int,
) -> Int = "selune.web.v2" "audio_context_create"

///|
extern "wasm" fn raw_wasm_audio_context_state(
  inst : Int,
  ctx : Int,
) -> Int = "selune.web.v2" "audio_context_state"

///|
extern "wasm" fn raw_wasm_audio_context_current_time(
  inst : Int,
  ctx : Int,
) -> Double = "selune.web.v2" "audio_context_current_time"

///|
extern "wasm" fn raw_wasm_audio_context_destination(
  inst : Int,
  ctx : Int,
) -> Int = "selune.web.v2" "audio_context_destination"

///|
extern "wasm" fn raw_wasm_audio_context_resume(
  inst : Int,
  ctx : Int,
  on_ok : () -> Unit,
  on_err : (Int, Int) -> Unit,
) -> Int = "selune.web.v2" "audio_context_resume"

///|
extern "wasm" fn raw_wasm_audio_context_create_oscillator(
  inst : Int,
  ctx : Int,
) -> Int = "selune.web.v2" "audio_context_create_oscillator"

///|
extern "wasm" fn raw_wasm_audio_context_create_gain(
  inst : Int,
  ctx : Int,
) -> Int = "selune.web.v2" "audio_context_create_gain"

///|
extern "wasm" fn raw_wasm_audio_context_create_stereo_panner(
  inst : Int,
  ctx : Int,
) -> Int = "selune.web.v2" "audio_context_create_stereo_panner"

///|
extern "wasm" fn raw_wasm_oscillator_set_frequency(
  inst : Int,
  osc : Int,
  freq_hz : Double,
) -> Bool = "selune.web.v2" "oscillator_set_frequency"

///|
extern "wasm" fn raw_wasm_gain_set_value(
  inst : Int,
  gain : Int,
  value : Double,
) -> Bool = "selune.web.v2" "gain_set_value"

///|
extern "wasm" fn raw_wasm_stereo_panner_set_pan(
  inst : Int,
  panner : Int,
  pan : Double,
) -> Bool = "selune.web.v2" "stereo_panner_set_pan"

///|
extern "wasm" fn raw_wasm_oscillator_connect_gain(
  inst : Int,
  osc : Int,
  dst : Int,
) -> Bool = "selune.web.v2" "oscillator_connect_gain"

///|
extern "wasm" fn raw_wasm_gain_connect_panner(
  inst : Int,
  gain : Int,
  dst : Int,
) -> Bool = "selune.web.v2" "gain_connect_panner"

///|
extern "wasm" fn raw_wasm_gain_connect_destination(
  inst : Int,
  gain : Int,
  dst : Int,
) -> Bool = "selune.web.v2" "gain_connect_destination"

///|
extern "wasm" fn raw_wasm_panner_connect_destination(
  inst : Int,
  panner : Int,
  dst : Int,
) -> Bool = "selune.web.v2" "panner_connect_destination"

///|
extern "wasm" fn raw_wasm_oscillator_start(
  inst : Int,
  osc : Int,
) -> Bool = "selune.web.v2" "oscillator_start"

///|
extern "wasm" fn raw_wasm_oscillator_stop_at(
  inst : Int,
  osc : Int,
  when_sec : Double,
) -> Bool = "selune.web.v2" "oscillator_stop_at"

///|
extern "wasm" fn raw_wasm_audio_context_release(
  inst : Int,
  ctx : Int,
) -> Unit = "selune.web.v2" "audio_context_release"

///|
extern "wasm" fn raw_wasm_oscillator_release(
  inst : Int,
  osc : Int,
) -> Unit = "selune.web.v2" "oscillator_release"

///|
extern "wasm" fn raw_wasm_gain_release(
  inst : Int,
  gain : Int,
) -> Unit = "selune.web.v2" "gain_release"

///|
extern "wasm" fn raw_wasm_stereo_panner_release(
  inst : Int,
  panner : Int,
) -> Unit = "selune.web.v2" "stereo_panner_release"

///|
extern "wasm" fn raw_wasm_audio_destination_release(
  inst : Int,
  dst : Int,
) -> Unit = "selune.web.v2" "audio_destination_release"

///|
extern "wasm" fn raw_wasm_blob_create_url(
  inst : Int,
  content : Int,
  mime_type : Int,
) -> Int = "selune.web.v2" "blob_create_url"

///|
extern "wasm" fn raw_wasm_blob_revoke_url(
  inst : Int,
  url : Int,
) -> Unit = "selune.web.v2" "blob_revoke_url"

///|
extern "wasm" fn raw_wasm_file_read_text_async(
  inst : Int,
  name : Int,
  on_ok : (Int) -> Unit,
  on_err : (Int, Int) -> Unit,
) -> Int = "selune.web.v2" "file_read_text_async"

///|
fn wasm_gc_build_live_transport() -> WasmHostTransport {
  {
    bridge_handshake: fn(a, m) { raw_wasm_bridge_handshake(a, m) },
    bridge_dispose: fn(i) { raw_wasm_bridge_dispose(i) },
    handle_release: fn(i, h) { raw_wasm_handle_release(i, h) },
    handle_retain: fn(i, h) { raw_wasm_handle_retain(i, h) },
    cancel_async: fn(i, c) { raw_wasm_cancel_async(i, c) },
    str_drop: fn(i, s) { raw_wasm_str_drop(i, s) },
    is_browser: fn(i) { raw_wasm_is_browser(i) },
    now_ms: fn(i) { raw_wasm_now_ms(i) },
    set_timeout: fn(i, a0, a1) { raw_wasm_set_timeout(i, a0, a1) },
    clear_timeout: fn(i, a0) { raw_wasm_clear_timeout(i, a0) },
    request_animation_frame: fn(i, a0) { raw_wasm_request_animation_frame(i, a0) },
    cancel_animation_frame: fn(i, a0) { raw_wasm_cancel_animation_frame(i, a0) },
    queue_microtask: fn(i, a0) { raw_wasm_queue_microtask(i, a0) },
    microtask_supported: fn(i) { raw_wasm_microtask_supported(i) },
    random_hex: fn(i) { raw_wasm_random_hex(i) },
    storage_read_tagged: fn(i, a0) { raw_wasm_storage_read_tagged(i, a0) },
    storage_write_code: fn(i, a0, a1) { raw_wasm_storage_write_code(i, a0, a1) },
    storage_remove_code: fn(i, a0) { raw_wasm_storage_remove_code(i, a0) },
    storage_len: fn(i) { raw_wasm_storage_len(i) },
    storage_key: fn(i, a0) { raw_wasm_storage_key(i, a0) },
    web_lock_supported: fn(i) { raw_wasm_web_lock_supported(i) },
    web_lock_request: fn(i, a0, ok, err) { raw_wasm_web_lock_request(i, a0, ok, err) },
    dom_head: fn(i) { raw_wasm_dom_head(i) },
    dom_body: fn(i) { raw_wasm_dom_body(i) },
    dom_get: fn(i, a0) { raw_wasm_dom_get(i, a0) },
    dom_exists: fn(i, a0) { raw_wasm_dom_exists(i, a0) },
    dom_create: fn(i, a0) { raw_wasm_dom_create(i, a0) },
    dom_create_text: fn(i, a0) { raw_wasm_dom_create_text(i, a0) },
    dom_release: fn(i, a0) { raw_wasm_dom_release(i, a0) },
    el_set_text: fn(i, a0, a1) { raw_wasm_el_set_text(i, a0, a1) },
    el_get_text: fn(i, a0) { raw_wasm_el_get_text(i, a0) },
    el_set_class: fn(i, a0, a1) { raw_wasm_el_set_class(i, a0, a1) },
    el_set_attr: fn(i, a0, a1, a2) { raw_wasm_el_set_attr(i, a0, a1, a2) },
    el_remove_attr: fn(i, a0, a1) { raw_wasm_el_remove_attr(i, a0, a1) },
    el_get_attr: fn(i, a0, a1) { raw_wasm_el_get_attr(i, a0, a1) },
    el_set_prop_str: fn(i, a0, a1, a2) { raw_wasm_el_set_prop_str(i, a0, a1, a2) },
    el_get_prop_str: fn(i, a0, a1) { raw_wasm_el_get_prop_str(i, a0, a1) },
    el_set_prop_bool: fn(i, a0, a1, a2) { raw_wasm_el_set_prop_bool(i, a0, a1, a2) },
    el_get_prop_bool: fn(i, a0, a1) { raw_wasm_el_get_prop_bool(i, a0, a1) },
    el_append_child: fn(i, a0, a1) { raw_wasm_el_append_child(i, a0, a1) },
    el_insert_before: fn(i, a0, a1, a2) { raw_wasm_el_insert_before(i, a0, a1, a2) },
    el_remove_child: fn(i, a0, a1) { raw_wasm_el_remove_child(i, a0, a1) },
    el_parent: fn(i, a0) { raw_wasm_el_parent(i, a0) },
    el_child_count: fn(i, a0) { raw_wasm_el_child_count(i, a0) },
    el_child_at: fn(i, a0, a1) { raw_wasm_el_child_at(i, a0, a1) },
    el_node_type: fn(i, a0) { raw_wasm_el_node_type(i, a0) },
    el_tag_name: fn(i, a0) { raw_wasm_el_tag_name(i, a0) },
    el_is_connected: fn(i, a0) { raw_wasm_el_is_connected(i, a0) },
    el_matches_doc_id: fn(i, a0, a1) { raw_wasm_el_matches_doc_id(i, a0, a1) },
    el_attr_names_json: fn(i, a0) { raw_wasm_el_attr_names_json(i, a0) },
    el_same: fn(i, a0, a1) { raw_wasm_el_same(i, a0, a1) },
    el_canonical: fn(i, a0) { raw_wasm_el_canonical(i, a0) },
    el_remove: fn(i, a0) { raw_wasm_el_remove(i, a0) },
    el_click: fn(i, a0) { raw_wasm_el_click(i, a0) },
    el_focus: fn(i, a0) { raw_wasm_el_focus(i, a0) },
    el_blur: fn(i, a0) { raw_wasm_el_blur(i, a0) },
    el_set_selection: fn(i, a0, a1, a2, a3) { raw_wasm_el_set_selection(i, a0, a1, a2, a3) },
    el_set_selection_dir: fn(i, a0, a1, a2, a3) { raw_wasm_el_set_selection_dir(i, a0, a1, a2, a3) },
    el_get_selection_start: fn(i, a0) { raw_wasm_el_get_selection_start(i, a0) },
    el_get_selection_end: fn(i, a0) { raw_wasm_el_get_selection_end(i, a0) },
    el_get_selection_direction: fn(i, a0) { raw_wasm_el_get_selection_direction(i, a0) },
    el_scroll_into_view: fn(i, a0, a1) { raw_wasm_el_scroll_into_view(i, a0, a1) },
    el_measure_rect_json: fn(i, a0) { raw_wasm_el_measure_rect_json(i, a0) },
    el_show_modal: fn(i, a0) { raw_wasm_el_show_modal(i, a0) },
    el_close_dialog: fn(i, a0) { raw_wasm_el_close_dialog(i, a0) },
    el_show_popover: fn(i, a0) { raw_wasm_el_show_popover(i, a0) },
    el_hide_popover: fn(i, a0) { raw_wasm_el_hide_popover(i, a0) },
    doc_active_element: fn(i) { raw_wasm_doc_active_element(i) },
    canvas_create: fn(i, a0, a1) { raw_wasm_canvas_create(i, a0, a1) },
    canvas_resize: fn(i, a0, a1, a2) { raw_wasm_canvas_resize(i, a0, a1, a2) },
    el_add_event_listener: fn(i, a0, a1, a2, a3, a4) { raw_wasm_el_add_event_listener(i, a0, a1, a2, a3, a4) },
    doc_add_event_listener: fn(i, a0, a1, a2, a3) { raw_wasm_doc_add_event_listener(i, a0, a1, a2, a3) },
    el_remove_event_listener: fn(i, a0) { raw_wasm_el_remove_event_listener(i, a0) },
    window_scroll_to: fn(i, a0, a1) { raw_wasm_window_scroll_to(i, a0, a1) },
    history_push_state: fn(i, a0) { raw_wasm_history_push_state(i, a0) },
    history_replace_state: fn(i, a0) { raw_wasm_history_replace_state(i, a0) },
    location_href: fn(i) { raw_wasm_location_href(i) },
    location_origin: fn(i) { raw_wasm_location_origin(i) },
    window_on_popstate: fn(i, a0) { raw_wasm_window_on_popstate(i, a0) },
    window_on_storage: fn(i, a0) { raw_wasm_window_on_storage(i, a0) },
    window_remove_listener: fn(i, a0) { raw_wasm_window_remove_listener(i, a0) },
    media_query_matches: fn(i, a0) { raw_wasm_media_query_matches(i, a0) },
    media_query_subscribe: fn(i, a0, a1) { raw_wasm_media_query_subscribe(i, a0, a1) },
    media_query_unsubscribe: fn(i, a0) { raw_wasm_media_query_unsubscribe(i, a0) },
    audio_unlock_supported: fn(i) { raw_wasm_audio_unlock_supported(i) },
    audio_context_create: fn(i) { raw_wasm_audio_context_create(i) },
    audio_context_state: fn(i, a0) { raw_wasm_audio_context_state(i, a0) },
    audio_context_current_time: fn(i, a0) { raw_wasm_audio_context_current_time(i, a0) },
    audio_context_destination: fn(i, a0) { raw_wasm_audio_context_destination(i, a0) },
    audio_context_resume: fn(i, a0, ok, err) { raw_wasm_audio_context_resume(i, a0, ok, err) },
    audio_context_create_oscillator: fn(i, a0) { raw_wasm_audio_context_create_oscillator(i, a0) },
    audio_context_create_gain: fn(i, a0) { raw_wasm_audio_context_create_gain(i, a0) },
    audio_context_create_stereo_panner: fn(i, a0) { raw_wasm_audio_context_create_stereo_panner(i, a0) },
    oscillator_set_frequency: fn(i, a0, a1) { raw_wasm_oscillator_set_frequency(i, a0, a1) },
    gain_set_value: fn(i, a0, a1) { raw_wasm_gain_set_value(i, a0, a1) },
    stereo_panner_set_pan: fn(i, a0, a1) { raw_wasm_stereo_panner_set_pan(i, a0, a1) },
    oscillator_connect_gain: fn(i, a0, a1) { raw_wasm_oscillator_connect_gain(i, a0, a1) },
    gain_connect_panner: fn(i, a0, a1) { raw_wasm_gain_connect_panner(i, a0, a1) },
    gain_connect_destination: fn(i, a0, a1) { raw_wasm_gain_connect_destination(i, a0, a1) },
    panner_connect_destination: fn(i, a0, a1) { raw_wasm_panner_connect_destination(i, a0, a1) },
    oscillator_start: fn(i, a0) { raw_wasm_oscillator_start(i, a0) },
    oscillator_stop_at: fn(i, a0, a1) { raw_wasm_oscillator_stop_at(i, a0, a1) },
    audio_context_release: fn(i, a0) { raw_wasm_audio_context_release(i, a0) },
    oscillator_release: fn(i, a0) { raw_wasm_oscillator_release(i, a0) },
    gain_release: fn(i, a0) { raw_wasm_gain_release(i, a0) },
    stereo_panner_release: fn(i, a0) { raw_wasm_stereo_panner_release(i, a0) },
    audio_destination_release: fn(i, a0) { raw_wasm_audio_destination_release(i, a0) },
    blob_create_url: fn(i, a0, a1) { raw_wasm_blob_create_url(i, a0, a1) },
    blob_revoke_url: fn(i, a0) { raw_wasm_blob_revoke_url(i, a0) },
    file_read_text_async: fn(i, a0, ok, err) { raw_wasm_file_read_text_async(i, a0, ok, err) },
  }
}
