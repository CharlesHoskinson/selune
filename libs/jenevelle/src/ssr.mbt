///|
/// Safe server-side HTML serialization (`HtmlServer`) and exact-once pre-hydration
/// control adoption with subtree mismatch recovery (`HtmlHydrate`) (`SWB-015`, `SWB-021`, `SWB-026`).

///|
fn is_html_boolean_prop(name : String) -> Bool {
  match name.length() {
    4 => eq_ascii_ci(name, "open")
    6 => eq_ascii_ci(name, "hidden")
    7 => eq_ascii_ci(name, "checked")
    8 =>
      eq_ascii_ci(name, "disabled") ||
      eq_ascii_ci(name, "selected") ||
      eq_ascii_ci(name, "readonly") ||
      eq_ascii_ci(name, "required") ||
      eq_ascii_ci(name, "multiple")
    _ => false
  }
}

///|
fn has_attr_ci(attrs : Array[(String, String)], target_lower : String) -> Bool {
  for kv in attrs {
    if eq_ascii_ci(kv.0, target_lower) {
      return true
    }
  }
  false
}

///|
fn[Msg] has_non_empty_vnode(nodes : Array[VNode[Msg]]) -> Bool {
  for n in nodes {
    match n {
      Fragment(children) =>
        if has_non_empty_vnode(children) {
          return true
        }
      _ => return true
    }
  }
  false
}

///|
fn find_str_prop_ci(
  props : Array[DomProp],
  target_lower : String,
) -> String? {
  for p in props {
    match p {
      StrProp(name, val) => if eq_ascii_ci(name, target_lower) { return Some(val) }
      _ => ()
    }
  }
  None
}

///|
fn has_bool_prop_ci(props : Array[DomProp], target_lower : String) -> Bool {
  for p in props {
    match p {
      BoolProp(name, _) => if eq_ascii_ci(name, target_lower) { return true }
      _ => ()
    }
  }
  false
}

///|
fn has_true_bool_prop_ci(props : Array[DomProp], target_lower : String) -> Bool {
  for p in props {
    match p {
      BoolProp(name, val) =>
        if val && eq_ascii_ci(name, target_lower) {
          return true
        }
      _ => ()
    }
  }
  false
}

///|
fn[Msg] collect_vnode_text_into(
  nodes : Array[VNode[Msg]],
  buf : StringBuilder,
) -> Unit {
  for n in nodes {
    match n {
      Text(s) => buf.write_string(s)
      Fragment(children) => collect_vnode_text_into(children, buf)
      Element(children~, ..) => collect_vnode_text_into(children, buf)
    }
  }
}

///|
///|
fn is_html_ascii_ws(cu : Int) -> Bool {
  cu == 9 || cu == 10 || cu == 12 || cu == 13 || cu == 32
}

///|
/// Applies HTML's "strip and collapse ASCII whitespace" rule (TAB, LF, FF, CR, SPACE)
/// used by `HTMLOptionElement.value` when no `value` attribute is present (`SWB-015`).
fn strip_and_collapse_ascii_whitespace(s : String) -> String {
  let n = s.length()
  let mut start = 0
  while start < n && is_html_ascii_ws(s.code_unit_at(start).to_int()) {
    start += 1
  }
  let mut end = n
  while end > start && is_html_ascii_ws(s.code_unit_at(end - 1).to_int()) {
    end -= 1
  }
  if start >= end {
    return ""
  }
  let buf = StringBuilder(capacity=end - start)
  let mut i = start
  while i < end {
    let run_start = i
    while i < end && !is_html_ascii_ws(s.code_unit_at(i).to_int()) {
      i += 1
    }
    if i > run_start {
      buf.write_view(s[run_start:i])
    }
    if i < end {
      while i < end && is_html_ascii_ws(s.code_unit_at(i).to_int()) {
        i += 1
      }
      if i < end {
        buf.write_char(' ')
      }
    }
  }
  buf.to_string()
}

