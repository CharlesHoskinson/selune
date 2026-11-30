///|
/// Whitebox tests for SelûneCraft accessible Jenevelle `kit` widgets, keyed VDOM,
/// scoped TEA runtime, and deterministic `ReplayLog` / `TestHarness` (`SCJ-011`..`SCJ-019`).

///|
fn mk_key(
  key : String,
  code~ : String = "",
  shift~ : Bool = false,
  ctrl~ : Bool = false,
  alt~ : Bool = false,
  meta~ : Bool = false,
  repeat~ : Bool = false,
  composing~ : Bool = false,
) -> @jweb.KeyPayload {
  {
    key,
    code: if code.is_empty() { key } else { code },
    ctrl,
    alt,
    shift,
    meta,
    repeat,
    composing,
  }
}

///|
fn sample_worlds() -> Array[WorldSlotRow] {
  [
    WorldSlotRow::new(
      "w1",
      "Moonmeadow Alpha",
      seed="42",
      rev=3,
      voxel_edits=12,
      is_active=true,
      has_unsaved_edits=true,
    ),
    WorldSlotRow::new(
      "w2",
      "Silverpine Ridge",
      seed="1337",
      rev=5,
      voxel_edits=40,
      can_delete=true,
    ),
    WorldSlotRow::new(
      "w3",
      "Starlight Canyon",
      seed="777",
      rev=1,
      voxel_edits=0,
      can_delete=false,
    ),
  ]
}

///|
fn mount_harness(
  init : MenuModel,
  log_capacity~ : Int32 = 128,
) -> @jweb.TestHarness[MenuModel, MenuMsg] {
  match
    @jweb.TestHarness::mount(
      init,
      update_menu_tea,
      view_menu_root,
      subscriptions=menu_subscriptions,
      log_capacity~,
    ) {
    Ok(h) => h
    Err(_) => abort("TestHarness::mount failed unexpectedly")
  }
}

///|
test "SCJ-011: Pause, Settings, WorldSlots labeled Dialogs, inert background, ClearHeldGameplayInput & top-only Escape" {
  let init = MenuModel::new(world_slots=sample_worlds(), active_world_id="w1")
  let host = @jweb.TestHost::new()
  let root = match @jweb.Host::create_element(host, "div") {
    Ok(n) => n
    Err(_) => fail("create root failed")
  }
  let ctrl = match MenuController::mount(host, root, initial=init) {
    Ok(c) => c
    Err(_) => fail("MenuController::mount failed")
  }
  assert_eq(ctrl.model().background_inert, false)
  // Open Pause modal -> emits ClearHeldGameplayInput, SetBackgroundInert(true), ApplyFocus
  ctrl.dispatch(
    OpenModal(
      kind=Pause,
      opener_ref=Some("sc-btn-pause"),
      fallback_ref=Some(DEFAULT_FALLBACK_FOCUS_ID),
    ),
  )
  let pause_effs = ctrl.drain_effects()
  assert_eq(pause_effs.length(), 3)
  assert_eq(pause_effs[0], ClearHeldGameplayInput)
  assert_eq(pause_effs[1], SetBackgroundInert(true))
  assert_eq(pause_effs[2], ApplyFocus(FocusElement("sc-pause-resume")))
  assert_eq(ctrl.model().background_inert, true)
  // Verify WAI-ARIA dialog attributes and inert background shell in live DOM
  let html_pause = host.render_html(root)
  assert_true(html_pause.contains("role=\"dialog\""))
  assert_true(html_pause.contains("aria-modal=\"true\""))
  assert_true(html_pause.contains("aria-labelledby=\"sc-dialog-pause-title\""))
  assert_true(html_pause.contains("data-background-inert=\"true\""))
  assert_true(html_pause.contains("inert=\"\""))
  // Stack Settings on top of Pause -> emits ClearHeldGameplayInput again, stays inert
  ctrl.dispatch(
    OpenModal(
      kind=Settings,
      opener_ref=Some("sc-pause-settings"),
      fallback_ref=Some("sc-pause-resume"),
    ),
  )
  let settings_effs = ctrl.drain_effects()
  assert_eq(settings_effs[0], ClearHeldGameplayInput)
  assert_eq(settings_effs[1], ApplyFocus(FocusElement("sc-settings-sensitivity")))
  assert_eq(ctrl.model().modal_stack.length(), 2)
  assert_true(
    host.render_html(root).contains("aria-labelledby=\"sc-dialog-settings-title\""),
  )
  // Repeated Escape must NOT close anything
  ctrl.dispatch(
    ModalKeyDown(mk_key("Escape", repeat=true), active_element_id=None),
  )
  assert_eq(ctrl.model().modal_stack.length(), 2)
  // Single Escape closes ONLY the top dialog (Settings), leaving Pause open & inert!
  ctrl.dispatch(ModalKeyDown(mk_key("Escape"), active_element_id=None))
  assert_eq(ctrl.model().modal_stack.length(), 1)
  assert_eq(ctrl.model().is_modal_open(Pause), true)
  assert_eq(ctrl.model().is_modal_open(Settings), false)
  assert_eq(ctrl.model().background_inert, true)
  // Non-dismissible ConfirmDiscard dialog refuses Escape and preserves Pause underneath
  ctrl.dispatch(RequestQuitClicked(has_unsaved_edits=true))
  assert_eq(ctrl.model().modal_stack.length(), 2)
  ctrl.dispatch(ModalKeyDown(mk_key("Escape"), active_element_id=None))
  assert_eq(ctrl.model().modal_stack.length(), 2)
  // Explicit ConfirmDiscardQuit closes ConfirmDiscard, then Escape closes Pause -> inert=false + ResumeGameplay
  ctrl.dispatch(ConfirmDiscardQuit)
  assert_eq(ctrl.model().modal_stack.length(), 1)
  let _ = ctrl.drain_effects()
  ctrl.dispatch(ModalKeyDown(mk_key("Escape"), active_element_id=None))
  assert_eq(ctrl.model().modal_stack.length(), 0)
  assert_eq(ctrl.model().background_inert, false)
  let close_effs = ctrl.drain_effects()
  assert_true(close_effs.contains(SetBackgroundInert(false)))
  assert_true(close_effs.contains(ResumeGameplay))
  // WorldSlots dialog also has labeled ARIA dialog attrs
  ctrl.dispatch(
    OpenModal(
      kind=WorldSlots,
      opener_ref=Some("sc-btn-worlds"),
      fallback_ref=Some(DEFAULT_FALLBACK_FOCUS_ID),
    ),
  )
  assert_true(
    host.render_html(root).contains("aria-labelledby=\"sc-dialog-worlds-title\""),
  )
  ctrl.unmount()
}

