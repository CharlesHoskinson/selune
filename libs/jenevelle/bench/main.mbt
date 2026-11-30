///|
/// Reproducible performance benchmark exports (`hoskinson/jenevelle/bench`)
/// compiled with `--target js --release` for Node ESM and live visible Chromium profiling.
/// Every benchmark emits deterministic integrity checksums so optimizations are strictly
/// verified semantics-preserving across rounds.

///|
priv struct CountingHost {
  inner : @web.TestHost
  mut insert_before_calls : Int
  mut set_attr_calls : Int
  mut remove_attr_calls : Int
  mut set_text_calls : Int
}

///|
fn CountingHost::new() -> CountingHost {
  {
    inner: @web.TestHost::new(),
    insert_before_calls: 0,
    set_attr_calls: 0,
    remove_attr_calls: 0,
    set_text_calls: 0,
  }
}

///|
fn CountingHost::reset_counters(self : CountingHost) -> Unit {
  self.insert_before_calls = 0
  self.set_attr_calls = 0
  self.remove_attr_calls = 0
  self.set_text_calls = 0
}

///|
impl @web.Host for CountingHost with host_id(self) {
  @web.Host::host_id(self.inner)
}

///|
impl @web.Host for CountingHost with create_element(self, tag) {
  @web.Host::create_element(self.inner, tag)
}

///|
impl @web.Host for CountingHost with create_text(self, text) {
  @web.Host::create_text(self.inner, text)
}

///|
impl @web.Host for CountingHost with set_text(self, node, text) {
  self.set_text_calls += 1
  @web.Host::set_text(self.inner, node, text)
}

///|
impl @web.Host for CountingHost with set_attr(self, node, name, value) {
  self.set_attr_calls += 1
  @web.Host::set_attr(self.inner, node, name, value)
}

///|
impl @web.Host for CountingHost with remove_attr(self, node, name) {
  self.remove_attr_calls += 1
  @web.Host::remove_attr(self.inner, node, name)
}

///|
impl @web.Host for CountingHost with set_property_str(self, node, prop, value) {
  @web.Host::set_property_str(self.inner, node, prop, value)
}

///|
impl @web.Host for CountingHost with set_property_bool(self, node, prop, value) {
  @web.Host::set_property_bool(self.inner, node, prop, value)
}

///|
impl @web.Host for CountingHost with append_child(self, parent, child) {
  @web.Host::append_child(self.inner, parent, child)
}

///|
impl @web.Host for CountingHost with insert_before(
  self,
  parent,
  child,
  ref_child,
) {
  self.insert_before_calls += 1
  @web.Host::insert_before(self.inner, parent, child, ref_child)
}

///|
impl @web.Host for CountingHost with remove_child(self, parent, child) {
  @web.Host::remove_child(self.inner, parent, child)
}

///|
impl @web.Host for CountingHost with release_node(self, node) {
  @web.Host::release_node(self.inner, node)
}

///|
impl @web.Host for CountingHost with focus(self, node) {
  @web.Host::focus(self.inner, node)
}

///|
impl @web.Host for CountingHost with blur(self, node) {
  @web.Host::blur(self.inner, node)
}

///|
impl @web.Host for CountingHost with set_selection(
  self,
  node,
  start,
  end,
  direction,
) {
  @web.Host::set_selection(self.inner, node, start, end, direction)
}

///|
impl @web.Host for CountingHost with scroll_into_view(self, node) {
  @web.Host::scroll_into_view(self.inner, node)
}

///|
impl @web.Host for CountingHost with measure(self, node) {
  @web.Host::measure(self.inner, node)
}

///|
impl @web.Host for CountingHost with show_modal(self, node) {
  @web.Host::show_modal(self.inner, node)
}

///|
impl @web.Host for CountingHost with close_dialog(self, node) {
  @web.Host::close_dialog(self.inner, node)
}

///|
impl @web.Host for CountingHost with show_popover(self, node) {
  @web.Host::show_popover(self.inner, node)
}

///|
impl @web.Host for CountingHost with hide_popover(self, node) {
  @web.Host::hide_popover(self.inner, node)
}

///|
impl @web.Host for CountingHost with get_text(self, node) {
  @web.Host::get_text(self.inner, node)
}

///|
impl @web.Host for CountingHost with get_attr(self, node, name) {
  @web.Host::get_attr(self.inner, node, name)
}

///|
impl @web.Host for CountingHost with attr_names(self, node) {
  @web.Host::attr_names(self.inner, node)
}

///|
impl @web.Host for CountingHost with get_property_str(self, node, prop) {
  @web.Host::get_property_str(self.inner, node, prop)
}

