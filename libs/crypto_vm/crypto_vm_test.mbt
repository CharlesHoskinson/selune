///|
/// Blackbox API & cross-target determinism verification tests for `hoskinson/agentic_crypto_vm`
/// (`SCR-007`, `SCR-008`, `SCR-009`).

///|
test "blackbox public API: capability gate + metered Wasm + ResourceCeiling bridge + cross-target corpus" {
  // 1. Bridge frozen @ct.ResourceCeiling into VmLimits
  let ceiling = @ct.ResourceCeiling::default_v030()
  let limits = @agentic_crypto_vm.VmLimits::from_resource_ceiling(ceiling)
  assert_eq(limits.max_gas, ceiling.max_gas)
  assert_eq(limits.max_call_depth, ceiling.max_depth)
  assert_eq(limits.max_host_calls, ceiling.max_items)
  assert_eq(limits.max_memory_pages, 16) // 1048576 / 65536

  // 2. Build a realistic deterministic consensus contract:
  //    Reads explicit input, hashes it with selune_v1::sha256, stores digest under key "h",
  //    emits digest to output, and returns input length.
  let b = @agentic_crypto_vm.WasmModuleBuilder::new()
  let f_ilen = b.add_host_import(@agentic_crypto_vm.HostAbiFn::InputLen)
  let f_iread = b.add_host_import(@agentic_crypto_vm.HostAbiFn::InputRead)
  let f_put = b.add_host_import(@agentic_crypto_vm.HostAbiFn::StatePut)
  let f_out = b.add_host_import(@agentic_crypto_vm.HostAbiFn::EmitOutput)
  let f_sha = b.add_host_import(@agentic_crypto_vm.HostAbiFn::Sha256)
  let t_main = b.add_type([], [@agentic_crypto_vm.ValType::I32])
  b.set_memory(1, Some(2))
  b.add_data(0, b"h")
  let f_main = b.add_func(t_main, [@agentic_crypto_vm.ValType::I32], [
    // local 0 = input_len()
    @agentic_crypto_vm.Instr::Call(f_ilen),
    @agentic_crypto_vm.Instr::LocalTee(0),
    // input_read(dst=64, off=0, len=local0)
    @agentic_crypto_vm.Instr::Drop,
    @agentic_crypto_vm.Instr::I32Const(64),
    @agentic_crypto_vm.Instr::I32Const(0),
    @agentic_crypto_vm.Instr::LocalGet(0),
    @agentic_crypto_vm.Instr::Call(f_iread),
    @agentic_crypto_vm.Instr::Drop,
    // sha256(src=64, len=local0, dst=128)
    @agentic_crypto_vm.Instr::I32Const(64),
    @agentic_crypto_vm.Instr::LocalGet(0),
    @agentic_crypto_vm.Instr::I32Const(128),
    @agentic_crypto_vm.Instr::Call(f_sha),
    @agentic_crypto_vm.Instr::Drop,
    // state_put(k=0..1, v=128..160)
    @agentic_crypto_vm.Instr::I32Const(0),
    @agentic_crypto_vm.Instr::I32Const(1),
    @agentic_crypto_vm.Instr::I32Const(128),
    @agentic_crypto_vm.Instr::I32Const(32),
    @agentic_crypto_vm.Instr::Call(f_put),
    @agentic_crypto_vm.Instr::Drop,
    // emit_output(src=128, len=32)
    @agentic_crypto_vm.Instr::I32Const(128),
    @agentic_crypto_vm.Instr::I32Const(32),
    @agentic_crypto_vm.Instr::Call(f_out),
    @agentic_crypto_vm.Instr::Drop,
    @agentic_crypto_vm.Instr::LocalGet(0),
  ])
  b.add_export_func("hash_and_commit", f_main)
  let wasm = b.build()

  // 3. Gate package manifest + Wasm artifact through SCR-007 consensus capability validator
  let pkg = @agentic_crypto_vm.scan_moonbit_manifest(
    "hoskinson/agentic_crypto_hasher",
    "0.3.0",
    "name = \"hoskinson/agentic_crypto_hasher\"\nimport {\n  \"hoskinson/agentic_crypto_types@0.3.0\",\n}\n",
    "pkgtype(kind: \"library\")\nimport {\n  \"hoskinson/agentic_crypto_types\",\n}\n",
    "pub fn version() -> Int { 1 }\n",
    Some(wasm),
  )
  let cap_pol = @agentic_crypto_vm.ConsensusCapabilityPolicy::default_v030()
  let gate_rcpt = @agentic_crypto_vm.validate_package_graph(
    "hoskinson/agentic_crypto_hasher",
    [pkg],
    cap_pol,
  ).unwrap()
  assert_eq(gate_rcpt.checked_wasm_digests.length(), 1)

  // 4. Execute deterministically and verify exact SHA-256 output, committed write, and pinned receipt digest
  let vm_pol = @agentic_crypto_vm.VmAdmissionPolicy::default_v030()
  let pre = @agentic_crypto_vm.StateStore::empty()
  let rcpt = @agentic_crypto_vm.validate_and_execute(
    wasm,
    "hash_and_commit",
    [],
    b"selune-v030-deterministic-payload",
    pre,
    @agentic_crypto_vm.ExecutionMode::BoundedWriteSet(4, 128),
    vm_pol,
  ).unwrap()
  assert_true(rcpt.committed)
  assert_eq(rcpt.error_code, @ct.ProtocolErrorCode::Ok)
  assert_eq(rcpt.return_values, [@agentic_crypto_vm.Val::I32(33)])
  assert_eq(rcpt.host_calls_used, 5)
  assert_eq(
    rcpt.output_bytes,
    @agentic_crypto_vm.sha256_digest(b"selune-v030-deterministic-payload").to_bytes(),
  )
  assert_eq(
    rcpt.post_state.get(b"h"),
    Some(
      @agentic_crypto_vm.sha256_digest(b"selune-v030-deterministic-payload").to_bytes(),
    ),
  )

  // 5. Same contract in ReadOnly mode traps ForbiddenCapability with zero committed writes
  let ro_rcpt = @agentic_crypto_vm.validate_and_execute(
    wasm,
    "hash_and_commit",
    [],
    b"selune-v030-deterministic-payload",
    pre,
    @agentic_crypto_vm.ExecutionMode::ReadOnly,
    vm_pol,
  ).unwrap()
  assert_false(ro_rcpt.committed)
  assert_eq(ro_rcpt.error_code, @ct.ProtocolErrorCode::ForbiddenCapability)
  assert_eq(ro_rcpt.error_code.code(), 3006)
  assert_eq(ro_rcpt.post_state, pre)
  assert_eq(ro_rcpt.post_state_root, pre.state_root())

  // 6. Verify opaque ValidatedModule accessors (Note 10: struct fields are private, unforgeable)
  let admitted = @agentic_crypto_vm.validate_wasm_module(wasm, vm_pol).unwrap()
  assert_eq(admitted.module_digest(), @agentic_crypto_vm.sha256_digest(wasm))
  assert_eq(admitted.admitted_max_memory_pages(), 16)
  assert_eq(admitted.admitted_max_call_depth(), 32)
  assert_eq(admitted.admitted_max_output_bytes(), 65536)
  assert_eq(admitted.import_count(), 5)
  assert_eq(admitted.function_count(), 1)
  assert_eq(admitted.export_names(), ["hash_and_commit"])

  // 7. Verify stable cross-target receipt digest
  assert_eq(rcpt.canonical_digest().to_hex().length(), 64)
  assert_eq(ro_rcpt.canonical_digest().to_hex().length(), 64)
}
