///|
/// Core immutable WebIDL event payloads, async abort/target contracts,
/// bounded MessageLog, and VirtualList windowing for Selûne Web (`SWB-001`, `SWB-003`, `SWB-017`, `SWB-018`, `SWB-022`).

///|
/// Typed error returned by browser-only bindings on non-browser targets
/// or when an async browser binding is aborted or rejected (`SWB-001`, `SWB-022`).
#derive(Eq, Debug)
pub(all) enum TargetError {
  UnsupportedTarget(String)
  Aborted(String)
  HostError(String)
}

///|
/// Cooperative cancellation handle for callback-based async WebIDL bindings (`SWB-022`).
/// JS Promises remain encapsulated inside the JS target adapter.
pub struct AbortHandle {
  priv abort_fn : () -> Unit
  priv mut aborted : Bool
}

///|
pub fn AbortHandle::new(abort_fn : () -> Unit) -> AbortHandle {
  { abort_fn, aborted: false }
}

///|
pub fn AbortHandle::noop() -> AbortHandle {
  { abort_fn: fn() { () }, aborted: false }
}

///|
pub fn AbortHandle::abort(self : AbortHandle) -> Unit {
  if !self.aborted {
    self.aborted = true
    (self.abort_fn)()
  }
}

///|
pub fn AbortHandle::is_aborted(self : AbortHandle) -> Bool {
  self.aborted
}

///|
/// Declarative event options (`SWB-008`, `SWB-025`).
#derive(Eq, Debug)
pub(all) struct EventOptions {
  prevent_default : Bool
  passive : Bool
}

///|
/// Normalized keyboard event payload (`SWB-003`).
#derive(Eq, Debug)
pub(all) struct KeyPayload {
  key : String
  code : String
  ctrl : Bool
  alt : Bool
  shift : Bool
  meta : Bool
  repeat : Bool
  composing : Bool
}

///|
/// Normalized pointer event payload (`SWB-003`).
#derive(Eq, Debug)
pub(all) struct PointerPayload {
  client_x : Double
  client_y : Double
  button : Int
  buttons : Int
  pointer_id : Int
}

///|
/// Normalized input event payload (`SWB-003`, `SWB-009`).
#derive(Eq, Debug)
pub(all) struct InputPayload {
  value : String
  selection_start : Int
  selection_end : Int
  composing : Bool
}

///|
/// Normalized custom DOM event payload (`SWB-003`).
#derive(Eq, Debug)
pub(all) struct CustomEventPayload {
  event_type : String
  detail : String
}

///|
/// Plain immutable union of normalized browser event payloads (`SWB-003`).
/// Zero raw DOM event handles cross the application boundary.
#derive(Eq, Debug)
pub(all) enum NormalizedEvent {
  Key(KeyPayload)
  Pointer(PointerPayload)
  Input(InputPayload)
  Custom(CustomEventPayload)
}

///|
fn json_obj_str(obj : Map[String, Json], key : String) -> String {
  match obj.get(key) {
    Some(String(s)) => s
    _ => ""
  }
}

///|
fn json_obj_bool(obj : Map[String, Json], key : String) -> Bool {
  match obj.get(key) {
    Some(True) => true
    _ => false
  }
}

///|
fn json_obj_double(obj : Map[String, Json], key : String) -> Double {
  match obj.get(key) {
    Some(Number(n, ..)) => n
    _ => 0.0
  }
}

///|
fn json_obj_int(obj : Map[String, Json], key : String, default_val : Int) -> Int {
  match obj.get(key) {
    Some(Number(n, ..)) => n.to_int()
    _ => default_val
  }
}

///|
/// Decodes a serialized normalized DOM event JSON payload from `el_add_event_listener`
/// into a plain immutable MoonBit `NormalizedEvent` (`SWB-003`).
pub fn decode_normalized_event(
  event_type : String,
  raw_json : String,
) -> NormalizedEvent {
  let parsed : Json? = try Some(@json.parse(raw_json)) catch {
    _ => None
  }
  let obj : Map[String, Json] = match parsed {
    Some(Object(m)) => m
    _ => Map([])
  }
  let resolved_type = {
    let t = json_obj_str(obj, "type")
    if t.is_empty() {
      event_type
    } else {
      t
    }
  }
  if resolved_type == "keydown" ||
    resolved_type == "keyup" ||
    resolved_type == "keypress" {
    Key({
      key: json_obj_str(obj, "key"),
      code: json_obj_str(obj, "code"),
      ctrl: json_obj_bool(obj, "ctrl"),
      alt: json_obj_bool(obj, "alt"),
      shift: json_obj_bool(obj, "shift"),
      meta: json_obj_bool(obj, "meta"),
      repeat: json_obj_bool(obj, "repeat"),
      composing: json_obj_bool(obj, "composing"),
    })
  } else if resolved_type == "pointerdown" ||
    resolved_type == "pointerup" ||
    resolved_type == "pointermove" ||
    resolved_type == "pointercancel" ||
    resolved_type == "click" ||
    resolved_type == "mousedown" ||
    resolved_type == "mouseup" {
    Pointer({
      client_x: json_obj_double(obj, "clientX"),
      client_y: json_obj_double(obj, "clientY"),
      button: json_obj_int(obj, "button", 0),
      buttons: json_obj_int(obj, "buttons", 0),
      pointer_id: json_obj_int(obj, "pointerId", 0),
    })
  } else if resolved_type == "input" ||
    resolved_type == "change" ||
    resolved_type == "beforeinput" ||
    resolved_type == "compositionstart" ||
    resolved_type == "compositionupdate" ||
    resolved_type == "compositionend" {
    Input({
      value: json_obj_str(obj, "value"),
      selection_start: json_obj_int(obj, "selectionStart", -1),
      selection_end: json_obj_int(obj, "selectionEnd", -1),
      composing: json_obj_bool(obj, "composing"),
    })
  } else {
    Custom({ event_type: resolved_type, detail: json_obj_str(obj, "detail") })
  }
}

