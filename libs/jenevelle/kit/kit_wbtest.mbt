///|
/// Comprehensive cross-target acceptance tests for all 8 headless accessible `kit`
/// state machines (`Dialog`, `Popover`, `Menu`, `Tabs`, `Toast`, `Form`, `VirtualList`,
/// `FocusTrap`) exercising keyboard, focus, dismissal, and WAI-ARIA semantics (`SWB-018`, `SWB-028`).

///|
fn mk_key(
  key : String,
  shift~ : Bool = false,
  ctrl~ : Bool = false,
  alt~ : Bool = false,
  meta~ : Bool = false,
  composing~ : Bool = false,
) -> @web.KeyPayload {
  { key, code: key, ctrl, alt, shift, meta, repeat: false, composing }
}

///|
fn attr_val(attrs : Array[(String, String)], name : String) -> String? {
  for kv in attrs {
    if kv.0 == name {
      return Some(kv.1)
    }
  }
  None
}

///|
test "SWB-018 SWB-028 Dialog ARIA, Escape dismissal, opener/fallback focus restore, and ModalStack sync" {
  let host = @web.TestHost::new()
  let root = match @web.Host::create_element(host, "div") {
    Ok(n) => n
    Err(_) => fail("root create failed")
  }
  ignore(@web.Host::mark_root(host, root))
  let opener = match @web.Host::create_element(host, "button") {
    Ok(n) => n
    Err(_) => fail("opener create failed")
  }
  let fallback = match @web.Host::create_element(host, "button") {
    Ok(n) => n
    Err(_) => fail("fallback create failed")
  }
  let dlg_node = match @web.Host::create_element(host, "dialog") {
    Ok(n) => n
    Err(_) => fail("dialog create failed")
  }
  ignore(@web.Host::append_child(host, root, opener))
  ignore(@web.Host::append_child(host, root, fallback))
  ignore(@web.Host::append_child(host, root, dlg_node))
  let modals = @web.ModalStack::new()
  let d0 = DialogState::new(
    "confirm-dlg",
    "confirm-title",
    described_by=Some("confirm-desc"),
    opener_ref=Some("open-btn"),
    fallback_ref=Some("fallback-btn"),
    initial_focus_ref=Some("confirm-ok"),
  )
  let attrs = d0.dialog_attrs()
  assert_eq(attr_val(attrs, "role"), Some("dialog"))
  assert_eq(attr_val(attrs, "aria-modal"), Some("true"))
  assert_eq(attr_val(attrs, "aria-labelledby"), Some("confirm-title"))
  assert_eq(attr_val(attrs, "aria-describedby"), Some("confirm-desc"))
  // Pure open + Escape dismissal restores opener_ref
  let t_open = d0.open_dialog()
  assert_eq(t_open.state.is_open(), true)
  assert_eq(t_open.focus_target, Some("confirm-ok"))
  let t_esc = t_open.state.handle_key(mk_key("Escape"))
  assert_eq(t_esc.state.is_open(), false)
  assert_eq(t_esc.closed_via_escape, true)
  assert_eq(t_esc.focus_target, Some("open-btn"))
  // Fallback when opener_ref is None
  let d_fb = DialogState::new(
    "fb-dlg",
    "fb-title",
    fallback_ref=Some("fallback-btn"),
  )
  let t_fb_open = d_fb.open_dialog()
  let t_fb_close = t_fb_open.state.close_dialog()
  assert_eq(t_fb_close.focus_target, Some("fallback-btn"))
  // Live Host + ModalStack integration: opener disconnected -> restores connected fallback!
  let d_live = match
    d0.sync_open_with_host(
      modals,
      host,
      dlg_node,
      opener=Some(opener),
      fallback=Some(fallback),
    ) {
    Ok(st) => st
    Err(_) => fail("sync_open failed")
  }
  assert_eq(d_live.is_open(), true)
  assert_eq(host.is_modal_open(dlg_node), true)
  assert_eq(modals.depth(), 1)
  // Disconnect opener before close -> must restore fallback node!
  ignore(@web.Host::remove_child(host, root, opener))
  let (d_closed, restored_node) = match
    d_live.sync_close_with_host(modals, host) {
    Ok(v) => v
    Err(_) => fail("sync_close failed")
  }
  assert_eq(d_closed.is_open(), false)
  assert_eq(host.is_modal_open(dlg_node), false)
  assert_eq(restored_node, Some(fallback))
  assert_eq(host.focused(), Some(fallback))
}

