///|
/// Whitebox integration tests for Wave-2 Browser Host wiring (`SCJ-004`..`SCJ-019`):
/// - Scoped key routing (`classify_host_keydown` across modal/menu/tabs/settings/inventory/gameplay)
/// - Autosave session-arming & overlap guards (`should_arm_autosave`)
/// - Unified `WorldStoreIdb::open_mock` + `@menu_widgets.MenuController` (`TestHost`) integration:
///   save/reload round-trip, two-tab dropped-notice CAS conflict + in-memory export,
///   StorageManager quota/persistence projection, Quit-after-failed-commit `ConfirmDiscard`,
///   markup-shaped world name inert text rendering, and double-remount leak checks.

///|
test "SCJ-016: classify_host_keydown isolates modal, menu, tabs, settings, container, overlay, and gameplay scopes" {
  let empty_model = @menu_widgets.MenuModel::new()
  let kp_esc = make_key_payload(
    "Escape", "Escape", false, false, false, false, false, false,
  )
  let kp_w = make_key_payload(
    "KeyW", "w", false, false, false, false, false, false,
  )
  let kp_tab = make_key_payload(
    "Tab", "Tab", false, false, false, false, false, false,
  )
  let kp_right = make_key_payload(
    "ArrowRight", "ArrowRight", false, false, false, false, false, false,
  )

  // Gameplay: unlocked Escape opens Pause modal; pointer-locked Escape lets browser exit lock cleanly without opening Pause
  match
    classify_host_keydown(empty_model, kp_esc, "", false, false, false, false) {
    DispatchMenu(
      msg=@menu_widgets.OpenModal(kind=@menu_widgets.Pause, ..),
      prevent_default=true,
      stop_prop=true,
    ) => ()
    _ => fail("Expected OpenModal(Pause)")
  }
  assert_eq(
    classify_host_keydown(empty_model, kp_esc, "", false, false, false, true),
    SwallowInScope(prevent_default=false, stop_prop=true),
  )
  assert_eq(
    classify_host_keydown(empty_model, kp_w, "", false, false, false, false),
    RouteGameplay,
  )

  // Title overlay: Escape does not open Pause modal on top of Title
  assert_eq(
    classify_host_keydown(empty_model, kp_esc, "", false, true, false, false),
    SwallowInScope(prevent_default=true, stop_prop=true),
  )

  // Container overlay: Escape and KeyE close container cleanly; gameplay W does not route to gameplay
  assert_eq(
    classify_host_keydown(empty_model, kp_esc, "", false, false, true, false),
    CloseContainerScreen,
  )
  let kp_e = make_key_payload(
    "KeyE", "e", false, false, false, false, false, false,
  )
  assert_eq(
    classify_host_keydown(empty_model, kp_e, "", false, false, true, false),
    CloseContainerScreen,
  )
  assert_eq(
    classify_host_keydown(empty_model, kp_w, "", false, false, true, false),
    SwallowInScope(prevent_default=false, stop_prop=false),
  )

  // Editable input outside modals swallows typing without preventDefault; Escape clears settings focus
  assert_eq(
    classify_host_keydown(
      empty_model,
      kp_w,
      "opt-fov",
      true,
      false,
      false,
      false,
    ),
    SwallowInScope(prevent_default=false, stop_prop=false),
  )
  assert_eq(
    classify_host_keydown(
      empty_model,
      kp_esc,
      "opt-fov",
      true,
      false,
      false,
      false,
    ),
    DispatchMenu(
      msg=@menu_widgets.SettingsFocusChanged(input_id=None),
      prevent_default=true,
      stop_prop=true,
    ),
  )

  // Open Pause modal: Tab and Escape dispatch exactly once with stop_prop=true; W never routes to gameplay
  let (pause_model, _) = @menu_widgets.update_menu_pure(
    empty_model,
    @menu_widgets.OpenModal(
      kind=@menu_widgets.Pause,
      opener_ref=Some("sc-btn-pause"),
      fallback_ref=None,
    ),
  )
  match
    classify_host_keydown(
      pause_model,
      kp_tab,
      "sc-pause-resume",
      false,
      false,
      false,
      false,
    ) {
    DispatchMenu(
      msg=@menu_widgets.ModalKeyDown(_, ..),
      prevent_default=true,
      stop_prop=true,
    ) => ()
    _ => fail("Expected ModalKeyDown(Tab)")
  }
  assert_eq(
    classify_host_keydown(
      pause_model,
      kp_w,
      "sc-pause-resume",
      false,
      false,
      false,
      false,
    ),
    SwallowInScope(prevent_default=false, stop_prop=false),
  )

  // RecipeJournal modal on a tab button: ArrowRight dispatches RecipeTabsKeyDown once with stop_prop=true
  let (recipe_model, _) = @menu_widgets.update_menu_pure(
    empty_model,
    @menu_widgets.OpenModal(
      kind=@menu_widgets.RecipeJournal,
      opener_ref=Some("sc-btn-recipes"),
      fallback_ref=None,
    ),
  )
  match
    classify_host_keydown(
      recipe_model,
      kp_right,
      @menu_widgets.InventorySection.tab_id(),
      false,
      false,
      false,
      false,
    ) {
    DispatchMenu(
      msg=@menu_widgets.RecipeTabsKeyDown(_),
      prevent_default=true,
      stop_prop=true,
    ) => ()
    _ => fail("Expected RecipeTabsKeyDown")
  }
}