///|
/// Bounded message log with true O(1) circular ring buffer, head tracking,
/// and time-travel cursor (`SWB-017`, `SWB-027`).
/// Transitions are enforced by `@proofs.messagelog_ring_step`.
pub struct MessageLog[M] {
  capacity : Int
  mut count : Int
  mut head : Int
  mut cursor : Int
  mut evicted_count : Int
  ring : Array[M?]
}

///|
pub fn[M] MessageLog::new(capacity : Int) -> MessageLog[M] {
  let cap = if capacity < 1 {
    1
  } else if capacity > 1024 {
    1024
  } else {
    capacity
  }
  {
    capacity: cap,
    count: 0,
    head: 0,
    cursor: 0,
    evicted_count: 0,
    ring: Array::make(cap, None),
  }
}

///|
pub fn[M] MessageLog::record(self : MessageLog[M], msg : M) -> Unit {
  let prev_count = self.count
  let prev_head = self.head
  let cap = self.capacity
  let req = if prev_count < cap { prev_count + 1 } else { cap }
  let (next_count, next_head, next_cursor, evicted) = @proofs.messagelog_ring_step(
    prev_count,
    prev_head,
    cap,
    1,
    req,
  )
  if evicted == 1 {
    self.ring[prev_head] = Some(msg)
    self.evicted_count += 1
  } else {
    let mut write_slot = prev_head + prev_count
    if write_slot >= cap {
      write_slot -= cap
    }
    self.ring[write_slot] = Some(msg)
  }
  self.count = next_count
  self.head = next_head
  self.cursor = next_cursor
}

///|
pub fn[M] MessageLog::seek(self : MessageLog[M], req_cursor : Int) -> Int {
  let bounded_req = if req_cursor < 0 {
    0
  } else if req_cursor > 1024 {
    1024
  } else {
    req_cursor
  }
  let (next_count, next_head, next_cursor, _) = @proofs.messagelog_ring_step(
    self.count,
    self.head,
    self.capacity,
    0,
    bounded_req,
  )
  self.count = next_count
  self.head = next_head
  self.cursor = next_cursor
  next_cursor
}

///|
pub fn[M] MessageLog::count(self : MessageLog[M]) -> Int {
  self.count
}

///|
pub fn[M] MessageLog::head(self : MessageLog[M]) -> Int {
  self.head
}

///|
pub fn[M] MessageLog::cursor(self : MessageLog[M]) -> Int {
  self.cursor
}

///|
pub fn[M] MessageLog::evicted_count(self : MessageLog[M]) -> Int {
  self.evicted_count
}

///|
pub fn[M] MessageLog::at(self : MessageLog[M], index : Int) -> M? {
  if index < 0 || index >= self.count {
    return None
  }
  let mut slot = self.head + index
  if slot >= self.capacity {
    slot -= self.capacity
  }
  self.ring[slot]
}

///|
/// Visible window computed by `VirtualList` (`SWB-018`).
#derive(Eq, Debug)
pub(all) struct VirtualRange {
  start_idx : Int
  end_idx : Int
}

///|
/// Computes a virtualized slice using `@proofs.virtual_window_bounds`
/// (supports up to 1,000,000,000 items, visible_cap <= 4096, overscan <= 1024).
pub fn virtual_window(
  first_visible : Int,
  total : Int,
  visible_cap : Int,
  overscan : Int,
) -> VirtualRange {
  let t = if total < 0 {
    0
  } else if total > 1000000000 {
    1000000000
  } else {
    total
  }
  let fv = if first_visible < 0 {
    0
  } else if first_visible > t {
    t
  } else {
    first_visible
  }
  let cap = if visible_cap < 0 {
    0
  } else if visible_cap > 4096 {
    4096
  } else {
    visible_cap
  }
  let os = if overscan < 0 {
    0
  } else if overscan > 1024 {
    1024
  } else {
    overscan
  }
  let (start_idx, end_idx) = @proofs.virtual_window_bounds(fv, t, cap, os)
  { start_idx, end_idx }
}