///|
impl @web.Host for CountingHost with get_property_bool(self, node, prop) {
  @web.Host::get_property_bool(self.inner, node, prop)
}

///|
impl @web.Host for CountingHost with get_selection(self, node) {
  @web.Host::get_selection(self.inner, node)
}

///|
impl @web.Host for CountingHost with node_tag(self, node) {
  @web.Host::node_tag(self.inner, node)
}

///|
impl @web.Host for CountingHost with children_of(self, node) {
  @web.Host::children_of(self.inner, node)
}

///|
impl @web.Host for CountingHost with parent_of(self, node) {
  @web.Host::parent_of(self.inner, node)
}

///|
impl @web.Host for CountingHost with is_connected(self, node) {
  @web.Host::is_connected(self.inner, node)
}

///|
impl @web.Host for CountingHost with focused_node(self) {
  @web.Host::focused_node(self.inner)
}

///|
impl @web.Host for CountingHost with mark_root(self, node) {
  @web.Host::mark_root(self.inner, node)
}

///|
impl @web.Host for CountingHost with discover_children(self, parent) {
  @web.Host::discover_children(self.inner, parent)
}

///|
impl @web.Host for CountingHost with add_listener(
  self,
  node,
  event_name,
  capture,
  passive,
  cb,
) {
  @web.Host::add_listener(self.inner, node, event_name, capture, passive, cb)
}

///|
impl @web.Host for CountingHost with add_delegated_listener(
  self,
  root,
  event_name,
  passive,
  cb,
) {
  @web.Host::add_delegated_listener(self.inner, root, event_name, passive, cb)
}

///|
impl @web.Host for CountingHost with add_global_listener(
  self,
  event_name,
  capture,
  passive,
  cb,
) {
  @web.Host::add_global_listener(self.inner, event_name, capture, passive, cb)
}

///|
impl @web.Host for CountingHost with remove_listener(self, listener_id) {
  @web.Host::remove_listener(self.inner, listener_id)
}

///|
fn make_keyed_list_vnodes(
  keys : Array[String],
  labels : Array[String],
) -> Array[@web.VNode[Unit]] {
  let out : Array[@web.VNode[Unit]] = []
  for i = 0; i < keys.length(); i = i + 1 {
    let k = keys[i]
    out.push(
      @web.vel(
        "li",
        key=Some(k),
        attrs=[("id", "row-" + k), ("class", "item"), ("data-key", k)],
        children=[@web.vtext(labels[i])],
      ),
    )
  }
  out
}

///|
fn child_keys_checksum(host : @web.TestHost, parent : @web.NodeId) -> String {
  let buf = StringBuilder()
  match @web.Host::children_of(host, parent) {
    Ok(kids) =>
      for c in kids {
        match host.attr(c, "data-key") {
          Some(k) => {
            buf.write_string(k)
            buf.write_char(',')
          }
          None => ()
        }
      }
    Err(_) => ()
  }
  @web.fnv1a_hex8(buf.to_string())
}

