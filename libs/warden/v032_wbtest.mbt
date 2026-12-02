///| V032-H-039..041 and V032-H-043..046 unit & negative-control whitebox tests.

///|
test "V032-H-039 WD-DRIFT-001 auto-discovers proof scopes, normalizes length-prefixed body tokens, and catches drift/parse/ambiguity" {
  // 1. Comment & whitespace edits keep length-prefixed token digest bit-identical
  let prod_v1 =
    #|pub fn clamp_epoch(epoch : Int64) -> Int64 {
    #|  if epoch < 0L {
    #|    0L
    #|  } else {
    #|    epoch + 1L
    #|  }
    #|}
    #|
  let proof_v1_reformatted =
    #|/// @mirror-of libs/demo/epoch.mbt::clamp_epoch
    #|// Leading comment
    #|pub fn clamp_epoch(epoch : Int64) -> Int64 where {
    #|  proof_ensure: res => res >= 0L,
    #|} {
    #|  /* block comment */
    #|  if   epoch<0L { 0L } else { epoch + 1L } // inline comment
    #|}
    #|
  let d1 = normalize_mbt_fn_body_digest(prod_v1, "clamp_epoch", false)
  let d2 = normalize_mbt_fn_body_digest(proof_v1_reformatted, "clamp_epoch", false)
  assert_true(d1.ok)
  assert_true(d2.ok)
  assert_eq(d1.sha256, d2.sha256)
  assert_eq(d1.canonical_tokens, d2.canonical_tokens)
  assert_true(d1.canonical_tokens.contains("ID:5:epoch\n"))
  assert_true(d1.canonical_tokens.contains("LIT:2:1L\n"))
  assert_true(d1.canonical_tokens.contains("OP:1:+\n"))

  let prod_map : Map[String, String] = Map([])
  prod_map["libs/demo/epoch.mbt"] = prod_v1
  let clean_files : Array[ProofScopeFile] = [
    {
      path: "proofs/demo/epoch_mirror.mbt",
      content: proof_v1_reformatted,
      pkg_moon_pkg: "proof_enabled = true\n",
    },
    {
      path: "proofs/demo/model_only.mbt",
      content: "/// @proof-scope model-only\npub fn lemma(x : Int) -> Int { x }\n",
      pkg_moon_pkg: "proof_enabled = true\n",
    },
    {
      path: "libs/cardano_ledger/kernels/conway_kernels.mbt",
      content: "pub fn add_ok(a : Int64, b : Int64) -> Int64 { a + b }\n",
      pkg_moon_pkg: "proof_enabled = true\n",
    },
  ]
  assert_eq(check_proof_mirror_auto_registration(clean_files, prod_map).length(), 0)

  // 2. Negative control: semantic 1-token edit (literal `1L` -> `2L`, operator `<` -> `<=`, ident `epoch` -> `other`) => HIGH WD-DRIFT-001
  let drifted_prod_lit =
    #|pub fn clamp_epoch(epoch : Int64) -> Int64 {
    #|  if epoch < 0L { 0L } else { epoch + 2L }
    #|}
    #|
  let prod_drift : Map[String, String] = Map([])
  prod_drift["libs/demo/epoch.mbt"] = drifted_prod_lit
  let f_drift = check_proof_mirror_auto_registration([clean_files[0]], prod_drift)
  assert_eq(f_drift.length(), 1)
  assert_eq(f_drift[0].id, "WD-DRIFT-001")
  assert_eq(f_drift[0].severity, Severity::High)
  assert_true(f_drift[0].evidence.contains("libs/demo/epoch.mbt::clamp_epoch"))
  assert_true(f_drift[0].evidence.contains("proofs/demo/epoch_mirror.mbt::clamp_epoch"))

  // 3. Negative control: missing proof-scope declaration in proofs/* and libs/*/kernels => HIGH WD-DRIFT-001
  let untagged : Array[ProofScopeFile] = [
    {
      path: "proofs/crypto/untagged.mbt",
      content: "pub fn f(x : Int) -> Int { x }\n",
      pkg_moon_pkg: "proof_enabled = true\n",
    },
    {
      path: "libs/demo/kernels/untagged.mbt",
      content: "pub fn g(x : Int) -> Int { x }\n",
      pkg_moon_pkg: "",
    },
  ]
  let f_untag = check_proof_mirror_auto_registration(untagged, prod_map)
  assert_eq(f_untag.length(), 2)
  assert_eq(f_untag[0].id, "WD-DRIFT-001")
  assert_eq(f_untag[1].id, "WD-DRIFT-001")

  // 4. Negative control: parse failure (unterminated string / unbalanced brace) => HIGH WD-DRIFT-001
  let broken_prod : Map[String, String] = Map([])
  broken_prod["libs/demo/epoch.mbt"] = "pub fn clamp_epoch(epoch : Int64) -> Int64 { let s = \"unterminated\n }\n"
  let f_parse = check_proof_mirror_auto_registration([clean_files[0]], broken_prod)
  assert_eq(f_parse.length(), 1)
  assert_eq(f_parse[0].id, "WD-DRIFT-001")
  assert_true(f_parse[0].title.contains("parse-error"))

  // 5. Negative control: ambiguous duplicate symbol => HIGH WD-DRIFT-001
  let dup_src =
    #|pub fn clamp_epoch(epoch : Int64) -> Int64 { if epoch < 0L { 0L } else { epoch + 1L } }
    #|pub fn clamp_epoch(epoch : Int64) -> Int64 { if epoch < 0L { 0L } else { epoch + 1L } }
    #|
  let dup_prod : Map[String, String] = Map([])
  dup_prod["libs/demo/epoch.mbt"] = dup_src
  let f_ambig = check_proof_mirror_auto_registration([clean_files[0]], dup_prod)
  assert_eq(f_ambig.length(), 1)
  assert_eq(f_ambig[0].id, "WD-DRIFT-001")
  assert_true(f_ambig[0].title.contains("ambiguous-symbol"))

  // 6. Negative control: unresolved mirror target => HIGH WD-DRIFT-001
  let f_unres = check_proof_mirror_auto_registration([clean_files[0]], Map([]))
  assert_eq(f_unres.length(), 1)
  assert_eq(f_unres[0].id, "WD-DRIFT-001")
  assert_true(f_unres[0].evidence.contains("clamp_epoch"))
}

