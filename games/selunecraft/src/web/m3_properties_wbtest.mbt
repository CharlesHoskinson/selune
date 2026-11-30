///|
/// Seeded Property Tests & Controlled Negative Controls (`ASSURANCE.md` §2.4, §2.7, §2.9).
/// Seed: `20261129UL`. Exercises pure formal contracts, storage fault rollback,
/// item/loot conservation, durability repair bounds, and save/load round-trips.

///|
const PROP_SEED : UInt64 = 20261129UL

///|
test "seeded properties (seed=20261129): formal contracts preserve conservation, bounds, and exclusivity across 64 trials" {
  let rng = @world.Xorshift64::new(PROP_SEED)
  for _ in 0..<64 {
    // 1. Loot pool queue + drain conservation (`SCG-003`)
    let produced = 1 + rng.next_int(16)
    let free_slots = rng.next_int(20)
    let pending_before = rng.next_int(64)
    let (placed, pending_after) = @formal_kernels.loot_pool_queue_step(
      produced, free_slots, pending_before,
    )
    assert_eq(placed + pending_after, produced + pending_before)
    assert_true(placed <= free_slots && placed <= produced)
    let freed = rng.next_int(32)
    let (drained, rem_pending) = @formal_kernels.loot_pool_drain_step(
      pending_after, freed,
    )
    assert_eq(drained + rem_pending, pending_after)
    assert_true(drained <= freed)

    // 2. A/B slot commit rollback safety (`SCG-001`)
    let abuf = rng.next_int(2)
    let arev = rng.next_int(1000)
    let stage_ok = rng.next_int(2)
    let index_ok = rng.next_int(2)
    let raced = rng.next_int(2)
    let (committed, nbuf, nrev) = @formal_kernels.slot_ab_commit_step(
      abuf, arev, stage_ok, index_ok, raced,
    )
    if stage_ok == 1 && index_ok == 1 && raced == 0 {
      assert_eq(committed, 1)
      assert_eq(nbuf, 1 - abuf)
      assert_eq(nrev, arev + 1)
    } else {
      assert_eq(committed, 0)
      assert_eq(nbuf, abuf)
      assert_eq(nrev, arev)
    }

    // 3. Shrine workshop repair bounds & exact material consumption (`SCG-016`)
    let restored = rng.next_int(2)
    let max_d = 60 + rng.next_int(1500)
    let cur_d = 1 + rng.next_int(max_d)
    let restore = 10 + rng.next_int(400)
    let mat_avail = rng.next_int(16)
    let mat_cost = 1 + rng.next_int(4)
    let (ok, ndur, nmat) = @formal_kernels.shrine_repair_step(
      restored, cur_d, max_d, restore, mat_avail, mat_cost,
    )
    assert_true(ndur >= cur_d && ndur <= max_d)
    if ok == 1 {
      assert_eq(nmat, mat_avail - mat_cost)
    } else {
      assert_eq(ndur, cur_d)
      assert_eq(nmat, mat_avail)
    }

    // 4. Combat vs mining exclusivity (`SCG-012`)
    let press = rng.next_int(2)
    let plock = rng.next_int(2)
    let in_arc = rng.next_int(2)
    let invuln = rng.next_int(2)
    let (nlock, mine_ok, glance) = @formal_kernels.combat_mining_dispatch(
      press, plock, in_arc, invuln,
    )
    assert_true(nlock + mine_ok <= 1)
    if press == 1 && plock == 0 && in_arc == 1 && invuln == 1 {
      assert_eq(nlock, 1)
      assert_eq(mine_ok, 0)
      assert_eq(glance, 1)
    }

    // 5. Discovery claim idempotence (`SCG-014`)
    let already = rng.next_int(2)
    let total = rng.next_int(10)
    let (granted, nclaimed, ntotal) = @formal_kernels.discovery_claim_step(
      already, total,
    )
    assert_eq(ntotal, total + granted)
    assert_eq(nclaimed, 1)
    if already == 1 {
      assert_eq(granted, 0)
    }

    // 6. Starroot moonrise monotone bounded growth (`SCG-011`)
    let stg = rng.next_int(4)
    let wat = rng.next_int(2)
    let moon = rng.next_int(2)
    let nstg = @formal_kernels.starroot_moonrise_step(stg, wat, moon)
    assert_true(nstg >= stg && nstg <= 3 && nstg - stg <= 1)

    // 7. Door placement validity across valid and extreme coordinates (`SCG-017`, `M3`)
    let fs = rng.next_int(2)
    let lo = rng.next_int(2)
    let uo = rng.next_int(2)
    let wh = 4 + rng.next_int(128)
    let y = rng.next_int(wh + 4) - 2
    let d_ok = @formal_kernels.door_placement_valid(fs, lo, uo, y, wh)
    let expected = if fs == 1 && lo == 1 && uo == 1 && y >= 1 && y < wh - 1 {
      1
    } else {
      0
    }
    assert_eq(d_ok, expected)
  }
  // Machine-int boundary check (`M3`): y = INT32_MAX must return 0 cleanly without overflow!
  assert_eq(@formal_kernels.door_placement_valid(1, 1, 1, 2147483647, 48), 0)
  assert_eq(@formal_kernels.door_placement_valid(1, 1, 1, 0, 48), 0)
  assert_eq(@formal_kernels.door_placement_valid(1, 1, 1, 46, 48), 1)
  assert_eq(@formal_kernels.door_placement_valid(1, 1, 1, 47, 48), 0)

  // Exhaustive 16-state check of strengthened `combat_mining_dispatch` (`SCG-012`, `H5`)
  for press in 0..<=1 {
    for plock in 0..<=1 {
      for in_arc in 0..<=1 {
        for invuln in 0..<=1 {
          let (nlock, mine_ok, glance) = @formal_kernels.combat_mining_dispatch(
            press, plock, in_arc, invuln,
          )
          if press == 0 {
            assert_eq((nlock, mine_ok, glance), (0, 0, 0))
          } else if plock == 1 {
            assert_eq((nlock, mine_ok, glance), (1, 0, 0))
          } else if in_arc == 1 && invuln == 1 {
            assert_eq((nlock, mine_ok, glance), (1, 0, 1))
          } else if in_arc == 1 && invuln == 0 {
            assert_eq((nlock, mine_ok, glance), (1, 0, 0))
          } else {
            assert_eq((nlock, mine_ok, glance), (0, 1, 0))
          }
        }
      }
    }
  }
}

