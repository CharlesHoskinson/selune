///|
/// Whitebox tests for Owner Privilege Boundary (`SRC-003`), Tmpfs Mount/Resize
/// Planning (`SRC-004`), and Deterministic Setup Artifacts + Reversible User Hook
/// Install/Unlink (`SRC-010`).

///|
fn priv_test_make_dir(tag : String) -> String {
  let root = "/tmp/ds_cell03_test_" +
    tag +
    "_" +
    getpid().to_string() +
    "_" +
    clock_monotonic_ns().to_string()
  let _ = mkdir_p(root, mode=0o700).unwrap()
  root
}

///|
fn priv_test_cleanup_dir(dir : String) -> Unit {
  if dir.has_prefix("/tmp/ds_cell03_test_") {
    ignore(run_argv(["rm", "-rf", dir]))
  }
}

///|
fn priv_test_sample_tmpfs_stat(
  total_bytes : Int64,
  used_bytes : Int64,
  total_inodes : Int64,
  used_inodes : Int64,
  dev_id : Int64,
) -> MountStat {
  {
    total_bytes,
    free_bytes: total_bytes - used_bytes,
    used_bytes,
    total_inodes,
    free_inodes: total_inodes - used_inodes,
    used_inodes,
    fs_magic: TMPFS_MAGIC,
    dev_id,
    is_tmpfs: true,
  }
}

///|
test "src003_owner_ack_valid_dispatch_and_canonical_binding" {
  let disp = PrivilegeDispatcher::new("owner-secret-key-v1").unwrap()
  let actions : Array[(PrivilegedAction, Int64, SwapPolicy, String)] = [
    (SetupMount, 16L * GIB, NoSwap, "n-setup-1"),
    (ResizeMount, 24L * GIB, NoSwap, "n-resize-2"),
    (TeardownMount, 0L, NoSwap, "n-teardown-3"),
    (ForceFlush, 0L, NoSwap, "n-flush-4"),
    (OverrideSwap, 16L * GIB, OwnerApprovedSwap, "n-swap-5"),
  ]
  let mut effect_calls = 0
  for item in actions {
    let (action, sz, swap_pol, nonce) = item
    let ack = disp.issue_owner_ack(
      action,
      "/mnt/ai-scratch",
      sz,
      swap_pol,
      nonce,
      50_000L,
    ).unwrap()
    assert_true(verify_owner_ack_signature("owner-secret-key-v1", ack))
    assert_false(verify_owner_ack_signature("wrong-key", ack))
    let req : PrivilegedRequest = {
      actor: Owner,
      action,
      mount_path: "/mnt/ai-scratch",
      size_bytes: sz,
      swap_policy: swap_pol,
      reason: "owner approved test",
    }
    let res = disp.dispatch(req, Some(ack), 49_999L, fn(auth) {
      effect_calls = effect_calls + 1
      Ok(auth)
    })
    let auth = res.unwrap()
    assert_eq(auth.action, action)
    assert_eq(auth.mount_path, "/mnt/ai-scratch")
    assert_eq(auth.size_bytes, sz)
    assert_eq(auth.swap_policy, swap_pol)
    assert_eq(auth.nonce, nonce)
    assert_eq(auth.verified_at_boottime_ms, 49_999L)
    assert_eq(auth.ack_digest_hex.length(), 64)
    assert_true(disp.is_nonce_consumed(nonce))
  }
  assert_eq(effect_calls, 5)
  assert_eq(disp.consumed_nonce_count(), 5)

  // Length-prefixed canonical tuple prevents delimiter smuggling.
  let p1 = canonical_owner_ack_payload(SetupMount, "/mnt/a|10", 20L, NoSwap, "n1", 100L)
  let p2 = canonical_owner_ack_payload(SetupMount, "/mnt/a", 10L, NoSwap, "20|n1", 100L)
  assert_not_eq(p1, p2)
}

///|
test "src003_agent_role_always_refused_with_preview_never_executes_effect" {
  let disp = PrivilegeDispatcher::new("owner-secret-key-v2").unwrap()
  let all_actions : Array[PrivilegedAction] = [
    SetupMount,
    ResizeMount,
    TeardownMount,
    ForceFlush,
    OverrideSwap,
  ]
  let mut effect_calls = 0
  for i = 0; i < all_actions.length(); i = i + 1 {
    let act = all_actions[i]
    let nonce = "agent-attempt-" + i.to_string()
    let valid_owner_ack = disp.issue_owner_ack(
      act,
      "/mnt/ai-scratch",
      16L * GIB,
      NoSwap,
      nonce,
      90_000L,
    ).unwrap()
    let req : PrivilegedRequest = {
      actor: Agent,
      action: act,
      mount_path: "/mnt/ai-scratch",
      size_bytes: 16L * GIB,
      swap_policy: NoSwap,
      reason: "agent requested mount mutation",
    }
    // Refused without ack
    let r_none = disp.dispatch(req, None, 10_000L, fn(_) {
      effect_calls = effect_calls + 1
      Ok(())
    })
    match r_none {
      Err(OwnerActionRequired(msg)) => {
        assert_true(msg.contains("\"status\":\"owner_action_required\""))
        assert_true(msg.contains("\"host_effect_executed\":false"))
        assert_true(msg.contains("\"requires_owner_ack\":true"))
        assert_true(msg.contains(act.label()))
        assert_true(msg.contains("/mnt/ai-scratch"))
      }
      _ => fail("expected OwnerActionRequired for agent without ack")
    }
    // STILL refused even if an agent passes a valid owner-signed ack!
    let r_with_ack = disp.dispatch(req, Some(valid_owner_ack), 10_000L, fn(_) {
      effect_calls = effect_calls + 1
      Ok(())
    })
    match r_with_ack {
      Err(OwnerActionRequired(msg)) => {
        assert_true(msg.contains("\"host_effect_executed\":false"))
        assert_true(msg.contains("\"suggested_owner_command\""))
      }
      _ => fail("expected OwnerActionRequired for agent even with ack")
    }
    assert_false(disp.is_nonce_consumed(nonce))
  }
  assert_eq(effect_calls, 0)
  assert_eq(disp.consumed_nonce_count(), 0)

  // Owner without ack also gets structured OwnerActionRequired preview.
  let owner_no_ack : PrivilegedRequest = {
    actor: Owner,
    action: ResizeMount,
    mount_path: "/mnt/ai-scratch",
    size_bytes: 20L * GIB,
    swap_policy: NoSwap,
    reason: "preview before signing",
  }
  match disp.authorize_and_consume(owner_no_ack, None, 10_000L) {
    Err(OwnerActionRequired(msg)) =>
      assert_true(msg.contains("selune ramdisk resize --mount /mnt/ai-scratch"))
    _ => fail("expected OwnerActionRequired when owner ack is None")
  }
}

