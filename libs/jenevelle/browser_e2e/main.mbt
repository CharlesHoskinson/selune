///|
/// Live browser verification demo harness (`hoskinson/jenevelle/browser_e2e`)
/// exercising real `BrowserHost` capture delegation, keyed `VNode` identity retention,
/// IME composition guard & 3-valued selectionDirection, controlled `<select>` value after
/// `<option>` children, live `<dialog>` native `cancel`/`close` sync + `document.activeElement`
/// opener capture + disconnected opener fallback, modal-gated live `keydown` shortcuts,
/// `BrowserStorage` (Web Locks, writer-unique IDs, single-read tagged FFI, corrupt-index
/// preservation, two-tab concurrent race), automatic nested `HtmlHydrate` DOM discovery,
/// real bubble-phase `BrowserRouter::attach_clicks` + `popstate`, non-reused `DomEl` handles,
/// unified `srcdoc` rejection, and `kit` widgets under strict CSP.

///|
priv enum DemoRoute {
  Home
  About
  NotFound(String)
}

///|
fn demo_route_name(r : DemoRoute) -> String {
  match r {
    Home => "home"
    About => "about"
    NotFound(p) => "not_found:" + p
  }
}

///|
priv struct DemoModel {
  keys : Array[String]
  ime_value : String
  select_value : String
  cancelled_clicks : Int
  bg_shortcuts : Int
  native_dialog_closes : Int
  dialog : @kit.DialogState
  tabs : @kit.TabsState
  menu : @kit.MenuState
  trap : @kit.FocusTrapState
  last_menu_activated : String
}

///|
priv enum DemoMsg {
  Reorder
  SetIme(String)
  SetSelect(String)
  CancelledLinkClicked
  BgShortcutFired
  SyncDialogOpen(Bool)
  NativeDialogClosed
  TabKey(@web.KeyPayload)
  MenuKey(@web.KeyPayload)
  TrapActivate
  TrapKey(@web.KeyPayload)
  TrapDeactivate
}

///|
priv struct DemoState {
  host : @web.BrowserHost
  runtime : @web.Runtime[DemoModel, DemoMsg, @web.BrowserHost]
  router : @web.BrowserRouter[DemoRoute]
}

///|
let active_demo : Ref[DemoState?] = Ref(None)

///|
let storage_check_result : Ref[String] = Ref("")

///|
let tab_storage_inst : Ref[@web.BrowserStorage?] = Ref(None)

///|
let tab_storage_async_result : Ref[String] = Ref("")

///|
fn initial_demo_model() -> DemoModel {
  let tabs = @kit.TabsState::new(
    "demo-tabs",
    [
      @kit.TabItem::new("tab-0", "panel-0", "Overview"),
      @kit.TabItem::new("tab-1", "panel-1", "Disabled", disabled=true),
      @kit.TabItem::new("tab-2", "panel-2", "Details"),
    ],
    activation=Automatic,
  )
  let menu = @kit.MenuState::new(
    "demo-menu",
    [
      @kit.MenuItem::new("menu-0", "Alpha"),
      @kit.MenuItem::new("menu-1", "Beta", disabled=true),
      @kit.MenuItem::new("menu-2", "Gamma"),
      @kit.MenuItem::new("menu-3", "Delta"),
    ],
  )
  let dialog = @kit.DialogState::new(
    "demo-dialog",
    "demo-dialog-title",
    opener_ref=Some("open-dialog-btn"),
    fallback_ref=Some("fallback-btn"),
    initial_focus_ref=Some("close-dialog-btn"),
  )
  let trap = @kit.FocusTrapState::new(
    "demo-trap",
    ["trap-a", "trap-b", "trap-c"],
  )
  {
    keys: ["k1", "k2", "k3"],
    ime_value: "initial",
    select_value: "beta",
    cancelled_clicks: 0,
    bg_shortcuts: 0,
    native_dialog_closes: 0,
    dialog,
    tabs,
    menu,
    trap,
    last_menu_activated: "",
  }
}

///|
fn demo_update(
  m : DemoModel,
  msg : DemoMsg,
) -> (DemoModel, Array[@web.Command[DemoMsg]]) {
  match msg {
    Reorder => ({ ..m, keys: ["k3", "k1", "k2"] }, [])
    SetIme(v) => ({ ..m, ime_value: v }, [])
    SetSelect(v) => ({ ..m, select_value: v }, [])
    CancelledLinkClicked =>
      ({ ..m, cancelled_clicks: m.cancelled_clicks + 1 }, [])
    BgShortcutFired => ({ ..m, bg_shortcuts: m.bg_shortcuts + 1 }, [])
    SyncDialogOpen(is_open) =>
      ({ ..m, dialog: { ..m.dialog, open: is_open } }, [])
    NativeDialogClosed =>
      (
        {
          ..m,
          native_dialog_closes: m.native_dialog_closes + 1,
          dialog: { ..m.dialog, open: false },
        },
        [],
      )
    TabKey(kp) => {
      let tr = m.tabs.handle_key(kp)
      ({ ..m, tabs: tr.state }, [tr.focus_command()])
    }
    MenuKey(kp) => {
      let (next_menu, outcome) = m.menu.handle_key(kp)
      let act = match outcome {
        Activated(item_id~, ..) => item_id
        _ => m.last_menu_activated
      }
      ({ ..m, menu: next_menu, last_menu_activated: act }, [])
    }
    TrapActivate => {
      let tr = m.trap.activate(previous_focus_id=Some("trap-opener"))
      ({ ..m, trap: tr.state }, [tr.focus_command()])
    }
    TrapKey(kp) => {
      let tr = m.trap.handle_key(kp)
      ({ ..m, trap: tr.state }, [tr.focus_command()])
    }
    TrapDeactivate => {
      let tr = m.trap.deactivate()
      ({ ..m, trap: tr.state }, [tr.focus_command()])
    }
  }
}

///|
fn demo_subs(_m : DemoModel) -> Array[@web.SubSpec[DemoMsg]] {
  [@web.sub_shortcut("bg-b", "b", BgShortcutFired, while_modal=false)]
}

