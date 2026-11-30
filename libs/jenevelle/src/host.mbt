///|
/// Host-agnostic TEA runtime boundary, opaque generation-tagged `NodeId` handles,
/// proved kernel wrappers, `ModalStack`, deterministic in-memory `TestHost`, and
/// WebIDL-backed `BrowserHost` for Selûne Web (`SWB-004`..`SWB-011`, `SWB-023`, `SWB-025`).

///|
let host_id_counter : Ref[Int] = Ref(1)

///|
fn alloc_host_id() -> Int {
  let id = host_id_counter.val
  host_id_counter.val = id + 1
  id
}

///|
/// Opaque, host-scoped, generation-tagged DOM node handle (`SWB-004`, `SWB-023`).
/// Cannot be forged from raw integers outside `Host` implementations.
#derive(Eq, Debug)
pub struct NodeId {
  priv host_id : Int
  priv slot : Int
  priv gen : Int
}

///|
pub fn NodeId::host_id(self : NodeId) -> Int {
  self.host_id
}

///|
pub fn NodeId::slot(self : NodeId) -> Int {
  self.slot
}

///|
pub fn NodeId::generation(self : NodeId) -> Int {
  self.gen
}

///|
/// Typed error returned by `Host` operations and keyed reconciliation (`SWB-023`).
#derive(Eq, Debug)
pub(all) enum HostError {
  InvalidHandle
  ForeignHostHandle
  FreedHandle
  CycleDetected
  DuplicateSiblingKey(String)
  InvalidEventOptions(String)
  SiblingCountExceeded(count~ : Int, max~ : Int)
  TagMismatch(expected~ : String, actual~ : String)
  UnsafeMarkup(SafetyError)
  UnsupportedOnTarget
  NodeNotFound
  DomMutationFailed(String)
}

///|
/// Layout measurement rectangle returned by `Host::measure` (`SWB-007`, `SWB-023`).
#derive(Eq, Debug)
pub(all) struct DomRect {
  x : Double
  y : Double
  width : Double
  height : Double
  top : Double
  left : Double
  right : Double
  bottom : Double
}

///|
pub fn DomRect::zero() -> DomRect {
  {
    x: 0.0,
    y: 0.0,
    width: 0.0,
    height: 0.0,
    top: 0.0,
    left: 0.0,
    right: 0.0,
    bottom: 0.0,
  }
}

///|
/// Parses the JSON emitted by `el_measure_rect_json` into a `DomRect`.
pub fn parse_dom_rect_json(raw : String) -> DomRect? {
  if raw.is_empty() {
    return None
  }
  let parsed : Json? = try Some(@json.parse(raw)) catch {
    _ => None
  }
  match parsed {
    Some(Object(m)) =>
      Some({
        x: json_obj_double(m, "x"),
        y: json_obj_double(m, "y"),
        width: json_obj_double(m, "width"),
        height: json_obj_double(m, "height"),
        top: json_obj_double(m, "top"),
        left: json_obj_double(m, "left"),
        right: json_obj_double(m, "right"),
        bottom: json_obj_double(m, "bottom"),
      })
    _ => None
  }
}

///|
/// Validates a DOM string property write against HTML injection, `on*` handlers,
/// and element-aware URL sinks (`SWB-021`, `SWB-023`).
fn validate_dom_prop_str(
  tag : String,
  prop : String,
  value : String,
) -> Result[Unit, HostError] {
  match validate_element_prop_str(tag, prop, value) {
    Ok(_) => Ok(())
    Err(e) => Err(UnsafeMarkup(e))
  }
}

///|
/// Validates a DOM boolean property write under the shared `SWB-021` policy.
fn validate_dom_prop_bool(tag : String, prop : String) -> Result[Unit, HostError] {
  match validate_element_prop_bool(tag, prop) {
    Ok(_) => Ok(())
    Err(e) => Err(UnsafeMarkup(e))
  }
}

///|
fn lookup_map_ci(m : Map[String, String], target_lower : String) -> String? {
  match m.get(target_lower) {
    Some(v) => Some(v)
    None => {
      for k, v in m {
        if eq_ascii_ci(k, target_lower) {
          return Some(v)
        }
      }
      None
    }
  }
}

///|
/// Returns `true` iff assigning `prop = value` attempts a non-empty `value` write on
/// `<input type="file">`, which throws `InvalidStateError` in browsers (`F-14`).
fn is_file_input_nonempty_value_write(
  tag : String,
  attrs : Map[String, String],
  props_str : Map[String, String],
  prop : String,
  value : String,
) -> Bool {
  if !eq_ascii_ci(tag, "input") ||
    !eq_ascii_ci(prop, "value") ||
    value.is_empty() {
    return false
  }
  let input_type = match lookup_map_ci(props_str, "type") {
    Some(t) => t
    None =>
      match lookup_map_ci(attrs, "type") {
        Some(t) => t
        None => ""
      }
  }
  eq_ascii_ci(input_type, "file")
}

///|
/// Returns `true` iff the element tag + input type supports DOM text selection APIs (`SWB-009`).
/// Excludes `<input type="email">`, `<input type="number">`, checkboxes, etc.
pub fn supports_selection(tag : String, input_type : String) -> Bool {
  if eq_ascii_ci(tag, "textarea") {
    return true
  }
  if !eq_ascii_ci(tag, "input") {
    return false
  }
  match input_type.length() {
    0 => true
    3 => eq_ascii_ci(input_type, "url") || eq_ascii_ci(input_type, "tel")
    4 => eq_ascii_ci(input_type, "text")
    6 => eq_ascii_ci(input_type, "search")
    8 => eq_ascii_ci(input_type, "password")
    _ => false
  }
}

///|
/// Normalizes a DOM selection direction string to `"forward"`, `"backward"`, or `"none"`.
pub fn normalize_selection_direction(direction : String) -> String {
  if direction == "backward" {
    "backward"
  } else if direction == "none" {
    "none"
  } else {
    "forward"
  }
}

///|
/// Adjusts a UTF-16 code-unit offset so it never splits a surrogate pair (`SWB-009`).
pub fn adjust_utf16_surrogate_boundary(s : String, idx : Int) -> Int {
  let n = s.length()
  let clamped = if idx < 0 { 0 } else if idx > n { n } else { idx }
  if clamped > 0 && clamped < n {
    let prev_cu = s.code_unit_at(clamped - 1).to_int()
    let next_cu = s.code_unit_at(clamped).to_int()
    if prev_cu >= 0xD800 &&
      prev_cu <= 0xDBFF &&
      next_cu >= 0xDC00 &&
      next_cu <= 0xDFFF {
      return clamped - 1
    }
  }
  clamped
}

///|
/// Complete host-agnostic DOM/tree boundary (`SWB-004`, `SWB-023`).
/// All renderer mutations, property writes, listener registrations, selection updates,
/// layout measurements, scrolling, and modal/popover calls go exclusively through this trait.
pub(open) trait Host {
  host_id(Self) -> Int
  create_element(Self, tag : String) -> Result[NodeId, HostError]
  create_text(Self, text : String) -> NodeId
  set_text(Self, node : NodeId, text : String) -> Result[Unit, HostError]
  set_attr(Self, node : NodeId, name : String, value : String) -> Result[Unit, HostError]
  remove_attr(Self, node : NodeId, name : String) -> Result[Unit, HostError]
  set_property_str(Self, node : NodeId, prop : String, value : String) -> Result[Unit, HostError]
  set_property_bool(Self, node : NodeId, prop : String, value : Bool) -> Result[Unit, HostError]
  append_child(Self, parent : NodeId, child : NodeId) -> Result[Unit, HostError]
  insert_before(
    Self,
    parent : NodeId,
    child : NodeId,
    ref_child : NodeId?,
  ) -> Result[Unit, HostError]
  remove_child(Self, parent : NodeId, child : NodeId) -> Result[Unit, HostError]
  release_node(Self, node : NodeId) -> Result[Unit, HostError]
  focus(Self, node : NodeId) -> Result[Unit, HostError]
  blur(Self, node : NodeId) -> Result[Unit, HostError]
  set_selection(
    Self,
    node : NodeId,
    start : Int,
    end : Int,
    direction : String,
  ) -> Result[Unit, HostError]
  scroll_into_view(Self, node : NodeId) -> Result[Unit, HostError]
  measure(Self, node : NodeId) -> Result[DomRect, HostError]
  show_modal(Self, node : NodeId) -> Result[Unit, HostError]
  close_dialog(Self, node : NodeId) -> Result[Unit, HostError]
  show_popover(Self, node : NodeId) -> Result[Unit, HostError]
  hide_popover(Self, node : NodeId) -> Result[Unit, HostError]
  get_text(Self, node : NodeId) -> Result[String, HostError]
  get_attr(Self, node : NodeId, name : String) -> Result[String?, HostError]
  attr_names(Self, node : NodeId) -> Result[Array[String], HostError]
  get_property_str(Self, node : NodeId, prop : String) -> Result[String, HostError]
  get_property_bool(Self, node : NodeId, prop : String) -> Result[Bool, HostError]
  get_selection(Self, node : NodeId) -> Result[(Int, Int, String), HostError]
  node_tag(Self, node : NodeId) -> Result[String, HostError]
  children_of(Self, node : NodeId) -> Result[Array[NodeId], HostError]
  parent_of(Self, node : NodeId) -> Result[NodeId?, HostError]
  is_connected(Self, node : NodeId) -> Bool
  focused_node(Self) -> NodeId?
  mark_root(Self, node : NodeId) -> Result[Unit, HostError]
  discover_children(Self, parent : NodeId) -> Result[Unit, HostError]
  add_listener(
    Self,
    node : NodeId,
    event_name : String,
    capture : Bool,
    passive : Bool,
    cb : (NormalizedEvent) -> Bool,
  ) -> Result[Int, HostError]
  add_delegated_listener(
    Self,
    root : NodeId,
    event_name : String,
    passive : Bool,
    cb : (NodeId, NormalizedEvent) -> Bool,
  ) -> Result[Int, HostError]
  add_global_listener(
    Self,
    event_name : String,
    capture : Bool,
    passive : Bool,
    cb : (NormalizedEvent) -> Bool,
  ) -> Result[Int, HostError]
  remove_listener(Self, listener_id : Int) -> Unit
}

///|
/// Summary of a keyed reconciliation step (`SWB-005`).
#derive(Eq, Debug)
pub(all) struct KeyedDiffSummary {
  kept : Int
  inserted : Int
  removed : Int
}

///|
/// Counts preserved, inserted, and removed keys using `@proofs.keyed_diff_conserved`.
/// Rejects inputs exceeding the proved `100000` domain boundary with
/// `Err(SiblingCountExceeded)` rather than silently truncating (`SWB-005`).
pub fn compute_keyed_diff(
  prev_keys : Array[String],
  next_keys : Array[String],
) -> Result[KeyedDiffSummary, HostError] {
  let prev_len = prev_keys.length()
  let next_len = next_keys.length()
  if prev_len > 100000 {
    return Err(SiblingCountExceeded(count=prev_len, max=100000))
  }
  if next_len > 100000 {
    return Err(SiblingCountExceeded(count=next_len, max=100000))
  }
  let prev_set : Map[String, Bool] = Map([])
  for i = 0; i < prev_len; i = i + 1 {
    prev_set[prev_keys[i]] = true
  }
  let mut kept = 0
  let seen_next : Map[String, Bool] = Map([])
  for i = 0; i < next_len; i = i + 1 {
    let k = next_keys[i]
    if prev_set.contains(k) && !seen_next.contains(k) {
      seen_next[k] = true
      kept += 1
    }
  }
  let min_len = if prev_len < next_len { prev_len } else { next_len }
  let safe_kept = if kept > min_len { min_len } else { kept }
  let (inserted, removed) = @proofs.keyed_diff_conserved(
    prev_len,
    next_len,
    safe_kept,
  )
  Ok({ kept: safe_kept, inserted, removed })
}

///|
/// Command concurrency mode (`SWB-006`, `SWB-024`).
#derive(Eq, Debug)
pub(all) enum CommandMode {
  Latest
  Queue
  Concurrent
}