///|
test "SCJ-012: FocusTrap Tab/Shift+Tab cyclic wrap and focus restoration fallback when deleted world row disappears" {
  let init = MenuModel::new(world_slots=sample_worlds(), active_world_id="w1")
  let h = mount_harness(init)
  // Open Pause via clicking its opener button so focus is captured cleanly
  let pause_btn = match h.query_by_id("sc-btn-pause") {
    Some(n) => n
    None => fail("missing sc-btn-pause")
  }
  assert_true(h.click(pause_btn) is Ok(_))
  assert_eq(h.focused_id(), Some("sc-pause-resume"))
  // Shift+Tab from first control wraps to last control ("sc-dialog-pause-close")
  assert_true(
    h.dispatch_and_settle(
      ModalKeyDown(
        mk_key("Tab", shift=true),
        active_element_id=h.focused_id(),
      ),
    )
    is Ok(_),
  )
  assert_eq(h.focused_id(), Some("sc-dialog-pause-close"))
  // Tab from last control wraps back to first ("sc-pause-resume")
  assert_true(
    h.dispatch_and_settle(
      ModalKeyDown(mk_key("Tab"), active_element_id=h.focused_id()),
    )
    is Ok(_),
  )
  assert_eq(h.focused_id(), Some("sc-pause-resume"))
  // Escape closes Pause and restores real TestHost focus to opener "sc-btn-pause"
  assert_true(
    h.dispatch_and_settle(ModalKeyDown(mk_key("Escape"), active_element_id=None))
    is Ok(_),
  )
  assert_eq(h.focused_id(), Some("sc-btn-pause"))
  // Now test deleted world row disappearing while ConfirmDeleteWorld opener points to it!
  let worlds_btn = match h.query_by_id("sc-btn-worlds") {
    Some(n) => n
    None => fail("missing sc-btn-worlds")
  }
  assert_true(h.click(worlds_btn) is Ok(_))
  // Open World Action Menu on w2 -> Delete -> ConfirmDeleteWorld("w2") whose opener is w2's trigger
  assert_true(
    h.dispatch_and_settle(
      OpenWorldMenu(world_id="w2", trigger_id=world_menu_trigger_id("w2")),
    )
    is Ok(_),
  )
  assert_true(
    h.dispatch_and_settle(
      ActivateWorldMenuItem(world_id="w2", action=DeleteWorld),
    )
    is Ok(_),
  )
  assert_eq(h.focused_id(), Some("sc-delete-confirm-w2"))
  // Confirm deletion and complete async delete -> w2 disappears, focus deterministically restores to surviving neighbor w3!
  assert_true(
    h.dispatch_and_settle(
      ActivateWorldMenuItem(world_id="w2", action=DeleteWorld),
    )
    is Ok(_),
  )
  let del_req = match h.model().inflight_delete_request_id {
    Some(id) => id
    None => fail("expected inflight delete request")
  }
  assert_true(
    h.dispatch_and_settle(
      AsyncStorageCompleted(
        request_id=del_req,
        world_id="w2",
        outcome=DeleteSucceeded,
      ),
    )
    is Ok(_),
  )
  assert_eq(h.model().world_slots.length(), 2)
  assert_eq(h.focused_id(), Some(world_menu_trigger_id("w3")))
  // Delete remaining rows directly via WorldRowDeleted -> falls back to w1, then to close button
  assert_true(h.dispatch_and_settle(WorldRowDeleted(world_id="w3")) is Ok(_))
  assert_eq(h.focused_id(), Some(world_menu_trigger_id("w1")))
  assert_true(h.dispatch_and_settle(WorldRowDeleted(world_id="w1")) is Ok(_))
  assert_eq(h.focused_id(), Some(WorldSlots.close_btn_id()))
  assert_eq(h.runtime().command_errors().length(), 0)
}

///|
test "SCJ-013: Recipe Journal Tabs manual activation, ARIA links, Arrow/Home/End keys, and Survival/Furnace recipe preservation" {
  let inv = @survival.Inventory::new_survival_starter()
  ignore(inv.add_item(@survival.Wood, 4))
  ignore(inv.add_item(@survival.Planks, 8))
  ignore(inv.add_item(@survival.Stick, 4))
  ignore(inv.add_item(@survival.Cobblestone, 8))
  let furn = @survival.Furnace::new()
  furn.alloy_primed = true
  let snap = build_recipe_snapshot(inv, furn)
  // Verify authoritative recipe coverage across all 4 sections
  assert_true(snap.inventory_recipes.length() >= 8)
  assert_true(snap.table_recipes.length() >= 24)
  assert_eq(snap.furnace_guide.primed, true)
  assert_eq(snap.furnace_guide.next_input_name, "Tears Shard")
  assert_eq(snap.furnace_guide.expected_output_name, "Silverfire Ingot")
  assert_true(snap.survival_entries.length() >= 10)
  // Verify recipe_section_for_screen helper maps ActiveScreen cleanly
  assert_eq(recipe_section_for_screen(@ui_vm.Inventory), InventorySection)
  assert_eq(recipe_section_for_screen(@ui_vm.Crafting), CraftingTableSection)
  assert_eq(recipe_section_for_screen(@ui_vm.Furnace), FurnaceSection)
  let init = MenuModel::new(recipe_snapshot=snap)
  let h = mount_harness(init)
  assert_true(
    h.dispatch_and_settle(
      OpenModal(
        kind=RecipeJournal,
        opener_ref=Some("sc-btn-recipes"),
        fallback_ref=Some(DEFAULT_FALLBACK_FOCUS_ID),
      ),
    )
    is Ok(_),
  )
  // Verify linked tab / tabpanel ARIA attributes in DOM
  let html0 = h.render_html()
  assert_true(html0.contains("role=\"tablist\""))
  assert_true(html0.contains("role=\"tab\""))
  assert_true(html0.contains("aria-controls=\"sc-recipe-panel-inventory\""))
  assert_true(html0.contains("aria-labelledby=\"sc-recipe-tab-inventory\""))
  assert_eq(h.model().selected_recipe_section(), InventorySection)
  assert_eq(h.model().focused_recipe_section(), InventorySection)
  // ArrowRight moves focus to CraftingTable WITHOUT selecting it (Manual activation!)
  assert_true(
    h.dispatch_and_settle(RecipeTabsKeyDown(mk_key("ArrowRight"))) is Ok(_),
  )
  assert_eq(h.model().focused_recipe_section(), CraftingTableSection)
  assert_eq(h.model().selected_recipe_section(), InventorySection)
  assert_eq(h.focused_id(), Some(CraftingTableSection.tab_id()))
  // Enter activates CraftingTable
  assert_true(
    h.dispatch_and_settle(RecipeTabsKeyDown(mk_key("Enter"))) is Ok(_),
  )
  assert_eq(h.model().selected_recipe_section(), CraftingTableSection)
  // End moves focus to SurvivalGuide, ArrowLeft moves focus to Furnace, Space activates Furnace!
  assert_true(h.dispatch_and_settle(RecipeTabsKeyDown(mk_key("End"))) is Ok(_))
  assert_eq(h.model().focused_recipe_section(), SurvivalGuideSection)
  assert_eq(h.model().selected_recipe_section(), CraftingTableSection)
  assert_true(
    h.dispatch_and_settle(RecipeTabsKeyDown(mk_key("ArrowLeft"))) is Ok(_),
  )
  assert_eq(h.model().focused_recipe_section(), FurnaceSection)
  assert_true(
    h.dispatch_and_settle(RecipeTabsKeyDown(mk_key(" ", code="Space"))) is Ok(_),
  )
  assert_eq(h.model().selected_recipe_section(), FurnaceSection)
  let html_furn = h.render_html()
  assert_true(html_furn.contains("Tears Shard"))
  assert_true(html_furn.contains("Silverfire Ingot"))
  // Home jumps focus back to Inventory tab
  assert_true(h.dispatch_and_settle(RecipeTabsKeyDown(mk_key("Home"))) is Ok(_))
  assert_eq(h.focused_id(), Some(InventorySection.tab_id()))
  assert_eq(h.model().selected_recipe_section(), FurnaceSection)
}

