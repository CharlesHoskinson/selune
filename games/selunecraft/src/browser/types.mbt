///|
/// Pure MoonBit Browser Platform Abstraction (`src/browser`).
/// Delegates shared WebIDL primitives (browser detection, clock, tagged localStorage,
/// Web Locks, DOM handles/queries/mutations/focus/blur/click, `ConnectedDomCache`,
/// timers, microtasks, storage events, JSON Blob download, and zero-alloc HTML escaping)
/// to `hoskinson/jenevelle/src` (`@web`).
/// Retains fault-injectable `MockStorage` / `StoragePort` for deterministic world-slot
/// tests plus thin SelûneCraft-specific glue (`window.__SELUNECRAFT__`, slot DOM helpers).

///|
/// Target-agnostic DOM element handle wrapping `@web.DomEl?`.
pub struct DomEl {
  priv web_el : @web.DomEl?
}

///|
let dom_id_cache : @web.ConnectedDomCache = @web.ConnectedDomCache::new()

///|
let dom_body_cache : Ref[@web.DomEl?] = { val: None, }

///|
let dom_head_cache : Ref[@web.DomEl?] = { val: None, }

///|
/// Injectable fault mode for `MockStorage` assurance testing (quota exhaustion,
/// write failure after N writes, and simulated racing writes from another tab).
#derive(Eq, Debug)
pub(all) enum StorageFault {
  NoFault
  QuotaExceeded
  FailAfterWrites(Int32)
  FailOnKeyPrefix(String)
}

///|
/// Pure-MoonBit in-memory key-value storage implementing full browser `localStorage`
/// semantics plus deterministic fault injection and interleaving hooks for rollback
/// and racing-write tests.
pub(all) struct MockStorage {
  entries : Map[String, String]
  mut fault : StorageFault
  mut write_attempts : Int32
  mut write_successes : Int32
  mut quota_bytes : Int32
  mut on_set_hook : ((MockStorage, String, String) -> Unit)?
  mut before_set_hook : ((MockStorage, String, String) -> Unit)?
  mut on_get_hook : ((MockStorage, String, String?) -> Unit)?
}

///|
pub fn MockStorage::new(quota_bytes~ : Int32 = 0) -> MockStorage {
  {
    entries: Map([]),
    fault: NoFault,
    write_attempts: 0,
    write_successes: 0,
    quota_bytes,
    on_set_hook: None,
    before_set_hook: None,
    on_get_hook: None,
  }
}

///|
pub fn MockStorage::used_bytes(self : MockStorage) -> Int32 {
  let mut total = 0
  for k, v in self.entries {
    total = total + k.length() + v.length()
  }
  total
}

///|
pub fn MockStorage::get_item(self : MockStorage, key : String) -> String? {
  let res = self.entries.get(key)
  match self.on_get_hook {
    Some(hook) => hook(self, key, res)
    None => ()
  }
  res
}

///|
pub fn MockStorage::set_item(
  self : MockStorage,
  key : String,
  value : String,
) -> Bool {
  self.write_attempts = self.write_attempts + 1
  match self.fault {
    QuotaExceeded => return false
    FailAfterWrites(limit) => if self.write_successes >= limit { return false }
    FailOnKeyPrefix(prefix) => if key.has_prefix(prefix) { return false }
    NoFault => ()
  }
  match self.before_set_hook {
    Some(hook) => hook(self, key, value)
    None => ()
  }
  if self.quota_bytes > 0 {
    let prev_size = match self.entries.get(key) {
      Some(old) => key.length() + old.length()
      None => 0
    }
    let next_used = self.used_bytes() -
      prev_size +
      key.length() +
      value.length()
    if next_used > self.quota_bytes {
      return false
    }
  }
  self.entries[key] = value
  self.write_successes = self.write_successes + 1
  match self.on_set_hook {
    Some(hook) => hook(self, key, value)
    None => ()
  }
  true
}

///|
pub fn MockStorage::remove_item(self : MockStorage, key : String) -> Bool {
  self.entries.remove(key)
  true
}

///|
pub fn MockStorage::keys(self : MockStorage) -> Array[String] {
  let out : Array[String] = []
  for k, _ in self.entries {
    out.push(k)
  }
  out.sort()
  out
}

///|
/// Unified storage port allowing production world-slot code to run identically
/// against real browser `window.localStorage` and deterministic `MockStorage`.
pub(all) enum StoragePort {
  LiveBrowser
  Mock(MockStorage)
}

///|
pub fn StoragePort::get(self : StoragePort, key : String) -> String? {
  match self {
    LiveBrowser => browser_storage_get(key)
    Mock(m) => m.get_item(key)
  }
}

///|
pub fn StoragePort::set(
  self : StoragePort,
  key : String,
  value : String,
) -> Bool {
  match self {
    LiveBrowser => browser_storage_set(key, value)
    Mock(m) => m.set_item(key, value)
  }
}

///|
pub fn StoragePort::remove(self : StoragePort, key : String) -> Bool {
  match self {
    LiveBrowser => browser_storage_remove(key)
    Mock(m) => m.remove_item(key)
  }
}