///|
fn[Msg] option_effective_value(
  attrs : Array[(String, String)],
  props : Array[DomProp],
  children : Array[VNode[Msg]],
) -> String {
  match find_str_prop_ci(props, "value") {
    Some(v) => return v
    None => ()
  }
  for kv in attrs {
    if eq_ascii_ci(kv.0, "value") {
      return kv.1
    }
  }
  let buf = StringBuilder()
  collect_vnode_text_into(children, buf)
  strip_and_collapse_ascii_whitespace(buf.to_string())
}

///|
/// Serializes a `VNode[Msg]` tree to safe HTML enforcing the exact same `SWB-021` policy
/// as `BrowserHost` and `TestHost`: tag/attribute grammars, raw-text `<script>`/`<style>`
/// refusal, `on*` rejection, URL sink allowlist, void-element rules, and controlled form
/// serialization (`<input value>`, `<textarea>` content, and `<select>` selected `<option>`)
/// (`SWB-015`, `SWB-021`).
pub fn[Msg] render_vnode_to_html(
  vnode : VNode[Msg],
) -> Result[String, SafetyError] {
  let buf = StringBuilder(capacity=1024)
  match render_vnode_into_sel(vnode, buf, None) {
    Ok(_) => Ok(buf.to_string())
    Err(e) => Err(e)
  }
}

///|
fn[Msg] render_vnode_into_sel(
  vnode : VNode[Msg],
  buf : StringBuilder,
  selected_option : String?,
) -> Result[Unit, SafetyError] {
  match vnode {
    Text(s) => {
      write_escaped_html_text(buf, s)
      Ok(())
    }
    Fragment(children) => {
      for c in children {
        match render_vnode_into_sel(c, buf, selected_option) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
      }
      Ok(())
    }
    Element(tag~, attrs~, props~, children~, ..) => {
      match validate_tag_name(tag) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      let is_void = is_void_element(tag)
      if is_void && !children.is_empty() && has_non_empty_vnode(children) {
        return Err(VoidElementCannotHaveChildren(tag))
      }
      for kv in attrs {
        match validate_attr_for_valid_tag(tag, kv.0, kv.1) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
      }
      // Validate DOM properties under the exact same element-aware safety policy
      if !props.is_empty() {
        for p in props {
          match p {
            StrProp(name, val) =>
              match validate_element_prop_str(tag, name, val) {
                Ok(_) => ()
                Err(e) => return Err(e)
              }
            BoolProp(name, _) =>
              match validate_element_prop_bool(tag, name) {
                Ok(_) => ()
                Err(e) => return Err(e)
              }
          }
        }
      }
      let has_props = !props.is_empty()
      let is_input = has_props && eq_ascii_ci(tag, "input")
      let is_textarea = has_props && !is_input && eq_ascii_ci(tag, "textarea")
      let is_select = has_props &&
        !is_input &&
        !is_textarea &&
        eq_ascii_ci(tag, "select")
      let is_option = selected_option is Some(_) && eq_ascii_ci(tag, "option")
      let is_optgroup = selected_option is Some(_) &&
        !is_option &&
        eq_ascii_ci(tag, "optgroup")
      buf.write_char('<')
      buf.write_string(tag)
      for kv in attrs {
        buf.write_char(' ')
        buf.write_string(kv.0)
        buf.write_string("=\"")
        write_escaped_html_attr(buf, kv.1)
        buf.write_char('"')
      }
      if !props.is_empty() {
        for p in props {
          match p {
            StrProp(name, val) =>
              if is_input &&
                eq_ascii_ci(name, "value") &&
                !has_attr_ci(attrs, "value") {
                buf.write_string(" value=\"")
                write_escaped_html_attr(buf, val)
                buf.write_char('"')
              }
            BoolProp(name, val) =>
              if val && is_html_boolean_prop(name) {
                let lower_p = ascii_lower_string(name)
                if !has_attr_ci(attrs, lower_p) {
                  buf.write_char(' ')
                  buf.write_string(lower_p)
                }
              }
          }
        }
      }
      // Emit `selected` on matching <option> inside a controlled <select>
      if is_option {
        match selected_option {
          Some(target_val) =>
            if !has_attr_ci(attrs, "selected") &&
              !has_true_bool_prop_ci(props, "selected") &&
              option_effective_value(attrs, props, children) == target_val {
              buf.write_string(" selected")
            }
          None => ()
        }
      }
      buf.write_char('>')
      if is_void {
        return Ok(())
      }
      if is_textarea {
        match find_str_prop_ci(props, "value") {
          Some(val) => write_escaped_html_text(buf, val)
          None =>
            for c in children {
              match render_vnode_into_sel(c, buf, None) {
                Ok(_) => ()
                Err(e) => return Err(e)
              }
            }
        }
      } else {
        let next_sel = if is_select {
          find_str_prop_ci(props, "value")
        } else if is_optgroup {
          selected_option
        } else {
          None
        }
        for c in children {
          match render_vnode_into_sel(c, buf, next_sel) {
            Ok(_) => ()
            Err(e) => return Err(e)
          }
        }
      }
      buf.write_string("</")
      buf.write_string(tag)
      buf.write_char('>')
      Ok(())
    }
  }
}