///|
test "src003_mismatched_params_tampered_expired_and_replayed_acks_denied" {
  let disp = PrivilegeDispatcher::new("owner-secret-key-v3").unwrap()
  let ack = disp.issue_owner_ack(
    ResizeMount,
    "/mnt/ai-scratch",
    16L * GIB,
    NoSwap,
    "nonce-unique-1",
    20_000L,
  ).unwrap()
  let mut effect_calls = 0

  // 1. Mismatched size_bytes (SRC-003 scenario: Owner acks)
  let bad_size_req : PrivilegedRequest = {
    actor: Owner,
    action: ResizeMount,
    mount_path: "/mnt/ai-scratch",
    size_bytes: 24L * GIB,
    swap_policy: NoSwap,
    reason: "reused for different size",
  }
  match disp.dispatch(bad_size_req, Some(ack), 10_000L, fn(_) {
    effect_calls = effect_calls + 1
    Ok(())
  }) {
    Err(AuthorizationDenied(m)) => assert_true(m.contains("size_bytes mismatch"))
    _ => fail("expected AuthorizationDenied on size mismatch")
  }

  // 2. Mismatched mount_path
  let bad_path_req : PrivilegedRequest = {
    actor: Owner,
    action: ResizeMount,
    mount_path: "/mnt/other-scratch",
    size_bytes: 16L * GIB,
    swap_policy: NoSwap,
    reason: "reused for different mount",
  }
  match disp.dispatch(bad_path_req, Some(ack), 10_000L, fn(_) {
    effect_calls = effect_calls + 1
    Ok(())
  }) {
    Err(AuthorizationDenied(m)) => assert_true(m.contains("mount_path mismatch"))
    _ => fail("expected AuthorizationDenied on mount_path mismatch")
  }

  // 3. Mismatched action
  let bad_action_req : PrivilegedRequest = {
    actor: Owner,
    action: TeardownMount,
    mount_path: "/mnt/ai-scratch",
    size_bytes: 16L * GIB,
    swap_policy: NoSwap,
    reason: "reused for different action",
  }
  match disp.dispatch(bad_action_req, Some(ack), 10_000L, fn(_) {
    effect_calls = effect_calls + 1
    Ok(())
  }) {
    Err(AuthorizationDenied(m)) => assert_true(m.contains("action mismatch"))
    _ => fail("expected AuthorizationDenied on action mismatch")
  }

  // 4. Mismatched swap_policy
  let bad_swap_req : PrivilegedRequest = {
    actor: Owner,
    action: ResizeMount,
    mount_path: "/mnt/ai-scratch",
    size_bytes: 16L * GIB,
    swap_policy: OwnerApprovedSwap,
    reason: "reused for swap escalation",
  }
  match disp.dispatch(bad_swap_req, Some(ack), 10_000L, fn(_) {
    effect_calls = effect_calls + 1
    Ok(())
  }) {
    Err(AuthorizationDenied(m)) => assert_true(m.contains("swap_policy mismatch"))
    _ => fail("expected AuthorizationDenied on swap_policy mismatch")
  }

  // 5. Tampered signature
  let tampered_sig : OwnerAck = {
    ..ack,
    signature_hex: "0000000000000000000000000000000000000000000000000000000000000000",
  }
  let valid_req : PrivilegedRequest = {
    actor: Owner,
    action: ResizeMount,
    mount_path: "/mnt/ai-scratch",
    size_bytes: 16L * GIB,
    swap_policy: NoSwap,
    reason: "legit resize",
  }
  match disp.dispatch(valid_req, Some(tampered_sig), 10_000L, fn(_) {
    effect_calls = effect_calls + 1
    Ok(())
  }) {
    Err(AuthorizationDenied(m)) => assert_true(m.contains("signature"))
    _ => fail("expected AuthorizationDenied on tampered signature")
  }

  // 6. Tampered field inside ack struct (forged size_bytes without valid HMAC)
  let forged_ack : OwnerAck = { ..ack, size_bytes: 24L * GIB }
  match disp.dispatch(bad_size_req, Some(forged_ack), 10_000L, fn(_) {
    effect_calls = effect_calls + 1
    Ok(())
  }) {
    Err(AuthorizationDenied(m)) => assert_true(m.contains("signature"))
    _ => fail("expected AuthorizationDenied on forged ack field")
  }

  // 7. Ack signed by a different key
  let foreign_ack = sign_owner_ack(
    "different-key",
    ResizeMount,
    "/mnt/ai-scratch",
    16L * GIB,
    NoSwap,
    "nonce-unique-1",
    20_000L,
  ).unwrap()
  match disp.dispatch(valid_req, Some(foreign_ack), 10_000L, fn(_) {
    effect_calls = effect_calls + 1
    Ok(())
  }) {
    Err(AuthorizationDenied(_)) => ()
    _ => fail("expected AuthorizationDenied for foreign key ack")
  }

  // 8. Expired ack (at exact inclusive boundary AND past expiry AND negative clock)
  match disp.dispatch(valid_req, Some(ack), 20_000L, fn(_) {
    effect_calls = effect_calls + 1
    Ok(())
  }) {
    Err(AuthorizationDenied(m)) => assert_true(m.contains("expired"))
    _ => fail("expected AuthorizationDenied at exact expiry boundary")
  }
  match disp.dispatch(valid_req, Some(ack), 25_000L, fn(_) {
    effect_calls = effect_calls + 1
    Ok(())
  }) {
    Err(AuthorizationDenied(m)) => assert_true(m.contains("expired"))
    _ => fail("expected AuthorizationDenied past expiry")
  }
  match disp.dispatch(valid_req, Some(ack), -1L, fn(_) {
    effect_calls = effect_calls + 1
    Ok(())
  }) {
    Err(AuthorizationDenied(_)) => ()
    _ => fail("expected AuthorizationDenied for negative boottime")
  }
  // None of the rejected attempts ran effects or polluted consumed_nonces.
  assert_eq(effect_calls, 0)
  assert_false(disp.is_nonce_consumed("nonce-unique-1"))

  // 9. Valid first use succeeds and consumes nonce
  let first_ok = disp.dispatch(valid_req, Some(ack), 19_999L, fn(_) {
    effect_calls = effect_calls + 1
    Ok("applied")
  })
  assert_eq(first_ok, Ok("applied"))
  assert_eq(effect_calls, 1)
  assert_true(disp.is_nonce_consumed("nonce-unique-1"))

  // 10. Replay of identical ack BEFORE expiry is denied before effect!
  match disp.dispatch(valid_req, Some(ack), 19_999L, fn(_) {
    effect_calls = effect_calls + 1
    Ok("replayed")
  }) {
    Err(AuthorizationDenied(m)) => assert_true(m.contains("replay"))
    _ => fail("expected AuthorizationDenied on replayed nonce")
  }
  assert_eq(effect_calls, 1)

  // 11. Newly signed ack attempting to reuse the consumed nonce is also denied!
  let reused_nonce_ack = disp.issue_owner_ack(
    TeardownMount,
    "/mnt/ai-scratch",
    0L,
    NoSwap,
    "nonce-unique-1",
    50_000L,
  ).unwrap()
  let teardown_req : PrivilegedRequest = {
    actor: Owner,
    action: TeardownMount,
    mount_path: "/mnt/ai-scratch",
    size_bytes: 0L,
    swap_policy: NoSwap,
    reason: "reused nonce with fresh signature",
  }
  match disp.dispatch(teardown_req, Some(reused_nonce_ack), 19_999L, fn(_) {
    effect_calls = effect_calls + 1
    Ok("replayed")
  }) {
    Err(AuthorizationDenied(m)) => assert_true(m.contains("replay"))
    _ => fail("expected AuthorizationDenied when reusing consumed nonce")
  }
  assert_eq(effect_calls, 1)
}

