///|
/// Comprehensive cross-target Milestone 2 tests for `ssr.mbt` (`HtmlServer`, `HtmlHydrate`)
/// and `router.mbt` (`resolve_url`, `RouteTable`, bubble-phase `BrowserRouter`)
/// (`SWB-015`, `SWB-016`, `SWB-021`, `SWB-025`, `SWB-026`).

///|
test "SWB-015 SWB-021 HtmlServer enforces shared safety policy, void elements, and CSP nonce-safe hydration payload" {
  let safe_tree : VNode[Unit] = vel(
    "div",
    attrs=[("class", "card"), ("data-title", "a&\"b'<>")],
    children=[
      vel("p", children=[vtext("Hello <world> & friends")]),
      vel("br"),
      vel(
        "input",
        attrs=[("type", "checkbox")],
        props=[BoolProp("checked", true), BoolProp("disabled", false)],
      ),
      vel(
        "input",
        attrs=[("type", "text")],
        props=[StrProp("value", "selune\"1")],
      ),
      vel("a", attrs=[("href", "/worlds/42?x=1#top")], children=[vtext("Go")]),
    ],
  )
  assert_eq(
    render_vnode_to_html(safe_tree),
    Ok(
      "<div class=\"card\" data-title=\"a&amp;&quot;b&#39;&lt;&gt;\"><p>Hello &lt;world&gt; &amp; friends</p><br><input type=\"checkbox\" checked><input type=\"text\" value=\"selune&quot;1\"><a href=\"/worlds/42?x=1#top\">Go</a></div>",
    ),
  )

  // Shared policy rejections matching BrowserHost/TestHost
  let bad_script : VNode[Unit] = vel("script", children=[vtext("alert(1)")])
  assert_eq(render_vnode_to_html(bad_script), Err(DisallowedRawTextTag("script")))

  let bad_style : VNode[Unit] = vel("STYLE", children=[vtext("body{}")])
  assert_eq(render_vnode_to_html(bad_style), Err(DisallowedRawTextTag("STYLE")))

  let bad_tag : VNode[Unit] = vel("div onclick=x")
  assert_eq(render_vnode_to_html(bad_tag), Err(InvalidTagName("div onclick=x")))

  let bad_attr : VNode[Unit] = vel("button", attrs=[("onclick", "alert(1)")])
  assert_eq(
    render_vnode_to_html(bad_attr),
    Err(EventHandlerAttrForbidden("onclick")),
  )

  let bad_url_js : VNode[Unit] = vel("a", attrs=[("href", "javascript:alert(1)")])
  assert_eq(
    render_vnode_to_html(bad_url_js),
    Err(UnsafeUrl(attr="href", url="javascript:alert(1)")),
  )

  let bad_url_data : VNode[Unit] = vel(
    "img",
    attrs=[("src", "data:text/html,<script>alert(1)</script>")],
  )
  assert_eq(
    render_vnode_to_html(bad_url_data),
    Err(UnsafeUrl(attr="src", url="data:text/html,<script>alert(1)</script>")),
  )

  let bad_url_proto : VNode[Unit] = vel("a", attrs=[("href", "//evil.example/x")])
  assert_eq(
    render_vnode_to_html(bad_url_proto),
    Err(UnsafeUrl(attr="href", url="//evil.example/x")),
  )

  let bad_url_backslash : VNode[Unit] = vel("a", attrs=[("href", "/\\evil.example/x")])
  assert_eq(
    render_vnode_to_html(bad_url_backslash),
    Err(UnsafeUrl(attr="href", url="/\\evil.example/x")),
  )

  let bad_void_child : VNode[Unit] = vel("input", children=[vtext("nope")])
  assert_eq(
    render_vnode_to_html(bad_void_child),
    Err(VoidElementCannotHaveChildren("input")),
  )

  let bad_prop : VNode[Unit] = vel("div", props=[StrProp("innerHTML", "<b>x</b>")])
  assert_eq(render_vnode_to_html(bad_prop), Err(InvalidAttrName("innerHTML")))

  // CSP nonce-safe hydration payload escapes </script>, <, >, &, U+2028, U+2029
  let hostile = "{\"msg\":\"</script><script>alert(1)</script>&\u{2028}\u{2029}\"}"
  match render_hydration_payload(hostile, nonce="abc123") {
    Ok(script_html) => {
      assert_eq(
        script_html.has_prefix(
          "<script id=\"selune-state\" type=\"application/json\" nonce=\"abc123\">",
        ),
        true,
      )
      assert_eq(script_html.contains("</script><script>"), false)
      assert_eq(script_html.contains("\\u003c/script\\u003e"), true)
      assert_eq(script_html.contains("\\u2028\\u2029"), true)
      assert_eq(script_html.has_suffix("</script>"), true)
    }
    Err(_) => fail("expected safe hydration payload")
  }
  assert_eq(
    render_hydration_payload("{}", nonce="bad nonce"),
    Err(InvalidNonce("bad nonce")),
  )
}

///|
struct HydrateModel {
  text : String
  checked : Bool
  selected : String
  ime_text : String
}

///|
#derive(Eq, Debug)
enum HydrateMsg {
  TextChanged(String)
  CheckedChanged(Bool)
  SelectChanged(String)
  ImeChanged(String)
}