///|
/// Emits a CSP-nonce-safe `<script type="application/json">` hydration payload using
/// `escape_script_json` (`SWB-015`, `SWB-021`).
pub fn render_hydration_payload(
  state_json : String,
  nonce? : String,
  id~ : String = "selune-state",
) -> Result[String, SafetyError] {
  render_hydration_script(id, state_json, nonce~)
}

///|
/// Typed diagnostic emitted during `HtmlHydrate` structural reconciliation (`SWB-026`).
#derive(Eq, Debug)
pub(all) enum HydrationDiagnostic {
  SubtreeTagMismatch(expected~ : String, actual~ : String)
  SubtreeChildCountMismatch(expected~ : Int, actual~ : Int)
  TextNodeMismatch
  AlreadyHydrated
}

///|
/// Outcome summary produced by `HtmlHydrate` (`SWB-015`, `SWB-026`).
pub(all) struct HydrateReport[Msg] {
  replayed_messages : Array[Msg]
  diagnostics : Array[HydrationDiagnostic]
  adopted_nodes : Int
  replaced_subtrees : Int
  deferred_composing_nodes : Array[NodeId]
}

///|
/// Stateful hydrator guarding exact-once pre-hydration replay per `(host, root)` (`SWB-026`).
pub struct Hydrator {
  hydrated_roots : Map[String, Bool]
}

///|
pub fn Hydrator::new() -> Hydrator {
  { hydrated_roots: Map([]) }
}

///|
fn hydration_root_key(host_id : Int, root : NodeId) -> String {
  host_id.to_string() +
  ":" +
  root.slot().to_string() +
  ":" +
  root.generation().to_string()
}

///|
pub fn Hydrator::is_hydrated(
  self : Hydrator,
  host_id : Int,
  root : NodeId,
) -> Bool {
  self.hydrated_roots.contains(hydration_root_key(host_id, root))
}

///|
fn find_expected_str_prop(
  attrs : Array[(String, String)],
  props : Array[DomProp],
  prop_name : String,
) -> String {
  for p in props {
    match p {
      StrProp(k, v) => if k == prop_name { return v }
      _ => ()
    }
  }
  for kv in attrs {
    if eq_ascii_ci(kv.0, prop_name) {
      return kv.1
    }
  }
  ""
}

///|
fn find_expected_bool_prop(
  attrs : Array[(String, String)],
  props : Array[DomProp],
  prop_name : String,
) -> Bool {
  for p in props {
    match p {
      BoolProp(k, v) => if k == prop_name { return v }
      _ => ()
    }
  }
  has_attr_ci(attrs, prop_name)
}