///|
test "src003_input_validation_on_dispatcher_and_sign_owner_ack" {
  match PrivilegeDispatcher::new("") {
    Err(InvalidInput(_)) => ()
    _ => fail("empty signing key must be rejected")
  }
  match sign_owner_ack("", SetupMount, "/mnt/ai-scratch", GIB, NoSwap, "n1", 10L) {
    Err(InvalidInput(_)) => ()
    _ => fail("empty key must be rejected")
  }
  match sign_owner_ack("k", SetupMount, "relative/path", GIB, NoSwap, "n1", 10L) {
    Err(InvalidInput(_)) => ()
    _ => fail("relative path must be rejected")
  }
  match sign_owner_ack("k", SetupMount, "/mnt/../etc", GIB, NoSwap, "n1", 10L) {
    Err(InvalidInput(_)) => ()
    _ => fail("dotdot path must be rejected")
  }
  match sign_owner_ack("k", SetupMount, "/mnt/ai-scratch", -1L, NoSwap, "n1", 10L) {
    Err(InvalidInput(_)) => ()
    _ => fail("negative size must be rejected")
  }
  match sign_owner_ack("k", SetupMount, "/mnt/ai-scratch", GIB, NoSwap, "", 10L) {
    Err(InvalidInput(_)) => ()
    _ => fail("empty nonce must be rejected")
  }
  match sign_owner_ack("k", SetupMount, "/mnt/ai-scratch", GIB, NoSwap, "n1", 0L) {
    Err(InvalidInput(_)) => ()
    _ => fail("non-positive expiry must be rejected")
  }
}

///|
test "src004_default_mount_sizing_across_host_ram_profiles" {
  // Invalid non-positive memory
  match compute_default_mount_bytes(0L) {
    Err(InvalidInput(_)) => ()
    _ => fail("0 bytes must fail with InvalidInput")
  }
  match compute_default_mount_bytes(-16L * GIB) {
    Err(InvalidInput(_)) => ()
    _ => fail("negative bytes must fail with InvalidInput")
  }
  // Tiny hosts where floor(30% MemTotal in GiB) < 1 GiB must be refused
  match compute_default_mount_bytes(1L * GIB) {
    Err(UnsupportedOperation(_)) => ()
    _ => fail("1 GiB host must be refused")
  }
  match compute_default_mount_bytes(2L * GIB) {
    Err(UnsupportedOperation(_)) => ()
    _ => fail("2 GiB host must be refused")
  }
  match compute_default_mount_bytes(3L * GIB) {
    Err(UnsupportedOperation(_)) => ()
    _ => fail("3 GiB host (0.9 GiB at 30%) must be refused")
  }
  // Supported RAM profiles: min(32 GiB, floor(30% MemTotal in GiB))
  // 3.4 GiB -> 1.02 GiB -> 1 GiB
  assert_eq(compute_default_mount_bytes(3_650_722_202L), Ok(1L * GIB))
  assert_eq(compute_default_mount_bytes(4L * GIB), Ok(1L * GIB))
  assert_eq(compute_default_mount_bytes(8L * GIB), Ok(2L * GIB))
  assert_eq(compute_default_mount_bytes(16L * GIB), Ok(4L * GIB))
  assert_eq(compute_default_mount_bytes(32L * GIB), Ok(9L * GIB))
  assert_eq(compute_default_mount_bytes(64L * GIB), Ok(19L * GIB))
  assert_eq(compute_default_mount_bytes(96L * GIB), Ok(28L * GIB))
  assert_eq(compute_default_mount_bytes(106L * GIB), Ok(31L * GIB))
  assert_eq(compute_default_mount_bytes(107L * GIB), Ok(32L * GIB))
  // 120 GiB unified-memory laptop (muninn): capped at 32 GiB
  assert_eq(compute_default_mount_bytes(120L * GIB), Ok(32L * GIB))
  assert_eq(compute_default_mount_bytes(128L * GIB), Ok(32L * GIB))
  // 4 TiB server: overflow-safe cap at 32 GiB
  assert_eq(compute_default_mount_bytes(4096L * GIB), Ok(32L * GIB))
}

