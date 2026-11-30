///|
/// Comprehensive cross-target Milestone 2 tests for `host.mbt`, `vdom.mbt`, and `runtime.mbt`
/// (`SWB-004`..`SWB-011`, `SWB-023`..`SWB-025`). Runs identically across `native`, `js`, and `wasm-gc`.

///|
test "SWB-023 opaque NodeId rejects foreign host, freed handles after reuse, cycles, and moves cleanly on TestHost and BrowserHost" {
  // TestHost verification
  let h1 = TestHost::new()
  let h2 = TestHost::new()
  let p = match Host::create_element(h1, "div") {
    Ok(n) => n
    Err(_) => fail("create p")
  }
  let c = match Host::create_element(h1, "span") {
    Ok(n) => n
    Err(_) => fail("create c")
  }
  let p2 = match Host::create_element(h1, "section") {
    Ok(n) => n
    Err(_) => fail("create p2")
  }
  let foreign = match Host::create_element(h2, "div") {
    Ok(n) => n
    Err(_) => fail("create foreign")
  }
  // Foreign host rejection before mutation
  assert_eq(Host::append_child(h1, p, foreign), Err(ForeignHostHandle))
  assert_eq(Host::set_attr(h2, p, "id", "x"), Err(ForeignHostHandle))
  assert_eq(Host::children_of(h1, p), Ok([]))

  // Append and cycle detection
  assert_eq(Host::append_child(h1, p, c), Ok(()))
  assert_eq(Host::append_child(h1, p, p), Err(CycleDetected))
  assert_eq(Host::append_child(h1, c, p), Err(CycleDetected))
  assert_eq(Host::insert_before(h1, c, p, None), Err(CycleDetected))
  assert_eq(Host::children_of(h1, p), Ok([c]))
  assert_eq(Host::children_of(h1, c), Ok([]))

  // Reparenting moves cleanly without duplicating
  assert_eq(Host::append_child(h1, p2, c), Ok(()))
  assert_eq(Host::children_of(h1, p), Ok([]))
  assert_eq(Host::children_of(h1, p2), Ok([c]))
  assert_eq(Host::parent_of(h1, c), Ok(Some(p2)))

  // Freed handle rejected even after slot reuse bumps generation
  let freed_slot = c.slot()
  assert_eq(Host::release_node(h1, c), Ok(()))
  assert_eq(Host::set_attr(h1, c, "class", "dead"), Err(FreedHandle))
  assert_eq(Host::append_child(h1, p, c), Err(FreedHandle))
  let reused = match Host::create_element(h1, "em") {
    Ok(n) => n
    Err(_) => fail("reused slot")
  }
  assert_eq(reused.slot(), freed_slot)
  assert_eq(reused.generation() > c.generation(), true)
  assert_eq(Host::set_attr(h1, c, "class", "stale"), Err(FreedHandle))
  assert_eq(Host::set_attr(h1, reused, "class", "fresh"), Ok(()))

  // Separate DOM properties vs HTML attributes
  let inp = match Host::create_element(h1, "input") {
    Ok(n) => n
    Err(_) => fail("create input")
  }
  assert_eq(Host::set_attr(h1, inp, "value", "initial"), Ok(()))
  assert_eq(Host::set_property_str(h1, inp, "value", "edited"), Ok(()))
  assert_eq(Host::get_attr(h1, inp, "value"), Ok(Some("initial")))
  assert_eq(Host::get_property_str(h1, inp, "value"), Ok("edited"))
  assert_eq(Host::set_property_bool(h1, inp, "checked", true), Ok(()))
  assert_eq(Host::get_property_bool(h1, inp, "checked"), Ok(true))
  assert_eq(Host::get_attr(h1, inp, "checked"), Ok(None))

  // Identical safety & handle checks on BrowserHost
  let b1 = BrowserHost::new()
  let b2 = BrowserHost::new()
  let bp = match Host::create_element(b1, "div") {
    Ok(n) => n
    Err(_) => fail("browser create p")
  }
  let bc = match Host::create_element(b1, "button") {
    Ok(n) => n
    Err(_) => fail("browser create c")
  }
  let bf = match Host::create_element(b2, "div") {
    Ok(n) => n
    Err(_) => fail("browser foreign")
  }
  assert_eq(Host::append_child(b1, bp, bf), Err(ForeignHostHandle))
  assert_eq(Host::append_child(b1, bp, bc), Ok(()))
  assert_eq(Host::append_child(b1, bc, bp), Err(CycleDetected))
  assert_eq(Host::release_node(b1, bc), Ok(()))
  assert_eq(Host::set_attr(b1, bc, "id", "stale"), Err(FreedHandle))
  assert_eq(
    Host::create_element(b1, "script"),
    Err(UnsafeMarkup(DisallowedRawTextTag("script"))),
  )
  assert_eq(
    Host::set_attr(b1, bp, "onclick", "alert(1)"),
    Err(UnsafeMarkup(EventHandlerAttrForbidden("onclick"))),
  )
  assert_eq(
    Host::set_attr(b1, bp, "href", "javascript:alert(1)"),
    Err(UnsafeMarkup(UnsafeUrl(attr="href", url="javascript:alert(1)"))),
  )
  assert_eq(
    Host::set_property_str(b1, bp, "innerHTML", "<b>x</b>"),
    Err(UnsafeMarkup(InvalidAttrName("innerHTML"))),
  )
}

///|
fn[H : Host] assert_keyed_reorder_on_host(host : H) -> Unit raise {
  let container = match host.create_element("ul") {
    Ok(n) => n
    Err(_) => fail("create ul")
  }
  let ctx : ReconcileContext[Unit] = ReconcileContext::noop()
  let list1 : Array[VNode[Unit]] = [
    vel("li", key=Some("A"), children=[vtext("Item A")]),
    vel("li", key=Some("B"), children=[vtext("Item B")]),
    vel("li", key=Some("C"), children=[vtext("Item C")]),
    vel("li", key=Some("D"), children=[vtext("Item D")]),
  ]
  let (m1, diff1) = match reconcile_children(host, container, [], list1, ctx) {
    Ok(r) => r
    Err(_) => fail("initial reconcile")
  }
  assert_eq(diff1.kept, 0)
  assert_eq(diff1.inserted, 4)
  assert_eq(diff1.removed, 0)
  let h_a = m1[0].node_id
  let h_b = m1[1].node_id
  let h_c = m1[2].node_id
  let h_d = m1[3].node_id

  // Reorder [A, B, C, D] -> [C, A, E]
  let list2 : Array[VNode[Unit]] = [
    vel("li", key=Some("C"), children=[vtext("Item C updated")]),
    vel("li", key=Some("A"), children=[vtext("Item A")]),
    vel("li", key=Some("E"), children=[vtext("Item E")]),
  ]
  let (m2, diff2) = match reconcile_children(host, container, m1, list2, ctx) {
    Ok(r) => r
    Err(_) => fail("reorder reconcile")
  }
  assert_eq(diff2.kept, 2)
  assert_eq(diff2.inserted, 1)
  assert_eq(diff2.removed, 2)
  assert_eq(m2.length(), 3)
  // Exact retained handles hC and hA at positions 0 and 1!
  assert_eq(m2[0].node_id, h_c)
  assert_eq(m2[1].node_id, h_a)
  let h_e = m2[2].node_id
  assert_eq(host.children_of(container), Ok([h_c, h_a, h_e]))
  // Removed handles hB and hD were released (stale handles fail with FreedHandle)
  assert_eq(host.set_attr(h_b, "data-x", "1"), Err(FreedHandle))
  assert_eq(host.set_attr(h_d, "data-x", "1"), Err(FreedHandle))

  // Duplicate sibling keys rejected BEFORE any DOM mutation!
  let bad_list : Array[VNode[Unit]] = [
    vel("li", key=Some("k1"), children=[vtext("1")]),
    vel("li", key=Some("k1"), children=[vtext("2")]),
  ]
  let dup_res = reconcile_children(host, container, m2, bad_list, ctx)
  match dup_res {
    Err(DuplicateSiblingKey(k)) => assert_eq(k, "k1")
    _ => fail("expected DuplicateSiblingKey(\"k1\")")
  }
  // Container children MUST remain completely intact
  assert_eq(host.children_of(container), Ok([h_c, h_a, h_e]))
}

///|
test "SWB-005 SWB-023 keyed reconciliation retains exact NodeIds on reorder and rejects duplicate keys before mutation" {
  assert_keyed_reorder_on_host(TestHost::new())
  assert_keyed_reorder_on_host(BrowserHost::new())
}

///|
test "SWB-005 ComponentScheduler flushes only dirty components in parent-before-child order" {
  let sched = ComponentScheduler::new()
  let mut sibling_renders = 0
  let mut unmounted_child_renders = 0
  sched.register("child", 2, fn() { () })
  sched.register("sibling", 1, fn() { sibling_renders += 1 })
  sched.register("unmounted_child", 2, fn() { unmounted_child_renders += 1 })
  sched.register("parent", 0, fn() { sched.unmount("unmounted_child") })

  // Mark child and unmounted_child dirty BEFORE parent; keep sibling clean
  sched.mark_dirty("child")
  sched.mark_dirty("unmounted_child")
  sched.mark_dirty("parent")
  let rendered = sched.flush_dirty()
  assert_eq(rendered, 2)
  assert_eq(sched.render_log(), ["parent", "child"])
  assert_eq(sibling_renders, 0)
  assert_eq(unmounted_child_renders, 0)
}

///|
enum CmdTestMsg {
  StartLatest(String, String)
  StartQueue(String)
  StartConcurrent(String)
  Done(String)
}