///|
test "SWB-015 SWB-026 HtmlHydrate replays pre-hydration text/checked/selected once, defers composing, skips absent handler, recovers mismatch, and is idempotent" {
  let host = TestHost::new()
  let root = match Host::create_element(host, "div") {
    Ok(n) => n
    Err(_) => fail("root")
  }
  // Construct server-rendered DOM tree BEFORE client hydration mounts
  let server_tree : VNode[HydrateMsg] = vel("div", children=[
    vel("input", attrs=[("type", "text")], props=[StrProp("value", "")]),
    vel("input", attrs=[("type", "checkbox")], props=[BoolProp("checked", false)]),
    vel("select", props=[StrProp("value", "a")], children=[
      vel("option", attrs=[("value", "a")], children=[vtext("A")]),
      vel("option", attrs=[("value", "b")], children=[vtext("B")]),
    ]),
    vel("input", attrs=[("type", "text")], props=[StrProp("value", "ime-init")]),
    vel("input", attrs=[("type", "text")], props=[StrProp("value", "no-handler")]),
    // Intentional server/client tag mismatch: server sent <span>, client expects <p>
    vel("span", children=[vtext("stale-ssr")]),
  ])
  let wrapper = match mount_vnode(host, server_tree) {
    Ok(n) => n
    Err(_) => fail("mount server tree")
  }
  assert_eq(Host::append_child(host, root, wrapper), Ok(()))

  // Grab live server DOM children to simulate pre-hydration user/autofill edits
  let kids = match Host::children_of(host, wrapper) {
    Ok(ks) => ks
    Err(_) => fail("children")
  }
  let text_el = kids[0]
  let check_el = kids[1]
  let select_el = kids[2]
  let ime_el = kids[3]
  let no_handler_el = kids[4]

  assert_eq(host.simulate_user_value(text_el, "selune", sel_start=6, sel_end=6), Ok(()))
  assert_eq(host.simulate_user_checked(check_el, true), Ok(()))
  assert_eq(host.simulate_user_value(select_el, "b"), Ok(()))
  assert_eq(host.simulate_user_value(ime_el, "ni-hao", sel_start=6, sel_end=6), Ok(()))
  assert_eq(host.simulate_user_value(no_handler_el, "edited-unhandled"), Ok(()))

  let init_model : HydrateModel = {
    text: "",
    checked: false,
    selected: "a",
    ime_text: "ime-init",
  }
  let update = fn(m : HydrateModel, msg : HydrateMsg) -> (
    HydrateModel,
    Array[Command[HydrateMsg]],
  ) {
    match msg {
      TextChanged(s) => ({ ..m, text: s }, [])
      CheckedChanged(b) => ({ ..m, checked: b }, [])
      SelectChanged(s) => ({ ..m, selected: s }, [])
      ImeChanged(s) => ({ ..m, ime_text: s }, [])
    }
  }
  let view = fn(m : HydrateModel) -> VNode[HydrateMsg] {
    vel("div", children=[
      vel(
        "input",
        attrs=[("type", "text")],
        props=[StrProp("value", m.text)],
        handlers=[
          on_event("input", fn(ev) {
            match ev {
              Input(p) => Some(TextChanged(p.value))
              _ => None
            }
          }),
        ],
      ),
      vel(
        "input",
        attrs=[("type", "checkbox")],
        props=[BoolProp("checked", m.checked)],
        handlers=[
          on_event("change", fn(ev) {
            match ev {
              Input(p) => Some(CheckedChanged(p.value == "true"))
              _ => None
            }
          }),
        ],
      ),
      vel(
        "select",
        props=[StrProp("value", m.selected)],
        handlers=[
          on_event("change", fn(ev) {
            match ev {
              Input(p) => Some(SelectChanged(p.value))
              _ => None
            }
          }),
        ],
        children=[
          vel("option", attrs=[("value", "a")], children=[vtext("A")]),
          vel("option", attrs=[("value", "b")], children=[vtext("B")]),
        ],
      ),
      vel(
        "input",
        attrs=[("type", "text")],
        props=[StrProp("value", m.ime_text)],
        handlers=[
          on_event("input", fn(ev) {
            match ev {
              Input(p) => Some(ImeChanged(p.value))
              _ => None
            }
          }),
        ],
      ),
      // Control with no handler: must not crash during hydration replay
      vel("input", attrs=[("type", "text")], props=[StrProp("value", "no-handler")]),
      // Client expects <p> instead of server <span>
      vel("p", children=[vtext("client-recovered")]),
    ])
  }

  let hydrator = Hydrator::new()
  let (rt, report1) = match
    hydrator.hydrate(
      host,
      root,
      init_model,
      update,
      view,
      composing_nodes=[ime_el],
    ) {
    Ok(r) => r
    Err(_) => fail("hydrate 1")
  }

  // Replayed text, checked, and selected ONCE; deferred composing IME node; skipped no-handler safely!
  assert_eq(
    report1.replayed_messages,
    [TextChanged("selune"), CheckedChanged(true), SelectChanged("b")],
  )
  assert_eq(report1.deferred_composing_nodes, [ime_el])
  assert_eq(
    report1.diagnostics,
    [SubtreeTagMismatch(expected="p", actual="span")],
  )
  assert_eq(report1.replaced_subtrees, 1)
  assert_eq(report1.adopted_nodes > 0, true)

  // Model updated BEFORE reconcile, so live user edits were preserved instead of wiped!
  assert_eq(rt.model().text, "selune")
  assert_eq(rt.model().checked, true)
  assert_eq(rt.model().selected, "b")
  assert_eq(Host::get_property_str(host, text_el, "value"), Ok("selune"))
  assert_eq(Host::get_property_bool(host, check_el, "checked"), Ok(true))
  assert_eq(Host::get_property_str(host, select_el, "value"), Ok("b"))
  // Actively composing IME input was NOT overwritten by model's "ime-init"
  assert_eq(Host::get_property_str(host, ime_el, "value"), Ok("ni-hao"))
  assert_eq(rt.is_node_composing(ime_el), true)

  // Mismatched subtree was deterministically replaced with <p>client-recovered</p>
  let after_kids = match Host::children_of(host, wrapper) {
    Ok(ks) => ks
    Err(_) => fail("after children")
  }
  assert_eq(Host::node_tag(host, after_kids[5]), Ok("p"))
  assert_eq(host.render_html(after_kids[5]), "<p>client-recovered</p>")

  // Second hydration on the same root emits ZERO duplicate replay messages!
  let (_, report2) = match hydrator.hydrate(host, root, init_model, update, view) {
    Ok(r) => r
    Err(_) => fail("hydrate 2")
  }
  assert_eq(report2.replayed_messages, [])
  assert_eq(report2.diagnostics, [AlreadyHydrated])
  assert_eq(report2.adopted_nodes, 0)
  assert_eq(report2.replaced_subtrees, 0)
}