///|
test "SCJ-010: should_arm_autosave rejects passive preview, missing engine, and overlapping saves" {
  assert_false(should_arm_autosave(false, true, false))
  assert_false(should_arm_autosave(true, false, false))
  assert_false(should_arm_autosave(true, true, true))
  assert_true(should_arm_autosave(true, true, false))
}

///|
test "SCJ-009: storage_status_to_quota_view maps available, unavailable, granted, and denied statuses" {
  let st_ok : StorageStatus = {
    estimate: @idb.EstimateAvailable(usage_bytes=2097152L, quota_bytes=104857600L),
    persistence: Persisted,
    saves_usable: true,
  }
  let q_ok = storage_status_to_quota_view(st_ok)
  assert_true(q_ok.estimate_available)
  assert_eq(q_ok.usage_bytes, 2097152L)
  assert_eq(q_ok.quota_bytes, 104857600L)
  assert_eq(q_ok.available_bytes, 102760448L)
  assert_eq(q_ok.persistence, @menu_widgets.PersistenceGranted)

  let st_denied : StorageStatus = {
    estimate: @idb.EstimateUnavailable("private mode"),
    persistence: PersistenceDenied,
    saves_usable: true,
  }
  let q_denied = storage_status_to_quota_view(
    st_denied,
    warning_message=Some("quota low"),
    failed_save_world_id=Some("w-1"),
  )
  assert_false(q_denied.estimate_available)
  assert_eq(q_denied.persistence, @menu_widgets.PersistenceDenied)
  assert_eq(q_denied.warning_message, Some("quota low"))
  assert_eq(q_denied.failed_save_world_id, Some("w-1"))
}