///|
pub fn StoragePort::keys(self : StoragePort) -> Array[String] {
  match self {
    LiveBrowser => browser_storage_keys()
    Mock(m) => m.keys()
  }
}

///|
/// Helper to escape untrusted text/attribute values via `@web.escape_html`
/// (`&`, `<`, `>`, `"`, `'`).
pub fn html_escape(s : String) -> String {
  @web.escape_html(s)
}

///|
/// Parse a JSON array of strings safely.
pub fn parse_json_string_array(raw : String) -> Array[String] {
  let out : Array[String] = []
  let parsed = @json.parse(raw) catch { _ => return out }
  match parsed {
    Array(items) =>
      for item in items {
        match item {
          String(s) => out.push(s)
          _ => ()
        }
      }
    _ => ()
  }
  out.sort()
  out
}

///|
/// Pure MoonBit predicate for editable form-control DOM tag names.
pub fn is_input_tag_name(tag : String) -> Bool {
  let u = tag.to_upper()
  u == "INPUT" || u == "TEXTAREA" || u == "SELECT"
}

///|
fn is_ascii_ws(cu : Int32) -> Bool {
  cu == 32 || cu == 9 || cu == 10 || cu == 13 || cu == 12
}

///|
/// Pure MoonBit whitespace-delimited CSS class token lookup.
fn has_class_token(class_name : String, cls : String) -> Bool {
  let clen = cls.length()
  if clen == 0 {
    return false
  }
  let n = class_name.length()
  let mut i = 0
  while i < n {
    while i < n && is_ascii_ws(class_name.code_unit_at(i).to_int()) {
      i = i + 1
    }
    let start = i
    while i < n && !is_ascii_ws(class_name.code_unit_at(i).to_int()) {
      i = i + 1
    }
    if i - start == clen {
      let mut eq = true
      for j in 0..<clen {
        if class_name.code_unit_at(start + j) != cls.code_unit_at(j) {
          eq = false
          break
        }
      }
      if eq {
        return true
      }
    }
  }
  false
}

///|
/// Pure MoonBit CSS class token toggle returning `(next_class_name, changed)`.
fn toggle_class_token(
  class_name : String,
  cls : String,
  on : Bool,
) -> (String, Bool) {
  let clen = cls.length()
  if clen == 0 {
    return (class_name, false)
  }
  let has = has_class_token(class_name, cls)
  if on {
    if has {
      (class_name, false)
    } else if class_name.length() == 0 {
      (cls, true)
    } else {
      (class_name + " " + cls, true)
    }
  } else if !has {
    (class_name, false)
  } else {
    let n = class_name.length()
    let buf = StringBuilder(capacity=n)
    let mut i = 0
    let mut wrote = false
    while i < n {
      while i < n && is_ascii_ws(class_name.code_unit_at(i).to_int()) {
        i = i + 1
      }
      let start = i
      while i < n && !is_ascii_ws(class_name.code_unit_at(i).to_int()) {
        i = i + 1
      }
      let tlen = i - start
      if tlen > 0 {
        let mut is_target = tlen == clen
        if is_target {
          for j in 0..<clen {
            if class_name.code_unit_at(start + j) != cls.code_unit_at(j) {
              is_target = false
              break
            }
          }
        }
        if !is_target {
          if wrote {
            buf.write_char(' ')
          }
          for j in start..<i {
            buf.write_char(class_name.code_unit_at(j).to_int().unsafe_to_char())
          }
          wrote = true
        }
      }
    }
    (buf.to_string(), true)
  }
}

///|
pub fn is_browser() -> Bool {
  @web.is_browser()
}

///|
pub fn browser_storage_get(key : String) -> String? {
  if !@web.is_browser() {
    None
  } else {
    match @web.storage_read_tagged(key).strip_prefix("F:") {
      Some(v) => Some(v.to_owned())
      None => None
    }
  }
}

///|
pub fn browser_storage_set(key : String, value : String) -> Bool {
  if !@web.is_browser() {
    false
  } else {
    @web.storage_write_code(key, value) == 0
  }
}

///|
pub fn browser_storage_remove(key : String) -> Bool {
  if !@web.is_browser() {
    false
  } else {
    @web.storage_remove_code(key) == 0
  }
}

///|
/// Pure MoonBit iteration over browser `localStorage` keys delegated to `@web.storage_len` / `@web.storage_key`.
pub fn browser_storage_keys() -> Array[String] {
  if !@web.is_browser() {
    return []
  }
  let n = @web.storage_len()
  if n <= 0 {
    return []
  }
  let out : Array[String] = Array(capacity=n)
  for i in 0..<n {
    match @web.storage_key(i) {
      Some(k) => out.push(k)
      None => ()
    }
  }
  out.sort()
  out
}

///|
pub fn now_ms() -> Double {
  if @web.is_browser() {
    @web.now_ms()
  } else {
    0.0
  }
}

///|
pub fn random_f64() -> Double {
  if @web.is_browser() {
    raw_random_f64()
  } else {
    0.0
  }
}

///|
pub fn dom_get(id : String) -> DomEl? {
  if !@web.is_browser() || id.length() == 0 {
    return None
  }
  match dom_id_cache.get(id) {
    Some(w) => Some({ web_el: Some(w) })
    None => None
  }
}