///|
test "SWB-018 SWB-028 Popover ARIA, toggle, outside-click & Escape dismissal, and top-layer commit order" {
  let p0 = PopoverState::new("help-pop", "help-btn", has_popup="dialog")
  assert_eq(attr_val(p0.trigger_attrs(), "aria-expanded"), Some("false"))
  assert_eq(attr_val(p0.trigger_attrs(), "aria-haspopup"), Some("dialog"))
  assert_eq(attr_val(p0.trigger_attrs(), "aria-controls"), Some("help-pop"))
  let p1 = p0.toggle()
  assert_eq(p1.is_open(), true)
  assert_eq(attr_val(p1.trigger_attrs(), "aria-expanded"), Some("true"))
  assert_eq(attr_val(p1.content_attrs(), "aria-hidden"), Some("false"))
  // Inside click keeps popover open; outside click dismisses it
  let inside = p1.handle_outside_click(true)
  assert_eq(inside.dismissed, false)
  assert_eq(inside.state.is_open(), true)
  let outside = p1.handle_outside_click(false)
  assert_eq(outside.dismissed, true)
  assert_eq(outside.state.is_open(), false)
  // Escape dismisses open popover and returns focus to trigger_id
  let p2 = p0.open_popover()
  let esc = p2.handle_key(mk_key("Escape"))
  assert_eq(esc.dismissed, true)
  assert_eq(esc.state.is_open(), false)
  assert_eq(esc.focus_target, Some("help-btn"))
  // Top-layer commit order opens modals strictly BEFORE popovers
  let host = @web.TestHost::new()
  let dlg = match @web.Host::create_element(host, "dialog") {
    Ok(n) => n
    Err(_) => fail("dialog create failed")
  }
  let pop = match @web.Host::create_element(host, "div") {
    Ok(n) => n
    Err(_) => fail("popover create failed")
  }
  assert_eq(commit_top_layer_order(host, [dlg], [pop]), Ok(()))
  let log = host.top_layer_log()
  assert_eq(log.length(), 2)
  assert_eq(log[0].has_prefix("modal:"), true)
  assert_eq(log[1].has_prefix("popover:"), true)
}

///|
test "SWB-018 SWB-028 Menu bounded wrap navigation skipping disabled items, typeahead, Enter/Space/Escape, and ARIA" {
  let items = [
    MenuItem::new("m-0", "Apple"),
    MenuItem::new("m-1", "Apricot", disabled=true),
    MenuItem::new("m-2", "Banana"),
    MenuItem::new("m-3", "Cherry"),
    MenuItem::new("m-4", "Date"),
  ]
  let m0 = MenuState::new("actions-menu", items)
  assert_eq(m0.active_index, 0)
  assert_eq(attr_val(m0.menu_attrs(), "role"), Some("menu"))
  assert_eq(attr_val(m0.menu_attrs(), "aria-activedescendant"), Some("m-0"))
  assert_eq(attr_val(m0.item_attrs(1), "role"), Some("menuitem"))
  assert_eq(attr_val(m0.item_attrs(1), "aria-disabled"), Some("true"))
  // ArrowDown skips disabled m-1 -> lands on m-2
  let (m1, o1) = m0.handle_key(mk_key("ArrowDown"))
  assert_eq(o1, ActiveChanged(2))
  assert_eq(attr_val(m1.menu_attrs(), "aria-activedescendant"), Some("m-2"))
  // End jumps to last enabled item m-4; ArrowDown wraps back to m-0!
  let (m_end, o_end) = m1.handle_key(mk_key("End"))
  assert_eq(o_end, ActiveChanged(4))
  let (m_wrap, o_wrap) = m_end.handle_key(mk_key("ArrowDown"))
  assert_eq(o_wrap, ActiveChanged(0))
  assert_eq(attr_val(m_wrap.menu_attrs(), "aria-activedescendant"), Some("m-0"))
  // ArrowUp from 0 wraps to last enabled item m-4
  let (m_up, o_up) = m_wrap.handle_key(mk_key("ArrowUp"))
  assert_eq(o_up, ActiveChanged(4))
  // Home jumps to first enabled item m-0
  let (m_home, o_home) = m_up.handle_key(mk_key("Home"))
  assert_eq(o_home, ActiveChanged(0))
  // Typeahead "ch" matches "Cherry" (index 3) and skips disabled "Apricot"
  let (m_t1, o_t1) = m_home.handle_key(mk_key("c"), now_ms=100.0)
  assert_eq(o_t1, ActiveChanged(3))
  let (m_t2, o_t2) = m_t1.handle_key(mk_key("h"), now_ms=200.0)
  assert_eq(o_t2, ActiveChanged(3))
  assert_eq(m_t2.active_descendant_id(), Some("m-3"))
  // Enter activates m-3 and closes menu
  let (m_act, o_act) = m_t2.handle_key(mk_key("Enter"))
  assert_eq(o_act, Activated(index=3, item_id="m-3"))
  assert_eq(m_act.open, false)
  // Space activates active item; Escape dismisses
  let (m_sp, o_sp) = m1.handle_key(mk_key(" "))
  assert_eq(o_sp, Activated(index=2, item_id="m-2"))
  assert_eq(m_sp.open, false)
  let (m_esc, o_esc) = m1.handle_key(mk_key("Escape"))
  assert_eq(o_esc, Dismissed)
  assert_eq(m_esc.open, false)
}

