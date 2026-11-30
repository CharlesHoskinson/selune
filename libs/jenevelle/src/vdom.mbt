///|
/// Data-driven generic `VNode[Msg]`, keyed reconciliation preserving `NodeId` handles,
/// atomic duplicate-key and safety pre-validation, and IME-safe controlled input
/// reconciliation (`SWB-005`, `SWB-007`, `SWB-008`, `SWB-009`, `SWB-023`, `SWB-025`).

///|
/// Typed DOM property distinct from HTML attributes (`value`, `checked`, `disabled`, `open`).
#derive(Eq, Debug)
pub(all) enum DomProp {
  StrProp(String, String)
  BoolProp(String, Bool)
}

///|
/// Structured declarative event handler attached to a `VNode[Msg]` (`SWB-008`, `SWB-025`).
pub(all) struct EventHandler[Msg] {
  event_name : String
  options : EventOptions
  decode : (NormalizedEvent) -> Msg?
}

///|
/// Generic virtual DOM tree node (`SWB-004`, `SWB-005`, `SWB-023`).
pub(all) enum VNode[Msg] {
  Text(String)
  Element(
    tag~ : String,
    key~ : String?,
    attrs~ : Array[(String, String)],
    props~ : Array[DomProp],
    handlers~ : Array[EventHandler[Msg]],
    ref_id~ : String?,
    children~ : Array[VNode[Msg]],
  )
  Fragment(Array[VNode[Msg]])
}

///|
pub fn[Msg] vtext(text : String) -> VNode[Msg] {
  Text(text)
}

///|
pub fn[Msg] vel(
  tag : String,
  key~ : String? = None,
  attrs~ : Array[(String, String)] = [],
  props~ : Array[DomProp] = [],
  handlers~ : Array[EventHandler[Msg]] = [],
  ref_id~ : String? = None,
  children~ : Array[VNode[Msg]] = [],
) -> VNode[Msg] {
  Element(tag~, key~, attrs~, props~, handlers~, ref_id~, children~)
}

///|
pub fn[Msg] vfrag(children : Array[VNode[Msg]]) -> VNode[Msg] {
  Fragment(children)
}

///|
pub fn[Msg] on_event(
  event_name : String,
  decode : (NormalizedEvent) -> Msg?,
  prevent_default~ : Bool = false,
  passive~ : Bool = false,
) -> EventHandler[Msg] {
  { event_name, options: { prevent_default, passive }, decode }
}

///|
/// Live mounted DOM mirror node tracked by the reconciler and TEA runtime.
pub struct MountedNode[Msg] {
  node_id : NodeId
  is_text : Bool
  tag : String
  key : String?
  mut text : String
  mut attrs : Array[(String, String)]
  mut props : Array[DomProp]
  mut handlers : Array[EventHandler[Msg]]
  listener_ids : Array[Int]
  mut ref_id : String?
  mut children : Array[MountedNode[Msg]]
}

///|
/// Shared reconciliation state across a commit pass: ref registry, active IME
/// composition slots, capture delegation mode, and event dispatch bridge.
pub struct ReconcileContext[Msg] {
  refs : Map[String, NodeId]
  composing_slots : Map[Int, Bool]
  delegated_capture : Bool
  on_dispatch : (EventHandler[Msg], NormalizedEvent) -> Bool
  on_composition_end : (NodeId) -> Unit
}

///|
pub fn[Msg] ReconcileContext::new(
  on_dispatch : (EventHandler[Msg], NormalizedEvent) -> Bool,
  on_composition_end~ : (NodeId) -> Unit = fn(_) { () },
  delegated_capture~ : Bool = false,
) -> ReconcileContext[Msg] {
  {
    refs: Map([]),
    composing_slots: Map([]),
    delegated_capture,
    on_dispatch,
    on_composition_end,
  }
}

///|
pub fn[Msg] ReconcileContext::noop() -> ReconcileContext[Msg] {
  {
    refs: Map([]),
    composing_slots: Map([]),
    delegated_capture: false,
    on_dispatch: fn(h, ev) {
      let has_msg = match (h.decode)(ev) {
        Some(_) => true
        None => false
      }
      decide_event_dispatch(has_msg, h.options).prevent_default
    },
    on_composition_end: fn(_) { () },
  }
}

///|
fn[Msg] has_fragment(nodes : Array[VNode[Msg]]) -> Bool {
  for n in nodes {
    match n {
      Fragment(_) => return true
      _ => ()
    }
  }
  false
}