///|
test "SCJ-014: World Action Menu keyboard navigation, disabled skipping, single-shot Enter/Space, Escape restore & Rename" {
  let init = MenuModel::new(world_slots=sample_worlds(), active_world_id="w1")
  let h = mount_harness(init)
  assert_true(
    h.dispatch_and_settle(
      OpenModal(
        kind=WorldSlots,
        opener_ref=Some("sc-btn-worlds"),
        fallback_ref=Some(DEFAULT_FALLBACK_FOCUS_ID),
      ),
    )
    is Ok(_),
  )
  // Open menu for active world w1 via trigger click
  let trig1 = match h.query_by_id(world_menu_trigger_id("w1")) {
    Some(n) => n
    None => fail("missing trigger for w1")
  }
  assert_true(h.click(trig1) is Ok(_))
  assert_eq(h.focused_id(), Some(world_menu_id("w1")))
  let html_menu = h.render_html()
  assert_true(html_menu.contains("role=\"menu\""))
  assert_true(html_menu.contains("role=\"menuitem\""))
  assert_true(html_menu.contains("aria-expanded=\"true\""))
  assert_true(html_menu.contains("Export In-Memory Backup"))
  // ArrowDown -> Export; Space activates Export ONCE, closes menu, restores focus to trigger
  assert_true(
    h.dispatch_and_settle(
      WorldMenuKeyDown(mk_key("ArrowDown"), now_ms=100.0),
    )
    is Ok(_),
  )
  assert_true(
    h.dispatch_and_settle(
      WorldMenuKeyDown(mk_key(" ", code="Space"), now_ms=120.0),
    )
    is Ok(_),
  )
  assert_eq(h.model().open_world_menu, None)
  assert_eq(h.focused_id(), Some(world_menu_trigger_id("w1")))
  assert_true(h.model().inflight_export_request_id is Some(_))
  let export_eff_count = h.model().last_effects.filter(fn(e) {
    match e {
      RequestExportWorld(world_id="w1", in_memory=true, ..) => true
      _ => false
    }
  }).length()
  assert_eq(export_eff_count, 1)
  // Single-shot guard: a stale second activation on closed menu emits ZERO effects
  assert_true(
    h.dispatch_and_settle(
      ActivateWorldMenuItem(world_id="w1", action=ExportWorld),
    )
    is Ok(_),
  )
  assert_eq(h.model().last_effects.length(), 0)
  // Test Escape dismissal restores focus to trigger AND keeps WorldSlots open!
  assert_true(
    h.dispatch_and_settle(
      OpenWorldMenu(world_id="w3", trigger_id=world_menu_trigger_id("w3")),
    )
    is Ok(_),
  )
  // On w3, Delete is disabled -> End selects Rename (index 2), skipping disabled Delete (index 3)!
  assert_true(
    h.dispatch_and_settle(WorldMenuKeyDown(mk_key("End"), now_ms=200.0))
    is Ok(_),
  )
  match h.model().open_world_menu {
    Some(wm) => assert_eq(wm.menu.active_index, 2)
    None => fail("menu should still be open")
  }
  assert_true(
    h.dispatch_and_settle(WorldMenuKeyDown(mk_key("Escape"), now_ms=220.0))
    is Ok(_),
  )
  assert_eq(h.model().open_world_menu, None)
  assert_eq(h.model().is_modal_open(WorldSlots), true)
  assert_eq(h.focused_id(), Some(world_menu_trigger_id("w3")))
  // Test Rename flow via Menu activation -> input focus -> submit -> focus restored to trigger
  assert_true(
    h.dispatch_and_settle(
      OpenWorldMenu(world_id="w1", trigger_id=world_menu_trigger_id("w1")),
    )
    is Ok(_),
  )
  assert_true(
    h.dispatch_and_settle(
      ActivateWorldMenuItem(world_id="w1", action=RenameWorld),
    )
    is Ok(_),
  )
  assert_eq(h.focused_id(), Some("sc-rename-input-w1"))
  assert_true(
    h.dispatch_and_settle(UpdateRenameDraft("Astral Sanctuary")) is Ok(_),
  )
  assert_true(h.dispatch_and_settle(SubmitRenameWorld) is Ok(_))
  assert_eq(h.focused_id(), Some(world_menu_trigger_id("w1")))
  assert_true(h.model().inflight_rename_request_id is Some(_))
}

///|
test "SCJ-015: Toast queue polite status vs assertive alert, single announcement, zero focus steal, independent of audio captions" {
  let init = MenuModel::new(world_slots=sample_worlds(), active_world_id="w1")
  let h = mount_harness(init)
  assert_true(
    h.dispatch_and_settle(
      OpenModal(
        kind=Pause,
        opener_ref=Some("sc-btn-pause"),
        fallback_ref=Some(DEFAULT_FALLBACK_FOCUS_ID),
      ),
    )
    is Ok(_),
  )
  assert_eq(h.focused_id(), Some("sc-pause-resume"))
  // Routine save notice -> polite status, announced once, does NOT steal focus!
  assert_true(
    h.dispatch_and_settle(
      EnqueueToast(
        message="World saved to IndexedDB.",
        level=ToastSuccess,
        duration_ms=3000,
        dedupe_key=Some("save-ok"),
      ),
    )
    is Ok(_),
  )
  assert_eq(h.focused_id(), Some("sc-pause-resume"))
  assert_eq(h.model().last_effects.length(), 1)
  // Duplicate dedupe_key with identical message is NOT re-announced
  assert_true(
    h.dispatch_and_settle(
      EnqueueToast(
        message="World saved to IndexedDB.",
        level=ToastSuccess,
        duration_ms=3000,
        dedupe_key=Some("save-ok"),
      ),
    )
    is Ok(_),
  )
  assert_eq(h.model().toasts.length(), 1)
  assert_eq(h.model().last_effects.length(), 0)
  // Quota/save error -> assertive role="alert"
  assert_true(
    h.dispatch_and_settle(
      EnqueueToast(
        message="Quota exceeded while saving w1.",
        level=ToastError,
        duration_ms=0,
        dedupe_key=Some("quota-err"),
      ),
    )
    is Ok(_),
  )
  assert_eq(h.focused_id(), Some("sc-pause-resume"))
  let html = h.render_html()
  assert_true(html.contains("role=\"status\""))
  assert_true(html.contains("aria-live=\"polite\""))
  assert_true(html.contains("role=\"alert\""))
  assert_true(html.contains("aria-live=\"assertive\""))
  assert_true(html.contains("data-region=\"toast-queue\""))
  // Directional audio captions live on MockAudioPort completely independently from toasts
  ignore(h.audio().emit("stalker", "Stalker hiss to your left", @jweb.Left, 0.9))
  assert_eq(h.audio().captions().length(), 1)
  assert_eq(h.model().toasts.length(), 2)
  // Pause toast 1 -> tick 3000ms does NOT expire paused toast -> resume -> tick expires ONLY polite toast, keeping sticky error
  let tid1 = h.model().toasts[0].id
  assert_true(h.dispatch_and_settle(PauseToast(tid1)) is Ok(_))
  assert_true(h.dispatch_and_settle(TickToasts(3000)) is Ok(_))
  assert_eq(h.model().toasts.length(), 2)
  assert_true(h.dispatch_and_settle(ResumeToast(tid1)) is Ok(_))
  assert_true(h.dispatch_and_settle(TickToasts(3000)) is Ok(_))
  assert_eq(h.model().toasts.length(), 1)
  assert_eq(h.model().toasts[0].level, ToastError)
}