///|
/// Wrapping-epoch generation gate for `Latest` switch-mode cancellation (`SWB-006`, `SWB-024`).
/// Backed by `@proofs.command_gen_step` and `@proofs.command_switch_latest`.
pub struct CommandSwitchGate {
  mut active_epoch : Int
  mut active_gen : Int
  mut mounted : Bool
  mut exhausted : Bool
}

///|
pub fn CommandSwitchGate::new() -> CommandSwitchGate {
  { active_epoch: 0, active_gen: 0, mounted: true, exhausted: false }
}

///|
/// Creates a gate initialized at a specific `(epoch, gen)` inside `[0, 1000000]^2`
/// (useful for deterministic wrap and exhaustion testing per `SWB-006`).
pub fn CommandSwitchGate::at_state(
  epoch : Int,
  gen : Int,
) -> CommandSwitchGate {
  let e = if epoch < 0 {
    0
  } else if epoch > 1000000 {
    1000000
  } else {
    epoch
  }
  let g = if gen < 0 { 0 } else if gen > 1000000 { 1000000 } else { gen }
  { active_epoch: e, active_gen: g, mounted: true, exhausted: false }
}

///|
pub fn CommandSwitchGate::active_token(self : CommandSwitchGate) -> (Int, Int) {
  (self.active_epoch, self.active_gen)
}

///|
pub fn CommandSwitchGate::is_exhausted(self : CommandSwitchGate) -> Bool {
  self.exhausted
}

///|
/// Advances `(epoch, gen)` via `@proofs.command_gen_step`.
/// Returns `None` on fail-closed exhaustion or after unmount rather than saturating.
pub fn CommandSwitchGate::next_gen(self : CommandSwitchGate) -> (Int, Int)? {
  if !self.mounted || self.exhausted {
    return None
  }
  let (next_epoch, next_gen, exhausted) = @proofs.command_gen_step(
    self.active_epoch,
    self.active_gen,
  )
  if exhausted == 1 {
    self.exhausted = true
    return None
  }
  self.active_epoch = next_epoch
  self.active_gen = next_gen
  Some((next_epoch, next_gen))
}

///|
pub fn CommandSwitchGate::unmount(self : CommandSwitchGate) -> Unit {
  self.mounted = false
}

///|
pub fn CommandSwitchGate::accept(
  self : CommandSwitchGate,
  completed_epoch : Int,
  completed_gen : Int,
) -> Bool {
  if self.exhausted || !self.mounted {
    return false
  }
  if completed_epoch < 0 ||
    completed_epoch > 1000000 ||
    completed_gen < 0 ||
    completed_gen > 1000000 {
    return false
  }
  let mounted = if self.mounted { 1 } else { 0 }
  @proofs.command_switch_latest(
    self.active_epoch,
    self.active_gen,
    completed_epoch,
    completed_gen,
    mounted,
  ) ==
  1
}

///|
/// Delegated capture event dispatch decision (`SWB-008`, `SWB-025`).
#derive(Eq, Debug)
pub(all) struct DispatchDecision {
  prevent_default : Bool
  stop_propagation : Bool
}

///|
/// Rejects invalid `{ passive: true, prevent_default: true }` option combinations (`SWB-025`).
pub fn validate_event_options(opts : EventOptions) -> Result[EventOptions, String] {
  if opts.passive && opts.prevent_default {
    Err("passive listener cannot enable prevent_default")
  } else {
    Ok(opts)
  }
}

///|
/// Decides `preventDefault` / `stopPropagation` via `@proofs.event_dispatch_prevent`.
/// Rejects `prevent_default` whenever `opts.passive == true`.
pub fn decide_event_dispatch(
  has_msg : Bool,
  opts : EventOptions,
) -> DispatchDecision {
  let hm = if has_msg { 1 } else { 0 }
  let op = if opts.prevent_default { 1 } else { 0 }
  let pas = if opts.passive { 1 } else { 0 }
  let (prevent, stop) = @proofs.event_dispatch_prevent(hm, op, pas)
  { prevent_default: prevent == 1, stop_propagation: stop == 1 }
}

///|
/// Controlled input DOM reconciliation outcome (`SWB-009`).
/// Preserves clamped UTF-16 anchor/focus endpoints and `reversed` selection direction.
#derive(Eq, Debug)
pub(all) struct CaretReconcile {
  write_dom : Bool
  selection_start : Int
  selection_end : Int
  reversed : Bool
}

///|
/// Computes IME-safe controlled input reconciliation via `@proofs.controlled_caret_clamp`.
pub fn reconcile_controlled_input(
  composing : Bool,
  next_value : String,
  sel_start : Int,
  sel_end : Int,
) -> CaretReconcile {
  let c = if composing { 1 } else { 0 }
  let nlen = next_value.length()
  let clamped_len = if nlen > 1000000000 { 1000000000 } else { nlen }
  let s0 = if sel_start < 0 {
    0
  } else if sel_start > 1000000000 {
    1000000000
  } else {
    sel_start
  }
  let e0 = if sel_end < 0 {
    0
  } else if sel_end > 1000000000 {
    1000000000
  } else {
    sel_end
  }
  let (write_dom, cs, ce, reversed) = @proofs.controlled_caret_clamp(
    c,
    clamped_len,
    s0,
    e0,
  )
  {
    write_dom: write_dom == 1,
    selection_start: cs,
    selection_end: ce,
    reversed: reversed == 1,
  }
}

///|
/// Recorded modal dialog entry tracking opener and fallback focus targets (`SWB-010`).
#derive(Eq, Debug)
pub(all) struct ModalEntry {
  dialog_id : String
  dialog_node : NodeId?
  opener : NodeId?
  fallback : NodeId?
}

///|
/// Typed error returned by `ModalStack` operations (`SWB-010`).
#derive(Eq, Debug)
pub(all) enum ModalError {
  DepthOverflow
  NotFound(String)
  EmptyStack
  ShowModalFailed(String)
}

///|
/// LIFO modal `<dialog>` stack and `modal_hold`-aware shortcut gate (`SWB-010`, `SWB-011`).
pub struct ModalStack {
  mut depth : Int
  mut modal_holds : Int
  keyed_holds : Map[String, Bool]
  entries : Array[ModalEntry]
  dialog_listeners : Map[String, Array[Int]]
  mut next_open_gen : Int
  open_gens : Map[String, Int]
}

///|
pub fn ModalStack::new() -> ModalStack {
  {
    depth: 0,
    modal_holds: 0,
    keyed_holds: Map([]),
    entries: [],
    dialog_listeners: Map([]),
    next_open_gen: 0,
    open_gens: Map([]),
  }
}

///|
pub fn ModalStack::contains(self : ModalStack, dialog_id : String) -> Bool {
  for e in self.entries {
    if e.dialog_id == dialog_id {
      return true
    }
  }
  false
}

///|
pub fn ModalStack::depth(self : ModalStack) -> Int {
  self.depth
}

///|
pub fn ModalStack::is_active(self : ModalStack) -> Bool {
  self.depth > 0 || self.modal_holds > 0 || self.keyed_holds.length() > 0
}

///|
pub fn ModalStack::top(self : ModalStack) -> ModalEntry? {
  let n = self.entries.length()
  if n == 0 {
    None
  } else {
    Some(self.entries[n - 1])
  }
}

///|
pub fn ModalStack::acquire_hold(self : ModalStack) -> Unit {
  self.modal_holds += 1
}

///|
pub fn ModalStack::release_hold(self : ModalStack) -> Unit {
  if self.modal_holds > 0 {
    self.modal_holds -= 1
  }
}

///|
/// Acquires an idempotent keyed `modal_hold` token (e.g. non-dialog overlay) (`SWB-011`).
pub fn ModalStack::acquire_hold_key(self : ModalStack, key : String) -> Unit {
  self.keyed_holds[key] = true
}

///|
/// Releases a keyed `modal_hold` token (`SWB-011`).
pub fn ModalStack::release_hold_key(self : ModalStack, key : String) -> Unit {
  self.keyed_holds.remove(key)
}

///|
/// Clears all keyed and unkeyed `modal_hold` tokens (used on unmount teardown).
pub fn ModalStack::clear_all_holds(self : ModalStack) -> Unit {
  self.modal_holds = 0
  self.keyed_holds.clear()
}

///|
/// Pushes a modal dialog entry with optional dialog node, opener focus target,
/// and fallback focus target. Rejects overflow past depth 32 without mutating active modals.
pub fn ModalStack::push_modal(
  self : ModalStack,
  dialog_id : String,
  dialog_node~ : NodeId? = None,
  opener~ : NodeId? = None,
  fallback~ : NodeId? = None,
) -> Result[Unit, ModalError] {
  let (next_depth, _, ok) = @proofs.modal_stack_step(self.depth, 1)
  if ok == 1 {
    self.depth = next_depth
    self.entries.push({ dialog_id, dialog_node, opener, fallback })
    Ok(())
  } else {
    Err(DepthOverflow)
  }
}

///|
pub fn ModalStack::open(self : ModalStack, dialog_id : String) -> Bool {
  match self.push_modal(dialog_id) {
    Ok(_) => true
    Err(_) => false
  }
}

///|
/// Closes the topmost modal dialog. Returns `(closed_id, restore_focus)`.
pub fn ModalStack::close_top(self : ModalStack) -> (String?, Bool) {
  let (next_depth, restore_focus, ok) = @proofs.modal_stack_step(self.depth, 0)
  if ok == 1 {
    self.depth = next_depth
    let closed = match self.entries.pop() {
      Some(entry) => Some(entry.dialog_id)
      None => None
    }
    (closed, restore_focus == 1)
  } else {
    (None, false)
  }
}

///|
/// Closes the topmost modal entry, returning the full `ModalEntry` and `restore_focus` flag.
pub fn ModalStack::pop_top_entry(
  self : ModalStack,
) -> Result[(ModalEntry, Bool), ModalError] {
  let (next_depth, restore_focus, ok) = @proofs.modal_stack_step(self.depth, 0)
  if ok == 1 {
    self.depth = next_depth
    match self.entries.pop() {
      Some(entry) => Ok((entry, restore_focus == 1))
      None => Err(EmptyStack)
    }
  } else {
    Err(EmptyStack)
  }
}

///|
/// Removes a non-top modal dialog without disturbing the topmost modal's focus (`SWB-010`).
pub fn ModalStack::remove_non_top(self : ModalStack, dialog_id : String) -> Bool {
  let n = self.entries.length()
  if n < 2 {
    return false
  }
  let mut found = -1
  for i = 0; i < n - 1; i = i + 1 {
    if self.entries[i].dialog_id == dialog_id {
      found = i
      break
    }
  }
  if found < 0 {
    return false
  }
  let (next_depth, _, ok) = @proofs.modal_stack_step(self.depth, 2)
  if ok == 1 {
    self.depth = next_depth
    let _ = self.entries.remove(found)
    true
  } else {
    false
  }
}

///|
/// Closes a modal by `dialog_id` whether it is currently top (restoring focus) or
/// non-top (decrementing depth without disturbing top focus) (`SWB-010`).
pub fn ModalStack::close_by_id(
  self : ModalStack,
  dialog_id : String,
) -> Result[(ModalEntry, Bool), ModalError] {
  let n = self.entries.length()
  if n == 0 {
    return Err(EmptyStack)
  }
  if self.entries[n - 1].dialog_id == dialog_id {
    return self.pop_top_entry()
  }
  let mut found = -1
  for i = 0; i < n - 1; i = i + 1 {
    if self.entries[i].dialog_id == dialog_id {
      found = i
      break
    }
  }
  if found < 0 {
    return Err(NotFound(dialog_id))
  }
  let (next_depth, restore_focus, ok) = @proofs.modal_stack_step(self.depth, 2)
  if ok == 1 {
    self.depth = next_depth
    let removed = self.entries.remove(found)
    Ok((removed, restore_focus == 1))
  } else {
    Err(NotFound(dialog_id))
  }
}