///|
/// 1. 1,000-item keyed VDOM reconcile benchmark on TestHost (CountingHost):
///    mount -> shift-right-by-1 -> reverse -> partial swap/insert/delete -> steady patch.
#export_name("bench_vdom_keyed_reorder")
pub fn bench_vdom_keyed_reorder(n : Int) -> String {
  let count = if n < 10 { 10 } else { n }
  let host = CountingHost::new()
  let ul = match @web.Host::create_element(host, "ul") {
    Ok(id) => id
    Err(_) => return "{\"ok\":false}"
  }
  let ctx : @web.ReconcileContext[Unit] = @web.ReconcileContext::noop()
  let keys0 : Array[String] = []
  let labels0 : Array[String] = []
  for i = 0; i < count; i = i + 1 {
    let ks = "k" + i.to_string()
    keys0.push(ks)
    labels0.push("Row " + i.to_string())
  }
  let v0 = make_keyed_list_vnodes(keys0, labels0)
  let (m0, _) = match @web.reconcile_children(host, ul, [], v0, ctx) {
    Ok(r) => r
    Err(_) => return "{\"ok\":false,\"phase\":\"mount\"}"
  }
  // Phase A: Shift-right-by-1 ([n-1, 0, 1, ..., n-2]) — mathematically requires 1 move!
  let keys_shift : Array[String] = []
  let labels_shift : Array[String] = []
  keys_shift.push(keys0[count - 1])
  labels_shift.push(labels0[count - 1])
  for i = 0; i < count - 1; i = i + 1 {
    keys_shift.push(keys0[i])
    labels_shift.push(labels0[i])
  }
  let v_shift = make_keyed_list_vnodes(keys_shift, labels_shift)
  host.reset_counters()
  let (m1, d1) = match @web.reconcile_children(host, ul, m0, v_shift, ctx) {
    Ok(r) => r
    Err(_) => return "{\"ok\":false,\"phase\":\"shift\"}"
  }
  let shift_moves = host.insert_before_calls
  let h1 = child_keys_checksum(host.inner, ul)

  // Phase B: Reverse ([n-2, ..., 0, n-1])
  let keys_rev : Array[String] = []
  let labels_rev : Array[String] = []
  let mut ri = count - 1
  while ri >= 0 {
    keys_rev.push(keys_shift[ri])
    labels_rev.push(labels_shift[ri])
    ri -= 1
  }
  let v_rev = make_keyed_list_vnodes(keys_rev, labels_rev)
  host.reset_counters()
  let (m2, d2) = match @web.reconcile_children(host, ul, m1, v_rev, ctx) {
    Ok(r) => r
    Err(_) => return "{\"ok\":false,\"phase\":\"reverse\"}"
  }
  let rev_moves = host.insert_before_calls
  let h2 = child_keys_checksum(host.inner, ul)

  // Phase C: Partial delete (drop every 10th) + insert (10% new) + 5 swaps
  let keys_part : Array[String] = []
  let labels_part : Array[String] = []
  let mut new_seq = 0
  for i = 0; i < count; i = i + 1 {
    if i % 10 == 0 {
      let nk = "new" + new_seq.to_string()
      new_seq += 1
      keys_part.push(nk)
      labels_part.push("New " + nk)
    } else {
      keys_part.push(keys_rev[i])
      labels_part.push(labels_rev[i])
    }
  }
  let plen = keys_part.length()
  for s = 0; s < 5 && s * 2 + 1 < plen; s = s + 1 {
    let a = s * 2
    let b = plen - 1 - s * 2
    if a < b {
      let tk = keys_part[a]
      keys_part[a] = keys_part[b]
      keys_part[b] = tk
      let tl = labels_part[a]
      labels_part[a] = labels_part[b]
      labels_part[b] = tl
    }
  }
  let v_part = make_keyed_list_vnodes(keys_part, labels_part)
  host.reset_counters()
  let (m3, d3) = match @web.reconcile_children(host, ul, m2, v_part, ctx) {
    Ok(r) => r
    Err(_) => return "{\"ok\":false,\"phase\":\"partial\"}"
  }
  let part_moves = host.insert_before_calls
  let h3 = child_keys_checksum(host.inner, ul)

  // Phase D: Steady patch (identical order, attrs, and text — should be 0 DOM moves/writes!)
  host.reset_counters()
  let (m4, d4) = match @web.reconcile_children(host, ul, m3, v_part, ctx) {
    Ok(r) => r
    Err(_) => return "{\"ok\":false,\"phase\":\"steady\"}"
  }
  let steady_moves = host.insert_before_calls
  let steady_attr_writes = host.set_attr_calls + host.remove_attr_calls
  let steady_text_writes = host.set_text_calls
  let h4 = child_keys_checksum(host.inner, ul)

  // Cleanup
  for mc in m4 {
    @web.unmount_mounted_node(host, mc, ctx)
  }
  ignore(@web.Host::release_node(host, ul))

  let checksum = @web.fnv1a_hex8(h1 + ":" + h2 + ":" + h3 + ":" + h4)
  "{\"ok\":true,\"checksum\":\"" +
  checksum +
  "\",\"shift_moves\":" +
  shift_moves.to_string() +
  ",\"rev_moves\":" +
  rev_moves.to_string() +
  ",\"part_moves\":" +
  part_moves.to_string() +
  ",\"steady_moves\":" +
  steady_moves.to_string() +
  ",\"steady_attr_writes\":" +
  steady_attr_writes.to_string() +
  ",\"steady_text_writes\":" +
  steady_text_writes.to_string() +
  ",\"kept_sum\":" +
  (d1.kept + d2.kept + d3.kept + d4.kept).to_string() +
  "}"
}

///|
fn build_ssr_tree(n : Int) -> @web.VNode[Unit] {
  let cards : Array[@web.VNode[Unit]] = []
  let items = if n < 4 { 4 } else { n / 4 }
  for i = 0; i < items; i = i + 1 {
    let s = i.to_string()
    let title = if i % 7 == 0 {
      "Item <" + s + "> & \"quoted\""
    } else {
      "Card Title Number " + s
    }
    cards.push(
      @web.vel(
        "article",
        attrs=[("id", "card-" + s), ("class", "card shadow"), ("data-idx", s)],
        children=[
          @web.vel(
            "a",
            attrs=[
              ("href", "https://selune.example/items/" + s + "?tab=details"),
              ("class", "card-link"),
            ],
            children=[@web.vtext(title)],
          ),
          @web.vel(
            "img",
            attrs=[
              ("src", "/assets/img-" + s + ".png"),
              ("alt", "Preview " + s),
              ("width", "120"),
            ],
          ),
          @web.vel("br"),
        ],
      ),
    )
  }
  @web.vel("section", attrs=[("id", "ssr-bench-root"), ("class", "grid")], children=cards)
}

