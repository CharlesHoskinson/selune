///|
/// Host-agnostic TEA `Runtime[Model, Msg, H]` with `Command` modes (`Latest`, `Queue`,
/// `Concurrent`), wrapping-epoch switch cancellation, post-commit synchronous ref commands,
/// subscription diffing (teardown-before-start), modal-aware shortcut gating, FIFO queued
/// re-entrant event dispatch, and component-bounded parent-before-child dirty scheduling
/// (`SWB-005`..`SWB-011`, `SWB-023`..`SWB-025`).

///|
/// Declarative TEA effect / DOM ref command (`SWB-006`, `SWB-007`, `SWB-024`).
pub(all) enum Command[Msg] {
  NoCmd
  Batch(Array[Command[Msg]])
  Perform(
    key~ : String,
    mode~ : CommandMode,
    run~ : ((Msg) -> Unit) -> AbortHandle,
  )
  PerformScoped(
    owner~ : String,
    key~ : String,
    mode~ : CommandMode,
    run~ : ((Msg) -> Unit) -> AbortHandle,
  )
  Focus(String)
  Blur(String)
  ScrollIntoView(String)
  Measure(String, (DomRect) -> Msg)
  Select(ref_id~ : String, start~ : Int, end~ : Int, direction~ : String)
  DirtyComponent(String)
  DirtyRoot
}

///|
pub fn[Msg] Command::none() -> Command[Msg] {
  NoCmd
}

///|
pub fn[Msg] Command::batch(cmds : Array[Command[Msg]]) -> Command[Msg] {
  Batch(cmds)
}

///|
pub fn[Msg] Command::perform(
  key : String,
  mode : CommandMode,
  run : ((Msg) -> Unit) -> AbortHandle,
) -> Command[Msg] {
  Perform(key~, mode~, run~)
}

///|
pub fn[Msg] Command::perform_scoped(
  owner : String,
  key : String,
  mode : CommandMode,
  run : ((Msg) -> Unit) -> AbortHandle,
) -> Command[Msg] {
  PerformScoped(owner~, key~, mode~, run~)
}

///|
pub fn[Msg] Command::focus(ref_id : String) -> Command[Msg] {
  Focus(ref_id)
}

///|
pub fn[Msg] Command::blur(ref_id : String) -> Command[Msg] {
  Blur(ref_id)
}

///|
pub fn[Msg] Command::scroll_into_view(ref_id : String) -> Command[Msg] {
  ScrollIntoView(ref_id)
}

///|
pub fn[Msg] Command::measure(
  ref_id : String,
  to_msg : (DomRect) -> Msg,
) -> Command[Msg] {
  Measure(ref_id, to_msg)
}

///|
pub fn[Msg] Command::select(
  ref_id : String,
  start : Int,
  end : Int,
  direction~ : String = "forward",
) -> Command[Msg] {
  Select(ref_id~, start~, end~, direction~)
}

///|
/// Marks a mounted subcomponent `id` dirty without forcing a root re-render when no
/// root state changed (`SWB-005`, `F-06`).
pub fn[Msg] Command::dirty_component(id : String) -> Command[Msg] {
  DirtyComponent(id)
}

///|
/// Explicitly marks the root view dirty alongside any `DirtyComponent` commands.
pub fn[Msg] Command::dirty_root() -> Command[Msg] {
  DirtyRoot
}

///|
/// Typed command / ref execution error recorded without crashing the runtime (`SWB-006`, `SWB-007`).
#derive(Eq, Debug)
pub(all) enum CommandError {
  GenerationExhausted(owner~ : String, key~ : String)
  Unmounted(owner~ : String, key~ : String)
  StaleRefMiss(String)
}

///|
/// Kind of declarative runtime subscription (`SWB-011`, `SWB-024`).
pub(all) enum SubKind[Msg] {
  Custom(start~ : ((Msg) -> Unit) -> () -> Unit)
  KeyboardShortcut(
    key~ : String,
    ctrl~ : Bool,
    alt~ : Bool,
    shift~ : Bool,
    meta~ : Bool,
    while_modal~ : Bool,
    msg~ : Msg,
  )
  ModalHold(hold_key~ : String)
}

///|
/// Keyed subscription specification diffed across renders (`SWB-011`, `SWB-024`).
pub(all) struct SubSpec[Msg] {
  key : String
  kind : SubKind[Msg]
}

///|
pub fn[Msg] sub_custom(
  key : String,
  start : ((Msg) -> Unit) -> () -> Unit,
) -> SubSpec[Msg] {
  { key, kind: Custom(start~) }
}

///|
pub fn[Msg] sub_shortcut(
  key : String,
  key_name : String,
  msg : Msg,
  ctrl~ : Bool = false,
  alt~ : Bool = false,
  shift~ : Bool = false,
  meta~ : Bool = false,
  while_modal~ : Bool = false,
) -> SubSpec[Msg] {
  {
    key,
    kind: KeyboardShortcut(
      key=key_name,
      ctrl~,
      alt~,
      shift~,
      meta~,
      while_modal~,
      msg~,
    ),
  }
}

///|
pub fn[Msg] sub_modal_hold(key : String, hold_key : String) -> SubSpec[Msg] {
  { key, kind: ModalHold(hold_key~) }
}

///|
priv struct ActiveShortcut[Msg] {
  key : String
  ctrl : Bool
  alt : Bool
  shift : Bool
  meta : Bool
  while_modal : Bool
  msg : Msg
}

///|
struct ActiveSub[Msg] {
  teardown : () -> Unit
  mut shortcut : ActiveShortcut[Msg]?
}

///|
struct QueueLane[Msg] {
  mut running : Bool
  mut active_abort : AbortHandle?
  mut active_run_id : Int
  pending : Array[((Msg) -> Unit) -> AbortHandle]
}

///|
priv struct EffectCmd[Msg] {
  owner : String
  key : String
  mode : CommandMode
  run : ((Msg) -> Unit) -> AbortHandle
}

///|
fn scoped_cmd_key(owner : String, key : String) -> String {
  owner + "\u{0000}" + key
}

///|
struct MountedSubcomponent[Model, Msg] {
  parent_node : NodeId
  view : (Model) -> VNode[Msg]
  mut tree : Array[MountedNode[Msg]]
}

///|
priv struct QueuedMsg[Msg] {
  msg : Msg
  target_component : String?
}