///|
test "SWB-006 SWB-024 Runtime enforces Latest abort+stale discard, Queue FIFO, Concurrent overlap, exhaustion, and unmount teardown" {
  let host = TestHost::new()
  let root = match Host::create_element(host, "div") {
    Ok(n) => n
    Err(_) => fail("root")
  }
  let log : Array[String] = []
  let cbs : Map[String, (CmdTestMsg) -> Unit] = Map([])
  let aborted : Array[String] = []
  let queue_started : Array[String] = []

  let rt = match
    Runtime::mount(
      host,
      root,
      0,
      fn(model, msg) {
        match msg {
          StartLatest(owner, tag) =>
            (
              model,
              [
                Command::perform_scoped(owner, "search", Latest, fn(done) {
                  cbs[tag] = done
                  AbortHandle::new(fn() { aborted.push(tag) })
                }),
              ],
            )
          StartQueue(tag) =>
            (
              model,
              [
                Command::perform("save", Queue, fn(done) {
                  queue_started.push(tag)
                  cbs[tag] = done
                  AbortHandle::new(fn() { aborted.push(tag) })
                }),
              ],
            )
          StartConcurrent(tag) =>
            (
              model,
              [
                Command::perform("fetch", Concurrent, fn(done) {
                  cbs[tag] = done
                  AbortHandle::new(fn() { aborted.push(tag) })
                }),
              ],
            )
          Done(tag) => {
            log.push(tag)
            (model + 1, [])
          }
        }
      },
      fn(m) { vel("div", children=[vtext(m.to_string())]) },
    ) {
    Ok(r) => r
    Err(_) => fail("mount")
  }

  // SWB-006: C1 Latest("search") superseded by C1 gen-2 while C2 Latest("search") stays unaffected
  rt.dispatch(StartLatest("C1", "c1_g1"))
  rt.dispatch(StartLatest("C2", "c2_g1"))
  assert_eq(rt.flush(), Ok(2))
  rt.dispatch(StartLatest("C1", "c1_g2"))
  assert_eq(rt.flush(), Ok(1))
  // c1_g1 aborted once, c2_g1 NOT aborted
  assert_eq(aborted, ["c1_g1"])
  // Late completion of c1_g1 is discarded even after abort
  match cbs.get("c1_g1") {
    Some(cb) => cb(Done("c1_g1"))
    None => fail("missing c1_g1")
  }
  assert_eq(rt.settle(8), Ok(0))
  assert_eq(log, [])
  // Both c1_g2 and c2_g1 deliver once
  match cbs.get("c1_g2") {
    Some(cb) => cb(Done("c1_g2"))
    None => fail("missing c1_g2")
  }
  match cbs.get("c2_g1") {
    Some(cb) => cb(Done("c2_g1"))
    None => fail("missing c2_g1")
  }
  assert_eq(rt.settle(8), Ok(2))
  assert_eq(log, ["c1_g2", "c2_g1"])

  // SWB-006: Wrapping epoch (0, 1_000_000) -> (1, 1) and fail-closed exhaustion (1_000_000, 1_000_000)
  rt.set_latest_gate("CWrap", "search", CommandSwitchGate::at_state(0, 1000000))
  rt.dispatch(StartLatest("CWrap", "wrap_ok"))
  assert_eq(rt.flush(), Ok(1))
  match cbs.get("wrap_ok") {
    Some(cb) => cb(Done("wrap_ok"))
    None => fail("missing wrap_ok")
  }
  assert_eq(rt.settle(8), Ok(1))
  assert_eq(log.contains("wrap_ok"), true)

  rt.set_latest_gate(
    "CExhaust",
    "search",
    CommandSwitchGate::at_state(1000000, 1000000),
  )
  rt.dispatch(StartLatest("CExhaust", "exhausted"))
  assert_eq(rt.flush(), Ok(1))
  assert_eq(cbs.contains("exhausted"), false)
  assert_eq(
    rt.command_errors(),
    [GenerationExhausted(owner="CExhaust", key="search")],
  )

  // SWB-024: Queue FIFO — q2 MUST NOT start until q1 settles
  rt.dispatch(StartQueue("q1"))
  rt.dispatch(StartQueue("q2"))
  assert_eq(rt.flush(), Ok(2))
  assert_eq(queue_started, ["q1"])
  match cbs.get("q1") {
    Some(cb) => cb(Done("q1"))
    None => fail("missing q1")
  }
  // Completing q1 starts q2 strictly afterwards
  assert_eq(queue_started, ["q1", "q2"])
  match cbs.get("q2") {
    Some(cb) => cb(Done("q2"))
    None => fail("missing q2")
  }
  assert_eq(rt.settle(8), Ok(2))

  // SWB-024: Concurrent overlap + unmount cancels c3 and discards late completion
  rt.dispatch(StartConcurrent("c1"))
  rt.dispatch(StartConcurrent("c2"))
  rt.dispatch(StartConcurrent("c3"))
  assert_eq(rt.flush(), Ok(3))
  match cbs.get("c2") {
    Some(cb) => cb(Done("c2"))
    None => fail("missing c2")
  }
  match cbs.get("c1") {
    Some(cb) => cb(Done("c1"))
    None => fail("missing c1")
  }
  assert_eq(rt.settle(8), Ok(2))
  let count_before_unmount = rt.model()
  rt.unmount()
  assert_eq(aborted.contains("c3"), true)
  match cbs.get("c3") {
    Some(cb) => cb(Done("c3"))
    None => fail("missing c3")
  }
  assert_eq(rt.model(), count_before_unmount)
  assert_eq(log.contains("c3"), false)
}

///|
enum RefMsg {
  Reorder
  FocusSlotAndStale
  ScrollAndMeasure
  Measured(DomRect)
}

///|
test "SWB-007 post-commit synchronous ref commands, focus preservation on reorder, and stale ref safety" {
  let host = TestHost::new()
  let root = match Host::create_element(host, "div") {
    Ok(n) => n
    Err(_) => fail("root")
  }
  let measured_rects : Array[DomRect] = []
  let rt = match
    Runtime::mount(
      host,
      root,
      (["A", "B"], false),
      fn(model, msg) {
        let (items, show_slot) = model
        match msg {
          Reorder => ((["B", "A"], show_slot), [])
          FocusSlotAndStale =>
            (
              (items, true),
              [
                Command::batch([
                  Command::focus("slot-ref"),
                  Command::focus("stale-unmounted-ref"),
                ]),
              ],
            )
          ScrollAndMeasure =>
            (
              model,
              [
                Command::scroll_into_view("slot-ref"),
                Command::measure("slot-ref", fn(r) { Measured(r) }),
              ],
            )
          Measured(r) => {
            measured_rects.push(r)
            (model, [])
          }
        }
      },
      fn(model) {
        let (items, show_slot) = model
        let kids : Array[VNode[RefMsg]] = []
        for it in items {
          kids.push(
            vel("button", key=Some(it), ref_id=Some("item-" + it), children=[
              vtext(it),
            ]),
          )
        }
        if show_slot {
          kids.push(
            vel("button", key=Some("slot"), ref_id=Some("slot-ref"), children=[
              vtext("Slot"),
            ]),
          )
        }
        vel("div", children=kids)
      },
    ) {
    Ok(r) => r
    Err(_) => fail("mount")
  }

  // Focus keyed item A, then reorder to [B, A]: focus must stay on exact NodeId of A!
  let node_a = match rt.ref_node("item-A") {
    Some(n) => n
    None => fail("missing item-A")
  }
  assert_eq(Host::focus(host, node_a), Ok(()))
  assert_eq(host.focused(), Some(node_a))
  rt.dispatch(Reorder)
  assert_eq(rt.flush(), Ok(1))
  assert_eq(rt.ref_node("item-A"), Some(node_a))
  assert_eq(host.focused(), Some(node_a))

  // Newly committed slot focused synchronously after commit; stale ref recorded safely without crash
  rt.dispatch(FocusSlotAndStale)
  assert_eq(rt.flush(), Ok(1))
  let slot_node = match rt.ref_node("slot-ref") {
    Some(n) => n
    None => fail("missing slot-ref")
  }
  assert_eq(host.focused(), Some(slot_node))
  assert_eq(rt.command_errors(), [StaleRefMiss("stale-unmounted-ref")])

  // Set rect on TestHost and execute ScrollIntoView + Measure synchronously after commit
  let expected_rect : DomRect = {
    x: 10.0,
    y: 20.0,
    width: 120.0,
    height: 40.0,
    top: 20.0,
    left: 10.0,
    right: 130.0,
    bottom: 60.0,
  }
  assert_eq(host.set_rect(slot_node, expected_rect), Ok(()))
  rt.dispatch(ScrollAndMeasure)
  assert_eq(rt.settle(8), Ok(2))
  assert_eq(host.scroll_log(), [slot_node])
  assert_eq(measured_rects, [expected_rect])
}

///|
enum SubMsg {
  SwitchSubs
  EnableHold
  DisableHold
  BgShortcut
  EscShortcut
}

///|
test "SWB-011 SWB-024 subscription diff tears down removed before starting added and gates shortcuts on modal & modal_hold" {
  let host = TestHost::new()
  let root = match Host::create_element(host, "div") {
    Ok(n) => n
    Err(_) => fail("root")
  }
  let fired : Array[String] = []
  let teardown_counts : Map[String, Int] = Map([])
  fn bump_td(k : String) -> Unit {
    let cur = match teardown_counts.get(k) {
      Some(n) => n
      None => 0
    }
    teardown_counts[k] = cur + 1
  }

  // Model: (phase, hold_active)
  let rt = match
    Runtime::mount(
      host,
      root,
      (0, false),
      fn(model, msg) {
        let (phase, hold) = model
        match msg {
          SwitchSubs => ((1, hold), [])
          EnableHold => ((phase, true), [])
          DisableHold => ((phase, false), [])
          BgShortcut => {
            fired.push("bg")
            (model, [])
          }
          EscShortcut => {
            fired.push("esc")
            (model, [])
          }
        }
      },
      fn(_) { vel("div") },
      subscriptions=fn(model) {
        let (phase, hold) = model
        let subs : Array[SubSpec[SubMsg]] = [
          sub_custom("S_keep", fn(_) { fn() { bump_td("S_keep") } }),
          sub_shortcut("sc_bg", "x", BgShortcut, while_modal=false),
          sub_shortcut("sc_esc", "Escape", EscShortcut, while_modal=true),
        ]
        if phase == 0 {
          subs.push(sub_custom("S_old", fn(_) { fn() { bump_td("S_old") } }))
        } else {
          subs.push(sub_custom("S_new", fn(_) { fn() { bump_td("S_new") } }))
        }
        if hold {
          subs.push(sub_modal_hold("sub_hold", "overlay-1"))
        }
        subs
      },
    ) {
    Ok(r) => r
    Err(_) => fail("mount")
  }

  // Switch [S_keep, S_old] -> [S_keep, S_new]: S_old stops strictly BEFORE S_new starts; S_keep uninterrupted
  rt.dispatch(SwitchSubs)
  assert_eq(rt.flush(), Ok(1))
  let log = rt.sub_lifecycle_log()
  let mut stop_old_idx = -1
  let mut start_new_idx = -1
  for i = 0; i < log.length(); i = i + 1 {
    if log[i] == "stop:S_old" {
      stop_old_idx = i
    }
    if log[i] == "start:S_new" {
      start_new_idx = i
    }
  }
  assert_eq(stop_old_idx >= 0 && start_new_idx > stop_old_idx, true)
  assert_eq(teardown_counts.get("S_keep"), None)
  assert_eq(teardown_counts.get("S_old"), Some(1))

  // Shortcuts: active normally
  let key_x : KeyPayload = {
    key: "x",
    code: "KeyX",
    ctrl: false,
    alt: false,
    shift: false,
    meta: false,
    repeat: false,
    composing: false,
  }
  let key_esc : KeyPayload = {
    key: "Escape",
    code: "Escape",
    ctrl: false,
    alt: false,
    shift: false,
    meta: false,
    repeat: false,
    composing: false,
  }
  assert_eq(rt.dispatch_global_key(key_x), true)
  assert_eq(rt.flush(), Ok(1))
  assert_eq(fired, ["bg"])

  // Open modal dialog -> bg suppressed, Escape allowed
  assert_eq(rt.modals().push_modal("dlg-1"), Ok(()))
  assert_eq(rt.dispatch_global_key(key_x), false)
  assert_eq(rt.dispatch_global_key(key_esc), true)
  assert_eq(rt.flush(), Ok(1))
  assert_eq(fired, ["bg", "esc"])
  let _ = rt.modals().close_top()
  // Immediately re-enabled after modal closes
  assert_eq(rt.dispatch_global_key(key_x), true)
  assert_eq(rt.flush(), Ok(1))
  assert_eq(fired, ["bg", "esc", "bg"])

  // Explicit keyed modal_hold via subscription suppresses bg, allows Escape
  rt.dispatch(EnableHold)
  assert_eq(rt.flush(), Ok(1))
  assert_eq(rt.dispatch_global_key(key_x), false)
  assert_eq(rt.dispatch_global_key(key_esc), true)
  assert_eq(rt.flush(), Ok(1))
  assert_eq(fired, ["bg", "esc", "bg", "esc"])
  rt.dispatch(DisableHold)
  assert_eq(rt.flush(), Ok(1))
  assert_eq(rt.dispatch_global_key(key_x), true)
  assert_eq(rt.flush(), Ok(1))
  assert_eq(fired, ["bg", "esc", "bg", "esc", "bg"])

  // Unmount disposes S_keep and S_new exactly once
  rt.unmount()
  assert_eq(teardown_counts.get("S_keep"), Some(1))
  assert_eq(teardown_counts.get("S_new"), Some(1))
  // Calling unmount a second time does not double-dispose
  rt.unmount()
  assert_eq(teardown_counts.get("S_keep"), Some(1))
  assert_eq(teardown_counts.get("S_new"), Some(1))
}