///|
test "SCJ-004/007/010/017/018: unified MockIndexedDbPort + MenuController TestHost save, dropped-notice CAS conflict, XSS text safety, and double remount" {
  // Prepare a live engine world with a markup-shaped name (SCJ-017 XSS safety)
  ignore(mc_new_world_with_journey(0, 42, 0, 0))
  let st = get_or_init_state()
  st.world_id = "w-scj-e2e"
  st.world_name = "<img src=x onerror=alert(1)> Moonbase"
  st.save_rev = 0
  let _ = st.world.set_block(56, 20, 58, @world.BLOCK_LANTERN)
  let hash_rev1 = st.world.world_hash()

  // Open two tabs (Tab A & Tab B) on the same shared MockIndexedDbPort
  let port_a = @idb.MockIndexedDbPort::new(client_id="tab-a")
  let store_a_ref : Ref[WorldStoreIdb?] = { val: None }
  let open_err : Ref[String] = { val: "" }
  let _ = WorldStoreIdb::open_mock(port_a, fn(res) {
    match res {
      Ok(s) => store_a_ref.val = Some(s)
      Err(e) => open_err.val = format_world_store_error(e)
    }
  })
  assert_eq(open_err.val, "")
  let store_a = store_a_ref.val.unwrap()

  let port_b = port_a.fork_client("tab-b")
  let store_b_ref : Ref[WorldStoreIdb?] = { val: None }
  let _ = WorldStoreIdb::open_mock(port_b, fn(res) {
    match res {
      Ok(s) => store_b_ref.val = Some(s)
      Err(e) => open_err.val = format_world_store_error(e)
    }
  })
  assert_eq(open_err.val, "")
  let store_b = store_b_ref.val.unwrap()

  // Mount MenuController onto TestHost and wire RequestSaveWorld directly to Tab B's store
  let host = @jweb.TestHost::new()
  let root = @jweb.Host::create_element(host, "div").unwrap()
  let ctrl_ref : Ref[@menu_widgets.MenuController[@jweb.TestHost]?] = {
    val: None,
  }
  let on_effect = fn(eff : @menu_widgets.MenuEffect) {
    match eff {
      @menu_widgets.RequestSaveWorld(world_id~, request_id~) => {
        let req = capture_active_world_save_request(
          expected_rev=get_or_init_state().save_rev,
        )
        let _ = store_b.save_world(req, fn(res) {
          if ctrl_ref.val is Some(c) {
            match res {
              Ok(o) => {
                get_or_init_state().save_rev = o.committed_rev
                c.dispatch(
                  @menu_widgets.AsyncStorageCompleted(
                    request_id~,
                    world_id=o.world_id,
                    outcome=@menu_widgets.SaveSucceeded(rev=o.committed_rev),
                  ),
                )
              }
              Err(RevisionConflict(expected_rev~, actual_rev~, ..)) =>
                c.dispatch(
                  @menu_widgets.AsyncStorageCompleted(
                    request_id~,
                    world_id~,
                    outcome=@menu_widgets.SaveConflict(
                      expected_rev~,
                      actual_rev~,
                    ),
                  ),
                )
              Err(QuotaExceeded(reason~, ..)) =>
                c.dispatch(
                  @menu_widgets.AsyncStorageCompleted(
                    request_id~,
                    world_id~,
                    outcome=@menu_widgets.SaveQuotaExceeded(detail=reason),
                  ),
                )
              Err(other) =>
                c.dispatch(
                  @menu_widgets.AsyncStorageCompleted(
                    request_id~,
                    world_id~,
                    outcome=@menu_widgets.SaveFailed(
                      detail=format_world_store_error(other),
                    ),
                  ),
                )
            }
          }
        })
      }
      _ => ()
    }
  }
  let ctrl = @menu_widgets.MenuController::mount(
    host,
    root,
    initial=@menu_widgets.MenuModel::new(active_world_id=st.world_id),
    on_effect~,
    auto_flush=true,
  ).unwrap()
  ctrl_ref.val = Some(ctrl)

  // 1. Initial commit from Tab B succeeds at rev 1
  ctrl.dispatch(@menu_widgets.BeginSaveWorld(world_id=st.world_id))
  assert_eq(get_or_init_state().save_rev, 1)
  assert_eq(ctrl.model().save_conflict, None)

  // 2. Drop BroadcastChannel notice on Tab A -> Tab A commits rev 2 -> Tab B still holds stale rev 1
  port_a.inject_fault(@idb.DropBroadcastNotice)
  let _ = st.world.set_block(56, 21, 58, @world.BLOCK_GLASS)
  let req_a = capture_active_world_save_request(expected_rev=1)
  let rev_a : Ref[Int32] = { val: 0 }
  let save_a_err : Ref[String] = { val: "" }
  let _ = store_a.save_world(req_a, fn(res) {
    match res {
      Ok(o) => rev_a.val = o.committed_rev
      Err(e) => save_a_err.val = format_world_store_error(e)
    }
  })
  assert_eq(save_a_err.val, "")
  assert_eq(rev_a.val, 2)

  // 3. Tab B makes local in-memory edit and attempts save from stale rev 1 -> CAS rejects with SaveConflict!
  let _ = st.world.set_block(56, 22, 58, @world.BLOCK_MARBLE)
  let in_mem_hash_b = st.world.world_hash()
  ctrl.dispatch(@menu_widgets.BeginSaveWorld(world_id=st.world_id))
  match ctrl.model().save_conflict {
    Some(c) => {
      assert_eq(c.world_id, "w-scj-e2e")
      assert_eq(c.expected_rev, 1)
      assert_eq(c.actual_rev, 2)
    }
    None => fail("Expected SaveConflict on stale Tab B commit")
  }
  // Tab B's in-memory edits are preserved and can be exported as a valid SHA-256 backup!
  assert_eq(get_or_init_state().world.world_hash(), in_mem_hash_b)
  let exp_snap = capture_active_world_snapshot(only_changed_chunks=true)
  let exp_res = WorldStoreIdb::export_snapshot_bytes(exp_snap)
  assert_true(exp_res is Ok(_))

  // 4. Sync directory with markup-shaped world name -> open WorldSlots -> verify inert text (no <img> element!)
  let dir_ref : Ref[WorldSlotDirectory?] = { val: None }
  let _ = store_b.list_slots(fn(res) {
    match res {
      Ok(d) => dir_ref.val = Some(d)
      Err(_) => ()
    }
  })
  let dir = dir_ref.val.unwrap()
  let rows = directory_to_menu_rows(dir, st.world_id, true)
  ctrl.dispatch(
    @menu_widgets.SyncWorldSlots(slots=rows, active_world_id=st.world_id),
  )
  ctrl.dispatch(
    @menu_widgets.OpenModal(
      kind=@menu_widgets.WorldSlots,
      opener_ref=Some("sc-btn-worlds"),
      fallback_ref=None,
    ),
  )
  assert_true(ctrl.model().background_inert)
  let rendered_html = host.render_html(root)
  assert_false(rendered_html.contains("<img"))
  assert_true(
    rendered_html.contains("&lt;img src=x onerror=alert(1)&gt; Moonbase"),
  )

  // 5. Quit after failed commit opens non-dismissible ConfirmDiscard; Escape cannot dismiss; ConfirmDiscardQuit discards cleanly
  ctrl.dispatch(@menu_widgets.RequestQuitClicked(has_unsaved_edits=true))
  assert_true(ctrl.model().is_modal_open(@menu_widgets.ConfirmDiscard))
  let esc = make_key_payload(
    "Escape", "Escape", false, false, false, false, false, false,
  )
  ctrl.dispatch(
    @menu_widgets.ModalKeyDown(esc, active_element_id=Some("sc-discard-confirm")),
  )
  assert_true(ctrl.model().is_modal_open(@menu_widgets.ConfirmDiscard))
  ctrl.dispatch(@menu_widgets.ConfirmDiscardQuit)
  assert_false(ctrl.model().is_modal_open(@menu_widgets.ConfirmDiscard))

  // 6. Double unmount + remount on TestHost leaves zero stale refs or duplicate listeners (SCJ-018)
  ctrl.unmount()
  assert_false(ctrl.is_mounted())
  let ctrl2 = @menu_widgets.MenuController::mount(
    host,
    root,
    initial=@menu_widgets.MenuModel::new(active_world_id=st.world_id),
    auto_flush=true,
  ).unwrap()
  ctrl2.unmount()
  let ctrl3 = @menu_widgets.MenuController::mount(
    host,
    root,
    initial=@menu_widgets.MenuModel::new(active_world_id=st.world_id),
    auto_flush=true,
  ).unwrap()
  let t0 = ctrl3.model().transition_count
  ctrl3.dispatch(
    @menu_widgets.OpenModal(
      kind=@menu_widgets.Pause,
      opener_ref=Some("sc-btn-pause"),
      fallback_ref=None,
    ),
  )
  assert_eq(ctrl3.model().transition_count, t0 + 1)
  assert_eq(ctrl3.runtime().command_errors().length(), 0)
  ctrl3.unmount()
  store_a.close()
  store_b.close()
  assert_true(hash_rev1 != in_mem_hash_b)
}