///|
test "SWB-018 SWB-028 Tabs roving tabindex, automatic & manual activation, Home/End, and WAI-ARIA" {
  let tabs = [
    TabItem::new("tab-0", "panel-0", "Overview"),
    TabItem::new("tab-1", "panel-1", "Disabled", disabled=true),
    TabItem::new("tab-2", "panel-2", "Specs"),
    TabItem::new("tab-3", "panel-3", "Audit"),
  ]
  // Automatic mode
  let t0 = TabsState::new("main-tabs", tabs, activation=Automatic)
  assert_eq(attr_val(t0.tablist_attrs(), "role"), Some("tablist"))
  assert_eq(attr_val(t0.tab_attrs(0), "role"), Some("tab"))
  assert_eq(attr_val(t0.tab_attrs(0), "aria-selected"), Some("true"))
  assert_eq(attr_val(t0.tab_attrs(0), "aria-controls"), Some("panel-0"))
  assert_eq(attr_val(t0.tab_attrs(0), "tabindex"), Some("0"))
  assert_eq(attr_val(t0.tab_attrs(2), "tabindex"), Some("-1"))
  assert_eq(attr_val(t0.panel_attrs(0), "role"), Some("tabpanel"))
  assert_eq(attr_val(t0.panel_attrs(0), "aria-labelledby"), Some("tab-0"))
  assert_eq(attr_val(t0.panel_attrs(2), "hidden"), Some("true"))
  // ArrowRight skips disabled tab-1 -> focuses & selects tab-2
  let tr1 = t0.handle_key(mk_key("ArrowRight"))
  assert_eq(tr1.selection_changed, true)
  assert_eq(tr1.focus_tab_id, Some("tab-2"))
  assert_eq(tr1.state.selected_index, 2)
  assert_eq(attr_val(tr1.state.tab_attrs(0), "tabindex"), Some("-1"))
  assert_eq(attr_val(tr1.state.tab_attrs(2), "tabindex"), Some("0"))
  assert_eq(attr_val(tr1.state.tab_attrs(2), "aria-selected"), Some("true"))
  // End -> tab-3; ArrowRight wraps -> tab-0; ArrowLeft wraps -> tab-3; Home -> tab-0
  let tr_end = tr1.state.handle_key(mk_key("End"))
  assert_eq(tr_end.state.selected_index, 3)
  let tr_wrap = tr_end.state.handle_key(mk_key("ArrowRight"))
  assert_eq(tr_wrap.state.selected_index, 0)
  let tr_left = tr_wrap.state.handle_key(mk_key("ArrowLeft"))
  assert_eq(tr_left.state.selected_index, 3)
  let tr_home = tr_left.state.handle_key(mk_key("Home"))
  assert_eq(tr_home.state.selected_index, 0)
  // Manual activation mode moves focus without changing selection until Enter/Space
  let tm0 = TabsState::new("manual-tabs", tabs, activation=Manual)
  let tm1 = tm0.handle_key(mk_key("ArrowRight"))
  assert_eq(tm1.selection_changed, false)
  assert_eq(tm1.state.focused_index, 2)
  assert_eq(tm1.state.selected_index, 0)
  assert_eq(attr_val(tm1.state.tab_attrs(2), "tabindex"), Some("0"))
  assert_eq(attr_val(tm1.state.tab_attrs(2), "aria-selected"), Some("false"))
  let tm2 = tm1.state.handle_key(mk_key("Enter"))
  assert_eq(tm2.selection_changed, true)
  assert_eq(tm2.state.selected_index, 2)
}

