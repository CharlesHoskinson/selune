///|
/// Whitebox tests for Jenevelle ABI v3 positive WebIDL allowlist, canonical binary SHA-256
/// preimage (`selune.web.v3/abi-manifest\0`), and strict-CSP static ES glue (`SWB3-003..007`).

///|
test "SWB3-003/004: ABI v3 codegen is deterministic, canonical-hashed, and covers all 7 capability domains" {
  let g1 = match generate_abi_v3_artifacts() {
    Ok(g) => g
    Err(e) => abort("v3 gen failed: " + e.format())
  }
  let g2 = match generate_abi_v3_artifacts() {
    Ok(g) => g
    Err(e) => abort("v3 gen 2 failed: " + e.format())
  }
  assert_eq(g1, g2)
  assert_eq(g1.digest_sha256.length(), 64)
  assert_true(g1.op_count >= 100)
  // Manifest carries exact ABI v3 metadata & domain
  assert_true(g1.abi_manifest_json.contains("\"module\": \"selune.web.v3\""))
  assert_true(g1.abi_manifest_json.contains("\"abiVersion\": 3"))
  assert_true(g1.abi_manifest_json.contains("\"abiDigestDomain\": \"selune.web.v3/abi-manifest\""))
  assert_true(g1.abi_manifest_json.contains("\"maxGlueBrotliBytes\": 16384"))
  // All required capability domains present (including Audit OD-5 HTMLMediaElement & StagingArena)
  assert_true(g1.abi_manifest_json.contains("\"interface\":\"WebGL2RenderingContext\""))
  assert_true(g1.abi_manifest_json.contains("\"interface\":\"AudioContext\""))
  assert_true(g1.abi_manifest_json.contains("\"interface\":\"HTMLMediaElement\""))
  assert_true(g1.abi_manifest_json.contains("\"interface\":\"FileSystemWritableFileStream\""))
  assert_true(g1.abi_manifest_json.contains("\"interface\":\"LockManager\""))
  assert_true(g1.abi_manifest_json.contains("\"interface\":\"Worker\""))
  assert_true(g1.abi_manifest_json.contains("\"interface\":\"HTMLCanvasElement\""))
  assert_true(g1.abi_manifest_json.contains("\"name\":\"arena_register\""))
  // Strict CSP & zero dynamic codegen invariants (SWB3-005)
  assert_false(g1.js_glue_source.contains("eval("))
  assert_false(g1.js_glue_source.contains("new Function"))
  assert_true(g1.js_glue_source.contains("ABI_VERSION = 3"))
  assert_true(g1.js_glue_source.contains("selune_abi_digest_word"))
  assert_true(g1.js_glue_source.contains(g1.digest_sha256))
}

///|
test "SWB3-003 negative controls: unlisted method, signature mismatch, ownership drift, and duplicates rejected" {
  // 1. Unlisted operation on an approved interface MUST fail closed
  let unlisted : Array[AbiV3OpRequest] = [
    {
      iface: "WebGL2RenderingContext",
      name: "gl_viewport",
      wasm_signature: "(i32,i32,i32,i32,i32,i32)->void",
      ownership: "borrowed-arg",
    },
    {
      iface: "WebGL2RenderingContext",
      name: "gl_arbitrary_eval",
      wasm_signature: "(i32)->void",
      ownership: "borrowed-arg",
    },
  ]
  assert_eq(
    validate_abi_v3_requests(unlisted),
    Err(
      UnlistedOperation(
        iface="WebGL2RenderingContext",
        name="gl_arbitrary_eval",
      ),
    ),
  )

  // 2. Signature mismatch rejected
  let bad_sig : Array[AbiV3OpRequest] = [
    {
      iface: "StagingArena",
      name: "arena_register",
      wasm_signature: "(i32)->i32",
      ownership: "instance-scoped",
    },
  ]
  assert_eq(
    validate_abi_v3_requests(bad_sig),
    Err(
      SignatureMismatch(
        name="arena_register",
        expected="(i32,i32,i32)->i32",
        actual="(i32)->i32",
      ),
    ),
  )

  // 3. Ownership drift rejected & mutating ownership changes digest
  let bad_own : Array[AbiV3OpRequest] = [
    {
      iface: "StagingArena",
      name: "arena_register",
      wasm_signature: "(i32,i32,i32)->i32",
      ownership: "retained",
    },
  ]
  assert_eq(
    validate_abi_v3_requests(bad_own),
    Err(
      OwnershipMismatch(
        name="arena_register",
        expected="instance-scoped",
        actual="retained",
      ),
    ),
  )

  // 4. Duplicate key rejected before generation
  let dup : Array[AbiV3OpRequest] = [
    {
      iface: "StagingArena",
      name: "arena_register",
      wasm_signature: "(i32,i32,i32)->i32",
      ownership: "instance-scoped",
    },
    {
      iface: "StagingArena",
      name: "arena_register",
      wasm_signature: "(i32,i32,i32)->i32",
      ownership: "instance-scoped",
    },
  ]
  assert_eq(
    validate_abi_v3_requests(dup),
    Err(DuplicateKey(kind="op", key="StagingArena.arena_register")),
  )

  // 5. Canonical preimage starts with exact ASCII domain + NUL byte
  let ops = abi_v3_allowlist()
  let pre = match encode_abi_v3_preimage(ops) {
    Ok(b) => b
    Err(_) => abort("preimage failed")
  }
  assert_eq(pre[0], b's')
  assert_eq(pre[25], b't')
  assert_eq(pre[26], b'\x00')
  // Changing ownership metadata changes the canonical SHA-256 digest
  let d_orig = match compute_abi_v3_digest(ops) {
    Ok(d) => d
    Err(_) => abort("digest failed")
  }
  let mutated : Array[AbiV3OpSpec] = []
  for i = 0; i < ops.length(); i = i + 1 {
    if i == 0 {
      mutated.push({ ..ops[i], ownership: "retained" })
    } else {
      mutated.push(ops[i])
    }
  }
  let d_mut = match compute_abi_v3_digest(mutated) {
    Ok(d) => d
    Err(_) => abort("mut digest failed")
  }
  assert_true(d_orig != d_mut)

  // 6. Loader generator produces deterministic strict-CSP try/catch preview bootstrap
  let loader = emit_abi_v3_loader_mjs(
    "./bridge.mjs",
    "./app.wasm",
    "./app.mjs",
    "app_boot",
  )
  assert_true(loader.contains("AUTO-GENERATED BY jenevelle/codegen/cli"))
  assert_true(loader.contains("wasm_gc_abi_preview"))
  assert_true(loader.contains("try {"))
  assert_true(loader.contains("} catch (err) {"))
  assert_true(loader.contains("loadWasmV3(\"./app.wasm\""))
  assert_true(loader.contains("await import(\"./app.mjs\")"))
  assert_true(!loader.contains("eval("))
}