///|
fn[Msg] find_handler_by_names(
  handlers : Array[EventHandler[Msg]],
  primary : String,
  secondary : String,
) -> EventHandler[Msg]? {
  for h in handlers {
    if h.event_name == primary {
      return Some(h)
    }
  }
  for h in handlers {
    if h.event_name == secondary {
      return Some(h)
    }
  }
  None
}

///|
priv struct HydrateAccumulator[Msg] {
  replayed_messages : Array[Msg]
  diagnostics : Array[HydrationDiagnostic]
  mut adopted_nodes : Int
  mut replaced_subtrees : Int
  deferred_composing_nodes : Array[NodeId]
}

///|
fn[H : Host] collect_live_node_text_into(
  host : H,
  node_id : NodeId,
  buf : StringBuilder,
) -> Unit {
  ignore(host.discover_children(node_id))
  match host.children_of(node_id) {
    Ok(kids) =>
      if kids.is_empty() {
        match host.get_text(node_id) {
          Ok(t) => buf.write_string(t)
          Err(_) => ()
        }
      } else {
        for k in kids {
          match host.node_tag(k) {
            Ok("#text") =>
              match host.get_text(k) {
                Ok(t) => buf.write_string(t)
                Err(_) => ()
              }
            Ok(tag) =>
              if !eq_ascii_ci(tag, "script") {
                collect_live_node_text_into(host, k, buf)
              }
            Err(_) => ()
          }
        }
      }
    Err(_) => ()
  }
}

///|
fn[H : Host] live_node_text_content(host : H, node_id : NodeId) -> String {
  let buf = StringBuilder()
  collect_live_node_text_into(host, node_id, buf)
  buf.to_string()
}

///|
fn[H : Host] collect_select_options_baseline(
  host : H,
  parent_id : NodeId,
  first_val : Ref[String?],
  selected_val : Ref[String?],
) -> Unit {
  ignore(host.discover_children(parent_id))
  match host.children_of(parent_id) {
    Ok(kids) =>
      for kid in kids {
        match host.node_tag(kid) {
          Ok(ktag) =>
            if eq_ascii_ci(ktag, "option") {
              let opt_val = match host.get_attr(kid, "value") {
                Ok(Some(v)) => v
                _ =>
                  strip_and_collapse_ascii_whitespace(
                    live_node_text_content(host, kid),
                  )
              }
              let disabled = match host.get_attr(kid, "disabled") {
                Ok(Some(_)) => true
                _ => false
              }
              if !disabled && first_val.val is None {
                first_val.val = Some(opt_val)
              }
              let has_sel_attr = match host.get_attr(kid, "selected") {
                Ok(Some(_)) => true
                _ => false
              }
              let is_default_sel = has_sel_attr ||
                (match host.get_property_bool(kid, "defaultSelected") {
                  Ok(true) => true
                  _ => false
                })
              if is_default_sel {
                selected_val.val = Some(opt_val)
              }
            } else if eq_ascii_ci(ktag, "optgroup") {
              collect_select_options_baseline(
                host,
                kid,
                first_val,
                selected_val,
              )
            }
          Err(_) => ()
        }
      }
    Err(_) => ()
  }
}

///|
fn[H : Host] find_dom_select_baseline(host : H, select_id : NodeId) -> String {
  let first_val : Ref[String?] = Ref(None)
  let selected_val : Ref[String?] = Ref(None)
  collect_select_options_baseline(host, select_id, first_val, selected_val)
  match selected_val.val {
    Some(v) => v
    None =>
      match first_val.val {
        Some(v) => v
        None => ""
      }
  }
}

///|
fn[H : Host] find_dom_textarea_baseline(
  host : H,
  textarea_id : NodeId,
) -> String {
  match host.get_property_str(textarea_id, "defaultValue") {
    Ok(dv) => if !dv.is_empty() { return dv }
    Err(_) => ()
  }
  live_node_text_content(host, textarea_id)
}