///|
test "SWB-026 HtmlHydrate recovers cleanly from child-count and text-node mismatches" {
  let host = TestHost::new()
  let root = match Host::create_element(host, "div") {
    Ok(n) => n
    Err(_) => fail("root")
  }
  // Server rendered <div><span>a</span></div> (1 child where client expects 2 children, and element where text expected)
  let server_v1 : VNode[Unit] = vel("div", children=[vel("span")])
  let server_el = match mount_vnode(host, server_v1) {
    Ok(n) => n
    Err(_) => fail("server mount")
  }
  assert_eq(Host::append_child(host, root, server_el), Ok(()))

  let hydrator = Hydrator::new()
  let (rt1, rep1) = match
    hydrator.hydrate(
      host,
      root,
      0,
      fn(m, _msg : Unit) { (m, []) },
      fn(_) { vel("div", children=[vtext("one"), vel("b", children=[vtext("two")])]) },
    ) {
    Ok(r) => r
    Err(_) => fail("hydrate child count")
  }
  assert_eq(rep1.diagnostics, [SubtreeChildCountMismatch(expected=2, actual=1)])
  assert_eq(rep1.replaced_subtrees, 1)
  assert_eq(host.render_html(root), "<div><div>one<b>two</b></div></div>")
  rt1.unmount()

  // TextNodeMismatch recovery: server rendered <div><span>wrong</span></div>, client expects <div>hello</div>
  let root2 = match Host::create_element(host, "div") {
    Ok(n) => n
    Err(_) => fail("root2")
  }
  let server_v2 : VNode[Unit] = vel("div", children=[vel("span", children=[vtext("wrong")])])
  let server_el2 = match mount_vnode(host, server_v2) {
    Ok(n) => n
    Err(_) => fail("server mount 2")
  }
  assert_eq(Host::append_child(host, root2, server_el2), Ok(()))
  let (_, rep2) = match
    hydrator.hydrate(
      host,
      root2,
      0,
      fn(m, _msg : Unit) { (m, []) },
      fn(_) { vel("div", children=[vtext("hello")]) },
    ) {
    Ok(r) => r
    Err(_) => fail("hydrate text mismatch")
  }
  assert_eq(rep2.diagnostics, [TextNodeMismatch])
  assert_eq(rep2.replaced_subtrees, 1)
  assert_eq(host.render_html(root2), "<div><div>hello</div></div>")

  // Hydration Phase 3 failure (e.g. duplicate key after replay) MUST leave root unhydrated so retry works cleanly!
  let root3 = match Host::create_element(host, "div") {
    Ok(n) => n
    Err(_) => fail("root3")
  }
  let server_inp = match Host::create_element(host, "input") {
    Ok(n) => n
    Err(_) => fail("server_inp")
  }
  assert_eq(Host::set_attr(host, server_inp, "type", "text"), Ok(()))
  assert_eq(Host::append_child(host, root3, server_inp), Ok(()))
  assert_eq(host.simulate_user_value(server_inp, "trigger-bad"), Ok(()))
  let hyd3 = Hydrator::new()
  let bad_view = fn(m : String) -> VNode[String] {
    if m == "trigger-bad" {
      // Duplicate sibling key causes Phase 3 reconciliation error!
      vel("div", children=[
        vel("span", key=Some("dup")),
        vel("span", key=Some("dup")),
      ])
    } else {
      vel(
        "input",
        attrs=[("type", "text")],
        props=[StrProp("value", m)],
        handlers=[
          on_event("input", fn(ev) {
            match ev {
              Input(p) => Some(p.value)
              _ => None
            }
          }),
        ],
      )
    }
  }
  let first_try = hyd3.hydrate(
    host,
    root3,
    "init",
    fn(_m, msg) { (msg, []) },
    bad_view,
  )
  match first_try {
    Err(DuplicateSiblingKey("dup")) => ()
    _ => fail("expected DuplicateSiblingKey on Phase 3 failure")
  }
  assert_eq(hyd3.is_hydrated(Host::host_id(host), root3), false)
  // Retry with a valid view succeeds cleanly and only THEN marks root hydrated!
  let good_view = fn(m : String) -> VNode[String] {
    vel(
      "input",
      attrs=[("type", "text")],
      props=[StrProp("value", m)],
      handlers=[
        on_event("input", fn(ev) {
          match ev {
            Input(p) => Some(p.value)
            _ => None
          }
        }),
      ],
    )
  }
  let (rt3, rep3) = match
    hyd3.hydrate(host, root3, "init", fn(_m, msg) { (msg, []) }, good_view) {
    Ok(v) => v
    Err(_) => fail("retry hydrate must succeed")
  }
  assert_eq(hyd3.is_hydrated(Host::host_id(host), root3), true)
  assert_eq(rt3.model(), "trigger-bad")
  assert_eq(rep3.replayed_messages, ["trigger-bad"])
}

///|
#derive(Eq, Debug)
enum AppRoute {
  Home
  World(String)
  Files(String)
  NotFound(String)
}