///|
/// Host-agnostic TEA runtime managing view reconciliation, capture-phase delegation,
/// commands, subscriptions, modal stack / shortcuts, post-commit ref commands,
/// component-bounded dirty scheduling, and FIFO re-entrant dispatch.
pub struct Runtime[Model, Msg, H] {
  host : H
  root_node : NodeId
  mut model : Model
  update_fn : (Model, Msg) -> (Model, Array[Command[Msg]])
  view_fn : (Model) -> VNode[Msg]
  subs_fn : (Model) -> Array[SubSpec[Msg]]
  mut mounted_tree : Array[MountedNode[Msg]]
  mut mounted : Bool
  mut flushing : Bool
  mut dirty : Bool
  mut tree_needs_rebuild : Bool
  mut continuation_scheduled : Bool
  mut continuation_sched : ((() -> Unit) -> Unit)?
  auto_flush : Bool
  priv msg_queue : Array[QueuedMsg[Msg]]
  reconcile_ctx : ReconcileContext[Msg]
  modals : ModalStack
  delegated_listeners : Map[String, (Int, Bool)]
  mut global_key_listener_id : Int
  scheduler : ComponentScheduler
  subcomponents : Map[String, MountedSubcomponent[Model, Msg]]
  latest_gates : Map[String, CommandSwitchGate]
  latest_aborts : Map[String, AbortHandle]
  queue_lanes : Map[String, QueueLane[Msg]]
  concurrent_aborts : Map[Int, AbortHandle]
  mut next_run_id : Int
  active_subs : Map[String, ActiveSub[Msg]]
  active_sub_order : Array[String]
  sub_lifecycle_log : Array[String]
  command_errors : Array[CommandError]
  mut last_error : HostError?
  mut last_diff : KeyedDiffSummary?
  mut flush_count : Int
}

///|
/// Mounts a TEA application onto `root_node` in `host` (`SWB-004`..`SWB-011`, `SWB-023`..`SWB-025`).
pub fn[Model, Msg, H : Host] Runtime::mount(
  host : H,
  root_node : NodeId,
  init_model : Model,
  update : (Model, Msg) -> (Model, Array[Command[Msg]]),
  view : (Model) -> VNode[Msg],
  init_cmds~ : Array[Command[Msg]] = [],
  subscriptions~ : (Model) -> Array[SubSpec[Msg]] = fn(_) { [] },
  auto_flush~ : Bool = false,
) -> Result[Runtime[Model, Msg, H], HostError] {
  match host.mark_root(root_node) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let rt_ref : Ref[Runtime[Model, Msg, H]?] = Ref(None)
  let ctx : ReconcileContext[Msg] = ReconcileContext::new(
    fn(handler, ev) {
      match rt_ref.val {
        Some(rt) => rt.handle_dom_event(handler, ev)
        None => false
      }
    },
    on_composition_end=fn(_) {
      match rt_ref.val {
        Some(rt) => {
          rt.dirty = true
          if rt.auto_flush && !rt.flushing {
            ignore(rt.flush())
          }
        }
        None => ()
      }
    },
    delegated_capture=true,
  )
  let rt : Runtime[Model, Msg, H] = {
    host,
    root_node,
    model: init_model,
    update_fn: update,
    view_fn: view,
    subs_fn: subscriptions,
    mounted_tree: [],
    mounted: true,
    flushing: false,
    dirty: true,
    tree_needs_rebuild: false,
    continuation_scheduled: false,
    continuation_sched: None,
    auto_flush,
    msg_queue: [],
    reconcile_ctx: ctx,
    modals: ModalStack::new(),
    delegated_listeners: Map([]),
    global_key_listener_id: 0,
    scheduler: ComponentScheduler::new(),
    subcomponents: Map([]),
    latest_gates: Map([]),
    latest_aborts: Map([]),
    queue_lanes: Map([]),
    concurrent_aborts: Map([]),
    next_run_id: 1,
    active_subs: Map([]),
    active_sub_order: [],
    sub_lifecycle_log: [],
    command_errors: [],
    last_error: None,
    last_diff: None,
    flush_count: 0,
  }
  rt_ref.val = Some(rt)
  // Initial commit + delegated capture listeners + post-commit ref commands + subscriptions + effects
  let ref_cmds : Array[Command[Msg]] = []
  let effect_cmds : Array[EffectCmd[Msg]] = []
  partition_commands(init_cmds, ref_cmds, effect_cmds)
  rt.flushing = true
  let initial_vnode = (rt.view_fn)(rt.model)
  match
    reconcile_children(rt.host, rt.root_node, [], [initial_vnode], rt.reconcile_ctx) {
    Ok((tree, diff)) => {
      rt.mounted_tree = tree
      rt.last_diff = Some(diff)
      rt.dirty = false
      rt.flush_count += 1
    }
    Err(e) => {
      rt.flushing = false
      rt.mounted = false
      return Err(e)
    }
  }
  rt.sync_delegated_listeners()
  rt.reconcile_subscriptions()
  rt.run_ref_commands(ref_cmds)
  rt.flushing = false
  rt.launch_effects(effect_cmds)
  if rt.auto_flush &&
    rt.mounted &&
    (!rt.msg_queue.is_empty() || rt.dirty || rt.scheduler.has_dirty()) {
    ignore(rt.flush())
  }
  Ok(rt)
}

///|
/// Internal constructor used by `HtmlHydrate` after adopting an existing SSR DOM tree.
fn[Model, Msg, H : Host] Runtime::from_hydrated(
  host : H,
  root_node : NodeId,
  init_model : Model,
  update : (Model, Msg) -> (Model, Array[Command[Msg]]),
  view : (Model) -> VNode[Msg],
  subscriptions : (Model) -> Array[SubSpec[Msg]],
  auto_flush : Bool,
) -> (Runtime[Model, Msg, H], Ref[Runtime[Model, Msg, H]?]) {
  let rt_ref : Ref[Runtime[Model, Msg, H]?] = Ref(None)
  let ctx : ReconcileContext[Msg] = ReconcileContext::new(
    fn(handler, ev) {
      match rt_ref.val {
        Some(rt) => rt.handle_dom_event(handler, ev)
        None => false
      }
    },
    on_composition_end=fn(_) {
      match rt_ref.val {
        Some(rt) => {
          rt.dirty = true
          if rt.auto_flush && !rt.flushing {
            ignore(rt.flush())
          }
        }
        None => ()
      }
    },
    delegated_capture=true,
  )
  let rt : Runtime[Model, Msg, H] = {
    host,
    root_node,
    model: init_model,
    update_fn: update,
    view_fn: view,
    subs_fn: subscriptions,
    mounted_tree: [],
    mounted: true,
    flushing: false,
    dirty: false,
    tree_needs_rebuild: false,
    continuation_scheduled: false,
    continuation_sched: None,
    auto_flush,
    msg_queue: [],
    reconcile_ctx: ctx,
    modals: ModalStack::new(),
    delegated_listeners: Map([]),
    global_key_listener_id: 0,
    scheduler: ComponentScheduler::new(),
    subcomponents: Map([]),
    latest_gates: Map([]),
    latest_aborts: Map([]),
    queue_lanes: Map([]),
    concurrent_aborts: Map([]),
    next_run_id: 1,
    active_subs: Map([]),
    active_sub_order: [],
    sub_lifecycle_log: [],
    command_errors: [],
    last_error: None,
    last_diff: None,
    flush_count: 0,
  }
  rt_ref.val = Some(rt)
  (rt, rt_ref)
}

///|
pub fn[Model, Msg, H] Runtime::model(self : Runtime[Model, Msg, H]) -> Model {
  self.model
}

///|
pub fn[Model, Msg, H] Runtime::is_mounted(self : Runtime[Model, Msg, H]) -> Bool {
  self.mounted
}