///|
test "SWB-018 SWB-028 Toast FIFO bounded queue, ClockPort/tick auto-dismiss, hover/focus pause, and ARIA live regions" {
  let q = ToastQueue::new(max_visible=2)
  let t1 = q.push("Saved", severity=Success, duration_ms=1000, id=Some("t1"))
  let t2 = q.push("Disk low", severity=Error, duration_ms=2000, id=Some("t2"))
  assert_eq(attr_val(toast_attrs(t1), "role"), Some("status"))
  assert_eq(attr_val(toast_attrs(t1), "aria-live"), Some("polite"))
  assert_eq(attr_val(toast_attrs(t2), "role"), Some("alert"))
  assert_eq(attr_val(toast_attrs(t2), "aria-live"), Some("assertive"))
  // Bounded FIFO eviction when pushing 3rd item into max_visible=2
  let _t3 = q.push("Ready", severity=Info, duration_ms=1500, id=Some("t3"))
  assert_eq(q.len(), 2)
  assert_eq(q.get("t1"), None)
  assert_eq(q.get("t2") != None, true)
  assert_eq(q.get("t3") != None, true)
  // Pause t2 on focus/hover -> tick does NOT expire t2, while t3 expires cleanly
  assert_eq(q.pause("t2"), true)
  let dismissed_1 = q.tick(1600)
  assert_eq(dismissed_1, ["t3"])
  assert_eq(q.get("t2") != None, true)
  // Resume t2 and schedule auto-dismiss via MockClock
  assert_eq(q.resume_toast("t2"), true)
  let clock = @web.MockClock::new()
  let fired : Array[String] = []
  let tid = q.schedule_dismiss(clock, "t2", fn(id) { fired.push(id) })
  assert_eq(tid != None, true)
  ignore(clock.advance_by(2000.0))
  assert_eq(fired, ["t2"])
  assert_eq(q.len(), 0)
  // Manual dismiss removes item immediately
  ignore(q.push("Manual", duration_ms=0, id=Some("t4")))
  assert_eq(q.dismiss("t4"), true)
  assert_eq(q.len(), 0)
}