///|
test "SCJ-016: Scoped key routing across gameplay, modals, menu, tabs, settings inputs, inventory fallback & held-key release" {
  let base = MenuModel::new(world_slots=sample_worlds(), active_world_id="w1")
  // 1. Gameplay scope: movement/mining/placement/look/hotbar pass through; Escape opens Pause
  assert_eq(route_menu_key(base, mk_key("w", code="KeyW")), PassToGameplay)
  assert_eq(route_menu_key(base, mk_key("x", code="KeyX")), PassToGameplay)
  assert_eq(route_menu_key(base, mk_key("p", code="KeyP")), PassToGameplay)
  assert_eq(route_menu_key(base, mk_key("e", code="KeyE")), PassToGameplay)
  assert_eq(route_menu_key(base, mk_key("1", code="Digit1")), PassToGameplay)
  match route_menu_key(base, mk_key("Escape")) {
    ConsumeInScope(scope=GameplayScope, msg=Some(OpenModal(kind=Pause, ..)), prevent_default=true) =>
      ()
    _ => fail("Escape in gameplay must open Pause")
  }
  // Key repeat on Escape in gameplay is consumed as no-op
  match route_menu_key(base, mk_key("Escape", repeat=true)) {
    ConsumeInScope(scope=GameplayScope, msg=None, prevent_default=true) => ()
    _ => fail("repeat Escape must not re-open modal")
  }
  // 2. Held gameplay keys cleared on modal open and stay suppressed until keyup + fresh keydown
  let held0 = HeldGameplayKeys::new()
  let (held1, started_w) = held0.on_key_down("KeyW", false)
  let (held2, started_x) = held1.on_key_down("KeyX", false)
  assert_eq(started_w, true)
  assert_eq(started_x, true)
  assert_eq(held2.is_held("KeyX"), true)
  let cleared = held2.clear_on_modal_open()
  assert_eq(cleared.is_held("KeyW"), false)
  assert_eq(cleared.is_held("KeyX"), false)
  // Repeat or held press before release stays suppressed
  let (still_sup, re_x) = cleared.on_key_down("KeyX", false)
  assert_eq(re_x, false)
  let after_up = still_sup.on_key_up("KeyX")
  let (fresh_held, fresh_ok) = after_up.on_key_down("KeyX", false)
  assert_eq(fresh_ok, true)
  assert_eq(fresh_held.is_held("KeyX"), true)
  // 3. Modal open consumes gameplay keys inside ModalDialogScope
  let (in_pause, _) = update_menu_pure(
    base,
    OpenModal(kind=Pause, opener_ref=None, fallback_ref=None),
  )
  match route_menu_key(in_pause, mk_key("w", code="KeyW")) {
    ConsumeInScope(scope=ModalDialogScope(Pause), msg=None, ..) => ()
    _ => fail("KeyW must not pass to gameplay while Pause is open")
  }
  // 4. Settings input scope keeps typing inside SettingsInputScope without leaking to gameplay
  let (in_settings, _) = update_menu_pure(
    base,
    OpenModal(kind=Settings, opener_ref=None, fallback_ref=None),
  )
  let (in_settings_inp, _) = update_menu_pure(
    in_settings,
    SettingsFocusChanged(input_id=Some("sc-settings-fov")),
  )
  match
    route_menu_key(
      in_settings_inp,
      mk_key("w", code="KeyW"),
      is_text_input=true,
    ) {
    ConsumeInScope(
      scope=SettingsInputScope("sc-settings-fov"),
      msg=None,
      prevent_default=false,
    ) => ()
    _ => fail("typing inside settings input must stay in SettingsInputScope")
  }
  // 5. Recipe Journal tab focus routes ArrowRight/Enter to RecipeTabsScope
  let (in_recipes, _) = update_menu_pure(
    base,
    OpenModal(kind=RecipeJournal, opener_ref=None, fallback_ref=None),
  )
  match
    route_menu_key(
      in_recipes,
      mk_key("ArrowRight"),
      active_element_id=Some(InventorySection.tab_id()),
    ) {
    ConsumeInScope(
      scope=RecipeTabsScope,
      msg=Some(RecipeTabsKeyDown(_)),
      prevent_default=true,
    ) => ()
    _ => fail("ArrowRight on Recipe tab must route to RecipeTabsScope")
  }
  // 6. Inventory overlay focus fallback when active element is None or gl-canvas
  let (in_inv, _) = update_menu_pure(
    base,
    InventoryOverlayStateChanged(open=true, focused_slot_id=None),
  )
  assert_eq(
    resolve_inventory_focus_fallback(in_inv, Some("gl-canvas")),
    INVENTORY_SLOT_FALLBACK_ID,
  )
  match
    route_menu_key(
      in_inv,
      mk_key("Enter"),
      active_element_id=Some("gl-canvas"),
    ) {
    ConsumeInScope(
      scope=InventorySlotScope,
      msg=Some(SetActiveFocus(Some(id))),
      prevent_default=true,
    ) => assert_eq(id, INVENTORY_SLOT_FALLBACK_ID)
    _ => fail("Enter in inventory must restore slot focus fallback")
  }
  match route_menu_key(in_inv, mk_key("x", code="KeyX")) {
    ConsumeInScope(scope=InventorySlotScope, msg=None, prevent_default=true) =>
      ()
    _ => fail("KeyX must not leak to gameplay while inventory is open")
  }
}

///|
test "SCJ-017: Markup-shaped player strings render as inert text with zero innerHTML, zero inline style, and keyed diff stability" {
  let xss_name = "<img src=x onerror=alert(1)>"
  let xss_toast = "<script>alert('xss')</script>\" onmouseover=\"alert(1)"
  let rows = [
    WorldSlotRow::new("w1", xss_name, seed="42", is_active=true),
    WorldSlotRow::new("w2", "Safe Sanctuary", seed="99"),
  ]
  let quota = StorageQuotaView::from_estimate(
    2097152L,
    67108864L,
    persistence=PersistenceGranted,
    warning_message=Some("<svg onload=alert(1)>"),
  )
  let init = MenuModel::new(
    world_slots=rows,
    active_world_id="w1",
    storage_quota=quota,
  )
  let h = mount_harness(init)
  assert_true(
    h.dispatch_and_settle(
      OpenModal(
        kind=WorldSlots,
        opener_ref=Some("sc-btn-worlds"),
        fallback_ref=Some(DEFAULT_FALLBACK_FOCUS_ID),
      ),
    )
    is Ok(_),
  )
  assert_true(
    h.dispatch_and_settle(
      EnqueueToast(
        message=xss_toast,
        level=ToastError,
        duration_ms=0,
        dedupe_key=None,
      ),
    )
    is Ok(_),
  )
  // Pass full Jenevelle safe-HTML validator over the entire root VNode!
  let safe_html = match @jweb.render_vnode_to_html(view_menu_root(h.model())) {
    Ok(s) => s
    Err(_) => fail("view_menu_root must pass Jenevelle SafetyError validator")
  }
  assert_true(safe_html.contains("&lt;img src=x onerror=alert(1)&gt;"))
  assert_true(safe_html.contains("&lt;script&gt;alert('xss')&lt;/script&gt;"))
  assert_true(safe_html.contains("&lt;svg onload=alert(1)&gt;"))
  assert_eq(safe_html.contains("<img"), false)
  assert_eq(safe_html.contains("<script"), false)
  assert_eq(safe_html.contains("<svg"), false)
  assert_eq(safe_html.contains("style=\""), false)
  // Keyed reconciliation keeps surviving row w2 when w1 is removed and w3 is inserted
  let next_rows = [
    WorldSlotRow::new("w2", "Safe Sanctuary", seed="99"),
    WorldSlotRow::new("w3", "New Frontier", seed="101"),
  ]
  assert_true(
    h.dispatch_and_settle(
      SyncWorldSlots(slots=next_rows, active_world_id="w2"),
    )
    is Ok(_),
  )
  let rendered_live = h.render_html()
  assert_true(rendered_live.contains("Safe Sanctuary"))
  assert_true(rendered_live.contains("New Frontier"))
  assert_eq(rendered_live.contains("onerror=alert"), false)
}