///|
/// Resolves the connected focus restoration target for a closed modal:
/// connected opener first, otherwise connected fallback (`SWB-010`).
pub fn[H : Host] resolve_modal_focus_target(
  entry : ModalEntry,
  host : H,
) -> NodeId? {
  match entry.opener {
    Some(op) => if host.is_connected(op) { return Some(op) }
    None => ()
  }
  match entry.fallback {
    Some(fb) => if host.is_connected(fb) { return Some(fb) }
    None => ()
  }
  None
}

///|
/// Opens `dialog_node` as a modal dialog on `host`, capturing `host.focused_node()` as
/// opener when none is provided, rolling back the stack if `host.show_modal` fails, and
/// synchronizing strictly on effective native `"close"` after verifying both instance
/// generation and live `open == false` state (`SWB-010`).
pub fn[H : Host] ModalStack::open_dialog_with_host(
  self : ModalStack,
  dialog_id : String,
  host : H,
  dialog_node : NodeId,
  opener~ : NodeId? = None,
  fallback~ : NodeId? = None,
  on_close~ : (NodeId?) -> Unit = fn(_) { () },
) -> Result[Unit, ModalError] {
  if self.contains(dialog_id) {
    return Ok(())
  }
  let resolved_opener = match opener {
    Some(o) => Some(o)
    None => host.focused_node()
  }
  match
    self.push_modal(
      dialog_id,
      dialog_node=Some(dialog_node),
      opener=resolved_opener,
      fallback~,
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match host.show_modal(dialog_node) {
    Ok(_) => ()
    Err(_) => {
      ignore(self.close_by_id(dialog_id))
      return Err(ShowModalFailed(dialog_id))
    }
  }
  self.next_open_gen += 1
  let expected_gen = self.next_open_gen
  self.open_gens[dialog_id] = expected_gen
  let lids : Array[Int] = []
  // Synchronize strictly on effective closure (`close`), NOT `cancel` (which another
  // listener may default-prevent). Before closing the stack entry, verify both the
  // open-instance generation AND that the element's live `open` property is false so a
  // queued `close` from a prior session can never close a newly reopened dialog.
  let handle_native_close = fn(_ev : NormalizedEvent) -> Bool {
    if !self.contains(dialog_id) ||
      self.open_gens.get(dialog_id) != Some(expected_gen) {
      return false
    }
    match host.get_property_bool(dialog_node, "open") {
      Ok(true) => return false
      _ => ()
    }
    match self.close_and_restore(dialog_id, host) {
      Ok(restored) => on_close(restored)
      Err(_) => ()
    }
    false
  }
  match host.add_listener(dialog_node, "close", false, true, handle_native_close) {
    Ok(lid) => lids.push(lid)
    Err(_) => ()
  }
  if lids.length() > 0 {
    self.dialog_listeners[dialog_id] = lids
  }
  Ok(())
}

///|
/// Closes `dialog_id` (via model update or native `Escape`/`close`), detaches native
/// sync listeners first so `close_dialog` cannot double-fire, invokes `close_dialog`
/// on its `Host` node if still alive, and restores focus to its connected opener or
/// fallback iff it was the top modal (`SWB-010`).
pub fn[H : Host] ModalStack::close_and_restore(
  self : ModalStack,
  dialog_id : String,
  host : H,
) -> Result[NodeId?, ModalError] {
  self.open_gens.remove(dialog_id)
  match self.dialog_listeners.get(dialog_id) {
    Some(lids) => {
      self.dialog_listeners.remove(dialog_id)
      for lid in lids {
        host.remove_listener(lid)
      }
    }
    None => ()
  }
  let (entry, restore_focus) = match self.close_by_id(dialog_id) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match entry.dialog_node {
    Some(dn) => ignore(host.close_dialog(dn))
    None => ()
  }
  if restore_focus {
    match resolve_modal_focus_target(entry, host) {
      Some(target) => {
        ignore(host.focus(target))
        Ok(Some(target))
      }
      None => Ok(None)
    }
  } else {
    Ok(None)
  }
}

///|
/// Commits newly opened top-layer elements strictly opening modal `<dialog>` elements
/// in document order BEFORE popovers (`SWB-010`).
pub fn[H : Host] commit_top_layer(
  host : H,
  modals : Array[NodeId],
  popovers : Array[NodeId],
) -> Result[Unit, HostError] {
  for m in modals {
    match host.show_modal(m) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  for p in popovers {
    match host.show_popover(p) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  Ok(())
}

///|
/// Modal-aware and `modal_hold`-aware global shortcut check (`SWB-011`).
pub fn ModalStack::shortcut_allowed(
  self : ModalStack,
  while_modal : Bool,
) -> Bool {
  if !self.is_active() {
    true
  } else {
    while_modal
  }
}

///|
/// Outcome returned by `TestHost::dispatch_event` (`SWB-008`, `SWB-025`).
#derive(Eq, Debug)
pub(all) struct DispatchOutcome {
  default_prevented : Bool
  handlers_invoked : Int
}

///|
struct HostListener {
  id : Int
  node_slot : Int
  node_gen : Int
  event_name : String
  capture : Bool
  passive : Bool
  is_global : Bool
  cb : (NormalizedEvent) -> Bool
  delegated_cb : ((NodeId, NormalizedEvent) -> Bool)?
}

///|
struct TestSlot {
  mut alive : Bool
  mut gen : Int
  is_text : Bool
  tag : String
  mut text : String
  mut parent : Int?
  mut is_root : Bool
  attrs : Map[String, String]
  attr_order : Array[String]
  props_str : Map[String, String]
  props_bool : Map[String, Bool]
  children : Array[Int]
  mut selection_start : Int
  mut selection_end : Int
  mut selection_dir : String
  mut rect : DomRect
  mut modal_open : Bool
  mut popover_open : Bool
  mut value_writes : Int
  mut selection_writes : Int
}

///|
/// Full deterministic in-memory `Host` implementation (`SWB-004`, `SWB-007`,
/// `SWB-009`, `SWB-010`, `SWB-015`, `SWB-017`, `SWB-023`, `SWB-025`).
pub struct TestHost {
  id : Int
  slots : Array[TestSlot]
  free_slots : Array[Int]
  mut focused_slot : NodeId?
  listeners : Array[HostListener]
  mut next_listener_id : Int
  scroll_log : Array[NodeId]
  top_layer_log : Array[String]
  mut focus_hook : ((NodeId?, NodeId?) -> Unit)?
  mut insert_before_calls : Int
  mut fail_insert_before_at : Int
}

///|
pub fn TestHost::new() -> TestHost {
  {
    id: alloc_host_id(),
    slots: [],
    free_slots: [],
    focused_slot: None,
    listeners: [],
    next_listener_id: 1,
    scroll_log: [],
    top_layer_log: [],
    focus_hook: None,
    insert_before_calls: 0,
    fail_insert_before_at: 0,
  }
}

///|
/// Arms a one-shot failure on the Nth subsequent `insert_before` call (1-based) to
/// test mid-patch keyed reconciliation rollback and recovery (`F-14`).
pub fn TestHost::set_fail_insert_before_at(
  self : TestHost,
  call_num : Int,
) -> Unit {
  self.insert_before_calls = 0
  self.fail_insert_before_at = call_num
}

///|
fn TestHost::validate(self : TestHost, node : NodeId) -> Result[Int, HostError] {
  if node.host_id != self.id {
    return Err(ForeignHostHandle)
  }
  if node.slot < 0 || node.slot >= self.slots.length() {
    return Err(InvalidHandle)
  }
  let s = self.slots[node.slot]
  if !s.alive || s.gen != node.gen {
    return Err(FreedHandle)
  }
  Ok(node.slot)
}

///|
fn TestHost::alloc_slot(
  self : TestHost,
  is_text : Bool,
  tag : String,
  text : String,
) -> NodeId {
  match self.free_slots.pop() {
    Some(idx) => {
      let old_gen = self.slots[idx].gen
      self.slots[idx] = {
        alive: true,
        gen: old_gen,
        is_text,
        tag,
        text,
        parent: None,
        is_root: false,
        attrs: Map([]),
        attr_order: [],
        props_str: Map([]),
        props_bool: Map([]),
        children: [],
        selection_start: 0,
        selection_end: 0,
        selection_dir: "forward",
        rect: DomRect::zero(),
        modal_open: false,
        popover_open: false,
        value_writes: 0,
        selection_writes: 0,
      }
      { host_id: self.id, slot: idx, gen: old_gen }
    }
    None => {
      let idx = self.slots.length()
      self.slots.push({
        alive: true,
        gen: 1,
        is_text,
        tag,
        text,
        parent: None,
        is_root: false,
        attrs: Map([]),
        attr_order: [],
        props_str: Map([]),
        props_bool: Map([]),
        children: [],
        selection_start: 0,
        selection_end: 0,
        selection_dir: "forward",
        rect: DomRect::zero(),
        modal_open: false,
        popover_open: false,
        value_writes: 0,
        selection_writes: 0,
      })
      { host_id: self.id, slot: idx, gen: 1 }
    }
  }
}

///|
fn TestHost::node_id_at(self : TestHost, idx : Int) -> NodeId {
  { host_id: self.id, slot: idx, gen: self.slots[idx].gen }
}

///|
fn TestHost::creates_cycle(
  self : TestHost,
  parent_slot : Int,
  child_slot : Int,
) -> Bool {
  if parent_slot == child_slot {
    return true
  }
  let mut cur = self.slots[parent_slot].parent
  let mut guard_steps = self.slots.length() + 1
  while guard_steps > 0 {
    guard_steps -= 1
    match cur {
      Some(p) => {
        if p == child_slot {
          return true
        }
        cur = self.slots[p].parent
      }
      None => return false
    }
  }
  true
}

///|
fn remove_int_first(arr : Array[Int], target : Int) -> Bool {
  for i = 0; i < arr.length(); i = i + 1 {
    if arr[i] == target {
      let _ = arr.remove(i)
      return true
    }
  }
  false
}

///|
fn insert_int_at(arr : Array[Int], idx : Int, val : Int) -> Unit {
  arr.push(val)
  let mut i = arr.length() - 1
  while i > idx {
    arr[i] = arr[i - 1]
    i -= 1
  }
  arr[idx] = val
}

///|
/// Moves an existing element `c_idx` inside `arr` to directly before `r_idx` in a single
/// bounded slice shift (returns `false` if `r_idx` is not found in `arr`).
fn move_int_before(arr : Array[Int], c_idx : Int, r_idx : Int) -> Bool {
  let n = arr.length()
  let mut c_pos = -1
  let mut r_pos = -1
  for i = 0; i < n; i = i + 1 {
    let v = arr[i]
    if v == c_idx && c_pos < 0 {
      c_pos = i
      if r_pos >= 0 {
        break
      }
    } else if v == r_idx && r_pos < 0 {
      r_pos = i
      if c_pos >= 0 {
        break
      }
    }
  }
  if r_pos < 0 {
    return false
  }
  if c_pos < 0 {
    insert_int_at(arr, r_pos, c_idx)
    return true
  }
  if c_pos + 1 == r_pos {
    return true
  }
  if c_pos < r_pos {
    // Shift [c_pos+1 .. r_pos-1] left by 1, place c_idx at r_pos - 1
    for i = c_pos; i < r_pos - 1; i = i + 1 {
      arr[i] = arr[i + 1]
    }
    arr[r_pos - 1] = c_idx
  } else {
    // Shift [r_pos .. c_pos-1] right by 1, place c_idx at r_pos
    let mut i = c_pos
    while i > r_pos {
      arr[i] = arr[i - 1]
      i -= 1
    }
    arr[r_pos] = c_idx
  }
  true
}

///|
fn TestHost::detach_from_parent(self : TestHost, child_slot : Int) -> Unit {
  match self.slots[child_slot].parent {
    Some(old_p) => {
      if old_p >= 0 && old_p < self.slots.length() {
        ignore(remove_int_first(self.slots[old_p].children, child_slot))
      }
      self.slots[child_slot].parent = None
    }
    None => ()
  }
}

///|
pub impl Host for TestHost with host_id(self) {
  self.id
}

///|
pub impl Host for TestHost with create_element(self, tag) {
  match validate_tag_name(tag) {
    Ok(_) => Ok(self.alloc_slot(false, tag, ""))
    Err(e) => Err(UnsafeMarkup(e))
  }
}

///|
pub impl Host for TestHost with create_text(self, text) {
  self.alloc_slot(true, "#text", text)
}

///|
pub impl Host for TestHost with set_text(self, node, text) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  self.slots[idx].text = text
  Ok(())
}

///|
pub impl Host for TestHost with set_attr(self, node, name, value) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let s = self.slots[idx]
  if s.is_text {
    return Err(InvalidHandle)
  }
  match validate_attr_for_valid_tag(s.tag, name, value) {
    Ok(_) => ()
    Err(e) => return Err(UnsafeMarkup(e))
  }
  if !s.attrs.contains(name) {
    s.attr_order.push(name)
  }
  s.attrs[name] = value
  Ok(())
}

///|
pub impl Host for TestHost with remove_attr(self, node, name) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let s = self.slots[idx]
  if s.is_text {
    return Err(InvalidHandle)
  }
  s.attrs.remove(name)
  for i = 0; i < s.attr_order.length(); i = i + 1 {
    if s.attr_order[i] == name {
      let _ = s.attr_order.remove(i)
      break
    }
  }
  Ok(())
}