///|
fn demo_view(m : DemoModel) -> @web.VNode[DemoMsg] {
  let list_items : Array[@web.VNode[DemoMsg]] = []
  for k in m.keys {
    list_items.push(
      @web.vel(
        "li",
        key=Some(k),
        attrs=[("id", "item-" + k), ("data-key", k)],
        children=[@web.vtext("Item " + k)],
      ),
    )
  }
  let tab_buttons : Array[@web.VNode[DemoMsg]] = []
  let tab_panels : Array[@web.VNode[DemoMsg]] = []
  for i = 0; i < m.tabs.tabs.length(); i = i + 1 {
    let tab = m.tabs.tabs[i]
    tab_buttons.push(
      @web.vel(
        "button",
        key=Some(tab.id),
        attrs=m.tabs.tab_attrs(i),
        ref_id=Some(tab.id),
        handlers=[
          @web.on_event("keydown", fn(ev) {
            match ev {
              Key(kp) => Some(TabKey(kp))
              _ => None
            }
          }),
        ],
        children=[@web.vtext(tab.label)],
      ),
    )
    tab_panels.push(
      @web.vel(
        "div",
        key=Some(tab.panel_id),
        attrs=m.tabs.panel_attrs(i),
        children=[@web.vtext("Panel for " + tab.label)],
      ),
    )
  }
  let menu_items : Array[@web.VNode[DemoMsg]] = []
  for i = 0; i < m.menu.items.length(); i = i + 1 {
    let mi = m.menu.items[i]
    menu_items.push(
      @web.vel(
        "div",
        key=Some(mi.id),
        attrs=m.menu.item_attrs(i),
        children=[@web.vtext(mi.label)],
      ),
    )
  }
  @web.vel(
    "main",
    attrs=[("id", "selune-demo-main")],
    children=[
      @web.vel("ul", attrs=[("id", "keyed-list")], children=list_items),
      @web.vel(
        "button",
        attrs=[("id", "reorder-btn")],
        handlers=[@web.on_event("click", fn(_) { Some(Reorder) })],
        children=[@web.vtext("Reorder")],
      ),
      @web.vel(
        "input",
        attrs=[("id", "ime-input"), ("type", "text")],
        props=[@web.StrProp("value", m.ime_value)],
        ref_id=Some("ime-input"),
        handlers=[
          @web.on_event("input", fn(ev) {
            match ev {
              Input(p) => Some(SetIme(p.value))
              _ => None
            }
          }),
        ],
      ),
      @web.vel(
        "select",
        attrs=[("id", "demo-select")],
        props=[@web.StrProp("value", m.select_value)],
        ref_id=Some("demo-select"),
        handlers=[
          @web.on_event("change", fn(ev) {
            match ev {
              Input(p) => Some(SetSelect(p.value))
              _ => None
            }
          }),
        ],
        children=[
          @web.vel("option", attrs=[("value", "alpha")], children=[
            @web.vtext("Alpha"),
          ]),
          @web.vel("option", attrs=[("value", "beta")], children=[
            @web.vtext("Beta"),
          ]),
        ],
      ),
      @web.vel(
        "button",
        attrs=[("id", "open-dialog-btn")],
        ref_id=Some("open-dialog-btn"),
        children=[@web.vtext("Open Dialog")],
      ),
      @web.vel(
        "button",
        attrs=[("id", "fallback-btn")],
        ref_id=Some("fallback-btn"),
        children=[@web.vtext("Fallback")],
      ),
      @web.vel(
        "dialog",
        attrs=m.dialog.dialog_attrs(),
        ref_id=Some("demo-dialog"),
        children=[
          @web.vel(
            "h2",
            attrs=[("id", "demo-dialog-title")],
            children=[@web.vtext("Confirm Action")],
          ),
          @web.vel(
            "button",
            attrs=[("id", "close-dialog-btn")],
            ref_id=Some("close-dialog-btn"),
            children=[@web.vtext("Close")],
          ),
        ],
      ),
      @web.vel("div", attrs=m.tabs.tablist_attrs(), children=tab_buttons),
      @web.vel("div", attrs=[("id", "demo-tab-panels")], children=tab_panels),
      @web.vel(
        "div",
        attrs=m.menu.menu_attrs(),
        ref_id=Some("demo-menu"),
        handlers=[
          @web.on_event("keydown", fn(ev) {
            match ev {
              Key(kp) => Some(MenuKey(kp))
              _ => None
            }
          }),
        ],
        children=menu_items,
      ),
      @web.vel(
        "button",
        attrs=[("id", "trap-opener")],
        ref_id=Some("trap-opener"),
        children=[@web.vtext("Trap Opener")],
      ),
      @web.vel(
        "div",
        attrs=m.trap.container_attrs(),
        ref_id=Some("demo-trap"),
        children=[
          @web.vel(
            "button",
            attrs=[("id", "trap-a")],
            ref_id=Some("trap-a"),
            children=[@web.vtext("A")],
          ),
          @web.vel(
            "button",
            attrs=[("id", "trap-b")],
            ref_id=Some("trap-b"),
            children=[@web.vtext("B")],
          ),
          @web.vel(
            "button",
            attrs=[("id", "trap-c")],
            ref_id=Some("trap-c"),
            children=[@web.vtext("C")],
          ),
        ],
      ),
      @web.vel(
        "nav",
        attrs=[("id", "demo-nav")],
        children=[
          @web.vel(
            "a",
            attrs=[("id", "link-about"), ("href", "/about")],
            children=[
              @web.vel(
                "span",
                attrs=[("id", "link-about-inner")],
                children=[@web.vtext("About Nested")],
              ),
            ],
          ),
          @web.vel(
            "a",
            attrs=[("id", "link-cancelled"), ("href", "/about")],
            handlers=[
              @web.on_event(
                "click",
                fn(_) { Some(CancelledLinkClicked) },
                prevent_default=true,
                passive=false,
              ),
            ],
            children=[
              @web.vel(
                "span",
                attrs=[("id", "link-cancelled-inner")],
                children=[@web.vtext("Cancelled Link")],
              ),
            ],
          ),
          @web.vel(
            "a",
            attrs=[("id", "link-blank"), ("href", "/about"), ("target", "_blank")],
            children=[@web.vtext("Blank")],
          ),
          @web.vel(
            "a",
            attrs=[
              ("id", "link-download"),
              ("href", "/about"),
              ("download", "world.json"),
            ],
            children=[@web.vtext("Download")],
          ),
          @web.vel(
            "a",
            attrs=[("id", "link-home"), ("href", "/")],
            children=[@web.vtext("Home")],
          ),
        ],
      ),
    ],
  )
}

///|
fn build_demo_route_table() -> @web.RouteTable[DemoRoute] {
  let table = @web.RouteTable::new(fn(p) { NotFound(p) })
  table.add("/", fn(_, _, _) { Some(Home) })
  table.add("/about", fn(_, _, _) { Some(About) })
  table
}