///|
pub fn dom_create(tag : String) -> DomEl {
  if !@web.is_browser() {
    { web_el: None }
  } else {
    { web_el: @web.dom_create(tag) }
  }
}

///|
pub fn dom_body() -> DomEl {
  if !@web.is_browser() {
    return { web_el: None }
  }
  match dom_body_cache.val {
    Some(w) =>
      if @web.el_is_connected(w) {
        return { web_el: Some(w) }
      } else {
        @web.dom_release(w)
        dom_body_cache.val = None
      }
    None => ()
  }
  let res = @web.dom_body()
  dom_body_cache.val = res
  { web_el: res }
}

///|
pub fn dom_head() -> DomEl {
  if !@web.is_browser() {
    return { web_el: None }
  }
  match dom_head_cache.val {
    Some(w) =>
      if @web.el_is_connected(w) {
        return { web_el: Some(w) }
      } else {
        @web.dom_release(w)
        dom_head_cache.val = None
      }
    None => ()
  }
  let res = @web.dom_head()
  dom_head_cache.val = res
  { web_el: res }
}

///|
pub fn el_is_null(el : DomEl) -> Bool {
  el.web_el is None
}

///|
pub fn el_eq(a : DomEl, b : DomEl) -> Bool {
  match (a.web_el, b.web_el) {
    (Some(wa), Some(wb)) => @web.el_same(wa, wb)
    _ => false
  }
}

///|
pub fn el_parent(el : DomEl) -> DomEl {
  match el.web_el {
    Some(w) => { web_el: @web.el_parent(w) }
    None => { web_el: None }
  }
}

///|
fn el_to_raw_node(el : DomEl) -> RawNode {
  let id = el_get_id(el)
  if id.length() == 0 {
    raw_doc_get_node("")
  } else {
    raw_doc_get_node(id)
  }
}

///|
pub fn el_children_len(el : DomEl) -> Int32 {
  if el_is_null(el) || !@web.is_browser() {
    0
  } else {
    let n = el_to_raw_node(el)
    if raw_node_is_null(n) {
      0
    } else {
      raw_node_children_len(n)
    }
  }
}

///|
pub fn el_child_at(el : DomEl, idx : Int32) -> DomEl {
  if el_is_null(el) || !@web.is_browser() {
    return { web_el: None }
  }
  let n = el_to_raw_node(el)
  if raw_node_is_null(n) {
    return { web_el: None }
  }
  let c = raw_node_child_at(n, idx)
  if raw_node_is_null(c) {
    return { web_el: None }
  }
  let cid = raw_node_get_id(c)
  match dom_get(cid) {
    Some(d) => d
    None => { web_el: None }
  }
}

///|
pub fn el_query_selector(el : DomEl, sel : String) -> DomEl {
  if el_is_null(el) || !@web.is_browser() {
    return { web_el: None }
  }
  let n = el_to_raw_node(el)
  if raw_node_is_null(n) {
    return { web_el: None }
  }
  let q = raw_node_query_selector(n, sel)
  if raw_node_is_null(q) {
    return { web_el: None }
  }
  let qid = raw_node_get_id(q)
  match dom_get(qid) {
    Some(d) => d
    None => { web_el: None }
  }
}

///|
pub fn el_tag_name(el : DomEl) -> String {
  match el.web_el {
    Some(w) => @web.el_get_prop_str(w, "tagName")
    None => ""
  }
}

///|
pub fn el_get_id(el : DomEl) -> String {
  match el.web_el {
    Some(w) => @web.el_get_prop_str(w, "id")
    None => ""
  }
}

///|
pub fn el_append(parent : DomEl, child : DomEl) -> Unit {
  match (parent.web_el, child.web_el) {
    (Some(p), Some(c)) => ignore(@web.el_append_child(p, c))
    _ => ()
  }
}

///|
pub fn el_insert_before(parent : DomEl, child : DomEl, ref_el : DomEl) -> Unit {
  match (parent.web_el, child.web_el) {
    (Some(p), Some(c)) => ignore(@web.el_insert_before(p, c, ref_el.web_el))
    _ => ()
  }
}

///|
pub fn el_remove_child(parent : DomEl, child : DomEl) -> Unit {
  match (parent.web_el, child.web_el) {
    (Some(p), Some(c)) => ignore(@web.el_remove_child(p, c))
    _ => ()
  }
}

///|
pub fn el_set_id(el : DomEl, id : String) -> Unit {
  match el.web_el {
    Some(w) => ignore(@web.el_set_prop_str(w, "id", id))
    None => ()
  }
}

///|
pub fn el_set_class(el : DomEl, cls : String) -> Unit {
  match el.web_el {
    Some(w) => ignore(@web.el_set_class(w, cls))
    None => ()
  }
}

///|
pub fn el_toggle_class(el : DomEl, cls : String, on : Bool) -> Unit {
  match el.web_el {
    Some(w) => {
      let cur = @web.el_get_prop_str(w, "className")
      let (next, changed) = toggle_class_token(cur, cls, on)
      if changed {
        ignore(@web.el_set_class(w, next))
      }
    }
    None => ()
  }
}