///|
test "SCJ-018: Scoped TEA Runtime unmount and double remount leave zero duplicate listeners or stale DOM handles" {
  let host = @jweb.TestHost::new()
  let root = match @jweb.Host::create_element(host, "div") {
    Ok(n) => n
    Err(_) => fail("create root failed")
  }
  let init = MenuModel::new(world_slots=sample_worlds(), active_world_id="w1")
  // Mount 1 -> interact -> unmount
  let count1 = Ref(0)
  let c1 = match
    MenuController::mount(
      host,
      root,
      initial=init,
      on_effect=fn(e) {
        if e == ClearHeldGameplayInput {
          count1.val += 1
        }
      },
    ) {
    Ok(c) => c
    Err(_) => fail("mount 1 failed")
  }
  c1.dispatch(
    OpenModal(kind=Pause, opener_ref=Some("sc-btn-pause"), fallback_ref=None),
  )
  assert_eq(count1.val, 1)
  assert_eq(c1.model().transition_count, 1)
  c1.unmount()
  assert_eq(c1.is_mounted(), false)
  assert_eq(c1.runtime().modals().is_active(), false)
  // Dispatch after unmount must be a clean no-op
  c1.dispatch(
    OpenModal(kind=Settings, opener_ref=None, fallback_ref=None),
  )
  assert_eq(count1.val, 1)
  // Mount 2 (remount #1) -> unmount
  let c2 = match MenuController::mount(host, root, initial=init) {
    Ok(c) => c
    Err(_) => fail("mount 2 failed")
  }
  c2.dispatch(
    OpenModal(kind=WorldSlots, opener_ref=Some("sc-btn-worlds"), fallback_ref=None),
  )
  assert_eq(c2.model().is_modal_open(WorldSlots), true)
  c2.unmount()
  // Mount 3 (remount #2) -> click sc-btn-pause ONCE via TestHost -> verify EXACTLY 1 transition and 1 effect!
  let count3 = Ref(0)
  let c3 = match
    MenuController::mount(
      host,
      root,
      initial=init,
      on_effect=fn(e) {
        if e == ClearHeldGameplayInput {
          count3.val += 1
        }
      },
    ) {
    Ok(c) => c
    Err(_) => fail("mount 3 failed")
  }
  let pause_node = match c3.runtime().ref_node("sc-btn-pause") {
    Some(n) => n
    None => fail("sc-btn-pause ref missing after remount")
  }
  let ev = @jweb.Pointer({
    client_x: 0.0,
    client_y: 0.0,
    button: 0,
    buttons: 1,
    pointer_id: 1,
  })
  assert_true(host.dispatch_event(pause_node, "click", ev) is Ok(_))
  assert_eq(count1.val, 1)
  assert_eq(count3.val, 1)
  assert_eq(c3.model().transition_count, 1)
  assert_eq(c3.runtime().command_errors().length(), 0)
  c3.unmount()
}

///|
fn run_scj019_mock_idb_session(
  init : MenuModel,
) -> (@jweb.TestHarness[MenuModel, MenuMsg], Array[MenuEffect]) {
  let schema : @idb.IdbSchema = {
    db_name: "scj019-replay-db",
    version: 1,
    stores: [{ name: "worlds", key_path: None, indexes: [] }],
    migrations: [],
  }
  let port = @idb.MockIndexedDbPort::new(client_id="tab-replay-a")
  let opened : Ref[Bool] = { val: false }
  let _ = @idb.IndexedDbPort::open(
    port,
    schema,
    fn(_) { () },
    fn(res) {
      if res is Ok(_) {
        opened.val = true
      }
    },
  )
  if !opened.val {
    abort("MockIndexedDbPort open failed")
  }
  // Seed initial committed world revisions: w1=rev 3, w2=rev 5
  let seeded : Ref[Bool] = { val: false }
  let _ = @idb.IndexedDbPort::run_tx(
    port,
    @idb.TxPlan::new(["worlds"], @idb.ReadWrite, [
      @idb.Put(
        store="worlds",
        key=@idb.StringKey("w1"),
        value=@idb.JsonVal(Json::number(3.0)),
      ),
      @idb.Put(
        store="worlds",
        key=@idb.StringKey("w2"),
        value=@idb.JsonVal(Json::number(5.0)),
      ),
    ]),
    fn(res) {
      if res is Ok(_) {
        seeded.val = true
      }
    },
  )
  if !seeded.val {
    abort("MockIndexedDbPort seed failed")
  }
  let other_tab = port.fork_client("tab-replay-b")
  let _ = @idb.IndexedDbPort::open(other_tab, schema, fn(_) { () }, fn(_) { () })

  let h = mount_harness(init, log_capacity=64)
  let all_effects : Array[MenuEffect] = []
  let dispatch_and_collect = fn(msg : MenuMsg) -> Array[MenuEffect] {
    match h.dispatch_and_settle(msg) {
      Ok(_) => {
        let effs = h.model().last_effects.copy()
        for e in effs {
          all_effects.push(e)
        }
        effs
      }
      Err(_) => abort("dispatch_and_settle failed")
    }
  }

  // Helper: execute an in-tx ThenStep CAS save on MockIndexedDbPort
  let run_idb_cas_save = fn(
    world_id : String,
    expected_rev : Int32,
    on_done : (AsyncStorageOutcome) -> Unit,
  ) {
    let actual_ref : Ref[Int32] = { val: 0 }
    let conflict_ref : Ref[Bool] = { val: false }
    let cas_step = @idb.ThenStep(
      first=@idb.Get(store="worlds", key=@idb.StringKey(world_id)),
      next=fn(res) {
        let cur_rev = match res {
          @idb.ValueResult(Some(@idb.JsonVal(Number(v, ..)))) => v.to_int()
          _ => 0
        }
        actual_ref.val = cur_rev
        if cur_rev != expected_rev {
          conflict_ref.val = true
          return Err(@idb.TxAborted("world_revision_conflict"))
        }
        Ok([
          @idb.Put(
            store="worlds",
            key=@idb.StringKey(world_id),
            value=@idb.JsonVal(Json::number((cur_rev + 1).to_double())),
          ),
        ])
      },
    )
    let _ = @idb.IndexedDbPort::run_tx(
      port,
      @idb.TxPlan::new(["worlds"], @idb.ReadWrite, [cas_step]),
      fn(tx_res) {
        match tx_res {
          Ok(_) => on_done(SaveSucceeded(rev=expected_rev + 1))
          Err(_) =>
            if conflict_ref.val {
              on_done(
                SaveConflict(
                  expected_rev~,
                  actual_rev=actual_ref.val,
                ),
              )
            } else {
              on_done(SaveFailed(detail="idb_tx_aborted"))
            }
        }
      },
    )
  }

  // Step 1: Open WorldSlots modal
  ignore(
    dispatch_and_collect(
      OpenModal(
        kind=WorldSlots,
        opener_ref=Some("sc-btn-worlds"),
        fallback_ref=Some(DEFAULT_FALLBACK_FOCUS_ID),
      ),
    ),
  )

  // Step 2: Start Save #1 (req_id=1) -> runs on MockIndexedDbPort and schedules its
  // async completion callback on the controlled MockClock (+50ms), simulating an in-flight write.
  let effs_s1 = dispatch_and_collect(BeginSaveWorld(world_id="w1"))
  let req1_id : Ref[Int32] = { val: 0 }
  for e in effs_s1 {
    match e {
      RequestSaveWorld(world_id~, request_id~) => {
        req1_id.val = request_id
        run_idb_cas_save(world_id, 3, fn(outcome) {
          // Delay completion delivery by 50ms on MockClock so Save #2 supersedes it!
          ignore(
            @jweb.ClockPort::set_timeout(h.clock(), 50, fn() {
              ignore(
                dispatch_and_collect(
                  AsyncStorageCompleted(
                    request_id~,
                    world_id~,
                    outcome~,
                  ),
                ),
              )
            }),
          )
        })
      }
      _ => ()
    }
  }

  // Another tab advances w1 from rev 4 -> rev 5 in shared MockIndexedDbPort!
  let _ = @idb.IndexedDbPort::run_tx(
    other_tab,
    @idb.TxPlan::new(["worlds"], @idb.ReadWrite, [
      @idb.Put(
        store="worlds",
        key=@idb.StringKey("w1"),
        value=@idb.JsonVal(Json::number(5.0)),
      ),
    ]),
    fn(_) { () },
  )

  // Step 3: Start Save #2 (req_id=2) superseding Save #1 -> REAL MockIndexedDbPort ThenStep CAS
  // fails against rev 5 (expected rev 3) and fires SaveConflict callback DURING the replay!
  let effs_s2 = dispatch_and_collect(BeginSaveWorld(world_id="w1"))
  for e in effs_s2 {
    match e {
      RequestSaveWorld(world_id~, request_id~) =>
        run_idb_cas_save(world_id, 3, fn(outcome) {
          ignore(
            dispatch_and_collect(
              AsyncStorageCompleted(request_id~, world_id~, outcome~),
            ),
          )
        })
      _ => ()
    }
  }

  // Step 4: Advance controlled MockClock by 50ms -> Save #1's late callback fires from MockIndexedDbPort
  // and MUST be rejected as stale without clobbering Save #2's conflict state!
  ignore(h.clock().advance_by(50.0))

  // Step 5: Open Delete confirmation for w2, confirm -> execute REAL MockIndexedDbPort Delete tx
  // whose callback completes deletion and deterministically restores focus to w3!
  ignore(
    dispatch_and_collect(
      OpenWorldMenu(world_id="w2", trigger_id=world_menu_trigger_id("w2")),
    ),
  )
  ignore(
    dispatch_and_collect(
      ActivateWorldMenuItem(world_id="w2", action=DeleteWorld),
    ),
  )
  let effs_del = dispatch_and_collect(
    ActivateWorldMenuItem(world_id="w2", action=DeleteWorld),
  )
  for e in effs_del {
    match e {
      RequestDeleteWorld(world_id~, request_id~) => {
        let _ = @idb.IndexedDbPort::run_tx(
          port,
          @idb.TxPlan::new(["worlds"], @idb.ReadWrite, [
            @idb.Delete(store="worlds", key=@idb.StringKey(world_id)),
          ]),
          fn(res) {
            let out = if res is Ok(_) {
              DeleteSucceeded
            } else {
              DeleteFailed(detail="delete_failed")
            }
            ignore(
              dispatch_and_collect(
                AsyncStorageCompleted(request_id~, world_id~, outcome=out),
              ),
            )
          },
        )
      }
      _ => ()
    }
  }

  // Step 6: Advance controlled MockClock by 4000ms and tick timed toasts cleanly
  ignore(
    @jweb.ClockPort::set_timeout(h.clock(), 4000, fn() {
      ignore(dispatch_and_collect(TickToasts(4000)))
    }),
  )
  ignore(h.clock().advance_by(4000.0))
  (h, all_effects)
}