///|
test "SCJ-018: guarded async load drops superseded and post-remount late snapshots without clobbering live engine" {
  // Build two distinct worlds A (seed 42) and B (seed 1337)
  ignore(mc_new_world_with_journey(0, 42, 0, 0))
  let st_a = get_or_init_state()
  st_a.world_id = "w-late-a"
  st_a.world_name = "World A"
  st_a.save_rev = 1
  let _ = st_a.world.set_block(56, 20, 58, @world.BLOCK_LANTERN)
  let snap_a = capture_active_world_snapshot(only_changed_chunks=true)
  let hash_a = engine_world_hash(st_a)

  ignore(mc_new_world_with_journey(0, 1337, 0, 0))
  let st_b = get_or_init_state()
  st_b.world_id = "w-late-b"
  st_b.world_name = "World B"
  st_b.save_rev = 2
  let _ = st_b.world.set_block(56, 20, 58, @world.BLOCK_MARBLE)
  let snap_b = capture_active_world_snapshot(only_changed_chunks=true)
  let hash_b = engine_world_hash(st_b)
  assert_true(hash_a != hash_b)

  // Case 1: Load #1 (World A, req 1) is superseded by Load #2 (World B, req 2)
  let (mg1, seq1) = begin_guarded_load_token(Some(1))
  let (mg2, seq2) = begin_guarded_load_token(Some(2))
  assert_eq(mg1, mg2)
  assert_true(seq2 > seq1)

  // Active live engine holds World B -> late completion of superseded Load #1 MUST drop cleanly!
  let dropped_before = host_stale_loads_dropped.val
  let res_stale = try_apply_guarded_load_snapshot(mg1, seq1, Some(1), snap_a)
  assert_true(res_stale is Err(Cancelled))
  assert_eq(host_stale_loads_dropped.val, dropped_before + 1)
  assert_eq(get_or_init_state().world_id, "w-late-b")
  assert_eq(engine_world_hash(get_or_init_state()), hash_b)

  // Case 2: Pending Load #3 (World A) started before host unmount/remount (`host_mount_gen` advances)
  let (mg3, seq3) = begin_guarded_load_token(Some(3))
  host_mount_gen.val = host_mount_gen.val + 1
  current_inflight_load_seq.val = 0
  current_inflight_load_request_id.val = None
  let res_post_remount = try_apply_guarded_load_snapshot(
    mg3,
    seq3,
    Some(3),
    snap_a,
  )
  assert_true(res_post_remount is Err(Cancelled))
  assert_eq(host_stale_loads_dropped.val, dropped_before + 2)
  // Live engine MUST remain World B untouched!
  assert_eq(get_or_init_state().world_id, "w-late-b")
  assert_eq(engine_world_hash(get_or_init_state()), hash_b)

  // Case 3: Current non-superseded load applies cleanly!
  let (mg4, seq4) = begin_guarded_load_token(Some(4))
  assert_eq(
    try_apply_guarded_load_snapshot(mg4, seq4, Some(4), snap_a),
    Ok(hash_a),
  )
  assert_eq(get_or_init_state().world_id, "w-late-a")
  assert_eq(engine_world_hash(get_or_init_state()), hash_a)
  let _ = snap_b
}