///|
/// 2. 1,000-element HtmlServer::render_vnode_to_html benchmark.
#export_name("bench_ssr_render")
pub fn bench_ssr_render(n : Int) -> String {
  let tree = build_ssr_tree(n)
  match @web.render_vnode_to_html(tree) {
    Ok(html) =>
      "{\"ok\":true,\"len\":" +
      html.length().to_string() +
      ",\"checksum\":\"" +
      @web.fnv1a_hex8(html) +
      "\"}"
    Err(_) => "{\"ok\":false}"
  }
}

///|
/// 3. 10,000 safety validation + HTML/script escaping calls benchmark.
#export_name("bench_safety_validate")
pub fn bench_safety_validate(n : Int) -> String {
  let mut acc : UInt = 0x811c9dc5U
  let mut valid_cnt = 0
  let mut reject_cnt = 0
  for i = 0; i < n; i = i + 1 {
    let r1 = @web.validate_element_attr("div", "class", "card active")
    let r2 = @web.validate_element_attr("a", "href", "https://selune.example/docs/intro")
    let r3 = @web.validate_element_attr("img", "src", "/assets/logo.png")
    let r4 = @web.validate_element_attr("button", "onclick", "alert(1)")
    let r5 = @web.validate_element_attr("a", "href", "javascript:void(0)")
    if r1 is Ok(_) { valid_cnt += 1 }
    if r2 is Ok(_) { valid_cnt += 1 }
    if r3 is Ok(_) { valid_cnt += 1 }
    if r4 is Err(_) { reject_cnt += 1 }
    if r5 is Err(_) { reject_cnt += 1 }
    let t = if i % 10 == 0 {
      @web.escape_html_text("Hello <world> & friends")
    } else {
      @web.escape_html_text("Plain safe heading text without special chars")
    }
    let a = if i % 10 == 0 {
      @web.escape_html_attr("val=\"quoted\" & 'single'")
    } else {
      @web.escape_html_attr("plain-attribute-value-12345")
    }
    let j = if i % 10 == 0 {
      @web.escape_script_json("{\"k\":\"</script>\"}")
    } else {
      @web.escape_script_json("{\"ok\":true,\"count\":42}")
    }
    acc = (acc ^ t.length().reinterpret_as_uint()) * 0x01000193U
    acc = (acc ^ a.length().reinterpret_as_uint()) * 0x01000193U
    acc = (acc ^ j.length().reinterpret_as_uint()) * 0x01000193U
  }
  "{\"ok\":true,\"valid\":" +
  valid_cnt.to_string() +
  ",\"reject\":" +
  reject_cnt.to_string() +
  ",\"checksum\":\"" +
  acc.to_string() +
  "\"}"
}