///|
test "V032-H-040 WD-CAG-006 covers sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl including seeded omission negative control" {
  // 1. Seeded omission of sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl => HIGH WD-CAG-006
  let omitted_accel =
    #|static int mbcrypto_is_supported_curve_order_be32(const uint8_t order_be32[32]) {
    #|    return mbcrypto_ct_equal32(order_be32, CURVE_ORDER_SECP256K1.order_be32) |
    #|           mbcrypto_ct_equal32(order_be32, CURVE_ORDER_P256.order_be32);
    #|}
    #|static mbcrypto_status_t mbcrypto_rfc6979_sha256_derive_k_domain_impl(
    #|    const uint8_t order_be32[32], uint32_t retry_idx)
    #|{
    #|    if (!mbcrypto_is_supported_curve_order_be32(order_be32)) { return err; }
    #|    uint32_t fixed_steps = retry_idx + 1U + MBCRYPTO_RFC6979_FIXED_EXTRA_ROUNDS;
    #|    for (uint32_t step = 0U; step < fixed_steps; ++step) {
    #|        mbcrypto_rfc6979_select_candidate_ct(k_out, V, order, retry_idx, &accepted, &found_mask);
    #|    }
    #|    return ok;
    #|}
    #|
  let f_omit = check_rfc6979_ct_hygiene(
    "libs/crypto_ffi/csrc/mbcrypto.c",
    omitted_accel,
  )
  assert_eq(f_omit.length(), 1)
  assert_eq(f_omit[0].id, "WD-CAG-006")
  assert_true(
    f_omit[0].evidence.contains("missing sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl"),
  )

  // 2. Seeded secret-dependent branch and bypassed retry bound inside accelerator => HIGH WD-CAG-006
  let leaky_accel_suffix =
    #|static const mbcrypto_curve_order_t *mbcrypto_curve_order_for_id(uint32_t curve_id) {
    #|    if (curve_id == 1U) { return &CURVE_ORDER_SECP256K1; }
    #|    if (curve_id == 2U) { return &CURVE_ORDER_P256; }
    #|    return NULL;
    #|}
    #|static mbcrypto_status_t sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl(
    #|    uint32_t curve_id, uint32_t retry_idx)
    #|{
    #|    const mbcrypto_curve_order_t *curve = mbcrypto_curve_order_for_id(curve_id);
    #|    if (curve == NULL) { return err; }
    #|    uint32_t fixed_steps = retry_idx + 1U + MBCRYPTO_RFC6979_FIXED_EXTRA_ROUNDS;
    #|    for (uint32_t step = 0U; step < fixed_steps; ++step) {
    #|        if (valid == 1ULL) { break; }
    #|        mbcrypto_rfc6979_select_candidate_ct(k_be, V, curve->n, retry_idx, &accepted, &found_mask);
    #|    }
    #|    return ok;
    #|}
    #|
  let leaky_accel = omitted_accel + leaky_accel_suffix
  let f_leaky = check_rfc6979_ct_hygiene(
    "libs/crypto_ffi/csrc/mbcrypto.c",
    leaky_accel,
  )
  assert_eq(f_leaky.length(), 1)
  assert_eq(f_leaky[0].id, "WD-CAG-006")
  assert_true(f_leaky[0].evidence.contains("if (valid"))
  assert_true(f_leaky[0].evidence.contains("MBCRYPTO_RFC6979_MAX_RETRY_IDX"))
}