///|
pub fn[Model, Msg, H] Runtime::is_flushing(self : Runtime[Model, Msg, H]) -> Bool {
  self.flushing
}

///|
pub fn[Model, Msg, H] Runtime::pending_messages(
  self : Runtime[Model, Msg, H],
) -> Int {
  self.msg_queue.length()
}

///|
/// Returns `true` iff mounted and pending messages, dirty root, or dirty subcomponents remain.
pub fn[Model, Msg, H] Runtime::has_pending_work(
  self : Runtime[Model, Msg, H],
) -> Bool {
  self.mounted &&
  (!self.msg_queue.is_empty() || self.dirty || self.scheduler.has_dirty())
}

///|
/// Returns `true` iff a continuation drain was scheduled after hitting the 64-round sync cap.
pub fn[Model, Msg, H] Runtime::has_scheduled_continuation(
  self : Runtime[Model, Msg, H],
) -> Bool {
  self.continuation_scheduled
}

///|
/// Installs a custom continuation scheduler (e.g. backed by `MockClock` in headless tests)
/// invoked whenever synchronous auto-flush hits round 64 with pending re-entrant work (`A11`).
pub fn[Model, Msg, H] Runtime::set_continuation_scheduler(
  self : Runtime[Model, Msg, H],
  sched : ((() -> Unit) -> Unit)?,
) -> Unit {
  self.continuation_sched = sched
}

///|
pub fn[Model, Msg, H] Runtime::flush_count(self : Runtime[Model, Msg, H]) -> Int {
  self.flush_count
}

///|
pub fn[Model, Msg, H] Runtime::last_error(
  self : Runtime[Model, Msg, H],
) -> HostError? {
  self.last_error
}

///|
pub fn[Model, Msg, H] Runtime::last_diff(
  self : Runtime[Model, Msg, H],
) -> KeyedDiffSummary? {
  self.last_diff
}

///|
pub fn[Model, Msg, H] Runtime::command_errors(
  self : Runtime[Model, Msg, H],
) -> Array[CommandError] {
  self.command_errors
}

///|
pub fn[Model, Msg, H] Runtime::sub_lifecycle_log(
  self : Runtime[Model, Msg, H],
) -> Array[String] {
  self.sub_lifecycle_log
}

///|
pub fn[Model, Msg, H] Runtime::modals(
  self : Runtime[Model, Msg, H],
) -> ModalStack {
  self.modals
}

///|
pub fn[Model, Msg, H] Runtime::scheduler(
  self : Runtime[Model, Msg, H],
) -> ComponentScheduler {
  self.scheduler
}

///|
/// Mounts a dirty-scheduled subcomponent into the element identified by `parent_ref`
/// so updates touching only `id` re-render strictly that component in parent-before-child
/// `depth` order without re-rendering clean siblings (`SWB-005`).
pub fn[Model, Msg, H : Host] Runtime::mount_component(
  self : Runtime[Model, Msg, H],
  id : String,
  parent_ref : String,
  depth : Int,
  view : (Model) -> VNode[Msg],
) -> Result[Unit, HostError] {
  if !self.mounted {
    return Err(InvalidHandle)
  }
  let parent_node = match self.reconcile_ctx.refs.get(parent_ref) {
    Some(n) => n
    None => return Err(NodeNotFound)
  }
  let initial = view(self.model)
  let mounted = match
    reconcile_children(self.host, parent_node, [], [initial], self.reconcile_ctx) {
    Ok((tree, _)) => tree
    Err(e) => return Err(e)
  }
  let sub : MountedSubcomponent[Model, Msg] = {
    parent_node,
    view,
    tree: mounted,
  }
  self.subcomponents[id] = sub
  self.scheduler.register(id, depth, fn() {
    match self.subcomponents.get(id) {
      Some(s) => {
        let next_v = (s.view)(self.model)
        match
          reconcile_children(
            self.host,
            s.parent_node,
            s.tree,
            [next_v],
            self.reconcile_ctx,
          ) {
          Ok((next_tree, diff)) => {
            s.tree = next_tree
            self.last_diff = Some(diff)
          }
          Err(e) => self.last_error = Some(e)
        }
      }
      None => ()
    }
  })
  self.sync_delegated_listeners()
  Ok(())
}

///|
/// Marks a mounted subcomponent `id` dirty in the runtime's `ComponentScheduler` (`SWB-005`).
pub fn[Model, Msg, H : Host] Runtime::mark_component_dirty(
  self : Runtime[Model, Msg, H],
  id : String,
) -> Unit {
  if !self.mounted {
    return
  }
  self.scheduler.mark_dirty(id)
  if self.auto_flush && !self.flushing {
    ignore(self.flush())
  }
}

///|
/// Unmounts a registered subcomponent and releases its mounted DOM subtree (`SWB-005`).
pub fn[Model, Msg, H : Host] Runtime::unmount_component(
  self : Runtime[Model, Msg, H],
  id : String,
) -> Unit {
  self.scheduler.unmount(id)
  match self.subcomponents.get(id) {
    Some(sub) => {
      self.subcomponents.remove(id)
      for child in sub.tree {
        ignore(self.host.remove_child(sub.parent_node, child.node_id))
        unmount_mounted_node(self.host, child, self.reconcile_ctx)
      }
      sub.tree.clear()
      self.sync_delegated_listeners()
    }
    None => ()
  }
}

///|
pub fn[Model, Msg, H] Runtime::ref_node(
  self : Runtime[Model, Msg, H],
  ref_id : String,
) -> NodeId? {
  self.reconcile_ctx.refs.get(ref_id)
}

///|
pub fn[Model, Msg, H] Runtime::refs(
  self : Runtime[Model, Msg, H],
) -> Map[String, NodeId] {
  self.reconcile_ctx.refs
}

///|
pub fn[Model, Msg, H] Runtime::mounted_roots(
  self : Runtime[Model, Msg, H],
) -> Array[MountedNode[Msg]] {
  self.mounted_tree
}

///|
/// Marks a node as currently in IME composition (used by hydration and tests).
pub fn[Model, Msg, H] Runtime::set_node_composing(
  self : Runtime[Model, Msg, H],
  node : NodeId,
  composing : Bool,
) -> Unit {
  if composing {
    self.reconcile_ctx.composing_slots[node.slot()] = true
  } else {
    self.reconcile_ctx.composing_slots.remove(node.slot())
  }
}

///|
pub fn[Model, Msg, H] Runtime::is_node_composing(
  self : Runtime[Model, Msg, H],
  node : NodeId,
) -> Bool {
  match self.reconcile_ctx.composing_slots.get(node.slot()) {
    Some(b) => b
    None => false
  }
}

///|
/// Seeds a specific `CommandSwitchGate` for `(owner, key)` so tests can verify
/// wrapping-epoch transitions and fail-closed exhaustion cleanly (`SWB-006`).
pub fn[Model, Msg, H] Runtime::set_latest_gate(
  self : Runtime[Model, Msg, H],
  owner : String,
  key : String,
  gate : CommandSwitchGate,
) -> Unit {
  self.latest_gates[scoped_cmd_key(owner, key)] = gate
}