///|
pub fn el_has_class(el : DomEl, cls : String) -> Bool {
  match el.web_el {
    Some(w) => has_class_token(@web.el_get_prop_str(w, "className"), cls)
    None => false
  }
}

///|
pub fn el_set_text(el : DomEl, txt : String) -> Unit {
  match el.web_el {
    Some(w) => ignore(@web.el_set_text(w, txt))
    None => ()
  }
}

///|
pub fn el_set_html(el : DomEl, html : String) -> Unit {
  match el.web_el {
    Some(w) => ignore(@web.el_set_prop_str(w, "innerHTML", html))
    None => ()
  }
}

///|
pub fn el_set_attr(el : DomEl, k : String, v : String) -> Unit {
  match el.web_el {
    Some(w) => ignore(@web.el_set_attr(w, k, v))
    None => ()
  }
}

///|
pub fn el_remove_attr(el : DomEl, k : String) -> Unit {
  match el.web_el {
    Some(w) => ignore(@web.el_remove_attr(w, k))
    None => ()
  }
}

///|
pub fn el_has_attr(el : DomEl, k : String) -> Bool {
  match el.web_el {
    Some(w) => @web.el_get_attr(w, k) is Some(_)
    None => false
  }
}

///|
pub fn el_get_attr(el : DomEl, k : String) -> String {
  match el.web_el {
    Some(w) => @web.el_get_attr(w, k).unwrap_or("")
    None => ""
  }
}

///|
pub fn el_get_value(el : DomEl) -> String {
  match el.web_el {
    Some(w) => @web.el_get_prop_str(w, "value")
    None => ""
  }
}

///|
pub fn el_set_value(el : DomEl, v : String) -> Unit {
  match el.web_el {
    Some(w) => ignore(@web.el_set_prop_str(w, "value", v))
    None => ()
  }
}

///|
pub fn el_set_style(el : DomEl, prop : String, val : String) -> Unit {
  if !el_is_null(el) && @web.is_browser() {
    let n = el_to_raw_node(el)
    if !raw_node_is_null(n) {
      raw_node_set_style(n, prop, val)
    }
  }
}

///|
pub fn el_focus(el : DomEl) -> Unit {
  match el.web_el {
    Some(w) => @web.el_focus(w)
    None => ()
  }
}

///|
pub fn el_blur(el : DomEl) -> Unit {
  match el.web_el {
    Some(w) => @web.el_blur(w)
    None => ()
  }
}

///|
pub fn el_click(el : DomEl) -> Unit {
  match el.web_el {
    Some(w) => @web.el_click(w)
    None => ()
  }
}

///|
pub fn el_on_click_capture(el : DomEl, capture : Bool, cb : () -> Bool) -> Unit {
  if !@web.is_browser() || el_is_null(el) {
    return
  }
  let node = el_to_raw_node(el)
  if raw_node_is_null(node) {
    return
  }
  raw_node_add_listener(node, "click", capture, fn(ev) {
    if cb() {
      raw_ev_prevent_default(ev)
      raw_ev_stop_immediate_propagation(ev)
    }
  })
}

///|
/// Pure MoonBit delegated click listener walking ancestors up to `el`
/// to locate the nearest element carrying `attr`.
pub fn el_on_click_attr(
  el : DomEl,
  attr : String,
  cb : (String) -> Unit,
) -> Unit {
  if !@web.is_browser() || el_is_null(el) {
    return
  }
  let container = el_to_raw_node(el)
  if raw_node_is_null(container) {
    return
  }
  raw_node_add_listener(container, "click", false, fn(ev) {
    let mut cur = raw_ev_target(ev)
    let mut hops = 0
    while !raw_node_is_null(cur) && hops < 64 {
      if raw_node_has_attr(cur, attr) {
        raw_ev_prevent_default(ev)
        raw_ev_stop_propagation(ev)
        cb(raw_node_get_attr(cur, attr))
        return
      }
      if raw_node_eq(cur, container) {
        return
      }
      cur = raw_node_parent(cur)
      hops = hops + 1
    }
  })
}

///|
/// Pure MoonBit delegated keyboard handler for `button.inv-slot` elements:
/// walks ancestors to find the slot button and computes its child index in MoonBit.
pub fn el_on_keydown_slot(
  el : DomEl,
  cb : (String, String, Bool, String, Int32) -> Bool,
) -> Unit {
  if !@web.is_browser() || el_is_null(el) {
    return
  }
  let container = el_to_raw_node(el)
  if raw_node_is_null(container) {
    return
  }
  raw_node_add_listener(container, "keydown", true, fn(ev) {
    let mut cur = raw_ev_target(ev)
    let mut hops = 0
    let mut found = false
    while !raw_node_is_null(cur) && hops < 64 {
      if raw_node_tag_name(cur).to_upper() == "BUTTON" &&
        raw_node_has_class(cur, "inv-slot") {
        found = true
        break
      }
      if raw_node_eq(cur, container) {
        break
      }
      cur = raw_node_parent(cur)
      hops = hops + 1
    }
    if !found {
      return
    }
    let parent = raw_node_parent(cur)
    let pid = if raw_node_is_null(parent) { "" } else { raw_node_get_id(parent) }
    let mut idx = -1
    if !raw_node_is_null(parent) {
      let n = raw_node_children_len(parent)
      for i in 0..<n {
        if raw_node_eq(raw_node_child_at(parent, i), cur) {
          idx = i
          break
        }
      }
    }
    if cb(
        raw_ev_code(ev),
        raw_ev_key(ev),
        raw_ev_shift_key(ev),
        pid,
        idx,
      ) {
      raw_ev_prevent_default(ev)
      raw_ev_stop_propagation(ev)
    }
  })
}