///|
test "SCJ-010: full dirty fingerprint, mid-save edit detection, and visibilitychange follow-up autosave" {
  ignore(mc_new_world_with_journey(0, 42, 0, 0))
  let st = get_or_init_state()
  st.world_id = "w-dirty-race"
  st.world_name = "Dirty Race Test"
  st.save_rev = 1
  record_committed_baseline(st, 1)
  assert_false(active_world_has_unsaved_edits())

  // 1. Fingerprint detects edits that leave block counters AND total item count UNCHANGED:
  // (a) Moving item between slots with same total count
  let s0 = st.inv.slots[0]
  let s1 = st.inv.slots[1]
  st.inv.slots[0] = s1
  st.inv.slots[1] = s0
  assert_true(active_world_has_unsaved_edits())
  record_committed_baseline(st, 1)
  assert_false(active_world_has_unsaved_edits())

  // (b) Tool durability change
  st.inv.slots[0] = Stack(MoonsteelPickaxe, 1, 200)
  record_committed_baseline(st, 1)
  st.inv.slots[0] = Stack(MoonsteelPickaxe, 1, 199)
  assert_true(active_world_has_unsaved_edits())
  record_committed_baseline(st, 1)

  // (c) Player position / vitals / daytime / furnace / chest / progression changes
  st.player.x = st.player.x + 2.5
  assert_true(active_world_has_unsaved_edits())
  record_committed_baseline(st, 1)

  st.vitals.hunger = st.vitals.hunger - 1
  assert_true(active_world_has_unsaved_edits())
  record_committed_baseline(st, 1)

  st.sky.tod = wrap_tod(st.sky.tod + 0.15)
  assert_true(active_world_has_unsaved_edits())
  record_committed_baseline(st, 1)

  let fpos : @survival.BlockPos = { x: 56, y: 20, z: 58 }
  let furn = st.furnaces.get_or_create(fpos)
  furn.input = Stack(RawMoonsteel, 2, 0)
  assert_true(active_world_has_unsaved_edits())
  record_committed_baseline(st, 1)

  let cpos : @survival.BlockPos = { x: 55, y: 20, z: 58 }
  let chest = st.chests.get_or_create(cpos)
  chest.slots[0] = Stack(Torch, 4, 0)
  assert_true(active_world_has_unsaved_edits())
  record_committed_baseline(st, 1)

  st.discoveries_claimed = st.discoveries_claimed | 1
  assert_true(active_world_has_unsaved_edits())
  record_committed_baseline(st, 1)
  assert_false(active_world_has_unsaved_edits())

  // 2. Mid-save edit race + visibilitychange follow-up autosave:
  // Snapshot pre_save_fingerprint when async save #1 starts
  let pre_save_fp = compute_engine_dirty_fingerprint(st)
  idb_save_inflight.val = true
  pending_followup_autosave.val = false

  // Player edits world DURING in-flight async save
  let _ = st.world.set_block(56, 21, 58, @world.BLOCK_LANTERN)
  // Tab hides during in-flight save -> MUST queue pending_followup_autosave instead of dropping!
  let immediate_calls : Ref[Int32] = { val: 0 }
  let started_now = trigger_or_queue_hidden_autosave(true, true, fn() {
    immediate_calls.val = immediate_calls.val + 1
  })
  assert_false(started_now)
  assert_eq(immediate_calls.val, 0)
  assert_true(pending_followup_autosave.val)

  // Async save #1 commits rev 2 -> baseline recorded at pre_save_fp, so world REMAINS DIRTY!
  idb_save_inflight.val = false
  let still_dirty = apply_committed_save_baseline(st, 2, pre_save_fp)
  assert_true(still_dirty)
  assert_true(active_world_has_unsaved_edits())
  assert_eq(st.save_rev, 2)

  // Follow-up autosave consumes pending_followup_autosave and persists newest edits at rev 3!
  assert_true(pending_followup_autosave.val)
  pending_followup_autosave.val = false
  let followup_fp = compute_engine_dirty_fingerprint(st)
  assert_true(followup_fp != pre_save_fp)
  let dirty_after_followup = apply_committed_save_baseline(st, 3, followup_fp)
  assert_false(dirty_after_followup)
  assert_false(active_world_has_unsaved_edits())

  // When NO save is in flight and tab hides, trigger_or_queue_hidden_autosave starts save immediately
  let started_idle = trigger_or_queue_hidden_autosave(true, true, fn() {
    immediate_calls.val = immediate_calls.val + 1
  })
  assert_true(started_idle)
  assert_eq(immediate_calls.val, 1)
}