///|
fn[H : Host] read_adopted_live_attrs(
  host : H,
  node_id : NodeId,
  tag : String,
  props : Array[DomProp],
) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  let has_props = !props.is_empty()
  let has_controlled_val = has_props &&
    eq_ascii_ci(tag, "input") &&
    find_str_prop_ci(props, "value") is Some(_)
  match host.attr_names(node_id) {
    Ok(names) =>
      for name in names {
        if has_controlled_val && eq_ascii_ci(name, "value") {
          continue
        }
        if has_props &&
          is_html_boolean_prop(name) &&
          has_bool_prop_ci(props, ascii_lower_string(name)) {
          continue
        }
        match host.get_attr(node_id, name) {
          Ok(Some(v)) => out.push((name, v))
          _ => ()
        }
      }
    Err(_) => ()
  }
  out
}

///|
fn[H : Host, Msg] sample_control_replay(
  host : H,
  node_id : NodeId,
  tag : String,
  attrs : Array[(String, String)],
  props : Array[DomProp],
  handlers : Array[EventHandler[Msg]],
  composing_set : Map[Int, Bool],
  ctx : ReconcileContext[Msg],
  acc : HydrateAccumulator[Msg],
) -> Unit {
  let is_input = eq_ascii_ci(tag, "input")
  let is_select = !is_input && eq_ascii_ci(tag, "select")
  let is_textarea = !is_input && !is_select && eq_ascii_ci(tag, "textarea")
  if !is_input && !is_textarea && !is_select {
    return
  }
  if composing_set.contains(node_id.slot()) {
    ctx.composing_slots[node_id.slot()] = true
    acc.deferred_composing_nodes.push(node_id)
    return
  }
  let input_type = find_input_type(attrs, props)
  if is_input &&
    (eq_ascii_ci(input_type, "checkbox") || eq_ascii_ci(input_type, "radio")) {
    let live_checked = match host.get_property_bool(node_id, "checked") {
      Ok(b) => b
      Err(_) => false
    }
    let dom_baseline = match host.get_attr(node_id, "checked") {
      Ok(Some(_)) => true
      _ => false
    }
    let exp_checked = find_expected_bool_prop(attrs, props, "checked")
    if live_checked != dom_baseline && live_checked != exp_checked {
      match find_handler_by_names(handlers, "change", "input") {
        Some(h) => {
          let ev = Input({
            value: if live_checked { "true" } else { "false" },
            selection_start: -1,
            selection_end: -1,
            composing: false,
          })
          match (h.decode)(ev) {
            Some(m) => acc.replayed_messages.push(m)
            None => ()
          }
        }
        None => ()
      }
    }
  } else if is_select {
    let live_sel = match host.get_property_str(node_id, "value") {
      Ok(v) => v
      Err(_) => ""
    }
    let dom_baseline = find_dom_select_baseline(host, node_id)
    let exp_sel = find_expected_str_prop(attrs, props, "value")
    if live_sel != dom_baseline && live_sel != exp_sel {
      match find_handler_by_names(handlers, "change", "input") {
        Some(h) => {
          let ev = Input({
            value: live_sel,
            selection_start: -1,
            selection_end: -1,
            composing: false,
          })
          match (h.decode)(ev) {
            Some(m) => acc.replayed_messages.push(m)
            None => ()
          }
        }
        None => ()
      }
    }
  } else {
    // Text <input> or <textarea>: compare against serialized DOM baseline before replay
    let live_val = match host.get_property_str(node_id, "value") {
      Ok(v) => v
      Err(_) => ""
    }
    let dom_baseline = if is_textarea {
      find_dom_textarea_baseline(host, node_id)
    } else {
      match host.get_attr(node_id, "value") {
        Ok(Some(v)) => v
        _ => ""
      }
    }
    let exp_val = find_expected_str_prop(attrs, props, "value")
    if live_val != dom_baseline && live_val != exp_val {
      match find_handler_by_names(handlers, "input", "change") {
        Some(h) => {
          let (sel_s, sel_e) = if supports_selection(tag, input_type) {
            match host.get_selection(node_id) {
              Ok((s, e, _)) => (s, e)
              Err(_) => (-1, -1)
            }
          } else {
            (-1, -1)
          }
          let ev = Input({
            value: live_val,
            selection_start: sel_s,
            selection_end: sel_e,
            composing: false,
          })
          match (h.decode)(ev) {
            Some(m) => acc.replayed_messages.push(m)
            None => ()
          }
        }
        None => ()
      }
    }
  }
}