///|
pub impl Host for TestHost with set_property_str(self, node, prop, value) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let s = self.slots[idx]
  if s.is_text {
    return Err(InvalidHandle)
  }
  match validate_dom_prop_str(s.tag, prop, value) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if is_file_input_nonempty_value_write(s.tag, s.attrs, s.props_str, prop, value) {
    return Err(DomMutationFailed("set_property_str"))
  }
  s.props_str[prop] = value
  if prop == "value" {
    s.value_writes += 1
  }
  Ok(())
}

///|
pub impl Host for TestHost with set_property_bool(self, node, prop, value) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let s = self.slots[idx]
  if s.is_text {
    return Err(InvalidHandle)
  }
  match validate_dom_prop_bool(s.tag, prop) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  s.props_bool[prop] = value
  Ok(())
}

///|
pub impl Host for TestHost with append_child(self, parent, child) {
  let p_idx = match self.validate(parent) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let c_idx = match self.validate(child) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let ps = self.slots[p_idx]
  if ps.is_text {
    return Err(InvalidHandle)
  }
  if is_void_element(ps.tag) {
    return Err(UnsafeMarkup(VoidElementCannotHaveChildren(ps.tag)))
  }
  if self.creates_cycle(p_idx, c_idx) {
    return Err(CycleDetected)
  }
  self.detach_from_parent(c_idx)
  self.slots[p_idx].children.push(c_idx)
  self.slots[c_idx].parent = Some(p_idx)
  Ok(())
}

///|
pub impl Host for TestHost with insert_before(self, parent, child, ref_child) {
  self.insert_before_calls += 1
  if self.fail_insert_before_at > 0 &&
    self.insert_before_calls == self.fail_insert_before_at {
    self.fail_insert_before_at = 0
    return Err(UnsupportedOnTarget)
  }
  let p_idx = match self.validate(parent) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let c_idx = match self.validate(child) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let ps = self.slots[p_idx]
  if ps.is_text {
    return Err(InvalidHandle)
  }
  if is_void_element(ps.tag) {
    return Err(UnsafeMarkup(VoidElementCannotHaveChildren(ps.tag)))
  }
  if self.creates_cycle(p_idx, c_idx) {
    return Err(CycleDetected)
  }
  match ref_child {
    None => {
      self.detach_from_parent(c_idx)
      self.slots[p_idx].children.push(c_idx)
      self.slots[c_idx].parent = Some(p_idx)
      Ok(())
    }
    Some(ref_node) => {
      let r_idx = match self.validate(ref_node) {
        Ok(i) => i
        Err(e) => return Err(e)
      }
      if self.slots[r_idx].parent != Some(p_idx) {
        return Err(NodeNotFound)
      }
      if c_idx == r_idx {
        return Ok(())
      }
      let children = self.slots[p_idx].children
      if self.slots[c_idx].parent == Some(p_idx) {
        if !move_int_before(children, c_idx, r_idx) {
          return Err(NodeNotFound)
        }
        return Ok(())
      }
      self.detach_from_parent(c_idx)
      let mut pos = -1
      for i = 0; i < children.length(); i = i + 1 {
        if children[i] == r_idx {
          pos = i
          break
        }
      }
      if pos < 0 {
        return Err(NodeNotFound)
      }
      insert_int_at(children, pos, c_idx)
      self.slots[c_idx].parent = Some(p_idx)
      Ok(())
    }
  }
}

///|
pub impl Host for TestHost with remove_child(self, parent, child) {
  let p_idx = match self.validate(parent) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let c_idx = match self.validate(child) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  if self.slots[c_idx].parent != Some(p_idx) {
    return Err(NodeNotFound)
  }
  ignore(remove_int_first(self.slots[p_idx].children, c_idx))
  self.slots[c_idx].parent = None
  Ok(())
}

///|
pub impl Host for TestHost with release_node(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  self.detach_from_parent(idx)
  for cid in self.slots[idx].children {
    if cid >= 0 && cid < self.slots.length() && self.slots[cid].parent == Some(idx) {
      self.slots[cid].parent = None
    }
  }
  self.slots[idx].children.clear()
  match self.focused_slot {
    Some(f) => if f == node { self.focused_slot = None }
    None => ()
  }
  // Remove listeners attached to this released node
  let mut i = self.listeners.length() - 1
  while i >= 0 {
    if self.listeners[i].node_slot == idx && self.listeners[i].node_gen == node.gen {
      let _ = self.listeners.remove(i)
    }
    i -= 1
  }
  self.slots[idx].alive = false
  self.slots[idx].is_root = false
  self.slots[idx].gen += 1
  self.free_slots.push(idx)
  Ok(())
}

///|
pub impl Host for TestHost with focus(self, node) {
  let _ = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let prev = self.focused_slot
  self.focused_slot = Some(node)
  match self.focus_hook {
    Some(hook) => if prev != Some(node) { hook(prev, Some(node)) }
    None => ()
  }
  Ok(())
}

///|
pub impl Host for TestHost with blur(self, node) {
  let _ = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  match self.focused_slot {
    Some(cur) =>
      if cur == node {
        self.focused_slot = None
        match self.focus_hook {
          Some(hook) => hook(Some(node), None)
          None => ()
        }
      }
    None => ()
  }
  Ok(())
}

///|
pub impl Host for TestHost with set_selection(self, node, start, end, direction) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let s = self.slots[idx]
  if s.is_text {
    return Err(InvalidHandle)
  }
  let input_type = match s.attrs.get("type") {
    Some(t) => t
    None =>
      match s.props_str.get("type") {
        Some(t) => t
        None => ""
      }
  }
  if !supports_selection(s.tag, input_type) {
    return Ok(())
  }
  s.selection_start = start
  s.selection_end = end
  s.selection_dir = normalize_selection_direction(direction)
  s.selection_writes += 1
  Ok(())
}

///|
pub impl Host for TestHost with scroll_into_view(self, node) {
  let _ = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  self.scroll_log.push(node)
  Ok(())
}

///|
pub impl Host for TestHost with measure(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  Ok(self.slots[idx].rect)
}

///|
pub impl Host for TestHost with show_modal(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  self.slots[idx].modal_open = true
  self.slots[idx].props_bool["open"] = true
  self.top_layer_log.push("modal:open:" + idx.to_string())
  Ok(())
}

///|
pub impl Host for TestHost with close_dialog(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  self.slots[idx].modal_open = false
  self.slots[idx].props_bool["open"] = false
  self.top_layer_log.push("modal:close:" + idx.to_string())
  Ok(())
}

///|
pub impl Host for TestHost with show_popover(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  self.slots[idx].popover_open = true
  self.top_layer_log.push("popover:show:" + idx.to_string())
  Ok(())
}

///|
pub impl Host for TestHost with hide_popover(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  self.slots[idx].popover_open = false
  self.top_layer_log.push("popover:hide:" + idx.to_string())
  Ok(())
}

///|
pub impl Host for TestHost with get_text(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  Ok(self.slots[idx].text)
}

///|
pub impl Host for TestHost with get_attr(self, node, name) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  Ok(self.slots[idx].attrs.get(name))
}

///|
pub impl Host for TestHost with attr_names(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let out : Array[String] = []
  for name in self.slots[idx].attr_order {
    if self.slots[idx].attrs.contains(name) {
      out.push(name)
    }
  }
  Ok(out)
}

///|
pub impl Host for TestHost with get_property_str(self, node, prop) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let s = self.slots[idx]
  match s.props_str.get(prop) {
    Some(v) => Ok(v)
    None =>
      if prop == "value" {
        match s.attrs.get("value") {
          Some(v) => Ok(v)
          None => Ok("")
        }
      } else {
        Ok("")
      }
  }
}

///|
pub impl Host for TestHost with get_property_bool(self, node, prop) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let s = self.slots[idx]
  match s.props_bool.get(prop) {
    Some(v) => Ok(v)
    None =>
      if prop == "checked" || prop == "disabled" || prop == "open" {
        Ok(s.attrs.contains(prop))
      } else {
        Ok(false)
      }
  }
}

///|
pub impl Host for TestHost with get_selection(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let s = self.slots[idx]
  Ok((s.selection_start, s.selection_end, s.selection_dir))
}

///|
pub impl Host for TestHost with node_tag(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  Ok(self.slots[idx].tag)
}

///|
pub impl Host for TestHost with children_of(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let out : Array[NodeId] = []
  for cid in self.slots[idx].children {
    out.push(self.node_id_at(cid))
  }
  Ok(out)
}

///|
pub impl Host for TestHost with parent_of(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  match self.slots[idx].parent {
    Some(p) => Ok(Some(self.node_id_at(p)))
    None => Ok(None)
  }
}

///|
pub impl Host for TestHost with is_connected(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(_) => return false
  }
  let mut cur : Int? = Some(idx)
  let mut steps = self.slots.length() + 1
  while steps > 0 {
    steps -= 1
    match cur {
      Some(i) => {
        if !self.slots[i].alive {
          return false
        }
        if self.slots[i].is_root {
          return true
        }
        cur = self.slots[i].parent
      }
      None => return false
    }
  }
  false
}

///|
pub impl Host for TestHost with focused_node(self) {
  self.focused_slot
}

///|
pub impl Host for TestHost with mark_root(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  self.slots[idx].is_root = true
  Ok(())
}

///|
pub impl Host for TestHost with discover_children(self, parent) {
  match self.validate(parent) {
    Ok(_) => Ok(())
    Err(e) => Err(e)
  }
}

///|
pub impl Host for TestHost with add_listener(
  self,
  node,
  event_name,
  capture,
  passive,
  cb,
) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let id = self.next_listener_id
  self.next_listener_id += 1
  self.listeners.push({
    id,
    node_slot: idx,
    node_gen: node.gen,
    event_name,
    capture,
    passive,
    is_global: false,
    cb,
    delegated_cb: None,
  })
  Ok(id)
}

///|
pub impl Host for TestHost with add_delegated_listener(
  self,
  root,
  event_name,
  passive,
  cb,
) {
  let idx = match self.validate(root) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let id = self.next_listener_id
  self.next_listener_id += 1
  self.listeners.push({
    id,
    node_slot: idx,
    node_gen: root.gen,
    event_name,
    capture: true,
    passive,
    is_global: false,
    cb: fn(_) { false },
    delegated_cb: Some(cb),
  })
  Ok(id)
}

///|
pub impl Host for TestHost with add_global_listener(
  self,
  event_name,
  capture,
  passive,
  cb,
) {
  let id = self.next_listener_id
  self.next_listener_id += 1
  self.listeners.push({
    id,
    node_slot: -1,
    node_gen: 0,
    event_name,
    capture,
    passive,
    is_global: true,
    cb,
    delegated_cb: None,
  })
  Ok(id)
}