///|
test "V032-H-040 manifest-driven negative invariants catch omitted pkg, secret escape, error discard, stack escape, retry bypass, and unsafe pub type" {
  let schema = "{\"$schema\":\"https://json-schema.org/draft/2020-12/schema\"}"
  let mock_manifest =
    #|{
    #|  "schema_version": "selune.primitive-manifest.v1",
    #|  "manifest_id": "mock-ed25519",
    #|  "version": "0.3.2",
    #|  "primitive_family": "edwards",
    #|  "evidence_ceiling": "L2",
    #|  "owned_packages": ["libs/crypto_mock"],
    #|  "secret_api_rules": {
    #|    "mbti_paths": ["libs/crypto_mock/pkg.generated.mbti"],
    #|    "secret_handle_prefixes": ["VaultHandle"],
    #|    "forbidden_return_types": ["Bytes", "String"],
    #|    "redacted_scalar_files": ["libs/crypto_mock/scalar.mbt"],
    #|    "redacted_scalar_types": ["MockSecretScalar"],
    #|    "immutable_precomp_files": ["libs/crypto_mock/table.mbt"],
    #|    "immutable_precomp_structs": ["MockPrecomp"],
    #|    "immutable_precomp_element_types": ["TableOp"]
    #|  },
    #|  "error_propagation_rules": {
    #|    "mbt_no_discard": [
    #|      {"path_pattern": "libs/crypto_mock/arena.mbt", "call_needle": "ffi_secret_wipe", "label": "wipe status"}
    #|    ],
    #|    "c_no_discard": [
    #|      {"path": "libs/crypto_mock/fs.c", "fn_name": "ftruncate"}
    #|    ],
    #|    "makefile_checked_loops": []
    #|  },
    #|  "workspace_residency_rules": {
    #|    "header_path": "libs/crypto_mock/mock.h",
    #|    "slot_bytes_macro": "MOCK_SLOT_BYTES",
    #|    "min_slot_bytes": 768,
    #|    "source_path": "libs/crypto_mock/mock.c",
    #|    "guarded_c_fns": [
    #|      {"fn_name": "mock_sign_ct", "required": true, "required_ws_calls": ["mock_hmac_ws"], "forbidden_calls": ["sha256_update"]}
    #|    ],
    #|    "forbidden_stack_structs": ["sha256_ctx_t"],
    #|    "allowed_public_arrays": ["uint64_t order"]
    #|  },
    #|  "ct_hygiene_rules": [],
    #|  "retry_rules": [
    #|    {"language": "c11", "path": "libs/crypto_mock/mock.c", "fn_name": "mock_sign_ct", "bound_tokens": ["MOCK_MAX_RETRY"]}
    #|  ],
    #|  "bounds_safe_public_types": {
    #|    "scan_packages": ["libs/crypto_mock"],
    #|    "ban_pub_fixed_array": true,
    #|    "ban_unsafe_indexing": true,
    #|    "forbidden_pub_types": ["RawSecretBytes"]
    #|  }
    #|}
    #|
  let clean_repo : Map[String, String] = Map([])
  clean_repo["libs/crypto_mock/pkg.generated.mbti"] = "pub fn sign(VaultHandle) -> Int\n"
  clean_repo["libs/crypto_mock/scalar.mbt"] = "pub struct MockSecretScalar { v : UInt64 }\n"
  clean_repo["libs/crypto_mock/table.mbt"] = "pub struct MockPrecomp { priv ops : Array[TableOp] }\n"
  clean_repo["libs/crypto_mock/arena.mbt"] = "fn clean() -> Bool { ffi_secret_wipe(0) == 0 }\n"
  clean_repo["libs/crypto_mock/fs.c"] = "int f(int fd) { if (ftruncate(fd, 0) != 0) return -1; return 0; }\n"
  clean_repo["libs/crypto_mock/mock.h"] = "#define MOCK_SLOT_BYTES 768U\n"
  let clean_mock_c =
    #|static int mock_sign_ct(uint32_t retry_idx) {
    #|  if (retry_idx > MOCK_MAX_RETRY) { return -1; }
    #|  mock_hmac_ws();
    #|  return 0;
    #|}
    #|
  clean_repo["libs/crypto_mock/mock.c"] = clean_mock_c
  let manifests : Array[ManifestFileInput] = [
    { path: "docs/crypto-assurance/primitive-manifests/mock-ed25519.v1.json", content: mock_manifest },
  ]
  assert_eq(
    check_primitive_manifests_and_invariants(
      true,
      schema,
      manifests,
      ["libs/crypto_mock"],
      clean_repo,
    ).length(),
    0,
  )

  // Negative control 1: unregistered crypto package on disk => WD-MANIFEST-001
  let f_unreg = check_primitive_manifests_and_invariants(
    true,
    schema,
    manifests,
    ["libs/crypto_mock", "libs/crypto_unregistered"],
    clean_repo,
  )
  assert_eq(f_unreg.length(), 1)
  assert_eq(f_unreg[0].id, "WD-MANIFEST-001")
  assert_true(f_unreg[0].evidence.contains("libs/crypto_unregistered"))

  // Negative control 2: secret handle returning Bytes => WD-API-001
  let bad_api = clean_repo.copy()
  bad_api["libs/crypto_mock/pkg.generated.mbti"] = "pub fn dump(VaultHandle) -> Bytes\n"
  let f_api = check_primitive_manifests_and_invariants(
    true, schema, manifests, ["libs/crypto_mock"], bad_api,
  )
  assert_eq(f_api.length(), 1)
  assert_eq(f_api[0].id, "WD-API-001")

  // Negative control 3: discarded wipe status => WD-ERR-001
  let bad_err = clean_repo.copy()
  bad_err["libs/crypto_mock/arena.mbt"] = "fn clean() -> Unit { let _ = ffi_secret_wipe(0) }\n"
  let f_err = check_primitive_manifests_and_invariants(
    true, schema, manifests, ["libs/crypto_mock"], bad_err,
  )
  assert_eq(f_err.length(), 1)
  assert_eq(f_err[0].id, "WD-ERR-001")

  // Negative control 4: secret stack array in guarded C fn => WD-ARENA-001
  let bad_mock_c =
    #|static int mock_sign_ct(uint32_t retry_idx) {
    #|  uint8_t sk[32];
    #|  if (retry_idx > MOCK_MAX_RETRY) { return -1; }
    #|  mock_hmac_ws();
    #|  return 0;
    #|}
    #|
  let bad_arena = clean_repo.copy()
  bad_arena["libs/crypto_mock/mock.c"] = bad_mock_c
  let f_arena = check_primitive_manifests_and_invariants(
    true, schema, manifests, ["libs/crypto_mock"], bad_arena,
  )
  assert_eq(f_arena.length(), 1)
  assert_eq(f_arena[0].id, "WD-ARENA-001")

  // Negative control 5: retry rule bypassed => WD-CAG-006
  let bad_retry = clean_repo.copy()
  bad_retry["libs/crypto_mock/mock.c"] = "static int mock_sign_ct(uint32_t retry_idx) { mock_hmac_ws(); return 0; }\n"
  let f_retry = check_primitive_manifests_and_invariants(
    true, schema, manifests, ["libs/crypto_mock"], bad_retry,
  )
  assert_eq(f_retry.length(), 1)
  assert_eq(f_retry[0].id, "WD-CAG-006")

  // Negative control 6: unchecked public type => WD-API-001 / WD-CAG-004
  let bad_type = clean_repo.copy()
  bad_type["libs/crypto_mock/scalar.mbt"] = "pub fn leak(x : RawSecretBytes) -> Unit { let _ = x }\n"
  let f_type = check_primitive_manifests_and_invariants(
    true, schema, manifests, ["libs/crypto_mock"], bad_type,
  )
  assert_eq(f_type.length(), 1)
  assert_eq(f_type[0].id, "WD-API-001")
}