///|
fn[H : Host] release_raw_subtree(host : H, node : NodeId) -> Unit {
  match host.children_of(node) {
    Ok(kids) =>
      for c in kids {
        release_raw_subtree(host, c)
      }
    Err(_) => ()
  }
  ignore(host.release_node(node))
}

///|
fn[H : Host, Msg] clear_adopted_listeners_recursive(
  host : H,
  nodes : Array[MountedNode[Msg]],
) -> Unit {
  for n in nodes {
    clear_adopted_listeners_recursive(host, n.children)
    clear_node_listeners(host, n)
  }
}

///|
fn[H : Host, Msg] adopt_or_replace_children(
  host : H,
  parent_id : NodeId,
  expected_raw : Array[VNode[Msg]],
  composing_set : Map[Int, Bool],
  ctx : ReconcileContext[Msg],
  acc : HydrateAccumulator[Msg],
) -> Result[Array[MountedNode[Msg]], HostError] {
  // Automatically discover live DOM children (Elements + Text nodes) on BrowserHost (`SWB-015`, `SWB-026`)
  match host.discover_children(parent_id) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let expected_flat = flatten_vnodes(expected_raw)
  let actual_kids = match host.children_of(parent_id) {
    Ok(kids) => kids
    Err(e) => return Err(e)
  }
  if actual_kids.length() != expected_flat.length() {
    acc.diagnostics.push(
      SubtreeChildCountMismatch(
        expected=expected_flat.length(),
        actual=actual_kids.length(),
      ),
    )
    acc.replaced_subtrees += 1
    for old_kid in actual_kids {
      ignore(host.remove_child(parent_id, old_kid))
      release_raw_subtree(host, old_kid)
    }
    let mounted : Array[MountedNode[Msg]] = []
    for evn in expected_flat {
      let m = match mount_concrete_vnode(host, evn, ctx) {
        Ok(mn) => mn
        Err(e) => return Err(e)
      }
      match host.append_child(parent_id, m.node_id) {
        Ok(_) => mounted.push(m)
        Err(e) => return Err(e)
      }
    }
    return Ok(mounted)
  }
  let mounted : Array[MountedNode[Msg]] = []
  for i = 0; i < expected_flat.length(); i = i + 1 {
    let exp = expected_flat[i]
    let act = actual_kids[i]
    let m = match
      adopt_single_node(host, parent_id, exp, act, composing_set, ctx, acc) {
      Ok(mn) => mn
      Err(e) => return Err(e)
    }
    mounted.push(m)
  }
  Ok(mounted)
}