///|
/// 4. 200-node nested SSR tree adoption + pre-hydration edit replay benchmark on TestHost.
#export_name("bench_hydrate_replay")
pub fn bench_hydrate_replay(n : Int) -> String {
  let pairs = if n < 10 { 5 } else { n / 4 }
  let host = @web.TestHost::new()
  let root = match @web.Host::create_element(host, "div") {
    Ok(id) => id
    Err(_) => return "{\"ok\":false}"
  }
  let wrap = match @web.Host::create_element(host, "div") {
    Ok(id) => id
    Err(_) => return "{\"ok\":false}"
  }
  ignore(@web.Host::set_attr(host, wrap, "id", "hyd-wrap"))
  ignore(@web.Host::append_child(host, root, wrap))
  for i = 0; i < pairs; i = i + 1 {
    let row = match @web.Host::create_element(host, "div") {
      Ok(id) => id
      Err(_) => return "{\"ok\":false}"
    }
    let inp = match @web.Host::create_element(host, "input") {
      Ok(id) => id
      Err(_) => return "{\"ok\":false}"
    }
    ignore(@web.Host::set_attr(host, inp, "type", "text"))
    let live_v = if i % 5 == 0 { "edited-" + i.to_string() } else { "init-" + i.to_string() }
    ignore(host.simulate_user_value(inp, live_v, sel_start=live_v.length(), sel_end=live_v.length()))
    let sp = match @web.Host::create_element(host, "span") {
      Ok(id) => id
      Err(_) => return "{\"ok\":false}"
    }
    let tx = @web.Host::create_text(host, "Label " + i.to_string())
    ignore(@web.Host::append_child(host, sp, tx))
    ignore(@web.Host::append_child(host, row, inp))
    ignore(@web.Host::append_child(host, row, sp))
    ignore(@web.Host::append_child(host, wrap, row))
  }
  let init_vals : Array[String] = []
  for i = 0; i < pairs; i = i + 1 {
    init_vals.push("init-" + i.to_string())
  }
  let hydrator = @web.Hydrator::new()
  let update = fn(
    m : Array[String],
    msg : (Int, String),
  ) -> (Array[String], Array[@web.Command[(Int, String)]]) {
    let next = m.copy()
    next[msg.0] = msg.1
    (next, [])
  }
  let view = fn(m : Array[String]) -> @web.VNode[(Int, String)] {
    let rows : Array[@web.VNode[(Int, String)]] = []
    for i = 0; i < m.length(); i = i + 1 {
      let idx = i
      rows.push(
        @web.vel(
          "div",
          children=[
            @web.vel(
              "input",
              attrs=[("type", "text")],
              props=[@web.StrProp("value", m[idx])],
              handlers=[
                @web.on_event("input", fn(ev) {
                  match ev {
                    Input(p) => Some((idx, p.value))
                    _ => None
                  }
                }),
              ],
            ),
            @web.vel("span", children=[@web.vtext("Label " + idx.to_string())]),
          ],
        ),
      )
    }
    @web.vel("div", attrs=[("id", "hyd-wrap")], children=rows)
  }
  let (rt, rep) = match hydrator.hydrate(host, root, init_vals, update, view) {
    Ok(v) => v
    Err(_) => return "{\"ok\":false}"
  }
  let model_buf = StringBuilder()
  for v in rt.model() {
    model_buf.write_string(v)
    model_buf.write_char('|')
  }
  "{\"ok\":true,\"adopted\":" +
  rep.adopted_nodes.to_string() +
  ",\"replayed\":" +
  rep.replayed_messages.length().to_string() +
  ",\"replaced\":" +
  rep.replaced_subtrees.to_string() +
  ",\"checksum\":\"" +
  @web.fnv1a_hex8(model_buf.to_string()) +
  "\"}"
}

///|
/// 5. 10,000 resolve_url + parameterized RouteTable match (:id, *rest) benchmark.
#export_name("bench_router_match")
pub fn bench_router_match(n : Int) -> String {
  let table : @web.RouteTable[String] = @web.RouteTable::new(fn(p) { "404:" + p })
  table.add("/", fn(_, _, _) { Some("home") })
  table.add("/users/:id", fn(p, _, _) {
    match p.get("id") {
      Some(id) => Some("user:" + id)
      None => None
    }
  })
  table.add("/orgs/:org/repos/:repo/issues/:num", fn(p, _, _) {
    match (p.get("org"), p.get("repo"), p.get("num")) {
      (Some(o), Some(r), Some(num)) => Some("issue:" + o + "/" + r + "#" + num)
      _ => None
    }
  })
  table.add("/docs/*rest", fn(p, _, _) {
    match p.get("rest") {
      Some(rest) => Some("docs:" + rest)
      None => None
    }
  })
  let urls = [
    "/",
    "/users/42?tab=profile#bio",
    "/orgs/selune/repos/jenevelle/issues/128",
    "/docs/v1/api/vdom/keyed-reconcile",
    "https://selune.local/orgs/acme/repos/web/issues/99?sort=desc",
    "../users/77",
    "/unknown/path/fallback",
  ]
  let mut matched_cnt = 0
  let mut acc : UInt = 0x811c9dc5U
  for i = 0; i < n; i = i + 1 {
    let u = urls[i % urls.length()]
    match @web.resolve_url("https://selune.local", "/app/", u) {
      Ok(parsed) => {
        let (route, ok) = table.match_path(
          parsed.pathname,
          query=parsed.search,
          hash=parsed.hash,
        )
        if ok {
          matched_cnt += 1
        }
        acc = (acc ^ route.length().reinterpret_as_uint()) * 0x01000193U
      }
      Err(_) => acc = (acc ^ 0xFFU) * 0x01000193U
    }
  }
  "{\"ok\":true,\"matched\":" +
  matched_cnt.to_string() +
  ",\"checksum\":\"" +
  acc.to_string() +
  "\"}"
}