///|
pub impl Host for TestHost with remove_listener(self, listener_id) {
  for i = 0; i < self.listeners.length(); i = i + 1 {
    if self.listeners[i].id == listener_id {
      let _ = self.listeners.remove(i)
      return
    }
  }
}

///|
/// Dispatches a document/global event to listeners registered via `add_global_listener`
/// (e.g. global keyboard shortcut subscriptions) (`SWB-011`).
pub fn TestHost::dispatch_global_event(
  self : TestHost,
  event_name : String,
  event : NormalizedEvent,
) -> DispatchOutcome {
  let mut default_prevented = false
  let mut invoked = 0
  let snap : Array[HostListener] = []
  for l in self.listeners {
    if l.is_global && l.event_name == event_name {
      snap.push(l)
    }
  }
  for l in snap {
    invoked += 1
    let want_prevent = (l.cb)(event)
    if !l.passive && want_prevent {
      default_prevented = true
    }
  }
  { default_prevented, handlers_invoked: invoked }
}

///|
pub fn TestHost::focused(self : TestHost) -> NodeId? {
  self.focused_slot
}

///|
pub fn TestHost::attr(self : TestHost, node : NodeId, name : String) -> String? {
  match self.validate(node) {
    Ok(idx) => self.slots[idx].attrs.get(name)
    Err(_) => None
  }
}

///|
pub fn TestHost::set_rect(
  self : TestHost,
  node : NodeId,
  rect : DomRect,
) -> Result[Unit, HostError] {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  self.slots[idx].rect = rect
  Ok(())
}

///|
/// Simulates user/autofill mutation of a live control's text value and selection
/// without incrementing the renderer's `value_writes` counter (`SWB-009`, `SWB-015`).
pub fn TestHost::simulate_user_value(
  self : TestHost,
  node : NodeId,
  value : String,
  sel_start~ : Int = 0,
  sel_end~ : Int = 0,
  direction~ : String = "forward",
) -> Result[Unit, HostError] {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let s = self.slots[idx]
  s.props_str["value"] = value
  s.selection_start = sel_start
  s.selection_end = sel_end
  s.selection_dir = normalize_selection_direction(direction)
  Ok(())
}

///|
/// Simulates user mutation of a checkbox/radio `checked` DOM property (`SWB-026`).
pub fn TestHost::simulate_user_checked(
  self : TestHost,
  node : NodeId,
  checked : Bool,
) -> Result[Unit, HostError] {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  self.slots[idx].props_bool["checked"] = checked
  Ok(())
}

///|
/// Installs a synchronous focus-transition hook `(prev_focus, next_focus)` so tests
/// can fire re-entrant DOM `blur`/`focus` events during post-commit ref commands (`SWB-025`).
pub fn TestHost::set_focus_hook(
  self : TestHost,
  hook : ((NodeId?, NodeId?) -> Unit)?,
) -> Unit {
  self.focus_hook = hook
}

///|
pub fn TestHost::value_write_count(self : TestHost, node : NodeId) -> Int {
  match self.validate(node) {
    Ok(idx) => self.slots[idx].value_writes
    Err(_) => -1
  }
}

///|
pub fn TestHost::selection_write_count(self : TestHost, node : NodeId) -> Int {
  match self.validate(node) {
    Ok(idx) => self.slots[idx].selection_writes
    Err(_) => -1
  }
}

///|
pub fn TestHost::is_modal_open(self : TestHost, node : NodeId) -> Bool {
  match self.validate(node) {
    Ok(idx) => self.slots[idx].modal_open
    Err(_) => false
  }
}

///|
pub fn TestHost::is_popover_open(self : TestHost, node : NodeId) -> Bool {
  match self.validate(node) {
    Ok(i) => self.slots[i].popover_open
    Err(_) => false
  }
}

///|
pub fn TestHost::top_layer_log(self : TestHost) -> Array[String] {
  self.top_layer_log
}

///|
pub fn TestHost::scroll_log(self : TestHost) -> Array[NodeId] {
  self.scroll_log
}

///|
/// Dispatches an event through `TestHost` in DOM capture (root -> target) then
/// bubble (target -> root) order, enforcing `passive => !prevent_default` (`SWB-008`, `SWB-025`).
pub fn TestHost::dispatch_event(
  self : TestHost,
  target : NodeId,
  event_name : String,
  event : NormalizedEvent,
) -> Result[DispatchOutcome, HostError] {
  let target_idx = match self.validate(target) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  // Build path from target up to root, then reverse for capture phase
  let path_up : Array[Int] = []
  let mut cur : Int? = Some(target_idx)
  let mut steps = self.slots.length() + 1
  while steps > 0 {
    steps -= 1
    match cur {
      Some(i) => {
        path_up.push(i)
        cur = self.slots[i].parent
      }
      None => break
    }
  }
  let mut default_prevented = false
  let mut invoked = 0
  // Snapshot listeners to tolerate removals during dispatch
  let snap : Array[HostListener] = []
  for l in self.listeners {
    snap.push(l)
  }
  // Capture phase: ancestor -> target
  let mut pi = path_up.length() - 1
  while pi >= 0 {
    let slot_i = path_up[pi]
    let gen_i = self.slots[slot_i].gen
    for l in snap {
      if !l.is_global &&
        l.capture &&
        l.node_slot == slot_i &&
        l.node_gen == gen_i &&
        l.event_name == event_name {
        invoked += 1
        let want_prevent = match l.delegated_cb {
          Some(dcb) => dcb(target, event)
          None => (l.cb)(event)
        }
        if !l.passive && want_prevent {
          default_prevented = true
        }
      }
    }
    pi -= 1
  }
  // Bubble phase: target -> ancestor
  for bi = 0; bi < path_up.length(); bi = bi + 1 {
    let slot_i = path_up[bi]
    let gen_i = self.slots[slot_i].gen
    for l in snap {
      if !l.is_global &&
        !l.capture &&
        l.node_slot == slot_i &&
        l.node_gen == gen_i &&
        l.event_name == event_name {
        invoked += 1
        let want_prevent = (l.cb)(event)
        if !l.passive && want_prevent {
          default_prevented = true
        }
      }
    }
  }
  // Mirror HTML `<dialog>` default action on uncanceled `cancel`: close element (`open = false`)
  if event_name == "cancel" &&
    !default_prevented &&
    self.slots[target_idx].alive &&
    self.slots[target_idx].modal_open &&
    eq_ascii_ci(self.slots[target_idx].tag, "dialog") {
    self.slots[target_idx].modal_open = false
    self.slots[target_idx].props_bool["open"] = false
  }
  Ok({ default_prevented, handlers_invoked: invoked })
}

///|
/// Serializes a `TestHost` subtree to escaped HTML using shared `SWB-021` escaping
/// and void-element rules.
pub fn TestHost::render_html(self : TestHost, node : NodeId) -> String {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(_) => return ""
  }
  self.render_html_slot(idx)
}

///|
fn TestHost::render_html_slot(self : TestHost, idx : Int) -> String {
  let n = self.slots[idx]
  if !n.alive {
    return ""
  }
  if n.is_text {
    return escape_html_text(n.text)
  }
  let buf = StringBuilder()
  buf.write_char('<')
  buf.write_string(n.tag)
  for k in n.attr_order {
    match n.attrs.get(k) {
      Some(v) => {
        buf.write_char(' ')
        buf.write_string(k)
        buf.write_string("=\"")
        buf.write_string(escape_html_attr(v))
        buf.write_char('"')
      }
      None => ()
    }
  }
  buf.write_char('>')
  if is_void_element(n.tag) {
    return buf.to_string()
  }
  for cid in n.children {
    buf.write_string(self.render_html_slot(cid))
  }
  buf.write_string("</")
  buf.write_string(n.tag)
  buf.write_char('>')
  buf.to_string()
}

///|
struct BrowserSlot {
  mut alive : Bool
  mut gen : Int
  is_text : Bool
  tag : String
  mut text : String
  mut dom : DomEl?
  dom_aliases : Array[Int]
  mut parent : Int?
  mut is_root : Bool
  mut discovered : Bool
  attrs : Map[String, String]
  props_str : Map[String, String]
  props_bool : Map[String, Bool]
  children : Array[Int]
  listener_ids : Array[Int]
  mut selection_start : Int
  mut selection_end : Int
  mut selection_dir : String
  mut modal_open : Bool
  mut popover_open : Bool
}

///|
/// WebIDL-backed browser `Host` implementation (`SWB-004`, `SWB-008`..`SWB-010`, `SWB-023`, `SWB-025`).
/// Enforces the exact same `safety.mbt` policy, opaque generation-tagged `NodeId` checks,
/// cycle detection, and DOM move semantics as `TestHost`, delegating live browser mutations
/// to the generated `web_api_js.mbt` / `web_api_other.mbt` WebIDL bindings.
pub struct BrowserHost {
  id : Int
  slots : Array[BrowserSlot]
  free_slots : Array[Int]
  mut focused_slot : NodeId?
  dom_listeners : Map[Int, Int]
  listener_owner : Map[Int, Int]
  handle_to_slot : Map[Int, (Int, Int)]
  mut has_non_canonical_dom : Bool
  mut next_listener_id : Int
  mut dom_insert_before_calls : Int
  mut fail_dom_insert_before_at : Int
  priv mut dom_set_prop_str_calls : Int
  priv mut fail_dom_set_prop_str_at : Int
  priv mut dom_set_prop_bool_calls : Int
  priv mut fail_dom_set_prop_bool_at : Int
}

///|
pub fn BrowserHost::new() -> BrowserHost {
  {
    id: alloc_host_id(),
    slots: [],
    free_slots: [],
    focused_slot: None,
    dom_listeners: Map([]),
    listener_owner: Map([]),
    handle_to_slot: Map([]),
    has_non_canonical_dom: false,
    next_listener_id: 1,
    dom_insert_before_calls: 0,
    fail_dom_insert_before_at: 0,
    dom_set_prop_str_calls: 0,
    fail_dom_set_prop_str_at: 0,
    dom_set_prop_bool_calls: 0,
    fail_dom_set_prop_bool_at: 0,
  }
}

///|
/// Arms a one-shot DOM mutation failure on the N-th `insert_before` call (`F-14`),
/// exercising the exact `DomMutationFailed("insert_before")` rollback & recovery path
/// deterministically across `native`, `js`, and `wasm-gc`.
pub fn BrowserHost::set_fail_dom_insert_before_at(
  self : BrowserHost,
  call_num : Int,
) -> Unit {
  self.dom_insert_before_calls = 0
  self.fail_dom_insert_before_at = call_num
}

///|
/// Arms a one-shot DOM property write failure on the N-th `set_property_str` call (`F-14`),
/// exercising the exact `DomMutationFailed("set_property_str")` cache-preservation and
/// `flushing`-reset recovery path deterministically across `native`, `js`, and `wasm-gc`.
pub fn BrowserHost::set_fail_dom_set_prop_str_at(
  self : BrowserHost,
  call_num : Int,
) -> Unit {
  self.dom_set_prop_str_calls = 0
  self.fail_dom_set_prop_str_at = call_num
}

///|
/// Arms a one-shot DOM boolean property write failure on the N-th `set_property_bool` call (`F-14`).
pub fn BrowserHost::set_fail_dom_set_prop_bool_at(
  self : BrowserHost,
  call_num : Int,
) -> Unit {
  self.dom_set_prop_bool_calls = 0
  self.fail_dom_set_prop_bool_at = call_num
}

///|
fn BrowserHost::validate(
  self : BrowserHost,
  node : NodeId,
) -> Result[Int, HostError] {
  if node.host_id != self.id {
    return Err(ForeignHostHandle)
  }
  if node.slot < 0 || node.slot >= self.slots.length() {
    return Err(InvalidHandle)
  }
  let s = self.slots[node.slot]
  if !s.alive || s.gen != node.gen {
    return Err(FreedHandle)
  }
  Ok(node.slot)
}