///|
/// Mounts the live `BrowserHost` + `Runtime` (capture delegation + global keydown shortcuts)
/// + `BrowserRouter` (live `popstate` + bubble-phase click interception) onto `#app-root`.
#export_name("boot_demo")
pub fn boot_demo() -> String {
  let host = @web.BrowserHost::new()
  let root = match host.mount_by_id("app-root", tag="div") {
    Ok(n) => n
    Err(_) => return "{\"ok\":false,\"error\":\"mount_by_id_failed\"}"
  }
  let rt = match
    @web.Runtime::mount(
      host,
      root,
      initial_demo_model(),
      demo_update,
      demo_view,
      subscriptions=demo_subs,
      auto_flush=true,
    ) {
    Ok(r) => r
    Err(_) => return "{\"ok\":false,\"error\":\"runtime_mount_failed\"}"
  }
  let raw_origin = @web.location_origin()
  let origin = if raw_origin.is_empty() {
    "http://127.0.0.1"
  } else {
    raw_origin
  }
  let router = match
    @web.BrowserRouter::new(
      build_demo_route_table(),
      base_origin=origin,
      initial_href="/",
      use_browser_history=true,
    ) {
    Ok(r) => r
    Err(_) => return "{\"ok\":false,\"error\":\"router_init_failed\"}"
  }
  // Attach BOTH live `popstate` AND live bubble-phase `document` click interception!
  router.attach_browser()
  active_demo.val = Some({ host, runtime: rt, router })
  "{\"ok\":true,\"mounted\":true}"
}

///|
/// Returns live runtime telemetry JSON (kept count, cancelled clicks, bg shortcuts, native dialog closes).
#export_name("get_demo_telemetry")
pub fn get_demo_telemetry() -> String {
  match active_demo.val {
    None => "{\"ok\":false}"
    Some(st) => {
      let m = st.runtime.model()
      let kept = match st.runtime.last_diff() {
        Some(d) => d.kept
        None => -1
      }
      "{\"ok\":true,\"kept\":" +
      kept.to_string() +
      ",\"cancelled_clicks\":" +
      m.cancelled_clicks.to_string() +
      ",\"bg_shortcuts\":" +
      m.bg_shortcuts.to_string() +
      ",\"native_dialog_closes\":" +
      m.native_dialog_closes.to_string() +
      ",\"dialog_open\":" +
      (if m.dialog.is_open() { "true" } else { "false" }) +
      ",\"modal_depth\":" +
      st.runtime.modals().depth().to_string() +
      "}"
    }
  }
}

///|
/// Updates the controlled IME input's model value via the live `Runtime` and returns
/// live 3-valued selection state read back from `BrowserHost::get_selection`.
#export_name("trigger_ime_model_update")
pub fn trigger_ime_model_update(next_val : String) -> String {
  match active_demo.val {
    None => "{\"ok\":false}"
    Some(st) => {
      st.runtime.dispatch(SetIme(next_val))
      let composing = match st.runtime.ref_node("ime-input") {
        Some(n) => st.runtime.is_node_composing(n)
        None => false
      }
      let (ss, se, sdir) = match st.runtime.ref_node("ime-input") {
        Some(n) =>
          match @web.Host::get_selection(st.host, n) {
            Ok(v) => v
            Err(_) => (-1, -1, "")
          }
        None => (-1, -1, "")
      }
      "{\"ok\":true,\"composing\":" +
      (if composing { "true" } else { "false" }) +
      ",\"model_value\":\"" +
      @web.escape_script_json(st.runtime.model().ime_value) +
      "\",\"sel_start\":" +
      ss.to_string() +
      ",\"sel_end\":" +
      se.to_string() +
      ",\"sel_dir\":\"" +
      sdir +
      "\"}"
    }
  }
}

///|
/// Opens `<dialog>` via `kit.DialogState::sync_open_with_host` with `opener=None` so
/// `BrowserHost::focused_node()` captures the REAL live `document.activeElement` as opener,
/// and wires exact-once native `cancel`/`close` synchronization back into the TEA runtime!
#export_name("trigger_open_dialog")
pub fn trigger_open_dialog() -> String {
  match active_demo.val {
    None => "{\"ok\":false}"
    Some(st) => {
      let fallback = st.runtime.ref_node("fallback-btn")
      let dlg_node = match st.runtime.ref_node("demo-dialog") {
        Some(n) => n
        None => return "{\"ok\":false,\"error\":\"missing_dialog\"}"
      }
      // opener=None -> captures live `document.activeElement` via BrowserHost::focused_node()!
      match
        st.runtime
        .model()
        .dialog
        .sync_open_with_host(
          st.runtime.modals(),
          st.host,
          dlg_node,
          opener=None,
          fallback~,
          on_native_close=fn(_) { st.runtime.dispatch(NativeDialogClosed) },
        ) {
        Ok(_) => {
          st.runtime.dispatch(SyncDialogOpen(true))
          let captured_opener = match st.runtime.modals().top() {
            Some(entry) => entry.opener is Some(_)
            None => false
          }
          "{\"ok\":true,\"modal_depth\":" +
          st.runtime.modals().depth().to_string() +
          ",\"captured_live_opener\":" +
          (if captured_opener { "true" } else { "false" }) +
          ",\"modal_open\":" +
          (if st.host.is_modal_open(dlg_node) { "true" } else { "false" }) +
          "}"
        }
        Err(_) => "{\"ok\":false,\"error\":\"sync_open_failed\"}"
      }
    }
  }
}