///|
/// Handles a DOM event synchronously for `preventDefault` (via `@proofs.event_dispatch_prevent`),
/// and queues any produced message FIFO if a flush is currently active (`SWB-008`, `SWB-025`).
pub fn[Model, Msg, H : Host] Runtime::handle_dom_event(
  self : Runtime[Model, Msg, H],
  handler : EventHandler[Msg],
  ev : NormalizedEvent,
) -> Bool {
  if !self.mounted {
    return false
  }
  let msg_opt = (handler.decode)(ev)
  let decision = decide_event_dispatch(
    match msg_opt {
      Some(_) => true
      None => false
    },
    handler.options,
  )
  match msg_opt {
    Some(m) => self.enqueue_message(m)
    None => ()
  }
  decision.prevent_default
}

///|
fn[Msg] find_mounted_by_node_id(
  nodes : Array[MountedNode[Msg]],
  target : NodeId,
) -> MountedNode[Msg]? {
  for n in nodes {
    if n.node_id == target {
      return Some(n)
    }
    match find_mounted_by_node_id(n.children, target) {
      Some(found) => return Some(found)
      None => ()
    }
  }
  None
}

///|
fn[Msg] collect_delegated_events_from_nodes(
  nodes : Array[MountedNode[Msg]],
  desired : Map[String, Bool],
) -> Unit {
  for n in nodes {
    for h in n.handlers {
      let ev_name = h.event_name
      match desired.get(ev_name) {
        Some(cur_passive) =>
          // Non-passive handler requires non-passive capture listener
          desired[ev_name] = cur_passive && h.options.passive
        None => desired[ev_name] = h.options.passive
      }
    }
    if is_controlled_text_control(n.tag, n.props) {
      if !desired.contains("compositionstart") {
        desired["compositionstart"] = true
      }
      if !desired.contains("compositionend") {
        desired["compositionend"] = true
      }
      if !desired.contains("blur") {
        desired["blur"] = true
      }
    }
    collect_delegated_events_from_nodes(n.children, desired)
  }
}

///|
/// Synchronizes document/root capture-phase delegated listeners with all currently mounted
/// handlers and controlled IME inputs (`SWB-008`, `SWB-009`, `SWB-025`).
fn[Model, Msg, H : Host] Runtime::sync_delegated_listeners(
  self : Runtime[Model, Msg, H],
) -> Unit {
  let desired : Map[String, Bool] = Map([])
  collect_delegated_events_from_nodes(self.mounted_tree, desired)
  for _, sub in self.subcomponents {
    collect_delegated_events_from_nodes(sub.tree, desired)
  }
  // Remove listeners no longer needed or whose passive mode changed
  let to_remove : Array[String] = []
  for ev_name, pair in self.delegated_listeners {
    match desired.get(ev_name) {
      Some(want_passive) => if pair.1 != want_passive { to_remove.push(ev_name) }
      None => to_remove.push(ev_name)
    }
  }
  for ev_name in to_remove {
    match self.delegated_listeners.get(ev_name) {
      Some((lid, _)) => {
        self.host.remove_listener(lid)
        self.delegated_listeners.remove(ev_name)
      }
      None => ()
    }
  }
  // Register missing document/root capture listeners
  for ev_name, is_passive in desired {
    if !self.delegated_listeners.contains(ev_name) {
      let name_copy = ev_name
      match
        self.host.add_delegated_listener(
          self.root_node,
          name_copy,
          is_passive,
          fn(target_nid, ev) {
            match self.dispatch_delegated(target_nid, name_copy, ev) {
              Ok(out) => out.default_prevented
              Err(_) => false
            }
          },
        ) {
        Ok(lid) => self.delegated_listeners[name_copy] = (lid, is_passive)
        Err(_) => ()
      }
    }
  }
}

///|
fn[Model, Msg, H] Runtime::find_mounted_node(
  self : Runtime[Model, Msg, H],
  target : NodeId,
) -> MountedNode[Msg]? {
  match find_mounted_by_node_id(self.mounted_tree, target) {
    Some(found) => return Some(found)
    None => ()
  }
  for _, sub in self.subcomponents {
    match find_mounted_by_node_id(sub.tree, target) {
      Some(found) => return Some(found)
      None => ()
    }
  }
  None
}

///|
/// Capture-delegated event dispatch walking strictly in target-to-ancestor order
/// from `target` up to `root_node` via `Host::parent_of` (`SWB-008`, `SWB-025`).
/// Invokes `decide_event_dispatch` synchronously on every matching handler (never calling
/// `stopPropagation` and never calling `preventDefault` on passive listeners) and returns
/// `DispatchOutcome` so a bubble-phase `BrowserRouter` observes `default_prevented`.
pub fn[Model, Msg, H : Host] Runtime::dispatch_delegated(
  self : Runtime[Model, Msg, H],
  target : NodeId,
  event_name : String,
  ev : NormalizedEvent,
) -> Result[DispatchOutcome, HostError] {
  if !self.mounted {
    return Ok({ default_prevented: false, handlers_invoked: 0 })
  }
  // Validate target and walk target -> ancestor path purely through Host::parent_of
  let _ = match self.host.node_tag(target) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  let path : Array[NodeId] = []
  let mut cur : NodeId? = Some(target)
  let mut steps = 0
  while steps < 4096 {
    steps += 1
    match cur {
      Some(nid) => {
        path.push(nid)
        if nid == self.root_node {
          break
        }
        cur = match self.host.parent_of(nid) {
          Ok(p) => p
          Err(_) => None
        }
      }
      None => break
    }
  }
  let mut default_prevented = false
  let mut invoked = 0
  // Deterministic target-to-ancestor order (`SWB-025`)
  for nid in path {
    match self.find_mounted_node(nid) {
      Some(mn) => {
        if is_controlled_text_control(mn.tag, mn.props) {
          if event_name == "compositionstart" {
            self.reconcile_ctx.composing_slots[nid.slot()] = true
          } else if event_name == "compositionend" || event_name == "blur" {
            if self.reconcile_ctx.composing_slots.contains(nid.slot()) {
              self.reconcile_ctx.composing_slots.remove(nid.slot())
              (self.reconcile_ctx.on_composition_end)(nid)
            }
          }
        }
        for h in mn.handlers {
          if h.event_name == event_name {
            invoked += 1
            let want_prevent = self.handle_dom_event(h, ev)
            if want_prevent {
              default_prevented = true
            }
          }
        }
      }
      None => ()
    }
  }
  Ok({ default_prevented, handlers_invoked: invoked })
}

///|
/// Enqueues a message onto the runtime FIFO queue (`SWB-025`).
/// If currently flushing (during render commit or post-commit ref command), defers
/// model mutation until the active flush completes!
pub fn[Model, Msg, H : Host] Runtime::dispatch(
  self : Runtime[Model, Msg, H],
  msg : Msg,
) -> Unit {
  self.enqueue_message(msg)
}