///|
test "src004_plan_tmpfs_setup_enforces_noswap_and_bounds" {
  let mem_120g = 120L * GIB
  // Default setup: 32 GiB + noswap
  let def_plan = plan_tmpfs_setup("/mnt/ai-scratch", mem_120g).unwrap()
  assert_eq(def_plan.size_bytes, 32L * GIB)
  assert_eq(def_plan.default_ceiling_bytes, 32L * GIB)
  assert_eq(def_plan.swap_policy, NoSwap)
  assert_false(def_plan.uses_override)
  assert_true(def_plan.mount_options.contains(",noswap"))
  assert_true(def_plan.mount_options.contains("size=" + (32L * GIB).to_string()))
  assert_eq(def_plan.mount_argv[0], "mount")
  assert_eq(def_plan.mount_argv[6], "/mnt/ai-scratch")

  // Swap policy without explicit owner_approved_swap is rejected!
  match plan_tmpfs_setup(
    "/mnt/ai-scratch",
    mem_120g,
    swap_policy=OwnerApprovedSwap,
    owner_approved_swap=false,
  ) {
    Err(AuthorizationDenied(_)) => ()
    _ => fail("unapproved swap policy must be rejected")
  }

  // Explicit owner-approved swap omits noswap
  let swap_plan = plan_tmpfs_setup(
    "/mnt/ai-scratch",
    mem_120g,
    requested_bytes=Some(16L * GIB),
    swap_policy=OwnerApprovedSwap,
    owner_approved_swap=true,
  ).unwrap()
  assert_eq(swap_plan.swap_policy, OwnerApprovedSwap)
  assert_false(swap_plan.mount_options.contains("noswap"))

  // Above ceiling without override rejected; with override accepted; >= MemTotal rejected
  match plan_tmpfs_setup(
    "/mnt/ai-scratch",
    mem_120g,
    requested_bytes=Some(48L * GIB),
    approved_size_override=false,
  ) {
    Err(CapacityExceeded(_)) => ()
    _ => fail("above ceiling without override must fail")
  }
  let override_plan = plan_tmpfs_setup(
    "/mnt/ai-scratch",
    mem_120g,
    requested_bytes=Some(48L * GIB),
    approved_size_override=true,
  ).unwrap()
  assert_eq(override_plan.size_bytes, 48L * GIB)
  assert_true(override_plan.uses_override)
  match plan_tmpfs_setup(
    "/mnt/ai-scratch",
    mem_120g,
    requested_bytes=Some(120L * GIB),
    approved_size_override=true,
  ) {
    Err(CapacityExceeded(_)) => ()
    _ => fail("size >= MemTotal must fail even with override")
  }

  // Bad mount paths rejected
  match plan_tmpfs_setup("/", mem_120g) {
    Err(InvalidInput(_)) => ()
    _ => fail("root mount path must be rejected")
  }
  match plan_tmpfs_setup("/mnt/ai,noswap", mem_120g) {
    Err(InvalidInput(_)) => ()
    _ => fail("mount option injection via comma must be rejected")
  }
}

///|
test "src004_plan_tmpfs_resize_identity_shrink_guard_and_swap_compat" {
  let mem_120g = 120L * GIB
  let stat = priv_test_sample_tmpfs_stat(
    16L * GIB,
    6L * GIB,
    200_000L,
    40_000L,
    42L,
  )

  // 1. Non-tmpfs magic rejected
  let btrfs_stat : MountStat = {
    ..stat,
    fs_magic: 0x9123683EL,
    is_tmpfs: false,
  }
  match plan_tmpfs_resize(btrfs_stat, 20L * GIB, mem_120g, false, 42L) {
    Err(MountInvalid(m)) => assert_true(m.contains("not tmpfs"))
    _ => fail("non-tmpfs mount must be rejected")
  }
  // Inconsistent is_tmpfs flag also rejected
  let bad_flag_stat : MountStat = { ..stat, is_tmpfs: false }
  match plan_tmpfs_resize(bad_flag_stat, 20L * GIB, mem_120g, false, 42L) {
    Err(MountInvalid(_)) => ()
    _ => fail("is_tmpfs=false must be rejected")
  }

  // 2. Mount identity (dev_id) mismatch rejected
  match plan_tmpfs_resize(stat, 20L * GIB, mem_120g, false, 99L) {
    Err(MountInvalid(m)) => assert_true(m.contains("identity mismatch"))
    _ => fail("mismatched dev_id must be rejected")
  }
  match plan_tmpfs_resize(stat, 20L * GIB, mem_120g, false, 0L) {
    Err(MountInvalid(_)) => ()
    _ => fail("zero expected_dev_id must be rejected")
  }

  // 3. Incompatible swap remount rejected in BOTH directions
  match plan_tmpfs_resize(
    stat,
    20L * GIB,
    mem_120g,
    false,
    42L,
    current_swap_policy=NoSwap,
    requested_swap_policy=OwnerApprovedSwap,
  ) {
    Err(UnsupportedOperation(m)) => assert_true(m.contains("incompatible swap remount"))
    _ => fail("noswap -> swap remount must be rejected")
  }
  match plan_tmpfs_resize(
    stat,
    20L * GIB,
    mem_120g,
    false,
    42L,
    current_swap_policy=OwnerApprovedSwap,
    requested_swap_policy=NoSwap,
  ) {
    Err(UnsupportedOperation(m)) => assert_true(m.contains("incompatible swap remount"))
    _ => fail("swap -> noswap remount must be rejected")
  }

  // 4. Byte shrink guard: <= used_bytes ALWAYS rejected, EVEN WITH override!
  match plan_tmpfs_resize(stat, 6L * GIB, mem_120g, false, 42L) {
    Err(CapacityExceeded(m)) => assert_true(m.contains("live byte usage"))
    _ => fail("shrink == used_bytes must fail")
  }
  match plan_tmpfs_resize(stat, 6L * GIB, mem_120g, true, 42L) {
    Err(CapacityExceeded(m)) => assert_true(m.contains("live byte usage"))
    _ => fail("shrink == used_bytes must fail EVEN WITH override")
  }
  match plan_tmpfs_resize(stat, 5L * GIB, mem_120g, true, 42L) {
    Err(CapacityExceeded(m)) => assert_true(m.contains("live byte usage"))
    _ => fail("shrink < used_bytes must fail EVEN WITH override")
  }

  // 5. Inode shrink guard: <= used_inodes ALWAYS rejected, EVEN WITH override!
  match plan_tmpfs_resize(
    stat,
    12L * GIB,
    mem_120g,
    true,
    42L,
    requested_inodes=Some(40_000L),
  ) {
    Err(CapacityExceeded(m)) => assert_true(m.contains("live inode usage"))
    _ => fail("shrink == used_inodes must fail EVEN WITH override")
  }
  match plan_tmpfs_resize(
    stat,
    12L * GIB,
    mem_120g,
    true,
    42L,
    requested_inodes=Some(39_999L),
  ) {
    Err(CapacityExceeded(m)) => assert_true(m.contains("live inode usage"))
    _ => fail("shrink < used_inodes must fail EVEN WITH override")
  }
  // 100% exhausted live inodes with requested_inodes=None also fails kernel guard!
  let full_inode_stat = priv_test_sample_tmpfs_stat(
    16L * GIB,
    6L * GIB,
    40_000L,
    40_000L,
    42L,
  )
  match plan_tmpfs_resize(full_inode_stat, 24L * GIB, mem_120g, true, 42L) {
    Err(CapacityExceeded(m)) => assert_true(m.contains("live inode usage"))
    _ => fail("100% full inodes without inode growth must be rejected")
  }

  // 6. Ceiling guard: above default ceiling requires approved_override
  match plan_tmpfs_resize(stat, 40L * GIB, mem_120g, false, 42L) {
    Err(CapacityExceeded(m)) => assert_true(m.contains("safe ceiling"))
    _ => fail("byte growth above ceiling without override must fail")
  }
  let grow_override = plan_tmpfs_resize(stat, 40L * GIB, mem_120g, true, 42L).unwrap()
  assert_eq(grow_override.requested_bytes, 40L * GIB)
  assert_true(grow_override.approved_override)
  assert_eq(grow_override.remount_options, "remount,size=" + (40L * GIB).to_string())

  // Inode ceiling guard
  let huge_inodes = 32L * GIB / 4096L + 1000L
  match plan_tmpfs_resize(
    stat,
    24L * GIB,
    mem_120g,
    false,
    42L,
    requested_inodes=Some(huge_inodes),
  ) {
    Err(CapacityExceeded(m)) => assert_true(m.contains("inode count exceeds"))
    _ => fail("inode growth above ceiling without override must fail")
  }
  let huge_inodes_ok = plan_tmpfs_resize(
    stat,
    24L * GIB,
    mem_120g,
    true,
    42L,
    requested_inodes=Some(huge_inodes),
  ).unwrap()
  assert_eq(huge_inodes_ok.requested_inodes, huge_inodes)

  // 7. Valid shrink strictly above live byte AND inode usage succeeds
  let safe_shrink = plan_tmpfs_resize(
    stat,
    8L * GIB,
    mem_120g,
    false,
    42L,
    requested_inodes=Some(50_000L),
  ).unwrap()
  assert_eq(safe_shrink.requested_bytes, 8L * GIB)
  assert_eq(safe_shrink.requested_inodes, 50_000L)
  assert_eq(
    safe_shrink.remount_options,
    "remount,size=" + (8L * GIB).to_string() + ",nr_inodes=50000",
  )
  assert_eq(
    safe_shrink.remount_argv,
    ["mount", "-o", safe_shrink.remount_options, "/mnt/ai-scratch"],
  )
}