///|
test "SWB-016 SWB-025 SWB-026 BrowserRouter enforces URL normalization, bubble-phase link guards, capture coordination, once-only popstate, fallback, and focus/scroll" {
  // URL normalization & rejection
  assert_eq(
    resolve_url("https://selune.dev", "/app/", "worlds/../worlds/./42?tab=1#sec"),
    Ok({
      origin: "https://selune.dev",
      pathname: "/app/worlds/42",
      search: "?tab=1",
      hash: "#sec",
      href: "https://selune.dev/app/worlds/42?tab=1#sec",
    }),
  )
  assert_eq(
    resolve_url("https://selune.dev", "/app/", "javascript:alert(1)"),
    Err(UnsafeScheme("javascript")),
  )
  assert_eq(
    resolve_url("https://selune.dev", "/app/", "data:text/html,hi"),
    Err(UnsafeScheme("data")),
  )
  assert_eq(
    resolve_url("https://selune.dev", "/app/", "vbscript:msgbox(1)"),
    Err(UnsafeScheme("vbscript")),
  )
  assert_eq(
    resolve_url("https://selune.dev", "/app/", "//other.host/app/worlds/1"),
    Err(ProtocolRelative),
  )
  assert_eq(
    resolve_url("https://selune.dev", "/app/", "/\\other.host/app/worlds/1"),
    Err(BackslashUrl),
  )
  assert_eq(
    resolve_url("https://selune.dev", "/app/", "#section-2"),
    Err(HashOnlyLink),
  )
  assert_eq(
    resolve_url("https://selune.dev", "/app/", "https://other.host/app/worlds/1"),
    Err(CrossOrigin(expected="https://selune.dev", actual="https://other.host")),
  )

  // RouteTable with base href `/app/` and fallback
  let table : RouteTable[AppRoute] = RouteTable::new(
    fn(path) { NotFound(path) },
    base_path="/app/",
  )
  table.add("/", fn(_, _, _) { Some(Home) })
  table.add("/worlds/:id", fn(params, _, _) {
    match params.get("id") {
      Some(id) => Some(World(id))
      None => None
    }
  })
  table.add("/files/*rest", fn(params, _, _) {
    match params.get("rest") {
      Some(r) => Some(Files(r))
      None => None
    }
  })

  let router = match
    BrowserRouter::new(
      table,
      base_origin="https://selune.dev",
      initial_href="/app/",
      base_path="/app/",
      focus_target_ref=Some("main-heading"),
    ) {
    Ok(r) => r
    Err(_) => fail("router init")
  }
  assert_eq(router.current_route(), Home)

  let transitions : Array[(AppRoute, RouteTransition)] = []
  router.on_change(fn(r, tr) { transitions.push((r, tr)) })

  // Eligible unmodified primary click navigates via pushState without reload
  router.set_scroll_y(320)
  match router.handle_link_click(LinkClickEvent::primary("/app/worlds/42")) {
    Intercept(url~, route~, matched~) => {
      assert_eq(url.pathname, "/app/worlds/42")
      assert_eq(route, World("42"))
      assert_eq(matched, true)
    }
    Bypass(_) => fail("expected intercept")
  }
  assert_eq(router.current_route(), World("42"))
  assert_eq(router.push_count(), 1)
  assert_eq(router.scroll_y(), 0)
  assert_eq(transitions.length(), 1)

  // _self target is also eligible; resolves relative to current `/app/worlds/42`
  match
    router.handle_link_click(
      LinkClickEvent::primary("../files/maps/cave.json", target="_self"),
    ) {
    Intercept(route~, ..) => assert_eq(route, Files("maps/cave.json"))
    Bypass(_) => fail("expected _self intercept")
  }
  assert_eq(router.push_count(), 2)

  // Every ineligible click bypasses interception cleanly with 0 pushState calls
  let pushes_before = router.push_count()
  assert_eq(
    router.handle_link_click(LinkClickEvent::primary("/app/worlds/1", button=1)),
    Bypass(NonPrimaryButton(1)),
  )
  assert_eq(
    router.handle_link_click(LinkClickEvent::primary("/app/worlds/1", ctrl=true)),
    Bypass(ModifierPressed),
  )
  assert_eq(
    router.handle_link_click(LinkClickEvent::primary("/app/worlds/1", meta=true)),
    Bypass(ModifierPressed),
  )
  assert_eq(
    router.handle_link_click(LinkClickEvent::primary("/app/worlds/1", shift=true)),
    Bypass(ModifierPressed),
  )
  assert_eq(
    router.handle_link_click(LinkClickEvent::primary("/app/worlds/1", alt=true)),
    Bypass(ModifierPressed),
  )
  assert_eq(
    router.handle_link_click(LinkClickEvent::primary("/app/worlds/1", target="_blank")),
    Bypass(ExternalTarget("_blank")),
  )
  assert_eq(
    router.handle_link_click(LinkClickEvent::primary("/app/worlds/1", download=true)),
    Bypass(DownloadAttribute),
  )
  assert_eq(
    router.handle_link_click(
      LinkClickEvent::primary("/app/worlds/1", default_prevented=true),
    ),
    Bypass(DefaultPrevented),
  )
  assert_eq(
    router.handle_link_click(LinkClickEvent::primary("javascript:alert(1)")),
    Bypass(RejectedUrl(UnsafeScheme("javascript"))),
  )
  assert_eq(
    router.handle_link_click(LinkClickEvent::primary("data:text/html,x")),
    Bypass(RejectedUrl(UnsafeScheme("data"))),
  )
  assert_eq(
    router.handle_link_click(LinkClickEvent::primary("//other.host/app/worlds/1")),
    Bypass(RejectedUrl(ProtocolRelative)),
  )
  assert_eq(
    router.handle_link_click(LinkClickEvent::primary("/\\other.host/app/worlds/1")),
    Bypass(RejectedUrl(BackslashUrl)),
  )
  assert_eq(
    router.handle_link_click(LinkClickEvent::primary("#local-anchor")),
    Bypass(RejectedUrl(HashOnlyLink)),
  )
  assert_eq(
    router.handle_link_click(LinkClickEvent::primary("https://evil.dev/app/worlds/1")),
    Bypass(
      RejectedUrl(CrossOrigin(expected="https://selune.dev", actual="https://evil.dev")),
    ),
  )
  assert_eq(
    router.handle_link_click(LinkClickEvent::primary("/app/unmatched-page")),
    Bypass(UnmatchedRoute("/app/unmatched-page")),
  )
  assert_eq(router.push_count(), pushes_before)

  // SWB-025: Capture-phase delegated click prevents default -> bubble-phase router sees default_prevented and skips navigation
  let host = TestHost::new()
  let root = match Host::create_element(host, "div") {
    Ok(n) => n
    Err(_) => fail("root")
  }
  let heading = match Host::create_element(host, "h1") {
    Ok(n) => n
    Err(_) => fail("h1")
  }
  let link = match Host::create_element(host, "a") {
    Ok(n) => n
    Err(_) => fail("a")
  }
  assert_eq(Host::append_child(host, root, heading), Ok(()))
  assert_eq(Host::append_child(host, root, link), Ok(()))
  let _ = Host::add_listener(host, root, "click", true, false, fn(_) { true })
  let click_out = match
    host.dispatch_event(
      link,
      "click",
      Pointer({ client_x: 1.0, client_y: 1.0, button: 0, buttons: 1, pointer_id: 1 }),
    ) {
    Ok(o) => o
    Err(_) => fail("dispatch click")
  }
  assert_eq(click_out.default_prevented, true)
  assert_eq(
    router.handle_link_click(
      LinkClickEvent::primary("/app/worlds/77", default_prevented=click_out.default_prevented),
    ),
    Bypass(DefaultPrevented),
  )
  assert_eq(router.push_count(), pushes_before)

  // Popstate updates route model ONCE and restores saved scroll without calling pushState!
  let transitions_before_pop = transitions.length()
  let pop_tr = match router.handle_popstate("https://selune.dev/app/") {
    Ok(tr) => tr
    Err(_) => fail("popstate")
  }
  assert_eq(router.current_route(), Home)
  assert_eq(router.push_count(), pushes_before)
  assert_eq(router.popstate_count(), 1)
  assert_eq(pop_tr.is_popstate, true)
  assert_eq(pop_tr.scroll_y, 320)
  assert_eq(transitions.length(), transitions_before_pop + 1)

  // Unmatched route via programmatic navigation renders declared fallback cleanly
  let fallback_tr = match router.navigate("/app/does-not-exist", replace=true) {
    Ok(tr) => tr
    Err(_) => fail("fallback navigate")
  }
  assert_eq(router.current_route(), NotFound("/app/does-not-exist"))
  assert_eq(router.is_matched(), false)
  assert_eq(router.replace_count(), 1)
  assert_eq(fallback_tr.matched, false)

  // Post-navigation focus and scroll restoration
  let refs : Map[String, NodeId] = Map([("main-heading", heading)])
  assert_eq(apply_route_focus_and_scroll(fallback_tr, host, refs), true)
  assert_eq(host.focused(), Some(heading))
  assert_eq(host.scroll_log(), [heading])
}