///|
/// 6. 1,000 checksummed MockStorage write + consistent read cycles benchmark.
#export_name("bench_storage_cas")
pub fn bench_storage_cas(n : Int) -> String {
  let st = @web.MockStorage::new(ns="bench")
  let base_payload = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  let mut rev = 0
  let mut ok_reads = 0
  let mut last_val = ""
  for i = 0; i < n; i = i + 1 {
    let payload = base_payload + ":" + i.to_string()
    match @web.StoragePort::write_record(st, "state", rev, payload) {
      Committed(rev=next_rev, ..) => rev = next_rev
      _ => return "{\"ok\":false,\"step\":" + i.to_string() + "}"
    }
    let _ = @web.StoragePort::read_record_consistent(st, "state", fn(res) {
      match res {
        Found(v) => {
          ok_reads += 1
          last_val = v
        }
        _ => ()
      }
    })
  }
  "{\"ok\":true,\"rev\":" +
  rev.to_string() +
  ",\"reads\":" +
  ok_reads.to_string() +
  ",\"checksum\":\"" +
  @web.fnv1a_hex8(last_val) +
  "\"}"
}

///|
/// 7. 10,000 scroll steps on a 100,000-item VirtualListState benchmark.
#export_name("bench_virtual_list")
pub fn bench_virtual_list(n : Int) -> String {
  let mut vl = match @kit.VirtualListState::new("vlist", 100000, 32, 25, overscan=5) {
    Ok(s) => s
    Err(_) => return "{\"ok\":false}"
  }
  let mut acc : Int64 = 0L
  let kp_pgdn : @web.KeyPayload = {
    key: "PageDown",
    code: "PageDown",
    ctrl: false,
    alt: false,
    shift: false,
    meta: false,
    repeat: false,
    composing: false,
  }
  let kp_down : @web.KeyPayload = {
    key: "ArrowDown",
    code: "ArrowDown",
    ctrl: false,
    alt: false,
    shift: false,
    meta: false,
    repeat: false,
    composing: false,
  }
  for i = 0; i < n; i = i + 1 {
    if i % 3 == 0 {
      vl = vl.scroll_to_offset((i * 197) % 3200000)
    } else if i % 3 == 1 {
      vl = vl.handle_key(kp_pgdn)
    } else {
      vl = vl.handle_key(kp_down)
    }
    let win = vl.window()
    acc = acc + win.start_idx.to_int64() + win.end_idx.to_int64() + vl.offset_y_px(win.start_idx)
  }
  "{\"ok\":true,\"checksum\":\"" + acc.to_string() + "\"}"
}

///|
/// 8. 2,048 ReplayLog + MessageLog appends (1,024 evictions each!) + cursor reconstruction.
#export_name("bench_replay_log")
pub fn bench_replay_log(n : Int) -> String {
  let rlog : @web.ReplayLog[Int, Int] = match @web.ReplayLog::new(0, capacity=1024) {
    Ok(l) => l
    Err(_) => return "{\"ok\":false}"
  }
  let mlog : @web.MessageLog[Int] = @web.MessageLog::new(1024)
  let step = fn(m : Int, d : Int) -> Int { m + d }
  for i = 1; i <= n; i = i + 1 {
    let delta = (i % 17) + 1
    ignore(rlog.record(delta, step))
    mlog.record(delta)
  }
  let m_mid = match rlog.reconstruct_at(rlog.count() / 2, step) {
    Ok(v) => v
    Err(_) => -1
  }
  let m_end = match rlog.reconstruct_at(rlog.count(), step) {
    Ok(v) => v
    Err(_) => -1
  }
  let mut mlog_sum = 0
  for i = 0; i < mlog.count(); i = i + 1 {
    match mlog.at(i) {
      Some(v) => mlog_sum += v
      None => ()
    }
  }
  "{\"ok\":true,\"r_evicted\":" +
  rlog.evicted_count().to_string() +
  ",\"m_evicted\":" +
  mlog.evicted_count().to_string() +
  ",\"base\":" +
  rlog.base_model().to_string() +
  ",\"m_mid\":" +
  m_mid.to_string() +
  ",\"m_end\":" +
  m_end.to_string() +
  ",\"mlog_sum\":" +
  mlog_sum.to_string() +
  "}"
}

// ============================================================================
// Live Visible Chromium BrowserHost Benchmarks (zero handle leaks!)
// ============================================================================