///|
test "src010_systemd_escape_and_deterministic_render_setup_artifacts" {
  assert_eq(
    systemd_escape_mount_unit_name("/mnt/ai-scratch"),
    Ok("mnt-ai\\x2dscratch.mount"),
  )
  assert_eq(
    systemd_escape_mount_unit_name("/mnt/ram_01"),
    Ok("mnt-ram_01.mount"),
  )
  assert_eq(
    systemd_escape_mount_unit_name("/var/tmp/my.scratch-dir"),
    Ok("var-tmp-my.scratch\\x2ddir.mount"),
  )

  let cfg = default_setup_artifact_config(120L * GIB).unwrap()
  let b1 = render_setup_artifacts(cfg).unwrap()
  let b2 = render_setup_artifacts(cfg).unwrap()
  // Strict determinism
  assert_eq(b1, b2)
  assert_eq(b1.bundle_digest_hex, b2.bundle_digest_hex)
  assert_eq(b1.mount_unit_name, "mnt-ai\\x2dscratch.mount")
  assert_eq(b1.artifacts.length(), 4)

  // Verify exact systemd .mount unit
  let mount_art = b1.artifacts[0]
  assert_eq(mount_art.kind, "systemd_mount")
  assert_eq(mount_art.relative_path, "systemd/system/mnt-ai\\x2dscratch.mount")
  assert_true(mount_art.content.contains("What=tmpfs\n"))
  assert_true(mount_art.content.contains("Where=/mnt/ai-scratch\n"))
  assert_true(mount_art.content.contains("Type=tmpfs\n"))
  assert_true(mount_art.content.contains(",noswap\n"))
  assert_eq(mount_art.sha256, sha256_hex(mount_art.content))

  // Verify 15-min dreamscape-checkpoint.service & .timer
  let svc_art = b1.artifacts[1]
  assert_eq(svc_art.kind, "systemd_service")
  assert_eq(svc_art.relative_path, ".config/systemd/user/dreamscape-checkpoint.service")
  assert_true(
    svc_art.content.contains(
      "ExecStart=/usr/local/bin/selune ramdisk checkpoint --all --mount /mnt/ai-scratch",
    ),
  )
  let timer_art = b1.artifacts[2]
  assert_eq(timer_art.kind, "systemd_timer")
  assert_eq(timer_art.relative_path, ".config/systemd/user/dreamscape-checkpoint.timer")
  assert_true(timer_art.content.contains("OnBootSec=15min\n"))
  assert_true(timer_art.content.contains("OnUnitActiveSec=15min\n"))
  assert_true(timer_art.content.contains("Unit=dreamscape-checkpoint.service\n"))

  // Verify agent-env.sh hook preserves BOTH 80% block-AND-inode fallback!
  let hook_art = b1.artifacts[3]
  assert_eq(hook_art.kind, "agent_env_hook")
  assert_eq(hook_art.relative_path, ".config/ai-scratch/agent-env.sh")
  assert_true(hook_art.content.contains("df --output=pcent"))
  assert_true(hook_art.content.contains("df --output=ipcent"))
  assert_true(hook_art.content.contains("$bpct -ge 80"))
  assert_true(hook_art.content.contains("$ipct -ge 80"))
  assert_true(hook_art.content.contains("fstype != tmpfs"))
  assert_true(hook_art.content.contains("disk-governor/STOP"))

  // Verify selective profile rendering omits disabled profiles
  let selective_cfg : SetupArtifactConfig = {
    ..cfg,
    enable_checkpoint_timer: false,
    enable_shell_rc_hook: false,
  }
  let selective_bundle = render_setup_artifacts(selective_cfg).unwrap()
  assert_eq(selective_bundle.artifacts.length(), 2)
  assert_eq(selective_bundle.shell_hook_snippet, "")

  // Unapproved swap in artifact config is denied
  let bad_swap_cfg : SetupArtifactConfig = {
    ..cfg,
    swap_policy: OwnerApprovedSwap,
    owner_approved_swap: false,
  }
  match render_setup_artifacts(bad_swap_cfg) {
    Err(AuthorizationDenied(_)) => ()
    _ => fail("unapproved swap in render_setup_artifacts must fail")
  }

  // Preview directory write does not touch system units and lists exact files
  let preview_root = priv_test_make_dir("preview")
  defer priv_test_cleanup_dir(preview_root)
  let written = write_render_preview_dir(preview_root, b1).unwrap()
  assert_eq(written.length(), 5)
  assert_true(is_file(path_join(preview_root, "systemd/system/mnt-ai\\x2dscratch.mount")))
  assert_true(is_file(path_join(preview_root, ".config/ai-scratch/agent-env.sh")))
  assert_true(is_file(path_join(preview_root, "shell-hook-snippet.sh")))
}