///|
/// Enqueues a component-local message targeting `component_id` so the root view stays
/// clean (`dirty == false`) unless `update` explicitly returns `Command::dirty_root()` (`F-06`).
pub fn[Model, Msg, H : Host] Runtime::dispatch_component(
  self : Runtime[Model, Msg, H],
  component_id : String,
  msg : Msg,
) -> Unit {
  if !self.mounted {
    return
  }
  self.msg_queue.push({ msg, target_component: Some(component_id) })
  if self.auto_flush && !self.flushing {
    ignore(self.flush())
  }
}

///|
fn[Model, Msg, H : Host] Runtime::enqueue_message(
  self : Runtime[Model, Msg, H],
  msg : Msg,
) -> Unit {
  if !self.mounted {
    return
  }
  self.msg_queue.push({ msg, target_component: None })
  if self.auto_flush && !self.flushing {
    ignore(self.flush())
  }
}

///|
/// Dispatches a global keyboard event against active `KeyboardShortcut` subscriptions,
/// enforcing `ModalStack::shortcut_allowed(while_modal)` including `modal_hold` (`SWB-011`).
pub fn[Model, Msg, H : Host] Runtime::dispatch_global_key(
  self : Runtime[Model, Msg, H],
  kp : KeyPayload,
) -> Bool {
  if !self.mounted {
    return false
  }
  let mut matched = false
  for sub_key in self.active_sub_order {
    match self.active_subs.get(sub_key) {
      Some(active) =>
        match active.shortcut {
          Some(sc) =>
            if sc.key == kp.key &&
              sc.ctrl == kp.ctrl &&
              sc.alt == kp.alt &&
              sc.shift == kp.shift &&
              sc.meta == kp.meta {
              if self.modals.shortcut_allowed(sc.while_modal) {
                matched = true
                self.enqueue_message(sc.msg)
              }
            }
          None => ()
        }
      None => ()
    }
  }
  matched
}

///|
fn[Msg] partition_commands_ext(
  cmds : Array[Command[Msg]],
  ref_cmds : Array[Command[Msg]],
  effect_cmds : Array[EffectCmd[Msg]],
  dirty_components : Array[String],
  explicit_root : Ref[Bool],
) -> Unit {
  for c in cmds {
    match c {
      NoCmd => ()
      Batch(xs) =>
        partition_commands_ext(
          xs,
          ref_cmds,
          effect_cmds,
          dirty_components,
          explicit_root,
        )
      Perform(key~, mode~, run~) =>
        effect_cmds.push({ owner: "root", key, mode, run })
      PerformScoped(owner~, key~, mode~, run~) =>
        effect_cmds.push({ owner, key, mode, run })
      Focus(_) | Blur(_) | ScrollIntoView(_) | Measure(_, _) | Select(..) =>
        ref_cmds.push(c)
      DirtyComponent(cid) => dirty_components.push(cid)
      DirtyRoot => explicit_root.val = true
    }
  }
}

///|
fn[Msg] partition_commands(
  cmds : Array[Command[Msg]],
  ref_cmds : Array[Command[Msg]],
  effect_cmds : Array[EffectCmd[Msg]],
) -> Unit {
  let unused_comps : Array[String] = []
  let unused_root = Ref(false)
  partition_commands_ext(
    cmds,
    ref_cmds,
    effect_cmds,
    unused_comps,
    unused_root,
  )
}

///|
fn[Msg] has_explicit_focus_cmd(ref_cmds : Array[Command[Msg]]) -> Bool {
  for c in ref_cmds {
    match c {
      Focus(_) | Blur(_) => return true
      _ => ()
    }
  }
  false
}

///|
fn[Model, Msg, H : Host] Runtime::run_ref_commands(
  self : Runtime[Model, Msg, H],
  ref_cmds : Array[Command[Msg]],
) -> Unit {
  for c in ref_cmds {
    match c {
      Focus(ref_id) =>
        match self.reconcile_ctx.refs.get(ref_id) {
          Some(nid) => ignore(self.host.focus(nid))
          None => self.command_errors.push(StaleRefMiss(ref_id))
        }
      Blur(ref_id) =>
        match self.reconcile_ctx.refs.get(ref_id) {
          Some(nid) => ignore(self.host.blur(nid))
          None => self.command_errors.push(StaleRefMiss(ref_id))
        }
      ScrollIntoView(ref_id) =>
        match self.reconcile_ctx.refs.get(ref_id) {
          Some(nid) => ignore(self.host.scroll_into_view(nid))
          None => self.command_errors.push(StaleRefMiss(ref_id))
        }
      Measure(ref_id, to_msg) =>
        match self.reconcile_ctx.refs.get(ref_id) {
          Some(nid) =>
            match self.host.measure(nid) {
              Ok(rect) =>
                self.msg_queue.push({
                  msg: to_msg(rect),
                  target_component: None,
                })
              Err(_) => self.command_errors.push(StaleRefMiss(ref_id))
            }
          None => self.command_errors.push(StaleRefMiss(ref_id))
        }
      Select(ref_id~, start~, end~, direction~) =>
        match self.reconcile_ctx.refs.get(ref_id) {
          Some(nid) =>
            ignore(self.host.set_selection(nid, start, end, direction))
          None => self.command_errors.push(StaleRefMiss(ref_id))
        }
      _ => ()
    }
  }
}

///|
fn[Model, Msg, H : Host] Runtime::launch_effects(
  self : Runtime[Model, Msg, H],
  effects : Array[EffectCmd[Msg]],
) -> Unit {
  for eff in effects {
    if !self.mounted {
      self.command_errors.push(Unmounted(owner=eff.owner, key=eff.key))
      continue
    }
    let sk = scoped_cmd_key(eff.owner, eff.key)
    match eff.mode {
      Latest => {
        let gate = match self.latest_gates.get(sk) {
          Some(g) => g
          None => {
            let g = CommandSwitchGate::new()
            self.latest_gates[sk] = g
            g
          }
        }
        let prev_handle = self.latest_aborts.get(sk)
        if prev_handle is Some(_) {
          self.latest_aborts.remove(sk)
        }
        // Advance gate BEFORE invoking superseded abort callback so any synchronous
        // completion fired inside `abort()` is immediately rejected as stale (`SWB-006`)!
        let next_tok = gate.next_gen()
        match prev_handle {
          Some(h) => h.abort()
          None => ()
        }
        if !self.mounted {
          self.command_errors.push(Unmounted(owner=eff.owner, key=eff.key))
        } else {
          match next_tok {
            None =>
              self.command_errors.push(
                GenerationExhausted(owner=eff.owner, key=eff.key),
              )
            Some((epoch, gen)) => {
              let delivered = Ref(false)
              let done = fn(msg) {
                if delivered.val {
                  return
                }
                delivered.val = true
                if !self.mounted || !gate.accept(epoch, gen) {
                  return
                }
                self.latest_aborts.remove(sk)
                self.enqueue_message(msg)
              }
              let handle = (eff.run)(done)
              if !self.mounted {
                handle.abort()
              } else if !delivered.val && gate.accept(epoch, gen) {
                self.latest_aborts[sk] = handle
              }
            }
          }
        }
      }
      Queue => {
        let lane = match self.queue_lanes.get(sk) {
          Some(l) => l
          None => {
            let l : QueueLane[Msg] = {
              running: false,
              active_abort: None,
              active_run_id: 0,
              pending: [],
            }
            self.queue_lanes[sk] = l
            l
          }
        }
        lane.pending.push(eff.run)
        self.pump_queue_lane(sk)
      }
      Concurrent => {
        let cid = self.next_run_id
        self.next_run_id += 1
        let finished = Ref(false)
        self.concurrent_aborts[cid] = AbortHandle::noop()
        let done = fn(msg) {
          if finished.val ||
            !self.mounted ||
            !self.concurrent_aborts.contains(cid) {
            return
          }
          finished.val = true
          self.concurrent_aborts.remove(cid)
          self.enqueue_message(msg)
        }
        let handle = (eff.run)(done)
        if !self.mounted {
          self.concurrent_aborts.remove(cid)
          handle.abort()
        } else if !finished.val && self.concurrent_aborts.contains(cid) {
          self.concurrent_aborts[cid] = handle
        }
      }
    }
  }
}