///|
fn BrowserHost::alloc_slot(
  self : BrowserHost,
  is_text : Bool,
  tag : String,
  text : String,
  dom : DomEl?,
) -> NodeId {
  let nid : NodeId = match self.free_slots.pop() {
    Some(idx) => {
      let old_gen = self.slots[idx].gen
      self.slots[idx] = {
        alive: true,
        gen: old_gen,
        is_text,
        tag,
        text,
        dom,
        dom_aliases: [],
        parent: None,
        is_root: false,
        discovered: false,
        attrs: Map([]),
        props_str: Map([]),
        props_bool: Map([]),
        children: [],
        listener_ids: [],
        selection_start: 0,
        selection_end: 0,
        selection_dir: "forward",
        modal_open: false,
        popover_open: false,
      }
      { host_id: self.id, slot: idx, gen: old_gen }
    }
    None => {
      let idx = self.slots.length()
      self.slots.push({
        alive: true,
        gen: 1,
        is_text,
        tag,
        text,
        dom,
        dom_aliases: [],
        parent: None,
        is_root: false,
        discovered: false,
        attrs: Map([]),
        props_str: Map([]),
        props_bool: Map([]),
        children: [],
        listener_ids: [],
        selection_start: 0,
        selection_end: 0,
        selection_dir: "forward",
        modal_open: false,
        popover_open: false,
      })
      { host_id: self.id, slot: idx, gen: 1 }
    }
  }
  match dom {
    Some(d) => {
      let slot_ref = (nid.slot, nid.gen)
      self.handle_to_slot[d.handle] = slot_ref
      self.slots[nid.slot].dom_aliases.push(d.handle)
      match el_canonical(d) {
        Some(canon) =>
          if canon.handle != d.handle {
            self.handle_to_slot[canon.handle] = slot_ref
            self.slots[nid.slot].dom_aliases.push(canon.handle)
            self.has_non_canonical_dom = true
          }
        None => self.has_non_canonical_dom = true
      }
    }
    None => ()
  }
  nid
}

///|
fn BrowserHost::find_node_for_dom(self : BrowserHost, dom : DomEl) -> NodeId? {
  // Check supplied handle first with strict generation validation
  match self.handle_to_slot.get(dom.handle) {
    Some((idx, expected_gen)) =>
      if idx >= 0 &&
        idx < self.slots.length() &&
        self.slots[idx].alive &&
        self.slots[idx].gen == expected_gen {
        return Some(self.node_id_at(idx))
      }
    None => ()
  }
  // O(1) lookup via canonical primary handle with strict generation validation
  match el_canonical(dom) {
    Some(canon) => {
      match self.handle_to_slot.get(canon.handle) {
        Some((idx, expected_gen)) =>
          if idx >= 0 &&
            idx < self.slots.length() &&
            self.slots[idx].alive &&
            self.slots[idx].gen == expected_gen {
            return Some(self.node_id_at(idx))
          }
        None => ()
      }
      if !self.has_non_canonical_dom {
        return None
      }
    }
    None => ()
  }
  // Exact DOM object identity fallback (only when a non-canonical handle was adopted)
  for i = 0; i < self.slots.length(); i = i + 1 {
    if self.slots[i].alive {
      match self.slots[i].dom {
        Some(sd) => if el_same(sd, dom) { return Some(self.node_id_at(i)) }
        None => ()
      }
    }
  }
  None
}

///|
fn BrowserHost::is_slot_under_root(
  self : BrowserHost,
  slot_idx : Int,
  root_slot : Int,
) -> Bool {
  let mut cur : Int? = Some(slot_idx)
  let mut steps = self.slots.length() + 1
  while steps > 0 {
    steps -= 1
    match cur {
      Some(i) => {
        if i == root_slot {
          return true
        }
        if i < 0 || i >= self.slots.length() || !self.slots[i].alive {
          return false
        }
        cur = self.slots[i].parent
      }
      None => return false
    }
  }
  false
}

///|
fn BrowserHost::resolve_event_target(
  self : BrowserHost,
  root_slot : Int,
  target_dom : DomEl?,
) -> NodeId? {
  let mut cur_opt = target_dom
  let mut owned_temp = false
  let mut steps = 0
  while steps < 256 {
    steps += 1
    match cur_opt {
      None => return None
      Some(cur_el) => {
        match self.find_node_for_dom(cur_el) {
          Some(nid) => {
            if owned_temp {
              dom_release(cur_el)
            }
            if self.is_slot_under_root(nid.slot, root_slot) {
              return Some(nid)
            } else {
              return None
            }
          }
          None => ()
        }
        let next_parent = el_parent(cur_el)
        if owned_temp {
          dom_release(cur_el)
        }
        cur_opt = next_parent
        owned_temp = true
      }
    }
  }
  match cur_opt {
    Some(el) => if owned_temp { dom_release(el) }
    None => ()
  }
  None
}

///|
fn BrowserHost::node_id_at(self : BrowserHost, idx : Int) -> NodeId {
  { host_id: self.id, slot: idx, gen: self.slots[idx].gen }
}

///|
fn BrowserHost::creates_cycle(
  self : BrowserHost,
  parent_slot : Int,
  child_slot : Int,
) -> Bool {
  if parent_slot == child_slot {
    return true
  }
  let mut cur = self.slots[parent_slot].parent
  let mut guard_steps = self.slots.length() + 1
  while guard_steps > 0 {
    guard_steps -= 1
    match cur {
      Some(p) => {
        if p == child_slot {
          return true
        }
        cur = self.slots[p].parent
      }
      None => return false
    }
  }
  true
}

///|
fn BrowserHost::detach_from_parent(self : BrowserHost, child_slot : Int) -> Unit {
  match self.slots[child_slot].parent {
    Some(old_p) => {
      if old_p >= 0 && old_p < self.slots.length() {
        ignore(remove_int_first(self.slots[old_p].children, child_slot))
      }
      self.slots[child_slot].parent = None
    }
    None => ()
  }
}

///|
/// Validates `dom`'s actual live element tag against an optional expected `tag` BEFORE
/// registering the node so adoption can never weaken element-aware sink policies (e.g.
/// adopting a live `<object>` as `"div"`). Returns the validated lowercase live tag.
fn resolve_adopted_live_tag(
  dom : DomEl,
  expected_tag : String,
) -> Result[String, HostError] {
  let live_tag = el_tag_name(dom)
  if live_tag.is_empty() {
    return Err(InvalidHandle)
  }
  match validate_tag_name(live_tag) {
    Ok(_) => ()
    Err(e) => return Err(UnsafeMarkup(e))
  }
  if !expected_tag.is_empty() {
    match validate_tag_name(expected_tag) {
      Ok(_) => ()
      Err(e) => return Err(UnsafeMarkup(e))
    }
    if !eq_ascii_ci_pair(live_tag, expected_tag) {
      return Err(TagMismatch(expected=expected_tag, actual=live_tag))
    }
  }
  Ok(live_tag)
}

///|
/// Adopts an existing browser `DomEl` (such as `dom_get("app")` or `dom_body()`) as a
/// managed root node inside `BrowserHost`. Verifies `el_tag_name(dom)` against `tag`
/// BEFORE registering the node so a tag mismatch can never bypass element-aware sink rules.
pub fn BrowserHost::adopt_dom(
  self : BrowserHost,
  dom : DomEl,
  tag : String,
) -> Result[NodeId, HostError] {
  let verified_tag = match resolve_adopted_live_tag(dom, tag) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  let nid = self.alloc_slot(false, verified_tag, "", Some(dom))
  self.slots[nid.slot].is_root = true
  Ok(nid)
}

///|
/// Looks up an existing DOM container by id via `dom_get` and adopts it as a root.
/// When `tag` is omitted (`""`), adopts with the element's verified live tag; when `tag`
/// is supplied, rejects any mismatch against the live element's tag before registration.
pub fn BrowserHost::mount_by_id(
  self : BrowserHost,
  element_id : String,
  tag~ : String = "",
) -> Result[NodeId, HostError] {
  match dom_get(element_id) {
    Some(el) =>
      match self.adopt_dom(el, tag) {
        Ok(nid) => Ok(nid)
        Err(e) => {
          dom_release(el)
          Err(e)
        }
      }
    None => Err(UnsupportedOnTarget)
  }
}

///|
/// Adopts an existing child `DomEl` already present under `parent` in a server-rendered
/// DOM tree without re-appending or mutating it (`SWB-015`, `SWB-026`).
/// Verifies `el_tag_name(dom)` against `tag` BEFORE registering the node.
pub fn BrowserHost::adopt_child_dom(
  self : BrowserHost,
  parent : NodeId,
  dom : DomEl,
  tag : String,
) -> Result[NodeId, HostError] {
  let p_idx = match self.validate(parent) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let ps = self.slots[p_idx]
  if ps.is_text {
    return Err(InvalidHandle)
  }
  if is_void_element(ps.tag) {
    return Err(UnsafeMarkup(VoidElementCannotHaveChildren(ps.tag)))
  }
  let verified_tag = match resolve_adopted_live_tag(dom, tag) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  let nid = self.alloc_slot(false, verified_tag, "", Some(dom))
  self.slots[nid.slot].parent = Some(p_idx)
  self.slots[p_idx].children.push(nid.slot)
  Ok(nid)
}

///|
/// Looks up an existing server-rendered child DOM element by `element_id` and adopts it
/// under `parent` for `HtmlHydrate` (`SWB-015`, `SWB-026`).
pub fn BrowserHost::adopt_child_by_id(
  self : BrowserHost,
  parent : NodeId,
  element_id : String,
  tag : String,
) -> Result[NodeId, HostError] {
  match dom_get(element_id) {
    Some(el) =>
      match self.adopt_child_dom(parent, el, tag) {
        Ok(nid) => Ok(nid)
        Err(e) => {
          dom_release(el)
          Err(e)
        }
      }
    None => Err(NodeNotFound)
  }
}

///|
/// Automatically discovers and registers all existing live DOM Element and Text children
/// under `parent` during SSR hydration (`SWB-015`, `SWB-026`), eliminating manual child adoption.
pub fn BrowserHost::discover_dom_children(
  self : BrowserHost,
  parent : NodeId,
) -> Result[Unit, HostError] {
  let p_idx = match self.validate(parent) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  if self.slots[p_idx].is_text || self.slots[p_idx].discovered {
    return Ok(())
  }
  match self.slots[p_idx].dom {
    None => {
      self.slots[p_idx].discovered = true
      Ok(())
    }
    Some(pd) => {
      let count = el_child_count(pd)
      for i = 0; i < count; i = i + 1 {
        match el_child_at(pd, i) {
          None => ()
          Some(child_dom) =>
            match self.find_node_for_dom(child_dom) {
              Some(existing) => {
                // Already adopted; release the newly allocated duplicate handle if distinct
                match self.slots[existing.slot].dom {
                  Some(ed) => if ed != child_dom { dom_release(child_dom) }
                  None => dom_release(child_dom)
                }
                if self.slots[existing.slot].parent != Some(p_idx) {
                  self.detach_from_parent(existing.slot)
                  self.slots[existing.slot].parent = Some(p_idx)
                  self.slots[p_idx].children.push(existing.slot)
                }
              }
              None => {
                let ntype = el_node_type(child_dom)
                if ntype == 1 {
                  let tag = el_tag_name(child_dom)
                  if tag.is_empty() {
                    dom_release(child_dom)
                  } else {
                    let nid = self.alloc_slot(
                      false,
                      tag,
                      "",
                      Some(child_dom),
                    )
                    self.slots[nid.slot].parent = Some(p_idx)
                    self.slots[p_idx].children.push(nid.slot)
                  }
                } else if ntype == 3 {
                  let txt = el_get_text(child_dom)
                  let nid = self.alloc_slot(
                    true,
                    "#text",
                    txt,
                    Some(child_dom),
                  )
                  self.slots[nid.slot].parent = Some(p_idx)
                  self.slots[p_idx].children.push(nid.slot)
                } else {
                  dom_release(child_dom)
                }
              }
            }
        }
      }
      self.slots[p_idx].discovered = true
      Ok(())
    }
  }
}

///|
pub fn BrowserHost::is_modal_open(self : BrowserHost, node : NodeId) -> Bool {
  match self.validate(node) {
    Ok(idx) => self.slots[idx].modal_open
    Err(_) => false
  }
}