///|
/// Runs `HtmlServer` + `BrowserHost` safety checks (`<script>`, `onclick`, `javascript:`,
/// AND `<iframe srcdoc>` on BOTH attr & prop paths) + monotonic non-reused `DomEl` handle test!
#export_name("run_ssr_safety_check")
pub fn run_ssr_safety_check() -> String {
  let script_node : @web.VNode[Unit] = @web.vel("script")
  let onclick_node : @web.VNode[Unit] = @web.vel(
    "button",
    attrs=[("onclick", "alert(1)")],
  )
  let js_url_node : @web.VNode[Unit] = @web.vel(
    "a",
    attrs=[("href", "javascript:alert(1)")],
  )
  let srcdoc_attr_node : @web.VNode[Unit] = @web.vel(
    "iframe",
    attrs=[("SRCDOC", "<script>alert(1)</script>")],
  )
  let srcdoc_prop_node : @web.VNode[Unit] = @web.vel(
    "iframe",
    props=[@web.StrProp("srcdoc", "<script>alert(1)</script>")],
  )
  let safe_node : @web.VNode[Unit] = @web.vel(
    "div",
    attrs=[("id", "safe"), ("data-q", "a\"b")],
    children=[@web.vtext("<hi & bye>"), @web.vel("br")],
  )
  let rej_script = match @web.render_vnode_to_html(script_node) {
    Err(DisallowedRawTextTag(_)) => true
    _ => false
  }
  let rej_onclick = match @web.render_vnode_to_html(onclick_node) {
    Err(EventHandlerAttrForbidden(_)) => true
    _ => false
  }
  let rej_js_url = match @web.render_vnode_to_html(js_url_node) {
    Err(UnsafeUrl(..)) => true
    _ => false
  }
  let rej_srcdoc_ssr_attr = match @web.render_vnode_to_html(srcdoc_attr_node) {
    Err(InvalidAttrName(_)) => true
    _ => false
  }
  let rej_srcdoc_ssr_prop = match @web.render_vnode_to_html(srcdoc_prop_node) {
    Err(InvalidAttrName(_)) => true
    _ => false
  }
  // BrowserHost live attr & prop guard on <iframe srcdoc>
  let bh = @web.BrowserHost::new()
  let bh_iframe = match @web.Host::create_element(bh, "iframe") {
    Ok(n) => n
    Err(_) => return "{\"ok\":false,\"error\":\"iframe_create_failed\"}"
  }
  let rej_srcdoc_bh_attr = match
    @web.Host::set_attr(bh, bh_iframe, "srcdoc", "<p>x</p>") {
    Err(UnsafeMarkup(InvalidAttrName(_))) => true
    _ => false
  }
  let rej_srcdoc_bh_prop = match
    @web.Host::set_property_str(bh, bh_iframe, "srcdoc", "<p>x</p>") {
    Err(UnsafeMarkup(InvalidAttrName(_))) => true
    _ => false
  }
  ignore(@web.Host::release_node(bh, bh_iframe))

  // Monotonic non-reused DomEl handles: releasing e1 must NEVER let e1 alias a later e2!
  let handle_non_reuse_ok = match @web.dom_create("span") {
    Some(e1) => {
      ignore(@web.el_set_attr(e1, "data-tag", "first"))
      @web.dom_release(e1)
      match @web.dom_create("span") {
        Some(e2) => {
          ignore(@web.el_set_attr(e2, "data-tag", "second"))
          // Mutate released handle e1 -> must be a no-op and NEVER alter e2!
          ignore(@web.el_set_attr(e1, "data-tag", "corrupted"))
          let e2_val = @web.el_get_attr(e2, "data-tag")
          let distinct = e1 != e2
          @web.dom_release(e2)
          distinct && e2_val == Some("second")
        }
        None => false
      }
    }
    None => false
  }

  let safe_html = match @web.render_vnode_to_html(safe_node) {
    Ok(s) => s
    Err(_) => ""
  }
  let hostile_json = "{\"msg\":\"</script><script>alert(1)</script>\u{2028}\u{2029}\"}"
  let payload_ok = match
    @web.render_hydration_payload(hostile_json, nonce="selune-test") {
    Ok(tag) =>
      tag.contains("nonce=\"selune-test\"") &&
      !tag.contains("</script><script>") &&
      tag.contains("\\u003c/script\\u003e")
    Err(_) => false
  }
  let b = fn(v : Bool) -> String { if v { "true" } else { "false" } }
  "{\"rej_script\":" +
  b(rej_script) +
  ",\"rej_onclick\":" +
  b(rej_onclick) +
  ",\"rej_js_url\":" +
  b(rej_js_url) +
  ",\"rej_srcdoc_all\":" +
  b(
    rej_srcdoc_ssr_attr &&
    rej_srcdoc_ssr_prop &&
    rej_srcdoc_bh_attr &&
    rej_srcdoc_bh_prop,
  ) +
  ",\"handle_non_reuse_ok\":" +
  b(handle_non_reuse_ok) +
  ",\"safe_html_ok\":" +
  b(safe_html == "<div id=\"safe\" data-q=\"a&quot;b\">&lt;hi &amp; bye&gt;<br></div>") +
  ",\"nonce_payload_ok\":" +
  b(payload_ok) +
  "}"
}

///|
/// Hydrates nested `#ssr-root` (`<div id="ssr-wrap"><input id="ssr-input"><span>hi</span></div>`)
/// AUTOMATICALLY via `BrowserHost::discover_dom_children` with ZERO manual `adopt_child_by_id`
/// calls, replaying pre-hydration user input edit exactly once and enforcing idempotent 2nd hydrate!
#export_name("run_hydrate_demo")
pub fn run_hydrate_demo() -> String {
  let host = @web.BrowserHost::new()
  let root = match host.mount_by_id("ssr-root", tag="div") {
    Ok(n) => n
    Err(_) => return "{\"ok\":false,\"error\":\"ssr_root_missing\"}"
  }
  // ZERO manual adopt_child_by_id calls! Hydrator automatically discovers nested DOM Element + Text children!
  let hydrator = @web.Hydrator::new()
  let update = fn(_m : String, msg : String) -> (String, Array[@web.Command[String]]) {
    (msg, [])
  }
  let view = fn(m : String) -> @web.VNode[String] {
    @web.vel(
      "div",
      attrs=[("id", "ssr-wrap")],
      children=[
        @web.vel(
          "input",
          attrs=[("id", "ssr-input"), ("type", "text")],
          props=[@web.StrProp("value", m)],
          handlers=[
            @web.on_event("input", fn(ev) {
              match ev {
                Input(p) => Some(p.value)
                _ => None
              }
            }),
          ],
        ),
        @web.vel(
          "span",
          attrs=[("id", "ssr-badge")],
          children=[@web.vtext("hi")],
        ),
      ],
    )
  }
  let (rt, rep1) = match
    hydrator.hydrate(host, root, "server-initial", update, view) {
    Ok(v) => v
    Err(_) => return "{\"ok\":false,\"error\":\"hydrate_failed\"}"
  }
  let (_, rep2) = match
    hydrator.hydrate(host, root, "server-initial", update, view) {
    Ok(v) => v
    Err(_) => return "{\"ok\":false,\"error\":\"rehydrate_failed\"}"
  }
  let already_flag = rep2.diagnostics.length() == 1 &&
    rep2.diagnostics[0] == @web.AlreadyHydrated
  "{\"ok\":true,\"replayed_count\":" +
  rep1.replayed_messages.length().to_string() +
  ",\"adopted_nodes\":" +
  rep1.adopted_nodes.to_string() +
  ",\"replaced_subtrees\":" +
  rep1.replaced_subtrees.to_string() +
  ",\"model_value\":\"" +
  @web.escape_script_json(rt.model()) +
  "\",\"second_already_hydrated\":" +
  (if already_flag { "true" } else { "false" }) +
  ",\"second_replayed_count\":" +
  rep2.replayed_messages.length().to_string() +
  "}"
}

///|
/// Returns the live `BrowserRouter` state JSON (`route`, `pathname`, `push_count`, `popstate_count`).
#export_name("get_router_state")
pub fn get_router_state() -> String {
  match active_demo.val {
    None => "{\"ok\":false}"
    Some(st) =>
      "{\"ok\":true,\"route\":\"" +
      demo_route_name(st.router.current_route()) +
      "\",\"pathname\":\"" +
      st.router.current_url().pathname +
      "\",\"push_count\":" +
      st.router.push_count().to_string() +
      ",\"popstate_count\":" +
      st.router.popstate_count().to_string() +
      "}"
  }
}

