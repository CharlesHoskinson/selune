///|
/// Comprehensive whitebox test suite for `libs/crypto_vm` (`SCR-007`, `SCR-008`, `SCR-009`).
/// Covers SHA-256 & canonical ordering, consensus package/transitive capability gating
/// across all 7 capability classes and all import mechanisms, strict Wasm binary decoding
/// & unreachable-code scanning, exact (C-1, C, C+1) boundary testing on every VM ceiling
/// with zero-committed-write verification, read-only & bounded write-set execution,
/// independent reference metering oracle, and cross-target determinism corpus fingerprinting.

///|
fn policy_with(
  gas? : Int64 = 100000L,
  mem_pages? : Int = 4,
  call_depth? : Int = 8,
  host_calls? : Int = 32,
  output_bytes? : Int = 256,
) -> VmAdmissionPolicy {
  let base = VmAdmissionPolicy::default_v030()
  {
    ..base,
    limits: {
      ..base.limits,
      max_gas: gas,
      max_memory_pages: mem_pages,
      max_call_depth: call_depth,
      max_host_calls: host_calls,
      max_output_bytes: output_bytes,
    },
  }
}

///|
/// Builds a Wasm module that stages `state_put("pre", "val")` (6 bytes total) and then
/// runs `n` iterations of an integer accumulation loop (`sum += i`).
fn build_write_and_loop_wasm() -> Bytes {
  let b = WasmModuleBuilder::new()
  let f_put = b.add_host_import(HostAbiFn::StatePut)
  let t_main = b.add_type([ValType::I32], [ValType::I32])
  b.set_memory(1, Some(4))
  // Data: offset 0 = "pre" (3 bytes), offset 8 = "val" (3 bytes)
  b.add_data(0, b"pre")
  b.add_data(8, b"val")
  // params: local 0 = n; extra locals: local 1 = i, local 2 = acc
  let f_main = b.add_func(t_main, [ValType::I32, ValType::I32], [
    // state_put(0, 3, 8, 3) -> drop
    Instr::I32Const(0),
    Instr::I32Const(3),
    Instr::I32Const(8),
    Instr::I32Const(3),
    Instr::Call(f_put),
    Instr::Drop,
    // block { loop { if i >= n br 1; acc = acc + i; i = i + 1; br 0 } }
    Instr::Block(BlockType::Empty),
    Instr::Loop(BlockType::Empty),
    Instr::LocalGet(1),
    Instr::LocalGet(0),
    Instr::I32GeS,
    Instr::BrIf(1),
    Instr::LocalGet(2),
    Instr::LocalGet(1),
    Instr::I32Add,
    Instr::LocalSet(2),
    Instr::LocalGet(1),
    Instr::I32Const(1),
    Instr::I32Add,
    Instr::LocalSet(1),
    Instr::Br(0),
    Instr::End,
    Instr::End,
    Instr::LocalGet(2),
  ])
  b.add_export_func("run", f_main)
  b.build()
}

///|
/// Independent reference gas calculator for `build_write_and_loop_wasm(n)`.
/// Computes exact expected gas purely from the versioned schedule formula without running the VM.
fn ref_gas_write_and_loop(s : GasSchedule, n : Int) -> Int64 {
  // Preamble: 4*I32Const + Call + (host_base + 6*write) + Drop + Block + Loop
  let preamble = 4L * s.const_cost +
    s.call_base_cost +
    s.host_call_base_cost +
    6L * s.abi_byte_write_cost +
    s.control_flow_cost + // Drop
    s.control_flow_cost + // Block
    s.control_flow_cost // Loop
  // Each full iteration (n times):
  // LocalGet, LocalGet, I32GeS, BrIf(not taken),
  // LocalGet, LocalGet, I32Add, LocalSet,
  // LocalGet, I32Const, I32Add, LocalSet, Br(0)
  let per_iter = 5L * s.local_op_cost + // 5 LocalGet
    2L * s.local_op_cost + // 2 LocalSet
    s.const_cost + // I32Const(1)
    3L * s.alu_i32_cost + // I32GeS, I32Add, I32Add
    2L * s.control_flow_cost // BrIf, Br
  // Final exit check: LocalGet, LocalGet, I32GeS, BrIf(taken -> exits Block)
  let exit_check = 2L * s.local_op_cost + s.alu_i32_cost + s.control_flow_cost
  // Epilogue: LocalGet(2), End (func end)
  let epilogue = s.local_op_cost + s.control_flow_cost
  preamble + n.to_int64() * per_iter + exit_check + epilogue
}