///|
pub fn BrowserHost::is_popover_open(self : BrowserHost, node : NodeId) -> Bool {
  match self.validate(node) {
    Ok(idx) => self.slots[idx].popover_open
    Err(_) => false
  }
}

///|
pub impl Host for BrowserHost with host_id(self) {
  self.id
}

///|
pub impl Host for BrowserHost with create_element(self, tag) {
  match validate_tag_name(tag) {
    Ok(_) => ()
    Err(e) => return Err(UnsafeMarkup(e))
  }
  if is_browser() {
    match dom_create(tag) {
      Some(d) => Ok(self.alloc_slot(false, tag, "", Some(d)))
      None => Err(UnsupportedOnTarget)
    }
  } else {
    Ok(self.alloc_slot(false, tag, "", None))
  }
}

///|
pub impl Host for BrowserHost with create_text(self, text) {
  let dom = if is_browser() { dom_create_text(text) } else { None }
  self.alloc_slot(true, "#text", text, dom)
}

///|
pub impl Host for BrowserHost with set_text(self, node, text) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  match self.slots[idx].dom {
    Some(d) =>
      if !el_set_text(d, text) {
        return Err(DomMutationFailed("set_text"))
      }
    None => ()
  }
  self.slots[idx].text = text
  Ok(())
}

///|
pub impl Host for BrowserHost with set_attr(self, node, name, value) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let s = self.slots[idx]
  if s.is_text {
    return Err(InvalidHandle)
  }
  match validate_attr_for_valid_tag(s.tag, name, value) {
    Ok(_) => ()
    Err(e) => return Err(UnsafeMarkup(e))
  }
  match s.dom {
    Some(d) =>
      if !el_set_attr(d, name, value) {
        return Err(DomMutationFailed("set_attr"))
      }
    None => ()
  }
  s.attrs[name] = value
  Ok(())
}

///|
pub impl Host for BrowserHost with remove_attr(self, node, name) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let s = self.slots[idx]
  if s.is_text {
    return Err(InvalidHandle)
  }
  match s.dom {
    Some(d) =>
      if !el_remove_attr(d, name) {
        return Err(DomMutationFailed("remove_attr"))
      }
    None => ()
  }
  s.attrs.remove(name)
  Ok(())
}

///|
fn BrowserHost::run_dom_set_prop_str(
  self : BrowserHost,
  idx : Int,
  prop : String,
  value : String,
) -> Bool {
  self.dom_set_prop_str_calls += 1
  if self.fail_dom_set_prop_str_at > 0 &&
    self.dom_set_prop_str_calls == self.fail_dom_set_prop_str_at {
    self.fail_dom_set_prop_str_at = 0
    return false
  }
  let s = self.slots[idx]
  match s.dom {
    Some(d) => el_set_prop_str(d, prop, value)
    None =>
      !is_file_input_nonempty_value_write(
        s.tag,
        s.attrs,
        s.props_str,
        prop,
        value,
      )
  }
}

///|
fn BrowserHost::run_dom_set_prop_bool(
  self : BrowserHost,
  idx : Int,
  prop : String,
  value : Bool,
) -> Bool {
  self.dom_set_prop_bool_calls += 1
  if self.fail_dom_set_prop_bool_at > 0 &&
    self.dom_set_prop_bool_calls == self.fail_dom_set_prop_bool_at {
    self.fail_dom_set_prop_bool_at = 0
    return false
  }
  match self.slots[idx].dom {
    Some(d) => el_set_prop_bool(d, prop, value)
    None => true
  }
}

///|
pub impl Host for BrowserHost with set_property_str(self, node, prop, value) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let s = self.slots[idx]
  if s.is_text {
    return Err(InvalidHandle)
  }
  match validate_dom_prop_str(s.tag, prop, value) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  // Execute live DOM property write BEFORE updating host cache (`F-14`)
  if !self.run_dom_set_prop_str(idx, prop, value) {
    return Err(DomMutationFailed("set_property_str"))
  }
  s.props_str[prop] = value
  Ok(())
}

///|
pub impl Host for BrowserHost with set_property_bool(self, node, prop, value) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let s = self.slots[idx]
  if s.is_text {
    return Err(InvalidHandle)
  }
  match validate_dom_prop_bool(s.tag, prop) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  // Execute live DOM property write BEFORE updating host cache (`F-14`)
  if !self.run_dom_set_prop_bool(idx, prop, value) {
    return Err(DomMutationFailed("set_property_bool"))
  }
  s.props_bool[prop] = value
  Ok(())
}

///|
fn BrowserHost::run_dom_append_child(
  self : BrowserHost,
  p_idx : Int,
  c_idx : Int,
) -> Bool {
  match (self.slots[p_idx].dom, self.slots[c_idx].dom) {
    (Some(pd), Some(cd)) => el_append_child(pd, cd)
    _ => true
  }
}

///|
fn BrowserHost::run_dom_insert_before(
  self : BrowserHost,
  p_idx : Int,
  c_idx : Int,
  r_idx_opt : Int?,
) -> Bool {
  self.dom_insert_before_calls += 1
  if self.fail_dom_insert_before_at > 0 &&
    self.dom_insert_before_calls == self.fail_dom_insert_before_at {
    self.fail_dom_insert_before_at = 0
    return false
  }
  match (self.slots[p_idx].dom, self.slots[c_idx].dom) {
    (Some(pd), Some(cd)) =>
      match r_idx_opt {
        None => el_insert_before(pd, cd, None)
        Some(r_idx) =>
          match self.slots[r_idx].dom {
            Some(rd) => el_insert_before(pd, cd, Some(rd))
            None => false
          }
      }
    _ => true
  }
}

///|
fn BrowserHost::run_dom_remove_child(
  self : BrowserHost,
  p_idx : Int,
  c_idx : Int,
) -> Bool {
  match (self.slots[p_idx].dom, self.slots[c_idx].dom) {
    (Some(pd), Some(cd)) => el_remove_child(pd, cd)
    _ => true
  }
}

///|
pub impl Host for BrowserHost with append_child(self, parent, child) {
  let p_idx = match self.validate(parent) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let c_idx = match self.validate(child) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let ps = self.slots[p_idx]
  if ps.is_text {
    return Err(InvalidHandle)
  }
  if is_void_element(ps.tag) {
    return Err(UnsafeMarkup(VoidElementCannotHaveChildren(ps.tag)))
  }
  if self.creates_cycle(p_idx, c_idx) {
    return Err(CycleDetected)
  }
  if !self.run_dom_append_child(p_idx, c_idx) {
    return Err(DomMutationFailed("append_child"))
  }
  self.detach_from_parent(c_idx)
  self.slots[p_idx].children.push(c_idx)
  self.slots[c_idx].parent = Some(p_idx)
  Ok(())
}

///|
pub impl Host for BrowserHost with insert_before(self, parent, child, ref_child) {
  let p_idx = match self.validate(parent) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let c_idx = match self.validate(child) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let ps = self.slots[p_idx]
  if ps.is_text {
    return Err(InvalidHandle)
  }
  if is_void_element(ps.tag) {
    return Err(UnsafeMarkup(VoidElementCannotHaveChildren(ps.tag)))
  }
  if self.creates_cycle(p_idx, c_idx) {
    return Err(CycleDetected)
  }
  match ref_child {
    None => {
      if !self.run_dom_insert_before(p_idx, c_idx, None) {
        return Err(DomMutationFailed("insert_before"))
      }
      self.detach_from_parent(c_idx)
      self.slots[p_idx].children.push(c_idx)
      self.slots[c_idx].parent = Some(p_idx)
      Ok(())
    }
    Some(ref_node) => {
      let r_idx = match self.validate(ref_node) {
        Ok(i) => i
        Err(e) => return Err(e)
      }
      if self.slots[r_idx].parent != Some(p_idx) {
        return Err(NodeNotFound)
      }
      if c_idx == r_idx {
        return Ok(())
      }
      let children = self.slots[p_idx].children
      let mut ref_pos = -1
      let mut child_pos = -1
      for i = 0; i < children.length(); i = i + 1 {
        if children[i] == r_idx {
          ref_pos = i
        }
        if children[i] == c_idx {
          child_pos = i
        }
      }
      if ref_pos < 0 {
        return Err(NodeNotFound)
      }
      let same_parent = self.slots[c_idx].parent == Some(p_idx)
      if same_parent && child_pos < 0 {
        return Err(NodeNotFound)
      }
      // Execute live DOM mutation BEFORE mutating host bookkeeping (`F-14`)
      if !self.run_dom_insert_before(p_idx, c_idx, Some(r_idx)) {
        return Err(DomMutationFailed("insert_before"))
      }
      if same_parent {
        if !move_int_before(children, c_idx, r_idx) {
          return Err(NodeNotFound)
        }
      } else {
        self.detach_from_parent(c_idx)
        let mut pos = -1
        for i = 0; i < children.length(); i = i + 1 {
          if children[i] == r_idx {
            pos = i
            break
          }
        }
        if pos < 0 {
          return Err(NodeNotFound)
        }
        insert_int_at(children, pos, c_idx)
        self.slots[c_idx].parent = Some(p_idx)
      }
      Ok(())
    }
  }
}

///|
pub impl Host for BrowserHost with remove_child(self, parent, child) {
  let p_idx = match self.validate(parent) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let c_idx = match self.validate(child) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  if self.slots[c_idx].parent != Some(p_idx) {
    return Err(NodeNotFound)
  }
  if !self.run_dom_remove_child(p_idx, c_idx) {
    return Err(DomMutationFailed("remove_child"))
  }
  ignore(remove_int_first(self.slots[p_idx].children, c_idx))
  self.slots[c_idx].parent = None
  Ok(())
}

///|
pub impl Host for BrowserHost with release_node(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  // Remove all event listeners attached to this node cleanly before release
  let lids_copy : Array[Int] = []
  for lid in self.slots[idx].listener_ids {
    lids_copy.push(lid)
  }
  self.slots[idx].listener_ids.clear()
  for lid in lids_copy {
    self.listener_owner.remove(lid)
    match self.dom_listeners.get(lid) {
      Some(dom_lid) => {
        el_remove_event_listener(dom_lid)
        self.dom_listeners.remove(lid)
      }
      None => ()
    }
  }
  self.detach_from_parent(idx)
  for cid in self.slots[idx].children {
    if cid >= 0 && cid < self.slots.length() && self.slots[cid].parent == Some(idx) {
      self.slots[cid].parent = None
    }
  }
  self.slots[idx].children.clear()
  match self.slots[idx].dom {
    Some(d) => {
      // Remove ALL reverse handle aliases (supplied + canonical) before releasing slot
      for alias_h in self.slots[idx].dom_aliases {
        match self.handle_to_slot.get(alias_h) {
          Some((s_idx, s_gen)) =>
            if s_idx == idx && s_gen == node.gen {
              self.handle_to_slot.remove(alias_h)
            }
          None => ()
        }
      }
      self.slots[idx].dom_aliases.clear()
      match el_canonical(d) {
        Some(canon) =>
          match self.handle_to_slot.get(canon.handle) {
            Some((s_idx, s_gen)) =>
              if s_idx == idx && s_gen == node.gen {
                self.handle_to_slot.remove(canon.handle)
              }
            None => ()
          }
        None => ()
      }
      // Detach real DOM node from its live parent before permanently invalidating handle
      el_remove(d)
      dom_release(d)
      self.slots[idx].dom = None
    }
    None => self.slots[idx].dom_aliases.clear()
  }
  match self.focused_slot {
    Some(f) => if f == node { self.focused_slot = None }
    None => ()
  }
  self.slots[idx].alive = false
  self.slots[idx].is_root = false
  self.slots[idx].discovered = false
  self.slots[idx].gen += 1
  self.free_slots.push(idx)
  Ok(())
}

///|
pub impl Host for BrowserHost with focus(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  self.focused_slot = Some(node)
  match self.slots[idx].dom {
    Some(d) => el_focus(d)
    None => ()
  }
  Ok(())
}