///|
test "Med #4 router aligns WHATWG percent-encoded dot-segments, default ports, and current-URL relative/query resolution" {
  // 1. Percent-encoded dot-segments match WHATWG URL canonicalization
  assert_eq(normalize_url_path("/app/%2e%2e/help"), "/help")
  assert_eq(normalize_url_path("/app/%2E%2E/help"), "/help")
  assert_eq(normalize_url_path("/app/.%2e/help"), "/help")
  assert_eq(normalize_url_path("/app/%2e./help"), "/help")
  assert_eq(normalize_url_path("/app/%2e/help"), "/app/help")
  match resolve_url("https://example.com", "/", "/app/%2e%2e/help") {
    Ok(u) => assert_eq(u.pathname, "/help")
    Err(_) => fail("expected /app/%2e%2e/help -> /help")
  }

  // 2. Explicit default port (:443 on https, :80 on http) treated as same-origin; non-default rejected
  match
    resolve_url("https://example.com", "/", "https://example.com:443/docs") {
    Ok(u) => {
      assert_eq(u.origin, "https://example.com")
      assert_eq(u.pathname, "/docs")
    }
    Err(_) => fail("https://example.com:443 must match https://example.com")
  }
  match
    resolve_url("https://example.com:443", "/", "https://example.com/docs") {
    Ok(u) => assert_eq(u.origin, "https://example.com")
    Err(_) => fail("base origin :443 must normalize to default https origin")
  }
  match resolve_url("http://example.com", "/", "http://example.com:80/docs") {
    Ok(u) => {
      assert_eq(u.origin, "http://example.com")
      assert_eq(u.pathname, "/docs")
    }
    Err(_) => fail("http://example.com:80 must match http://example.com")
  }
  assert_eq(
    resolve_url("https://example.com", "/", "https://example.com:8443/docs")
    is Err(CrossOrigin(..)),
    true,
  )
  assert_eq(
    resolve_url("http://example.com", "/", "http://example.com:443/docs")
    is Err(CrossOrigin(..)),
    true,
  )

  // 3. Query-only and relative links on a nested route resolve against current URL (NOT fixed root base!)
  let table : RouteTable[String] = RouteTable::new(fn(p) { "404:" + p })
  table.add("/", fn(_, q, _) { Some("root" + q) })
  table.add("/docs/guide", fn(_, q, _) { Some("guide" + q) })
  table.add("/docs/api", fn(_, q, _) { Some("api" + q) })
  let router = match
    BrowserRouter::new(
      table,
      base_origin="https://example.com",
      initial_href="/docs/guide",
      base_path="/",
    ) {
    Ok(r) => r
    Err(_) => fail("router init")
  }
  assert_eq(router.current_route(), "guide")
  // Query-only link `?tab=2` MUST stay on `/docs/guide?tab=2`, NEVER jump to `/?tab=2`!
  match router.handle_link_click(LinkClickEvent::primary("?tab=2")) {
    Intercept(url~, route~, matched~) => {
      assert_eq(url.pathname, "/docs/guide")
      assert_eq(url.search, "?tab=2")
      assert_eq(route, "guide?tab=2")
      assert_eq(matched, true)
    }
    Bypass(_) => fail("query-only link on nested page must intercept")
  }
  // Sibling relative link `api` resolves against `/docs/guide` -> `/docs/api`
  match router.handle_link_click(LinkClickEvent::primary("api")) {
    Intercept(url~, route~, matched~) => {
      assert_eq(url.pathname, "/docs/api")
      assert_eq(route, "api")
      assert_eq(matched, true)
    }
    Bypass(_) => fail("relative sibling link must intercept")
  }
}