///|
fn[H : Host, Msg] adopt_single_node(
  host : H,
  parent_id : NodeId,
  expected : VNode[Msg],
  actual : NodeId,
  composing_set : Map[Int, Bool],
  ctx : ReconcileContext[Msg],
  acc : HydrateAccumulator[Msg],
) -> Result[MountedNode[Msg], HostError] {
  let act_tag = match host.node_tag(actual) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  match expected {
    Text(exp_text) =>
      if act_tag == "#text" {
        acc.adopted_nodes += 1
        let live_text = match host.get_text(actual) {
          Ok(t) => t
          Err(_) => ""
        }
        Ok({
          node_id: actual,
          is_text: true,
          tag: "#text",
          key: None,
          text: live_text,
          attrs: [],
          props: [],
          handlers: [],
          listener_ids: [],
          ref_id: None,
          children: [],
        })
      } else {
        acc.diagnostics.push(TextNodeMismatch)
        acc.replaced_subtrees += 1
        let replacement = match mount_concrete_vnode(host, Text(exp_text), ctx) {
          Ok(m) => m
          Err(e) => return Err(e)
        }
        match host.insert_before(parent_id, replacement.node_id, Some(actual)) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
        ignore(host.remove_child(parent_id, actual))
        release_raw_subtree(host, actual)
        Ok(replacement)
      }
    Element(tag~, key~, attrs~, props~, handlers~, ref_id~, children~) =>
      if !eq_ascii_ci_pair(act_tag, tag) {
        acc.diagnostics.push(SubtreeTagMismatch(expected=tag, actual=act_tag))
        acc.replaced_subtrees += 1
        let replacement = match mount_concrete_vnode(host, expected, ctx) {
          Ok(m) => m
          Err(e) => return Err(e)
        }
        match host.insert_before(parent_id, replacement.node_id, Some(actual)) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
        ignore(host.remove_child(parent_id, actual))
        release_raw_subtree(host, actual)
        Ok(replacement)
      } else {
        acc.adopted_nodes += 1
        // Sample pre-hydration live DOM control state BEFORE any model write (`SWB-015`, `SWB-026`)
        sample_control_replay(
          host,
          actual,
          tag,
          attrs,
          props,
          handlers,
          composing_set,
          ctx,
          acc,
        )
        let is_controlled_textarea_leaf = eq_ascii_ci(tag, "textarea") &&
          children.is_empty() &&
          find_str_prop_ci(props, "value") is Some(_)
        let adopted_children : Array[MountedNode[Msg]] = if is_controlled_textarea_leaf {
          []
        } else {
          match
            adopt_or_replace_children(
              host,
              actual,
              children,
              composing_set,
              ctx,
              acc,
            ) {
            Ok(cs) => cs
            Err(e) => return Err(e)
          }
        }
        // Record ACTUAL live DOM attributes (NOT expected attrs!) so Phase 3 reconciles
        // stale attributes such as an outdated `href` or extra server attributes (`Med #6`).
        let live_attrs = read_adopted_live_attrs(host, actual, tag, props)
        let m : MountedNode[Msg] = {
          node_id: actual,
          is_text: false,
          tag,
          key,
          text: "",
          attrs: live_attrs,
          props,
          handlers,
          listener_ids: [],
          ref_id,
          children: adopted_children,
        }
        match attach_node_listeners(host, m, ctx) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
        register_ref_if_present(m, ctx)
        Ok(m)
      }
    Fragment(_) => Err(InvalidHandle)
  }
}