///|
test "SWB-018 SWB-028 Form dirty/touched tracking, typed validation, ARIA, and post-commit Focus on first invalid field" {
  let form = FormState::new()
  form.register_field("email", initial_value="", input_id=Some("inp-email"))
  form.register_field("password", initial_value="", input_id=Some("inp-pass"))
  assert_eq(form.is_dirty(), false)
  assert_eq(form.set_value("email", "not-an-email"), true)
  assert_eq(form.is_dirty(), true)
  assert_eq(form.set_touched("email"), true)
  assert_eq(form.is_touched("email"), true)
  let validators : Map[String, (String) -> FormFieldError?] = Map([
    (
      "email",
      fn(v : String) {
        if v.contains("@") {
          None
        } else {
          Some(FormFieldError::new("email", "invalid_email", "Must include @"))
        }
      },
    ),
    (
      "password",
      fn(v : String) {
        if v.length() >= 8 {
          None
        } else {
          Some(FormFieldError::new("password", "too_short", "Min 8 chars"))
        }
      },
    ),
  ])
  // Mount a TestHarness form to verify post-commit Focus command lands on first invalid field!
  let h : @web.TestHarness[FormState, String] = match
    @web.TestHarness::mount(
      form,
      fn(st, msg) {
        if msg == "submit" {
          let outcome = st.submit(validators)
          (st, [outcome.focus_command()])
        } else {
          (st, [])
        }
      },
      fn(st) {
        @web.vel(
          "form",
          attrs=[("id", "signup-form")],
          children=[
            @web.vel(
              "input",
              attrs=st.field_attrs("email"),
              ref_id=Some("inp-email"),
            ),
            @web.vel(
              "input",
              attrs=st.field_attrs("password"),
              ref_id=Some("inp-pass"),
            ),
          ],
        )
      },
    ) {
    Ok(harness) => harness
    Err(_) => fail("form harness mount failed")
  }
  match h.dispatch_and_settle("submit") {
    Ok(_) => ()
    Err(e) => fail("submit settle failed: " + e)
  }
  assert_eq(h.focused_id(), Some("inp-email"))
  let email_attrs = h.model().field_attrs("email")
  assert_eq(attr_val(email_attrs, "aria-invalid"), Some("true"))
  assert_eq(attr_val(email_attrs, "aria-describedby"), Some("field-email-error"))
  assert_eq(attr_val(h.model().error_attrs("email"), "role"), Some("alert"))
  // Fix email -> second submit focuses password as the new first invalid field
  ignore(h.model().set_value("email", "ada@selune.dev"))
  match h.dispatch_and_settle("submit") {
    Ok(_) => ()
    Err(e) => fail("second submit failed: " + e)
  }
  assert_eq(h.focused_id(), Some("inp-pass"))
  // Fix password -> valid submission emits no errors and clears aria-invalid
  ignore(h.model().set_value("password", "correcthorse"))
  let ok_outcome = h.model().submit(validators)
  assert_eq(ok_outcome.valid, true)
  assert_eq(ok_outcome.first_invalid_field_id, None)
  assert_eq(attr_val(h.model().field_attrs("password"), "aria-invalid"), Some("false"))
}

///|
test "SWB-018 SWB-028 VirtualList exact overscan bounds at 250_000 items, domain rejection, keyboard scroll, and ARIA" {
  // Explicit domain validation (no silent truncation!)
  assert_eq(
    VirtualListState::new("vl", -1, 32, 10),
    Err(TotalOutOfRange(-1)),
  )
  assert_eq(
    VirtualListState::new("vl", 1000000001, 32, 10),
    Err(TotalOutOfRange(1000000001)),
  )
  assert_eq(
    VirtualListState::new("vl", 100, 0, 10),
    Err(ItemHeightInvalid(0)),
  )
  assert_eq(
    VirtualListState::new("vl", 100, 32, 4097),
    Err(VisibleCapOutOfRange(4097)),
  )
  assert_eq(
    VirtualListState::new("vl", 100, 32, 10, overscan=1025),
    Err(OverscanOutOfRange(1025)),
  )
  // Exact SWB-018 scenario: 250_000 items, visible_cap=12, overscan=3, first_visible=200_000
  let vl = match
    VirtualListState::new(
      "big-list",
      250000,
      40,
      12,
      overscan=3,
      first_visible=200000,
    ) {
    Ok(v) => v
    Err(_) => fail("valid VirtualList failed")
  }
  let range = vl.window()
  assert_eq(range.start_idx, 199997)
  assert_eq(range.end_idx, 200015)
  assert_eq(range.end_idx - range.start_idx <= 18, true)
  assert_eq(vl.total_height_px(), 10000000L)
  assert_eq(vl.offset_y_px(200000), 8000000L)
  assert_eq(attr_val(vl.list_attrs(), "role"), Some("list"))
  let item_a = vl.item_attrs(200000)
  assert_eq(attr_val(item_a, "role"), Some("listitem"))
  assert_eq(attr_val(item_a, "aria-setsize"), Some("250000"))
  assert_eq(attr_val(item_a, "aria-posinset"), Some("200001"))
  // Keyboard PageDown / PageUp / Home / End (accessing sealed state via getters)
  let vl_pd = vl.handle_key(mk_key("PageDown"))
  assert_eq(vl_pd.first_visible(), 200012)
  let vl_pu = vl_pd.handle_key(mk_key("PageUp"))
  assert_eq(vl_pu.first_visible(), 200000)
  let vl_home = vl_pu.handle_key(mk_key("Home"))
  assert_eq(vl_home.first_visible(), 0)
  assert_eq(vl_home.window(), { start_idx: 0, end_idx: 15 })
  let vl_end = vl_home.handle_key(mk_key("End"))
  assert_eq(vl_end.focused_index(), 249999)
  assert_eq(vl_end.first_visible(), 249988)
  assert_eq(vl_end.window(), { start_idx: 249985, end_idx: 250000 })
  assert_eq(vl_end.id(), "big-list")
  assert_eq(vl_end.total(), 250000)
  assert_eq(vl_end.item_height(), 40)
  assert_eq(vl_end.visible_cap(), 12)
  assert_eq(vl_end.overscan(), 3)
}