///|
test "src010_reversible_install_and_unlink_preserves_unrelated_user_hooks" {
  let root = priv_test_make_dir("hooks")
  defer priv_test_cleanup_dir(root)
  let target_dir = path_join(root, "home")
  let backup_dir = path_join(root, "backup")
  let _ = mkdir_p(target_dir, mode=0o700).unwrap()

  // Seed unrelated pre-existing user hooks in .bashrc, agent-env.sh, and an
  // existing user checkpoint service file.
  let orig_bashrc = "# User shell hooks\nexport MY_CUSTOM_EDITOR=nvim\nalias gs='git status'\n"
  let orig_agent_env = "# Custom user scratch prelude\nexport MY_USER_SCRATCH_TAG=keep_me\n"
  let orig_svc = "# Pre-existing custom user checkpoint service\n[Unit]\nDescription=Custom\n"
  let _ = write_file_atomic(path_join(target_dir, ".bashrc"), orig_bashrc, mode=0o644).unwrap()
  let _ = write_file_atomic(
    path_join(target_dir, ".config/ai-scratch/agent-env.sh"),
    orig_agent_env,
    mode=0o644,
  ).unwrap()
  let _ = write_file_atomic(
    path_join(target_dir, ".config/systemd/user/dreamscape-checkpoint.service"),
    orig_svc,
    mode=0o644,
  ).unwrap()

  let cfg = default_setup_artifact_config(120L * GIB).unwrap()
  let bundle = render_setup_artifacts(cfg).unwrap()

  // Install hooks reversibly
  let receipt = install_user_hooks_reversible(target_dir, bundle, backup_dir).unwrap()
  // System .mount unit MUST be skipped (never written into user target_dir)
  assert_eq(receipt.skipped_system_units, ["systemd/system/mnt-ai\\x2dscratch.mount"])
  assert_false(
    path_exists(path_join(target_dir, "systemd/system/mnt-ai\\x2dscratch.mount")),
  )
  // Recoverable backup manifest and copies exist
  assert_true(is_file(receipt.backup_manifest_path))
  assert_eq(
    read_file_text(path_join(backup_dir, "files/.bashrc")).unwrap(),
    orig_bashrc,
  )
  assert_eq(
    read_file_text(path_join(backup_dir, "files/.config/ai-scratch/agent-env.sh")).unwrap(),
    orig_agent_env,
  )
  assert_eq(
    read_file_text(
      path_join(backup_dir, "files/.config/systemd/user/dreamscape-checkpoint.service"),
    ).unwrap(),
    orig_svc,
  )

  // Verify unrelated user hooks were preserved alongside managed blocks
  let installed_bashrc = read_file_text(path_join(target_dir, ".bashrc")).unwrap()
  assert_true(installed_bashrc.contains("export MY_CUSTOM_EDITOR=nvim"))
  assert_true(installed_bashrc.contains("alias gs='git status'"))
  assert_true(installed_bashrc.contains(MANAGED_HOOK_BEGIN))
  assert_true(installed_bashrc.contains(MANAGED_HOOK_END))
  assert_true(installed_bashrc.contains("agent-env.sh"))

  let installed_env = read_file_text(
    path_join(target_dir, ".config/ai-scratch/agent-env.sh"),
  ).unwrap()
  assert_true(installed_env.contains("export MY_USER_SCRATCH_TAG=keep_me"))
  assert_true(installed_env.contains(MANAGED_HOOK_BEGIN))
  assert_true(installed_env.contains("df --output=ipcent"))
  assert_true(installed_env.contains(MANAGED_HOOK_END))
  assert_true(
    is_file(path_join(target_dir, ".config/systemd/user/dreamscape-checkpoint.timer")),
  )

  // Re-install is idempotent (no duplicate managed blocks, original backup intact)
  let _ = install_user_hooks_reversible(target_dir, bundle, backup_dir).unwrap()
  assert_eq(
    read_file_text(path_join(target_dir, ".bashrc")).unwrap(),
    installed_bashrc,
  )
  assert_eq(
    read_file_text(path_join(backup_dir, "files/.bashrc")).unwrap(),
    orig_bashrc,
  )

  // User adds ANOTHER unrelated hook AFTER installation!
  let post_install_line = "export ADDED_AFTER_INSTALL=42\n"
  let _ = write_file_atomic(
    path_join(target_dir, ".bashrc"),
    installed_bashrc + post_install_line,
    mode=0o644,
  ).unwrap()

  // Unlink removes ONLY our managed blocks & newly created timer, preserving
  // BOTH pre-install and post-install user lines and restoring pre-existing svc.
  let unlink_res = unlink_user_hooks(target_dir, backup_dir).unwrap()
  assert_true(unlink_res.removed_files.contains(".config/systemd/user/dreamscape-checkpoint.timer"))
  assert_true(unlink_res.restored_files.contains(".config/systemd/user/dreamscape-checkpoint.service"))

  let unlinked_bashrc = read_file_text(path_join(target_dir, ".bashrc")).unwrap()
  assert_eq(unlinked_bashrc, orig_bashrc + post_install_line)
  assert_false(unlinked_bashrc.contains(MANAGED_HOOK_BEGIN))
  assert_false(unlinked_bashrc.contains(MANAGED_HOOK_END))

  let unlinked_env = read_file_text(
    path_join(target_dir, ".config/ai-scratch/agent-env.sh"),
  ).unwrap()
  assert_eq(unlinked_env, orig_agent_env)

  let restored_svc = read_file_text(
    path_join(target_dir, ".config/systemd/user/dreamscape-checkpoint.service"),
  ).unwrap()
  assert_eq(restored_svc, orig_svc)
  assert_false(
    path_exists(path_join(target_dir, ".config/systemd/user/dreamscape-checkpoint.timer")),
  )

  // Exact full backup restore rolls .bashrc back byte-for-byte to pre-install
  let _ = restore_user_hooks_from_backup(target_dir, backup_dir).unwrap()
  assert_eq(read_file_text(path_join(target_dir, ".bashrc")).unwrap(), orig_bashrc)
}

///|
test "src010_corrupted_markers_and_tampered_backup_fail_closed" {
  let root = priv_test_make_dir("corrupt")
  defer priv_test_cleanup_dir(root)
  let target_dir = path_join(root, "home")
  let backup_dir = path_join(root, "backup")
  let _ = mkdir_p(target_dir, mode=0o700).unwrap()

  // Unbalanced marker block in .bashrc fails BEFORE creating backup or writing anything
  let broken_rc = "export A=1\n" + MANAGED_HOOK_BEGIN + "\n# missing end\n"
  let _ = write_file_atomic(path_join(target_dir, ".bashrc"), broken_rc, mode=0o644).unwrap()
  let cfg = default_setup_artifact_config(120L * GIB).unwrap()
  let bundle = render_setup_artifacts(cfg).unwrap()

  match install_user_hooks_reversible(target_dir, bundle, backup_dir) {
    Err(CorruptStorage(_)) => ()
    _ => fail("corrupted managed marker block must fail closed")
  }
  // No partial writes happened!
  assert_false(path_exists(path_join(target_dir, ".config/ai-scratch/agent-env.sh")))
  assert_false(path_exists(path_join(backup_dir, "manifest.txt")))

  // Clean install, then tamper backup manifest -> unlink fails closed!
  let _ = write_file_atomic(path_join(target_dir, ".bashrc"), "export A=1\n", mode=0o644).unwrap()
  let receipt = install_user_hooks_reversible(target_dir, bundle, backup_dir).unwrap()
  let raw_m = read_file_text(receipt.backup_manifest_path).unwrap()
  let _ = write_file_atomic(
    receipt.backup_manifest_path,
    raw_m.replace(old="version=1", new="version=9"),
    mode=0o600,
  ).unwrap()
  match unlink_user_hooks(target_dir, backup_dir) {
    Err(CorruptStorage(m)) => assert_true(m.contains("checksum mismatch"))
    _ => fail("tampered backup manifest must fail closed")
  }
}