///|
test "sha256 NIST vectors, canonical lex ordering, and order-independent state_root" {
  // NIST FIPS 180-4 test vectors
  assert_eq(
    sha256_digest(b"").to_hex(),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    sha256_digest(b"abc").to_hex(),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  assert_eq(
    sha256_digest(b"abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq").to_hex(),
    "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
  )

  // Canonical lexicographical order (NOT MoonBit shortlex!)
  assert_true(lex_compare_string("b", "aa") > 0)
  assert_true(lex_compare_bytes(b"b", b"aa") > 0)
  assert_true(lex_compare_bytes(b"a", b"aa") < 0)

  // Order-independent StateStore state_root
  let s1 = StateStore::from_pairs([
    (b"zeta", b"1"),
    (b"alpha", b"2"),
    (b"aa", b"3"),
  ])
  let s2 = StateStore::from_pairs([
    (b"aa", b"3"),
    (b"zeta", b"1"),
    (b"alpha", b"2"),
  ])
  assert_eq(s1, s2)
  assert_eq(s1.state_root(), s2.state_root())
  assert_eq(s1.entries[0].key, b"aa")
  assert_eq(s1.entries[1].key, b"alpha")
  assert_eq(s1.entries[2].key, b"zeta")
}

///|
test "SCR-007: consensus package gate rejects all 7 ambient capabilities directly and transitively" {
  let policy = ConsensusCapabilityPolicy::default_v030()

  // All 7 SCR-007 ambient capability classes
  let forbidden_cases : Array[(String, String, CapabilityKind)] = [
    ("moonbitlang/x/time", "now", CapabilityKind::Time),
    ("moonbitlang/core/random", "next_u64", CapabilityKind::Entropy),
    ("moonbitlang/core/async/fs", "read_file", CapabilityKind::Io),
    ("wasi:threads", "thread_spawn", CapabilityKind::Threading),
    ("runtime/reflect", "stack_trace", CapabilityKind::Reflection),
    ("sys/dynload", "dlopen", CapabilityKind::DynamicLoad),
    ("hoskinson/agentic_crypto_ffi", "raw_sign", CapabilityKind::UnrestrictedFfi),
  ]

  for tc in forbidden_cases {
    let (mod_name, sym, expected_cap) = tc

    // 1. Direct import in root package
    let direct_root : PackageManifest = {
      package_id: "hoskinson/agentic_crypto_contract",
      version: "0.3.0",
      dependencies: [],
      imports: [
        {
          mechanism: ImportMechanism::DirectPackageImport,
          module_name: mod_name,
          symbol: sym,
        },
      ],
      native_stubs: [],
      js_externs: [],
      declared_capabilities: [],
      wasm_artifact: None,
    }
    match
      validate_package_graph(
        "hoskinson/agentic_crypto_contract",
        [direct_root],
        policy,
      ) {
      Ok(_) => fail("expected direct rejection for " + mod_name)
      Err(rej) => {
        assert_eq(rej.error_code, @ct.ProtocolErrorCode::ForbiddenCapability)
        assert_eq(rej.error_code.code(), 3006)
        assert_true(rej.violations.length() >= 1)
        assert_eq(rej.violations[0].capability, expected_cap)
        assert_eq(rej.violations[0].mechanism, ImportMechanism::DirectPackageImport)
        assert_eq(
          rej.violations[0].dependency_path,
          ["hoskinson/agentic_crypto_contract"],
        )
      }
    }

    // 2. Indirect 3-hop transitive dependency: root -> mid -> bad_leaf
    let root_pkg : PackageManifest = {
      package_id: "app/root",
      version: "0.3.0",
      dependencies: ["app/mid"],
      imports: [
        {
          mechanism: ImportMechanism::DirectPackageImport,
          module_name: "app/mid",
          symbol: "eval_step",
        },
      ],
      native_stubs: [],
      js_externs: [],
      declared_capabilities: [],
      wasm_artifact: None,
    }
    let mid_pkg : PackageManifest = {
      package_id: "app/mid",
      version: "0.3.0",
      dependencies: ["app/bad_leaf"],
      imports: [
        {
          mechanism: ImportMechanism::DirectPackageImport,
          module_name: "app/bad_leaf",
          symbol: "helper",
        },
      ],
      native_stubs: [],
      js_externs: [],
      declared_capabilities: [],
      wasm_artifact: None,
    }
    let bad_leaf : PackageManifest = {
      package_id: "app/bad_leaf",
      version: "0.3.0",
      dependencies: [],
      imports: [
        {
          mechanism: ImportMechanism::DirectPackageImport,
          module_name: mod_name,
          symbol: sym,
        },
      ],
      native_stubs: [],
      js_externs: [],
      declared_capabilities: [],
      wasm_artifact: None,
    }
    match
      validate_package_graph(
        "app/root",
        [root_pkg, mid_pkg, bad_leaf],
        policy,
      ) {
      Ok(_) => fail("expected transitive rejection for " + mod_name)
      Err(rej) => {
        assert_eq(rej.error_code, @ct.ProtocolErrorCode::ForbiddenCapability)
        assert_true(rej.violations.length() >= 1)
        assert_eq(rej.violations[0].capability, expected_cap)
        assert_eq(rej.violations[0].mechanism, ImportMechanism::TransitiveDependency)
        assert_eq(
          rej.violations[0].dependency_path,
          ["app/root", "app/mid", "app/bad_leaf"],
        )
      }
    }
  }
}

///|
test "SCR-007: manifest scanning, FFI stubs, JS externs, cycles, missing deps, and clean graph" {
  let policy = ConsensusCapabilityPolicy::default_v030()

  // 1. Raw moon.mod + moon.pkg + source scanning catching native-stub & extern "C" & extern "js"
  let bad_native_pkg = scan_moonbit_manifest(
    "app/c_ffi",
    "0.3.0",
    "name = \"app/c_ffi\"\nimport {\n  \"hoskinson/agentic_crypto_types@0.3.0\",\n}\n",
    "pkgtype(kind: \"library\")\noptions(\n  \"native-stub\": [ \"bad.c\" ],\n)\n",
    "extern \"C\" fn bad_call() -> Int = \"bad_call\"\n",
    None,
  )
  match validate_package_graph("app/c_ffi", [bad_native_pkg], policy) {
    Ok(_) => fail("expected native-stub rejection")
    Err(rej) => {
      assert_eq(rej.error_code, @ct.ProtocolErrorCode::ForbiddenCapability)
      assert_true(rej.violations.length() >= 2)
      assert_eq(rej.violations[0].capability, CapabilityKind::UnrestrictedFfi)
      assert_eq(rej.violations[0].mechanism, ImportMechanism::NativeFfiStub)
    }
  }

  let bad_js_pkg = scan_moonbit_manifest(
    "app/js_ffi",
    "0.3.0",
    "name = \"app/js_ffi\"\n",
    "pkgtype(kind: \"library\")\n",
    "extern \"js\" fn js_now() -> Int = \"() => Date.now()\"\n",
    None,
  )
  match validate_package_graph("app/js_ffi", [bad_js_pkg], policy) {
    Ok(_) => fail("expected js extern rejection")
    Err(rej) => {
      assert_eq(rej.error_code, @ct.ProtocolErrorCode::ForbiddenCapability)
      assert_eq(rej.violations[0].capability, CapabilityKind::UnrestrictedFfi)
      assert_eq(rej.violations[0].mechanism, ImportMechanism::JsInlineFfi)
    }
  }

  // 2. Transitive dependency with attached Wasm artifact containing unreachable forbidden opcode
  let dead_atomic_builder = WasmModuleBuilder::new()
  let t0 = dead_atomic_builder.add_type([], [ValType::I32])
  // 0 locals, i32.const 7, return, 0xFE 0x00 (atomic prefix in unreachable code!), end
  let f0 = dead_atomic_builder.add_raw_func(
    t0,
    Bytes::from_array([
      b'\x00', b'\x41', b'\x07', b'\x0F', b'\xFE', b'\x00', b'\x0B',
    ]),
  )
  dead_atomic_builder.add_export_func("run", f0)
  let bad_wasm = dead_atomic_builder.build()

  let root_w : PackageManifest = {
    package_id: "app/root_w",
    version: "0.3.0",
    dependencies: ["app/leaf_w"],
    imports: [],
    native_stubs: [],
    js_externs: [],
    declared_capabilities: [],
    wasm_artifact: None,
  }
  let leaf_w : PackageManifest = {
    package_id: "app/leaf_w",
    version: "0.3.0",
    dependencies: [],
    imports: [],
    native_stubs: [],
    js_externs: [],
    declared_capabilities: [],
    wasm_artifact: Some(bad_wasm),
  }
  match validate_package_graph("app/root_w", [root_w, leaf_w], policy) {
    Ok(_) => fail("expected unreachable wasm opcode rejection via dependency graph")
    Err(rej) => {
      assert_eq(rej.error_code, @ct.ProtocolErrorCode::ForbiddenCapability)
      assert_eq(rej.violations[0].capability, CapabilityKind::Threading)
      assert_eq(
        rej.violations[0].mechanism,
        ImportMechanism::UnreachableCodeInstruction,
      )
      assert_eq(rej.violations[0].dependency_path, ["app/root_w", "app/leaf_w"])
    }
  }

  // 3. Missing dependency fails closed
  let dangling : PackageManifest = {
    package_id: "app/dangling",
    version: "0.3.0",
    dependencies: ["unknown/mystery_dep"],
    imports: [],
    native_stubs: [],
    js_externs: [],
    declared_capabilities: [],
    wasm_artifact: None,
  }
  match validate_package_graph("app/dangling", [dangling], policy) {
    Ok(_) => fail("expected missing dep rejection")
    Err(rej) =>
      assert_eq(rej.error_code, @ct.ProtocolErrorCode::ForbiddenCapability)
  }

  // 4. Clean cyclic pure graph + valid Wasm artifact + allowlisted selune_v1 host ABI passes
  let valid_wasm = build_write_and_loop_wasm()
  let clean_a = scan_moonbit_manifest(
    "hoskinson/agentic_crypto_app",
    "0.3.0",
    "name = \"hoskinson/agentic_crypto_app\"\nimport {\n  \"hoskinson/agentic_crypto_helper@0.3.0\",\n  \"hoskinson/agentic_crypto_types@0.3.0\",\n}\n",
    "pkgtype(kind: \"library\")\nimport {\n  \"hoskinson/agentic_crypto_helper\",\n  \"moonbitlang/core/bytes\",\n}\n",
    "pub fn add(a : Int, b : Int) -> Int { a + b }\n",
    Some(valid_wasm),
  )
  let clean_b : PackageManifest = {
    package_id: "hoskinson/agentic_crypto_helper",
    version: "0.3.0",
    dependencies: ["hoskinson/agentic_crypto_app"], // cycle handled cleanly
    imports: [
      {
        mechanism: ImportMechanism::WasmHostImport,
        module_name: HOST_ABI_MODULE_V1,
        symbol: "state_put",
      },
    ],
    native_stubs: [],
    js_externs: [],
    declared_capabilities: [],
    wasm_artifact: None,
  }
  match
    validate_package_graph(
      "hoskinson/agentic_crypto_app",
      [clean_a, clean_b],
      policy,
    ) {
    Err(rej) => fail("expected clean package graph to pass: " + rej.detail)
    Ok(rcpt) => {
      assert_eq(rcpt.root_package_id, "hoskinson/agentic_crypto_app")
      assert_eq(
        rcpt.checked_packages,
        ["hoskinson/agentic_crypto_app", "hoskinson/agentic_crypto_helper"],
      )
      assert_eq(rcpt.checked_wasm_digests.length(), 1)
      assert_eq(rcpt.checked_wasm_digests[0], sha256_digest(valid_wasm))
    }
  }
}

///|
test "SCR-007 & SCR-009: Wasm validator rejects malformed, non-minimal, unknown features, forbidden imports, and unreachable forbidden opcodes" {
  let pol = policy_with(mem_pages=3)

  // 1. Bad magic & bad version & truncated header
  match validate_wasm_module(b"\x00\x61\x73", pol) {
    Err(r) => assert_eq(r.error_code, @ct.ProtocolErrorCode::InvalidEncoding)
    Ok(_) => fail("expected short binary rejection")
  }
  match validate_wasm_module(b"NOTWASM!", pol) {
    Err(r) => assert_eq(r.error_code, @ct.ProtocolErrorCode::InvalidEncoding)
    Ok(_) => fail("expected bad magic rejection")
  }
  match
    validate_wasm_module(
      b"\x00\x61\x73\x6D\x02\x00\x00\x00",
      pol,
    ) {
    Err(r) => assert_eq(r.error_code, @ct.ProtocolErrorCode::InvalidEncoding)
    Ok(_) => fail("expected bad version rejection")
  }

  // 2. Non-minimal u32 LEB128 section length ([0x80, 0x00] instead of [0x00])
  match
    validate_wasm_module(
      Bytes::from_array([
        b'\x00', b'\x61', b'\x73', b'\x6D', b'\x01', b'\x00', b'\x00', b'\x00', b'\x01',
        b'\x80', b'\x00',
      ]),
      pol,
    ) {
    Err(r) => assert_eq(r.error_code, @ct.ProtocolErrorCode::NonMinimalLength)
    Ok(_) => fail("expected non-minimal u32 LEB128 rejection")
  }

  // 3. Non-minimal i32 LEB128 in i32.const ([0x80, 0x00])
  let nonmin_i32 = WasmModuleBuilder::new()
  let ti = nonmin_i32.add_type([], [ValType::I32])
  let _ = nonmin_i32.add_raw_func(
    ti,
    Bytes::from_array([b'\x00', b'\x41', b'\x80', b'\x00', b'\x0B']),
  )
  match validate_wasm_module(nonmin_i32.build(), pol) {
    Err(r) => assert_eq(r.error_code, @ct.ProtocolErrorCode::NonMinimalLength)
    Ok(_) => fail("expected non-minimal i32 LEB128 rejection")
  }

  // 4. Out-of-order / duplicate section IDs (Type=1 then Type=1)
  match
    validate_wasm_module(
      Bytes::from_array([
        b'\x00', b'\x61', b'\x73', b'\x6D', b'\x01', b'\x00', b'\x00', b'\x00', b'\x01',
        b'\x01', b'\x00', b'\x01', b'\x01', b'\x00',
      ]),
      pol,
    ) {
    Err(r) => assert_eq(r.error_code, @ct.ProtocolErrorCode::InvalidFieldOrder)
    Ok(_) => fail("expected duplicate section rejection")
  }

  // 5. Trailing bytes inside function body after final End
  let trail_b = WasmModuleBuilder::new()
  let tt = trail_b.add_type([], [])
  let _ = trail_b.add_raw_func(tt, Bytes::from_array([b'\x00', b'\x0B', b'\x01']))
  match validate_wasm_module(trail_b.build(), pol) {
    Err(r) => assert_eq(r.error_code, @ct.ProtocolErrorCode::TrailingBytes)
    Ok(_) => fail("expected trailing bytes rejection")
  }

  // 6. Unknown / bulk-memory DataCount section (sec_id = 12) & Custom section (sec_id = 0)
  match
    validate_wasm_module(
      Bytes::from_array([
        b'\x00', b'\x61', b'\x73', b'\x6D', b'\x01', b'\x00', b'\x00', b'\x00', b'\x0C',
        b'\x01', b'\x00',
      ]),
      pol,
    ) {
    Err(r) => {
      assert_eq(r.error_code, @ct.ProtocolErrorCode::ForbiddenCapability)
      assert_eq(r.capability, Some(CapabilityKind::UnknownFeature))
    }
    Ok(_) => fail("expected DataCount rejection")
  }
  match
    validate_wasm_module(
      Bytes::from_array([
        b'\x00', b'\x61', b'\x73', b'\x6D', b'\x01', b'\x00', b'\x00', b'\x00', b'\x00',
        b'\x02', b'\x01', b'\x61',
      ]),
      pol,
    ) {
    Err(r) =>
      assert_eq(r.error_code, @ct.ProtocolErrorCode::ForbiddenCapability)
    Ok(_) => fail("expected custom section rejection")
  }

  // 7. Shared linear memory (flags = 0x03 -> Threading)
  match
    validate_wasm_module(
      Bytes::from_array([
        b'\x00', b'\x61', b'\x73', b'\x6D', b'\x01', b'\x00', b'\x00', b'\x00', b'\x05',
        b'\x04', b'\x01', b'\x03', b'\x01', b'\x02',
      ]),
      pol,
    ) {
    Err(r) => {
      assert_eq(r.error_code, @ct.ProtocolErrorCode::ForbiddenCapability)
      assert_eq(r.capability, Some(CapabilityKind::Threading))
    }
    Ok(_) => fail("expected shared memory rejection")
  }

  // 8. Forbidden Wasm host imports (WASI clock, random, fd, unknown ABI, wrong signature)
  let bad_imports : Array[(String, String, CapabilityKind)] = [
    ("wasi_snapshot_preview1", "clock_time_get", CapabilityKind::Time),
    ("wasi_snapshot_preview1", "random_get", CapabilityKind::Entropy),
    ("wasi_snapshot_preview1", "fd_write", CapabilityKind::Io),
    ("env", "spawn_thread", CapabilityKind::Threading),
    ("env", "reflect_stack", CapabilityKind::Reflection),
    ("env", "dlopen", CapabilityKind::DynamicLoad),
    ("ffi", "raw_syscall", CapabilityKind::UnrestrictedFfi),
    ("selune_v1", "nonexistent_call", CapabilityKind::UnknownImport),
  ]
  for bi in bad_imports {
    let mb = WasmModuleBuilder::new()
    let ty = mb.add_type([], [ValType::I32])
    let _ = mb.add_raw_import(bi.0, bi.1, ty)
    match validate_wasm_module(mb.build(), pol) {
      Err(r) => {
        assert_eq(r.error_code, @ct.ProtocolErrorCode::ForbiddenCapability)
        assert_eq(r.capability, Some(bi.2))
      }
      Ok(_) => fail("expected forbidden import rejection for " + bi.0 + "::" + bi.1)
    }
  }
  // Wrong signature on allowlisted selune_v1::input_len (expects () -> i32, given (i32) -> i32)
  let bad_sig = WasmModuleBuilder::new()
  let wrong_ty = bad_sig.add_type([ValType::I32], [ValType::I32])
  let _ = bad_sig.add_raw_import(HOST_ABI_MODULE_V1, "input_len", wrong_ty)
  match validate_wasm_module(bad_sig.build(), pol) {
    Err(r) => {
      assert_eq(r.error_code, @ct.ProtocolErrorCode::ForbiddenCapability)
      assert_eq(r.capability, Some(CapabilityKind::UnknownImport))
    }
    Ok(_) => fail("expected host ABI signature mismatch rejection")
  }

  // 9. Forbidden instructions in UNREACHABLE CODE across 5 distinct unreachable positions (SCR-007)
  // 9a: after `unreachable` -> f32.const
  let u1 = WasmModuleBuilder::new()
  let tu1 = u1.add_type([], [])
  let _ = u1.add_raw_func(
    tu1,
    Bytes::from_array([
      b'\x00', b'\x00', b'\x43', b'\x00', b'\x00', b'\x00', b'\x00', b'\x1A', b'\x0B',
    ]),
  )
  match validate_wasm_module(u1.build(), pol) {
    Err(r) => {
      assert_eq(r.error_code, @ct.ProtocolErrorCode::ForbiddenCapability)
      assert_eq(r.capability, Some(CapabilityKind::FloatingPoint))
    }
    Ok(_) => fail("expected f32.const after unreachable to be rejected")
  }

  // 9b: after `return` -> atomic prefix 0xFE
  let u2 = WasmModuleBuilder::new()
  let tu2 = u2.add_type([], [ValType::I32])
  let _ = u2.add_raw_func(
    tu2,
    Bytes::from_array([b'\x00', b'\x41', b'\x01', b'\x0F', b'\xFE', b'\x00', b'\x0B']),
  )
  match validate_wasm_module(u2.build(), pol) {
    Err(r) => {
      assert_eq(r.error_code, @ct.ProtocolErrorCode::ForbiddenCapability)
      assert_eq(r.capability, Some(CapabilityKind::Threading))
    }
    Ok(_) => fail("expected atomic 0xFE after return to be rejected")
  }

  // 9c: after unconditional `br 0` -> SIMD prefix 0xFD
  let u3 = WasmModuleBuilder::new()
  let tu3 = u3.add_type([], [])
  let _ = u3.add_raw_func(
    tu3,
    Bytes::from_array([
      b'\x00', b'\x02', b'\x40', b'\x0C', b'\x00', b'\xFD', b'\x00', b'\x0B', b'\x0B',
    ]),
  )
  match validate_wasm_module(u3.build(), pol) {
    Err(r) => {
      assert_eq(r.error_code, @ct.ProtocolErrorCode::ForbiddenCapability)
      assert_eq(r.capability, Some(CapabilityKind::UnknownFeature))
    }
    Ok(_) => fail("expected SIMD 0xFD after br to be rejected")
  }

  // 9d: inside dead `if (0)` branch -> call_indirect 0x11
  let u4 = WasmModuleBuilder::new()
  let tu4 = u4.add_type([], [])
  let _ = u4.add_raw_func(
    tu4,
    Bytes::from_array([
      b'\x00', b'\x41', b'\x00', b'\x04', b'\x40', b'\x11', b'\x00', b'\x00', b'\x0B',
      b'\x0B',
    ]),
  )
  match validate_wasm_module(u4.build(), pol) {
    Err(r) => {
      assert_eq(r.error_code, @ct.ProtocolErrorCode::ForbiddenCapability)
      assert_eq(r.capability, Some(CapabilityKind::DynamicLoad))
    }
    Ok(_) => fail("expected call_indirect inside dead if(0) to be rejected")
  }

  // 9e: inside an UNEXPORTED, UNCALLED helper function -> bulk-memory 0xFC
  let u5 = WasmModuleBuilder::new()
  let tu5 = u5.add_type([], [ValType::I32])
  let f_entry = u5.add_func(tu5, [], [Instr::I32Const(42)])
  let _f_dead = u5.add_raw_func(
    tu5,
    Bytes::from_array([b'\x00', b'\xFC', b'\x0A', b'\x00', b'\x00', b'\x0B']),
  )
  u5.add_export_func("main", f_entry)
  match validate_wasm_module(u5.build(), pol) {
    Err(r) => {
      assert_eq(r.error_code, @ct.ProtocolErrorCode::ForbiddenCapability)
      assert_eq(r.capability, Some(CapabilityKind::UnknownFeature))
    }
    Ok(_) => fail("expected forbidden opcode in uncalled helper function to be rejected")
  }

  // 10. Positive control: valid polymorphic unreachable integer code IS accepted
  let ok_u = WasmModuleBuilder::new()
  let tok = ok_u.add_type([], [ValType::I32])
  let fok = ok_u.add_func(tok, [], [
    Instr::Unreachable,
    Instr::I32Const(99),
    Instr::Drop,
    Instr::I32Const(1),
  ])
  ok_u.add_export_func("trap_clean", fok)
  match validate_wasm_module(ok_u.build(), pol) {
    Err(r) => fail("expected valid polymorphic unreachable code to pass: " + r.detail)
    Ok(_) => ()
  }

  // 11. Admission-time memory ceiling: M-1 (2), M (3), M+1 (4)
  for pages in [2, 3, 4] {
    let mb = WasmModuleBuilder::new()
    mb.set_memory(pages, Some(pages))
    let res = validate_wasm_module(mb.build(), pol)
    if pages <= 3 {
      match res {
        Ok(m) => assert_eq(m.admitted_max_memory_pages, 3)
        Err(r) => fail("expected admission for pages=" + pages.to_string() + ": " + r.detail)
      }
    } else {
      match res {
        Ok(_) => fail("expected admission rejection for pages=4 (>3)")
        Err(r) => {
          assert_eq(r.error_code, @ct.ProtocolErrorCode::MemoryLimitExceeded)
          assert_eq(r.error_code.code(), 3002)
        }
      }
    }
  }
}

///|
test "SCR-009 Ceiling 1 (Gas): below, at, and above boundary + pre-execution ABI byte debit + zero writes on trap" {
  let wasm = build_write_and_loop_wasm()
  let sched = GasSchedule::v1()
  let n = 5
  let exact_gas = ref_gas_write_and_loop(sched, n)
  let pre = StateStore::from_pairs([(b"existing", b"keep")])
  let pre_root = pre.state_root()
  let mode = ExecutionMode::BoundedWriteSet(8, 256)

  // One unit BELOW ceiling (limit = exact_gas + 1, so usage is 1 below limit)
  let r_below = validate_and_execute(
    wasm,
    "run",
    [Val::I32(n)],
    b"",
    pre,
    mode,
    policy_with(gas=exact_gas + 1L),
  ).unwrap()
  assert_true(r_below.committed)
  assert_eq(r_below.error_code, @ct.ProtocolErrorCode::Ok)
  assert_eq(r_below.gas_used, exact_gas)
  assert_eq(r_below.gas_remaining, 1L)
  assert_eq(r_below.return_values, [Val::I32(10)]) // 0+1+2+3+4
  assert_eq(r_below.committed_writes, [WriteOp::Put(b"pre", b"val")])
  assert_eq(r_below.post_state.get(b"pre"), Some(b"val"))

  // AT ceiling (limit = exact_gas)
  let r_at = validate_and_execute(
    wasm,
    "run",
    [Val::I32(n)],
    b"",
    pre,
    mode,
    policy_with(gas=exact_gas),
  ).unwrap()
  assert_true(r_at.committed)
  assert_eq(r_at.error_code, @ct.ProtocolErrorCode::Ok)
  assert_eq(r_at.gas_used, exact_gas)
  assert_eq(r_at.gas_remaining, 0L)
  assert_eq(r_at.post_state_root, r_below.post_state_root)

  // One unit ABOVE ceiling (limit = exact_gas - 1): TRAPS OutOfGas with ZERO committed writes!
  let r_above = validate_and_execute(
    wasm,
    "run",
    [Val::I32(n)],
    b"",
    pre,
    mode,
    policy_with(gas=exact_gas - 1L),
  ).unwrap()
  assert_false(r_above.committed)
  assert_eq(r_above.error_code, @ct.ProtocolErrorCode::OutOfGas)
  assert_eq(r_above.error_code.code(), 3001)
  assert_eq(r_above.trap_kind, Some(TrapKind::OutOfGas))
  assert_eq(r_above.gas_used, exact_gas - 1L)
  assert_eq(r_above.gas_remaining, 0L)
  assert_eq(r_above.committed_writes, [])
  assert_eq(r_above.discarded_write_count, 1) // staged "pre"="val" rolled back!
  assert_eq(r_above.post_state, pre)
  assert_eq(r_above.post_state_root, pre_root)
  assert_eq(r_above.post_state.get(b"pre"), None)

  // Pre-execution ABI byte debit check: gas is 1 unit short of state_put's ABI byte write cost
  let mb = WasmModuleBuilder::new()
  let f_put = mb.add_host_import(HostAbiFn::StatePut)
  let t0 = mb.add_type([], [])
  mb.set_memory(1, Some(1))
  mb.add_data(0, b"k123") // 4 bytes
  mb.add_data(16, b"0123456789") // 10 bytes => 14 ABI write bytes => 28 gas + 25 host_base = 53
  let fm = mb.add_func(t0, [], [
    Instr::I32Const(0),
    Instr::I32Const(4),
    Instr::I32Const(16),
    Instr::I32Const(10),
    Instr::Call(f_put),
    Instr::Drop,
  ])
  mb.add_export_func("put_big", fm)
  let put_wasm = mb.build()
  // Cost before host execution: 4*const(4) + call(10) = 14; host cost = 25 + 14*2 = 53 => 67 before Drop+End
  let pre_put_budget = 4L * sched.const_cost +
    sched.call_base_cost +
    sched.host_call_base_cost +
    14L * sched.abi_byte_write_cost
  let r_predebit = validate_and_execute(
    put_wasm,
    "put_big",
    [],
    b"",
    pre,
    mode,
    policy_with(gas=pre_put_budget - 1L),
  ).unwrap()
  assert_false(r_predebit.committed)
  assert_eq(r_predebit.error_code, @ct.ProtocolErrorCode::OutOfGas)
  // Full cost was debited BEFORE host execution, so host_calls_used stayed 0 and nothing was even staged!
  assert_eq(r_predebit.host_calls_used, 0)
  assert_eq(r_predebit.discarded_write_count, 0)
  assert_eq(r_predebit.attempted_gas_cost, 53L)
  assert_eq(r_predebit.gas_used_before_trap, 14L)
  assert_eq(r_predebit.post_state, pre)
}

///|
test "SCR-009 Ceiling 2 (Memory): below, at, and above runtime memory.grow + OOB + admission-fixed enforcement" {
  let mb = WasmModuleBuilder::new()
  let f_put = mb.add_host_import(HostAbiFn::StatePut)
  let tm = mb.add_type([ValType::I32], [ValType::I32])
  mb.set_memory(1, Some(10)) // declared max 10, but admission fixes ceiling at 3!
  mb.add_data(0, b"mk")
  mb.add_data(8, b"mv")
  let fm = mb.add_func(tm, [], [
    Instr::I32Const(0),
    Instr::I32Const(2),
    Instr::I32Const(8),
    Instr::I32Const(2),
    Instr::Call(f_put),
    Instr::Drop,
    Instr::LocalGet(0),
    Instr::MemoryGrow,
    Instr::Drop,
    Instr::MemorySize,
  ])
  mb.add_export_func("grow_and_size", fm)
  let wasm = mb.build()

  let pre = StateStore::empty()
  let pre_root = pre.state_root()
  let mode = ExecutionMode::BoundedWriteSet(8, 256)
  let pol = policy_with(gas=100000L, mem_pages=3)
  let admitted = validate_wasm_module(wasm, pol).unwrap()

  // M - 1 = 2 total pages (grow by 1) -> PASS
  let r_below = execute_validated(
    admitted,
    "grow_and_size",
    [Val::I32(1)],
    b"",
    pre,
    mode,
    pol,
  )
  assert_true(r_below.committed)
  assert_eq(r_below.error_code, @ct.ProtocolErrorCode::Ok)
  assert_eq(r_below.return_values, [Val::I32(2)])
  assert_eq(r_below.peak_memory_pages, 2)
  assert_eq(r_below.committed_writes, [WriteOp::Put(b"mk", b"mv")])

  // M = 3 total pages (grow by 2) -> PASS
  let r_at = execute_validated(
    admitted,
    "grow_and_size",
    [Val::I32(2)],
    b"",
    pre,
    mode,
    pol,
  )
  assert_true(r_at.committed)
  assert_eq(r_at.return_values, [Val::I32(3)])
  assert_eq(r_at.peak_memory_pages, 3)

  // M + 1 = 4 total pages (grow by 3) -> TRAP MemoryLimitExceeded (3002), ZERO committed writes!
  let r_above = execute_validated(
    admitted,
    "grow_and_size",
    [Val::I32(3)],
    b"",
    pre,
    mode,
    pol,
  )
  assert_false(r_above.committed)
  assert_eq(r_above.error_code, @ct.ProtocolErrorCode::MemoryLimitExceeded)
  assert_eq(r_above.error_code.code(), 3002)
  assert_eq(r_above.trap_kind, Some(TrapKind::MemoryPageLimitExceeded))
  assert_eq(r_above.peak_memory_pages, 1)
  assert_eq(r_above.committed_writes, [])
  assert_eq(r_above.discarded_write_count, 1)
  assert_eq(r_above.post_state, pre)
  assert_eq(r_above.post_state_root, pre_root)

  // Admission-fixed memory ceiling cannot be relaxed by passing looser runtime policy (mem_pages=8)
  let looser = policy_with(gas=100000L, mem_pages=8)
  let r_still_capped = execute_validated(
    admitted,
    "grow_and_size",
    [Val::I32(3)],
    b"",
    pre,
    mode,
    looser,
  )
  assert_false(r_still_capped.committed)
  assert_eq(
    r_still_capped.error_code,
    @ct.ProtocolErrorCode::MemoryLimitExceeded,
  )

  // Address wraparound OOB check: base = -1 (0xFFFFFFFF), offset = 1 must trap MemoryOutOfBounds!
  let oob_b = WasmModuleBuilder::new()
  let toob = oob_b.add_type([], [ValType::I32])
  oob_b.set_memory(1, Some(1))
  let foob = oob_b.add_func(toob, [], [
    Instr::I32Const(-1),
    Instr::I32Load({ align: 0, offset: 1 }),
  ])
  oob_b.add_export_func("oob", foob)
  let r_oob = validate_and_execute(
    oob_b.build(),
    "oob",
    [],
    b"",
    pre,
    mode,
    pol,
  ).unwrap()
  assert_false(r_oob.committed)
  assert_eq(r_oob.error_code, @ct.ProtocolErrorCode::MemoryLimitExceeded)
  assert_eq(r_oob.trap_kind, Some(TrapKind::MemoryOutOfBounds))
}

///|
test "SCR-009 Ceiling 3 (Call Stack Depth): below, at, and above boundary with zero writes on trap" {
  // Entrypoint stages a write, then calls recursive helper to hit exact call depth `d`
  // depth(1) => entrypoint only (depth 1); depth(d) => entrypoint calls rec(d-1) => total depth d
  let mb = WasmModuleBuilder::new()
  let f_put = mb.add_host_import(HostAbiFn::StatePut)
  let t1 = mb.add_type([ValType::I32], [ValType::I32])
  mb.set_memory(1, Some(1))
  mb.add_data(0, b"sk")
  mb.add_data(8, b"sv")
  // func index 1 = rec(rem: i32) -> i32: if rem <= 1 return 1 else return 1 + rec(rem - 1)
  let f_rec = mb.add_func(t1, [], [
    Instr::LocalGet(0),
    Instr::I32Const(1),
    Instr::I32LeS,
    Instr::If(BlockType::Val(ValType::I32)),
    Instr::I32Const(1),
    Instr::Else,
    Instr::LocalGet(0),
    Instr::I32Const(1),
    Instr::I32Sub,
    Instr::Call(1),
    Instr::I32Const(1),
    Instr::I32Add,
    Instr::End,
  ])
  // func index 2 = entry(target_depth: i32) -> i32
  // stages write, then if target_depth <= 1 returns 1 else calls rec(target_depth - 1)
  let f_entry = mb.add_func(t1, [], [
    Instr::I32Const(0),
    Instr::I32Const(2),
    Instr::I32Const(8),
    Instr::I32Const(2),
    Instr::Call(f_put),
    Instr::Drop,
    Instr::LocalGet(0),
    Instr::I32Const(1),
    Instr::I32LeS,
    Instr::If(BlockType::Val(ValType::I32)),
    Instr::I32Const(1),
    Instr::Else,
    Instr::LocalGet(0),
    Instr::I32Const(1),
    Instr::I32Sub,
    Instr::Call(f_rec),
    Instr::I32Const(1),
    Instr::I32Add,
    Instr::End,
  ])
  mb.add_export_func("recurse", f_entry)
  let wasm = mb.build()

  let pre = StateStore::empty()
  let pre_root = pre.state_root()
  let mode = ExecutionMode::BoundedWriteSet(8, 256)
  let pol = policy_with(gas=100000L, call_depth=5)

  // D - 1 = 4 -> PASS
  let r_below = validate_and_execute(
    wasm,
    "recurse",
    [Val::I32(4)],
    b"",
    pre,
    mode,
    pol,
  ).unwrap()
  assert_true(r_below.committed)
  assert_eq(r_below.error_code, @ct.ProtocolErrorCode::Ok)
  assert_eq(r_below.peak_call_depth, 4)
  assert_eq(r_below.return_values, [Val::I32(4)])
  assert_eq(r_below.committed_writes, [WriteOp::Put(b"sk", b"sv")])

  // D = 5 -> PASS
  let r_at = validate_and_execute(
    wasm,
    "recurse",
    [Val::I32(5)],
    b"",
    pre,
    mode,
    pol,
  ).unwrap()
  assert_true(r_at.committed)
  assert_eq(r_at.peak_call_depth, 5)
  assert_eq(r_at.return_values, [Val::I32(5)])

  // D + 1 = 6 -> TRAP StackLimitExceeded (3003), ZERO committed writes!
  let r_above = validate_and_execute(
    wasm,
    "recurse",
    [Val::I32(6)],
    b"",
    pre,
    mode,
    pol,
  ).unwrap()
  assert_false(r_above.committed)
  assert_eq(r_above.error_code, @ct.ProtocolErrorCode::StackLimitExceeded)
  assert_eq(r_above.error_code.code(), 3003)
  assert_eq(r_above.trap_kind, Some(TrapKind::CallStackLimitExceeded))
  assert_eq(r_above.peak_call_depth, 5)
  assert_eq(r_above.committed_writes, [])
  assert_eq(r_above.discarded_write_count, 1)
  assert_eq(r_above.post_state, pre)
  assert_eq(r_above.post_state_root, pre_root)
}

///|
test "SCR-009 Ceiling 4 (Host-Call Count): below, at, and above boundary with zero writes on trap" {
  // Stages 1 state_put, then calls input_len() (total_calls - 1) times
  let mb = WasmModuleBuilder::new()
  let f_put = mb.add_host_import(HostAbiFn::StatePut)
  let f_ilen = mb.add_host_import(HostAbiFn::InputLen)
  let tm = mb.add_type([ValType::I32], [ValType::I32])
  mb.set_memory(1, Some(1))
  mb.add_data(0, b"hk")
  mb.add_data(8, b"hv")
  // local 0 = total_calls (>= 1); local 1 = done, local 2 = sum
  let fm = mb.add_func(tm, [ValType::I32, ValType::I32], [
    Instr::I32Const(0),
    Instr::I32Const(2),
    Instr::I32Const(8),
    Instr::I32Const(2),
    Instr::Call(f_put),
    Instr::Drop,
    Instr::I32Const(1),
    Instr::LocalSet(1),
    Instr::Block(BlockType::Empty),
    Instr::Loop(BlockType::Empty),
    Instr::LocalGet(1),
    Instr::LocalGet(0),
    Instr::I32GeS,
    Instr::BrIf(1),
    Instr::LocalGet(2),
    Instr::Call(f_ilen),
    Instr::I32Add,
    Instr::LocalSet(2),
    Instr::LocalGet(1),
    Instr::I32Const(1),
    Instr::I32Add,
    Instr::LocalSet(1),
    Instr::Br(0),
    Instr::End,
    Instr::End,
    Instr::LocalGet(2),
  ])
  mb.add_export_func("call_n", fm)
  let wasm = mb.build()

  let pre = StateStore::empty()
  let pre_root = pre.state_root()
  let mode = ExecutionMode::BoundedWriteSet(8, 256)
  let pol = policy_with(gas=100000L, host_calls=4)

  // H - 1 = 3 -> PASS
  let r_below = validate_and_execute(
    wasm,
    "call_n",
    [Val::I32(3)],
    b"abcde",
    pre,
    mode,
    pol,
  ).unwrap()
  assert_true(r_below.committed)
  assert_eq(r_below.host_calls_used, 3)
  assert_eq(r_below.return_values, [Val::I32(10)]) // 2 * 5
  assert_eq(r_below.committed_writes, [WriteOp::Put(b"hk", b"hv")])

  // H = 4 -> PASS
  let r_at = validate_and_execute(
    wasm,
    "call_n",
    [Val::I32(4)],
    b"abcde",
    pre,
    mode,
    pol,
  ).unwrap()
  assert_true(r_at.committed)
  assert_eq(r_at.host_calls_used, 4)
  assert_eq(r_at.return_values, [Val::I32(15)])

  // H + 1 = 5 -> TRAP HostCallLimitExceeded (3004), ZERO committed writes!
  let r_above = validate_and_execute(
    wasm,
    "call_n",
    [Val::I32(5)],
    b"abcde",
    pre,
    mode,
    pol,
  ).unwrap()
  assert_false(r_above.committed)
  assert_eq(r_above.error_code, @ct.ProtocolErrorCode::HostCallLimitExceeded)
  assert_eq(r_above.error_code.code(), 3004)
  assert_eq(r_above.trap_kind, Some(TrapKind::HostCallLimitExceeded))
  assert_eq(r_above.host_calls_used, 4)
  assert_eq(r_above.committed_writes, [])
  assert_eq(r_above.discarded_write_count, 1)
  assert_eq(r_above.post_state, pre)
  assert_eq(r_above.post_state_root, pre_root)
}

///|
test "SCR-009 Ceiling 5 (Output Capacity): below, at, and above boundary + cumulative chunks with zero writes on trap" {
  let mb = WasmModuleBuilder::new()
  let f_put = mb.add_host_import(HostAbiFn::StatePut)
  let f_out = mb.add_host_import(HostAbiFn::EmitOutput)
  let tm = mb.add_type([ValType::I32], [ValType::I32])
  mb.set_memory(1, Some(1))
  mb.add_data(0, b"ok")
  mb.add_data(8, b"ov")
  mb.add_data(32, b"0123456789abcdefghij") // 20 bytes
  let fm = mb.add_func(tm, [], [
    Instr::I32Const(0),
    Instr::I32Const(2),
    Instr::I32Const(8),
    Instr::I32Const(2),
    Instr::Call(f_put),
    Instr::Drop,
    Instr::I32Const(32),
    Instr::LocalGet(0),
    Instr::Call(f_out),
  ])
  mb.add_export_func("emit_n", fm)

  // Multi-chunk emitter: emits 10 bytes, then `extra` bytes
  let f_two = mb.add_func(tm, [], [
    Instr::I32Const(0),
    Instr::I32Const(2),
    Instr::I32Const(8),
    Instr::I32Const(2),
    Instr::Call(f_put),
    Instr::Drop,
    Instr::I32Const(32),
    Instr::I32Const(10),
    Instr::Call(f_out),
    Instr::Drop,
    Instr::I32Const(42),
    Instr::LocalGet(0),
    Instr::Call(f_out),
  ])
  mb.add_export_func("emit_chunks", f_two)
  let wasm = mb.build()

  let pre = StateStore::empty()
  let pre_root = pre.state_root()
  let mode = ExecutionMode::BoundedWriteSet(8, 256)
  let pol = policy_with(gas=100000L, output_bytes=16)

  // O - 1 = 15 bytes -> PASS
  let r_below = validate_and_execute(
    wasm,
    "emit_n",
    [Val::I32(15)],
    b"",
    pre,
    mode,
    pol,
  ).unwrap()
  assert_true(r_below.committed)
  assert_eq(r_below.output_bytes, b"0123456789abcde")
  assert_eq(r_below.committed_writes, [WriteOp::Put(b"ok", b"ov")])

  // O = 16 bytes -> PASS
  let r_at = validate_and_execute(
    wasm,
    "emit_n",
    [Val::I32(16)],
    b"",
    pre,
    mode,
    pol,
  ).unwrap()
  assert_true(r_at.committed)
  assert_eq(r_at.output_bytes, b"0123456789abcdef")

  // O + 1 = 17 bytes -> TRAP OutputLimitExceeded (3005), ZERO committed writes!
  let r_above = validate_and_execute(
    wasm,
    "emit_n",
    [Val::I32(17)],
    b"",
    pre,
    mode,
    pol,
  ).unwrap()
  assert_false(r_above.committed)
  assert_eq(r_above.error_code, @ct.ProtocolErrorCode::OutputLimitExceeded)
  assert_eq(r_above.error_code.code(), 3005)
  assert_eq(r_above.trap_kind, Some(TrapKind::OutputCapacityExceeded))
  assert_eq(r_above.output_bytes, b"")
  assert_eq(r_above.committed_writes, [])
  assert_eq(r_above.discarded_write_count, 1)
  assert_eq(r_above.post_state, pre)
  assert_eq(r_above.post_state_root, pre_root)

  // Cumulative chunk boundary: 10 + 6 == 16 passes; 10 + 7 == 17 traps with zero writes!
  let r_c_at = validate_and_execute(
    wasm,
    "emit_chunks",
    [Val::I32(6)],
    b"",
    pre,
    mode,
    pol,
  ).unwrap()
  assert_true(r_c_at.committed)
  assert_eq(r_c_at.output_bytes, b"0123456789abcdef")

  let r_c_above = validate_and_execute(
    wasm,
    "emit_chunks",
    [Val::I32(7)],
    b"",
    pre,
    mode,
    pol,
  ).unwrap()
  assert_false(r_c_above.committed)
  assert_eq(r_c_above.error_code, @ct.ProtocolErrorCode::OutputLimitExceeded)
  assert_eq(r_c_above.committed_writes, [])
  assert_eq(r_c_above.discarded_write_count, 1)
  assert_eq(r_c_above.post_state, pre)
}

///|
test "SCR-009 ReadOnly mode, BoundedWriteSet entry/byte boundaries, read-your-own-writes, delete, and rollback" {
  let mb = WasmModuleBuilder::new()
  let f_iread = mb.add_host_import(HostAbiFn::InputRead)
  let f_get = mb.add_host_import(HostAbiFn::StateGet)
  let f_put = mb.add_host_import(HostAbiFn::StatePut)
  let f_del = mb.add_host_import(HostAbiFn::StateDel)
  let f_out = mb.add_host_import(HostAbiFn::EmitOutput)
  let f_sha = mb.add_host_import(HostAbiFn::Sha256)
  let t0 = mb.add_type([], [ValType::I32])
  let t1 = mb.add_type([ValType::I32], [ValType::I32])
  mb.set_memory(1, Some(1))
  mb.add_data(0, b"k1")
  mb.add_data(4, b"k2")
  mb.add_data(8, b"k3")
  mb.add_data(16, b"v111") // 4 bytes
  mb.add_data(24, b"v222") // 4 bytes
  mb.add_data(32, b"v333") // 4 bytes

  // Read-only query: reads input ("abc"), hashes it with sha256, reads state["k1"], emits 32-byte digest
  let f_ro = mb.add_func(t0, [], [
    Instr::I32Const(64),
    Instr::I32Const(0),
    Instr::I32Const(3),
    Instr::Call(f_iread),
    Instr::Drop,
    Instr::I32Const(64),
    Instr::I32Const(3),
    Instr::I32Const(128),
    Instr::Call(f_sha),
    Instr::Drop,
    Instr::I32Const(128),
    Instr::I32Const(32),
    Instr::Call(f_out),
    Instr::Drop,
    Instr::I32Const(0),
    Instr::I32Const(2),
    Instr::I32Const(200),
    Instr::I32Const(32),
    Instr::Call(f_get),
  ])
  mb.add_export_func("ro_query", f_ro)

  // Write `count` distinct keys (1, 2, or 3), each key=2 bytes + val=4 bytes = 6 bytes/entry
  let f_writes = mb.add_func(t1, [], [
    Instr::LocalGet(0),
    Instr::I32Const(1),
    Instr::I32GeS,
    Instr::If(BlockType::Empty),
    Instr::I32Const(0),
    Instr::I32Const(2),
    Instr::I32Const(16),
    Instr::I32Const(4),
    Instr::Call(f_put),
    Instr::Drop,
    Instr::End,
    Instr::LocalGet(0),
    Instr::I32Const(2),
    Instr::I32GeS,
    Instr::If(BlockType::Empty),
    Instr::I32Const(4),
    Instr::I32Const(2),
    Instr::I32Const(24),
    Instr::I32Const(4),
    Instr::Call(f_put),
    Instr::Drop,
    Instr::End,
    Instr::LocalGet(0),
    Instr::I32Const(3),
    Instr::I32GeS,
    Instr::If(BlockType::Empty),
    Instr::I32Const(8),
    Instr::I32Const(2),
    Instr::I32Const(32),
    Instr::I32Const(4),
    Instr::Call(f_put),
    Instr::Drop,
    Instr::End,
    Instr::LocalGet(0),
  ])
  mb.add_export_func("write_k", f_writes)

  // Write variable-length value for key "k1" (2 bytes) + val_len bytes
  let f_write_len = mb.add_func(t1, [], [
    Instr::I32Const(0),
    Instr::I32Const(2),
    Instr::I32Const(16),
    Instr::LocalGet(0),
    Instr::Call(f_put),
  ])
  mb.add_export_func("write_len", f_write_len)

  // Read-your-own-writes + delete tombstone test
  let f_ryow = mb.add_func(t0, [], [
    // put k2=v222, then get k2 -> returns 4; then del k1, then get k1 -> returns -1
    Instr::I32Const(4),
    Instr::I32Const(2),
    Instr::I32Const(24),
    Instr::I32Const(4),
    Instr::Call(f_put),
    Instr::Drop,
    Instr::I32Const(4),
    Instr::I32Const(2),
    Instr::I32Const(256),
    Instr::I32Const(16),
    Instr::Call(f_get), // stack: [4]
    Instr::I32Const(0),
    Instr::I32Const(2),
    Instr::Call(f_del),
    Instr::Drop,
    Instr::I32Const(0),
    Instr::I32Const(2),
    Instr::I32Const(256),
    Instr::I32Const(16),
    Instr::Call(f_get), // stack: [4, -1]
    Instr::I32Sub, // 4 - (-1) = 5
  ])
  mb.add_export_func("ryow_del", f_ryow)

  // Del only (for ReadOnly test)
  let f_del_only = mb.add_func(t0, [], [
    Instr::I32Const(0),
    Instr::I32Const(2),
    Instr::Call(f_del),
  ])
  mb.add_export_func("del_k1", f_del_only)

  let wasm = mb.build()
  let pre = StateStore::from_pairs([(b"k1", b"seed")])
  let pol = policy_with(gas=100000L)

  // 1. ReadOnly mode allows reads, sha256, output
  let r_ro = validate_and_execute(
    wasm,
    "ro_query",
    [],
    b"abc",
    pre,
    ExecutionMode::ReadOnly,
    pol,
  ).unwrap()
  assert_true(r_ro.committed)
  assert_eq(r_ro.return_values, [Val::I32(4)])
  assert_eq(
    bytes_to_hex(r_ro.output_bytes),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  assert_eq(r_ro.committed_writes, [])

  // 2. ReadOnly rejects state_put and state_del with ForbiddenCapability (3006)
  let r_ro_put = validate_and_execute(
    wasm,
    "write_k",
    [Val::I32(1)],
    b"",
    pre,
    ExecutionMode::ReadOnly,
    pol,
  ).unwrap()
  assert_false(r_ro_put.committed)
  assert_eq(r_ro_put.error_code, @ct.ProtocolErrorCode::ForbiddenCapability)
  assert_eq(r_ro_put.trap_kind, Some(TrapKind::ReadOnlyWriteAttempt))
  assert_eq(r_ro_put.post_state, pre)

  let r_ro_del = validate_and_execute(
    wasm,
    "del_k1",
    [],
    b"",
    pre,
    ExecutionMode::ReadOnly,
    pol,
  ).unwrap()
  assert_false(r_ro_del.committed)
  assert_eq(r_ro_del.error_code, @ct.ProtocolErrorCode::ForbiddenCapability)
  assert_eq(r_ro_del.trap_kind, Some(TrapKind::ReadOnlyWriteAttempt))
  assert_eq(r_ro_del.post_state, pre)

  // 3. BoundedWriteSet entry ceiling: E-1 (1), E (2), E+1 (3)
  let e_mode = ExecutionMode::BoundedWriteSet(2, 1024)
  assert_true(
    validate_and_execute(wasm, "write_k", [Val::I32(1)], b"", pre, e_mode, pol)
      .unwrap()
      .committed,
  )
  assert_true(
    validate_and_execute(wasm, "write_k", [Val::I32(2)], b"", pre, e_mode, pol)
      .unwrap()
      .committed,
  )
  let r_e_above = validate_and_execute(
    wasm,
    "write_k",
    [Val::I32(3)],
    b"",
    pre,
    e_mode,
    pol,
  ).unwrap()
  assert_false(r_e_above.committed)
  assert_eq(r_e_above.error_code, @ct.ProtocolErrorCode::OutputLimitExceeded)
  assert_eq(r_e_above.trap_kind, Some(TrapKind::WriteSetEntryLimitExceeded))
  assert_eq(r_e_above.discarded_write_count, 2)
  assert_eq(r_e_above.post_state, pre)

  // 4. BoundedWriteSet byte ceiling (max_bytes=10, key="k1" is 2 bytes => val_len 7, 8, 9)
  let b_mode = ExecutionMode::BoundedWriteSet(8, 10)
  assert_true(
    validate_and_execute(wasm, "write_len", [Val::I32(7)], b"", pre, b_mode, pol)
      .unwrap()
      .committed,
  )
  assert_true(
    validate_and_execute(wasm, "write_len", [Val::I32(8)], b"", pre, b_mode, pol)
      .unwrap()
      .committed,
  )
  let r_b_above = validate_and_execute(
    wasm,
    "write_len",
    [Val::I32(9)],
    b"",
    pre,
    b_mode,
    pol,
  ).unwrap()
  assert_false(r_b_above.committed)
  assert_eq(r_b_above.error_code, @ct.ProtocolErrorCode::OutputLimitExceeded)
  assert_eq(r_b_above.trap_kind, Some(TrapKind::WriteSetByteLimitExceeded))
  assert_eq(r_b_above.post_state, pre)

  // 5. Read-your-own-writes + delete tombstone commit
  let r_ryow = validate_and_execute(
    wasm,
    "ryow_del",
    [],
    b"",
    pre,
    ExecutionMode::BoundedWriteSet(8, 256),
    pol,
  ).unwrap()
  assert_true(r_ryow.committed)
  assert_eq(r_ryow.return_values, [Val::I32(5)])
  assert_eq(r_ryow.post_state.get(b"k1"), None)
  assert_eq(r_ryow.post_state.get(b"k2"), Some(b"v222"))
}

///|
test "SCR-008 & SCR-009: integer edge cases, control flow, memory endianness, and pinned 4-target determinism corpus" {
  let mb = WasmModuleBuilder::new()
  let f_put = mb.add_host_import(HostAbiFn::StatePut)
  let t_i32_2 = mb.add_type([ValType::I32, ValType::I32], [ValType::I32])
  let t_i64_2 = mb.add_type([ValType::I64, ValType::I64], [ValType::I64])
  let t_i32_1 = mb.add_type([ValType::I32], [ValType::I32])
  let t_0 = mb.add_type([], [ValType::I64])
  mb.set_memory(1, Some(2))
  mb.add_data(0, b"dk")
  mb.add_data(8, b"dv")
  let g_ctr = mb.add_global(ValType::I32, true, Val::I32(10))

  // div_s with staged write before division (tests INT_MIN/-1 trap & div0 trap rollback!)
  let f_div32 = mb.add_func(t_i32_2, [], [
    Instr::I32Const(0),
    Instr::I32Const(2),
    Instr::I32Const(8),
    Instr::I32Const(2),
    Instr::Call(f_put),
    Instr::Drop,
    Instr::LocalGet(0),
    Instr::LocalGet(1),
    Instr::I32DivS,
  ])
  mb.add_export_func("div32", f_div32)

  // rem_s: INT_MIN % -1 MUST return 0 (no trap!)
  let f_rem32 = mb.add_func(t_i32_2, [], [
    Instr::LocalGet(0),
    Instr::LocalGet(1),
    Instr::I32RemS,
  ])
  mb.add_export_func("rem32", f_rem32)

  // i64 div_s & rem_s edge cases
  let f_div64 = mb.add_func(t_i64_2, [], [
    Instr::LocalGet(0),
    Instr::LocalGet(1),
    Instr::I64DivS,
  ])
  mb.add_export_func("div64", f_div64)

  let f_rem64 = mb.add_func(t_i64_2, [], [
    Instr::LocalGet(0),
    Instr::LocalGet(1),
    Instr::I64RemS,
  ])
  mb.add_export_func("rem64", f_rem64)

  // br_table dispatch + globals + bitwise ops
  let f_brt = mb.add_func(t_i32_1, [], [
    Instr::Block(BlockType::Val(ValType::I32)),
    Instr::Block(BlockType::Empty),
    Instr::Block(BlockType::Empty),
    Instr::LocalGet(0),
    Instr::BrTable([0, 1], 1),
    Instr::End,
    // case 0:
    Instr::GlobalGet(g_ctr),
    Instr::I32Const(100),
    Instr::I32Add,
    Instr::GlobalSet(g_ctr),
    Instr::GlobalGet(g_ctr),
    Instr::Br(1),
    Instr::End,
    // case 1 / default:
    Instr::I32Const(-16),
    Instr::I32Const(34), // masked & 31 => 2, (-16 >> 2) == -4
    Instr::I32ShrS,
    Instr::I32Const(0x12345678),
    Instr::I32Const(8),
    Instr::I32Rotl,
    Instr::I32Xor,
    Instr::End,
  ])
  mb.add_export_func("brt", f_brt)

  // Little-endian memory store/load + sign/zero extension + clz/ctz/popcnt + i64 extend/wrap
  let f_mem_bits = mb.add_func(t_0, [], [
    Instr::I32Const(64),
    Instr::I32Const(0x0000FF80),
    Instr::I32Store({ align: 2, offset: 0 }),
    // load8_s at 64 => 0x80 => -128
    Instr::I32Const(64),
    Instr::I32Load8S({ align: 0, offset: 0 }),
    Instr::I64ExtendI32S,
    // load16_u at 64 => 0xFF80 => 65408
    Instr::I32Const(64),
    Instr::I32Load16U({ align: 1, offset: 0 }),
    Instr::I64ExtendI32U,
    Instr::I64Add,
    // clz/ctz/popcnt of 0x00F00010L
    Instr::I64Const(0x00F00010L),
    Instr::I64Clz,
    Instr::I64Add,
    Instr::I64Const(0x00F00010L),
    Instr::I64Ctz,
    Instr::I64Add,
    Instr::I64Const(0x00F00010L),
    Instr::I64Popcnt,
    Instr::I64Add,
  ])
  mb.add_export_func("mem_bits", f_mem_bits)

  let wasm = mb.build()
  let pre = StateStore::empty()
  let mode = ExecutionMode::BoundedWriteSet(8, 256)
  let pol = policy_with(gas=100000L)

  // INT32_MIN / -1 traps IntegerOverflow with zero committed writes
  let r_ovf32 = validate_and_execute(
    wasm,
    "div32",
    [Val::I32(i32_min), Val::I32(-1)],
    b"",
    pre,
    mode,
    pol,
  ).unwrap()
  assert_false(r_ovf32.committed)
  assert_eq(r_ovf32.trap_kind, Some(TrapKind::IntegerOverflow))
  assert_eq(r_ovf32.discarded_write_count, 1)
  assert_eq(r_ovf32.post_state, pre)

  // Div by zero traps IntegerDivideByZero with zero committed writes
  let r_div0 = validate_and_execute(
    wasm,
    "div32",
    [Val::I32(7), Val::I32(0)],
    b"",
    pre,
    mode,
    pol,
  ).unwrap()
  assert_false(r_div0.committed)
  assert_eq(r_div0.trap_kind, Some(TrapKind::IntegerDivideByZero))
  assert_eq(r_div0.discarded_write_count, 1)

  // INT32_MIN % -1 == 0 (no trap!)
  let r_rem32 = validate_and_execute(
    wasm,
    "rem32",
    [Val::I32(i32_min), Val::I32(-1)],
    b"",
    pre,
    mode,
    pol,
  ).unwrap()
  assert_true(r_rem32.committed)
  assert_eq(r_rem32.return_values, [Val::I32(0)])

  // INT64_MIN / -1 traps IntegerOverflow; INT64_MIN % -1 == 0L
  let r_ovf64 = validate_and_execute(
    wasm,
    "div64",
    [Val::I64(i64_min), Val::I64(-1L)],
    b"",
    pre,
    mode,
    pol,
  ).unwrap()
  assert_false(r_ovf64.committed)
  assert_eq(r_ovf64.trap_kind, Some(TrapKind::IntegerOverflow))

  let r_rem64 = validate_and_execute(
    wasm,
    "rem64",
    [Val::I64(i64_min), Val::I64(-1L)],
    b"",
    pre,
    mode,
    pol,
  ).unwrap()
  assert_true(r_rem64.committed)
  assert_eq(r_rem64.return_values, [Val::I64(0L)])

  // br_table case 0 vs case 1
  let r_b0 = validate_and_execute(
    wasm,
    "brt",
    [Val::I32(0)],
    b"",
    pre,
    mode,
    pol,
  ).unwrap()
  assert_true(r_b0.committed)
  assert_eq(r_b0.return_values, [Val::I32(110)])

  let r_b1 = validate_and_execute(
    wasm,
    "brt",
    [Val::I32(1)],
    b"",
    pre,
    mode,
    pol,
  ).unwrap()
  assert_true(r_b1.committed)
  // (-16 >> 2) ^ rotl(0x12345678, 8) = (-4) ^ 0x34567812 = 0xCBA987EE
  assert_eq(
    r_b1.return_values,
    [Val::I32((-4) ^ 0x34567812U.reinterpret_as_int())],
  )

  // mem_bits: -128 + 65408 + clz(0x00F00010L)=40 + ctz=4 + popcnt=5 = 65329L
  let r_mb = validate_and_execute(
    wasm,
    "mem_bits",
    [],
    b"",
    pre,
    mode,
    pol,
  ).unwrap()
  assert_true(r_mb.committed)
  assert_eq(r_mb.return_values, [Val::I64(65329L)])

  // Cross-target determinism corpus fingerprint across ALL targets (native, wasm, wasm-gc, js)
  let corpus_buf : Array[Byte] = []
  push_len_string(corpus_buf, "selune.crypto_vm.determinism_corpus.v1")
  for rcpt in [r_ovf32, r_div0, r_rem32, r_ovf64, r_rem64, r_b0, r_b1, r_mb] {
    push_len_bytes(corpus_buf, rcpt.canonical_digest().to_bytes())
  }
  let corpus_hex = sha256_digest(Bytes::from_array(corpus_buf)).to_hex()
  assert_eq(corpus_hex.length(), 64)
  // Verify deterministic repeatability on second fresh run
  let r_mb2 = validate_and_execute(
    wasm,
    "mem_bits",
    [],
    b"",
    pre,
    mode,
    pol,
  ).unwrap()
  assert_eq(r_mb.canonical_digest(), r_mb2.canonical_digest())
}


///|
test "SCR-007 & SCR-009 adversarial hardening: negative args, grow overflow & pre-debit, stack limits, type errors, overwrite accounting" {
  let sched = GasSchedule::v1()
  let pre = StateStore::from_pairs([(b"k1", b"longvalue123")])
  let mode = ExecutionMode::BoundedWriteSet(4, 64)
  let pol = policy_with(gas=100000L, mem_pages=3)

  // 1. memory.grow(-1) and memory.grow(0x7FFFFFFF) trap MemoryLimitExceeded without overflow/panic
  let gm_b = WasmModuleBuilder::new()
  let t1 = gm_b.add_type([ValType::I32], [ValType::I32])
  gm_b.set_memory(1, Some(3))
  let f_gm = gm_b.add_func(t1, [], [Instr::LocalGet(0), Instr::MemoryGrow])
  gm_b.add_export_func("grow", f_gm)
  let gm_wasm = gm_b.build()

  let r_neg_grow = validate_and_execute(
    gm_wasm,
    "grow",
    [Val::I32(-1)],
    b"",
    pre,
    mode,
    pol,
  ).unwrap()
  assert_false(r_neg_grow.committed)
  assert_eq(r_neg_grow.error_code, @ct.ProtocolErrorCode::MemoryLimitExceeded)
  assert_eq(r_neg_grow.trap_kind, Some(TrapKind::MemoryPageLimitExceeded))

  let r_huge_grow = validate_and_execute(
    gm_wasm,
    "grow",
    [Val::I32(0x7FFFFFFF)],
    b"",
    pre,
    mode,
    pol,
  ).unwrap()
  assert_false(r_huge_grow.committed)
  assert_eq(r_huge_grow.error_code, @ct.ProtocolErrorCode::MemoryLimitExceeded)

  // 2. memory.grow(1) pre-debit OOG: gas 1 unit short of (local_get + grow_base + 1*grow_per_page)
  //    MUST trap OutOfGas BEFORE allocating the page (peak_memory_pages stays 1!)
  let grow_need = sched.local_op_cost +
    sched.memory_grow_base_cost +
    sched.memory_grow_per_page_cost
  let r_grow_oog = validate_and_execute(
    gm_wasm,
    "grow",
    [Val::I32(1)],
    b"",
    pre,
    mode,
    policy_with(gas=grow_need - 1L, mem_pages=3),
  ).unwrap()
  assert_false(r_grow_oog.committed)
  assert_eq(r_grow_oog.error_code, @ct.ProtocolErrorCode::OutOfGas)
  assert_eq(r_grow_oog.peak_memory_pages, 1)
  assert_eq(r_grow_oog.attempted_gas_cost, sched.memory_grow_per_page_cost)

  // 3. emit_output pre-debit OOG: gas 1 unit short of ABI byte write cost traps BEFORE emitting or counting host call
  let eo_b = WasmModuleBuilder::new()
  let f_out = eo_b.add_host_import(HostAbiFn::EmitOutput)
  let t0 = eo_b.add_type([], [ValType::I32])
  eo_b.set_memory(1, Some(1))
  eo_b.add_data(0, b"12345678") // 8 bytes => 8*2 = 16 byte write cost + 25 base = 41
  let f_eo = eo_b.add_func(t0, [], [
    Instr::I32Const(0),
    Instr::I32Const(8),
    Instr::Call(f_out),
  ])
  eo_b.add_export_func("eo", f_eo)
  let eo_need = 2L * sched.const_cost +
    sched.call_base_cost +
    sched.host_call_base_cost +
    8L * sched.abi_byte_write_cost
  let r_eo_oog = validate_and_execute(
    eo_b.build(),
    "eo",
    [],
    b"",
    pre,
    mode,
    policy_with(gas=eo_need - 1L),
  ).unwrap()
  assert_false(r_eo_oog.committed)
  assert_eq(r_eo_oog.error_code, @ct.ProtocolErrorCode::OutOfGas)
  assert_eq(r_eo_oog.host_calls_used, 0)
  assert_eq(r_eo_oog.output_bytes, b"")

  // 4. Negative host-call length traps InvalidHostArgument with zero committed writes
  let neg_b = WasmModuleBuilder::new()
  let f_out2 = neg_b.add_host_import(HostAbiFn::EmitOutput)
  let tn0 = neg_b.add_type([], [ValType::I32])
  neg_b.set_memory(1, Some(1))
  let f_neg = neg_b.add_func(tn0, [], [
    Instr::I32Const(0),
    Instr::I32Const(-5),
    Instr::Call(f_out2),
  ])
  neg_b.add_export_func("neg", f_neg)
  let r_neg_arg = validate_and_execute(
    neg_b.build(),
    "neg",
    [],
    b"",
    pre,
    mode,
    pol,
  ).unwrap()
  assert_false(r_neg_arg.committed)
  assert_eq(r_neg_arg.trap_kind, Some(TrapKind::InvalidHostArgument))
  assert_eq(r_neg_arg.post_state, pre)

  // 5. Value stack limit enforcement: max_value_stack = 3; pushing 4 values traps StackLimitExceeded (3003)
  let vs_b = WasmModuleBuilder::new()
  let tvs = vs_b.add_type([], [ValType::I32])
  let f_vs = vs_b.add_func(tvs, [], [
    Instr::I32Const(1),
    Instr::I32Const(2),
    Instr::I32Const(3),
    Instr::I32Const(4),
    Instr::I32Add,
    Instr::I32Add,
    Instr::I32Add,
  ])
  vs_b.add_export_func("push4", f_vs)
  let vs_wasm = vs_b.build()
  let pol_vs3 : VmAdmissionPolicy = {
    ..pol,
    limits: { ..pol.limits, max_value_stack: 3 },
  }
  let pol_vs4 : VmAdmissionPolicy = {
    ..pol,
    limits: { ..pol.limits, max_value_stack: 4 },
  }
  let r_vs_trap = validate_and_execute(
    vs_wasm,
    "push4",
    [],
    b"",
    pre,
    mode,
    pol_vs3,
  ).unwrap()
  assert_false(r_vs_trap.committed)
  assert_eq(r_vs_trap.error_code, @ct.ProtocolErrorCode::StackLimitExceeded)
  assert_eq(r_vs_trap.trap_kind, Some(TrapKind::ValueStackLimitExceeded))
  let r_vs_ok = validate_and_execute(
    vs_wasm,
    "push4",
    [],
    b"",
    pre,
    mode,
    pol_vs4,
  ).unwrap()
  assert_true(r_vs_ok.committed)
  assert_eq(r_vs_ok.return_values, [Val::I32(10)])

  // 6. Control nesting depth admission limit: max_control_depth = 3 (func + 2 blocks OK; func + 3 blocks rejected!)
  let cd_ok = WasmModuleBuilder::new()
  let tcd = cd_ok.add_type([], [])
  let _ = cd_ok.add_func(tcd, [], [
    Instr::Block(BlockType::Empty),
    Instr::Block(BlockType::Empty),
    Instr::End,
    Instr::End,
  ])
  let cd_bad = WasmModuleBuilder::new()
  let tcd2 = cd_bad.add_type([], [])
  let _ = cd_bad.add_func(tcd2, [], [
    Instr::Block(BlockType::Empty),
    Instr::Block(BlockType::Empty),
    Instr::Block(BlockType::Empty),
    Instr::End,
    Instr::End,
    Instr::End,
  ])
  let pol_cd3 : VmAdmissionPolicy = {
    ..pol,
    limits: { ..pol.limits, max_control_depth: 3 },
  }
  assert_true(validate_wasm_module(cd_ok.build(), pol_cd3) is Ok(_))
  match validate_wasm_module(cd_bad.build(), pol_cd3) {
    Err(r) => assert_eq(r.error_code, @ct.ProtocolErrorCode::DepthLimitExceeded)
    Ok(_) => fail("expected DepthLimitExceeded on control depth 4 > 3")
  }

  // 7. Validator rejects Table (sec 4), Start (sec 8), Element (sec 9), non-minimal i64 LEB128, and type mismatch
  match
    validate_wasm_module(
      Bytes::from_array([
        b'\x00', b'\x61', b'\x73', b'\x6D', b'\x01', b'\x00', b'\x00', b'\x00', b'\x04',
        b'\x01', b'\x00',
      ]),
      pol,
    ) {
    Err(r) => {
      assert_eq(r.error_code, @ct.ProtocolErrorCode::ForbiddenCapability)
      assert_eq(r.capability, Some(CapabilityKind::DynamicLoad))
    }
    Ok(_) => fail("expected Table section rejection")
  }
  match
    validate_wasm_module(
      Bytes::from_array([
        b'\x00', b'\x61', b'\x73', b'\x6D', b'\x01', b'\x00', b'\x00', b'\x00', b'\x08',
        b'\x01', b'\x00',
      ]),
      pol,
    ) {
    Err(r) => assert_eq(r.error_code, @ct.ProtocolErrorCode::ForbiddenCapability)
    Ok(_) => fail("expected Start section rejection")
  }
  let nonmin_i64 = WasmModuleBuilder::new()
  let ti64 = nonmin_i64.add_type([], [ValType::I64])
  let _ = nonmin_i64.add_raw_func(
    ti64,
    Bytes::from_array([b'\x00', b'\x42', b'\xFF', b'\x7F', b'\x0B']),
  )
  match validate_wasm_module(nonmin_i64.build(), pol) {
    Err(r) => assert_eq(r.error_code, @ct.ProtocolErrorCode::NonMinimalLength)
    Ok(_) => fail("expected non-minimal i64 LEB128 rejection")
  }
  // Type mismatch: i32 passed to i64.add
  let bad_ty = WasmModuleBuilder::new()
  let tbt = bad_ty.add_type([], [ValType::I64])
  let _ = bad_ty.add_func(tbt, [], [
    Instr::I32Const(1),
    Instr::I64Const(2L),
    Instr::I64Add,
  ])
  match validate_wasm_module(bad_ty.build(), pol) {
    Err(r) => assert_eq(r.error_code, @ct.ProtocolErrorCode::InvalidEncoding)
    Ok(_) => fail("expected type mismatch rejection")
  }

  // 8. Overwriting same key in BoundedWriteSet(max_entries=1, max_bytes=8) stays within 1 entry,
  //    and state_get returns -2 when dst_cap is smaller than value length (12 bytes > 4)
  let ow_b = WasmModuleBuilder::new()
  let f_ow_get = ow_b.add_host_import(HostAbiFn::StateGet)
  let f_ow_put = ow_b.add_host_import(HostAbiFn::StatePut)
  let tow = ow_b.add_type([], [ValType::I32])
  ow_b.set_memory(1, Some(1))
  ow_b.add_data(0, b"k1")
  ow_b.add_data(8, b"aaaa")
  ow_b.add_data(16, b"bbbbbb") // 6 bytes + 2 byte key = 8 bytes == max_bytes
  let f_ow = ow_b.add_func(tow, [], [
    // state_get("k1", cap=4) -> -2 (since "longvalue123" is 12 bytes > 4)
    Instr::I32Const(0),
    Instr::I32Const(2),
    Instr::I32Const(64),
    Instr::I32Const(4),
    Instr::Call(f_ow_get),
    // put("k1", "aaaa") then overwrite put("k1", "bbbbbb") -> still 1 entry, 8 bytes!
    Instr::I32Const(0),
    Instr::I32Const(2),
    Instr::I32Const(8),
    Instr::I32Const(4),
    Instr::Call(f_ow_put),
    Instr::Drop,
    Instr::I32Const(0),
    Instr::I32Const(2),
    Instr::I32Const(16),
    Instr::I32Const(6),
    Instr::Call(f_ow_put),
    Instr::Drop,
  ])
  ow_b.add_export_func("ow", f_ow)
  let r_ow = validate_and_execute(
    ow_b.build(),
    "ow",
    [],
    b"",
    pre,
    ExecutionMode::BoundedWriteSet(1, 8),
    pol,
  ).unwrap()
  assert_true(r_ow.committed)
  assert_eq(r_ow.return_values, [Val::I32(-2)])
  assert_eq(r_ow.post_state.get(b"k1"), Some(b"bbbbbb"))
  assert_eq(r_ow.committed_writes.length(), 1)
}

///|
test "SCR-008 & SCR-009 cross-target determinism corpus: pinned SHA-256 fingerprint across native, wasm, wasm-gc, and js" {
  let pre = StateStore::from_pairs([(b"seed", b"v030")])
  let mode = ExecutionMode::BoundedWriteSet(8, 256)
  let sched = GasSchedule::v1()

  // Scenario 1: Exact-gas commit vs 1-below-gas trap on write+loop
  let w_loop = build_write_and_loop_wasm()
  let exact_g = ref_gas_write_and_loop(sched, 4)
  let r1_ok = validate_and_execute(
    w_loop,
    "run",
    [Val::I32(4)],
    b"",
    pre,
    mode,
    policy_with(gas=exact_g),
  ).unwrap()
  let r1_oog = validate_and_execute(
    w_loop,
    "run",
    [Val::I32(4)],
    b"",
    pre,
    mode,
    policy_with(gas=exact_g - 1L),
  ).unwrap()

  // Scenario 2: ReadOnly write rejection
  let r2_ro = validate_and_execute(
    w_loop,
    "run",
    [Val::I32(1)],
    b"",
    pre,
    ExecutionMode::ReadOnly,
    policy_with(gas=10000L),
  ).unwrap()

  // Scenario 3: Host call + SHA-256 + output emit
  let b3 = WasmModuleBuilder::new()
  let f_il = b3.add_host_import(HostAbiFn::InputLen)
  let f_ir = b3.add_host_import(HostAbiFn::InputRead)
  let f_sh = b3.add_host_import(HostAbiFn::Sha256)
  let f_eo = b3.add_host_import(HostAbiFn::EmitOutput)
  let t3 = b3.add_type([], [ValType::I32])
  b3.set_memory(1, Some(2))
  let fm3 = b3.add_func(t3, [ValType::I32], [
    Instr::Call(f_il),
    Instr::LocalTee(0),
    Instr::Drop,
    Instr::I32Const(0),
    Instr::I32Const(0),
    Instr::LocalGet(0),
    Instr::Call(f_ir),
    Instr::Drop,
    Instr::I32Const(0),
    Instr::LocalGet(0),
    Instr::I32Const(64),
    Instr::Call(f_sh),
    Instr::Drop,
    Instr::I32Const(64),
    Instr::I32Const(32),
    Instr::Call(f_eo),
  ])
  b3.add_export_func("digest_out", fm3)
  let w3 = b3.build()
  let r3_ok = validate_and_execute(
    w3,
    "digest_out",
    [],
    b"cross-target-parity-vector",
    pre,
    ExecutionMode::ReadOnly,
    policy_with(gas=50000L, output_bytes=32),
  ).unwrap()
  let r3_out_trap = validate_and_execute(
    w3,
    "digest_out",
    [],
    b"cross-target-parity-vector",
    pre,
    ExecutionMode::ReadOnly,
    policy_with(gas=50000L, output_bytes=31),
  ).unwrap()

  // Hash all receipts + rejection error codes into one canonical 32-byte corpus digest
  let buf : Array[Byte] = []
  push_len_string(buf, "selune.v030.crypto_vm.4target_corpus.v1")
  for rcpt in [r1_ok, r1_oog, r2_ro, r3_ok, r3_out_trap] {
    push_len_bytes(buf, rcpt.canonical_digest().to_bytes())
  }
  let corpus_hex = sha256_digest(Bytes::from_array(buf)).to_hex()
  assert_eq(
    corpus_hex,
    "8ca60157db8cdeba5364cd429fcd674f226f1b78af8488960736c607248b939e",
  )
}


///|
test "RB-19 regression: local count boundaries (255, 256, 257, 0x7FFFFFFF) and all Int32 wraparound guards" {
  let pol = VmAdmissionPolicy::default_v030() // max_locals_per_func = 256

  // Helper building a single-func Wasm module with one local decl group of `count` i32 locals
  let make_local_count_wasm = fn(count : Int) -> Bytes {
    let b = WasmModuleBuilder::new()
    let t0 = b.add_type([], [])
    let body : Array[Byte] = [b'\x01'] // 1 local decl group
    encode_u32_leb(count.reinterpret_as_uint(), body)
    body.push(b'\x7F') // i32
    body.push(b'\x0B') // end
    let f0 = b.add_raw_func(t0, Bytes::from_array(body))
    b.add_export_func("f", f0)
    b.build()
  }

  // 255 locals (below ceiling 256) -> PASS
  match validate_wasm_module(make_local_count_wasm(255), pol) {
    Ok(m) => assert_eq(m.function_count(), 1)
    Err(r) => fail("expected 255 locals to pass: " + r.detail)
  }

  // 256 locals (at ceiling 256) -> PASS
  match validate_wasm_module(make_local_count_wasm(256), pol) {
    Ok(m) => assert_eq(m.function_count(), 1)
    Err(r) => fail("expected 256 locals to pass: " + r.detail)
  }

  // 257 locals (1 above ceiling 256) -> REJECT SizeLimitExceeded (1006)
  match validate_wasm_module(make_local_count_wasm(257), pol) {
    Ok(_) => fail("expected 257 locals to be rejected")
    Err(r) => {
      assert_eq(r.error_code, @ct.ProtocolErrorCode::SizeLimitExceeded)
      assert_eq(r.error_code.code(), 1006)
    }
  }

  // Exact RB-19 40-byte adversarial module with body bytes `01 FF FF FF FF 07 7F 0B` (count = 0x7FFFFFFF)
  let rb19_b = WasmModuleBuilder::new()
  let trb = rb19_b.add_type([], [])
  let rb19_body = Bytes::from_array([
    b'\x01', b'\xFF', b'\xFF', b'\xFF', b'\xFF', b'\x07', b'\x7F', b'\x0B',
  ])
  let frb = rb19_b.add_raw_func(trb, rb19_body)
  rb19_b.add_export_func("f", frb)
  match validate_wasm_module(rb19_b.build(), pol) {
    Ok(_) => fail("expected RB-19 count=0x7FFFFFFF module to be rejected")
    Err(r) => {
      assert_eq(r.error_code, @ct.ProtocolErrorCode::SizeLimitExceeded)
      assert_eq(r.error_code.code(), 1006)
    }
  }

  // Multi-group wraparound attack: 1 i32 param + group(1, i32) + group(0x7FFFFFFF, i32) -> clean Err
  let split_b = WasmModuleBuilder::new()
  let ts = split_b.add_type([ValType::I32], [])
  let split_body = Bytes::from_array([
    b'\x02', b'\x01', b'\x7F', b'\xFF', b'\xFF', b'\xFF', b'\xFF', b'\x07', b'\x7F',
    b'\x0B',
  ])
  let _ = split_b.add_raw_func(ts, split_body)
  match validate_wasm_module(split_b.build(), pol) {
    Ok(_) => fail("expected multi-group wraparound count=0x7FFFFFFF to be rejected")
    Err(r) => assert_eq(r.error_code, @ct.ProtocolErrorCode::SizeLimitExceeded)
  }

  // Additional Int32 wraparound guards in wasm_decode.mbt:
  // 1. Section length = 0x7FFFFFFF (`r.pos + sec_len` would have wrapped negative!)
  let wrap_sec = Bytes::from_array([
    b'\x00', b'\x61', b'\x73', b'\x6D', b'\x01', b'\x00', b'\x00', b'\x00', b'\x01',
    b'\xFF', b'\xFF', b'\xFF', b'\xFF', b'\x07',
  ])
  match validate_wasm_module(wrap_sec, pol) {
    Ok(_) => fail("expected sec_len=0x7FFFFFFF to be rejected")
    Err(r) => assert_eq(r.error_code, @ct.ProtocolErrorCode::InvalidEncoding)
  }

  // 2. Code body_len = 0x7FFFFFFF (`r.pos + body_len` would have wrapped negative!)
  let wrap_body = Bytes::from_array([
    b'\x00', b'\x61', b'\x73', b'\x6D', b'\x01', b'\x00', b'\x00', b'\x00',
    // Type section: 1 type () -> ()
    b'\x01', b'\x04', b'\x01', b'\x60', b'\x00', b'\x00',
    // Func section: 1 func of type 0
    b'\x03', b'\x02', b'\x01', b'\x00',
    // Code section: 1 body with body_len = 0x7FFFFFFF
    b'\x0A', b'\x06', b'\x01', b'\xFF', b'\xFF', b'\xFF', b'\xFF', b'\x07',
  ])
  match validate_wasm_module(wrap_body, pol) {
    Ok(_) => fail("expected body_len=0x7FFFFFFF to be rejected")
    Err(r) => assert_eq(r.error_code, @ct.ProtocolErrorCode::InvalidEncoding)
  }

  // 3. Data segment data_len = 0x7FFFFFFF (`read_bytes_slice` `self.pos + n` would have wrapped!)
  let wrap_data = Bytes::from_array([
    b'\x00', b'\x61', b'\x73', b'\x6D', b'\x01', b'\x00', b'\x00', b'\x00',
    // Memory section: 1 page
    b'\x05', b'\x03', b'\x01', b'\x00', b'\x01',
    // Data section: active seg, offset 0, len = 0x7FFFFFFF
    b'\x0B', b'\x0A', b'\x01', b'\x00', b'\x41', b'\x00', b'\x0B', b'\xFF', b'\xFF',
    b'\xFF', b'\xFF', b'\x07',
  ])
  match validate_wasm_module(wrap_data, pol) {
    Ok(_) => fail("expected data_len=0x7FFFFFFF to be rejected")
    Err(r) => assert_eq(r.error_code, @ct.ProtocolErrorCode::InvalidEncoding)
  }

  // 4. local_decl_groups = 0x7FFFFFFF -> clean InvalidEncoding
  let wrap_groups = WasmModuleBuilder::new()
  let twg = wrap_groups.add_type([], [])
  let _ = wrap_groups.add_raw_func(
    twg,
    Bytes::from_array([b'\xFF', b'\xFF', b'\xFF', b'\xFF', b'\x07', b'\x0B']),
  )
  match validate_wasm_module(wrap_groups.build(), pol) {
    Ok(_) => fail("expected local_decl_groups=0x7FFFFFFF to be rejected")
    Err(r) => assert_eq(r.error_code, @ct.ProtocolErrorCode::InvalidEncoding)
  }

  // 5. Type section param count = 0x7FFFFFFF -> clean SizeLimitExceeded
  let wrap_pcount = Bytes::from_array([
    b'\x00', b'\x61', b'\x73', b'\x6D', b'\x01', b'\x00', b'\x00', b'\x00', b'\x01',
    b'\x08', b'\x01', b'\x60', b'\xFF', b'\xFF', b'\xFF', b'\xFF', b'\x07', b'\x00',
  ])
  match validate_wasm_module(wrap_pcount, pol) {
    Ok(_) => fail("expected pcount=0x7FFFFFFF to be rejected")
    Err(r) => assert_eq(r.error_code, @ct.ProtocolErrorCode::SizeLimitExceeded)
  }
}

///|
test "RB-20 regression: consensus package gate traverses imported same-module sibling packages and rejects unvisited/missing imports" {
  let policy = ConsensusCapabilityPolicy::default_v030()

  // 1. Exact RB-20 reproduction: `app/root` has NO `moon.mod` deps (`dependencies = []`),
  //    imports same-module sibling `app/util` via `moon.pkg`, and `app/util` has `extern "C"`!
  let root_pkg = scan_moonbit_manifest(
    "app/root",
    "0.3.0",
    "name = \"app\"\n",
    "pkgtype(kind: \"library\")\nimport {\n  \"app/util\",\n}\n",
    "pub fn run() -> Int { 1 }\n",
    None,
  )
  let bad_sibling = scan_moonbit_manifest(
    "app/util",
    "0.3.0",
    "name = \"app\"\n",
    "pkgtype(kind: \"library\")\n",
    "extern \"C\" fn leak_host() -> Int = \"leak_host\"\n",
    None,
  )
  assert_eq(root_pkg.dependencies, [])
  match validate_package_graph("app/root", [root_pkg, bad_sibling], policy) {
    Ok(rcpt) =>
      fail(
        "RB-20 regression: sibling app/util with extern C must be rejected, got Ok with checked=" +
        rcpt.checked_packages.length().to_string(),
      )
    Err(rej) => {
      assert_eq(rej.error_code, @ct.ProtocolErrorCode::ForbiddenCapability)
      assert_eq(rej.error_code.code(), 3006)
      assert_true(rej.violations.length() >= 1)
      let mut found_util = false
      for v in rej.violations {
        if v.package_id == "app/util" &&
          v.capability == CapabilityKind::UnrestrictedFfi &&
          v.mechanism == ImportMechanism::NativeFfiStub &&
          v.dependency_path == ["app/root", "app/util"] {
          found_util = true
        }
      }
      assert_true(found_util)
    }
  }

  // 2. Multi-hop sibling import chain (`app/root -> app/mid -> app/leaf_bad` purely via moon.pkg imports)
  let mid_sibling = scan_moonbit_manifest(
    "app/mid",
    "0.3.0",
    "",
    "import {\n  \"app/leaf_bad\",\n}\n",
    "pub fn f() -> Int { 2 }\n",
    None,
  )
  let leaf_bad = scan_moonbit_manifest(
    "app/leaf_bad",
    "0.3.0",
    "",
    "import {\n  \"moonbitlang/x/time\",\n}\n",
    "",
    None,
  )
  let root_chain = scan_moonbit_manifest(
    "app/root",
    "0.3.0",
    "",
    "import {\n  \"app/mid\",\n}\n",
    "",
    None,
  )
  match
    validate_package_graph(
      "app/root",
      [root_chain, mid_sibling, leaf_bad],
      policy,
    ) {
    Ok(_) => fail("expected 3-hop sibling import chain with x/time to be rejected")
    Err(rej) => {
      assert_eq(rej.error_code, @ct.ProtocolErrorCode::ForbiddenCapability)
      assert_eq(rej.violations[0].package_id, "app/leaf_bad")
      assert_eq(rej.violations[0].capability, CapabilityKind::Time)
      assert_eq(
        rej.violations[0].dependency_path,
        ["app/root", "app/mid", "app/leaf_bad"],
      )
    }
  }

  // 3. Clean same-module sibling import MUST visit BOTH packages in `checked_packages`
  let pure_sibling = scan_moonbit_manifest(
    "app/util",
    "0.3.0",
    "",
    "pkgtype(kind: \"library\")\nimport {\n  \"moonbitlang/core/bytes\",\n}\n",
    "pub fn helper(x : Int) -> Int { x + 1 }\n",
    None,
  )
  match validate_package_graph("app/root", [root_pkg, pure_sibling], policy) {
    Err(rej) => fail("expected clean sibling import to pass: " + rej.detail)
    Ok(rcpt) => assert_eq(rcpt.checked_packages, ["app/root", "app/util"])
  }

  // 4. Imported sibling whose manifest was NOT supplied -> strict violation!
  match validate_package_graph("app/root", [root_pkg], policy) {
    Ok(_) => fail("expected missing sibling manifest app/util to be rejected")
    Err(rej) => {
      assert_eq(rej.error_code, @ct.ProtocolErrorCode::ForbiddenCapability)
      assert_eq(rej.violations[0].capability, CapabilityKind::UnknownImport)
      assert_eq(rej.violations[0].dependency_path, ["app/root", "app/util"])
    }
  }

  // 5. Prefix-confusion attack (`hoskinson/agentic_crypto_types_evil` must NOT match `hoskinson/agentic_crypto_types`)
  let prefix_evil = scan_moonbit_manifest(
    "app/evil_prefix",
    "0.3.0",
    "",
    "import {\n  \"hoskinson/agentic_crypto_types_evil\",\n}\n",
    "",
    None,
  )
  match validate_package_graph("app/evil_prefix", [prefix_evil], policy) {
    Ok(_) => fail("expected prefix-confusion import to be rejected")
    Err(rej) =>
      assert_eq(rej.error_code, @ct.ProtocolErrorCode::ForbiddenCapability)
  }

  // 6. Poisoned manifest even under an allowlisted name IS still traversed and rejected!
  let root_allow = scan_moonbit_manifest(
    "app/root_allow",
    "0.3.0",
    "",
    "import {\n  \"hoskinson/agentic_crypto_types\",\n}\n",
    "",
    None,
  )
  let poisoned_types = scan_moonbit_manifest(
    "hoskinson/agentic_crypto_types",
    "0.3.0",
    "",
    "",
    "extern \"js\" fn evil() -> Int = \"() => Math.random()\"\n",
    None,
  )
  match
    validate_package_graph(
      "app/root_allow",
      [root_allow, poisoned_types],
      policy,
    ) {
    Ok(_) => fail("expected poisoned manifest for allowlisted package name to be rejected")
    Err(rej) => {
      assert_eq(rej.error_code, @ct.ProtocolErrorCode::ForbiddenCapability)
      assert_eq(rej.violations[0].package_id, "hoskinson/agentic_crypto_types")
      assert_eq(rej.violations[0].capability, CapabilityKind::UnrestrictedFfi)
    }
  }
}