///|
test "SWB-010 SWB-028 DialogState sync_open_with_host rolls back on show_modal failure and syncs native cancel/close once" {
  // 1. Failed show_modal (BrowserHost outside browser returns UnsupportedOnTarget) rolls back stack!
  let bh = @web.BrowserHost::new()
  let bh_dlg = match @web.Host::create_element(bh, "dialog") {
    Ok(n) => n
    Err(_) => fail("bh dialog")
  }
  let modals1 = @web.ModalStack::new()
  let d1 = DialogState::new("fail-dlg", "fail-title")
  assert_eq(
    d1.sync_open_with_host(modals1, bh, bh_dlg),
    Err(@web.ShowModalFailed("fail-dlg")),
  )
  assert_eq(modals1.depth(), 0)
  assert_eq(modals1.is_active(), false)
  assert_eq(d1.is_open(), false)

  // 2. Successful open on TestHost captures live focused opener automatically,
  //    and native cancel + close restores focus and invokes on_native_close EXACTLY ONCE!
  let th = @web.TestHost::new()
  let root = match @web.Host::create_element(th, "div") {
    Ok(n) => n
    Err(_) => fail("root")
  }
  assert_eq(@web.Host::mark_root(th, root), Ok(()))
  let opener_btn = match @web.Host::create_element(th, "button") {
    Ok(n) => n
    Err(_) => fail("opener")
  }
  let dlg_node = match @web.Host::create_element(th, "dialog") {
    Ok(n) => n
    Err(_) => fail("dlg")
  }
  assert_eq(@web.Host::append_child(th, root, opener_btn), Ok(()))
  assert_eq(@web.Host::append_child(th, root, dlg_node), Ok(()))
  assert_eq(@web.Host::focus(th, opener_btn), Ok(()))
  let modals2 = @web.ModalStack::new()
  let close_calls = Ref(0)
  let restored_ref : Ref[@web.NodeId?] = Ref(None)
  let d2 = DialogState::new("native-dlg", "native-title")
  let d2_open = match
    d2.sync_open_with_host(
      modals2,
      th,
      dlg_node,
      on_native_close=fn(r) {
        close_calls.val += 1
        restored_ref.val = r
      },
    ) {
    Ok(s) => s
    Err(_) => fail("sync_open_with_host failed")
  }
  assert_eq(d2_open.is_open(), true)
  assert_eq(modals2.depth(), 1)
  // Move focus inside dialog
  assert_eq(@web.Host::focus(th, dlg_node), Ok(()))
  // Native Escape triggers `cancel` followed by `close` -> restores opener ONCE!
  ignore(
    th.dispatch_event(
      dlg_node,
      "cancel",
      @web.Custom({ event_type: "cancel", detail: "" }),
    ),
  )
  ignore(
    th.dispatch_event(
      dlg_node,
      "close",
      @web.Custom({ event_type: "close", detail: "" }),
    ),
  )
  assert_eq(close_calls.val, 1)
  assert_eq(modals2.depth(), 0)
  assert_eq(restored_ref.val, Some(opener_btn))
  assert_eq(th.focused(), Some(opener_btn))
}