///|
/// Pure MoonBit child lookup + mousedown dispatch on a slot button.
pub fn dispatch_slot_mousedown(
  parent_id : String,
  idx : Int32,
  shift : Bool,
) -> Bool {
  if !@web.is_browser() || idx < 0 {
    return false
  }
  let parent = raw_doc_get_node(parent_id)
  if raw_node_is_null(parent) {
    return false
  }
  if idx >= raw_node_children_len(parent) {
    return false
  }
  let btn = raw_node_child_at(parent, idx)
  if raw_node_is_null(btn) {
    false
  } else {
    let _ = raw_node_dispatch_mousedown(btn, 0, shift)
    true
  }
}

///|
/// Pure MoonBit focus restoration chain: same index -> last child -> first slot in screen.
pub fn focus_slot_or_fallback(
  parent_id : String,
  idx : Int32,
  screen_id : String,
) -> Bool {
  if !@web.is_browser() {
    return false
  }
  let mut target : RawNode? = None
  let parent = raw_doc_get_node(parent_id)
  if !raw_node_is_null(parent) {
    let n = raw_node_children_len(parent)
    if idx >= 0 && idx < n {
      let c = raw_node_child_at(parent, idx)
      if !raw_node_is_null(c) {
        target = Some(c)
      }
    }
    if target is None && n > 0 {
      let last = raw_node_child_at(parent, n - 1)
      if !raw_node_is_null(last) {
        target = Some(last)
      }
    }
  }
  if target is None && screen_id.length() > 0 {
    let sc = raw_doc_get_node(screen_id)
    if !raw_node_is_null(sc) {
      let q = raw_node_query_selector(sc, "button.inv-slot")
      if !raw_node_is_null(q) {
        target = Some(q)
      }
    }
  }
  match target {
    Some(btn) => {
      raw_node_focus(btn)
      true
    }
    None => false
  }
}

///|
pub fn win_on_keydown(
  capture : Bool,
  cb : (String, String, Bool, Bool, Bool, Bool, Bool) -> Bool,
) -> Unit {
  if !@web.is_browser() {
    return
  }
  raw_win_add_listener("keydown", capture, fn(ev) {
    if cb(
        raw_ev_code(ev),
        raw_ev_key(ev),
        raw_ev_repeat(ev),
        raw_ev_shift_key(ev),
        raw_ev_ctrl_key(ev),
        raw_ev_meta_key(ev),
        raw_ev_alt_key(ev),
      ) {
      raw_ev_prevent_default(ev)
      raw_ev_stop_immediate_propagation(ev)
    }
  })
}

///|
pub fn win_on_keyup(capture : Bool, cb : (String, String) -> Unit) -> Unit {
  if !@web.is_browser() {
    return
  }
  raw_win_add_listener("keyup", capture, fn(ev) {
    cb(raw_ev_code(ev), raw_ev_key(ev))
  })
}

///|
pub fn el_on_mousedown_capture(el : DomEl, cb : (Int32, Bool) -> Bool) -> Unit {
  if !@web.is_browser() || el_is_null(el) {
    return
  }
  let node = el_to_raw_node(el)
  if raw_node_is_null(node) {
    return
  }
  raw_node_add_listener(node, "mousedown", true, fn(ev) {
    if cb(raw_ev_button(ev), raw_ev_shift_key(ev)) {
      raw_ev_prevent_default(ev)
      raw_ev_stop_immediate_propagation(ev)
    }
  })
}

///|
pub fn win_on_blur(cb : () -> Unit) -> Unit {
  if @web.is_browser() {
    raw_win_add_listener("blur", false, fn(_ev) { cb() })
  }
}

///|
pub fn doc_on_visibility_hidden(cb : () -> Unit) -> Unit {
  if @web.is_browser() {
    raw_doc_add_listener("visibilitychange", true, fn(_ev) {
      if raw_doc_visibility_state() == "hidden" {
        cb()
      }
    })
  }
}

///|
pub fn win_on_pagehide(cb : () -> Unit) -> Unit {
  if @web.is_browser() {
    raw_win_add_listener("pagehide", true, fn(_ev) { cb() })
  }
}

///|
pub fn win_on_beforeunload(cb : () -> Unit) -> Unit {
  if @web.is_browser() {
    raw_win_add_listener("beforeunload", true, fn(_ev) { cb() })
  }
}

///|
pub fn win_on_storage(cb : (String) -> Unit) -> Unit {
  if @web.is_browser() {
    let _ = @web.window_on_storage(fn(key, _new_val) { cb(key) })
  }
}