///|
test "H5: EntityWorld loot queue and drain follow proved formal_kernels outputs at every capacity boundary" {
  for free_slots in [0, 1, 2, 5] {
    let ew = @entities.EntityWorld::new(42UL)
    let fill = @entities.MAX_ITEMS - free_slots
    for i in 0..<fill {
      let fx = 10.0 + (i % 16).to_double()
      let fz = 10.0 + (i / 16).to_double()
      let _ = ew.restore_item(Dirt, 64, 0, fx, 22.0, fz, 0)
    }
    let drops : Array[@survival.ItemDrop] = [
      { item: RawGlowMutton, count: 1, durability: 0, x: 80.0, y: 22.0, z: 80.0 },
      { item: GlowWool, count: 1, durability: 0, x: 80.0, y: 22.0, z: 80.0 },
      { item: Coal, count: 2, durability: 0, x: 80.0, y: 22.0, z: 80.0 },
    ]
    let (exp_spawn, exp_pend) = @formal_kernels.loot_pool_queue_step(
      drops.length(),
      free_slots,
      0,
    )
    let queued = ew.spawn_drops_or_queue(drops)
    assert_eq(queued, exp_pend)
    assert_eq(ew.pending_loot.length(), exp_pend)
    assert_eq(ew.item_count, fill + exp_spawn)
    // Now free 2 slots and verify `drain_pending_loot` matches `loot_pool_drain_step`
    let to_free = ew.item_count.min(2)
    let mut freed = 0
    for i in 0..<@entities.MAX_ITEMS {
      if freed >= to_free {
        break
      }
      if ew.items[i] is Some(_) {
        ew.items[i] = None
        ew.item_count = ew.item_count - 1
        freed = freed + 1
      }
    }
    let free_now = @entities.MAX_ITEMS - ew.item_count
    let pend_now = ew.pending_loot.length()
    let (exp_drained, exp_rem) = @formal_kernels.loot_pool_drain_step(
      pend_now, free_now,
    )
    let drained = ew.drain_pending_loot()
    assert_eq(drained, exp_drained)
    assert_eq(ew.pending_loot.length(), exp_rem)
  }
}

///|
test "seeded state-machine trace (seed=20261129): multi-world storage fault rollback & cross-reload determinism" {
  let mock = @browser.MockStorage::new()
  let port : @browser.StoragePort = Mock(mock)
  let _ = mc_new_world_with_journey(0, 1337, 0, 0)
  let st = get_or_init_state()
  let h0 = st.world.world_hash()
  let wid = st.world_id
  // Initial clean save succeeds (rev 1)
  match save_active_world_to_port(port) {
    Saved(rev) => assert_eq(rev, 1)
    _ => fail("initial save must succeed")
  }
  // Inject QuotaExceededError on next write after mutating world -> must roll back and keep rev 1 readable!
  let _ = st.world.set_block(55, 25, 55, @world.BLOCK_MARBLE)
  mock.fault = QuotaExceeded
  match save_active_world_to_port(port) {
    QuotaError(_) => ()
    _ => fail("expected QuotaError on injected storage fault")
  }
  // Verify stored payload still loads cleanly to the prior rev-1 world hash `h0`!
  let restored_payload = match read_world_slot_payload(port, wid) {
    Some(p) => p
    None => fail("previous committed slot must remain readable after failed write")
  }
  assert_true(mc_load(restored_payload) != 0)
  assert_eq(get_or_init_state().world.world_hash(), h0)
}