///|
/// Live DOM keyed reorder benchmark (default n=500):
/// mounts n real `<li>` elements under `#root_id`, runs shift-right-by-1, reverse,
/// steady patch, then cleanly unmounts and releases every DOM handle!
#export_name("live_keyed_reorder")
pub fn live_keyed_reorder(root_id : String, n : Int) -> String {
  let count = if n < 10 { 10 } else { n }
  let host = @web.BrowserHost::new()
  let root = match host.mount_by_id(root_id, tag="ul") {
    Ok(id) => id
    Err(_) => return "{\"ok\":false,\"error\":\"mount_failed\"}"
  }
  let ctx : @web.ReconcileContext[Unit] = @web.ReconcileContext::noop()
  let keys0 : Array[String] = []
  let labels0 : Array[String] = []
  for i = 0; i < count; i = i + 1 {
    let ks = "k" + i.to_string()
    keys0.push(ks)
    labels0.push("Item " + i.to_string())
  }
  let v0 = make_keyed_list_vnodes(keys0, labels0)
  let (m0, _) = match @web.reconcile_children(host, root, [], v0, ctx) {
    Ok(r) => r
    Err(_) => return "{\"ok\":false,\"phase\":\"mount\"}"
  }
  // Shift-right-by-1
  let keys_shift : Array[String] = []
  let labels_shift : Array[String] = []
  keys_shift.push(keys0[count - 1])
  labels_shift.push(labels0[count - 1])
  for i = 0; i < count - 1; i = i + 1 {
    keys_shift.push(keys0[i])
    labels_shift.push(labels0[i])
  }
  let v_shift = make_keyed_list_vnodes(keys_shift, labels_shift)
  let t0 = @web.now_ms()
  let (m1, d1) = match @web.reconcile_children(host, root, m0, v_shift, ctx) {
    Ok(r) => r
    Err(_) => return "{\"ok\":false,\"phase\":\"shift\"}"
  }
  let t1 = @web.now_ms()
  // Reverse
  let keys_rev : Array[String] = []
  let labels_rev : Array[String] = []
  let mut ri = count - 1
  while ri >= 0 {
    keys_rev.push(keys_shift[ri])
    labels_rev.push(labels_shift[ri])
    ri -= 1
  }
  let v_rev = make_keyed_list_vnodes(keys_rev, labels_rev)
  let t2 = @web.now_ms()
  let (m2, d2) = match @web.reconcile_children(host, root, m1, v_rev, ctx) {
    Ok(r) => r
    Err(_) => return "{\"ok\":false,\"phase\":\"reverse\"}"
  }
  let t3 = @web.now_ms()
  // Steady patch
  let t4 = @web.now_ms()
  let (m3, d3) = match @web.reconcile_children(host, root, m2, v_rev, ctx) {
    Ok(r) => r
    Err(_) => return "{\"ok\":false,\"phase\":\"steady\"}"
  }
  let t5 = @web.now_ms()
  // Verify exact child order checksum from real DOM
  let cbuf = StringBuilder()
  match @web.Host::children_of(host, root) {
    Ok(kids) =>
      for c in kids {
        match @web.Host::get_attr(host, c, "data-key") {
          Ok(Some(k)) => {
            cbuf.write_string(k)
            cbuf.write_char(',')
          }
          _ => ()
        }
      }
    Err(_) => ()
  }
  let checksum = @web.fnv1a_hex8(cbuf.to_string())
  // Clean unmount all children and release root (do NOT remove root from DOM; wait — release_node calls el_remove!
  // So detach children cleanly, then clear root's slot without removing root container from document?
  // Wait: BrowserHost::release_node calls el_remove! So in JS harness we re-create the container before each run.)
  for mc in m3 {
    ignore(@web.Host::remove_child(host, root, mc.node_id))
    @web.unmount_mounted_node(host, mc, ctx)
  }
  ignore(@web.Host::release_node(host, root))
  "{\"ok\":true,\"checksum\":\"" +
  checksum +
  "\",\"shift_ms\":" +
  (t1 - t0).to_string() +
  ",\"rev_ms\":" +
  (t3 - t2).to_string() +
  ",\"steady_ms\":" +
  (t5 - t4).to_string() +
  ",\"kept_sum\":" +
  (d1.kept + d2.kept + d3.kept).to_string() +
  "}"
}

///|
/// Live raw `dom_get` + `dom_release` repeated lookup benchmark (baseline for ConnectedDomCache).
#export_name("live_dom_raw_lookup")
pub fn live_dom_raw_lookup(target_id : String, n : Int) -> String {
  let mut hits = 0
  let t0 = @web.now_ms()
  for _i = 0; _i < n; _i = _i + 1 {
    match @web.dom_get(target_id) {
      Some(el) => {
        hits += 1
        @web.dom_release(el)
      }
      None => ()
    }
  }
  let t1 = @web.now_ms()
  "{\"ok\":true,\"hits\":" +
  hits.to_string() +
  ",\"ms\":" +
  (t1 - t0).to_string() +
  "}"
}