///|
test "src003_authorize_now_live_boottime_clock" {
  let disp = PrivilegeDispatcher::new("live-clock-key").unwrap()
  let now = clock_boottime_ms()
  assert_true(now > 0L)
  let req : PrivilegedRequest = {
    actor: Owner,
    action: SetupMount,
    mount_path: "/mnt/ai-scratch",
    size_bytes: 16L * GIB,
    swap_policy: NoSwap,
    reason: "live boottime check",
  }
  let expired_ack = disp.issue_owner_ack(
    SetupMount,
    "/mnt/ai-scratch",
    16L * GIB,
    NoSwap,
    "live-expired-1",
    1L,
  ).unwrap()
  match disp.authorize_now(req, Some(expired_ack)) {
    Err(AuthorizationDenied(m)) => assert_true(m.contains("expired"))
    _ => fail("past boottime ack must be denied by authorize_now")
  }
  let fresh_ack = disp.issue_owner_ack(
    SetupMount,
    "/mnt/ai-scratch",
    16L * GIB,
    NoSwap,
    "live-fresh-1",
    now + 60_000L,
  ).unwrap()
  let auth = disp.authorize_now(req, Some(fresh_ack)).unwrap()
  assert_eq(auth.nonce, "live-fresh-1")
  assert_true(disp.is_nonce_consumed("live-fresh-1"))
}

///|
test "src004_resize_and_setup_edge_cases_and_live_identity" {
  let mem_120g = 120L * GIB
  let stat = priv_test_sample_tmpfs_stat(16L * GIB, 4L * GIB, 100_000L, 1_000L, 77L)

  // Invalid setup inputs
  match plan_tmpfs_setup("/mnt/ai-scratch", mem_120g, owner_uid=-1) {
    Err(InvalidInput(_)) => ()
    _ => fail("negative owner_uid must fail")
  }
  match plan_tmpfs_setup("/mnt/ai-scratch", mem_120g, mode_octal="0888") {
    Err(InvalidInput(_)) => ()
    _ => fail("non-octal mode must fail")
  }
  match plan_tmpfs_setup("/mnt/ai-scratch", mem_120g, max_inodes=-5L) {
    Err(InvalidInput(_)) => ()
    _ => fail("negative max_inodes must fail")
  }

  // Invalid resize inputs
  match plan_tmpfs_resize(stat, 0L, mem_120g, false, 77L) {
    Err(InvalidInput(_)) => ()
    _ => fail("zero requested_bytes must fail")
  }
  match plan_tmpfs_resize(stat, 120L * GIB, mem_120g, true, 77L) {
    Err(CapacityExceeded(_)) => ()
    _ => fail("resize >= MemTotal must fail even with override")
  }
  match plan_tmpfs_resize(stat, 12L * GIB, mem_120g, false, 77L, requested_inodes=Some(0L)) {
    Err(InvalidInput(_)) => ()
    _ => fail("zero requested_inodes must fail")
  }
  match plan_tmpfs_resize(stat, 12L * GIB, 2L * GIB, false, 77L) {
    Err(UnsupportedOperation(_)) => ()
    _ => fail("resize on unsupported tiny host must fail")
  }
  let bad_stat : MountStat = { ..stat, used_bytes: -1L }
  match plan_tmpfs_resize(bad_stat, 12L * GIB, mem_120g, false, 77L) {
    Err(MountInvalid(_)) => ()
    _ => fail("negative used_bytes stat must fail")
  }

  // Live mount identity verification on nonexistent path fails cleanly
  match verify_live_mount_identity("/mnt/dreamscape-nonexistent-path-9999", 1L) {
    Err(MountInvalid(_)) => ()
    _ => fail("nonexistent mount path must fail with MountInvalid")
  }
  // If /tmp is tmpfs on this host, verify matching dev_id succeeds and mismatched fails
  match stat_mount("/tmp") {
    Ok(st) =>
      if st.is_tmpfs && st.dev_id > 0L {
        let verified = verify_live_mount_identity("/tmp", st.dev_id).unwrap()
        assert_eq(verified.dev_id, st.dev_id)
        match verify_live_mount_identity("/tmp", st.dev_id + 1L) {
          Err(MountInvalid(_)) => ()
          _ => fail("wrong expected_dev_id on live tmpfs must fail")
        }
      }
    Err(_) => ()
  }
}