///|
pub impl Host for BrowserHost with blur(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  match self.focused_slot {
    Some(cur) => if cur == node { self.focused_slot = None }
    None => ()
  }
  match self.slots[idx].dom {
    Some(d) => el_blur(d)
    None => ()
  }
  Ok(())
}

///|
pub impl Host for BrowserHost with set_selection(
  self,
  node,
  start,
  end,
  direction,
) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let s = self.slots[idx]
  if s.is_text {
    return Err(InvalidHandle)
  }
  let input_type = match s.attrs.get("type") {
    Some(t) => t
    None =>
      match s.props_str.get("type") {
        Some(t) => t
        None => ""
      }
  }
  if !supports_selection(s.tag, input_type) {
    return Ok(())
  }
  let norm_dir = normalize_selection_direction(direction)
  let dom_ok = match s.dom {
    Some(d) => el_set_selection_dir(d, start, end, norm_dir)
    None => true
  }
  if dom_ok {
    s.selection_start = start
    s.selection_end = end
    s.selection_dir = norm_dir
  }
  Ok(())
}

///|
pub impl Host for BrowserHost with scroll_into_view(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  match self.slots[idx].dom {
    Some(d) => el_scroll_into_view(d, false)
    None => ()
  }
  Ok(())
}

///|
pub impl Host for BrowserHost with measure(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  match self.slots[idx].dom {
    Some(d) =>
      match parse_dom_rect_json(el_measure_rect_json(d)) {
        Some(rect) => Ok(rect)
        None => Err(UnsupportedOnTarget)
      }
    None => Err(UnsupportedOnTarget)
  }
}

///|
pub impl Host for BrowserHost with show_modal(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  match self.slots[idx].dom {
    Some(d) =>
      if el_show_modal(d) {
        self.slots[idx].modal_open = true
        self.slots[idx].props_bool["open"] = true
        Ok(())
      } else {
        Err(UnsupportedOnTarget)
      }
    None => Err(UnsupportedOnTarget)
  }
}

///|
pub impl Host for BrowserHost with close_dialog(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  self.slots[idx].modal_open = false
  self.slots[idx].props_bool["open"] = false
  match self.slots[idx].dom {
    Some(d) => if el_get_prop_bool(d, "open") { el_close_dialog(d) }
    None => ()
  }
  Ok(())
}

///|
pub impl Host for BrowserHost with show_popover(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  match self.slots[idx].dom {
    Some(d) =>
      if el_show_popover(d) {
        self.slots[idx].popover_open = true
        Ok(())
      } else {
        Err(UnsupportedOnTarget)
      }
    None => Err(UnsupportedOnTarget)
  }
}

///|
pub impl Host for BrowserHost with hide_popover(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  self.slots[idx].popover_open = false
  match self.slots[idx].dom {
    Some(d) => el_hide_popover(d)
    None => ()
  }
  Ok(())
}

///|
pub impl Host for BrowserHost with get_text(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  match self.slots[idx].dom {
    Some(d) => Ok(el_get_text(d))
    None => Ok(self.slots[idx].text)
  }
}

///|
pub impl Host for BrowserHost with get_attr(self, node, name) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  match self.slots[idx].dom {
    Some(d) => Ok(el_get_attr(d, name))
    None => Ok(self.slots[idx].attrs.get(name))
  }
}

///|
pub impl Host for BrowserHost with attr_names(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  match self.slots[idx].dom {
    Some(d) => {
      let raw = el_attr_names_json(d)
      let out : Array[String] = []
      let parsed : Json? = try Some(@json.parse(raw)) catch {
        _ => None
      }
      match parsed {
        Some(Array(items)) =>
          for item in items {
            match item {
              String(name) => out.push(name)
              _ => ()
            }
          }
        _ => ()
      }
      Ok(out)
    }
    None => {
      let out : Array[String] = []
      for k, _ in self.slots[idx].attrs {
        out.push(k)
      }
      Ok(out)
    }
  }
}

///|
pub impl Host for BrowserHost with get_property_str(self, node, prop) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let s = self.slots[idx]
  match s.dom {
    Some(d) => Ok(el_get_prop_str(d, prop))
    None =>
      match s.props_str.get(prop) {
        Some(v) => Ok(v)
        None =>
          if prop == "value" {
            match s.attrs.get("value") {
              Some(v) => Ok(v)
              None => Ok("")
            }
          } else {
            Ok("")
          }
      }
  }
}

///|
pub impl Host for BrowserHost with get_property_bool(self, node, prop) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let s = self.slots[idx]
  match s.dom {
    Some(d) => Ok(el_get_prop_bool(d, prop))
    None =>
      match s.props_bool.get(prop) {
        Some(v) => Ok(v)
        None => Ok(s.attrs.contains(prop))
      }
  }
}

///|
pub impl Host for BrowserHost with get_selection(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let s = self.slots[idx]
  match s.dom {
    Some(d) =>
      Ok(
        (
          el_get_selection_start(d),
          el_get_selection_end(d),
          normalize_selection_direction(el_get_selection_direction(d)),
        ),
      )
    None => Ok((s.selection_start, s.selection_end, s.selection_dir))
  }
}

///|
pub impl Host for BrowserHost with node_tag(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  Ok(self.slots[idx].tag)
}

///|
pub impl Host for BrowserHost with children_of(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let out : Array[NodeId] = []
  for cid in self.slots[idx].children {
    out.push(self.node_id_at(cid))
  }
  Ok(out)
}

///|
pub impl Host for BrowserHost with parent_of(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  match self.slots[idx].parent {
    Some(p) => Ok(Some(self.node_id_at(p)))
    None => Ok(None)
  }
}

///|
pub impl Host for BrowserHost with is_connected(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(_) => return false
  }
  if is_browser() {
    match self.slots[idx].dom {
      Some(d) => return el_is_connected(d)
      None => ()
    }
  }
  let mut cur : Int? = Some(idx)
  let mut steps = self.slots.length() + 1
  while steps > 0 {
    steps -= 1
    match cur {
      Some(i) => {
        if !self.slots[i].alive {
          return false
        }
        if self.slots[i].is_root {
          return true
        }
        cur = self.slots[i].parent
      }
      None => return false
    }
  }
  false
}

///|
pub impl Host for BrowserHost with focused_node(self) {
  if is_browser() {
    match doc_active_element() {
      Some(active_el) => {
        let found = self.find_node_for_dom(active_el)
        dom_release(active_el)
        return found
      }
      None => return None
    }
  }
  self.focused_slot
}

///|
pub impl Host for BrowserHost with mark_root(self, node) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  self.slots[idx].is_root = true
  Ok(())
}

///|
pub impl Host for BrowserHost with discover_children(self, parent) {
  self.discover_dom_children(parent)
}

///|
pub impl Host for BrowserHost with add_listener(
  self,
  node,
  event_name,
  capture,
  passive,
  cb,
) {
  let idx = match self.validate(node) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let id = self.next_listener_id
  self.next_listener_id += 1
  self.slots[idx].listener_ids.push(id)
  self.listener_owner[id] = idx
  match self.slots[idx].dom {
    Some(d) => {
      let dom_lid = el_add_event_listener(
        d,
        event_name,
        capture,
        passive,
        fn(raw) {
          let ev = decode_normalized_event(event_name, raw)
          if passive {
            ignore(cb(ev))
            false
          } else {
            cb(ev)
          }
        },
      )
      self.dom_listeners[id] = dom_lid
    }
    None => ()
  }
  Ok(id)
}

///|
pub impl Host for BrowserHost with add_delegated_listener(
  self,
  root,
  event_name,
  passive,
  cb,
) {
  let root_idx = match self.validate(root) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let id = self.next_listener_id
  self.next_listener_id += 1
  if is_browser() {
    let dom_lid = doc_add_event_listener(
      event_name,
      true,
      passive,
      fn(target_dom, raw) {
        match self.resolve_event_target(root_idx, target_dom) {
          Some(target_nid) => {
            let ev = decode_normalized_event(event_name, raw)
            if passive {
              ignore(cb(target_nid, ev))
              false
            } else {
              cb(target_nid, ev)
            }
          }
          None => false
        }
      },
    )
    self.dom_listeners[id] = dom_lid
  }
  Ok(id)
}

///|
pub impl Host for BrowserHost with add_global_listener(
  self,
  event_name,
  capture,
  passive,
  cb,
) {
  let id = self.next_listener_id
  self.next_listener_id += 1
  if is_browser() {
    let dom_lid = doc_add_event_listener(
      event_name,
      capture,
      passive,
      fn(_, raw) {
        let ev = decode_normalized_event(event_name, raw)
        if passive {
          ignore(cb(ev))
          false
        } else {
          cb(ev)
        }
      },
    )
    self.dom_listeners[id] = dom_lid
  }
  Ok(id)
}

///|
pub impl Host for BrowserHost with remove_listener(self, listener_id) {
  match self.listener_owner.get(listener_id) {
    Some(slot_idx) => {
      self.listener_owner.remove(listener_id)
      if slot_idx >= 0 && slot_idx < self.slots.length() {
        ignore(remove_int_first(self.slots[slot_idx].listener_ids, listener_id))
      }
    }
    None => ()
  }
  match self.dom_listeners.get(listener_id) {
    Some(dom_lid) => {
      el_remove_event_listener(dom_lid)
      self.dom_listeners.remove(listener_id)
    }
    None => ()
  }
}

///|
/// Reusable `DomEl` ID-lookup cache that validates `el_is_connected` on every cache hit
/// and automatically calls `dom_release` on stale eviction, invalidation, and `clear()`
/// so zero `DomEl` handles ever leak across `js`, `native`, or `wasm-gc`.
pub struct ConnectedDomCache {
  priv entries : Map[String, DomEl]
  priv mut hits : Int
  priv mut misses : Int
  priv mut evictions : Int
}

///|
pub fn ConnectedDomCache::new() -> ConnectedDomCache {
  { entries: Map([]), hits: 0, misses: 0, evictions: 0 }
}

///|
/// Returns the live connected `DomEl` for `id`, caching across repeated lookups and
/// verifying both connectedness and live `document.getElementById(id) === cached`
/// identity on every hit so ID transfers to another connected element never return a
/// stale handle and zero `DomEl` handles ever leak.
pub fn ConnectedDomCache::get(self : ConnectedDomCache, id : String) -> DomEl? {
  match self.entries.get(id) {
    Some(el) =>
      if el_matches_doc_id(el, id) {
        self.hits += 1
        return Some(el)
      } else {
        self.entries.remove(id)
        dom_release(el)
        self.evictions += 1
      }
    None => ()
  }
  self.misses += 1
  match dom_get(id) {
    Some(fresh) =>
      if el_matches_doc_id(fresh, id) {
        self.entries[id] = fresh
        Some(fresh)
      } else {
        dom_release(fresh)
        None
      }
    None => None
  }
}

///|
/// Evicts and releases the cached `DomEl` handle for `id`, if present.
pub fn ConnectedDomCache::invalidate(
  self : ConnectedDomCache,
  id : String,
) -> Unit {
  match self.entries.get(id) {
    Some(el) => {
      self.entries.remove(id)
      dom_release(el)
      self.evictions += 1
    }
    None => ()
  }
}

///|
/// Releases all cached `DomEl` handles and empties the cache (zero handle leaks).
pub fn ConnectedDomCache::clear(self : ConnectedDomCache) -> Unit {
  for _, el in self.entries {
    dom_release(el)
    self.evictions += 1
  }
  self.entries.clear()
}

///|
pub fn ConnectedDomCache::len(self : ConnectedDomCache) -> Int {
  self.entries.length()
}

///|
pub fn ConnectedDomCache::hits(self : ConnectedDomCache) -> Int {
  self.hits
}

///|
pub fn ConnectedDomCache::misses(self : ConnectedDomCache) -> Int {
  self.misses
}

///|
pub fn ConnectedDomCache::evictions(self : ConnectedDomCache) -> Int {
  self.evictions
}

///|
/// Escapes HTML text and attribute values (`SWB-015`, `SWB-021`).
pub fn escape_html(raw : String) -> String {
  escape_html_attr(raw)
}