///|
/// Recursively flattens `VNode::Fragment` containers into a flat sibling list.
pub fn[Msg] flatten_vnodes(nodes : Array[VNode[Msg]]) -> Array[VNode[Msg]] {
  if !has_fragment(nodes) {
    return nodes
  }
  let out : Array[VNode[Msg]] = []
  for n in nodes {
    flatten_into(n, out)
  }
  out
}

///|
fn[Msg] flatten_into(node : VNode[Msg], out : Array[VNode[Msg]]) -> Unit {
  match node {
    Fragment(children) =>
      for c in children {
        flatten_into(c, out)
      }
    _ => out.push(node)
  }
}

///|
/// Validates an entire sibling list and all nested subtrees BEFORE any `Host` mutation:
/// rejects duplicate sibling keys (`DuplicateSiblingKey`), invalid tags/attributes/URLs,
/// raw-text `<script>`/`<style>`, void-element children, and unsafe DOM properties (`SWB-021`, `SWB-023`).
pub fn[Msg] validate_vnode_list(
  nodes : Array[VNode[Msg]],
) -> Result[Unit, HostError] {
  let flat = if has_fragment(nodes) { flatten_vnodes(nodes) } else { nodes }
  let nlen = flat.length()
  if nlen == 0 {
    return Ok(())
  }
  if nlen > 100000 {
    return Err(SiblingCountExceeded(count=nlen, max=100000))
  }
  let mut seen_keys : Map[String, Bool]? = None
  for n in flat {
    match n {
      Text(_) => ()
      Fragment(_) => ()
      Element(tag~, key~, attrs~, props~, handlers~, children~, ..) => {
        if nlen > 1 {
          match key {
            Some(k) => {
              let m = match seen_keys {
                Some(existing) => existing
                None => {
                  let fresh : Map[String, Bool] = Map([])
                  seen_keys = Some(fresh)
                  fresh
                }
              }
              if m.contains(k) {
                return Err(DuplicateSiblingKey(k))
              }
              m[k] = true
            }
            None => ()
          }
        }
        match validate_tag_name(tag) {
          Ok(_) => ()
          Err(e) => return Err(UnsafeMarkup(e))
        }
        if !handlers.is_empty() {
          for h in handlers {
            match validate_event_options(h.options) {
              Ok(_) => ()
              Err(msg) => return Err(InvalidEventOptions(msg))
            }
          }
        }
        let flat_children = if has_fragment(children) {
          flatten_vnodes(children)
        } else {
          children
        }
        if !flat_children.is_empty() && is_void_element(tag) {
          return Err(UnsafeMarkup(VoidElementCannotHaveChildren(tag)))
        }
        for kv in attrs {
          match validate_attr_for_valid_tag(tag, kv.0, kv.1) {
            Ok(_) => ()
            Err(e) => return Err(UnsafeMarkup(e))
          }
        }
        if !props.is_empty() {
          for p in props {
            match p {
              StrProp(name, val) =>
                match validate_dom_prop_str(tag, name, val) {
                  Ok(_) => ()
                  Err(e) => return Err(e)
                }
              BoolProp(name, _) =>
                match validate_dom_prop_bool(tag, name) {
                  Ok(_) => ()
                  Err(e) => return Err(e)
                }
            }
          }
        }
        let clen = flat_children.length()
        if clen == 1 {
          match flat_children[0] {
            Text(_) => ()
            _ =>
              match validate_vnode_list(flat_children) {
                Ok(_) => ()
                Err(e) => return Err(e)
              }
          }
        } else if clen > 1 {
          match validate_vnode_list(flat_children) {
            Ok(_) => ()
            Err(e) => return Err(e)
          }
        }
      }
    }
  }
  Ok(())
}

///|
fn find_input_type(
  attrs : Array[(String, String)],
  props : Array[DomProp],
) -> String {
  for p in props {
    match p {
      StrProp(name, val) =>
        if eq_ascii_ci(name, "type") {
          return val
        }
      _ => ()
    }
  }
  for kv in attrs {
    if eq_ascii_ci(kv.0, "type") {
      return kv.1
    }
  }
  ""
}

///|
fn is_controlled_text_control(tag : String, props : Array[DomProp]) -> Bool {
  if props.is_empty() {
    return false
  }
  if !eq_ascii_ci(tag, "input") && !eq_ascii_ci(tag, "textarea") {
    return false
  }
  for p in props {
    match p {
      StrProp(name, _) => if name == "value" { return true }
      _ => ()
    }
  }
  false
}