///|
test "SCJ-009: title Save QuotaExceeded surfaces failed world ID and actionable export recovery in WorldSlots" {
  let host = @jweb.TestHost::new()
  let root = @jweb.Host::create_element(host, "div").unwrap()
  let exported_wid : Ref[String] = { val: "" }
  let exported_in_mem : Ref[Bool] = { val: false }
  let ctrl = @menu_widgets.MenuController::mount(
    host,
    root,
    initial=@menu_widgets.MenuModel::new(active_world_id="w-title-quota"),
    on_effect=fn(eff) {
      match eff {
        @menu_widgets.RequestExportWorld(world_id~, in_memory~, ..) => {
          exported_wid.val = world_id
          exported_in_mem.val = in_memory
        }
        _ => ()
      }
    },
    auto_flush=true,
  ).unwrap()
  // Simulate title Save QuotaExceeded (`request_id=None`) pushing quota state + opening WorldSlots!
  let quota_msg = "Storage quota exceeded while saving w-title-quota: origin_full Export a .slnbk backup to preserve in-memory edits."
  ctrl.dispatch(
    @menu_widgets.SetStorageQuota({
      ..ctrl.model().storage_quota,
      warning_message: Some(quota_msg),
      failed_save_world_id: Some("w-title-quota"),
    }),
  )
  ctrl.dispatch(
    @menu_widgets.OpenModal(
      kind=@menu_widgets.WorldSlots,
      opener_ref=Some("btn-save-world"),
      fallback_ref=None,
    ),
  )
  let html = host.render_html(root)
  assert_true(html.contains("w-title-quota"))
  assert_true(html.contains("Export World Backup (.slnbk)"))
  assert_true(html.contains("sc-quota-export-backup"))
  // Activate the actionable quota export button -> invokes RequestExportWorld(in_memory=true)
  ctrl.dispatch(@menu_widgets.ExportQuotaBackupClicked(world_id="w-title-quota"))
  assert_eq(exported_wid.val, "w-title-quota")
  assert_eq(exported_in_mem.val, true)
  ctrl.unmount()
}