///|
fn[Model, Msg, H : Host] Runtime::pump_queue_lane(
  self : Runtime[Model, Msg, H],
  sk : String,
) -> Unit {
  match self.queue_lanes.get(sk) {
    None => ()
    Some(lane) =>
      while self.mounted && !lane.running && lane.pending.length() > 0 {
        let runner = lane.pending.remove(0)
        let rid = self.next_run_id
        self.next_run_id += 1
        lane.running = true
        lane.active_run_id = rid
        lane.active_abort = None
        let sync_done = Ref(false)
        let done = fn(msg) {
          if !self.mounted || !lane.running || lane.active_run_id != rid {
            return
          }
          lane.running = false
          lane.active_abort = None
          sync_done.val = true
          self.enqueue_message(msg)
          self.pump_queue_lane(sk)
        }
        let handle = runner(done)
        if !self.mounted {
          lane.running = false
          lane.active_abort = None
          handle.abort()
        } else if !sync_done.val && lane.running && lane.active_run_id == rid {
          lane.active_abort = Some(handle)
        }
      }
  }
}

///|
/// Diffs active subscriptions against `(self.subs_fn)(self.model)`.
/// Strictly tears down all removed subscriptions BEFORE starting any added ones (`SWB-024`).
fn[Model, Msg, H : Host] Runtime::reconcile_subscriptions(
  self : Runtime[Model, Msg, H],
) -> Unit {
  let next_specs = (self.subs_fn)(self.model)
  let next_keys : Map[String, SubSpec[Msg]] = Map([])
  let next_order : Array[String] = []
  for spec in next_specs {
    if !next_keys.contains(spec.key) {
      next_order.push(spec.key)
    }
    next_keys[spec.key] = spec
  }
  // Phase 1: Teardown removed subscriptions FIRST
  let mut i = 0
  while i < self.active_sub_order.length() {
    let k = self.active_sub_order[i]
    if !next_keys.contains(k) {
      match self.active_subs.get(k) {
        Some(active) => {
          self.active_subs.remove(k)
          self.sub_lifecycle_log.push("stop:" + k)
          (active.teardown)()
        }
        None => ()
      }
    }
    i += 1
  }
  // Phase 2: Keep existing subscriptions running uninterrupted; start added ones AFTER teardowns
  let updated_order : Array[String] = []
  for k in next_order {
    let spec = match next_keys.get(k) {
      Some(s) => s
      None => continue
    }
    match self.active_subs.get(k) {
      Some(existing) => {
        match spec.kind {
          KeyboardShortcut(key~, ctrl~, alt~, shift~, meta~, while_modal~, msg~) =>
            existing.shortcut = Some({
              key,
              ctrl,
              alt,
              shift,
              meta,
              while_modal,
              msg,
            })
          _ => ()
        }
        updated_order.push(k)
      }
      None => {
        self.sub_lifecycle_log.push("start:" + k)
        let active : ActiveSub[Msg] = match spec.kind {
          Custom(start~) => {
            let td = start(fn(m) { self.enqueue_message(m) })
            { teardown: td, shortcut: None }
          }
          KeyboardShortcut(key~, ctrl~, alt~, shift~, meta~, while_modal~, msg~) =>
            {
              teardown: fn() { () },
              shortcut: Some({
                key,
                ctrl,
                alt,
                shift,
                meta,
                while_modal,
                msg,
              }),
            }
          ModalHold(hold_key~) => {
            self.modals.acquire_hold_key(hold_key)
            {
              teardown: fn() { self.modals.release_hold_key(hold_key) },
              shortcut: None,
            }
          }
        }
        self.active_subs[k] = active
        updated_order.push(k)
      }
    }
  }
  self.active_sub_order.clear()
  let mut has_shortcut = false
  for k in updated_order {
    self.active_sub_order.push(k)
    match self.active_subs.get(k) {
      Some(active) => if active.shortcut is Some(_) { has_shortcut = true }
      None => ()
    }
  }
  // Wire live document `keydown` shortcut feed gated by `ModalStack::shortcut_allowed` (`SWB-011`)
  if has_shortcut && self.global_key_listener_id == 0 {
    match
      self.host.add_global_listener("keydown", true, false, fn(ev) {
        match ev {
          Key(kp) => self.dispatch_global_key(kp)
          _ => false
        }
      }) {
      Ok(lid) => self.global_key_listener_id = lid
      Err(_) => ()
    }
  } else if !has_shortcut && self.global_key_listener_id > 0 {
    self.host.remove_listener(self.global_key_listener_id)
    self.global_key_listener_id = 0
  }
}

///|
fn is_pre_mutation_validation_error(e : HostError) -> Bool {
  match e {
    DuplicateSiblingKey(_)
    | UnsafeMarkup(_)
    | InvalidEventOptions(_)
    | SiblingCountExceeded(..) => true
    _ => false
  }
}

///|
fn[Model, Msg, H : Host] Runtime::rebuild_root_clean(
  self : Runtime[Model, Msg, H],
) -> Unit {
  for old_node in self.mounted_tree {
    ignore(self.host.remove_child(self.root_node, old_node.node_id))
    unmount_mounted_node(self.host, old_node, self.reconcile_ctx)
  }
  self.mounted_tree = []
  match self.host.children_of(self.root_node) {
    Ok(leftovers) =>
      for orphan in leftovers {
        ignore(self.host.remove_child(self.root_node, orphan))
        release_raw_subtree(self.host, orphan)
      }
    Err(_) => ()
  }
  self.tree_needs_rebuild = false
}

///|
fn[Model, Msg, H : Host] Runtime::schedule_continuation(
  self : Runtime[Model, Msg, H],
) -> Unit {
  if self.continuation_scheduled || !self.has_pending_work() {
    return
  }
  let run_next = fn() {
    if !self.continuation_scheduled {
      return
    }
    self.continuation_scheduled = false
    if self.has_pending_work() && !self.flushing {
      ignore(self.flush())
    }
  }
  match self.continuation_sched {
    Some(sched) => {
      self.continuation_scheduled = true
      sched(run_next)
    }
    None =>
      if microtask_supported() {
        self.continuation_scheduled = true
        queue_microtask(run_next)
      } else {
        // Headless targets without an installed async scheduler must NEVER falsely set
        // `continuation_scheduled = true` when no continuation callback was scheduled (`A11`).
        self.continuation_scheduled = false
      }
  }
}