///|
test "A07 native dialog cancel default-prevented keeps dialog open and queued stale close cannot close reopened dialog" {
  let th = @web.TestHost::new()
  let root = match @web.Host::create_element(th, "div") {
    Ok(n) => n
    Err(_) => fail("root")
  }
  assert_eq(@web.Host::mark_root(th, root), Ok(()))
  let opener = match @web.Host::create_element(th, "button") {
    Ok(n) => n
    Err(_) => fail("opener")
  }
  let dlg = match @web.Host::create_element(th, "dialog") {
    Ok(n) => n
    Err(_) => fail("dlg")
  }
  assert_eq(@web.Host::append_child(th, root, opener), Ok(()))
  assert_eq(@web.Host::append_child(th, root, dlg), Ok(()))
  assert_eq(@web.Host::focus(th, opener), Ok(()))

  // Another listener on the dialog cancels dismissal (`preventDefault()` on `cancel`)!
  let block_cancel = Ref(true)
  let _ = @web.Host::add_listener(th, dlg, "cancel", false, false, fn(_) {
    block_cancel.val
  })

  let modals = @web.ModalStack::new()
  let closes = Ref(0)
  assert_eq(
    modals.open_dialog_with_host("dlg-a07", th, dlg, on_close=fn(_) {
      closes.val += 1
    }),
    Ok(()),
  )
  assert_eq(modals.depth(), 1)
  assert_eq(@web.Host::get_property_bool(th, dlg, "open"), Ok(true))

  // 1. Dispatch `cancel` while blocked -> MUST NOT pop stack or close dialog!
  let cancel_out = match
    th.dispatch_event(
      dlg,
      "cancel",
      @web.Custom({ event_type: "cancel", detail: "" }),
    ) {
    Ok(o) => o
    Err(_) => fail("cancel dispatch")
  }
  assert_eq(cancel_out.default_prevented, true)
  assert_eq(modals.depth(), 1)
  assert_eq(@web.Host::get_property_bool(th, dlg, "open"), Ok(true))
  assert_eq(closes.val, 0)

  // 2. Close and immediately reopen the SAME dialog element (`open == true`),
  //    then deliver a queued stale `close` event -> MUST NOT close the newly reopened dialog!
  assert_eq(modals.close_and_restore("dlg-a07", th) is Ok(_), true)
  assert_eq(modals.depth(), 0)
  assert_eq(
    modals.open_dialog_with_host("dlg-a07", th, dlg, on_close=fn(_) {
      closes.val += 1
    }),
    Ok(()),
  )
  assert_eq(modals.depth(), 1)
  assert_eq(@web.Host::get_property_bool(th, dlg, "open"), Ok(true))
  // Stale queued `close` arrives while element's live `open == true` -> MUST be ignored!
  ignore(
    th.dispatch_event(
      dlg,
      "close",
      @web.Custom({ event_type: "close", detail: "" }),
    ),
  )
  assert_eq(modals.depth(), 1)
  assert_eq(@web.Host::get_property_bool(th, dlg, "open"), Ok(true))
  assert_eq(closes.val, 0)

  // 3. Unblock cancel -> normal Escape (`cancel` not prevented -> `open=false` -> `close`) closes ONCE!
  block_cancel.val = false
  ignore(
    th.dispatch_event(
      dlg,
      "cancel",
      @web.Custom({ event_type: "cancel", detail: "" }),
    ),
  )
  assert_eq(@web.Host::get_property_bool(th, dlg, "open"), Ok(false))
  ignore(
    th.dispatch_event(
      dlg,
      "close",
      @web.Custom({ event_type: "close", detail: "" }),
    ),
  )
  assert_eq(modals.depth(), 0)
  assert_eq(closes.val, 1)
  assert_eq(th.focused(), Some(opener))
}