///|
test "V032-H-041 WD-QUINT-001 validates 2000x20 safe models, witnesses, <=5-step controls, and path coverage" {
  let h1 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let h2 = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  let h3 = "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
  let live_hashes : Map[String, String] = Map([])
  live_hashes["spec/CustodyWalAnchor.qnt"] = h1
  live_hashes["spec/VaultSplitFfiProtocol.qnt"] = h2
  live_hashes["models/quint/silverfire_multicore.qnt"] = h3

  let valid_rcpt =
    #|{
    #|  "schema_version": "selune.quint-controls.v1",
    #|  "evidence_ceiling": "L1",
    #|  "all_passed": true,
    #|  "changed_path_map": [
    #|    {"scope": "durable_custody", "paths": ["libs/crypto_custody/"], "model_id": "CustodyWalAnchor"},
    #|    {"scope": "stateful_ffi", "paths": ["libs/crypto_ffi/csrc/"], "model_id": "VaultSplitFfiProtocol"},
    #|    {"scope": "worker_ownership", "paths": ["libs/silverfire_mt/"], "model_id": "silverfire_multicore"}
    #|  ],
    #|  "models": [
    #|    {"model_id": "CustodyWalAnchor", "file": "spec/CustodyWalAnchor.qnt", "sha256": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", "seed": "0x53454c01", "max_samples": 2000, "max_steps": 20, "safe_status": "passed", "witnesses": [{"name": "WitCommitPair", "observed_traces": 400}], "controls": [{"module": "CustodyWalAnchorBuggyLag", "seed": "0x11", "refuted": true, "steps": 1}]},
    #|    {"model_id": "VaultSplitFfiProtocol", "file": "spec/VaultSplitFfiProtocol.qnt", "sha256": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", "seed": "0x53454c02", "max_samples": 2000, "max_steps": 20, "safe_status": "passed", "witnesses": [{"name": "WitHonestRelease", "observed_traces": 1700}], "controls": [{"module": "VaultSplitFfiBuggyUnbound", "seed": "0x13", "refuted": true, "steps": 4}]},
    #|    {"model_id": "silverfire_multicore", "file": "models/quint/silverfire_multicore.qnt", "sha256": "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc", "seed": "0x53454c03", "max_samples": 2000, "max_steps": 20, "safe_status": "passed", "witnesses": [{"name": "witnessParallelCanonicalCommit", "observed_traces": 250}], "controls": [{"module": "MTM1", "seed": "0x21", "refuted": true, "steps": 2}]}
    #|  ]
    #|}
    #|
  assert_eq(
    check_quint_controls_receipt(
      true,
      valid_rcpt,
      live_hashes,
      ["libs/crypto_custody/file_sink_native.mbt", "libs/crypto_ffi/csrc/mbcrypto.c"],
    ).length(),
    0,
  )

  // Negative controls: unmapped affected path, unreached witness, steps > 5, missing seed
  let f_unmapped = check_quint_controls_receipt(
    true, valid_rcpt, live_hashes, ["libs/crypto_new_ffi/x.c"],
  )
  assert_eq(f_unmapped.length(), 1)
  assert_eq(f_unmapped[0].id, "WD-QUINT-001")

  let bad_steps = replace_ascii_substr(valid_rcpt, "\"steps\": 4", "\"steps\": 6")
  let f_steps = check_quint_controls_receipt(true, bad_steps, live_hashes, [])
  assert_eq(f_steps.length(), 1)
  assert_eq(f_steps[0].id, "WD-QUINT-001")
  assert_true(f_steps[0].evidence.contains("steps=6"))

  let bad_wit = replace_ascii_substr(valid_rcpt, "\"observed_traces\": 400", "\"observed_traces\": 0")
  let f_wit = check_quint_controls_receipt(true, bad_wit, live_hashes, [])
  assert_eq(f_wit.length(), 1)
  assert_eq(f_wit[0].id, "WD-QUINT-001")

  let bad_seed = replace_ascii_substr(valid_rcpt, "\"seed\": \"0x53454c01\"", "\"seed\": \"\"")
  let f_seed = check_quint_controls_receipt(true, bad_seed, live_hashes, [])
  assert_eq(f_seed.length(), 1)
  assert_eq(f_seed[0].id, "WD-QUINT-001")
}