///|
/// Hydrates a server-rendered DOM tree under `root_node` into a live `Runtime[Model, Msg, H]`
/// (`SWB-015`, `SWB-026`):
/// - Samples live DOM text `value`, `checked`, `selected`, and active IME composition state
///   BEFORE any model write.
/// - Replays changed control edits through their VNode handlers **exactly once** (skipping
///   absent handlers safely and deferring writes on actively composing controls).
/// - Recovers cleanly from mismatched server subtrees by replacing them from the model and
///   emitting typed `HydrationDiagnostic` records.
/// - Enforces idempotency so a second hydration call on the same root emits zero duplicate
///   replay messages and records `AlreadyHydrated`.
pub fn[Model, Msg, H : Host] Hydrator::hydrate(
  self : Hydrator,
  host : H,
  root_node : NodeId,
  init_model : Model,
  update : (Model, Msg) -> (Model, Array[Command[Msg]]),
  view : (Model) -> VNode[Msg],
  composing_nodes~ : Array[NodeId] = [],
  subscriptions~ : (Model) -> Array[SubSpec[Msg]] = fn(_) { [] },
  auto_flush~ : Bool = false,
) -> Result[(Runtime[Model, Msg, H], HydrateReport[Msg]), HostError] {
  let root_key = hydration_root_key(host.host_id(), root_node)
  if self.hydrated_roots.contains(root_key) {
    let (idle_rt, _) = Runtime::from_hydrated(
      host,
      root_node,
      init_model,
      update,
      view,
      subscriptions,
      auto_flush,
    )
    idle_rt.mounted = false
    return Ok(
      (
        idle_rt,
        {
          replayed_messages: [],
          diagnostics: [AlreadyHydrated],
          adopted_nodes: 0,
          replaced_subtrees: 0,
          deferred_composing_nodes: [],
        },
      ),
    )
  }
  match host.mark_root(root_node) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let initial_vnode = view(init_model)
  match validate_vnode_list([initial_vnode]) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let composing_set : Map[Int, Bool] = Map([])
  for cn in composing_nodes {
    composing_set[cn.slot()] = true
  }
  let (rt, _) = Runtime::from_hydrated(
    host,
    root_node,
    init_model,
    update,
    view,
    subscriptions,
    auto_flush,
  )
  let acc : HydrateAccumulator[Msg] = {
    replayed_messages: [],
    diagnostics: [],
    adopted_nodes: 0,
    replaced_subtrees: 0,
    deferred_composing_nodes: [],
  }
  // Phase 1: Adopt live DOM & sample pre-hydration control state BEFORE any write
  let adopted_tree = match
    adopt_or_replace_children(
      host,
      root_node,
      [initial_vnode],
      composing_set,
      rt.reconcile_ctx,
      acc,
    ) {
    Ok(tree) => tree
    Err(e) => {
      rt.mounted = false
      return Err(e)
    }
  }
  rt.mounted_tree = adopted_tree
  // Phase 2: Replay sampled pre-hydration edits through `update` BEFORE reconciling DOM
  let ref_cmds : Array[Command[Msg]] = []
  let effect_cmds : Array[EffectCmd[Msg]] = []
  for msg in acc.replayed_messages {
    let (next_model, cmds) = (rt.update_fn)(rt.model, msg)
    rt.model = next_model
    partition_commands(cmds, ref_cmds, effect_cmds)
  }
  // Phase 3: Reconcile against the updated model (preserving live values & deferring composing nodes)
  rt.flushing = true
  let reconciled_vnode = (rt.view_fn)(rt.model)
  match
    reconcile_children(
      rt.host,
      rt.root_node,
      rt.mounted_tree,
      [reconciled_vnode],
      rt.reconcile_ctx,
    ) {
    Ok((tree, diff)) => {
      rt.mounted_tree = tree
      rt.last_diff = Some(diff)
      rt.dirty = false
      rt.flush_count += 1
    }
    Err(e) => {
      clear_adopted_listeners_recursive(rt.host, rt.mounted_tree)
      rt.flushing = false
      rt.mounted = false
      // Leave root unhydrated on reconciliation failure so retry works cleanly (`SWB-026`)
      return Err(e)
    }
  }
  // Publish hydrated marker ONLY AFTER full adoption + reconciliation succeeds (`SWB-026`)
  self.hydrated_roots[root_key] = true
  rt.sync_delegated_listeners()
  rt.reconcile_subscriptions()
  rt.run_ref_commands(ref_cmds)
  rt.flushing = false
  rt.launch_effects(effect_cmds)
  if rt.auto_flush && (!rt.msg_queue.is_empty() || rt.dirty) {
    ignore(rt.flush())
  }
  Ok(
    (
      rt,
      {
        replayed_messages: acc.replayed_messages,
        diagnostics: acc.diagnostics,
        adopted_nodes: acc.adopted_nodes,
        replaced_subtrees: acc.replaced_subtrees,
        deferred_composing_nodes: acc.deferred_composing_nodes,
      },
    ),
  )
}