///|
test "SWB-010 modal dialog stack order before popovers, non-top removal, disconnected opener fallback, and depth overflow" {
  let host = TestHost::new()
  let root = match Host::create_element(host, "div") {
    Ok(n) => n
    Err(_) => fail("root")
  }
  assert_eq(Host::mark_root(host, root), Ok(()))
  let f_root = match Host::create_element(host, "main") {
    Ok(n) => n
    Err(_) => fail("f_root")
  }
  let b1 = match Host::create_element(host, "button") {
    Ok(n) => n
    Err(_) => fail("b1")
  }
  let b2 = match Host::create_element(host, "button") {
    Ok(n) => n
    Err(_) => fail("b2")
  }
  let m1 = match Host::create_element(host, "dialog") {
    Ok(n) => n
    Err(_) => fail("m1")
  }
  let m2 = match Host::create_element(host, "dialog") {
    Ok(n) => n
    Err(_) => fail("m2")
  }
  let p1 = match Host::create_element(host, "div") {
    Ok(n) => n
    Err(_) => fail("p1")
  }
  assert_eq(Host::append_child(host, root, f_root), Ok(()))
  assert_eq(Host::append_child(host, root, b1), Ok(()))
  assert_eq(Host::append_child(host, root, b2), Ok(()))
  assert_eq(Host::append_child(host, root, m1), Ok(()))
  assert_eq(Host::append_child(host, root, m2), Ok(()))
  assert_eq(Host::append_child(host, root, p1), Ok(()))

  // Top-layer commit opens M1 and M2 in document order strictly BEFORE popover P1
  assert_eq(commit_top_layer(host, [m1, m2], [p1]), Ok(()))
  assert_eq(host.is_modal_open(m1), true)
  assert_eq(host.is_modal_open(m2), true)
  assert_eq(host.is_popover_open(p1), true)
  assert_eq(
    host.top_layer_log(),
    [
      "modal:open:" + m1.slot().to_string(),
      "modal:open:" + m2.slot().to_string(),
      "popover:show:" + p1.slot().to_string(),
    ],
  )

  let stack = ModalStack::new()
  assert_eq(
    stack.push_modal("M1", dialog_node=Some(m1), opener=Some(b1), fallback=Some(f_root)),
    Ok(()),
  )
  assert_eq(
    stack.push_modal("M2", dialog_node=Some(m2), opener=Some(b2), fallback=Some(f_root)),
    Ok(()),
  )
  assert_eq(Host::focus(host, m2), Ok(()))

  // Non-top removal of M1 decrements depth without stealing focus from M2
  assert_eq(stack.close_and_restore("M1", host), Ok(None))
  assert_eq(stack.depth(), 1)
  assert_eq(host.focused(), Some(m2))

  // Disconnect B2 before closing top M2 -> restores focus to connected fallback F_root!
  assert_eq(Host::remove_child(host, root, b2), Ok(()))
  assert_eq(Host::is_connected(host, b2), false)
  assert_eq(stack.close_and_restore("M2", host), Ok(Some(f_root)))
  assert_eq(stack.depth(), 0)
  assert_eq(host.focused(), Some(f_root))
  assert_eq(host.is_modal_open(m2), false)

  // Depth overflow at 33rd modal returns typed DepthOverflow without mutating active 32
  for i = 0; i < 32; i = i + 1 {
    assert_eq(stack.push_modal("d" + i.to_string()), Ok(()))
  }
  assert_eq(stack.depth(), 32)
  assert_eq(stack.push_modal("d32"), Err(DepthOverflow))
  assert_eq(stack.depth(), 32)
}

///|
enum ReentrantMsg {
  TriggerFocus
  GotBlur
  GotFocus
  HandledKey
}

///|
test "SWB-008 SWB-025 reentrant DOM events during post-commit Focus queue FIFO after commit and passive+preventDefault is rejected" {
  // Invalid passive + prevent_default option combo rejected on validation AND before host mount mutation
  assert_eq(
    validate_event_options({ prevent_default: true, passive: true }),
    Err("passive listener cannot enable prevent_default"),
  )
  assert_eq(
    validate_event_options({ prevent_default: true, passive: false }),
    Ok({ prevent_default: true, passive: false }),
  )
  let bad_host = TestHost::new()
  let bad_root = match Host::create_element(bad_host, "div") {
    Ok(n) => n
    Err(_) => fail("bad_root")
  }
  let bad_mount : Result[Runtime[Int, ReentrantMsg, TestHost], HostError] = Runtime::mount(
    bad_host,
    bad_root,
    0,
    fn(m, _) { (m, []) },
    fn(_) {
      vel(
        "div",
        handlers=[
          on_event("wheel", fn(_) { Some(HandledKey) }, prevent_default=true, passive=true),
        ],
      )
    },
  )
  match bad_mount {
    Err(InvalidEventOptions(_)) => ()
    _ => fail("expected InvalidEventOptions rejection before host mutation")
  }
  // Host root must remain completely unmutated when mount validation rejects options
  assert_eq(Host::children_of(bad_host, bad_root), Ok([]))

  let host = TestHost::new()
  let root = match Host::create_element(host, "div") {
    Ok(n) => n
    Err(_) => fail("root")
  }
  let trace : Array[String] = []
  let mut prevent_during_reentrant = false

  let rt = match
    Runtime::mount(
      host,
      root,
      0,
      fn(model, msg) {
        match msg {
          TriggerFocus => {
            trace.push("update:TriggerFocus")
            (model + 1, [Command::focus("inp")])
          }
          GotBlur => {
            trace.push("update:GotBlur")
            (model + 10, [])
          }
          GotFocus => {
            trace.push("update:GotFocus")
            (model + 100, [])
          }
          HandledKey => {
            trace.push("update:HandledKey")
            (model + 1000, [])
          }
        }
      },
      fn(_) {
        vel("div", children=[
          vel(
            "button",
            ref_id=Some("btn"),
            handlers=[
              on_event(
                "blur",
                fn(_) { Some(GotBlur) },
                prevent_default=true,
                passive=false,
              ),
            ],
          ),
          vel(
            "input",
            ref_id=Some("inp"),
            handlers=[
              on_event(
                "focus",
                fn(_) { Some(GotFocus) },
                prevent_default=false,
                passive=false,
              ),
              on_event(
                "keydown",
                fn(ev) {
                  match ev {
                    Key(kp) => if kp.key == "Enter" { Some(HandledKey) } else { None }
                    _ => None
                  }
                },
                prevent_default=true,
                passive=false,
              ),
              on_event(
                "wheel",
                fn(_) { Some(HandledKey) },
                prevent_default=false,
                passive=true,
              ),
            ],
          ),
        ])
      },
    ) {
    Ok(r) => r
    Err(_) => fail("mount")
  }

  let btn = match rt.ref_node("btn") {
    Some(n) => n
    None => fail("missing btn")
  }
  let inp = match rt.ref_node("inp") {
    Some(n) => n
    None => fail("missing inp")
  }
  assert_eq(Host::focus(host, btn), Ok(()))

  // Wire synchronous focus hook that fires browser `blur` then `focus` DURING post-commit Focus("inp")
  host.set_focus_hook(
    Some(fn(prev_opt, next_opt) {
      trace.push("hook:focus_transition:flushing=" + rt.is_flushing().to_string())
      match prev_opt {
        Some(prev_n) =>
          match host.dispatch_event(prev_n, "blur", Custom({ event_type: "blur", detail: "" })) {
            Ok(out) => prevent_during_reentrant = out.default_prevented
            Err(_) => ()
          }
        None => ()
      }
      match next_opt {
        Some(next_n) =>
          ignore(
            host.dispatch_event(next_n, "focus", Custom({ event_type: "focus", detail: "" })),
          )
        None => ()
      }
    }),
  )

  // Flush 1: executes TriggerFocus + commit + synchronous post-commit Focus("inp").
  // Re-entrant Blur/Focus MUST NOT mutate model during flush 1; they queue FIFO!
  rt.dispatch(TriggerFocus)
  assert_eq(rt.flush(), Ok(1))
  assert_eq(prevent_during_reentrant, true)
  assert_eq(rt.model(), 1)
  assert_eq(rt.pending_messages(), 2)
  assert_eq(trace, ["update:TriggerFocus", "hook:focus_transition:flushing=true"])

  // Flush 2: drains queued re-entrant GotBlur then GotFocus strictly in FIFO order
  assert_eq(rt.flush(), Ok(2))
  assert_eq(rt.model(), 111)
  assert_eq(
    trace,
    [
      "update:TriggerFocus",
      "hook:focus_transition:flushing=true",
      "update:GotBlur",
      "update:GotFocus",
    ],
  )

  // Conditional preventDefault on Enter vs Tab, and passive wheel never prevents default
  let enter_ev = Key({
    key: "Enter",
    code: "Enter",
    ctrl: false,
    alt: false,
    shift: false,
    meta: false,
    repeat: false,
    composing: false,
  })
  let tab_ev = Key({
    key: "Tab",
    code: "Tab",
    ctrl: false,
    alt: false,
    shift: false,
    meta: false,
    repeat: false,
    composing: false,
  })
  assert_eq(
    host.dispatch_event(inp, "keydown", enter_ev),
    Ok({ default_prevented: true, handlers_invoked: 1 }),
  )
  assert_eq(
    host.dispatch_event(inp, "keydown", tab_ev),
    Ok({ default_prevented: false, handlers_invoked: 1 }),
  )
  assert_eq(
    host.dispatch_event(inp, "wheel", Custom({ event_type: "wheel", detail: "" })),
    Ok({ default_prevented: false, handlers_invoked: 1 }),
  )
}

///|
struct InputModel {
  text : String
  num : String
  checked : Bool
  selected : String
}