///|
pub fn win_set_interval(ms : Int32, cb : () -> Unit) -> Unit {
  if @web.is_browser() {
    raw_win_set_interval(ms, cb)
  }
}

///|
pub fn win_set_timeout(ms : Int32, cb : () -> Unit) -> Unit {
  if @web.is_browser() {
    let _ = @web.set_timeout(cb, ms)
  }
}

///|
pub fn win_request_animation_frame(cb : () -> Unit) -> Unit {
  if @web.is_browser() {
    let _ = @web.request_animation_frame(fn(_) { cb() })
  }
}

///|
pub fn win_queue_microtask(cb : () -> Unit) -> Unit {
  if @web.is_browser() {
    @web.queue_microtask(cb)
  }
}

///|
/// Runs `cb` under an exclusive cross-tab browser Web Lock named `name` via
/// `@web.web_lock_request` when `navigator.locks` is available; falls back to
/// running `cb` synchronously on non-browser targets or environments without Web Locks (`SCG-001`).
pub fn with_web_lock(name : String, cb : () -> Unit) -> Unit {
  if !@web.is_browser() {
    cb()
    return
  }
  let _ = @web.web_lock_request(name, fn(res) {
    match res {
      Ok(_) => cb()
      Err(@web.UnsupportedTarget(_)) => cb()
      Err(_) => ()
    }
  })
}

///|
pub fn active_tag_is_input() -> Bool {
  if !@web.is_browser() {
    return false
  }
  match @web.doc_active_element() {
    Some(w) => {
      let result = is_input_tag_name(@web.el_get_prop_str(w, "tagName"))
      @web.dom_release(w)
      result
    }
    None => false
  }
}

///|
pub fn pointer_locked() -> Bool {
  if @web.is_browser() {
    raw_pointer_locked()
  } else {
    false
  }
}

///|
pub fn host_load_world_json(json : String) -> Bool {
  if @web.is_browser() {
    raw_host_load_world_json(json)
  } else {
    false
  }
}

///|
pub fn host_enter_world(request_lock : Bool) -> Unit {
  if @web.is_browser() {
    raw_host_enter_world(request_lock)
  }
}

///|
pub fn host_stream_all() -> Unit {
  if @web.is_browser() {
    raw_host_stream_all()
  }
}

///|
pub fn host_open_screen(name : String, x : Int32, y : Int32, z : Int32) -> Unit {
  if @web.is_browser() {
    raw_host_open_screen(name, x, y, z)
  }
}

///|
pub fn host_close_screen() -> Unit {
  if @web.is_browser() {
    raw_host_close_screen()
  }
}

///|
pub fn host_audio_muted() -> Bool {
  if @web.is_browser() {
    raw_host_audio_muted()
  } else {
    false
  }
}

///|
/// JSON file download delegated to `@web.blob_download_json`.
pub fn trigger_json_download(filename : String, content : String) -> Bool {
  if !@web.is_browser() {
    return false
  }
  @web.blob_download_json(filename, content)
}

///|
pub fn expose_bridge(name : String, fn_ref : (String) -> String) -> Unit {
  if @web.is_browser() {
    raw_expose_bridge(name, fn_ref)
  }
}

///|
pub fn expose_async_bridge(
  name : String,
  fn_ref : (String, (String) -> Unit) -> Unit,
) -> Unit {
  if @web.is_browser() {
    raw_expose_async_bridge(name, fn_ref)
  }
}

///|
pub fn expose_bytes_bridge(
  name : String,
  fn_ref : (Bytes, String, (String) -> Unit) -> Unit,
) -> Unit {
  if @web.is_browser() {
    raw_expose_bytes_bridge(name, fn_ref)
  }
}

///|
pub fn expose_export_bridge(
  name : String,
  fn_ref : (String, (String, Bytes) -> Unit) -> Unit,
) -> Unit {
  if @web.is_browser() {
    raw_expose_export_bridge(name, fn_ref)
  }
}

///|
pub fn trigger_bytes_download(
  filename : String,
  mime : String,
  data : Bytes,
) -> Bool {
  if !@web.is_browser() {
    return false
  }
  raw_trigger_bytes_download(filename, mime, data)
}

///|
pub fn remove_dom_listener(id : Int32) -> Unit {
  if @web.is_browser() && id > 0 {
    raw_remove_listener_h(id)
  }
}

///|
pub fn active_dom_listener_count() -> Int32 {
  if @web.is_browser() {
    raw_active_listener_count()
  } else {
    0
  }
}

///|
pub fn win_set_interval_handle(ms : Int32, cb : () -> Unit) -> Int32 {
  if @web.is_browser() {
    raw_win_set_interval_h(ms, cb)
  } else {
    0
  }
}

///|
pub fn clear_win_interval(id : Int32) -> Unit {
  if @web.is_browser() && id > 0 {
    raw_win_clear_interval_h(id)
  }
}

///|
pub fn active_win_interval_count() -> Int32 {
  if @web.is_browser() {
    raw_active_interval_count()
  } else {
    0
  }
}