///|
test "Med #5 and #6 SSR serializes controlled textarea & select, baseline prevents false replay, and hydration reconciles stale DOM attributes" {
  // 1. SSR serializes controlled <textarea> content and <select> selected <option>
  let form_vnode : VNode[Unit] = vel("form", children=[
    vel("textarea", props=[StrProp("value", "hello <world> & \"you\"")]),
    vel(
      "select",
      props=[StrProp("value", "b")],
      children=[
        vel("option", attrs=[("value", "a")], children=[vtext("A")]),
        vel("option", attrs=[("value", "b")], children=[vtext("B")]),
      ],
    ),
  ])
  let html = match render_vnode_to_html(form_vnode) {
    Ok(s) => s
    Err(_) => fail("render_vnode_to_html failed")
  }
  assert_eq(
    html,
    "<form><textarea>hello &lt;world&gt; &amp; \"you\"</textarea><select><option value=\"a\">A</option><option value=\"b\" selected>B</option></select></form>",
  )

  // 2. Unedited empty <textarea> and unedited default-<select> (missing `selected`)
  //    MUST NOT fire spurious replay edits that wipe initial controlled model values!
  //    AND stale DOM attributes (`href="/old"`, `data-stale="1"`) MUST be reconciled!
  let host = TestHost::new()
  let root = match Host::create_element(host, "div") {
    Ok(n) => n
    Err(_) => fail("root")
  }
  // Simulate server DOM with un-serialized empty textarea, unselected select (defaults to "a"),
  // and stale anchor href="/old" + extra data-stale="1"
  let wrap = match Host::create_element(host, "div") {
    Ok(n) => n
    Err(_) => fail("wrap")
  }
  let ta = match Host::create_element(host, "textarea") {
    Ok(n) => n
    Err(_) => fail("ta")
  }
  let sel = match Host::create_element(host, "select") {
    Ok(n) => n
    Err(_) => fail("sel")
  }
  let opt_a = match Host::create_element(host, "option") {
    Ok(n) => n
    Err(_) => fail("opt_a")
  }
  ignore(Host::set_attr(host, opt_a, "value", "a"))
  let opt_a_txt = Host::create_text(host, "A")
  ignore(Host::append_child(host, opt_a, opt_a_txt))
  let opt_b = match Host::create_element(host, "option") {
    Ok(n) => n
    Err(_) => fail("opt_b")
  }
  ignore(Host::set_attr(host, opt_b, "value", "b"))
  let opt_b_txt = Host::create_text(host, "B")
  ignore(Host::append_child(host, opt_b, opt_b_txt))
  ignore(Host::append_child(host, sel, opt_a))
  ignore(Host::append_child(host, sel, opt_b))
  // Browser default for <select> without `selected` is first option ("a"); textarea is ""
  ignore(host.simulate_user_value(sel, "a"))
  ignore(host.simulate_user_value(ta, ""))
  let anchor = match Host::create_element(host, "a") {
    Ok(n) => n
    Err(_) => fail("a")
  }
  ignore(Host::set_attr(host, anchor, "href", "/old"))
  ignore(Host::set_attr(host, anchor, "data-stale", "1"))
  let anchor_txt = Host::create_text(host, "Go")
  ignore(Host::append_child(host, anchor, anchor_txt))
  ignore(Host::append_child(host, wrap, ta))
  ignore(Host::append_child(host, wrap, sel))
  ignore(Host::append_child(host, wrap, anchor))
  ignore(Host::append_child(host, root, wrap))

  let init_m = ("initial-note", "b")
  let view = fn(m : (String, String)) -> VNode[(String, String)] {
    vel("div", children=[
      vel(
        "textarea",
        props=[StrProp("value", m.0)],
        handlers=[
          on_event("input", fn(ev) {
            match ev {
              Input(p) => Some(("ta", p.value))
              _ => None
            }
          }),
        ],
      ),
      vel(
        "select",
        props=[StrProp("value", m.1)],
        handlers=[
          on_event("change", fn(ev) {
            match ev {
              Input(p) => Some(("sel", p.value))
              _ => None
            }
          }),
        ],
        children=[
          vel("option", attrs=[("value", "a")], children=[vtext("A")]),
          vel("option", attrs=[("value", "b")], children=[vtext("B")]),
        ],
      ),
      vel("a", attrs=[("href", "/new")], children=[vtext("Go")]),
    ])
  }
  let update = fn(
    m : (String, String),
    msg : (String, String),
  ) -> ((String, String), Array[Command[(String, String)]]) {
    if msg.0 == "ta" {
      ((msg.1, m.1), [])
    } else {
      ((m.0, msg.1), [])
    }
  }
  let hyd = Hydrator::new()
  let (rt, rep) = match hyd.hydrate(host, root, init_m, update, view) {
    Ok(v) => v
    Err(_) => fail("hydrate failed")
  }
  // ZERO spurious replay edits! Model keeps ("initial-note", "b") and DOM syncs to it!
  assert_eq(rep.replayed_messages, [])
  assert_eq(rt.model(), ("initial-note", "b"))
  assert_eq(Host::get_property_str(host, ta, "value"), Ok("initial-note"))
  assert_eq(Host::get_property_str(host, sel, "value"), Ok("b"))
  // Stale anchor `href="/old"` was reconciled to `"/new"` and `data-stale` was removed!
  assert_eq(Host::get_attr(host, anchor, "href"), Ok(Some("/new")))
  assert_eq(Host::get_attr(host, anchor, "data-stale"), Ok(None))
}

///|
test "Router preserves trailing directory slash on history publication and parses numeric ports (:0443, :0080)" {
  // 1. Numeric port normalization in origin comparison & resolve_url
  match
    resolve_url("https://example.com", "/", "https://example.com:0443/docs/") {
    Ok(u) => {
      assert_eq(u.origin, "https://example.com")
      assert_eq(u.pathname, "/docs/")
      assert_eq(u.href, "https://example.com/docs/")
    }
    Err(_) => fail("https://example.com:0443 must normalize to default https origin")
  }
  match
    resolve_url("https://example.com:000443", "/", "https://example.com/docs") {
    Ok(u) => assert_eq(u.origin, "https://example.com")
    Err(_) => fail("base origin :000443 must normalize to default https origin")
  }
  match
    resolve_url("http://example.com", "/", "http://example.com:0080/docs") {
    Ok(u) => {
      assert_eq(u.origin, "http://example.com")
      assert_eq(u.pathname, "/docs")
    }
    Err(_) => fail("http://example.com:0080 must normalize to default http origin")
  }
  match
    resolve_url("https://example.com:8443", "/", "https://example.com:08443/docs") {
    Ok(u) => assert_eq(u.origin, "https://example.com:8443")
    Err(_) => fail("leading-zero non-default port :08443 must match :8443")
  }
  match resolve_url("https://[::1]", "/", "https://[::1]:0443/docs/") {
    Ok(u) => {
      assert_eq(u.origin, "https://[::1]")
      assert_eq(u.pathname, "/docs/")
    }
    Err(_) => fail("IPv6 default port :0443 must match")
  }
  assert_eq(
    resolve_url("https://example.com", "/", "https://example.com:65536/docs")
    is Err(CrossOrigin(..)),
    true,
  )
  assert_eq(
    resolve_url("https://example.com:99999", "/", "/docs"),
    Err(InvalidBaseOrigin),
  )

  // 2. Trailing directory slash preserved on history publication (`/docs/` -> `/docs/?tab=2`)
  //    while matching route `/docs`, so subsequent relative link `page` resolves to `/docs/page`!
  let table : RouteTable[String] = RouteTable::new(fn(p) { "404:" + p })
  table.add("/docs", fn(_, q, _) { Some("docs" + q) })
  table.add("/docs/page", fn(_, q, _) { Some("docs-page" + q) })
  let router = match
    BrowserRouter::new(
      table,
      base_origin="https://example.com:0443",
      initial_href="/docs/",
      base_path="/",
    ) {
    Ok(r) => r
    Err(_) => fail("router init")
  }
  assert_eq(router.current_route(), "docs")
  assert_eq(router.current_url().pathname, "/docs/")

  match router.handle_link_click(LinkClickEvent::primary("?tab=2")) {
    Intercept(url~, route~, matched~) => {
      assert_eq(url.pathname, "/docs/")
      assert_eq(url.search, "?tab=2")
      assert_eq(url.href, "https://example.com/docs/?tab=2")
      assert_eq(route, "docs?tab=2")
      assert_eq(matched, true)
    }
    Bypass(_) => fail("query-only link from /docs/ must intercept")
  }
  assert_eq(router.history_log(), [("push", "/docs/?tab=2")])

  // Subsequent relative link `page` MUST resolve to `/docs/page`, NEVER `/page`!
  match router.handle_link_click(LinkClickEvent::primary("page")) {
    Intercept(url~, route~, matched~) => {
      assert_eq(url.pathname, "/docs/page")
      assert_eq(url.href, "https://example.com/docs/page")
      assert_eq(route, "docs-page")
      assert_eq(matched, true)
    }
    Bypass(_) => fail("relative link `page` from /docs/?tab=2 must intercept as /docs/page")
  }
  assert_eq(router.history_log(), [
    ("push", "/docs/?tab=2"),
    ("push", "/docs/page"),
  ])
}