///|
test "V032-H-043 & V032-H-044 WD-BENCH-001 enforces pre-cut provenance and canonical receipt-to-consumer metric lock" {
  let valid_v3 =
    #|{
    #|  "schema_version": 3,
    #|  "provenance": {
    #|    "tree_sha": "0123456789abcdef0123456789abcdef01234567",
    #|    "git_dirty": false,
    #|    "executable_inputs": {
    #|      "c_bench_sha256": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    #|    },
    #|    "loaded_libraries": [
    #|      {"name": "libcrypto.so.3", "path": "/usr/lib/libcrypto.so.3", "sha256": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"}
    #|    ],
    #|    "compiler_flags": {"cc": "clang 23", "cflags": "-std=c11 -O3", "ldflags": "-lcrypto"},
    #|    "hardware": {"arch": "arm64", "cpu_model": "Spark"},
    #|    "toolchain": {"moon": "0.1", "openssl": "3.6.5"},
    #|    "dispatch": {
    #|      "silverfire_native": {"observed": true, "posture": "arm64_hybrid"},
    #|      "optional_probes": [{"probe_id": "p256_asm", "status": "unavailable_predeclared_probe", "claim_excluded": true}]
    #|    },
    #|    "blinding_posture": {"silverfire_native": "unblinded_mlocked_comb_v032"}
    #|  }
    #|}
    #|
  assert_eq(
    check_benchmark_receipt_provenance("receipts/bench-v3.json", valid_v3).length(),
    0,
  )

  // H-043 negative control: dirty tree => HIGH WD-BENCH-001
  let dirty_v3 = replace_ascii_substr(valid_v3, "\"git_dirty\": false", "\"git_dirty\": true")
  let f_dirty = check_benchmark_receipt_provenance("receipts/bench-v3.json", dirty_v3)
  assert_eq(f_dirty.length(), 1)
  assert_eq(f_dirty[0].id, "WD-BENCH-001")

  // H-043 negative control: claimed active backend without observation => HIGH WD-BENCH-001
  let fake_dispatch = replace_ascii_substr(
    valid_v3,
    "\"silverfire_native\": {\"observed\": true, \"posture\": \"arm64_hybrid\"}",
    "\"openssl\": {\"observed\": false, \"claimed_backend\": \"ecp_nistz256\"}",
  )
  let f_disp = check_benchmark_receipt_provenance("receipts/bench-v3.json", fake_dispatch)
  assert_eq(f_disp.length(), 1)
  assert_eq(f_disp[0].id, "WD-BENCH-001")
  assert_true(f_disp[0].title.contains("without observation"))

  // H-044 canonical lock positive & negative controls (stale median, stale digest, missing consumer)
  let r_body =
    #|{"schema_version": 2, "engines": {"silverfire_native": {"ops": {"secp256k1_verify": {"median_us": 16.1333}}}, "libsecp256k1": {"ops": {"secp256k1_verify": {"median_us": 17.6545}}}}}
  let r_sha = sha256_utf8_hex(r_body)
  let lock_json =
    "{\"schema_version\":\"selune.rc-metrics-lock.v1\",\"receipts\":[{\"id\":\"x86\",\"path\":\"r/bench.json\",\"sha256\":\"" +
    r_sha +
    "\"}],\"paired_metrics\":[{\"metric_id\":\"k1\",\"receipt_path\":\"r/bench.json\",\"op\":\"secp256k1_verify\",\"sf_engine\":\"silverfire_native\",\"ref_engine\":\"libsecp256k1\",\"denominator\":\"libsecp256k1 v0.8.0\",\"sf_median_us\":\"16.13\",\"ref_median_us\":\"17.65\",\"lower_side\":\"silverfire\"}],\"consumers\":[{\"path\":\"README.md\",\"required_full_digests\":[\"r/bench.json\"],\"required_substrings\":[\"**16.13** / 17.65\",\"libsecp256k1 v0.8.0\"]}],\"superseded_digests\":[\"1cc984d46f84008576ae3754c3a494ec86e36fe9c003a5d257ea4206d96b8997\"]}"

  let r_hashes : Map[String, String] = Map([])
  r_hashes["r/bench.json"] = r_sha
  let r_contents : Map[String, String] = Map([])
  r_contents["r/bench.json"] = r_body
  let consumers : Map[String, String] = Map([])
  consumers["README.md"] = "Verify: **16.13** / 17.65 vs libsecp256k1 v0.8.0 (" + r_sha + ")"
  assert_eq(
    check_benchmark_metric_lock(true, lock_json, r_hashes, r_contents, consumers).length(),
    0,
  )

  // Stale median in consumer => HIGH WD-BENCH-001
  let stale_cons : Map[String, String] = Map([])
  stale_cons["README.md"] = "Verify: **16.14** / 17.65 vs libsecp256k1 v0.8.0 (" + r_sha + ")"
  let f_stale = check_benchmark_metric_lock(true, lock_json, r_hashes, r_contents, stale_cons)
  assert_eq(f_stale.length(), 1)
  assert_eq(f_stale[0].id, "WD-BENCH-001")

  // Superseded digest lingering => HIGH WD-BENCH-001
  let sup_cons : Map[String, String] = Map([])
  sup_cons["README.md"] = consumers["README.md"] + " old=1cc984d46f84008576ae3754c3a494ec86e36fe9c003a5d257ea4206d96b8997"
  let f_sup = check_benchmark_metric_lock(true, lock_json, r_hashes, r_contents, sup_cons)
  assert_eq(f_sup.length(), 1)
  assert_eq(f_sup[0].id, "WD-BENCH-001")

  // Missing consumer => HIGH WD-BENCH-001
  let f_miss = check_benchmark_metric_lock(true, lock_json, r_hashes, r_contents, Map([]))
  assert_eq(f_miss.length(), 1)
  assert_eq(f_miss[0].id, "WD-BENCH-001")
}