///|
test "SCJ-010: dirty fingerprint hashes every persisted mob, dropped item, pending loot, and falling block field" {
  ignore(mc_new_world_with_journey(0, 42, 0, 0))
  let st = get_or_init_state()
  st.world_id = "w-entity-fp"
  st.world_name = "Entity Fingerprint World"
  st.save_rev = 1
  for i = 0; i < @entities.MAX_MOBS; i = i + 1 {
    st.entities.mobs[i] = None
  }
  st.entities.mob_count = 0
  for i = 0; i < @entities.MAX_ITEMS; i = i + 1 {
    st.entities.items[i] = None
  }
  st.entities.item_count = 0
  for i = 0; i < @entities.MAX_FALLING_BLOCKS; i = i + 1 {
    st.entities.falling[i] = None
  }
  st.entities.falling_count = 0
  st.entities.pending_loot.clear()

  let mob_slot = st.entities.spawn_mob(GlowSheep, 56.5, 20.0, 56.5, health=8)
  assert_true(mob_slot >= 0)
  let item_slot = st.entities.restore_item(TearsShard, 3, 0, 58.0, 21.0, 58.0, 400)
  assert_true(item_slot >= 0)
  st.entities.pending_loot.push({
    item: RawIron,
    count: 2,
    durability: 0,
    x: 59.0,
    y: 20.5,
    z: 59.0,
  })
  st.entities.falling[0] = Some({
    block_id: @world.BLOCK_SAND,
    meta: 0,
    x: 54,
    y: 24,
    z: 54,
    tick_acc_ms: 50,
  })
  st.entities.falling_count = 1

  record_committed_baseline(st, 1)
  assert_false(active_world_has_unsaved_edits())
  let mobs_n = st.entities.mob_count
  let items_n = st.entities.item_count
  let fall_n = st.entities.falling_count
  let loot_n = st.entities.pending_loot.length()

  // 1. Mutate mob health with IDENTICAL mob_count -> pre-mutation save MUST NOT clear dirty state!
  let pre_mob_health_fp = compute_engine_dirty_fingerprint(st)
  st.entities.mobs[mob_slot].unwrap().health = 5
  assert_eq(st.entities.mob_count, mobs_n)
  assert_true(compute_engine_dirty_fingerprint(st) != pre_mob_health_fp)
  assert_true(apply_committed_save_baseline(st, 2, pre_mob_health_fp))
  assert_true(active_world_has_unsaved_edits())
  record_committed_baseline(st, 2)

  // 2. Mutate mob position & is_small with IDENTICAL mob_count
  let fp_before_mob_pos = compute_engine_dirty_fingerprint(st)
  st.entities.mobs[mob_slot].unwrap().x = 57.25
  assert_eq(st.entities.mob_count, mobs_n)
  assert_true(compute_engine_dirty_fingerprint(st) != fp_before_mob_pos)
  record_committed_baseline(st, 2)

  let fp_before_mob_small = compute_engine_dirty_fingerprint(st)
  st.entities.mobs[mob_slot].unwrap().is_small = true
  assert_true(compute_engine_dirty_fingerprint(st) != fp_before_mob_small)
  record_committed_baseline(st, 2)

  // 3. Mutate dropped item position, age, pickup_delay, count, and item kind with IDENTICAL item_count
  let pre_item_fp = compute_engine_dirty_fingerprint(st)
  st.entities.items[item_slot].unwrap().z = 60.125
  assert_eq(st.entities.item_count, items_n)
  assert_true(compute_engine_dirty_fingerprint(st) != pre_item_fp)
  assert_true(apply_committed_save_baseline(st, 3, pre_item_fp))
  assert_true(active_world_has_unsaved_edits())
  record_committed_baseline(st, 3)

  let fp_before_item_age = compute_engine_dirty_fingerprint(st)
  st.entities.items[item_slot].unwrap().age_ms = 900
  assert_true(compute_engine_dirty_fingerprint(st) != fp_before_item_age)
  record_committed_baseline(st, 3)

  let fp_before_item_kind = compute_engine_dirty_fingerprint(st)
  let old_item = st.entities.items[item_slot].unwrap()
  st.entities.items[item_slot] = Some({ ..old_item, item: MoonsteelIngot })
  assert_eq(st.entities.item_count, items_n)
  assert_true(compute_engine_dirty_fingerprint(st) != fp_before_item_kind)
  record_committed_baseline(st, 3)

  // 4. Mutate pending_loot and falling_blocks with IDENTICAL counts
  let fp_before_loot = compute_engine_dirty_fingerprint(st)
  let old_pl = st.entities.pending_loot[0]
  st.entities.pending_loot[0] = { ..old_pl, count: 5 }
  assert_eq(st.entities.pending_loot.length(), loot_n)
  assert_true(compute_engine_dirty_fingerprint(st) != fp_before_loot)
  record_committed_baseline(st, 3)

  let fp_before_fall = compute_engine_dirty_fingerprint(st)
  st.entities.falling[0].unwrap().y = 22
  assert_eq(st.entities.falling_count, fall_n)
  assert_true(compute_engine_dirty_fingerprint(st) != fp_before_fall)
  record_committed_baseline(st, 3)
  assert_false(active_world_has_unsaved_edits())
}