///|
test "SCJ-019: ReplayLog & TestHarness deterministic replay driven by live MockIndexedDbPort CAS conflict, late completion & focus restoration" {
  let init = MenuModel::new(world_slots=sample_worlds(), active_world_id="w1")
  let (h1, live_effs1) = run_scj019_mock_idb_session(init)
  let (h2_live, live_effs2) = run_scj019_mock_idb_session(init)

  // Verify the live MockIndexedDbPort callbacks actually exercised conflict + stale late completion + delete focus restoration!
  assert_eq(h1.model().stale_completions_ignored, 1)
  match h1.model().save_conflict {
    Some(c) => {
      assert_eq(c.world_id, "w1")
      assert_eq(c.expected_rev, 3)
      assert_eq(c.actual_rev, 5)
    }
    None => fail("Expected live MockIndexedDbPort ThenStep CAS SaveConflict")
  }
  assert_eq(h1.model().world_slots.length(), 2)
  assert_eq(h1.focused_id(), Some(world_menu_trigger_id("w3")))

  // Two independent live MockIndexedDbPort runs MUST produce identical model, focus, DOM HTML & command order!
  assert_eq(h1.model(), h2_live.model())
  assert_eq(h1.focused_id(), h2_live.focused_id())
  assert_eq(h1.render_html(), h2_live.render_html())
  assert_eq(live_effs1, live_effs2)

  // Replay recorded ReplayLog sequence into a fresh TestHarness h3 and verify exact parity!
  let recorded = h1.replay_log().retained_messages()
  assert_true(recorded.length() >= 9)
  let h3 = mount_harness(init, log_capacity=64)
  for msg in recorded {
    assert_true(h3.dispatch_and_settle(msg) is Ok(_))
  }
  assert_eq(h1.model(), h3.model())
  assert_eq(h1.focused_id(), h3.focused_id())
  assert_eq(h1.render_html(), h3.render_html())
  let (pure_m1, pure_effs1) = replay_menu_sequence(init, recorded)
  let (pure_m2, pure_effs2) = replay_menu_sequence(init, recorded)
  assert_eq(pure_m1, h1.model())
  assert_eq(pure_m1, pure_m2)
  assert_eq(pure_effs1, pure_effs2)
  assert_eq(pure_effs1, live_effs1)

  // Time-travel rewind & reconstruct via TestHarness::seek_time_travel proves zero base_model aliasing!
  let total = h1.replay_log().count()
  let at_zero = match h1.seek_time_travel(0) {
    Ok(m) => m
    Err(_) => fail("seek_time_travel(0) failed")
  }
  assert_eq(at_zero, init)
  let at_end = match h1.seek_time_travel(total) {
    Ok(m) => m
    Err(_) => fail("seek_time_travel(total) failed")
  }
  assert_eq(at_end, h3.model())
}

