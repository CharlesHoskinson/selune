///|
fn mk_sample_vm(
  screen : @ui_vm.ActiveScreen,
  health : Int32,
  selected : Int32,
) -> @ui_vm.UiViewModel {
  let slots : Array[@ui_vm.SlotInput?] = []
  for i = 0; i < 36; i = i + 1 {
    if i == 0 {
      slots.push(
        Some(
          @ui_vm.SlotInput::new(
            "moonsteel_pickaxe",
            name="Moonsteel Pickaxe",
            count=1,
            durability=180,
            max_durability=250,
            is_tool=true,
          ),
        ),
      )
    } else {
      slots.push(None)
    }
  }
  let base = @ui_vm.UiFrameInput::default()
  @ui_vm.compute_view_model({
    ..base,
    vitals: @ui_vm.VitalsInput::new(health~, hunger=18, oxygen=10),
    lunar_phase: 2,
    mining: @ui_vm.MiningInput::new(active=true, elapsed_ms=400, required_ms=800),
    slots,
    selected_slot: selected,
    active_screen: screen,
    chest: Some(@ui_vm.ChestInput::empty(pos_x=10, pos_y=24, pos_z=20)),
    furnace: Some(@ui_vm.FurnaceInput::idle(pos_x=12, pos_y=24, pos_z=20)),
    dead: health <= 0,
    death_cause: "Slain by a Shadow-Stalker",
  })
}

///|
test "SWB3-060/074: HUD diffing, 64-bit coords past 2^53, zero innerHTML, and modal kit sync" {
  let hud = HudState::new()
  let far_x : Int64 = 9007199254740993L // 2^53 + 1 (JS Number would truncate!)
  let far_z : Int64 = -9007199254740993L
  assert_eq(
    format_coord64({ x: far_x, y: 24, z: far_z }),
    "9007199254740993, 24, -9007199254740993",
  )
  assert_eq(quantize_bearing_rad(-0.0001), "0.00rad")
  assert_eq(quantize_bearing_rad(1.236), "1.24rad")
  assert_eq(quantize_bearing_rad(-0.454), "-0.45rad")

  let vm1 = mk_sample_vm(@ui_vm.None, 20, 0)
  let tel1 : HudTelemetry = {
    ..HudTelemetry::empty(),
    fps: 60,
    player_pos: { x: far_x, y: 24, z: far_z },
    target_pos: Some({ x: 2147483656L, y: 23, z: -1600L }),
    target_name: "Stone",
    has_destination: true,
    destination_bearing_rad: 0.785,
  }
  // Initial update marks dirty
  assert_true(hud.update_frame(vm1, tel1) != 0)
  // Identical second frame produces ZERO dirty bits (steady-state zero DOM churn)
  assert_eq(hud.update_frame(vm1, tel1), 0)

  // Verify VDOM tree contains full 64-bit coords, zero innerHTML, and passes Jenevelle HTML sanitizer
  let tree1 = hud.view_hud()
  assert_eq(verify_vnode_no_inner_html(tree1), true)
  let html1 = match @jenevelle.render_vnode_to_html(tree1) {
    Ok(h) => h
    Err(_) => abort("safe html render failed")
  }
  assert_true(html1.contains("9007199254740993, 24, -9007199254740993"))
  assert_true(html1.contains("Stone (2147483656, 23, -1600)"))
  assert_true(html1.contains("0.79rad"))
  assert_false(html1.contains("onclick"))

  // Opening Chest modal activates Kit Dialog + FocusTrap and renders 64-bit chest coordinates
  let vm_chest = mk_sample_vm(@ui_vm.Chest, 18, 1)
  let tel_chest : HudTelemetry = {
    ..tel1,
    chest_pos_64: Some({ x: 2147483656L, y: 24, z: -1600L }),
  }
  assert_true(hud.update_frame(vm_chest, tel_chest) != 0)
  assert_true(hud.active_dialog() is Some(_))
  let tree_chest = hud.view_hud()
  assert_eq(verify_vnode_no_inner_html(tree_chest), true)
  let html_chest = match @jenevelle.render_vnode_to_html(tree_chest) {
    Ok(h) => h
    Err(_) => abort("chest html render failed")
  }
  assert_true(html_chest.contains("Chest (2147483656, 24, -1600)"))
  assert_true(html_chest.contains("role=\"dialog\""))
}