///|
/// Reconciles DOM properties (`value`, `checked`, `disabled`, `open`, etc.) with
/// full `SWB-009` semantics: IME deferral, matching-value write skip, UTF-16
/// surrogate-safe caret clamping preserving selection direction, and selection-API
/// bypass for unsupported input types (`email`, `number`, checkboxes, etc.).
pub fn[H : Host, Msg] reconcile_dom_props(
  host : H,
  node_id : NodeId,
  tag : String,
  attrs : Array[(String, String)],
  props : Array[DomProp],
  ctx : ReconcileContext[Msg],
) -> Result[Unit, HostError] {
  if props.is_empty() {
    return Ok(())
  }
  let lower_tag = ascii_lower_string(tag)
  let input_type = find_input_type(attrs, props)
  let composing = match ctx.composing_slots.get(node_id.slot()) {
    Some(b) => b
    None => false
  }
  for p in props {
    match p {
      StrProp(prop, next_val) =>
        if prop == "value" &&
          (lower_tag == "input" ||
          lower_tag == "textarea" ||
          lower_tag == "select") {
          let cur_val = match host.get_property_str(node_id, "value") {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          if lower_tag == "select" {
            if cur_val != next_val {
              match host.set_property_str(node_id, "value", next_val) {
                Ok(_) => ()
                Err(e) => return Err(e)
              }
            }
          } else {
            // Matching-value write skip when not composing
            if !composing && cur_val == next_val {
              continue
            }
            let sel_supported = supports_selection(tag, input_type)
            let mut sel_s = -1
            let mut sel_e = -1
            let mut sel_dir = "forward"
            if sel_supported {
              match host.get_selection(node_id) {
                Ok((s, e, d)) => {
                  sel_s = s
                  sel_e = e
                  sel_dir = d
                }
                Err(_) => ()
              }
            }
            let (anchor, focus_pt) = if sel_s >= 0 && sel_e >= 0 {
              let lo = if sel_s < sel_e { sel_s } else { sel_e }
              let hi = if sel_s > sel_e { sel_s } else { sel_e }
              if sel_dir == "backward" {
                (hi, lo)
              } else {
                (lo, hi)
              }
            } else {
              (0, 0)
            }
            let caret = reconcile_controlled_input(
              composing,
              next_val,
              anchor,
              focus_pt,
            )
            if caret.write_dom {
              match host.set_property_str(node_id, "value", next_val) {
                Ok(_) => ()
                Err(e) => return Err(e)
              }
              if sel_supported && sel_s >= 0 && sel_e >= 0 {
                let raw_lo = if caret.selection_start < caret.selection_end {
                  caret.selection_start
                } else {
                  caret.selection_end
                }
                let raw_hi = if caret.selection_start > caret.selection_end {
                  caret.selection_start
                } else {
                  caret.selection_end
                }
                let safe_lo = adjust_utf16_surrogate_boundary(next_val, raw_lo)
                let safe_hi = adjust_utf16_surrogate_boundary(next_val, raw_hi)
                // Preserve the sampled selection direction independently of endpoint clamping
                // so collapsed or clamped backward selections stay `"backward"` (`A10`).
                let next_dir = normalize_selection_direction(sel_dir)
                match host.set_selection(node_id, safe_lo, safe_hi, next_dir) {
                  Ok(_) => ()
                  Err(e) => return Err(e)
                }
              }
            }
          }
        } else {
          let cur = match host.get_property_str(node_id, prop) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          if cur != next_val {
            match host.set_property_str(node_id, prop, next_val) {
              Ok(_) => ()
              Err(e) => return Err(e)
            }
          }
        }
      BoolProp(prop, next_val) => {
        let cur = match host.get_property_bool(node_id, prop) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if cur != next_val {
          match host.set_property_bool(node_id, prop, next_val) {
            Ok(_) => ()
            Err(e) => return Err(e)
          }
        }
      }
    }
  }
  Ok(())
}

///|
fn[H : Host, Msg] clear_node_listeners(
  host : H,
  mounted : MountedNode[Msg],
) -> Unit {
  for lid in mounted.listener_ids {
    host.remove_listener(lid)
  }
  mounted.listener_ids.clear()
}

///|
fn[H : Host, Msg] attach_node_listeners(
  host : H,
  mounted : MountedNode[Msg],
  ctx : ReconcileContext[Msg],
) -> Result[Unit, HostError] {
  // When capture-phase delegation is active on the mounted Runtime, document/root
  // capture listeners dispatch all handlers and IME lifecycle events in deterministic
  // target-to-ancestor order without attaching per-element bubble listeners (`SWB-008`, `SWB-025`).
  if ctx.delegated_capture {
    return Ok(())
  }
  for h in mounted.handlers {
    let handler = h
    let lid = match
      host.add_listener(
        mounted.node_id,
        handler.event_name,
        false,
        handler.options.passive,
        fn(ev) { (ctx.on_dispatch)(handler, ev) },
      ) {
      Ok(id) => id
      Err(e) => return Err(e)
    }
    mounted.listener_ids.push(lid)
  }
  // Automatically track IME composition lifecycle on controlled text inputs/textareas (`SWB-009`)
  if is_controlled_text_control(mounted.tag, mounted.props) {
    let nid = mounted.node_id
    let slot_idx = nid.slot()
    let l_start = match
      host.add_listener(nid, "compositionstart", true, true, fn(_) {
        ctx.composing_slots[slot_idx] = true
        false
      }) {
      Ok(id) => id
      Err(e) => return Err(e)
    }
    let l_end = match
      host.add_listener(nid, "compositionend", true, true, fn(_) {
        ctx.composing_slots.remove(slot_idx)
        (ctx.on_composition_end)(nid)
        false
      }) {
      Ok(id) => id
      Err(e) => return Err(e)
    }
    let l_blur = match
      host.add_listener(nid, "blur", true, true, fn(_) {
        if ctx.composing_slots.contains(slot_idx) {
          ctx.composing_slots.remove(slot_idx)
          (ctx.on_composition_end)(nid)
        }
        false
      }) {
      Ok(id) => id
      Err(e) => return Err(e)
    }
    mounted.listener_ids.push(l_start)
    mounted.listener_ids.push(l_end)
    mounted.listener_ids.push(l_blur)
  }
  Ok(())
}

///|
fn[Msg] register_ref_if_present(
  mounted : MountedNode[Msg],
  ctx : ReconcileContext[Msg],
) -> Unit {
  match mounted.ref_id {
    Some(r) => ctx.refs[r] = mounted.node_id
    None => ()
  }
}

///|
/// Unmounts and releases a `MountedNode` subtree, cleaning up listeners, refs, and
/// active IME composition state (`SWB-009`, `SWB-023`).
pub fn[H : Host, Msg] unmount_mounted_node(
  host : H,
  mounted : MountedNode[Msg],
  ctx : ReconcileContext[Msg],
) -> Unit {
  for c in mounted.children {
    unmount_mounted_node(host, c, ctx)
  }
  mounted.children.clear()
  clear_node_listeners(host, mounted)
  ctx.composing_slots.remove(mounted.node_id.slot())
  match mounted.ref_id {
    Some(r) =>
      match ctx.refs.get(r) {
        Some(cur) => if cur == mounted.node_id { ctx.refs.remove(r) }
        None => ()
      }
    None => ()
  }
  ignore(host.release_node(mounted.node_id))
}

///|
/// Mounts a single pre-validated concrete `VNode[Msg]` (non-Fragment) into `host`.
fn[H : Host, Msg] mount_concrete_vnode(
  host : H,
  vnode : VNode[Msg],
  ctx : ReconcileContext[Msg],
) -> Result[MountedNode[Msg], HostError] {
  match vnode {
    Text(s) => {
      let nid = host.create_text(s)
      Ok({
        node_id: nid,
        is_text: true,
        tag: "#text",
        key: None,
        text: s,
        attrs: [],
        props: [],
        handlers: [],
        listener_ids: [],
        ref_id: None,
        children: [],
      })
    }
    Element(tag~, key~, attrs~, props~, handlers~, ref_id~, children~) => {
      let nid = match host.create_element(tag) {
        Ok(id) => id
        Err(e) => return Err(e)
      }
      for kv in attrs {
        match host.set_attr(nid, kv.0, kv.1) {
          Ok(_) => ()
          Err(e) => {
            ignore(host.release_node(nid))
            return Err(e)
          }
        }
      }
      let is_select = !props.is_empty() && eq_ascii_ci(tag, "select")
      if !is_select && !props.is_empty() {
        match reconcile_dom_props(host, nid, tag, attrs, props, ctx) {
          Ok(_) => ()
          Err(e) => {
            ignore(host.release_node(nid))
            return Err(e)
          }
        }
      }
      let flat_children = if has_fragment(children) {
        flatten_vnodes(children)
      } else {
        children
      }
      let mounted_children : Array[MountedNode[Msg]] = []
      for c in flat_children {
        let mc = match mount_concrete_vnode(host, c, ctx) {
          Ok(m) => m
          Err(e) => {
            for prev_mc in mounted_children {
              unmount_mounted_node(host, prev_mc, ctx)
            }
            ignore(host.release_node(nid))
            return Err(e)
          }
        }
        match host.append_child(nid, mc.node_id) {
          Ok(_) => mounted_children.push(mc)
          Err(e) => {
            unmount_mounted_node(host, mc, ctx)
            for prev_mc in mounted_children {
              unmount_mounted_node(host, prev_mc, ctx)
            }
            ignore(host.release_node(nid))
            return Err(e)
          }
        }
      }
      // Apply controlled <select> properties AFTER its <option> children exist in the DOM (`SWB-009`)
      if is_select {
        match reconcile_dom_props(host, nid, tag, attrs, props, ctx) {
          Ok(_) => ()
          Err(e) => {
            for prev_mc in mounted_children {
              unmount_mounted_node(host, prev_mc, ctx)
            }
            ignore(host.release_node(nid))
            return Err(e)
          }
        }
      }
      let m : MountedNode[Msg] = {
        node_id: nid,
        is_text: false,
        tag,
        key,
        text: "",
        attrs,
        props,
        handlers,
        listener_ids: [],
        ref_id,
        children: mounted_children,
      }
      if !handlers.is_empty() || !props.is_empty() {
        match attach_node_listeners(host, m, ctx) {
          Ok(_) => ()
          Err(e) => {
            unmount_mounted_node(host, m, ctx)
            return Err(e)
          }
        }
      }
      register_ref_if_present(m, ctx)
      Ok(m)
    }
    Fragment(_) => Err(InvalidHandle)
  }
}

///|
fn attr_lookup(attrs : Array[(String, String)], name : String) -> String? {
  for kv in attrs {
    if kv.0 == name {
      return Some(kv.1)
    }
  }
  None
}

///|
fn attrs_exact_equal(
  a : Array[(String, String)],
  b : Array[(String, String)],
) -> Bool {
  let n = a.length()
  if n != b.length() {
    return false
  }
  for i = 0; i < n; i = i + 1 {
    let ka = a[i]
    let kb = b[i]
    if ka.0 != kb.0 || ka.1 != kb.1 {
      return false
    }
  }
  true
}

///|
fn[H : Host, Msg] patch_mounted_node(
  host : H,
  prev : MountedNode[Msg],
  next : VNode[Msg],
  ctx : ReconcileContext[Msg],
) -> Result[Unit, HostError] {
  match next {
    Text(s) => {
      if prev.text != s {
        match host.set_text(prev.node_id, s) {
          Ok(_) => prev.text = s
          Err(e) => return Err(e)
        }
      }
      Ok(())
    }
    Element(tag~, attrs~, props~, handlers~, ref_id~, children~, ..) => {
      // Fast-path identical positional attributes (zero lookups, zero host writes)
      if !attrs_exact_equal(prev.attrs, attrs) {
        // Remove attributes no longer present
        for old_kv in prev.attrs {
          match attr_lookup(attrs, old_kv.0) {
            None =>
              match host.remove_attr(prev.node_id, old_kv.0) {
                Ok(_) => ()
                Err(e) => return Err(e)
              }
            Some(_) => ()
          }
        }
        // Set new or changed attributes
        for kv in attrs {
          let unchanged = match attr_lookup(prev.attrs, kv.0) {
            Some(old_v) => old_v == kv.1
            None => false
          }
          if !unchanged {
            match host.set_attr(prev.node_id, kv.0, kv.1) {
              Ok(_) => ()
              Err(e) => return Err(e)
            }
          }
        }
        prev.attrs = attrs
      }
      let has_props = !props.is_empty()
      let is_select = has_props && eq_ascii_ci(tag, "select")
      // Reconcile DOM properties before children for non-select controls
      if has_props && !is_select {
        match reconcile_dom_props(host, prev.node_id, tag, attrs, props, ctx) {
          Ok(_) => prev.props = props
          Err(e) => return Err(e)
        }
      } else if !has_props && !prev.props.is_empty() {
        prev.props = props
      }
      // Update ref registry
      if prev.ref_id != ref_id {
        match prev.ref_id {
          Some(old_r) =>
            match ctx.refs.get(old_r) {
              Some(cur) => if cur == prev.node_id { ctx.refs.remove(old_r) }
              None => ()
            }
          None => ()
        }
        prev.ref_id = ref_id
      }
      if prev.ref_id is Some(_) {
        register_ref_if_present(prev, ctx)
      }
      // Rebind event listeners cleanly (skip when neither old nor new need listeners)
      if !prev.listener_ids.is_empty() {
        clear_node_listeners(host, prev)
      }
      prev.handlers = handlers
      if !handlers.is_empty() || has_props {
        match attach_node_listeners(host, prev, ctx) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
      }
      // Ultra-common fast paths for leaf / single-text-child elements
      if prev.children.is_empty() && children.is_empty() {
        ()
      } else if prev.children.length() == 1 &&
        children.length() == 1 &&
        prev.children[0].is_text {
        match children[0] {
          Text(next_text) =>
            if prev.children[0].text != next_text {
              match host.set_text(prev.children[0].node_id, next_text) {
                Ok(_) => prev.children[0].text = next_text
                Err(e) => return Err(e)
              }
            }
          _ => {
            let (next_children, _) = match
              reconcile_children_internal(
                host,
                prev.node_id,
                prev.children,
                children,
                ctx,
              ) {
              Ok(res) => res
              Err(e) => return Err(e)
            }
            prev.children = next_children
          }
        }
      } else {
        // Reconcile children recursively
        let (next_children, _) = match
          reconcile_children_internal(
            host,
            prev.node_id,
            prev.children,
            children,
            ctx,
          ) {
          Ok(res) => res
          Err(e) => return Err(e)
        }
        prev.children = next_children
      }
      // Apply controlled <select> value AFTER <option> children have been reconciled (`SWB-009`)
      if is_select {
        match reconcile_dom_props(host, prev.node_id, tag, attrs, props, ctx) {
          Ok(_) => prev.props = props
          Err(e) => return Err(e)
        }
      }
      Ok(())
    }
    Fragment(_) => Err(InvalidHandle)
  }
}

///|
fn[Msg] vnode_key_of(v : VNode[Msg]) -> String? {
  match v {
    Element(key~, ..) => key
    _ => None
  }
}

///|
fn[Msg] is_compatible_node(prev : MountedNode[Msg], next : VNode[Msg]) -> Bool {
  match next {
    Text(_) => prev.is_text
    Element(tag~, ..) => !prev.is_text && prev.tag == tag
    Fragment(_) => false
  }
}

///|
/// Reconciles `parent_id`'s children from `prev_children` to `next_raw` (`SWB-005`, `SWB-023`).
/// - Rejects duplicate sibling keys and invalid markup BEFORE mutating `host`.
/// - Retains exact `NodeId` handles for surviving compatible-tag keyed children,
///   reordering them via `insert_before` with minimal DOM moves.
/// - Drives count conservation through `@proofs.keyed_diff_conserved`.
pub fn[H : Host, Msg] reconcile_children(
  host : H,
  parent_id : NodeId,
  prev_children : Array[MountedNode[Msg]],
  next_raw : Array[VNode[Msg]],
  ctx : ReconcileContext[Msg],
) -> Result[(Array[MountedNode[Msg]], KeyedDiffSummary), HostError] {
  match validate_vnode_list(next_raw) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  reconcile_children_internal(host, parent_id, prev_children, next_raw, ctx)
}

///|
/// Computes the Longest Increasing Subsequence (LIS) mask over non-negative entries
/// of `src_idx` in O(K log K) time (patience sorting + predecessor backtracking).
/// Surviving children whose `in_lis[j] == true` stay anchored in the DOM with zero moves.
fn compute_lis_mask(src_idx : Array[Int]) -> Array[Bool] {
  let n = src_idx.length()
  let in_lis : Array[Bool] = Array::make(n, false)
  let tails : Array[Int] = []
  let pred : Array[Int] = Array::make(n, -1)
  for j = 0; j < n; j = j + 1 {
    let val = src_idx[j]
    if val < 0 {
      continue
    }
    let mut lo = 0
    let mut hi = tails.length()
    while lo < hi {
      let mid = (lo + hi) >> 1
      if src_idx[tails[mid]] < val {
        lo = mid + 1
      } else {
        hi = mid
      }
    }
    if lo > 0 {
      pred[j] = tails[lo - 1]
    }
    if lo == tails.length() {
      tails.push(j)
    } else {
      tails[lo] = j
    }
  }
  let tlen = tails.length()
  if tlen > 0 {
    let mut cur = tails[tlen - 1]
    while cur >= 0 {
      in_lis[cur] = true
      cur = pred[cur]
    }
  }
  in_lis
}

///|
fn[H : Host, Msg] cleanup_unmounted_new_children(
  host : H,
  next_mounted : Array[MountedNode[Msg]],
  src_idx : Array[Int],
  ctx : ReconcileContext[Msg],
) -> Unit {
  for k = 0; k < next_mounted.length(); k = k + 1 {
    if src_idx[k] < 0 {
      unmount_mounted_node(host, next_mounted[k], ctx)
    }
  }
}

///|
fn[H : Host, Msg] rollback_reconcile_children(
  host : H,
  parent_id : NodeId,
  prev_children : Array[MountedNode[Msg]],
  next_mounted : Array[MountedNode[Msg]],
  src_idx : Array[Int],
  ctx : ReconcileContext[Msg],
) -> Unit {
  // 1. Detach & unmount every newly created child so zero untracked nodes leak
  for k = 0; k < next_mounted.length(); k = k + 1 {
    if src_idx[k] < 0 {
      ignore(host.remove_child(parent_id, next_mounted[k].node_id))
      unmount_mounted_node(host, next_mounted[k], ctx)
    }
  }
  // 2. Restore original prev_children order (all prev_children remain live & unreleased!)
  let mut pi = prev_children.length() - 1
  while pi >= 0 {
    let anchor : NodeId? = if pi + 1 < prev_children.length() {
      Some(prev_children[pi + 1].node_id)
    } else {
      None
    }
    ignore(host.insert_before(parent_id, prev_children[pi].node_id, anchor))
    pi -= 1
  }
}

///|
fn[H : Host, Msg] reconcile_children_internal(
  host : H,
  parent_id : NodeId,
  prev_children : Array[MountedNode[Msg]],
  next_raw : Array[VNode[Msg]],
  ctx : ReconcileContext[Msg],
) -> Result[(Array[MountedNode[Msg]], KeyedDiffSummary), HostError] {
  let next_flat = if has_fragment(next_raw) {
    flatten_vnodes(next_raw)
  } else {
    next_raw
  }
  let prev_len = prev_children.length()
  let next_len = next_flat.length()
  // Reject oversized sibling lists BEFORE mutating host so @proofs.keyed_diff_conserved
  // always operates on exact un-truncated counts within its proved <= 100000 domain!
  if prev_len > 100000 {
    return Err(SiblingCountExceeded(count=prev_len, max=100000))
  }
  if next_len > 100000 {
    return Err(SiblingCountExceeded(count=next_len, max=100000))
  }
  // Fast path: empty previous children -> pure forward append_child mount (O(N), 0 moves)
  if prev_len == 0 {
    let next_mounted : Array[MountedNode[Msg]] = []
    for j = 0; j < next_len; j = j + 1 {
      let created = match mount_concrete_vnode(host, next_flat[j], ctx) {
        Ok(m) => m
        Err(e) => {
          for prev_m in next_mounted {
            ignore(host.remove_child(parent_id, prev_m.node_id))
            unmount_mounted_node(host, prev_m, ctx)
          }
          return Err(e)
        }
      }
      match host.append_child(parent_id, created.node_id) {
        Ok(_) => next_mounted.push(created)
        Err(e) => {
          unmount_mounted_node(host, created, ctx)
          for prev_m in next_mounted {
            ignore(host.remove_child(parent_id, prev_m.node_id))
            unmount_mounted_node(host, prev_m, ctx)
          }
          return Err(e)
        }
      }
    }
    let (inserted, removed) = @proofs.keyed_diff_conserved(0, next_len, 0)
    return Ok((next_mounted, { kept: 0, inserted, removed }))
  }
  // Fast path: empty next children -> unmount all previous children cleanly
  if next_len == 0 {
    for i = 0; i < prev_len; i = i + 1 {
      let old_child = prev_children[i]
      ignore(host.remove_child(parent_id, old_child.node_id))
      unmount_mounted_node(host, old_child, ctx)
    }
    let (inserted, removed) = @proofs.keyed_diff_conserved(prev_len, 0, 0)
    return Ok(([], { kept: 0, inserted, removed }))
  }
  let prev_used : Array[Bool] = Array::make(prev_len, false)
  let mut prev_key_idx : Map[String, Int]? = None
  for i = 0; i < prev_len; i = i + 1 {
    match prev_children[i].key {
      Some(k) => {
        let m = match prev_key_idx {
          Some(existing) => existing
          None => {
            let fresh : Map[String, Int] = Map([])
            prev_key_idx = Some(fresh)
            fresh
          }
        }
        m[k] = i
      }
      None => ()
    }
  }
  let next_mounted : Array[MountedNode[Msg]] = []
  let src_idx : Array[Int] = Array::make(next_len, -1)
  let mut kept_count = 0
  let mut max_prev_idx = -1
  let mut moved = false
  let mut unkeyed_cursor = 0
  for j = 0; j < next_len; j = j + 1 {
    let nv = next_flat[j]
    let matched_idx : Int? = match vnode_key_of(nv) {
      Some(k) =>
        match prev_key_idx {
          Some(km) =>
            match km.get(k) {
              Some(pi) =>
                if !prev_used[pi] && is_compatible_node(prev_children[pi], nv) {
                  Some(pi)
                } else {
                  None
                }
              None => None
            }
          None => None
        }
      None => {
        let mut found : Int? = None
        while unkeyed_cursor < prev_len {
          let pi = unkeyed_cursor
          unkeyed_cursor += 1
          if !prev_used[pi] &&
            prev_children[pi].key == None &&
            is_compatible_node(prev_children[pi], nv) {
            found = Some(pi)
            break
          }
        }
        found
      }
    }
    match matched_idx {
      Some(pi) => {
        prev_used[pi] = true
        kept_count += 1
        src_idx[j] = pi
        if pi < max_prev_idx {
          moved = true
        } else {
          max_prev_idx = pi
        }
        let reused = prev_children[pi]
        match patch_mounted_node(host, reused, nv, ctx) {
          Ok(_) => next_mounted.push(reused)
          Err(e) => {
            cleanup_unmounted_new_children(host, next_mounted, src_idx, ctx)
            return Err(e)
          }
        }
      }
      None => {
        let created = match mount_concrete_vnode(host, nv, ctx) {
          Ok(m) => m
          Err(e) => {
            cleanup_unmounted_new_children(host, next_mounted, src_idx, ctx)
            return Err(e)
          }
        }
        next_mounted.push(created)
      }
    }
  }
  // Reposition surviving children and insert new children BEFORE releasing obsolete old
  // children using LIS minimal DOM moves (`(kept_count - |LIS|) + inserted_count`).
  // Deferring obsolete release ensures that if any `insert_before` fails mid-patch,
  // every prior child is still live and rollback cleans up all newly created nodes cleanly (`F-14`).
  if !moved {
    // All surviving children are already in strictly increasing relative order.
    // Only newly created nodes (`src_idx[idx] < 0`) need insertion before their successor anchor!
    if kept_count < next_len {
      let mut idx = next_len - 1
      while idx >= 0 {
        if src_idx[idx] < 0 {
          let anchor : NodeId? = if idx + 1 < next_len {
            Some(next_mounted[idx + 1].node_id)
          } else {
            None
          }
          match host.insert_before(parent_id, next_mounted[idx].node_id, anchor) {
            Ok(_) => ()
            Err(e) => {
              rollback_reconcile_children(
                host,
                parent_id,
                prev_children,
                next_mounted,
                src_idx,
                ctx,
              )
              return Err(e)
            }
          }
        }
        idx -= 1
      }
    }
  } else {
    let in_lis = compute_lis_mask(src_idx)
    let mut idx = next_len - 1
    while idx >= 0 {
      if !in_lis[idx] {
        let anchor : NodeId? = if idx + 1 < next_len {
          Some(next_mounted[idx + 1].node_id)
        } else {
          None
        }
        match host.insert_before(parent_id, next_mounted[idx].node_id, anchor) {
          Ok(_) => ()
          Err(e) => {
            rollback_reconcile_children(
              host,
              parent_id,
              prev_children,
              next_mounted,
              src_idx,
              ctx,
            )
            return Err(e)
          }
        }
      }
      idx -= 1
    }
  }
  // All insertions/moves succeeded: now remove and release obsolete previous children cleanly
  if kept_count < prev_len {
    for i = 0; i < prev_len; i = i + 1 {
      if !prev_used[i] {
        let old_child = prev_children[i]
        ignore(host.remove_child(parent_id, old_child.node_id))
        unmount_mounted_node(host, old_child, ctx)
      }
    }
  }
  // Exact un-truncated count conservation via `@proofs.keyed_diff_conserved`
  let (inserted, removed) = @proofs.keyed_diff_conserved(
    prev_len,
    next_len,
    kept_count,
  )
  Ok((next_mounted, { kept: kept_count, inserted, removed }))
}

///|
/// Mounts a standalone `VNode[Msg]` into any `Host` after atomic validation (`SWB-004`, `SWB-023`).
pub fn[H : Host, Msg] mount_vnode(
  host : H,
  vnode : VNode[Msg],
) -> Result[NodeId, HostError] {
  match validate_vnode_list([vnode]) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let ctx : ReconcileContext[Msg] = ReconcileContext::noop()
  match mount_concrete_vnode(host, vnode, ctx) {
    Ok(m) => Ok(m.node_id)
    Err(e) => Err(e)
  }
}