///|
test "SCJ-009/SCJ-015: Storage quota display, persistence outcomes & quota exhaustion warning identifying failed world" {
  assert_eq(format_bytes_label(512L), "512 B")
  assert_eq(format_bytes_label(4096L), "4 KiB")
  assert_eq(format_bytes_label(1572864L), "1.5 MiB")
  let q0 = StorageQuotaView::from_estimate(
    8388608L,
    67108864L,
    persistence=PersistenceUnknown,
  )
  let init = MenuModel::new(
    world_slots=sample_worlds(),
    active_world_id="w1",
    storage_quota=q0,
  )
  let h = mount_harness(init)
  assert_true(
    h.dispatch_and_settle(
      OpenModal(kind=WorldSlots, opener_ref=Some("sc-btn-worlds"), fallback_ref=None),
    )
    is Ok(_),
  )
  assert_true(h.render_html().contains("8.0 MiB used / 64.0 MiB quota"))
  // Explicit persistence request -> denied still keeps saves active, granted updates status
  assert_true(h.dispatch_and_settle(RequestPersistenceClicked) is Ok(_))
  assert_true(
    h.model().last_effects.contains(RequestStoragePersistence),
  )
  assert_true(
    h.dispatch_and_settle(
      AsyncStorageCompleted(
        request_id=0,
        world_id="w1",
        outcome=PersistenceResult(PersistenceDenied),
      ),
    )
    is Ok(_),
  )
  assert_eq(h.model().storage_quota.persistence, PersistenceDenied)
  assert_eq(h.model().toasts[0].level, ToastWarning)
  assert_true(
    h.dispatch_and_settle(
      AsyncStorageCompleted(
        request_id=0,
        world_id="w1",
        outcome=PersistenceResult(PersistenceGranted),
      ),
    )
    is Ok(_),
  )
  assert_eq(h.model().storage_quota.persistence, PersistenceGranted)
  // Quota exhaustion identifies failed world and emits assertive alert toast
  assert_true(h.dispatch_and_settle(BeginSaveWorld(world_id="w1")) is Ok(_))
  let req = h.model().inflight_save_request_id.unwrap()
  assert_true(
    h.dispatch_and_settle(
      AsyncStorageCompleted(
        request_id=req,
        world_id="w1",
        outcome=SaveQuotaExceeded(detail="Browser quota full"),
      ),
    )
    is Ok(_),
  )
  assert_eq(h.model().storage_quota.failed_save_world_id, Some("w1"))
  let html_after_quota = h.render_html()
  assert_true(html_after_quota.contains("Storage quota exceeded while saving w1"))
  // Explicit actionable export button rendered in quota panel & wired to RequestExportWorld(in_memory=true)!
  assert_true(html_after_quota.contains("Export World Backup (.slnbk)"))
  let export_btn = h.query_by_id("sc-quota-export-backup").unwrap()
  assert_true(
    h.model().top_modal().unwrap().focus_trap.focusable_ids.contains(
      "sc-quota-export-backup",
    ),
  )
  assert_true(h.click(export_btn) is Ok(_))
  let mut emitted_export = false
  for eff in h.model().last_effects {
    match eff {
      RequestExportWorld(world_id="w1", in_memory=true, ..) =>
        emitted_export = true
      _ => ()
    }
  }
  assert_true(emitted_export)
}

///|
test "SCJ-013/SCJ-014: Live VDOM keydown delegation drives Recipe Tabs and World Action Menu end-to-end" {
  let init = MenuModel::new(world_slots=sample_worlds(), active_world_id="w1")
  let h = mount_harness(init)
  // Open RecipeJournal via click, then send real TestHarness::keydown events to tab buttons!
  let rec_btn = h.query_by_id("sc-btn-recipes").unwrap()
  assert_true(h.click(rec_btn) is Ok(_))
  let inv_tab = h.query_by_id(InventorySection.tab_id()).unwrap()
  assert_true(h.keydown(inv_tab, "ArrowRight") is Ok(_))
  assert_eq(h.model().focused_recipe_section(), CraftingTableSection)
  assert_eq(h.model().selected_recipe_section(), InventorySection)
  let table_tab = h.query_by_id(CraftingTableSection.tab_id()).unwrap()
  assert_true(h.keydown(table_tab, "Enter") is Ok(_))
  assert_eq(h.model().selected_recipe_section(), CraftingTableSection)
  // Switch to WorldSlots and open World Action Menu via ArrowDown keydown on trigger!
  assert_true(h.dispatch_and_settle(CloseTopModal) is Ok(_))
  let worlds_btn = h.query_by_id("sc-btn-worlds").unwrap()
  assert_true(h.click(worlds_btn) is Ok(_))
  let trig = h.query_by_id(world_menu_trigger_id("w1")).unwrap()
  assert_true(h.keydown(trig, "ArrowDown") is Ok(_))
  assert_true(h.model().open_world_menu is Some(_))
  let menu_el = h.query_by_id(world_menu_id("w1")).unwrap()
  assert_true(h.keydown(menu_el, "Escape") is Ok(_))
  assert_eq(h.model().open_world_menu, None)
  assert_eq(h.focused_id(), Some(world_menu_trigger_id("w1")))
  assert_eq(h.runtime().command_errors().length(), 0)
}

///|
test "SCJ-011/SCJ-018: Scoped Runtime global Escape subscription opens Pause, closes menu then dialog, and respects modal holds" {
  let init = MenuModel::new(world_slots=sample_worlds(), active_world_id="w1")
  let h = mount_harness(init)
  // Global Escape in gameplay opens Pause modal & activates modal hold
  assert_eq(h.runtime().modals().is_active(), false)
  assert_eq(h.runtime().dispatch_global_key(mk_key("Escape")), true)
  assert_true(h.settle() is Ok(_))
  assert_eq(h.model().is_modal_open(Pause), true)
  assert_eq(h.runtime().modals().is_active(), true)
  // Global Escape while Pause is open closes Pause & releases modal hold
  assert_eq(h.runtime().dispatch_global_key(mk_key("Escape")), true)
  assert_true(h.settle() is Ok(_))
  assert_eq(h.model().has_open_modal(), false)
  assert_eq(h.runtime().modals().is_active(), false)
  // While inventory overlay is open, global Pause Escape shortcut is suspended
  assert_true(
    h.dispatch_and_settle(
      InventoryOverlayStateChanged(open=true, focused_slot_id=None),
    )
    is Ok(_),
  )
  assert_eq(h.runtime().dispatch_global_key(mk_key("Escape")), false)
  assert_eq(h.model().has_open_modal(), false)
}

///|
test "SCJ-012/SCJ-015/SCJ-016: Toast dismiss stays non-focusable during open modals and Settings controls mutate clamped HostSettings" {
  let init = MenuModel::new(world_slots=sample_worlds(), active_world_id="w1")
  let h = mount_harness(init)
  // Enqueue toast before opening modal -> dismiss button has tabindex=-1 and is clickable
  assert_true(
    h.dispatch_and_settle(
      EnqueueToast(
        message="Background notice",
        level=ToastInfo,
        duration_ms=5000,
        dedupe_key=Some("t-modal-contain"),
      ),
    )
    is Ok(_),
  )
  let html_no_modal = h.render_html()
  assert_true(html_no_modal.contains("tabindex=\"-1\""))
  assert_false(html_no_modal.contains("data-modal-contained=\"true\""))

  // Open Settings modal -> toast dismiss button becomes disabled/contained while live region remains active!
  assert_true(
    h.dispatch_and_settle(
      OpenModal(kind=Settings, opener_ref=Some("sc-btn-settings"), fallback_ref=None),
    )
    is Ok(_),
  )
  let html_modal = h.render_html()
  assert_true(html_modal.contains("data-modal-contained=\"true\""))
  assert_true(html_modal.contains("role=\"status\""))
  assert_true(html_modal.contains("aria-live=\"polite\""))
  assert_eq(h.model().settings.fov, @host_kernel.DEFAULT_FOV)

  // Activate FOV button inside Settings modal -> mutates live HostSettings + emits ApplyHostSettings + updates DOM!
  let fov_btn = h.query_by_id("sc-settings-fov").unwrap()
  assert_true(h.click(fov_btn) is Ok(_))
  assert_eq(h.model().settings.fov, @host_kernel.DEFAULT_FOV + 4)
  assert_true(h.model().last_effects.contains(ApplyHostSettings(h.model().settings)))
  assert_true(h.render_html().contains("Field of View: 76°"))

  // Activate Invert Y and Render Distance -> both mutate and emit clamped ApplyHostSettings!
  let inv_y_btn = h.query_by_id("sc-settings-invert-y").unwrap()
  assert_true(h.click(inv_y_btn) is Ok(_))
  assert_eq(h.model().settings.invert_y, true)
  let rd_btn = h.query_by_id("sc-settings-render-dist").unwrap()
  assert_true(h.click(rd_btn) is Ok(_))
  assert_eq(h.model().settings.render_distance, @host_kernel.DEFAULT_RENDER_DISTANCE + 8)
}