///|
test "src010_rendered_agent_env_sh_syntax_and_80pct_block_inode_cutover" {
  let root = priv_test_make_dir("shellcheck")
  defer priv_test_cleanup_dir(root)
  let cfg = default_setup_artifact_config(120L * GIB).unwrap()
  let bundle = render_setup_artifacts(cfg).unwrap()
  let hook_path = path_join(root, "agent-env.sh")
  let mut hook_content = ""
  for art in bundle.artifacts {
    if art.kind == "agent_env_hook" {
      hook_content = art.content
    }
  }
  assert_true(hook_content.length() > 0)
  let _ = write_file_atomic(hook_path, hook_content, mode=0o644).unwrap()

  // Verify rendered agent-env.sh parses cleanly under bash -n
  let syn = run_argv(["bash", "-n", hook_path]).unwrap()
  assert_eq(syn.returncode, 0)

  // Execute rendered hook with mocked mountpoint/stat/df to prove 80% block-AND-inode fallback!
  let mock_bin = path_join(root, "mock_bin")
  let fake_mp = path_join(root, "fake_mp")
  let _ = mkdir_p(mock_bin, mode=0o700).unwrap()
  let _ = mkdir_p(fake_mp, mode=0o700).unwrap()
  let test_cfg : SetupArtifactConfig = { ..cfg, mount_path: fake_mp }
  let test_bundle = render_setup_artifacts(test_cfg).unwrap()
  let mut test_hook = ""
  for art in test_bundle.artifacts {
    if art.kind == "agent_env_hook" {
      test_hook = art.content
    }
  }
  let test_hook_path = path_join(root, "test-agent-env.sh")
  let _ = write_file_atomic(test_hook_path, test_hook, mode=0o644).unwrap()
  let _ = write_file_atomic(
    path_join(mock_bin, "mountpoint"),
    "#!/usr/bin/env bash\nexit 0\n",
    mode=0o755,
  ).unwrap()
  let _ = write_file_atomic(
    path_join(mock_bin, "stat"),
    "#!/usr/bin/env bash\necho \"${MOCK_FSTYPE:-tmpfs}\"\n",
    mode=0o755,
  ).unwrap()
  let _ = write_file_atomic(
    path_join(mock_bin, "df"),
    "#!/usr/bin/env bash\nif [[ \"$1\" == \"--output=ipcent\" ]]; then\n  echo 'IUse%'\n  echo \"${MOCK_IPCT:-10}%\"\nelse\n  echo 'Use%'\n  echo \"${MOCK_BPCT:-10}%\"\nfi\n",
    mode=0o755,
  ).unwrap()

  // Case 1: 79% blocks & 79% inodes -> activates tmpfs scratch
  let ok_run = run_argv([
    "bash",
    "-c",
    "export PATH=\"" + mock_bin + ":$PATH\" MOCK_FSTYPE=tmpfs MOCK_BPCT=79 MOCK_IPCT=79 HERDR_PANE_ID=p1; unset AI_SCRATCH_DIR TMPDIR; . \"" + test_hook_path + "\"; printf '%s|%s' \"${AI_SCRATCH_DIR:-NONE}\" \"${TMPDIR:-NONE}\"",
  ]).unwrap()
  assert_eq(ok_run.returncode, 0)
  assert_eq(ok_run.stdout, fake_mp + "|" + fake_mp + "/tmp/p1")

  // Case 2: 80% blocks, 10% inodes -> falls back (does NOT export AI_SCRATCH_DIR/TMPDIR)
  let blk_cut = run_argv([
    "bash",
    "-c",
    "export PATH=\"" + mock_bin + ":$PATH\" MOCK_FSTYPE=tmpfs MOCK_BPCT=80 MOCK_IPCT=10; unset AI_SCRATCH_DIR TMPDIR; . \"" + test_hook_path + "\"; printf '%s|%s' \"${AI_SCRATCH_DIR:-NONE}\" \"${TMPDIR:-NONE}\"",
  ]).unwrap()
  assert_eq(blk_cut.returncode, 0)
  assert_eq(blk_cut.stdout, "NONE|NONE")

  // Case 3: 10% blocks, 80% inodes -> falls back on inode cutover!
  let ino_cut = run_argv([
    "bash",
    "-c",
    "export PATH=\"" + mock_bin + ":$PATH\" MOCK_FSTYPE=tmpfs MOCK_BPCT=10 MOCK_IPCT=80; unset AI_SCRATCH_DIR TMPDIR; . \"" + test_hook_path + "\"; printf '%s|%s' \"${AI_SCRATCH_DIR:-NONE}\" \"${TMPDIR:-NONE}\"",
  ]).unwrap()
  assert_eq(ino_cut.returncode, 0)
  assert_eq(ino_cut.stdout, "NONE|NONE")

  // Case 4: non-tmpfs mount -> falls back!
  let non_tmpfs = run_argv([
    "bash",
    "-c",
    "export PATH=\"" + mock_bin + ":$PATH\" MOCK_FSTYPE=btrfs MOCK_BPCT=5 MOCK_IPCT=5; unset AI_SCRATCH_DIR TMPDIR; . \"" + test_hook_path + "\"; printf '%s|%s' \"${AI_SCRATCH_DIR:-NONE}\" \"${TMPDIR:-NONE}\"",
  ]).unwrap()
  assert_eq(non_tmpfs.returncode, 0)
  assert_eq(non_tmpfs.stdout, "NONE|NONE")
}

///|
test "src010_clean_install_middle_block_and_symlink_safety" {
  let root = priv_test_make_dir("clean_hooks")
  defer priv_test_cleanup_dir(root)
  let target_dir = path_join(root, "empty_home")
  let backup_dir = path_join(root, "backup")
  let _ = mkdir_p(target_dir, mode=0o700).unwrap()

  let cfg = default_setup_artifact_config(64L * GIB).unwrap()
  let bundle = render_setup_artifacts(cfg).unwrap()

  // Clean home directory install creates all 4 user files, then unlink removes all 4!
  let r1 = install_user_hooks_reversible(target_dir, bundle, backup_dir).unwrap()
  assert_eq(r1.created_files.length(), 4)
  assert_eq(r1.modified_files.length(), 0)
  let u1 = unlink_user_hooks(target_dir, backup_dir).unwrap()
  assert_eq(u1.removed_files.length(), 4)
  assert_false(path_exists(path_join(target_dir, ".bashrc")))
  assert_false(path_exists(path_join(target_dir, ".config/ai-scratch/agent-env.sh")))
  assert_false(
    path_exists(path_join(target_dir, ".config/systemd/user/dreamscape-checkpoint.service")),
  )
  assert_false(
    path_exists(path_join(target_dir, ".config/systemd/user/dreamscape-checkpoint.timer")),
  )

  // Middle-of-file managed block upsert and removal preserve surrounding user hooks verbatim
  let sandwiched = "export TOP=1\n" +
    MANAGED_HOOK_BEGIN +
    "\nold_managed_line\n" +
    MANAGED_HOOK_END +
    "\nexport BOTTOM=2\n"
  let updated = upsert_managed_block(sandwiched, "new_managed_line\n").unwrap()
  assert_eq(
    updated,
    "export TOP=1\n" +
    MANAGED_HOOK_BEGIN +
    "\nnew_managed_line\n" +
    MANAGED_HOOK_END +
    "\nexport BOTTOM=2\n",
  )
  let stripped = remove_managed_block(updated).unwrap()
  assert_eq(stripped, "export TOP=1\nexport BOTTOM=2\n")

  // Symlink target refusal prevents escape writes
  let sym_target = path_join(root, "sym_home")
  let sym_backup = path_join(root, "sym_backup")
  let outside = path_join(root, "outside.txt")
  let _ = mkdir_p(sym_target, mode=0o700).unwrap()
  let _ = write_file_atomic(outside, "untouched\n", mode=0o600).unwrap()
  let ln_res = run_argv(["ln", "-s", outside, path_join(sym_target, ".bashrc")]).unwrap()
  assert_eq(ln_res.returncode, 0)
  match install_user_hooks_reversible(sym_target, bundle, sym_backup) {
    Err(WorkspaceScopeError(_)) => ()
    _ => fail("symlink target in install_user_hooks_reversible must be rejected")
  }
  assert_eq(read_file_text(outside).unwrap(), "untouched\n")
}