///|
/// Single-tab storage check (Web Locks, empty-vs-absent, CAS conflict, checksum backup fallback,
/// AND corrupt-index fail-closed preservation!).
pub fn run_storage_check(on_done : (String) -> Unit) -> Unit {
  let storage = @web.BrowserStorage::new(ns="selune_e2e_csp")
  let initial_absent = match @web.StoragePort::read_record(storage, "slot1") {
    Absent => true
    _ => false
  }
  let can_concurrent = @web.StoragePort::can_write_concurrent(storage)
  let _ = @web.StoragePort::write_record_async(storage, "slot1", 0, "", fn(w1) {
    let empty_committed = match w1 {
      Committed(rev=1, ..) => true
      _ => false
    }
    let read_empty_ok = match @web.StoragePort::read_record(storage, "slot1") {
      Found("") => true
      _ => false
    }
    let _ = @web.StoragePort::write_record_async(
      storage,
      "slot1",
      1,
      "selune-v2",
      fn(w2) {
        let (v2_committed, v2_key) = match w2 {
          Committed(rev=2, key~) => (true, key)
          _ => (false, "")
        }
        let read_v2_ok = match
          @web.StoragePort::read_record(storage, "slot1") {
          Found("selune-v2") => true
          _ => false
        }
        let _ = @web.StoragePort::write_record_async(
          storage,
          "slot1",
          0,
          "stale",
          fn(w3) {
            let conflict_ok = match w3 {
              Conflict(current_rev=2) => true
              _ => false
            }
            // Corrupt active payload directly -> checksum fallback to intact backup ""
            let corrupted = if !v2_key.is_empty() {
              @web.storage_set(v2_key, "CORRUPTED_BYTES")
            } else {
              false
            }
            let fallback_ok = match
              @web.StoragePort::read_record(storage, "slot1") {
              Corrupt(fallback=Some("")) => true
              _ => false
            }
            let b = fn(v : Bool) -> String { if v { "true" } else { "false" } }
            on_done(
              "{\"initial_absent\":" +
              b(initial_absent) +
              ",\"web_locks\":" +
              b(can_concurrent) +
              ",\"empty_committed\":" +
              b(empty_committed) +
              ",\"read_empty_ok\":" +
              b(read_empty_ok) +
              ",\"v2_committed\":" +
              b(v2_committed) +
              ",\"read_v2_ok\":" +
              b(read_v2_ok) +
              ",\"conflict_ok\":" +
              b(conflict_ok) +
              ",\"corrupted\":" +
              b(corrupted) +
              ",\"checksum_fallback_ok\":" +
              b(fallback_ok) +
              "}",
            )
          },
        )
      },
    )
  })
}

///|
#export_name("start_storage_check")
pub fn start_storage_check() -> Unit {
  storage_check_result.val = ""
  run_storage_check(fn(res) { storage_check_result.val = res })
}

///|
#export_name("poll_storage_result")
pub fn poll_storage_result() -> String {
  storage_check_result.val
}

///|
/// Initializes a per-tab `BrowserStorage` instance for the real two-tab Chromium storage test!
#export_name("tab_storage_init")
pub fn tab_storage_init(ns : String) -> String {
  let st = @web.BrowserStorage::new(ns~)
  tab_storage_inst.val = Some(st)
  "{\"ok\":true,\"writer_id\":\"" +
  @web.escape_script_json(st.writer_id()) +
  "\",\"web_locks\":" +
  (if @web.StoragePort::can_write_concurrent(st) { "true" } else { "false" }) +
  "}"
}

///|
/// Starts a trait-generic `StoragePort::write_record_async` from this tab; poll via `tab_storage_poll()`.
#export_name("tab_storage_write_start")
pub fn tab_storage_write_start(
  slot : String,
  expected_rev : Int,
  payload : String,
) -> Unit {
  tab_storage_async_result.val = ""
  match tab_storage_inst.val {
    None => tab_storage_async_result.val = "{\"outcome\":\"NotInitialized\"}"
    Some(st) => {
      let wid = st.writer_id()
      let _ = @web.StoragePort::write_record_async(
        st,
        slot,
        expected_rev,
        payload,
        fn(o) {
          tab_storage_async_result.val = match o {
            Committed(rev~, key~) =>
              "{\"outcome\":\"Committed\",\"rev\":" +
              rev.to_string() +
              ",\"key\":\"" +
              @web.escape_script_json(key) +
              "\",\"writer_id\":\"" +
              @web.escape_script_json(wid) +
              "\"}"
            Conflict(current_rev~) =>
              "{\"outcome\":\"Conflict\",\"current_rev\":" +
              current_rev.to_string() +
              ",\"writer_id\":\"" +
              @web.escape_script_json(wid) +
              "\"}"
            CorruptIndex =>
              "{\"outcome\":\"CorruptIndex\",\"writer_id\":\"" +
              @web.escape_script_json(wid) +
              "\"}"
            MigrationConflict =>
              "{\"outcome\":\"MigrationConflict\",\"writer_id\":\"" +
              @web.escape_script_json(wid) +
              "\"}"
            QuotaExceeded => "{\"outcome\":\"QuotaExceeded\"}"
            SecurityDenied => "{\"outcome\":\"SecurityDenied\"}"
            RevisionExhausted => "{\"outcome\":\"RevisionExhausted\"}"
            LockUnavailable => "{\"outcome\":\"LockUnavailable\"}"
            Unsupported => "{\"outcome\":\"Unsupported\"}"
          }
        },
      )
    }
  }
}

///|
/// Starts a locked consistent read via `StoragePort::read_record_consistent`; poll via `tab_storage_poll()`.
#export_name("tab_storage_read_start")
pub fn tab_storage_read_start(slot : String) -> Unit {
  tab_storage_async_result.val = ""
  match tab_storage_inst.val {
    None => tab_storage_async_result.val = "{\"status\":\"NotInitialized\"}"
    Some(st) => {
      let _ = @web.StoragePort::read_record_consistent(st, slot, fn(r) {
        tab_storage_async_result.val = match r {
          Found(v) =>
            "{\"status\":\"Found\",\"value\":\"" +
            @web.escape_script_json(v) +
            "\"}"
          Absent => "{\"status\":\"Absent\"}"
          Denied => "{\"status\":\"Denied\"}"
          Corrupt(fallback=Some(b)) =>
            "{\"status\":\"Corrupt\",\"fallback\":\"" +
            @web.escape_script_json(b) +
            "\"}"
          Corrupt(fallback=None) => "{\"status\":\"Corrupt\",\"fallback\":null}"
          Contended => "{\"status\":\"Contended\"}"
          MigrationConflict => "{\"status\":\"MigrationConflict\"}"
          Unsupported => "{\"status\":\"Unsupported\"}"
        }
      })
    }
  }
}

///|
#export_name("tab_storage_poll")
pub fn tab_storage_poll() -> String {
  tab_storage_async_result.val
}