///|
/// Runs one deterministic flush cycle: drains currently queued FIFO messages,
/// reconciles dirty view & dirty scheduled subcomponents, diffs subscriptions,
/// executes post-commit ref commands synchronously while re-entrant events remain
/// queued, and launches effect commands.
fn[Model, Msg, H : Host] Runtime::flush_once(
  self : Runtime[Model, Msg, H],
) -> Result[Int, HostError] {
  if !self.mounted || self.flushing {
    return Ok(0)
  }
  if self.msg_queue.is_empty() &&
    !self.dirty &&
    !self.scheduler.has_dirty() &&
    !self.tree_needs_rebuild {
    return Ok(0)
  }
  self.flushing = true
  // Snapshot and clear queue BEFORE running updates/commit so re-entrant events
  // enqueue strictly AFTER the active flush batch (`SWB-025`).
  let batch : Array[QueuedMsg[Msg]] = []
  for m in self.msg_queue {
    batch.push(m)
  }
  self.msg_queue.clear()
  let ref_cmds : Array[Command[Msg]] = []
  let effect_cmds : Array[EffectCmd[Msg]] = []
  for item in batch {
    let (next_model, cmds) = (self.update_fn)(self.model, item.msg)
    self.model = next_model
    let dirty_comps : Array[String] = []
    let explicit_root = Ref(false)
    partition_commands_ext(
      cmds,
      ref_cmds,
      effect_cmds,
      dirty_comps,
      explicit_root,
    )
    match item.target_component {
      Some(cid) => self.scheduler.mark_dirty(cid)
      None => ()
    }
    for cid in dirty_comps {
      self.scheduler.mark_dirty(cid)
    }
    // Component-local updates keep root clean unless root was explicitly dirtied (`F-06`)
    if explicit_root.val ||
      (item.target_component is None && dirty_comps.is_empty()) {
      self.dirty = true
    }
  }
  let mut commit_err : HostError? = None
  let mut tree_changed = false
  let mut did_root_render = false
  if self.dirty || self.tree_needs_rebuild {
    if self.tree_needs_rebuild {
      self.rebuild_root_clean()
    }
    let prev_focused = self.host.focused_node()
    let next_vnode = (self.view_fn)(self.model)
    match
      reconcile_children(
        self.host,
        self.root_node,
        self.mounted_tree,
        [next_vnode],
        self.reconcile_ctx,
      ) {
      Ok((tree, diff)) => {
        self.mounted_tree = tree
        self.last_diff = Some(diff)
        self.dirty = false
        self.flush_count += 1
        tree_changed = true
        did_root_render = true
        // Preserve focus across non-replacing updates when no explicit Focus/Blur overrides (`SWB-007`)
        if !has_explicit_focus_cmd(ref_cmds) {
          match prev_focused {
            Some(f) =>
              if self.host.is_connected(f) && self.host.focused_node() != Some(f) {
                ignore(self.host.focus(f))
              }
            None => ()
          }
        }
      }
      Err(e) => {
        self.last_error = Some(e)
        self.dirty = false
        if !is_pre_mutation_validation_error(e) {
          // Mark root subtree for clean rebuild before accepting the next update (`F-14`)
          self.tree_needs_rebuild = true
        }
        commit_err = Some(e)
      }
    }
  }
  if self.scheduler.has_dirty() {
    let rendered = self.scheduler.flush_dirty()
    if rendered > 0 {
      tree_changed = true
      if !did_root_render {
        self.flush_count += 1
      }
    }
  }
  if tree_changed {
    self.sync_delegated_listeners()
  }
  self.reconcile_subscriptions()
  // Execute post-commit ref commands synchronously in the same flush while `flushing == true`
  self.run_ref_commands(ref_cmds)
  self.flushing = false
  self.launch_effects(effect_cmds)
  match commit_err {
    Some(e) => Err(e)
    None => Ok(batch.length())
  }
}

///|
/// Flushes queued messages and dirty views/subcomponents.
/// In `auto_flush` mode:
/// - When an async scheduler (`set_continuation_scheduler(Some(_))`) or JS `queue_microtask`
///   is available, loops up to a bounded synchronous depth (64 rounds per turn) and schedules
///   a real continuation callback (`continuation_scheduled = true`) whenever pending work
///   remains, so work is never stranded across turns (`A11`, `F-06`).
/// - On headless targets (`native`/`wasm-gc`) with default auto-flush (no async scheduler
///   installed), drains all queued/re-entrant work synchronously to quiescence with
///   `continuation_scheduled = false`, ensuring finite chains of any length (including
///   1,100+ messages) are never silently stranded without a continuation (`A11`, `F-06`).
/// - On every error path, guarantees `self.flushing = false` and schedules a continuation if
///   an async scheduler is active and re-entrant pending work remains (`F-14`).
pub fn[Model, Msg, H : Host] Runtime::flush(
  self : Runtime[Model, Msg, H],
) -> Result[Int, HostError] {
  if !self.mounted || self.flushing {
    return Ok(0)
  }
  let mut total = match self.flush_once() {
    Ok(n) => n
    Err(e) => {
      self.flushing = false
      if self.auto_flush && self.has_pending_work() {
        self.schedule_continuation()
      }
      return Err(e)
    }
  }
  if self.auto_flush {
    let mut rounds = 1
    while self.has_pending_work() {
      let has_async_sched = self.continuation_sched is Some(_) ||
        microtask_supported()
      if has_async_sched && rounds >= 64 {
        self.schedule_continuation()
        return Ok(total)
      }
      match self.flush_once() {
        Ok(n) => {
          total += n
          rounds += 1
        }
        Err(e) => {
          self.flushing = false
          if self.has_pending_work() {
            self.schedule_continuation()
          }
          return Err(e)
        }
      }
    }
    self.continuation_scheduled = false
  }
  Ok(total)
}

///|
/// Explicitly drains any scheduled continuations on headless targets without an event loop
/// (`native`/`wasm-gc`), up to `max_continuations` bursts of 64 rounds (`A11`).
pub fn[Model, Msg, H : Host] Runtime::drain_continuations(
  self : Runtime[Model, Msg, H],
  max_continuations~ : Int = 64,
) -> Result[Int, HostError] {
  let mut total = 0
  let mut bursts = 0
  while bursts < max_continuations && self.has_pending_work() {
    self.continuation_scheduled = false
    match self.flush() {
      Ok(n) => {
        total += n
        bursts += 1
      }
      Err(e) => return Err(e)
    }
  }
  Ok(total)
}