///|
test "V032-H-045 WD-KG-001 & WD-DOC-001 catch >15 MiB graph, stale commit, missing package, .gitignored chapter, and broken fragments" {
  let ok_ont =
    #|{"ontology_version": 8, "source_rev": "v8-abc1234", "nodes": [{"id": "pkg:libs/warden", "class_id": "Package", "file_path": "libs/warden/checks.mbt"}]}
  let existing : Map[String, Bool] = Map([])
  existing["libs/warden/checks.mbt"] = true
  let greport = "# Graph Report\n- Built from commit: `abc1234`\n"

  assert_eq(
    check_graph_and_ontology_integrity(
      [("graphify-out/graph.json", 10485760L)],
      true,
      greport,
      "abc1234def5678",
      true,
      [("docs/architecture/selune-ontology.json", true, ok_ont)],
      ["libs/warden"],
      existing,
    ).length(),
    0,
  )

  // Negative control 1: > 15 MiB tracked graphify-out => HIGH WD-KG-001
  let f_big = check_graph_and_ontology_integrity(
    [("graphify-out/graph.json", 16777216L)],
    true, greport, "abc1234def5678", true,
    [("docs/architecture/selune-ontology.json", true, ok_ont)],
    ["libs/warden"], existing,
  )
  assert_eq(f_big.length(), 1)
  assert_eq(f_big[0].id, "WD-KG-001")
  assert_eq(f_big[0].severity, Severity::High)

  // Negative control 2: stale graph commit in strict mode => HIGH WD-KG-001
  let f_stale_g = check_graph_and_ontology_integrity(
    [("graphify-out/graph.json", 1024L)],
    true, greport, "deadbeef999999", true,
    [("docs/architecture/selune-ontology.json", true, ok_ont)],
    ["libs/warden"], existing,
  )
  assert_eq(f_stale_g.length(), 1)
  assert_eq(f_stale_g[0].id, "WD-KG-001")
  assert_eq(f_stale_g[0].severity, Severity::High)

  // Negative control 3: missing package in ontology => HIGH WD-KG-001
  let f_pkg = check_graph_and_ontology_integrity(
    [("graphify-out/graph.json", 1024L)],
    true, greport, "abc1234def5678", true,
    [("docs/architecture/selune-ontology.json", true, ok_ont)],
    ["libs/warden", "libs/crypto_missing"], existing,
  )
  assert_eq(f_pkg.length(), 1)
  assert_eq(f_pkg[0].id, "WD-KG-001")

  // Doc links, .gitignored chapters, fragments & Diataxis quadrants
  let mdocs : Map[String, String] = Map([])
  mdocs["docs/silverfire-manual/README.md"] =
    "# Manual\n[T](manual/tutorials.md#step-one) [H](manual/how-to-guides.md) [R](manual/reference.md) [E](manual/explanation.md)\n"
  mdocs["docs/silverfire-manual/manual/tutorials.md"] = "# Tutorials\n## Step One\n"
  mdocs["docs/silverfire-manual/manual/how-to-guides.md"] = "# How-To\n"
  mdocs["docs/silverfire-manual/manual/reference.md"] = "# Reference\n"
  mdocs["docs/silverfire-manual/manual/explanation.md"] = "# Explanation\n"
  let tracked : Map[String, Bool] = Map([])
  mdocs.each(fn(k, _) { tracked[k] = true })

  assert_eq(
    check_release_doc_integrity(mdocs, Map([]), tracked, Map([]), tracked, true, true).length(),
    0,
  )

  // Negative control 4: .gitignored chapter => HIGH WD-DOC-001
  let ignored : Map[String, Bool] = Map([])
  ignored["docs/silverfire-manual/manual/tutorials.md"] = true
  let f_ign = check_release_doc_integrity(mdocs, Map([]), tracked, ignored, tracked, true, true)
  assert_true(f_ign.length() >= 1)
  assert_eq(f_ign[0].id, "WD-DOC-001")
  assert_eq(f_ign[0].severity, Severity::High)

  // Negative control 5: unresolved heading fragment => HIGH WD-DOC-001
  let bad_frag_docs = mdocs.copy()
  bad_frag_docs["docs/silverfire-manual/README.md"] =
    "# Manual\n[T](manual/tutorials.md#missing-anchor) [H](manual/how-to-guides.md) [R](manual/reference.md) [E](manual/explanation.md)\n"
  let f_frag = check_release_doc_integrity(bad_frag_docs, Map([]), tracked, Map([]), tracked, true, true)
  assert_eq(f_frag.length(), 1)
  assert_eq(f_frag[0].id, "WD-DOC-001")
  assert_true(f_frag[0].evidence.contains("missing-anchor"))
}