///|
enum InputMsg {
  SetText(String)
  SetNum(String)
  SetChecked(Bool)
  SetSelected(String)
}

///|
test "SWB-009 controlled input IME deferral, blur abort, write skip, surrogate-safe backward selection, unsupported number/email, and checked/select" {
  let host = TestHost::new()
  let root = match Host::create_element(host, "div") {
    Ok(n) => n
    Err(_) => fail("root")
  }
  let rt = match
    Runtime::mount(
      host,
      root,
      { text: "hello", num: "42", checked: false, selected: "opt-a" },
      fn(m, msg) {
        match msg {
          SetText(s) => ({ ..m, text: s }, [])
          SetNum(s) => ({ ..m, num: s }, [])
          SetChecked(b) => ({ ..m, checked: b }, [])
          SetSelected(s) => ({ ..m, selected: s }, [])
        }
      },
      fn(m) {
        vel("form", children=[
          vel(
            "input",
            attrs=[("type", "text")],
            props=[StrProp("value", m.text)],
            ref_id=Some("txt"),
          ),
          vel(
            "input",
            attrs=[("type", "number")],
            props=[StrProp("value", m.num)],
            ref_id=Some("num"),
          ),
          vel(
            "input",
            attrs=[("type", "checkbox")],
            props=[BoolProp("checked", m.checked)],
            ref_id=Some("chk"),
          ),
          vel(
            "select",
            props=[StrProp("value", m.selected)],
            ref_id=Some("sel"),
            children=[
              vel("option", attrs=[("value", "opt-a")], children=[vtext("A")]),
              vel("option", attrs=[("value", "opt-b")], children=[vtext("B")]),
            ],
          ),
        ])
      },
    ) {
    Ok(r) => r
    Err(_) => fail("mount")
  }

  let txt = match rt.ref_node("txt") {
    Some(n) => n
    None => fail("missing txt")
  }
  let num = match rt.ref_node("num") {
    Some(n) => n
    None => fail("missing num")
  }
  let chk = match rt.ref_node("chk") {
    Some(n) => n
    None => fail("missing chk")
  }
  let sel = match rt.ref_node("sel") {
    Some(n) => n
    None => fail("missing sel")
  }

  // Matching value skips redundant DOM writes
  let writes_after_mount = host.value_write_count(txt)
  rt.dispatch(SetText("hello"))
  assert_eq(rt.flush(), Ok(1))
  assert_eq(host.value_write_count(txt), writes_after_mount)

  // Start IME composition -> model update defers writing el.value!
  let _ = host.dispatch_event(
    txt,
    "compositionstart",
    Input({ value: "he", selection_start: 2, selection_end: 2, composing: true }),
  )
  assert_eq(rt.is_node_composing(txt), true)
  rt.dispatch(SetText("overwritten-blocked"))
  assert_eq(rt.flush(), Ok(1))
  assert_eq(Host::get_property_str(host, txt, "value"), Ok("hello"))
  assert_eq(host.value_write_count(txt), writes_after_mount)

  // Blur aborts IME composition without compositionend -> next flush reconciles cleanly
  let _ = host.dispatch_event(txt, "blur", Custom({ event_type: "blur", detail: "" }))
  assert_eq(rt.is_node_composing(txt), false)
  assert_eq(rt.flush(), Ok(0))
  assert_eq(Host::get_property_str(host, txt, "value"), Ok("overwritten-blocked"))

  // Astral UTF-16 string "\u{1F600}ab" (UTF-16 length 4: surrogate pair at [0,1], 'a' at 2, 'b' at 3)
  // Backward selection (9 -> 1): endpoint 1 falls inside surrogate pair -> snaps to 0, clamped end = 4, direction = "backward"
  assert_eq(
    host.simulate_user_value(txt, "old-long-value", sel_start=1, sel_end=9, direction="backward"),
    Ok(()),
  )
  rt.dispatch(SetText("\u{1F600}ab"))
  assert_eq(rt.flush(), Ok(1))
  assert_eq(Host::get_property_str(host, txt, "value"), Ok("\u{1F600}ab"))
  assert_eq(Host::get_selection(host, txt), Ok((0, 4, "backward")))

  // <input type="number"> updates value while bypassing selection APIs (0 selection writes!)
  rt.dispatch(SetNum("99"))
  assert_eq(rt.flush(), Ok(1))
  assert_eq(Host::get_property_str(host, num, "value"), Ok("99"))
  assert_eq(host.selection_write_count(num), 0)
  assert_eq(supports_selection("input", "email"), false)
  assert_eq(supports_selection("input", "number"), false)
  assert_eq(supports_selection("textarea", ""), true)

  // Checkbox checked and select value update via DOM properties
  rt.dispatch(SetChecked(true))
  rt.dispatch(SetSelected("opt-b"))
  assert_eq(rt.flush(), Ok(2))
  assert_eq(Host::get_property_bool(host, chk, "checked"), Ok(true))
  assert_eq(Host::get_property_str(host, sel, "value"), Ok("opt-b"))

  // compositionend clears composing state cleanly, and unmount also aborts active composition
  let _ = host.dispatch_event(
    txt,
    "compositionstart",
    Input({ value: "a", selection_start: 1, selection_end: 1, composing: true }),
  )
  assert_eq(rt.is_node_composing(txt), true)
  let _ = host.dispatch_event(
    txt,
    "compositionend",
    Input({ value: "a", selection_start: 1, selection_end: 1, composing: false }),
  )
  assert_eq(rt.is_node_composing(txt), false)

  let _ = host.dispatch_event(
    txt,
    "compositionstart",
    Input({ value: "z", selection_start: 1, selection_end: 1, composing: true }),
  )
  assert_eq(rt.is_node_composing(txt), true)
  rt.unmount()
  assert_eq(rt.is_node_composing(txt), false)
}

///|
enum SwapMsg {
  FlipOrder
  ChildClicked
  ParentClicked
  DoSelectAndBlur
}

///|
fn[H : Host] verify_swappable_runtime_and_delegation(host : H) -> Unit raise {
  let root = match host.create_element("div") {
    Ok(n) => n
    Err(_) => fail("root")
  }
  let order_log : Array[String] = []
  let rt = match
    Runtime::mount(
      host,
      root,
      (["a", "b"], 0),
      fn(m, msg) {
        let (items, clicks) = m
        match msg {
          FlipOrder => ((["b", "a"], clicks), [])
          ChildClicked => {
            order_log.push("child")
            ((items, clicks + 1), [])
          }
          ParentClicked => {
            order_log.push("parent")
            ((items, clicks + 10), [])
          }
          DoSelectAndBlur =>
            (
              m,
              [
                Command::focus("editor"),
                Command::select("editor", 1, 3, direction="backward"),
                Command::blur("editor"),
              ],
            )
        }
      },
      fn(m) {
        let (items, _) = m
        let list_nodes : Array[VNode[SwapMsg]] = []
        for it in items {
          list_nodes.push(
            vel("span", key=Some(it), ref_id=Some("k-" + it), children=[
              vtext(it),
            ]),
          )
        }
        vel(
          "div",
          ref_id=Some("ancestor"),
          handlers=[
            on_event(
              "click",
              fn(_) { Some(ParentClicked) },
              prevent_default=false,
              passive=false,
            ),
          ],
          children=[
            vfrag(list_nodes),
            vel(
              "a",
              attrs=[("href", "/worlds/42")],
              ref_id=Some("link"),
              handlers=[
                on_event(
                  "click",
                  fn(_) { Some(ChildClicked) },
                  prevent_default=true,
                  passive=false,
                ),
              ],
              children=[vtext("Next")],
            ),
            vel(
              "input",
              attrs=[("type", "text")],
              props=[StrProp("value", "abcdef")],
              ref_id=Some("editor"),
            ),
          ],
        )
      },
    ) {
    Ok(r) => r
    Err(_) => fail("mount")
  }

  let ka = match rt.ref_node("k-a") {
    Some(n) => n
    None => fail("missing k-a")
  }
  let kb = match rt.ref_node("k-b") {
    Some(n) => n
    None => fail("missing k-b")
  }
  // Keyed fragment reorder retains exact NodeIds on both TestHost and BrowserHost
  rt.dispatch(FlipOrder)
  assert_eq(rt.flush(), Ok(1))
  assert_eq(rt.ref_node("k-a"), Some(ka))
  assert_eq(rt.ref_node("k-b"), Some(kb))

  // Delegated dispatch fires nested handlers strictly in target-to-ancestor order (child -> parent)
  let link = match rt.ref_node("link") {
    Some(n) => n
    None => fail("missing link")
  }
  let ev = Pointer({
    client_x: 0.0,
    client_y: 0.0,
    button: 0,
    buttons: 1,
    pointer_id: 1,
  })
  assert_eq(
    rt.dispatch_delegated(link, "click", ev),
    Ok({ default_prevented: true, handlers_invoked: 2 }),
  )
  assert_eq(rt.flush(), Ok(2))
  assert_eq(order_log, ["child", "parent"])
  assert_eq(rt.model().1, 11)

  // Post-commit Focus + Select + Blur ref commands execute synchronously after commit
  rt.dispatch(DoSelectAndBlur)
  assert_eq(rt.flush(), Ok(1))
  let editor = match rt.ref_node("editor") {
    Some(n) => n
    None => fail("missing editor")
  }
  assert_eq(host.get_selection(editor), Ok((1, 3, "backward")))
  assert_eq(host.focused_node(), None)
}

///|
test "SWB-004 SWB-005 SWB-007 SWB-025 identical Runtime swaps between TestHost and BrowserHost with target-to-ancestor delegation and Fragment/Select/Blur" {
  verify_swappable_runtime_and_delegation(TestHost::new())
  verify_swappable_runtime_and_delegation(BrowserHost::new())
}

///|
enum LatestEdgeMsg {
  StartSyncAbort
  StartSecond
  DoneFromFirst
  DoneFromSecond
}