///|
test "SSR and hydration normalize option text with HTML ASCII whitespace strip-and-collapse rules and replay zero edits" {
  // 1. SSR marks `<option> b </option>` selected when controlled `<select>` value is `"b"`,
  //    and collapses internal TAB/LF/FF/CR/SPACE identically to HTMLOptionElement.value!
  let select_vnode : VNode[Unit] = vel(
    "select",
    props=[StrProp("value", "b")],
    children=[
      vel("option", children=[vtext(" a ")]),
      vel("option", children=[vtext(" b ")]),
      vel("option", children=[vtext("\t hello \n\r\f world \n")]),
    ],
  )
  let html = match render_vnode_to_html(select_vnode) {
    Ok(s) => s
    Err(_) => fail("render_vnode_to_html failed")
  }
  assert_eq(
    html,
    "<select><option> a </option><option selected> b </option><option>\t hello \n\r\f world \n</option></select>",
  )

  let select_collapsed : VNode[Unit] = vel(
    "select",
    props=[StrProp("value", "hello world")],
    children=[
      vel("option", children=[vtext(" a ")]),
      vel("option", children=[vtext("\t hello \n\r\f world \n")]),
    ],
  )
  let html2 = match render_vnode_to_html(select_collapsed) {
    Ok(s) => s
    Err(_) => fail("render_vnode_to_html 2 failed")
  }
  assert_eq(
    html2,
    "<select><option> a </option><option selected>\t hello \n\r\f world \n</option></select>",
  )

  // 2. Hydration of untouched `<select>` containing `<option> a </option>` and `<option> b </option>`
  //    with controlled value `"b"`:
  //    (a) Even when server HTML lacks `selected` so browser defaulted live value to `"a"`,
  //        baseline reconstruction collapses `" a "` -> `"a"` == live `"a"`, replaying ZERO messages!
  let host = TestHost::new()
  let root = match Host::create_element(host, "div") {
    Ok(n) => n
    Err(_) => fail("root")
  }
  let sel = match Host::create_element(host, "select") {
    Ok(n) => n
    Err(_) => fail("sel")
  }
  let oa = match Host::create_element(host, "option") {
    Ok(n) => n
    Err(_) => fail("oa")
  }
  ignore(Host::append_child(host, oa, Host::create_text(host, " a ")))
  let ob = match Host::create_element(host, "option") {
    Ok(n) => n
    Err(_) => fail("ob")
  }
  ignore(Host::append_child(host, ob, Host::create_text(host, " b ")))
  ignore(Host::append_child(host, sel, oa))
  ignore(Host::append_child(host, sel, ob))
  ignore(Host::append_child(host, root, sel))
  // Browser computes `option.value === "a"` for `<option> a </option>`!
  ignore(host.simulate_user_value(sel, "a"))

  let view = fn(m : String) -> VNode[String] {
    vel(
      "select",
      props=[StrProp("value", m)],
      handlers=[
        on_event("change", fn(ev) {
          match ev {
            Input(p) => Some(p.value)
            _ => None
          }
        }),
      ],
      children=[
        vel("option", children=[vtext(" a ")]),
        vel("option", children=[vtext(" b ")]),
      ],
    )
  }
  let hyd = Hydrator::new()
  let (rt, rep) = match
    hyd.hydrate(host, root, "b", fn(_m, msg) { (msg, []) }, view) {
    Ok(v) => v
    Err(_) => fail("hydrate untouched select failed")
  }
  assert_eq(rep.replayed_messages, [])
  assert_eq(rt.model(), "b")
  assert_eq(Host::get_property_str(host, sel, "value"), Ok("b"))

  // (b) When SSR marked `<option selected> b </option>` and browser live value is `"b"`,
  //     baseline collapses `" b "` -> `"b"` == live `"b"`, also replaying ZERO messages!
  let host2 = TestHost::new()
  let root2 = match Host::create_element(host2, "div") {
    Ok(n) => n
    Err(_) => fail("root2")
  }
  let sel2 = match Host::create_element(host2, "select") {
    Ok(n) => n
    Err(_) => fail("sel2")
  }
  let oa2 = match Host::create_element(host2, "option") {
    Ok(n) => n
    Err(_) => fail("oa2")
  }
  ignore(Host::append_child(host2, oa2, Host::create_text(host2, " a ")))
  let ob2 = match Host::create_element(host2, "option") {
    Ok(n) => n
    Err(_) => fail("ob2")
  }
  ignore(Host::set_attr(host2, ob2, "selected", ""))
  ignore(Host::append_child(host2, ob2, Host::create_text(host2, " b ")))
  ignore(Host::append_child(host2, sel2, oa2))
  ignore(Host::append_child(host2, sel2, ob2))
  ignore(Host::append_child(host2, root2, sel2))
  ignore(host2.simulate_user_value(sel2, "b"))
  let hyd2 = Hydrator::new()
  let (rt2, rep2) = match
    hyd2.hydrate(host2, root2, "b", fn(_m, msg) { (msg, []) }, view) {
    Ok(v) => v
    Err(_) => fail("hydrate ssr-selected select failed")
  }
  assert_eq(rep2.replayed_messages, [])
  assert_eq(rt2.model(), "b")
  assert_eq(Host::get_property_str(host2, sel2, "value"), Ok("b"))
}