///|
/// Inspects synchronous `current_rev` and `read_record` on this tab's `BrowserStorage`.
#export_name("tab_storage_status")
pub fn tab_storage_status(slot : String) -> String {
  match tab_storage_inst.val {
    None => "{\"ok\":false}"
    Some(st) => {
      let rev_json = match @web.StoragePort::current_rev(st, slot) {
        Ok(r) => "\"rev\":" + r.to_string() + ",\"rev_err\":null"
        Err(CorruptIndex) => "\"rev\":-1,\"rev_err\":\"CorruptIndex\""
        Err(SecurityDenied) => "\"rev\":-1,\"rev_err\":\"SecurityDenied\""
        Err(_) => "\"rev\":-1,\"rev_err\":\"Unsupported\""
      }
      let read_json = match @web.StoragePort::read_record(st, slot) {
        Found(v) =>
          "\"read\":\"Found\",\"value\":\"" + @web.escape_script_json(v) + "\""
        Absent => "\"read\":\"Absent\",\"value\":null"
        Corrupt(fallback=Some(b)) =>
          "\"read\":\"Corrupt\",\"value\":\"" +
          @web.escape_script_json(b) +
          "\""
        Corrupt(fallback=None) => "\"read\":\"Corrupt\",\"value\":null"
        Denied => "\"read\":\"Denied\",\"value\":null"
        Contended => "\"read\":\"Contended\",\"value\":null"
        MigrationConflict => "\"read\":\"MigrationConflict\",\"value\":null"
        Unsupported => "\"read\":\"Unsupported\",\"value\":null"
      }
      "{\"ok\":true,\"writer_id\":\"" +
      @web.escape_script_json(st.writer_id()) +
      "\"," +
      rev_json +
      "," +
      read_json +
      "}"
    }
  }
}

///|
/// Drives `kit.Tabs` keyboard state inspection (real keydown events also drive this directly!).
#export_name("get_tabs_state")
pub fn get_tabs_state() -> String {
  match active_demo.val {
    None => "{\"ok\":false}"
    Some(st) => {
      let tabs = st.runtime.model().tabs
      "{\"selected\":" +
      tabs.selected_index.to_string() +
      ",\"focused\":" +
      tabs.focused_index.to_string() +
      "}"
    }
  }
}

///|
/// Drives `kit.Menu` keyboard state inspection (real keydown events also drive this directly!).
#export_name("get_menu_state")
pub fn get_menu_state() -> String {
  match active_demo.val {
    None => "{\"ok\":false}"
    Some(st) => {
      let menu = st.runtime.model().menu
      let ad = match menu.active_descendant_id() {
        Some(s) => s
        None => ""
      }
      "{\"active_index\":" +
      menu.active_index.to_string() +
      ",\"active_descendant\":\"" +
      ad +
      "\"}"
    }
  }
}

///|
/// Drives `kit.FocusTrap` activation, cyclic `Tab`/`Shift+Tab`, and deactivation on live DOM.
#export_name("trigger_focus_trap_activate")
pub fn trigger_focus_trap_activate() -> String {
  match active_demo.val {
    None => "{\"ok\":false}"
    Some(st) => {
      st.runtime.dispatch(TrapActivate)
      "{\"ok\":true,\"active\":true}"
    }
  }
}

///|
#export_name("trigger_focus_trap_tab")
pub fn trigger_focus_trap_tab(shift : Bool) -> String {
  match active_demo.val {
    None => "{\"ok\":false}"
    Some(st) => {
      st.runtime.dispatch(
        TrapKey({
          key: "Tab",
          code: "Tab",
          ctrl: false,
          alt: false,
          shift,
          meta: false,
          repeat: false,
          composing: false,
        }),
      )
      let cur = match st.runtime.model().trap.current_focus_id {
        Some(s) => s
        None => ""
      }
      "{\"ok\":true,\"current\":\"" + cur + "\"}"
    }
  }
}

///|
#export_name("trigger_focus_trap_deactivate")
pub fn trigger_focus_trap_deactivate() -> String {
  match active_demo.val {
    None => "{\"ok\":false}"
    Some(st) => {
      st.runtime.dispatch(TrapDeactivate)
      "{\"ok\":true,\"active\":false}"
    }
  }
}