///|
test "SWB-006 Latest invalidates superseded token before abort callback and rejects all completions after terminal exhaustion" {
  let host = TestHost::new()
  let root = match Host::create_element(host, "div") {
    Ok(n) => n
    Err(_) => fail("root")
  }
  let log : Array[String] = []
  let rt = match
    Runtime::mount(
      host,
      root,
      0,
      fn(m, msg) {
        match msg {
          StartSyncAbort =>
            (
              m,
              [
                Command::perform("search", Latest, fn(done) {
                  // Abort callback synchronously attempts to emit a stale message!
                  AbortHandle::new(fn() {
                    log.push("abort1_called")
                    done(DoneFromFirst)
                  })
                }),
              ],
            )
          StartSecond =>
            (
              m,
              [
                Command::perform("search", Latest, fn(done) {
                  done(DoneFromSecond)
                  AbortHandle::noop()
                }),
              ],
            )
          DoneFromFirst => {
            log.push("stale_first_delivered")
            (m + 100, [])
          }
          DoneFromSecond => {
            log.push("second_delivered")
            (m + 1, [])
          }
        }
      },
      fn(m) { vel("div", children=[vtext(m.to_string())]) },
    ) {
    Ok(r) => r
    Err(_) => fail("mount")
  }
  rt.dispatch(StartSyncAbort)
  assert_eq(rt.flush(), Ok(1))
  rt.dispatch(StartSecond)
  assert_eq(rt.flush(), Ok(1))
  assert_eq(rt.flush(), Ok(1))
  assert_eq(log, ["abort1_called", "second_delivered"])
  assert_eq(rt.model(), 1)

  // Terminal exhaustion: seed gate at (1_000_000, 999_999); 1st launch issues (1_000_000, 1_000_000);
  // 2nd launch exhausts gate BEFORE invoking 1st abort, and `accept` rejects even the last token!
  let saved_done : Ref[((LatestEdgeMsg) -> Unit)?] = Ref(None)
  let rt2 = match
    Runtime::mount(
      host,
      match Host::create_element(host, "div") {
        Ok(n) => n
        Err(_) => fail("root2")
      },
      0,
      fn(m, msg) {
        match msg {
          StartSyncAbort =>
            (
              m,
              [
                Command::perform("exh", Latest, fn(done) {
                  saved_done.val = Some(done)
                  AbortHandle::new(fn() { done(DoneFromFirst) })
                }),
              ],
            )
          StartSecond =>
            (
              m,
              [
                Command::perform("exh", Latest, fn(done) {
                  done(DoneFromSecond)
                  AbortHandle::noop()
                }),
              ],
            )
          DoneFromFirst => (m + 100, [])
          DoneFromSecond => (m + 1, [])
        }
      },
      fn(m) { vel("div", children=[vtext(m.to_string())]) },
    ) {
    Ok(r) => r
    Err(_) => fail("mount2")
  }
  rt2.set_latest_gate("root", "exh", CommandSwitchGate::at_state(1000000, 999999))
  rt2.dispatch(StartSyncAbort)
  assert_eq(rt2.flush(), Ok(1))
  rt2.dispatch(StartSecond)
  assert_eq(rt2.flush(), Ok(1))
  assert_eq(rt2.command_errors(), [GenerationExhausted(owner="root", key="exh")])
  // Direct completion attempt of the last issued token MUST ALSO be rejected after exhaustion
  match saved_done.val {
    Some(d) => d(DoneFromFirst)
    None => fail("missing saved_done")
  }
  assert_eq(rt2.flush(), Ok(0))
  assert_eq(rt2.model(), 0)
  // Verify CommandSwitchGate::accept directly rejects once exhausted
  let g = CommandSwitchGate::at_state(1000000, 999999)
  assert_eq(g.next_gen(), Some((1000000, 1000000)))
  assert_eq(g.accept(1000000, 1000000), true)
  assert_eq(g.next_gen(), None)
  assert_eq(g.is_exhausted(), true)
  assert_eq(g.accept(1000000, 1000000), false)
}

///|
enum AutoDrainMsg {
  DoFocusAndMeasure
  OnBlur
  OnFocus
  OnMeasured(Double)
  ShortcutBg
}

///|
test "SWB-005 SWB-009 SWB-011 SWB-025 auto_flush drains reentrant Focus/Measure, select options precede value, 3-valued selection direction, and ComponentScheduler skips clean siblings" {
  let host = TestHost::new()
  let root = match Host::create_element(host, "div") {
    Ok(n) => n
    Err(_) => fail("root")
  }
  let events : Array[String] = []
  let rt = match
    Runtime::mount(
      host,
      root,
      ("b", 0),
      fn(m, msg) {
        let (sel_val, measured_sum) = m
        match msg {
          DoFocusAndMeasure =>
            (
              m,
              [
                Command::focus("box"),
                Command::measure("box", fn(r) { OnMeasured(r.width) }),
              ],
            )
          OnBlur => {
            events.push("blur")
            (m, [])
          }
          OnFocus => {
            events.push("focus")
            (m, [])
          }
          OnMeasured(w) => {
            events.push("measured:" + w.to_int().to_string())
            ((sel_val, measured_sum + w.to_int()), [])
          }
          ShortcutBg => {
            events.push("shortcut_bg")
            (m, [])
          }
        }
      },
      fn(m) {
        vel("div", children=[
          vel(
            "button",
            ref_id=Some("starter"),
            handlers=[on_event("blur", fn(_) { Some(OnBlur) })],
          ),
          vel(
            "input",
            attrs=[("type", "text")],
            props=[StrProp("value", "hello")],
            ref_id=Some("box"),
            handlers=[on_event("focus", fn(_) { Some(OnFocus) })],
          ),
          vel(
            "select",
            props=[StrProp("value", m.0)],
            ref_id=Some("picker"),
            children=[
              vel("option", attrs=[("value", "a")], children=[vtext("A")]),
              vel("option", attrs=[("value", "b")], children=[vtext("B")]),
            ],
          ),
          vel("div", ref_id=Some("slot-parent")),
          vel("div", ref_id=Some("slot-child")),
          vel("div", ref_id=Some("slot-clean")),
        ])
      },
      subscriptions=fn(_) { [sub_shortcut("sc-k", "k", ShortcutBg)] },
      auto_flush=true,
    ) {
    Ok(r) => r
    Err(_) => fail("mount")
  }

  // Controlled <select> value was applied cleanly alongside its <option> children
  let picker = match rt.ref_node("picker") {
    Some(n) => n
    None => fail("missing picker")
  }
  assert_eq(Host::get_property_str(host, picker, "value"), Ok("b"))
  assert_eq(Host::children_of(host, picker).unwrap().length(), 2)

  // 3-valued selection direction ("none", "backward", "forward") preserved across controlled update
  let box_node = match rt.ref_node("box") {
    Some(n) => n
    None => fail("missing box")
  }
  assert_eq(host.set_rect(box_node, { ..DomRect::zero(), width: 120.0 }), Ok(()))
  assert_eq(Host::set_selection(host, box_node, 1, 4, "none"), Ok(()))
  assert_eq(Host::get_selection(host, box_node), Ok((1, 4, "none")))

  // Under auto_flush=true, re-entrant blur/focus and Measure messages drain completely within one dispatch!
  let starter = match rt.ref_node("starter") {
    Some(n) => n
    None => fail("missing starter")
  }
  assert_eq(Host::focus(host, starter), Ok(()))
  host.set_focus_hook(
    Some(fn(prev_opt, next_opt) {
      match prev_opt {
        Some(p) =>
          ignore(host.dispatch_event(p, "blur", Custom({ event_type: "blur", detail: "" })))
        None => ()
      }
      match next_opt {
        Some(n) =>
          ignore(host.dispatch_event(n, "focus", Custom({ event_type: "focus", detail: "" })))
        None => ()
      }
    }),
  )
  rt.dispatch(DoFocusAndMeasure)
  assert_eq(rt.pending_messages(), 0)
  assert_eq(events, ["blur", "focus", "measured:120"])
  assert_eq(rt.model().1, 120)

  // Global keydown listener feeds keyboard shortcuts gated by ModalStack
  let key_k = Key({
    key: "k",
    code: "KeyK",
    ctrl: false,
    alt: false,
    shift: false,
    meta: false,
    repeat: false,
    composing: false,
  })
  ignore(host.dispatch_global_event("keydown", key_k))
  assert_eq(events, ["blur", "focus", "measured:120", "shortcut_bg"])
  assert_eq(rt.modals().push_modal("m-block"), Ok(()))
  ignore(host.dispatch_global_event("keydown", key_k))
  assert_eq(events.length(), 4) // Blocked while modal is open!
  ignore(rt.modals().close_top())

  // Integrated ComponentScheduler renders dirty parent before dirty child and skips clean sibling!
  let parent_renders = Ref(0)
  let child_renders = Ref(0)
  let clean_renders = Ref(0)
  assert_eq(
    rt.mount_component("parent", "slot-parent", 1, fn(_) {
      parent_renders.val += 1
      vel("span", children=[vtext("p:" + parent_renders.val.to_string())])
    }),
    Ok(()),
  )
  assert_eq(
    rt.mount_component("child", "slot-child", 2, fn(_) {
      child_renders.val += 1
      vel("span", children=[vtext("c:" + child_renders.val.to_string())])
    }),
    Ok(()),
  )
  assert_eq(
    rt.mount_component("clean", "slot-clean", 1, fn(_) {
      clean_renders.val += 1
      vel("span", children=[vtext("s:" + clean_renders.val.to_string())])
    }),
    Ok(()),
  )
  // Mark child BEFORE parent in scheduler, then flush -> parent MUST render before child, clean skipped!
  rt.scheduler().mark_dirty("child")
  rt.scheduler().mark_dirty("parent")
  assert_eq(rt.flush(), Ok(0))
  assert_eq(rt.scheduler().render_log(), ["parent", "child"])
  assert_eq(parent_renders.val, 2)
  assert_eq(child_renders.val, 2)
  assert_eq(clean_renders.val, 1) // Clean sibling was NOT re-rendered!
}

///|
priv struct MoveCountHost {
  inner : TestHost
  mut insert_before_calls : Int
  mut attr_writes : Int
  mut text_writes : Int
}

///|
impl Host for MoveCountHost with host_id(self) {
  Host::host_id(self.inner)
}

///|
impl Host for MoveCountHost with create_element(self, tag) {
  Host::create_element(self.inner, tag)
}

///|
impl Host for MoveCountHost with create_text(self, text) {
  Host::create_text(self.inner, text)
}

///|
impl Host for MoveCountHost with set_text(self, node, text) {
  self.text_writes += 1
  Host::set_text(self.inner, node, text)
}

///|
impl Host for MoveCountHost with set_attr(self, node, name, value) {
  self.attr_writes += 1
  Host::set_attr(self.inner, node, name, value)
}

///|
impl Host for MoveCountHost with remove_attr(self, node, name) {
  self.attr_writes += 1
  Host::remove_attr(self.inner, node, name)
}

///|
impl Host for MoveCountHost with set_property_str(self, node, prop, value) {
  Host::set_property_str(self.inner, node, prop, value)
}

///|
impl Host for MoveCountHost with set_property_bool(self, node, prop, value) {
  Host::set_property_bool(self.inner, node, prop, value)
}

///|
impl Host for MoveCountHost with append_child(self, parent, child) {
  Host::append_child(self.inner, parent, child)
}

///|
impl Host for MoveCountHost with insert_before(self, parent, child, ref_child) {
  self.insert_before_calls += 1
  Host::insert_before(self.inner, parent, child, ref_child)
}

///|
impl Host for MoveCountHost with remove_child(self, parent, child) {
  Host::remove_child(self.inner, parent, child)
}

///|
impl Host for MoveCountHost with release_node(self, node) {
  Host::release_node(self.inner, node)
}

///|
impl Host for MoveCountHost with focus(self, node) {
  Host::focus(self.inner, node)
}

///|
impl Host for MoveCountHost with blur(self, node) {
  Host::blur(self.inner, node)
}

///|
impl Host for MoveCountHost with set_selection(
  self,
  node,
  start,
  end,
  direction,
) {
  Host::set_selection(self.inner, node, start, end, direction)
}