///|
test "SSR and hydration recursively collect nested element text inside <option> (e.g. <option><span> a </span></option>)" {
  // 1. SSR marks `<option selected><span> b </span></option>` when controlled value is `"b"`
  let ssr_select : VNode[Unit] = vel(
    "select",
    props=[StrProp("value", "b")],
    children=[
      vel("option", children=[vel("span", children=[vtext(" a ")])]),
      vel("option", children=[vel("span", children=[vtext(" b ")])]),
    ],
  )
  assert_eq(
    render_vnode_to_html(ssr_select),
    Ok(
      "<select><option><span> a </span></option><option selected><span> b </span></option></select>",
    ),
  )

  let view = fn(m : String) -> VNode[String] {
    vel(
      "select",
      props=[StrProp("value", m)],
      handlers=[
        on_event("change", fn(ev) {
          match ev {
            Input(p) => Some(p.value)
            _ => None
          }
        }),
      ],
      children=[
        vel("option", children=[vel("span", children=[vtext(" a ")])]),
        vel("option", children=[vel("span", children=[vtext(" b ")])]),
        vel("option", children=[vel("span", children=[vtext(" c ")])]),
      ],
    )
  }

  // Helper to build live `<select><option><span> a </span></option><option><span> b </span></option><option><span> c </span></option></select>`
  let build_nested_dom = fn() -> (TestHost, NodeId, NodeId) {
    let host = TestHost::new()
    let root = match Host::create_element(host, "div") {
      Ok(n) => n
      Err(_) => abort("root")
    }
    let sel = match Host::create_element(host, "select") {
      Ok(n) => n
      Err(_) => abort("sel")
    }
    for label in [" a ", " b ", " c "] {
      let opt = match Host::create_element(host, "option") {
        Ok(n) => n
        Err(_) => abort("opt")
      }
      let span = match Host::create_element(host, "span") {
        Ok(n) => n
        Err(_) => abort("span")
      }
      ignore(Host::append_child(host, span, Host::create_text(host, label)))
      ignore(Host::append_child(host, opt, span))
      ignore(Host::append_child(host, sel, opt))
    }
    ignore(Host::append_child(host, root, sel))
    (host, root, sel)
  }

  // 2. Untouched live `<option><span> a </span></option>` (browser defaulted live value `"a"`)
  //    with client expecting `"b"`: baseline MUST collect `" a "` recursively -> `"a"`,
  //    matching live `"a"` so ZERO edits are falsely replayed!
  let (host1, root1, sel1) = build_nested_dom()
  ignore(host1.simulate_user_value(sel1, "a"))
  let (rt1, rep1) = match
    Hydrator::new().hydrate(host1, root1, "b", fn(_m, msg) { (msg, []) }, view) {
    Ok(v) => v
    Err(_) => fail("hydrate untouched nested option failed")
  }
  assert_eq(rep1.replayed_messages, [])
  assert_eq(rt1.model(), "b")
  assert_eq(Host::get_property_str(host1, sel1, "value"), Ok("b"))

  // 3. Actual user edit before hydration (user chose `"c"` while baseline is `"a"` and client expects `"b"`):
  //    user edit `"c"` MUST be replayed once and preserved!
  let (host2, root2, sel2) = build_nested_dom()
  ignore(host2.simulate_user_value(sel2, "c"))
  let (rt2, rep2) = match
    Hydrator::new().hydrate(host2, root2, "b", fn(_m, msg) { (msg, []) }, view) {
    Ok(v) => v
    Err(_) => fail("hydrate edited nested option failed")
  }
  assert_eq(rep2.replayed_messages, ["c"])
  assert_eq(rt2.model(), "c")
  assert_eq(Host::get_property_str(host2, sel2, "value"), Ok("c"))

  // 4. Deeply nested multi-element option text collapses ASCII whitespace identically to SSR
  let host3 = TestHost::new()
  let root3 = match Host::create_element(host3, "div") {
    Ok(n) => n
    Err(_) => fail("root3")
  }
  let sel3 = match Host::create_element(host3, "select") {
    Ok(n) => n
    Err(_) => fail("sel3")
  }
  let opt3 = match Host::create_element(host3, "option") {
    Ok(n) => n
    Err(_) => fail("opt3")
  }
  let s1 = match Host::create_element(host3, "span") {
    Ok(n) => n
    Err(_) => fail("s1")
  }
  let s2 = match Host::create_element(host3, "em") {
    Ok(n) => n
    Err(_) => fail("s2")
  }
  ignore(Host::append_child(host3, s1, Host::create_text(host3, "\t hello ")))
  ignore(Host::append_child(host3, s2, Host::create_text(host3, "\n world \r")))
  ignore(Host::append_child(host3, opt3, s1))
  ignore(Host::append_child(host3, opt3, s2))
  let opt4 = match Host::create_element(host3, "option") {
    Ok(n) => n
    Err(_) => fail("opt4")
  }
  ignore(Host::append_child(host3, opt4, Host::create_text(host3, "other")))
  ignore(Host::append_child(host3, sel3, opt3))
  ignore(Host::append_child(host3, sel3, opt4))
  ignore(Host::append_child(host3, root3, sel3))
  ignore(host3.simulate_user_value(sel3, "hello world"))
  let view3 = fn(m : String) -> VNode[String] {
    vel(
      "select",
      props=[StrProp("value", m)],
      handlers=[
        on_event("change", fn(ev) {
          match ev {
            Input(p) => Some(p.value)
            _ => None
          }
        }),
      ],
      children=[
        vel("option", children=[
          vel("span", children=[vtext("\t hello ")]),
          vel("em", children=[vtext("\n world \r")]),
        ]),
        vel("option", children=[vtext("other")]),
      ],
    )
  }
  let (rt3, rep3) = match
    Hydrator::new().hydrate(
      host3,
      root3,
      "other",
      fn(_m, msg) { (msg, []) },
      view3,
    ) {
    Ok(v) => v
    Err(_) => fail("hydrate deep nested option failed")
  }
  assert_eq(rep3.replayed_messages, [])
  assert_eq(rt3.model(), "other")
  assert_eq(Host::get_property_str(host3, sel3, "value"), Ok("other"))
}