///|
test "SCJ-009: in-memory export strictly binds to active world_id and never exports wrong world on mismatch" {
  // Prepare two distinct worlds in a mock IndexedDB store
  let port = @idb.MockIndexedDbPort::new(client_id="tab-export-bind")
  let store_ref : Ref[WorldStoreIdb?] = { val: None }
  let _ = WorldStoreIdb::open_mock(port, fn(r) {
    match r {
      Ok(s) => store_ref.val = Some(s)
      Err(_) => abort("open_mock failed")
    }
  })
  let store = store_ref.val.unwrap()

  ignore(mc_new_world_with_journey(0, 101, 0, 0))
  let st_a = get_or_init_state()
  st_a.world_id = "w-bind-a"
  st_a.world_name = "Bind World A"
  st_a.save_rev = 0
  let _ = st_a.world.set_block(56, 20, 58, @world.BLOCK_MARBLE)
  let hash_a = engine_world_hash(st_a).to_string()
  let req_a = capture_active_world_save_request(expected_rev=0)
  let saved_a : Ref[Bool] = { val: false }
  let _ = store.save_world(req_a, fn(r) {
    saved_a.val = r is Ok(_)
  })
  assert_true(saved_a.val)

  ignore(mc_new_world_with_journey(0, 202, 0, 0))
  let st_b = get_or_init_state()
  st_b.world_id = "w-bind-b"
  st_b.world_name = "Bind World B"
  st_b.save_rev = 1
  let _ = st_b.world.set_block(56, 20, 58, @world.BLOCK_LANTERN)
  let hash_b = engine_world_hash(st_b).to_string()
  assert_true(hash_a != hash_b)

  let prev_store = idb_store.val
  // Case 1: Active engine is w-bind-b, IDB is open -> requesting in_memory=true for w-bind-a
  // MUST fall back to StoredWorld("w-bind-a") and NEVER export w-bind-b!
  idb_store.val = Some(store)
  let res_stored : Ref[Result[WorldBackupExport, WorldStoreError]?] = {
    val: None,
  }
  export_world_async(
    "w-bind-a",
    true,
    trigger_download=false,
    on_done=fn(r) { res_stored.val = Some(r) },
  )
  match res_stored.val {
    Some(Ok(exp)) => {
      assert_eq(exp.world_id, "w-bind-a")
      assert_eq(exp.world_hash, hash_a)
    }
    _ => fail("expected StoredWorld fallback for mismatched world_id")
  }

  // Case 2: Active engine is w-bind-b, IDB is unavailable -> requesting in_memory=true for w-bind-a
  // MUST fail cleanly with ValidationError instead of exporting active world w-bind-b!
  idb_store.val = None
  let res_mismatch : Ref[Result[WorldBackupExport, WorldStoreError]?] = {
    val: None,
  }
  export_world_async(
    "w-bind-a",
    true,
    trigger_download=false,
    on_done=fn(r) { res_mismatch.val = Some(r) },
  )
  assert_true(res_mismatch.val is Some(Err(ValidationError(_))))

  // Case 2b: Active engine is w-bind-b -> requesting in_memory=true with empty world_id ""
  // MUST fail closed with ValidationError both when IDB is open and when IDB is unavailable!
  idb_store.val = Some(store)
  let res_empty_open : Ref[Result[WorldBackupExport, WorldStoreError]?] = {
    val: None,
  }
  export_world_async(
    "",
    true,
    trigger_download=false,
    on_done=fn(r) { res_empty_open.val = Some(r) },
  )
  assert_true(res_empty_open.val is Some(Err(ValidationError(_))))

  idb_store.val = None
  let res_empty_closed : Ref[Result[WorldBackupExport, WorldStoreError]?] = {
    val: None,
  }
  export_world_async(
    "",
    true,
    trigger_download=false,
    on_done=fn(r) { res_empty_closed.val = Some(r) },
  )
  assert_true(res_empty_closed.val is Some(Err(ValidationError(_))))

  // Case 3: Active engine is w-bind-b, IDB is unavailable -> matching world_id exports w-bind-b in-memory!
  let res_match : Ref[Result[WorldBackupExport, WorldStoreError]?] = {
    val: None,
  }
  export_world_async(
    "w-bind-b",
    true,
    trigger_download=false,
    on_done=fn(r) { res_match.val = Some(r) },
  )
  match res_match.val {
    Some(Ok(exp)) => {
      assert_eq(exp.world_id, "w-bind-b")
      assert_eq(exp.world_hash, hash_b)
    }
    _ => fail("expected matching active world in-memory export to succeed")
  }

  idb_store.val = prev_store
  store.close()
}