///|
test "SCJ-013: Recipe Journal FocusTrap Tab/Shift+Tab reaches every visible recipe button in the active tab" {
  let init = MenuModel::new(world_slots=sample_worlds(), active_world_id="w1")
  let inv_recipes = init.recipe_snapshot.inventory_recipes
  assert_true(inv_recipes.length() >= 2)
  let h = mount_harness(init)
  assert_true(
    h.dispatch_and_settle(
      OpenModal(
        kind=RecipeJournal,
        opener_ref=Some("sc-btn-recipes"),
        fallback_ref=None,
      ),
    )
    is Ok(_),
  )
  let trap_ids = h.model().top_modal().unwrap().focus_trap.focusable_ids
  assert_eq(trap_ids[0], InventorySection.tab_id())
  assert_eq(trap_ids[1], InventorySection.panel_id())
  for i = 0; i < inv_recipes.length(); i = i + 1 {
    assert_eq(trap_ids[2 + i], "sc-recipe-entry-" + inv_recipes[i].id)
  }
  assert_eq(trap_ids[trap_ids.length() - 1], RecipeJournal.close_btn_id())

  // Step through every single focusable ID via Tab and confirm wrap back to tablist!
  assert_eq(h.focused_id(), Some(InventorySection.tab_id()))
  for step = 1; step <= trap_ids.length(); step = step + 1 {
    let cur_id = h.focused_id()
    assert_true(
      h.dispatch_and_settle(ModalKeyDown(mk_key("Tab"), active_element_id=cur_id))
      is Ok(_),
    )
    let expected = trap_ids[step % trap_ids.length()]
    assert_eq(h.focused_id(), Some(expected))
  }
  // Shift+Tab from tablist wraps to close button, then to last recipe entry button!
  assert_true(
    h.dispatch_and_settle(
      ModalKeyDown(
        mk_key("Tab", shift=true),
        active_element_id=Some(InventorySection.tab_id()),
      ),
    )
    is Ok(_),
  )
  assert_eq(h.focused_id(), Some(RecipeJournal.close_btn_id()))
  assert_true(
    h.dispatch_and_settle(
      ModalKeyDown(
        mk_key("Tab", shift=true),
        active_element_id=Some(RecipeJournal.close_btn_id()),
      ),
    )
    is Ok(_),
  )
  assert_eq(
    h.focused_id(),
    Some("sc-recipe-entry-" + inv_recipes[inv_recipes.length() - 1].id),
  )
}

///|
test "SCJ-009: world switch via LoadSucceeded or SyncWorldSlots clears failed_save_world_id and stale quota warning" {
  let init = MenuModel::new(world_slots=sample_worlds(), active_world_id="w1")
  let h = mount_harness(init)
  let worlds_btn = h.query_by_id("sc-btn-worlds").unwrap()
  assert_true(h.click(worlds_btn) is Ok(_))

  // Trigger quota failure on w1
  assert_true(h.dispatch_and_settle(BeginSaveWorld(world_id="w1")) is Ok(_))
  let save_req = h.model().inflight_save_request_id.unwrap()
  assert_true(
    h.dispatch_and_settle(
      AsyncStorageCompleted(
        request_id=save_req,
        world_id="w1",
        outcome=SaveQuotaExceeded(detail="Quota full on w1"),
      ),
    )
    is Ok(_),
  )
  assert_eq(h.model().storage_quota.failed_save_world_id, Some("w1"))
  assert_true(h.model().storage_quota.warning_message is Some(_))
  assert_true(h.query_by_id("sc-quota-export-backup") is Some(_))

  // SyncWorldSlots keeping the SAME active_world_id ("w1") preserves the recovery CTA
  assert_true(
    h.dispatch_and_settle(
      SyncWorldSlots(slots=sample_worlds(), active_world_id="w1"),
    )
    is Ok(_),
  )
  assert_eq(h.model().storage_quota.failed_save_world_id, Some("w1"))
  assert_true(h.model().storage_quota.warning_message is Some(_))

  // LoadSucceeded switching to w2 MUST clear failed_save_world_id, warning_message, and CTA button!
  assert_true(
    h.dispatch_and_settle(
      OpenWorldMenu(world_id="w2", trigger_id=world_menu_trigger_id("w2")),
    )
    is Ok(_),
  )
  assert_true(
    h.dispatch_and_settle(
      ActivateWorldMenuItem(world_id="w2", action=LoadWorld),
    )
    is Ok(_),
  )
  let load_req = h.model().inflight_load_request_id.unwrap()
  assert_true(
    h.dispatch_and_settle(
      AsyncStorageCompleted(
        request_id=load_req,
        world_id="w2",
        outcome=LoadSucceeded(rev=3),
      ),
    )
    is Ok(_),
  )
  assert_eq(h.model().active_world_id, "w2")
  assert_eq(h.model().storage_quota.failed_save_world_id, None)
  assert_eq(h.model().storage_quota.warning_message, None)
  assert_true(h.query_by_id("sc-quota-export-backup") is None)
  assert_false(
    h.model().top_modal().unwrap().focus_trap.focusable_ids.contains(
      "sc-quota-export-backup",
    ),
  )

  // Trigger quota failure on w2, then switch away via SyncWorldSlots(active_world_id="w1") -> cleared!
  assert_true(h.dispatch_and_settle(BeginSaveWorld(world_id="w2")) is Ok(_))
  let save_req2 = h.model().inflight_save_request_id.unwrap()
  assert_true(
    h.dispatch_and_settle(
      AsyncStorageCompleted(
        request_id=save_req2,
        world_id="w2",
        outcome=SaveQuotaExceeded(detail="Quota full on w2"),
      ),
    )
    is Ok(_),
  )
  assert_eq(h.model().storage_quota.failed_save_world_id, Some("w2"))
  // If ExportQuotaBackupClicked is ever dispatched for a non-active world, in_memory MUST be false!
  assert_true(
    h.dispatch_and_settle(ExportQuotaBackupClicked(world_id="w1")) is Ok(_),
  )
  let mut emitted_stored_export = false
  for eff in h.model().last_effects {
    match eff {
      RequestExportWorld(world_id="w1", in_memory=false, ..) =>
        emitted_stored_export = true
      RequestExportWorld(world_id="w1", in_memory=true, ..) =>
        fail("must not emit in_memory=true for non-active world")
      _ => ()
    }
  }
  assert_true(emitted_stored_export)

  // SyncWorldSlots switching active_world_id away from w2 clears failed_save_world_id & warning
  assert_true(
    h.dispatch_and_settle(
      SyncWorldSlots(slots=sample_worlds(), active_world_id="w1"),
    )
    is Ok(_),
  )
  assert_eq(h.model().active_world_id, "w1")
  assert_eq(h.model().storage_quota.failed_save_world_id, None)
  assert_eq(h.model().storage_quota.warning_message, None)
  assert_true(h.query_by_id("sc-quota-export-backup") is None)
}