///|
test "V032-H-046 WD-BOUNDARY-001 pins permanent NonUpgradableEvidence rows, blocks native >L2, and keeps model L3 untouched" {
  let block_txt =
    #|requirement JasminSf023:
    #|  status open
    #|  scope model
    #|  owner "Silverfire"
    #|  x-evidence.lane "NonUpgradableEvidence"
    #|  x-evidence.upgradable "false"
    #|end
  let block_sha = sha256_utf8_hex(block_txt)
  let ledger_clean = block_txt +
    "\n\nrequirement SafeGcdModel:\n  status open\n  scope model\n  owner \"Silverfire\"\n  x-evidence.lane \"lean4\"\n  x-evidence.ceiling \"L3\"\nend\n\n" +
    "requirement ImplRow:\n  status open\n  scope implementation\n  owner \"Silverfire\"\n  x-evidence.lane \"llvm-ct-smt\"\n  x-evidence.ceiling \"L2\"\nend\n"
  let baseline =
    "{\"schema_version\":\"selune.permanent-boundaries.v1\",\"native_implementation_max_ceiling\":\"L2\",\"pinned_boundaries\":[{\"kind\":\"requirement\",\"row_id\":\"JasminSf023\",\"owner_ledger\":\"openspec/changes/selune-jasmin-silverfire/obligations.mars\",\"status\":\"open\",\"scope\":\"model\",\"owner\":\"Silverfire\",\"evidence_lane\":\"NonUpgradableEvidence\",\"upgradable\":\"false\",\"block_sha256\":\"" +
    block_sha +
    "\"}]}"

  let ledgers : Map[String, String] = Map([])
  ledgers["openspec/changes/selune-jasmin-silverfire/obligations.mars"] = ledger_clean
  // Clean ledger with independent `scope model` L3 row passes with 0 findings!
  assert_eq(
    check_permanent_boundaries_and_l2_ceiling(true, baseline, ledgers).length(),
    0,
  )

  // Negative control 1: tampering permanent row status open -> closed => HIGH WD-BOUNDARY-001
  let tampered_status : Map[String, String] = Map([])
  tampered_status["openspec/changes/selune-jasmin-silverfire/obligations.mars"] = replace_ascii_substr(
    ledger_clean,
    "status open\n  scope model\n  owner \"Silverfire\"\n  x-evidence.lane \"NonUpgradableEvidence\"",
    "status closed\n  scope model\n  owner \"Silverfire\"\n  x-evidence.lane \"NonUpgradableEvidence\"",
  )
  let f_st = check_permanent_boundaries_and_l2_ceiling(true, baseline, tampered_status)
  assert_true(f_st.length() >= 1)
  assert_eq(f_st[0].id, "WD-BOUNDARY-001")
  assert_eq(f_st[0].severity, Severity::High)

  // Negative control 2: omitting permanent row => HIGH WD-BOUNDARY-001
  let omitted : Map[String, String] = Map([])
  omitted["openspec/changes/selune-jasmin-silverfire/obligations.mars"] = "requirement Other:\n  status open\n  scope model\nend\n"
  let f_om = check_permanent_boundaries_and_l2_ceiling(true, baseline, omitted)
  assert_eq(f_om.length(), 1)
  assert_eq(f_om[0].id, "WD-BOUNDARY-001")
  assert_true(f_om[0].evidence.contains("JasminSf023"))

  // Negative control 3: raising native implementation row to L3 => HIGH WD-BOUNDARY-001
  let raised_impl : Map[String, String] = Map([])
  raised_impl["openspec/changes/selune-jasmin-silverfire/obligations.mars"] = replace_ascii_substr(
    ledger_clean,
    "scope implementation\n  owner \"Silverfire\"\n  x-evidence.lane \"llvm-ct-smt\"\n  x-evidence.ceiling \"L2\"",
    "scope implementation\n  owner \"Silverfire\"\n  x-evidence.lane \"llvm-ct-smt\"\n  x-evidence.ceiling \"L3\"",
  )
  let f_l3 = check_permanent_boundaries_and_l2_ceiling(true, baseline, raised_impl)
  assert_eq(f_l3.length(), 1)
  assert_eq(f_l3[0].id, "WD-BOUNDARY-001")
  assert_true(f_l3[0].evidence.contains("ImplRow"))
  assert_eq(filter_findings_by_scope(f_l3, "crypto").length(), 1)
}