///|
/// Live `ConnectedDomCache::get` repeated lookup benchmark (validating `el_is_connected`,
/// cleanly releasing via `clear()` so 0 handles leak!).
#export_name("live_dom_cache_lookup")
pub fn live_dom_cache_lookup(target_id : String, n : Int) -> String {
  let cache = @web.ConnectedDomCache::new()
  let mut found = 0
  let t0 = @web.now_ms()
  for _i = 0; _i < n; _i = _i + 1 {
    match cache.get(target_id) {
      Some(_) => found += 1
      None => ()
    }
  }
  let t1 = @web.now_ms()
  let hits = cache.hits()
  let misses = cache.misses()
  cache.clear()
  let evictions = cache.evictions()
  "{\"ok\":true,\"found\":" +
  found.to_string() +
  ",\"cache_hits\":" +
  hits.to_string() +
  ",\"cache_misses\":" +
  misses.to_string() +
  ",\"evictions\":" +
  evictions.to_string() +
  ",\"ms\":" +
  (t1 - t0).to_string() +
  "}"
}

///|
fn build_live_hydrate_vnode(m : Array[String]) -> @web.VNode[(Int, String)] {
  let rows : Array[@web.VNode[(Int, String)]] = []
  for i = 0; i < m.length(); i = i + 1 {
    let idx = i
    rows.push(
      @web.vel(
        "div",
        attrs=[("id", "lh-row-" + idx.to_string())],
        children=[
          @web.vel(
            "input",
            attrs=[("id", "lh-inp-" + idx.to_string()), ("type", "text")],
            props=[@web.StrProp("value", m[idx])],
            handlers=[
              @web.on_event("input", fn(ev) {
                match ev {
                  Input(p) => Some((idx, p.value))
                  _ => None
                }
              }),
            ],
          ),
          @web.vel("span", children=[@web.vtext("Row " + idx.to_string())]),
        ],
      ),
    )
  }
  @web.vel("div", attrs=[("id", "lh-wrap")], children=rows)
}

///|
/// Builds SSR HTML for the live 200-node SSR + auto-hydration benchmark.
#export_name("live_ssr_build_html")
pub fn live_ssr_build_html(n : Int) -> String {
  let pairs = if n < 8 { 2 } else { n / 4 }
  let init_vals : Array[String] = []
  for i = 0; i < pairs; i = i + 1 {
    init_vals.push("srv-" + i.to_string())
  }
  match @web.render_vnode_to_html(build_live_hydrate_vnode(init_vals)) {
    Ok(html) => html
    Err(_) => ""
  }
}

///|
/// Auto-hydrates a live 200-node SSR DOM tree under `#root_id`, replays pre-hydration
/// user input edits, verifies checksum, and cleanly unmounts releasing ALL DomEl handles!
#export_name("live_hydrate_run")
pub fn live_hydrate_run(root_id : String, n : Int) -> String {
  let pairs = if n < 8 { 2 } else { n / 4 }
  let init_vals : Array[String] = []
  for i = 0; i < pairs; i = i + 1 {
    init_vals.push("srv-" + i.to_string())
  }
  let host = @web.BrowserHost::new()
  let root = match host.mount_by_id(root_id, tag="div") {
    Ok(id) => id
    Err(_) => return "{\"ok\":false,\"error\":\"mount_failed\"}"
  }
  let hydrator = @web.Hydrator::new()
  let update = fn(
    m : Array[String],
    msg : (Int, String),
  ) -> (Array[String], Array[@web.Command[(Int, String)]]) {
    let next = m.copy()
    next[msg.0] = msg.1
    (next, [])
  }
  let t0 = @web.now_ms()
  let (rt, rep) = match
    hydrator.hydrate(host, root, init_vals, update, build_live_hydrate_vnode) {
    Ok(v) => v
    Err(_) => return "{\"ok\":false,\"error\":\"hydrate_failed\"}"
  }
  let t1 = @web.now_ms()
  let mbuf = StringBuilder()
  for v in rt.model() {
    mbuf.write_string(v)
    mbuf.write_char('|')
  }
  let checksum = @web.fnv1a_hex8(mbuf.to_string())
  rt.unmount()
  ignore(@web.Host::release_node(host, root))
  "{\"ok\":true,\"ms\":" +
  (t1 - t0).to_string() +
  ",\"adopted\":" +
  rep.adopted_nodes.to_string() +
  ",\"replayed\":" +
  rep.replayed_messages.length().to_string() +
  ",\"replaced\":" +
  rep.replaced_subtrees.to_string() +
  ",\"checksum\":\"" +
  checksum +
  "\"}"
}