///|
impl Host for MoveCountHost with scroll_into_view(self, node) {
  Host::scroll_into_view(self.inner, node)
}

///|
impl Host for MoveCountHost with measure(self, node) {
  Host::measure(self.inner, node)
}

///|
impl Host for MoveCountHost with show_modal(self, node) {
  Host::show_modal(self.inner, node)
}

///|
impl Host for MoveCountHost with close_dialog(self, node) {
  Host::close_dialog(self.inner, node)
}

///|
impl Host for MoveCountHost with show_popover(self, node) {
  Host::show_popover(self.inner, node)
}

///|
impl Host for MoveCountHost with hide_popover(self, node) {
  Host::hide_popover(self.inner, node)
}

///|
impl Host for MoveCountHost with get_text(self, node) {
  Host::get_text(self.inner, node)
}

///|
impl Host for MoveCountHost with get_attr(self, node, name) {
  Host::get_attr(self.inner, node, name)
}

///|
impl Host for MoveCountHost with attr_names(self, node) {
  Host::attr_names(self.inner, node)
}

///|
impl Host for MoveCountHost with get_property_str(self, node, prop) {
  Host::get_property_str(self.inner, node, prop)
}

///|
impl Host for MoveCountHost with get_property_bool(self, node, prop) {
  Host::get_property_bool(self.inner, node, prop)
}

///|
impl Host for MoveCountHost with get_selection(self, node) {
  Host::get_selection(self.inner, node)
}

///|
impl Host for MoveCountHost with node_tag(self, node) {
  Host::node_tag(self.inner, node)
}

///|
impl Host for MoveCountHost with children_of(self, node) {
  Host::children_of(self.inner, node)
}

///|
impl Host for MoveCountHost with parent_of(self, node) {
  Host::parent_of(self.inner, node)
}

///|
impl Host for MoveCountHost with is_connected(self, node) {
  Host::is_connected(self.inner, node)
}

///|
impl Host for MoveCountHost with focused_node(self) {
  Host::focused_node(self.inner)
}

///|
impl Host for MoveCountHost with mark_root(self, node) {
  Host::mark_root(self.inner, node)
}

///|
impl Host for MoveCountHost with discover_children(self, parent) {
  Host::discover_children(self.inner, parent)
}

///|
impl Host for MoveCountHost with add_listener(
  self,
  node,
  event_name,
  capture,
  passive,
  cb,
) {
  Host::add_listener(self.inner, node, event_name, capture, passive, cb)
}

///|
impl Host for MoveCountHost with add_delegated_listener(
  self,
  root,
  event_name,
  passive,
  cb,
) {
  Host::add_delegated_listener(self.inner, root, event_name, passive, cb)
}

///|
impl Host for MoveCountHost with add_global_listener(
  self,
  event_name,
  capture,
  passive,
  cb,
) {
  Host::add_global_listener(self.inner, event_name, capture, passive, cb)
}

///|
impl Host for MoveCountHost with remove_listener(self, listener_id) {
  Host::remove_listener(self.inner, listener_id)
}

///|
test "SWB-005 LIS keyed reconciliation performs mathematical minimum insert_before moves and preserves NodeIds" {
  let host : MoveCountHost = {
    inner: TestHost::new(),
    insert_before_calls: 0,
    attr_writes: 0,
    text_writes: 0,
  }
  let ul = match Host::create_element(host, "ul") {
    Ok(n) => n
    Err(_) => fail("ul")
  }
  let ctx : ReconcileContext[Unit] = ReconcileContext::noop()
  let mk = fn(keys : Array[String]) -> Array[VNode[Unit]] {
    let out : Array[VNode[Unit]] = []
    for k in keys {
      out.push(
        vel("li", key=Some(k), attrs=[("data-k", k)], children=[vtext("v:" + k)]),
      )
    }
    out
  }
  let keys0 : Array[String] = []
  for i = 0; i < 50; i = i + 1 {
    keys0.push("k" + i.to_string())
  }
  let (m0, d0) = match reconcile_children(host, ul, [], mk(keys0), ctx) {
    Ok(v) => v
    Err(_) => fail("mount")
  }
  assert_eq(d0, { kept: 0, inserted: 50, removed: 0 })
  let id_by_key : Map[String, NodeId] = Map([])
  for i = 0; i < 50; i = i + 1 {
    id_by_key[keys0[i]] = m0[i].node_id
  }

  // 1. Shift-right-by-1: [k49, k0, k1, ..., k48] -> STRICTLY 1 move!
  let keys_sr : Array[String] = ["k49"]
  for i = 0; i < 49; i = i + 1 {
    keys_sr.push(keys0[i])
  }
  host.insert_before_calls = 0
  host.attr_writes = 0
  host.text_writes = 0
  let (m1, d1) = match reconcile_children(host, ul, m0, mk(keys_sr), ctx) {
    Ok(v) => v
    Err(_) => fail("shift right")
  }
  assert_eq(d1, { kept: 50, inserted: 0, removed: 0 })
  assert_eq(host.insert_before_calls, 1)
  assert_eq(host.attr_writes, 0)
  assert_eq(host.text_writes, 0)
  let kids1 = match Host::children_of(host, ul) {
    Ok(k) => k
    Err(_) => fail("kids1")
  }
  for i = 0; i < 50; i = i + 1 {
    assert_eq(Some(kids1[i]), id_by_key.get(keys_sr[i]))
  }

  // 2. Shift-left-by-1 back to [k0, ..., k49] -> STRICTLY 1 move!
  host.insert_before_calls = 0
  let (m2, d2) = match reconcile_children(host, ul, m1, mk(keys0), ctx) {
    Ok(v) => v
    Err(_) => fail("shift left")
  }
  assert_eq(d2, { kept: 50, inserted: 0, removed: 0 })
  assert_eq(host.insert_before_calls, 1)
  let kids2 = match Host::children_of(host, ul) {
    Ok(k) => k
    Err(_) => fail("kids2")
  }
  for i = 0; i < 50; i = i + 1 {
    assert_eq(Some(kids2[i]), id_by_key.get(keys0[i]))
  }

  // 3. Steady patch -> 0 moves, 0 attr writes, 0 text writes!
  host.insert_before_calls = 0
  host.attr_writes = 0
  host.text_writes = 0
  let (_, d3) = match reconcile_children(host, ul, m2, mk(keys0), ctx) {
    Ok(v) => v
    Err(_) => fail("steady")
  }
  assert_eq(d3, { kept: 50, inserted: 0, removed: 0 })
  assert_eq(host.insert_before_calls, 0)
  assert_eq(host.attr_writes, 0)
  assert_eq(host.text_writes, 0)
}

///|
test "A10 collapsed and clamped backward selection preserves backward direction across controlled value writes" {
  let host = TestHost::new()
  let root = match Host::create_element(host, "div") {
    Ok(n) => n
    Err(_) => fail("root")
  }
  let view = fn(m : String) -> VNode[String] {
    vel(
      "input",
      attrs=[("type", "text")],
      props=[StrProp("value", m)],
      ref_id=Some("inp"),
    )
  }
  let rt = match
    Runtime::mount(host, root, "hello", fn(_m, next) { (next, []) }, view, auto_flush=true) {
    Ok(r) => r
    Err(_) => fail("mount")
  }
  let inp = match rt.ref_node("inp") {
    Some(n) => n
    None => fail("inp ref")
  }
  // 1. Collapsed backward selection (3, 3, "backward") MUST remain "backward" on value write!
  assert_eq(
    host.simulate_user_value(inp, "hello!", sel_start=3, sel_end=3, direction="backward"),
    Ok(()),
  )
  rt.dispatch("hello!!")
  assert_eq(Host::get_selection(host, inp), Ok((3, 3, "backward")))

  // 2. Non-collapsed backward selection (5, 7, "backward") clamped to shorter string ("hi", len 2)
  //    collapses to (2, 2) yet MUST preserve "backward"!
  assert_eq(
    host.simulate_user_value(inp, "hello!!", sel_start=5, sel_end=7, direction="backward"),
    Ok(()),
  )
  rt.dispatch("hi")
  assert_eq(Host::get_selection(host, inp), Ok((2, 2, "backward")))

  // 3. Collapsed "none" direction is also preserved
  assert_eq(
    host.simulate_user_value(inp, "hi!", sel_start=1, sel_end=1, direction="none"),
    Ok(()),
  )
  rt.dispatch("hi!!")
  assert_eq(Host::get_selection(host, inp), Ok((1, 1, "none")))
}

///|
test "A11 F-06 round-64 continuation drains message 65 without stranding and component-local updates keep root clean" {
  // 1. Finite chain of 65 ref-command (`Measure`) messages in auto_flush=true mode:
  //    round 64 schedules continuation and message 65 completes cleanly!
  let host = TestHost::new()
  let root = match Host::create_element(host, "div") {
    Ok(n) => n
    Err(_) => fail("root")
  }
  let pending_conts : Array[() -> Unit] = []
  let view = fn(n : Int) -> VNode[Int] {
    vel("div", ref_id=Some("box"), children=[vtext(n.to_string())])
  }
  let update = fn(n : Int, msg : Int) -> (Int, Array[Command[Int]]) {
    let next = n + 1
    if msg < 65 {
      (next, [Command::measure("box", fn(_) { msg + 1 })])
    } else {
      (next, [])
    }
  }
  let rt = match Runtime::mount(host, root, 0, update, view, auto_flush=true) {
    Ok(r) => r
    Err(_) => fail("mount")
  }
  rt.set_continuation_scheduler(Some(fn(cb) { pending_conts.push(cb) }))
  rt.dispatch(1)
  // First burst processed 64 rounds and scheduled continuation for message 65!
  assert_eq(rt.model(), 64)
  assert_eq(rt.has_pending_work(), true)
  assert_eq(rt.has_scheduled_continuation(), true)
  assert_eq(pending_conts.length(), 1)
  // Running the scheduled continuation drains message 65 cleanly!
  let cont = pending_conts.remove(0)
  cont()
  assert_eq(rt.model(), 65)
  assert_eq(rt.has_pending_work(), false)
  assert_eq(rt.has_scheduled_continuation(), false)

  // 2. Component-local update via Command::dirty_component AND dispatch_component keeps root clean!
  let host2 = TestHost::new()
  let root2 = match Host::create_element(host2, "div") {
    Ok(n) => n
    Err(_) => fail("root2")
  }
  let root_renders = Ref(0)
  let comp_a_renders = Ref(0)
  let comp_b_renders = Ref(0)
  let view2 = fn(m : (Int, Int)) -> VNode[(String, Int)] {
    root_renders.val += 1
    vel("div", children=[
      vel("section", ref_id=Some("slot-a")),
      vel("section", ref_id=Some("slot-b")),
      vtext("root:" + m.0.to_string()),
    ])
  }
  let update2 = fn(
    m : (Int, Int),
    msg : (String, Int),
  ) -> ((Int, Int), Array[Command[(String, Int)]]) {
    if msg.0 == "a" {
      ((m.0, m.1 + msg.1), [Command::dirty_component("comp-a")])
    } else if msg.0 == "b_direct" {
      ((m.0, m.1 + msg.1), [])
    } else {
      ((m.0 + msg.1, m.1), [])
    }
  }
  let rt2 = match
    Runtime::mount(host2, root2, (0, 0), update2, view2, auto_flush=true) {
    Ok(r) => r
    Err(_) => fail("mount2")
  }
  assert_eq(root_renders.val, 1)
  assert_eq(
    rt2.mount_component("comp-a", "slot-a", 1, fn(m) {
      comp_a_renders.val += 1
      vel("span", children=[vtext("a:" + m.1.to_string())])
    }),
    Ok(()),
  )
  assert_eq(
    rt2.mount_component("comp-b", "slot-b", 1, fn(m) {
      comp_b_renders.val += 1
      vel("span", children=[vtext("b:" + m.1.to_string())])
    }),
    Ok(()),
  )
  assert_eq(comp_a_renders.val, 1)
  assert_eq(comp_b_renders.val, 1)

  // Dispatch via Command::dirty_component -> root_renders STAYS 1, comp-b STAYS 1, ONLY comp-a re-renders!
  rt2.dispatch(("a", 5))
  assert_eq(root_renders.val, 1)
  assert_eq(comp_a_renders.val, 2)
  assert_eq(comp_b_renders.val, 1)

  // Dispatch via Runtime::dispatch_component -> root_renders STAYS 1, comp-a STAYS 2, ONLY comp-b re-renders!
  rt2.dispatch_component("comp-b", ("b_direct", 7))
  assert_eq(root_renders.val, 1)
  assert_eq(comp_a_renders.val, 2)
  assert_eq(comp_b_renders.val, 2)
}