///|
/// Live Chromium verification of the confirm-audit hardening fixes:
/// - New High #1: DOM alias slot reuse never resolves an old element's canonical handle to a new occupant
/// - New High #2: `adopt_dom` / `mount_by_id` rejects tag mismatch on live `<object>` and enforces `<object>` sink policy
/// - New Med #3: `ConnectedDomCache::get` detects ID transfer between connected elements
/// - New Med #5 & #6: Live `<textarea>`/`<select>` hydration baseline prevents false replay and reconciles stale `<a href>`
/// - A09: MoonBit-orchestrated Web Audio graph (`AudioContext`, `OscillatorNode`, `GainNode`) runs cleanly
#export_name("run_audit_hardening_check")
pub fn run_audit_hardening_check() -> String {
  let b = fn(v : Bool) -> String { if v { "true" } else { "false" } }
  let body = match @web.dom_body() {
    Some(el) => el
    None => return "{\"ok\":false,\"error\":\"no_body\"}"
  }
  // 1. New High #1: Non-canonical alias adoption + release + slot reuse MUST NOT alias replacement!
  let alias_ok = match @web.dom_create("button") {
    Some(first_canon) => {
      ignore(@web.el_set_attr(first_canon, "id", "audit-alias-old"))
      ignore(@web.el_append_child(body, first_canon))
      let alias_h = match @web.dom_get("audit-alias-old") {
        Some(h) => h
        None => first_canon
      }
      let bh = @web.BrowserHost::new()
      let adopted = match bh.adopt_dom(alias_h, "button") {
        Ok(n) => n
        Err(_) => {
          @web.dom_release(alias_h)
          @web.el_remove(first_canon)
          @web.dom_release(first_canon)
          return "{\"ok\":false,\"error\":\"alias_adopt_failed\"}"
        }
      }
      let old_slot = adopted.slot()
      ignore(@web.Host::release_node(bh, adopted))
      // Re-attach original element so it is still focusable and live in DOM
      ignore(@web.el_append_child(body, first_canon))
      // Allocate a new unrelated element in BrowserHost -> reuses `old_slot` with bumped gen!
      let replacement = match @web.Host::create_element(bh, "span") {
        Ok(n) => n
        Err(_) => {
          @web.el_remove(first_canon)
          @web.dom_release(first_canon)
          return "{\"ok\":false,\"error\":\"replacement_create_failed\"}"
        }
      }
      let reused_same_slot = replacement.slot() == old_slot
      // Focus the OLD element in live DOM -> BrowserHost::focused_node() MUST return None, NEVER `replacement`!
      @web.el_focus(first_canon)
      let focused = @web.Host::focused_node(bh)
      let no_wrong_resolve = focused == None
      ignore(@web.Host::release_node(bh, replacement))
      @web.el_remove(first_canon)
      @web.dom_release(first_canon)
      reused_same_slot && no_wrong_resolve
    }
    None => false
  }

  // 2. New High #2: Live `<object>` adoption rejects `"div"` mismatch and enforces `<object>` sink policy!
  let adoption_tag_ok = match @web.dom_create("object") {
    Some(obj_el) => {
      ignore(@web.el_set_attr(obj_el, "id", "audit-live-obj"))
      ignore(@web.el_append_child(body, obj_el))
      let bh2 = @web.BrowserHost::new()
      let rejected_mismatch = match bh2.mount_by_id("audit-live-obj", tag="div") {
        Err(TagMismatch(expected="div", actual="object")) => true
        _ => false
      }
      let real_tag_policy_ok = match bh2.mount_by_id("audit-live-obj") {
        Ok(nid) => {
          let tag_ok = @web.Host::node_tag(bh2, nid) == Ok("object")
          let js_data_rejected = match
            @web.Host::set_attr(bh2, nid, "data", "javascript:alert(1)") {
            Err(UnsafeMarkup(_)) => true
            _ => false
          }
          ignore(@web.Host::release_node(bh2, nid))
          tag_ok && js_data_rejected
        }
        Err(_) => false
      }
      @web.el_remove(obj_el)
      @web.dom_release(obj_el)
      rejected_mismatch && real_tag_policy_ok
    }
    None => false
  }

  // 3. New Med #3: `ConnectedDomCache` detects ID transfer between two connected elements!
  let cache_transfer_ok = match (@web.dom_create("div"), @web.dom_create("div")) {
    (Some(el_a), Some(el_b)) => {
      ignore(@web.el_set_attr(el_a, "id", "audit-transfer-id"))
      ignore(@web.el_set_attr(el_a, "data-which", "A"))
      ignore(@web.el_set_attr(el_b, "data-which", "B"))
      ignore(@web.el_append_child(body, el_a))
      ignore(@web.el_append_child(body, el_b))
      let cache = @web.ConnectedDomCache::new()
      let first_which = match cache.get("audit-transfer-id") {
        Some(el) => @web.el_get_attr(el, "data-which")
        None => None
      }
      // Transfer ID from connected el_a to connected el_b while el_a stays connected!
      ignore(@web.el_set_attr(el_a, "id", "audit-old-a"))
      ignore(@web.el_set_attr(el_b, "id", "audit-transfer-id"))
      let second_which = match cache.get("audit-transfer-id") {
        Some(el) => @web.el_get_attr(el, "data-which")
        None => None
      }
      let evicted_once = cache.evictions() == 1
      cache.clear()
      @web.el_remove(el_a)
      @web.el_remove(el_b)
      @web.dom_release(el_a)
      @web.dom_release(el_b)
      first_which == Some("A") && second_which == Some("B") && evicted_once
    }
    _ => false
  }

  // 4. New Med #5 & #6: Live browser hydration keeps controlled textarea/select values & updates stale `<a href>`!
  let hydrate_attrs_ok = match @web.dom_create("div") {
    Some(h_root) => {
      ignore(@web.el_set_attr(h_root, "id", "audit-hyd-root"))
      let wrap = match @web.dom_create("div") {
        Some(w) => w
        None => h_root
      }
      let ta = match @web.dom_create("textarea") {
        Some(e) => e
        None => h_root
      }
      let sel = match @web.dom_create("select") {
        Some(e) => e
        None => h_root
      }
      let oa = match @web.dom_create("option") {
        Some(e) => e
        None => h_root
      }
      ignore(@web.el_set_attr(oa, "value", "a"))
      ignore(@web.el_set_text(oa, "A"))
      let ob = match @web.dom_create("option") {
        Some(e) => e
        None => h_root
      }
      ignore(@web.el_set_attr(ob, "value", "b"))
      ignore(@web.el_set_text(ob, "B"))
      ignore(@web.el_append_child(sel, oa))
      ignore(@web.el_append_child(sel, ob))
      let anc = match @web.dom_create("a") {
        Some(e) => e
        None => h_root
      }
      ignore(@web.el_set_attr(anc, "href", "/stale-old"))
      ignore(@web.el_set_attr(anc, "data-stale", "yes"))
      ignore(@web.el_set_text(anc, "Link"))
      ignore(@web.el_append_child(wrap, ta))
      ignore(@web.el_append_child(wrap, sel))
      ignore(@web.el_append_child(wrap, anc))
      ignore(@web.el_append_child(h_root, wrap))
      ignore(@web.el_append_child(body, h_root))

      let bh3 = @web.BrowserHost::new()
      let ok_res = match bh3.mount_by_id("audit-hyd-root", tag="div") {
        Ok(root_nid) => {
          let hyd = @web.Hydrator::new()
          let view = fn(m : (String, String)) -> @web.VNode[(String, String)] {
            @web.vel("div", children=[
              @web.vel(
                "textarea",
                props=[@web.StrProp("value", m.0)],
                handlers=[
                  @web.on_event("input", fn(ev) {
                    match ev {
                      Input(p) => Some(("ta", p.value))
                      _ => None
                    }
                  }),
                ],
              ),
              @web.vel(
                "select",
                props=[@web.StrProp("value", m.1)],
                handlers=[
                  @web.on_event("change", fn(ev) {
                    match ev {
                      Input(p) => Some(("sel", p.value))
                      _ => None
                    }
                  }),
                ],
                children=[
                  @web.vel("option", attrs=[("value", "a")], children=[@web.vtext("A")]),
                  @web.vel("option", attrs=[("value", "b")], children=[@web.vtext("B")]),
                ],
              ),
              @web.vel("a", attrs=[("href", "/fresh-new")], children=[@web.vtext("Link")]),
            ])
          }
          let upd = fn(
            m : (String, String),
            msg : (String, String),
          ) -> ((String, String), Array[@web.Command[(String, String)]]) {
            if msg.0 == "ta" {
              ((msg.1, m.1), [])
            } else {
              ((m.0, msg.1), [])
            }
          }
          match hyd.hydrate(bh3, root_nid, ("kept-note", "b"), upd, view) {
            Ok((rt, rep)) => {
              let no_false_replay = rep.replayed_messages.is_empty() &&
                rt.model() == ("kept-note", "b")
              let ta_val_ok = @web.el_get_prop_str(ta, "value") == "kept-note"
              let sel_val_ok = @web.el_get_prop_str(sel, "value") == "b"
              let href_updated = @web.el_get_attr(anc, "href") ==
                Some("/fresh-new")
              let stale_removed = @web.el_get_attr(anc, "data-stale") == None
              rt.unmount()
              no_false_replay &&
              ta_val_ok &&
              sel_val_ok &&
              href_updated &&
              stale_removed
            }
            Err(_) => false
          }
        }
        Err(_) => false
      }
      @web.el_remove(h_root)
      @web.dom_release(anc)
      @web.dom_release(ob)
      @web.dom_release(oa)
      @web.dom_release(sel)
      @web.dom_release(ta)
      @web.dom_release(wrap)
      @web.dom_release(h_root)
      ok_res
    }
    None => false
  }

  // 5. A09: Thin WebIDL AudioContext/OscillatorNode/GainNode graph primitives work cleanly in Chromium!
  let audio_graph_ok = match @web.audio_context_create() {
    Some(ctx) => {
      let has_state = !@web.audio_context_state(ctx).is_empty()
      let osc_ok = match
        (
          @web.audio_context_create_oscillator(ctx),
          @web.audio_context_create_gain(ctx),
          @web.audio_context_destination(ctx),
        ) {
        (Some(osc), Some(g), Some(dst)) => {
          let wired = @web.oscillator_set_frequency(osc, 440.0) &&
            @web.gain_set_value(g, 0.0) &&
            @web.oscillator_connect_gain(osc, g) &&
            @web.gain_connect_destination(g, dst)
          @web.audio_destination_release(dst)
          @web.gain_release(g)
          @web.oscillator_release(osc)
          wired
        }
        _ => false
      }
      @web.audio_context_release(ctx)
      has_state && osc_ok
    }
    None => false
  }

  // 6. F-14 live Chromium detached-reference insertBefore recovery through BrowserHost + Runtime!
  let dom_mutation_recovery_ok = match @web.dom_create("div") {
    Some(f14_root) => {
      ignore(@web.el_set_attr(f14_root, "id", "audit-f14-root"))
      ignore(@web.el_append_child(body, f14_root))
      let bh4 = @web.BrowserHost::new()
      let ok_f14 = match bh4.mount_by_id("audit-f14-root", tag="div") {
        Ok(root_nid) => {
          let view_f14 = fn(items : Array[String]) -> @web.VNode[Array[String]] {
            let kids : Array[@web.VNode[Array[String]]] = []
            for k in items {
              kids.push(
                @web.vel(
                  "li",
                  key=Some(k),
                  attrs=[("id", "audit-f14-" + k)],
                  children=[@web.vtext(k)],
                ),
              )
            }
            @web.vel("ul", attrs=[("id", "audit-f14-ul")], children=kids)
          }
          match
            @web.Runtime::mount(
              bh4,
              root_nid,
              ["a", "b", "c"],
              fn(_m, next) { (next, []) },
              view_f14,
              auto_flush=false,
            ) {
            Ok(rt) => {
              // Externally detach <li>b</li> in the live DOM so insertBefore(..., b) throws NotFoundError!
              match @web.dom_get("audit-f14-b") {
                Some(dom_b) => {
                  @web.el_remove(dom_b)
                  @web.dom_release(dom_b)
                }
                None => ()
              }
              rt.dispatch(["d", "c", "e", "b"])
              let err_typed = match rt.flush() {
                Err(DomMutationFailed(_)) => true
                _ => false
              }
              let not_stuck_flushing = !rt.is_flushing()
              // Subsequent update cleanly rebuilds and converges the live DOM!
              rt.dispatch(["x", "y"])
              let recovered = rt.flush() == Ok(1)
              let live_ul_ok = match @web.dom_get("audit-f14-ul") {
                Some(ul_el) => {
                  let cnt = @web.el_child_count(ul_el)
                  let txt = @web.el_get_text(ul_el)
                  @web.dom_release(ul_el)
                  cnt == 2 && txt == "xy"
                }
                None => false
              }
              rt.unmount()
              err_typed && not_stuck_flushing && recovered && live_ul_ok
            }
            Err(_) => false
          }
        }
        Err(_) => false
      }
      @web.el_remove(f14_root)
      @web.dom_release(f14_root)
      ok_f14
    }
    None => false
  }

  // 7. F-14 live Chromium throwing `<input type="file">` controlled property write recovery!
  let file_input_prop_recovery_ok = match @web.dom_create("div") {
    Some(fi_root) => {
      ignore(@web.el_set_attr(fi_root, "id", "audit-f14-file-root"))
      ignore(@web.el_append_child(body, fi_root))
      let bh5 = @web.BrowserHost::new()
      let ok_fi = match bh5.mount_by_id("audit-f14-file-root", tag="div") {
        Ok(root_nid) => {
          let view_fi = fn(val : String) -> @web.VNode[String] {
            @web.vel(
              "input",
              attrs=[("id", "audit-f14-file"), ("type", "file")],
              props=[@web.StrProp("value", val)],
            )
          }
          match
            @web.Runtime::mount(
              bh5,
              root_nid,
              "",
              fn(_m, next) { (next, []) },
              view_fi,
              auto_flush=false,
            ) {
            Ok(rt) => {
              // Setting `<input type="file">.value` to a non-empty string throws InvalidStateError in browsers!
              rt.dispatch("C:\\fakepath\\blocked.txt")
              let err_typed = match rt.flush() {
                Err(DomMutationFailed("set_property_str")) => true
                _ => false
              }
              let not_stuck = !rt.is_flushing()
              // Subsequent valid update (`""`) rebuilds and converges cleanly!
              rt.dispatch("")
              let recovered = rt.flush() == Ok(1)
              let live_empty = match @web.dom_get("audit-f14-file") {
                Some(el) => {
                  let v = @web.el_get_prop_str(el, "value")
                  @web.dom_release(el)
                  v == ""
                }
                None => false
              }
              rt.unmount()
              err_typed && not_stuck && recovered && live_empty
            }
            Err(_) => false
          }
        }
        Err(_) => false
      }
      @web.el_remove(fi_root)
      @web.dom_release(fi_root)
      ok_fi
    }
    None => false
  }

  @web.dom_release(body)
  let all_ok = alias_ok &&
    adoption_tag_ok &&
    cache_transfer_ok &&
    hydrate_attrs_ok &&
    audio_graph_ok &&
    dom_mutation_recovery_ok &&
    file_input_prop_recovery_ok
  "{\"ok\":" +
  b(all_ok) +
  ",\"alias_ok\":" +
  b(alias_ok) +
  ",\"adoption_tag_ok\":" +
  b(adoption_tag_ok) +
  ",\"cache_transfer_ok\":" +
  b(cache_transfer_ok) +
  ",\"hydrate_attrs_ok\":" +
  b(hydrate_attrs_ok) +
  ",\"audio_graph_ok\":" +
  b(audio_graph_ok) +
  ",\"dom_mutation_recovery_ok\":" +
  b(dom_mutation_recovery_ok) +
  ",\"file_input_prop_recovery_ok\":" +
  b(file_input_prop_recovery_ok) +
  "}"
}