///|
/// Applies a reconstructed time-travel model onto the view with all commands and
/// side effects strictly suppressed (`SWB-017`, `SWB-027`).
fn[Model, Msg, H : Host] Runtime::apply_time_travel_model(
  self : Runtime[Model, Msg, H],
  reconstructed : Model,
) -> Result[Unit, HostError] {
  if !self.mounted {
    return Ok(())
  }
  self.flushing = true
  if self.tree_needs_rebuild {
    self.rebuild_root_clean()
  }
  let next_vnode = (self.view_fn)(reconstructed)
  let res = match
    reconcile_children(
      self.host,
      self.root_node,
      self.mounted_tree,
      [next_vnode],
      self.reconcile_ctx,
    ) {
    Ok((tree, diff)) => {
      self.msg_queue.clear()
      self.continuation_scheduled = false
      self.model = reconstructed
      self.mounted_tree = tree
      self.last_diff = Some(diff)
      self.dirty = false
      self.flush_count += 1
      self.sync_delegated_listeners()
      Ok(())
    }
    Err(e) => {
      self.last_error = Some(e)
      self.dirty = false
      if !is_pre_mutation_validation_error(e) {
        // Immediately restore the live DOM from the still-committed `self.model` so
        // partial mid-mutation writes from a failed seek never remain visible (`F-04`).
        self.rebuild_root_clean()
        let prev_vnode = (self.view_fn)(self.model)
        match
          reconcile_children(
            self.host,
            self.root_node,
            self.mounted_tree,
            [prev_vnode],
            self.reconcile_ctx,
          ) {
          Ok((restored_tree, _)) => {
            self.mounted_tree = restored_tree
            self.tree_needs_rebuild = false
            self.sync_delegated_listeners()
          }
          Err(_) => self.tree_needs_rebuild = true
        }
      }
      Err(e)
    }
  }
  self.flushing = false
  res
}

///|
/// Repeatedly flushes until no queued messages or dirty state remain, bounded by `max_steps` (`SWB-024`).
pub fn[Model, Msg, H : Host] Runtime::settle(
  self : Runtime[Model, Msg, H],
  max_steps : Int,
) -> Result[Int, HostError] {
  let limit = if max_steps < 0 { 0 } else { max_steps }
  let mut total_processed = 0
  let mut steps = 0
  while steps < limit &&
    self.mounted &&
    (!self.msg_queue.is_empty() || self.dirty || self.scheduler.has_dirty()) {
    match self.flush_once() {
      Ok(n) => {
        total_processed += n
        steps += 1
      }
      Err(e) => return Err(e)
    }
  }
  Ok(total_processed)
}

///|
/// Unmounts the runtime cleanly: removes all delegated capture and global shortcut listeners,
/// cancels every active `Latest`, `Queue`, and `Concurrent` command, discards all future
/// completions, disposes every active subscription once, releases all `modal_hold` tokens,
/// clears IME composition state, and releases mounted nodes and subcomponents (`SWB-024`).
pub fn[Model, Msg, H : Host] Runtime::unmount(
  self : Runtime[Model, Msg, H],
) -> Unit {
  if !self.mounted {
    return
  }
  self.mounted = false
  self.msg_queue.clear()
  // Remove all delegated capture listeners and global keyboard shortcut listener
  for _, pair in self.delegated_listeners {
    self.host.remove_listener(pair.0)
  }
  self.delegated_listeners.clear()
  if self.global_key_listener_id > 0 {
    self.host.remove_listener(self.global_key_listener_id)
    self.global_key_listener_id = 0
  }
  // Unmount all registered subcomponents
  for id, sub in self.subcomponents {
    self.scheduler.unmount(id)
    for child in sub.tree {
      ignore(self.host.remove_child(sub.parent_node, child.node_id))
      unmount_mounted_node(self.host, child, self.reconcile_ctx)
    }
    sub.tree.clear()
  }
  self.subcomponents.clear()
  // Unmount all Latest gates and abort in-flight handles
  for _, gate in self.latest_gates {
    gate.unmount()
  }
  for _, h in self.latest_aborts {
    h.abort()
  }
  self.latest_aborts.clear()
  // Abort all Queue lanes and drop pending runners
  for _, lane in self.queue_lanes {
    lane.running = false
    lane.pending.clear()
    match lane.active_abort {
      Some(h) => {
        lane.active_abort = None
        h.abort()
      }
      None => ()
    }
  }
  self.queue_lanes.clear()
  // Abort all Concurrent commands
  for _, h in self.concurrent_aborts {
    h.abort()
  }
  self.concurrent_aborts.clear()
  // Tear down all active subscriptions exactly once
  for k in self.active_sub_order {
    match self.active_subs.get(k) {
      Some(active) => {
        self.sub_lifecycle_log.push("stop:" + k)
        (active.teardown)()
      }
      None => ()
    }
  }
  self.active_subs.clear()
  self.active_sub_order.clear()
  self.modals.clear_all_holds()
  // Unmount and release all mounted DOM nodes (clearing composing slots and refs)
  for child in self.mounted_tree {
    ignore(self.host.remove_child(self.root_node, child.node_id))
    unmount_mounted_node(self.host, child, self.reconcile_ctx)
  }
  self.mounted_tree.clear()
}

///|
struct ComponentEntry {
  id : String
  depth : Int
  mut alive : Bool
  mut dirty : Bool
  render : () -> Unit
}

///|
/// Component-bounded dirty flush scheduler enforcing parent-before-child flush order
/// and skipping clean siblings (`SWB-005`).
pub struct ComponentScheduler {
  entries : Array[ComponentEntry]
  render_log : Array[String]
}

///|
pub fn ComponentScheduler::new() -> ComponentScheduler {
  { entries: [], render_log: [] }
}

///|
pub fn ComponentScheduler::register(
  self : ComponentScheduler,
  id : String,
  depth : Int,
  render : () -> Unit,
) -> Unit {
  self.entries.push({ id, depth, alive: true, dirty: false, render })
}

///|
pub fn ComponentScheduler::mark_dirty(
  self : ComponentScheduler,
  id : String,
) -> Unit {
  for e in self.entries {
    if e.alive && e.id == id {
      e.dirty = true
      return
    }
  }
}

///|
pub fn ComponentScheduler::unmount(
  self : ComponentScheduler,
  id : String,
) -> Unit {
  for e in self.entries {
    if e.id == id {
      e.alive = false
      e.dirty = false
    }
  }
}

///|
pub fn ComponentScheduler::render_log(
  self : ComponentScheduler,
) -> Array[String] {
  self.render_log
}

///|
pub fn ComponentScheduler::has_dirty(self : ComponentScheduler) -> Bool {
  for e in self.entries {
    if e.alive && e.dirty {
      return true
    }
  }
  false
}

///|
/// Flushes only dirty alive components strictly in ascending `depth` (parent-before-child) order.
pub fn ComponentScheduler::flush_dirty(self : ComponentScheduler) -> Int {
  let mut count = 0
  while true {
    let mut best_idx = -1
    let mut best_depth = 0
    for i = 0; i < self.entries.length(); i = i + 1 {
      let e = self.entries[i]
      if e.alive && e.dirty {
        if best_idx < 0 || e.depth < best_depth {
          best_idx = i
          best_depth = e.depth
        }
      }
    }
    if best_idx < 0 {
      break
    }
    let e = self.entries[best_idx]
    e.dirty = false
    self.render_log.push(e.id)
    (e.render)()
    count += 1
  }
  count
}