///|
pub fn el_set_inert(el : DomEl, inert : Bool) -> Unit {
  if !el_is_null(el) && @web.is_browser() {
    let n = el_to_raw_node(el)
    if !raw_node_is_null(n) {
      raw_node_set_inert(n, inert)
    }
  }
}

///|
pub fn active_element_id() -> String {
  if !@web.is_browser() {
    return ""
  }
  match @web.doc_active_element() {
    Some(w) => {
      let id = @web.el_get_prop_str(w, "id")
      @web.dom_release(w)
      id
    }
    None => ""
  }
}

///|
pub fn active_element_is_editable() -> Bool {
  if @web.is_browser() {
    raw_active_element_is_editable()
  } else {
    false
  }
}

///|
pub fn el_on_click_capture_handle(
  el : DomEl,
  capture : Bool,
  cb : () -> Bool,
) -> Int32 {
  if !@web.is_browser() || el_is_null(el) {
    return 0
  }
  let node = el_to_raw_node(el)
  if raw_node_is_null(node) {
    return 0
  }
  raw_node_add_listener_h(node, "click", capture, fn(ev) {
    if cb() {
      raw_ev_prevent_default(ev)
      raw_ev_stop_immediate_propagation(ev)
    }
  })
}

///|
pub fn el_on_click_attr_handle(
  el : DomEl,
  attr : String,
  cb : (String) -> Unit,
) -> Int32 {
  if !@web.is_browser() || el_is_null(el) {
    return 0
  }
  let container = el_to_raw_node(el)
  if raw_node_is_null(container) {
    return 0
  }
  raw_node_add_listener_h(container, "click", false, fn(ev) {
    let mut cur = raw_ev_target(ev)
    let mut hops = 0
    while !raw_node_is_null(cur) && hops < 64 {
      if raw_node_has_attr(cur, attr) {
        raw_ev_prevent_default(ev)
        raw_ev_stop_propagation(ev)
        cb(raw_node_get_attr(cur, attr))
        return
      }
      if raw_node_eq(cur, container) {
        return
      }
      cur = raw_node_parent(cur)
      hops = hops + 1
    }
  })
}

///|
pub fn win_on_click_id_capture_handle(cb : (String) -> Bool) -> Int32 {
  if !@web.is_browser() {
    return 0
  }
  raw_win_add_listener_h("click", true, fn(ev) {
    let mut cur = raw_ev_target(ev)
    let mut hops = 0
    while !raw_node_is_null(cur) && hops < 16 {
      let id = raw_node_get_id(cur)
      if id.length() > 0 {
        if cb(id) {
          raw_ev_prevent_default(ev)
          raw_ev_stop_immediate_propagation(ev)
        }
        return
      }
      cur = raw_node_parent(cur)
      hops = hops + 1
    }
  })
}

///|
pub fn doc_on_focusin_handle(cb : (String, String) -> Unit) -> Int32 {
  if !@web.is_browser() {
    return 0
  }
  raw_doc_add_listener_h("focusin", true, fn(ev) {
    let target = raw_ev_target(ev)
    if !raw_node_is_null(target) {
      cb(raw_node_get_id(target), raw_node_tag_name(target))
    }
  })
}

///|
pub fn el_on_keydown_slot_handle(
  el : DomEl,
  cb : (String, String, Bool, String, Int32) -> Bool,
) -> Int32 {
  if !@web.is_browser() || el_is_null(el) {
    return 0
  }
  let container = el_to_raw_node(el)
  if raw_node_is_null(container) {
    return 0
  }
  raw_node_add_listener_h(container, "keydown", true, fn(ev) {
    let mut cur = raw_ev_target(ev)
    let mut hops = 0
    let mut found = false
    while !raw_node_is_null(cur) && hops < 64 {
      if raw_node_tag_name(cur).to_upper() == "BUTTON" &&
        raw_node_has_class(cur, "inv-slot") {
        found = true
        break
      }
      if raw_node_eq(cur, container) {
        break
      }
      cur = raw_node_parent(cur)
      hops = hops + 1
    }
    if !found {
      return
    }
    let parent = raw_node_parent(cur)
    let pid = if raw_node_is_null(parent) { "" } else { raw_node_get_id(parent) }
    let mut idx = -1
    if !raw_node_is_null(parent) {
      let n = raw_node_children_len(parent)
      for i in 0..<n {
        if raw_node_eq(raw_node_child_at(parent, i), cur) {
          idx = i
          break
        }
      }
    }
    if cb(
        raw_ev_code(ev),
        raw_ev_key(ev),
        raw_ev_shift_key(ev),
        pid,
        idx,
      ) {
      raw_ev_prevent_default(ev)
      raw_ev_stop_propagation(ev)
    }
  })
}

///|
pub fn el_on_mousedown_capture_handle(
  el : DomEl,
  cb : (Int32, Bool) -> Bool,
) -> Int32 {
  if !@web.is_browser() || el_is_null(el) {
    return 0
  }
  let node = el_to_raw_node(el)
  if raw_node_is_null(node) {
    return 0
  }
  raw_node_add_listener_h(node, "mousedown", true, fn(ev) {
    if cb(raw_ev_button(ev), raw_ev_shift_key(ev)) {
      raw_ev_prevent_default(ev)
      raw_ev_stop_immediate_propagation(ev)
    }
  })
}