///|
test "Med #8 toast dismiss and eviction cancel timers and generation binding prevents stale timer from dismissing reused ID" {
  let clock = @web.MockClock::new()
  let q = ToastQueue::new(max_visible=2)
  let dismissed_ids : Array[String] = []

  // 1. Push toast "notice" with 500ms auto-dismiss, then manually dismiss and immediately reuse ID "notice"!
  let _ = q.push("First notice", duration_ms=500, id=Some("notice"))
  assert_eq(
    q.schedule_dismiss(clock, "notice", fn(id) { dismissed_ids.push(id) })
    is Some(_),
    true,
  )
  assert_eq(clock.pending_count(), 1)
  assert_eq(q.dismiss("notice"), true)
  // Timer MUST have been cancelled on the clock immediately upon dismiss!
  assert_eq(clock.pending_count(), 0)
  // Reuse the same ID "notice" with longer 2000ms lifetime
  let _ = q.push("Replacement notice", duration_ms=2000, id=Some("notice"))
  assert_eq(
    q.schedule_dismiss(clock, "notice", fn(id) { dismissed_ids.push(id) })
    is Some(_),
    true,
  )
  // Advance past old 500ms timeout -> replacement MUST remain alive!
  let _ = clock.advance_by(600.0)
  assert_eq(dismissed_ids, [])
  match q.get("notice") {
    Some(it) => assert_eq(it.message, "Replacement notice")
    None => fail("replacement toast was wrongly dismissed!")
  }

  // 2. Eviction cancels evicted toast's timer and prevents reuse collision!
  let _ = q.push("Second slot", duration_ms=3000, id=Some("slot2"))
  // Queue is at max_visible=2: pushing "slot3" evicts "notice" and cancels its 2000ms timer!
  let _ = q.push("Third slot", duration_ms=3000, id=Some("slot3"))
  assert_eq(q.get("notice"), None)
  assert_eq(clock.pending_count(), 0)
  // Re-push "notice" (evicting "slot2"), schedule nothing, advance past 2000ms -> MUST stay alive!
  let _ = q.push("Reborn notice", duration_ms=0, id=Some("notice"))
  let _ = clock.advance_by(5000.0)
  assert_eq(dismissed_ids, [])
  match q.get("notice") {
    Some(it) => assert_eq(it.message, "Reborn notice")
    None => fail("reborn toast after eviction was wrongly dismissed!")
  }
}

///|
test "SWB-018 SWB-028 FocusTrap cyclic Tab/Shift+Tab wrap, single/empty fallback, and previous focus restoration" {
  // Multi-child cyclic wrap
  let ft0 = FocusTrapState::new("modal-trap", ["btn-a", "btn-b", "btn-c"])
  let act = ft0.activate(previous_focus_id=Some("trigger-btn"))
  assert_eq(act.state.is_active(), true)
  assert_eq(act.next_focus_id, Some("btn-a"))
  assert_eq(attr_val(act.state.container_attrs(), "tabindex"), Some("-1"))
  // Tab from last -> wraps to first
  let t1 = act.state.handle_key(
    mk_key("Tab"),
    active_element_id=Some("btn-c"),
  )
  assert_eq(t1.prevent_default, true)
  assert_eq(t1.next_focus_id, Some("btn-a"))
  // Shift+Tab from first -> wraps to last
  let t2 = t1.state.handle_key(
    mk_key("Tab", shift=true),
    active_element_id=Some("btn-a"),
  )
  assert_eq(t2.prevent_default, true)
  assert_eq(t2.next_focus_id, Some("btn-c"))
  // Deactivate restores previous focus
  let deact = t2.state.deactivate()
  assert_eq(deact.state.is_active(), false)
  assert_eq(deact.next_focus_id, Some("trigger-btn"))
  // Single focusable child stays pinned
  let ft_single = FocusTrapState::new("single-trap", ["only-btn"]).activate()
  let ts = ft_single.state.handle_key(mk_key("Tab"))
  assert_eq(ts.prevent_default, true)
  assert_eq(ts.next_focus_id, Some("only-btn"))
  // Empty container trap falls back cleanly to container_id
  let ft_empty = FocusTrapState::new("empty-trap", []).activate(
    previous_focus_id=Some("outer-btn"),
  )
  assert_eq(ft_empty.next_focus_id, Some("empty-trap"))
  let te = ft_empty.state.handle_key(mk_key("Tab"))
  assert_eq(te.prevent_default, true)
  assert_eq(te.next_focus_id, Some("empty-trap"))
  let te_rel = te.state.deactivate()
  assert_eq(te_rel.next_focus_id, Some("outer-btn"))
}