///|
test "F-14 mid-patch keyed insert_before failure rolls back cleanly without releasing old children or leaking new nodes, and Runtime rebuilds cleanly on next update" {
  // 1. Direct reconcile_children rollback check
  let host = TestHost::new()
  let ul = match Host::create_element(host, "ul") {
    Ok(n) => n
    Err(_) => fail("ul")
  }
  assert_eq(Host::mark_root(host, ul), Ok(()))
  let ctx : ReconcileContext[Unit] = ReconcileContext::noop()
  let v1 : Array[VNode[Unit]] = [
    vel("li", key=Some("a"), children=[vtext("A")]),
    vel("li", key=Some("b"), children=[vtext("B")]),
    vel("li", key=Some("c"), children=[vtext("C")]),
  ]
  let (m1, _) = match reconcile_children(host, ul, [], v1, ctx) {
    Ok(v) => v
    Err(_) => fail("initial mount")
  }
  let node_a = m1[0].node_id
  let node_b = m1[1].node_id
  let node_c = m1[2].node_id
  // Update removes "a", reorders "c" before "b", and inserts "d" & "e"; fail on 2nd insert_before!
  let v2 : Array[VNode[Unit]] = [
    vel("li", key=Some("d"), children=[vtext("D")]),
    vel("li", key=Some("c"), children=[vtext("C")]),
    vel("li", key=Some("e"), children=[vtext("E")]),
    vel("li", key=Some("b"), children=[vtext("B")]),
  ]
  host.set_fail_insert_before_at(2)
  match reconcile_children(host, ul, m1, v2, ctx) {
    Err(UnsupportedOnTarget) => ()
    _ => fail("expected injected insert_before failure")
  }
  // ALL old children (including obsolete "a"!) remain ALIVE and connected, original order restored,
  // and ZERO newly created nodes ("d", "e") remain attached under ul!
  assert_eq(Host::is_connected(host, node_a), true)
  assert_eq(Host::is_connected(host, node_b), true)
  assert_eq(Host::is_connected(host, node_c), true)
  assert_eq(Host::children_of(host, ul), Ok([node_a, node_b, node_c]))

  // 2. Runtime recovery: after a mid-patch insert_before failure, next update rebuilds cleanly!
  let host2 = TestHost::new()
  let root2 = match Host::create_element(host2, "div") {
    Ok(n) => n
    Err(_) => fail("root2")
  }
  let view = fn(items : Array[String]) -> VNode[Array[String]] {
    let kids : Array[VNode[Array[String]]] = []
    for k in items {
      kids.push(vel("li", key=Some(k), children=[vtext(k)]))
    }
    vel("ul", children=kids)
  }
  let rt = match
    Runtime::mount(
      host2,
      root2,
      ["a", "b", "c"],
      fn(_m, next) { (next, []) },
      view,
      auto_flush=false,
    ) {
    Ok(r) => r
    Err(_) => fail("mount rt")
  }
  rt.dispatch(["d", "c", "e", "b"])
  host2.set_fail_insert_before_at(2)
  assert_eq(rt.flush(), Err(UnsupportedOnTarget))
  // Next update MUST cleanly rebuild and converge to exact DOM with zero orphan/stale nodes!
  rt.dispatch(["x", "y"])
  assert_eq(rt.flush(), Ok(1))
  assert_eq(host2.render_html(root2), "<div><ul><li>x</li><li>y</li></ul></div>")
}

///|
test "New High #1 and #2 BrowserHost generation-checked alias lookup and adoption tag verification" {
  // Verify BrowserHost headless creation, release, slot reuse, and generation invalidation
  let bh = BrowserHost::new()
  let n1 = match Host::create_element(bh, "div") {
    Ok(n) => n
    Err(_) => fail("n1")
  }
  assert_eq(Host::release_node(bh, n1), Ok(()))
  let n2 = match Host::create_element(bh, "span") {
    Ok(n) => n
    Err(_) => fail("n2")
  }
  // Reused slot must have bumped generation so n1 can never alias n2
  assert_eq(n1.slot(), n2.slot())
  assert_eq(n1.generation() != n2.generation(), true)
  assert_eq(Host::node_tag(bh, n1), Err(FreedHandle))
  assert_eq(Host::node_tag(bh, n2), Ok("span"))
  // Verify TagMismatch error formatting/equality and mount_by_id fail-closed outside browser
  let mismatch : HostError = TagMismatch(expected="div", actual="object")
  assert_eq(mismatch, TagMismatch(expected="div", actual="object"))
  assert_eq(bh.mount_by_id("missing"), Err(UnsupportedOnTarget))
}

///|
test "F-14 and Fable Low #3 BrowserHost DOM mutation failure preserves host bookkeeping, resets flushing, schedules pending continuation, and recovers cleanly" {
  // 1. Direct BrowserHost::insert_before DOM failure MUST NOT mutate host child arrays or parent pointers!
  let bh = BrowserHost::new()
  let ul = match Host::create_element(bh, "ul") {
    Ok(n) => n
    Err(_) => fail("ul")
  }
  let li_a = match Host::create_element(bh, "li") {
    Ok(n) => n
    Err(_) => fail("li_a")
  }
  let li_b = match Host::create_element(bh, "li") {
    Ok(n) => n
    Err(_) => fail("li_b")
  }
  let li_c = match Host::create_element(bh, "li") {
    Ok(n) => n
    Err(_) => fail("li_c")
  }
  assert_eq(Host::append_child(bh, ul, li_a), Ok(()))
  assert_eq(Host::append_child(bh, ul, li_b), Ok(()))
  bh.set_fail_dom_insert_before_at(1)
  assert_eq(
    Host::insert_before(bh, ul, li_c, Some(li_b)),
    Err(DomMutationFailed("insert_before")),
  )
  // Bookkeeping untouched: ul still has [li_a, li_b], li_c still has parent None!
  assert_eq(Host::children_of(bh, ul), Ok([li_a, li_b]))
  assert_eq(Host::parent_of(bh, li_c), Ok(None))

  // 2. Mid-patch Runtime recovery through BrowserHost + re-entrant continuation scheduling on flush error!
  let bh2 = BrowserHost::new()
  let root = match Host::create_element(bh2, "div") {
    Ok(n) => n
    Err(_) => fail("root")
  }
  let scheduled : Array[() -> Unit] = []
  let view = fn(items : Array[String]) -> VNode[Array[String]] {
    let kids : Array[VNode[Array[String]]] = []
    for k in items {
      kids.push(vel("li", key=Some(k), children=[vtext(k)]))
    }
    vel("ul", ref_id=Some("list"), children=kids)
  }
  let update = fn(
    _m : Array[String],
    next : Array[String],
  ) -> (Array[String], Array[Command[Array[String]]]) {
    (next, [])
  }
  // Subscription starts during `reconcile_subscriptions()` while `flushing == true` and
  // enqueues a re-entrant recovery message into `msg_queue` during the failing flush!
  let subs = fn(m : Array[String]) -> Array[SubSpec[Array[String]]] {
    if m.length() == 4 {
      [
        sub_custom("recover", fn(emit) {
          emit(["recovered-1", "recovered-2"])
          fn() { () }
        }),
      ]
    } else {
      []
    }
  }
  let rt = match
    Runtime::mount(
      bh2,
      root,
      ["a", "b", "c"],
      update,
      view,
      subscriptions=subs,
      auto_flush=true,
    ) {
    Ok(r) => r
    Err(_) => fail("mount bh2")
  }
  rt.set_continuation_scheduler(Some(fn(cb) { scheduled.push(cb) }))
  bh2.set_fail_dom_insert_before_at(2)
  rt.dispatch(["d", "c", "e", "b"])
  // Runtime MUST NOT stay marked flushing, records DomMutationFailed, AND schedules continuation
  // for the re-entrantly queued recovery message!
  assert_eq(rt.is_flushing(), false)
  assert_eq(rt.last_error(), Some(DomMutationFailed("insert_before")))
  assert_eq(rt.has_pending_work(), true)
  assert_eq(rt.has_scheduled_continuation(), true)
  assert_eq(scheduled.length(), 1)
  // Running the scheduled continuation cleanly rebuilds the DOM and converges to ["recovered-1", "recovered-2"]!
  let cont = scheduled.remove(0)
  cont()
  assert_eq(rt.is_flushing(), false)
  assert_eq(rt.model(), ["recovered-1", "recovered-2"])
  assert_eq(rt.has_pending_work(), false)
  assert_eq(rt.has_scheduled_continuation(), false)
  let ul_children = match Host::children_of(bh2, root) {
    Ok(top) => {
      assert_eq(top.length(), 1)
      match Host::children_of(bh2, top[0]) {
        Ok(lis) => lis
        Err(_) => fail("lis")
      }
    }
    Err(_) => fail("top")
  }
  assert_eq(ul_children.length(), 2)
}