///|
/// Registers a removable window-capture/bubble `keydown` listener.
/// Callback returns a bitmask: `1` = `preventDefault`, `2` = `stopImmediatePropagation`, `3` = both.
pub fn win_on_keydown_handle(
  capture : Bool,
  cb : (String, String, Bool, Bool, Bool, Bool, Bool, Bool) -> Int32,
) -> Int32 {
  if !@web.is_browser() {
    return 0
  }
  raw_win_add_listener_h("keydown", capture, fn(ev) {
    let flags = cb(
      raw_ev_code(ev),
      raw_ev_key(ev),
      raw_ev_repeat(ev),
      raw_ev_shift_key(ev),
      raw_ev_ctrl_key(ev),
      raw_ev_meta_key(ev),
      raw_ev_alt_key(ev),
      raw_ev_is_composing(ev),
    )
    if (flags & 1) != 0 {
      raw_ev_prevent_default(ev)
    }
    if (flags & 2) != 0 {
      raw_ev_stop_immediate_propagation(ev)
    }
  })
}

///|
pub fn win_on_keyup_handle(
  capture : Bool,
  cb : (String, String) -> Unit,
) -> Int32 {
  if !@web.is_browser() {
    return 0
  }
  raw_win_add_listener_h("keyup", capture, fn(ev) {
    cb(raw_ev_code(ev), raw_ev_key(ev))
  })
}

///|
pub fn win_on_blur_handle(cb : () -> Unit) -> Int32 {
  if @web.is_browser() {
    raw_win_add_listener_h("blur", false, fn(_ev) { cb() })
  } else {
    0
  }
}

///|
pub fn win_on_focus_handle(cb : () -> Unit) -> Int32 {
  if @web.is_browser() {
    raw_win_add_listener_h("focus", false, fn(_ev) { cb() })
  } else {
    0
  }
}

///|
pub fn doc_on_visibility_change_handle(cb : (Bool) -> Unit) -> Int32 {
  if @web.is_browser() {
    raw_doc_add_listener_h("visibilitychange", true, fn(_ev) {
      cb(raw_doc_visibility_state() == "hidden")
    })
  } else {
    0
  }
}

///|
pub fn win_on_pagehide_handle(cb : () -> Unit) -> Int32 {
  if @web.is_browser() {
    raw_win_add_listener_h("pagehide", true, fn(_ev) { cb() })
  } else {
    0
  }
}

///|
pub fn win_on_beforeunload_handle(cb : () -> Unit) -> Int32 {
  if @web.is_browser() {
    raw_win_add_listener_h("beforeunload", true, fn(_ev) { cb() })
  } else {
    0
  }
}

///|
pub fn win_on_storage_handle(cb : (String) -> Unit) -> Int32 {
  if @web.is_browser() {
    @web.window_on_storage(fn(key, _new_val) { cb(key) })
  } else {
    0
  }
}

///|
pub fn remove_win_storage_listener(id : Int32) -> Unit {
  if @web.is_browser() && id > 0 {
    @web.window_remove_listener(id)
  }
}

///|
pub fn host_sync_loaded_world(
  seed : String,
  mode : String,
  difficulty : String,
  yaw : Double,
  pitch : Double,
  world_hash_hex : String,
) -> Unit {
  if @web.is_browser() {
    raw_host_sync_loaded_world(seed, mode, difficulty, yaw, pitch, world_hash_hex)
  }
}

///|
pub fn host_unlock_audio_gesture() -> Unit {
  if @web.is_browser() {
    raw_host_unlock_audio_gesture()
  }
}

///|
pub fn host_show_pause_overlay(as_title : Bool) -> Unit {
  if @web.is_browser() {
    raw_host_show_pause_overlay(as_title)
  }
}

///|
pub fn host_is_playing() -> Bool {
  if @web.is_browser() {
    raw_host_is_playing()
  } else {
    false
  }
}

///|
pub fn host_is_session_active() -> Bool {
  if @web.is_browser() {
    raw_host_is_session_active()
  } else {
    false
  }
}

///|
pub fn host_set_session_active(active : Bool) -> Unit {
  if @web.is_browser() {
    raw_host_set_session_active(active)
  }
}

///|
pub fn host_clear_held_keys() -> Unit {
  if @web.is_browser() {
    raw_host_clear_held_keys()
  }
}

///|
pub fn host_sync_resume_button(has_saved : Bool) -> Unit {
  if @web.is_browser() {
    raw_host_sync_resume_button(has_saved)
  }
}

///|
pub fn host_is_container_open() -> Bool {
  if @web.is_browser() {
    raw_host_is_container_open()
  } else {
    false
  }
}

///|
pub fn host_request_pointer_lock() -> Unit {
  if @web.is_browser() {
    raw_host_request_pointer_lock()
  }
}

///|
pub fn host_exit_pointer_lock() -> Unit {
  if @web.is_browser() {
    raw_host_exit_pointer_lock()
  }
}

///|
pub fn host_apply_settings(settings_json : String) -> Unit {
  if @web.is_browser() {
    raw_host_apply_settings(settings_json)
  }
}