///|
test "F-14 controlled property write failures preserve BrowserHost cache, return typed error, reset flushing, and recover" {
  // 1. Direct BrowserHost property writes: <input type="file"> non-empty value & injected
  //    throwing string/bool setters MUST fail with DomMutationFailed and preserve prior cache!
  let bh = BrowserHost::new()
  let file_inp = match Host::create_element(bh, "input") {
    Ok(n) => n
    Err(_) => fail("file_inp")
  }
  assert_eq(Host::set_attr(bh, file_inp, "type", "file"), Ok(()))
  assert_eq(Host::set_property_str(bh, file_inp, "value", ""), Ok(()))
  assert_eq(
    Host::set_property_str(bh, file_inp, "value", "C:\\fakepath\\secret.txt"),
    Err(DomMutationFailed("set_property_str")),
  )
  // Cache MUST stay "" (never polluted with the rejected non-empty path!)
  assert_eq(Host::get_property_str(bh, file_inp, "value"), Ok(""))

  let text_inp = match Host::create_element(bh, "input") {
    Ok(n) => n
    Err(_) => fail("text_inp")
  }
  assert_eq(Host::set_property_str(bh, text_inp, "value", "before"), Ok(()))
  assert_eq(Host::set_property_bool(bh, text_inp, "checked", true), Ok(()))
  bh.set_fail_dom_set_prop_str_at(1)
  assert_eq(
    Host::set_property_str(bh, text_inp, "value", "failed-write"),
    Err(DomMutationFailed("set_property_str")),
  )
  assert_eq(Host::get_property_str(bh, text_inp, "value"), Ok("before"))
  bh.set_fail_dom_set_prop_bool_at(1)
  assert_eq(
    Host::set_property_bool(bh, text_inp, "checked", false),
    Err(DomMutationFailed("set_property_bool")),
  )
  assert_eq(Host::get_property_bool(bh, text_inp, "checked"), Ok(true))

  // 2. Runtime flush with failing controlled <input type="file"> value write:
  //    MUST return typed DomMutationFailed, leave cache consistent, reset flushing=false,
  //    schedule continuation for re-entrant recovery work, and recover cleanly!
  let bh2 = BrowserHost::new()
  let root = match Host::create_element(bh2, "div") {
    Ok(n) => n
    Err(_) => fail("root")
  }
  let scheduled : Array[() -> Unit] = []
  let view = fn(val : String) -> VNode[String] {
    vel(
      "input",
      attrs=[("type", "file")],
      props=[StrProp("value", val)],
    )
  }
  let subs = fn(val : String) -> Array[SubSpec[String]] {
    if val == "C:\\fakepath\\blocked.txt" {
      [
        sub_custom("recover-file", fn(emit) {
          emit("")
          fn() { () }
        }),
      ]
    } else {
      []
    }
  }
  let rt = match
    Runtime::mount(
      bh2,
      root,
      "",
      fn(_m, next) { (next, []) },
      view,
      subscriptions=subs,
      auto_flush=true,
    ) {
    Ok(r) => r
    Err(_) => fail("mount file rt")
  }
  rt.set_continuation_scheduler(Some(fn(cb) { scheduled.push(cb) }))
  rt.dispatch("C:\\fakepath\\blocked.txt")
  assert_eq(rt.is_flushing(), false)
  assert_eq(rt.last_error(), Some(DomMutationFailed("set_property_str")))
  assert_eq(rt.has_pending_work(), true)
  assert_eq(rt.has_scheduled_continuation(), true)
  assert_eq(scheduled.length(), 1)
  // Verify mounted file input cache was NOT polluted with the rejected path!
  let mounted_inp = match Host::children_of(bh2, root) {
    Ok(kids) => {
      assert_eq(kids.length(), 1)
      kids[0]
    }
    Err(_) => fail("kids")
  }
  assert_eq(Host::get_property_str(bh2, mounted_inp, "value"), Ok(""))
  // Running the scheduled continuation recovers cleanly to ""!
  let cont = scheduled.remove(0)
  cont()
  assert_eq(rt.is_flushing(), false)
  assert_eq(rt.model(), "")
  assert_eq(rt.has_pending_work(), false)
  assert_eq(rt.has_scheduled_continuation(), false)

  // 3. Runtime flush with throwing BoolProp("checked", true) write:
  let bh3 = BrowserHost::new()
  let root3 = match Host::create_element(bh3, "div") {
    Ok(n) => n
    Err(_) => fail("root3")
  }
  let view_cb = fn(checked : Bool) -> VNode[Bool] {
    vel(
      "input",
      attrs=[("type", "checkbox")],
      props=[BoolProp("checked", checked)],
    )
  }
  let rt3 = match
    Runtime::mount(
      bh3,
      root3,
      false,
      fn(_m, next) { (next, []) },
      view_cb,
      auto_flush=false,
    ) {
    Ok(r) => r
    Err(_) => fail("mount cb rt")
  }
  let cb_node = match Host::children_of(bh3, root3) {
    Ok(kids) => {
      assert_eq(kids.length(), 1)
      kids[0]
    }
    Err(_) => fail("cb kids")
  }
  bh3.set_fail_dom_set_prop_bool_at(1)
  rt3.dispatch(true)
  assert_eq(rt3.flush(), Err(DomMutationFailed("set_property_bool")))
  assert_eq(rt3.is_flushing(), false)
  assert_eq(Host::get_property_bool(bh3, cb_node, "checked"), Ok(false))
  // Next flush cleanly rebuilds and applies checked=true!
  rt3.dispatch(true)
  assert_eq(rt3.flush(), Ok(1))
  assert_eq(rt3.is_flushing(), false)
  let cb_node_after = match Host::children_of(bh3, root3) {
    Ok(kids) => {
      assert_eq(kids.length(), 1)
      kids[0]
    }
    Err(_) => fail("cb kids after")
  }
  assert_eq(Host::get_property_bool(bh3, cb_node_after, "checked"), Ok(true))
}

///|
test "A11 F-06 default headless auto-flush drains 1100+ messages with zero stranding and bounded scheduler schedules real continuations" {
  let host = TestHost::new()
  let root = match Host::create_element(host, "div") {
    Ok(n) => n
    Err(_) => fail("root")
  }
  let view = fn(n : Int) -> VNode[Int] {
    vel("div", ref_id=Some("box"), children=[vtext(n.to_string())])
  }
  let update = fn(n : Int, msg : Int) -> (Int, Array[Command[Int]]) {
    let next = n + 1
    if msg < 70 {
      (next, [Command::measure("box", fn(_) { msg + 1 })])
    } else {
      (next, [])
    }
  }
  // 1. Default auto_flush=true with NO custom continuation scheduler installed:
  let rt = match Runtime::mount(host, root, 0, update, view, auto_flush=true) {
    Ok(r) => r
    Err(_) => fail("mount")
  }
  rt.dispatch(1)
  if microtask_supported() {
    // JS target: 64 synchronous rounds + real queue_microtask continuation scheduled!
    assert_eq(rt.model(), 64)
    assert_eq(rt.has_pending_work(), true)
    assert_eq(rt.has_scheduled_continuation(), true)
    assert_eq(rt.drain_continuations(), Ok(6))
    assert_eq(rt.model(), 70)
    assert_eq(rt.has_pending_work(), false)
    assert_eq(rt.has_scheduled_continuation(), false)
  } else {
    // Native & Wasm-GC headless default auto-flush: drains 70-message chain to quiescence
    // with continuation_scheduled NEVER falsely stuck true!
    assert_eq(rt.model(), 70)
    assert_eq(rt.has_pending_work(), false)
    assert_eq(rt.has_scheduled_continuation(), false)

    // 1,100-message re-entrant chain in headless default mode drains ALL 1,100 cleanly
    // with ZERO stranded messages and ZERO manual drain_continuations() needed!
    let host2 = TestHost::new()
    let root2 = match Host::create_element(host2, "div") {
      Ok(n) => n
      Err(_) => fail("root2")
    }
    let update_deep = fn(n : Int, msg : Int) -> (Int, Array[Command[Int]]) {
      let next = n + 1
      if msg < 1100 {
        (next, [Command::measure("box", fn(_) { msg + 1 })])
      } else {
        (next, [])
      }
    }
    let rt2 = match
      Runtime::mount(host2, root2, 0, update_deep, view, auto_flush=true) {
      Ok(r) => r
      Err(_) => fail("mount2")
    }
    rt2.dispatch(1)
    assert_eq(rt2.model(), 1100)
    assert_eq(rt2.has_pending_work(), false)
    assert_eq(rt2.has_scheduled_continuation(), false)
  }

  // 2. Bounded scheduler mode (all targets: native, js, wasm-gc):
  //    (a) 140-message chain (64 sync + 76 remaining): schedules real continuation callbacks
  //        and drains all 76 remaining messages purely through the scheduler!
  let host3 = TestHost::new()
  let root3 = match Host::create_element(host3, "div") {
    Ok(n) => n
    Err(_) => fail("root3")
  }
  let sched_queue : Array[() -> Unit] = []
  let update_140 = fn(n : Int, msg : Int) -> (Int, Array[Command[Int]]) {
    let next = n + 1
    if msg < 140 {
      (next, [Command::measure("box", fn(_) { msg + 1 })])
    } else {
      (next, [])
    }
  }
  let rt3 = match
    Runtime::mount(host3, root3, 0, update_140, view, auto_flush=true) {
    Ok(r) => r
    Err(_) => fail("mount3")
  }
  rt3.set_continuation_scheduler(Some(fn(cb) { sched_queue.push(cb) }))
  rt3.dispatch(1)
  assert_eq(rt3.model(), 64)
  assert_eq(rt3.has_pending_work(), true)
  assert_eq(rt3.has_scheduled_continuation(), true)
  assert_eq(sched_queue.length(), 1)
  let cont1 = sched_queue.remove(0)
  cont1()
  assert_eq(rt3.model(), 128)
  assert_eq(rt3.has_pending_work(), true)
  assert_eq(rt3.has_scheduled_continuation(), true)
  assert_eq(sched_queue.length(), 1)
  let cont2 = sched_queue.remove(0)
  cont2()
  assert_eq(rt3.model(), 140)
  assert_eq(rt3.has_pending_work(), false)
  assert_eq(rt3.has_scheduled_continuation(), false)
  assert_eq(sched_queue.length(), 0)

  //    (b) 1,100-message chain with custom scheduler drains completely via scheduled turns
  //        (ZERO manual drain_continuations() calls, ZERO stranded messages)!
  let host4 = TestHost::new()
  let root4 = match Host::create_element(host4, "div") {
    Ok(n) => n
    Err(_) => fail("root4")
  }
  let sched_1100 : Array[() -> Unit] = []
  let update_1100 = fn(n : Int, msg : Int) -> (Int, Array[Command[Int]]) {
    let next = n + 1
    if msg < 1100 {
      (next, [Command::measure("box", fn(_) { msg + 1 })])
    } else {
      (next, [])
    }
  }
  let rt4 = match
    Runtime::mount(host4, root4, 0, update_1100, view, auto_flush=true) {
    Ok(r) => r
    Err(_) => fail("mount4")
  }
  rt4.set_continuation_scheduler(Some(fn(cb) { sched_1100.push(cb) }))
  rt4.dispatch(1)
  assert_eq(rt4.model(), 64)
  assert_eq(rt4.has_scheduled_continuation(), true)
  assert_eq(sched_1100.length(), 1)
  let mut turns = 0
  while !sched_1100.is_empty() && turns < 32 {
    let cb = sched_1100.remove(0)
    cb()
    turns += 1
  }
  assert_eq(turns, 17)
  assert_eq(rt4.model(), 1100)
  assert_eq(rt4.has_pending_work(), false)
  assert_eq(rt4.has_scheduled_continuation(), false)
}
