///|
/// Q07 Host Language Adapters & Language-Neutral Contract Row IR test suite
/// (`Q07-01`..`Q07-09`, positive + negative controls for every requirement).
///
/// Pre-fix baseline verified failing against unmodified base `f2627e44`
/// (Error [4021]: unbound identifiers for Q07 ContractRowIR, LanguageAdapter,
/// goal projection, translation check, caller digest binding, and WhyML rejection).

///|
fn q07_test_tree() -> String {
  "f2627e44f46ed1838ba22703812c12ea29901721"
}

///|
fn q07_test_other_tree() -> String {
  "1111111122222222333333334444444455555555"
}

///|
fn q07_test_ffi_contracts_json() -> String {
  let s =
    #|{
    #|  "schema": "silverfire-ffi-contracts/1",
    #|  "manifest_name": "selune-crypto-jasmin-x86-64",
    #|  "target_arch": "x86-64",
    #|  "required_jasminc_version": "2026.09.1",
    #|  "boundaries": [
    #|    {
    #|      "contract_name": "fc.sfj_k1_fp_mul",
    #|      "moonbit_module": "hoskinson/crypto_jasmin",
    #|      "moonbit_decl": "ffi_sfj_k1_fp_mul",
    #|      "symbol_name": "sfj_k1_fp_mul",
    #|      "jasmin_source": "libs/crypto_jasmin/jazz/x86_64/secp256k1_fp.jazz",
    #|      "target_arch": "x86-64",
    #|      "contract": {
    #|        "abi_calling_convention": "sysv-amd64",
    #|        "representation_layout": "rp:ptr(u64[4]_le_canonical);ap:ptr(u64[4]_le_canonical);bp:ptr(u64[4]_le_canonical)",
    #|        "alias_discipline": "out_may_alias_inputs",
    #|        "memory_footprint": "read:ap[0..32],bp[0..32];write:rp[0..32];stack_zero:loopSCT",
    #|        "result_contract": "rp == (ap * bp) mod p_secp256k1 && 0 <= rp < p_secp256k1; return:void"
    #|      },
    #|      "status": "provisional-given"
    #|    }
    #|  ]
    #|}
  s
}

///|
test "T11 pre-fix baseline: Q07-01..Q07-09 ContractRowIR, LanguageAdapter, MoonBit/Jasmin adapters, projection, translation check, digest binding, and WhyML rejection" {
  // Q07-01: Pure MoonBit control plane check
  let cp_rep = check_control_plane_moonbit_only(
    [
      ("libs/formal_bridge/moon.mod", "name = \"hoskinson/formal_bridge\""),
      ("libs/formal_bridge/contract_ir.mbt", "pub fn ok() -> Unit { () }"),
    ],
    ["libs/formal_bridge"],
  )
  assert_true(cp_rep.verdict == VerdictPassed)

  // Q07-02 & Q07-03: Uniform LanguageAdapter registry shipping MoonBit + Jasmin
  let reg = default_release_language_adapter_registry()
  let rel = verify_release_adapters(reg)
  assert_true(rel.verdict == VerdictPassed)
  assert_true(reg.has_adapter("moonbit"))
  assert_true(reg.has_adapter("jasmin"))

  // Q07-04 & Q07-05: Language-neutral ContractRowIR with identity + semantic fields
  let mbt_src =
    #|///|
    #|/// @contract-id row.demo.add_safe
    #|/// @goal-alias sf.goal.demo.add_safe
    #|/// @scope implementation
    #|/// @semantic-profile moonbit-rc2-pure-int
    #|/// @requires a >= 0 && b >= 0
    #|/// @ensures res == a + b
    #|/// @effects pure
    #|pub fn add_safe(a : Int, b : Int) -> Int {
    #|  a + b
    #|}
  let tree = q07_test_tree()
  let rows = match
    reg.parse_contract_rows("moonbit", "libs/formal_bridge/demo.mbt", mbt_src, tree) {
    Ok(rs) => rs
    Err(e) => fail("unexpected parse failure: " + e.to_string())
  }
  assert_eq(rows.length(), 1)
  let row = rows[0]
  assert_eq(row.schema, CONTRACT_ROW_IR_SCHEMA_V1)
  assert_eq(row.target, "moonbit")
  assert_eq(row.id, "row.demo.add_safe")
  assert_eq(row.stable_goal_alias, "sf.goal.demo.add_safe")
  assert_eq(row.interface_digest.length(), 64)
  assert_eq(row.contract_digest.length(), 64)

  // Q07-06 & Q07-07: Prover goal projection + per-definition translation check
  let proj = match project_contract_row_to_prover_goal(row, ProverLean4) {
    Ok(g) => g
    Err(e) => fail("projection failed: " + e.to_string())
  }
  let tr = verify_definition_translation(row, proj)
  assert_true(tr.verdict == VerdictPassed)

  // Q07-08: Caller binding by interface digest (survives body-only edit)
  let bind_res = bind_caller_to_interface_digest(row, [row])
  assert_true(bind_res.verdict == VerdictPassed)

  // Q07-09: Reject WhyML contract row format fail-closed
  let whyml_payload =
    #|theory BadWhymlRow
    #|  use int.Int
    #|  val add_safe (a b : int) : int ensures { result = a + b }
    #|end
  match parse_contract_row_ir_json(whyml_payload) {
    Err(WhymlContractRowForbidden(_)) => ()
    Err(e) => fail("expected WhymlContractRowForbidden, got: " + e.to_string())
    Ok(_) => fail("expected WhymlContractRowForbidden, got Ok")
  }
}

///|
test "Q07-01: pure MoonBit control plane check accepts declared native-stubs and rejects Python/Rust/undeclared C/missing moon.mod" {
  let clean = check_control_plane_moonbit_only(
    [
      ("libs/formal_bridge/moon.mod", "name = \"hoskinson/formal_bridge\""),
      (
        "libs/formal_bridge/moon.pkg",
        "options(\"native-stub\": [ \"fb_proc_stub.c\" ])",
      ),
      ("libs/formal_bridge/contract_ir.mbt", "pub fn ok() -> Unit { () }"),
      ("libs/formal_bridge/fb_proc_stub.c", "int x = 0;"),
      ("libs/formal_bridge/fixtures/sample.c", "int fixture = 1;"),
    ],
    ["libs/formal_bridge"],
  )
  assert_true(clean.verdict == VerdictPassed)
  assert_eq(clean.violations.length(), 0)

  // Negative control 1: Python control-plane script rejected
  let with_py = check_control_plane_moonbit_only(
    [
      ("libs/formal_bridge/moon.mod", "name = \"hoskinson/formal_bridge\""),
      ("libs/formal_bridge/contract_ir.mbt", "pub fn ok() -> Unit { () }"),
      ("libs/formal_bridge/orchestrator.py", "print('bad')"),
    ],
    ["libs/formal_bridge"],
  )
  assert_true(with_py.verdict == VerdictFailed)
  assert_true(with_py.violations.length() > 0)

  // Negative control 2: Rust file in control plane rejected
  let with_rs = check_control_plane_moonbit_only(
    [
      ("libs/mars/moon.mod", "name = \"hoskinson/agentic_mars\""),
      ("libs/mars/src/checker/q07.mbt", "pub fn ok() -> Unit { () }"),
      ("libs/mars/src/checker/helper.rs", "fn main() {}"),
    ],
    ["libs/mars"],
  )
  assert_true(with_rs.verdict == VerdictFailed)

  // Negative control 3: undeclared C file rejected
  let undeclared_c = check_control_plane_moonbit_only(
    [
      ("libs/formal_bridge/moon.mod", "name = \"hoskinson/formal_bridge\""),
      ("libs/formal_bridge/contract_ir.mbt", "pub fn ok() -> Unit { () }"),
      ("libs/formal_bridge/rogue_control.c", "int rogue() { return 0; }"),
    ],
    ["libs/formal_bridge"],
  )
  assert_true(undeclared_c.verdict == VerdictFailed)

  // Negative control 4: empty module list or missing moon.mod rejected
  let empty_dirs = check_control_plane_moonbit_only([], [])
  assert_true(empty_dirs.verdict == VerdictFailed)
  let no_mod = check_control_plane_moonbit_only(
    [("libs/formal_bridge/contract_ir.mbt", "pub fn ok() -> Unit { () }")],
    ["libs/formal_bridge"],
  )
  assert_true(no_mod.verdict == VerdictFailed)
}

///|
/// Custom third-party LanguageAdapter demonstrating Q07-02 pluggability without
/// modifying any core orchestrator.
priv struct CustomZigLikeAdapter {
  tag : String
}

///|
impl LanguageAdapter for CustomZigLikeAdapter with adapter_id(self) {
  "custom-ziglike-adapter/" + self.tag
}

///|
impl LanguageAdapter for CustomZigLikeAdapter with target_language(_self) {
  "ziglike"
}

///|
impl LanguageAdapter for CustomZigLikeAdapter with supported_extensions(_self) {
  [".zig"]
}

///|
impl LanguageAdapter for CustomZigLikeAdapter with compute_interface_digest(
  _self,
  source_path,
  symbol,
  signature,
) {
  Ok(compute_interface_digest_canonical("ziglike", source_path, symbol, signature))
}

///|
impl LanguageAdapter for CustomZigLikeAdapter with parse_contract_rows(
  _self,
  source_path,
  source_text,
  tree_oid,
) {
  let sig = "pub fn custom_fn(x: u64) u64"
  let row = make_contract_row_ir(
    id="row.ziglike.custom_fn",
    target="ziglike",
    module_path=source_path,
    symbol="custom_fn",
    stable_goal_alias="sf.goal.ziglike.custom_fn",
    interface_digest=compute_interface_digest_canonical(
      "ziglike", source_path, "custom_fn", sig,
    ),
    source_digest=sha256_utf8_hex(source_text),
    tree_oid~,
    scope="implementation",
    signature=sig,
    semantic_profile="ziglike-v1",
    preconditions=["x < 100"],
    postconditions=["res == x + 1"],
    effects=["pure"],
  )
  Ok([row])
}

///|
impl LanguageAdapter for CustomZigLikeAdapter with emit_contract_row_ir(
  _self,
  row,
) {
  match validate_contract_row_ir(row) {
    Ok(_) => Ok(row.to_canonical_json())
    Err(e) => Err(e)
  }
}

///|
impl LanguageAdapter for CustomZigLikeAdapter with project_prover_goal(
  _self,
  row,
  backend,
) {
  project_contract_row_to_prover_goal(row, backend)
}

///|
impl LanguageAdapter for CustomZigLikeAdapter with check_definition_translation(
  _self,
  row,
  projected,
) {
  verify_definition_translation(row, projected)
}

///|
impl LanguageAdapter for CustomZigLikeAdapter with self_check(self) {
  Ok({
    adapter_id: LanguageAdapter::adapter_id(self),
    target_language: "ziglike",
    verdict: VerdictPassed,
    rows_checked: 1,
    detail: "custom ziglike adapter ok",
  })
}

///|
test "Q07-02: uniform LanguageAdapter trait allows third-language plugin and boundary audit rejects hard-coded coupling" {
  let reg = default_release_language_adapter_registry()
  let custom1 : CustomZigLikeAdapter = { tag: "1" }
  match reg.register(custom1) {
    Ok(_) => ()
    Err(e) => fail("expected third adapter registration Ok, got: " + e.to_string())
  }
  assert_true(reg.has_adapter("ziglike"))
  let rows = match
    reg.parse_contract_rows("ziglike", "demo/custom.zig", "pub fn custom_fn() {}", q07_test_tree()) {
    Ok(rs) => rs
    Err(e) => fail("third adapter parse failed: " + e.to_string())
  }
  assert_eq(rows.length(), 1)
  assert_eq(rows[0].target, "ziglike")
  let goal = match reg.project_prover_goal("ziglike", rows[0], ProverLean4) {
    Ok(g) => g
    Err(e) => fail("third adapter projection failed: " + e.to_string())
  }
  let tr = match reg.check_definition_translation("ziglike", rows[0], goal) {
    Ok(r) => r
    Err(e) => fail("third adapter translation check failed: " + e.to_string())
  }
  assert_true(tr.verdict == VerdictPassed)

  // Negative controls: unregistered language, duplicate adapter, direct coupling
  match reg.parse_contract_rows("cobol", "a.cbl", "", q07_test_tree()) {
    Err(AdapterNotRegistered(_)) => ()
    _ => fail("expected AdapterNotRegistered for cobol")
  }
  let custom2 : CustomZigLikeAdapter = { tag: "2" }
  match reg.register(custom2) {
    Err(DuplicateLanguageAdapter(_)) => ()
    _ => fail("expected DuplicateLanguageAdapter")
  }
  let clean_orch = audit_language_adapter_boundary([
    (
      "libs/formal_bridge/orch.mbt",
      "pub fn run(reg : LanguageAdapterRegistry, lang : String) { reg.has_adapter(lang) }",
    ),
  ])
  assert_true(clean_orch.verdict == VerdictPassed)
  let coupled_orch = audit_language_adapter_boundary([
    (
      "libs/formal_bridge/bad_orch.mbt",
      "pub fn run(reg : LanguageAdapterRegistry, lang : String) { if lang == \"jasmin\" { parse_jasmin_direct() } }",
    ),
  ])
  assert_true(coupled_orch.verdict == VerdictFailed)
  assert_true(coupled_orch.violations.length() > 0)
}

///|
test "Q07-03: release ships MoonBit and Jasmin adapters over real MoonBit where/extern and Jasmin export+ffi_contracts" {
  let reg = match
    try_default_release_language_adapter_registry(
      ffi_contracts_json=q07_test_ffi_contracts_json(),
    ) {
    Ok(r) => r
    Err(e) => fail("expected valid release registry: " + e.to_string())
  }
  let rel = verify_release_adapters(reg)
  assert_true(rel.verdict == VerdictPassed)
  assert_true(rel.has_moonbit && rel.moonbit_self_check_ok)
  assert_true(rel.has_jasmin && rel.jasmin_self_check_ok)

  // Real MoonBit multi-line `where { ... }` AND `extern "c" fn` with `@foreign-contract`
  let mbt_src =
    #|///|
    #|/// @contract-id row.mbt.nonneg_clamp
    #|/// @goal-alias sf.goal.mbt.nonneg_clamp
    #|pub fn nonneg_clamp(x : Int) -> Int
    #|where {
    #|  proof_require: x >= 0,
    #|  proof_ensure: res => res >= 0 && res == x,
    #|} {
    #|  x
    #|}
    #|
    #|///|
    #|/// @contract-id row.mbt.ffi_k1_fp_mul
    #|/// @goal-alias sf.goal.mbt.ffi_k1_fp_mul
    #|/// @foreign-contract fc.sfj_k1_fp_mul
    #|#borrow(rp, ap, bp)
    #|extern "c" fn ffi_sfj_k1_fp_mul(
    #|  rp : FixedArray[UInt64],
    #|  ap : FixedArray[UInt64],
    #|  bp : FixedArray[UInt64],
    #|) -> Unit = "sfj_k1_fp_mul"
  let mbt_rows = match
    reg.parse_contract_rows("moonbit", "libs/crypto_jasmin/ffi.mbt", mbt_src, q07_test_tree()) {
    Ok(rs) => rs
    Err(e) => fail("moonbit parse failed: " + e.to_string())
  }
  assert_eq(mbt_rows.length(), 2)
  assert_eq(mbt_rows[0].preconditions.length(), 1)
  assert_eq(mbt_rows[0].postconditions.length(), 1)
  assert_eq(mbt_rows[1].foreign_contract_ref, "fc.sfj_k1_fp_mul")

  // Real Jasmin export fn paired with ffi_contracts.json boundary hints
  let jazz_src =
    #|// secp256k1 field multiplication export
    #|export fn sfj_k1_fp_mul(reg u64 rp, reg u64 ap, reg u64 bp) {
    #|  reg u64 t;
    #|  t = [ap];
    #|  [rp] = t;
    #|}
  let jazz_rows = match
    reg.parse_contract_rows(
      "jasmin",
      "libs/crypto_jasmin/jazz/x86_64/secp256k1_fp.jazz",
      jazz_src,
      q07_test_tree(),
    ) {
    Ok(rs) => rs
    Err(e) => fail("jasmin parse failed: " + e.to_string())
  }
  assert_eq(jazz_rows.length(), 1)
  assert_eq(jazz_rows[0].target, "jasmin")
  assert_eq(jazz_rows[0].symbol, "sfj_k1_fp_mul")
  assert_eq(jazz_rows[0].foreign_contract_ref, "fc.sfj_k1_fp_mul")
  assert_eq(jazz_rows[0].alias_discipline, "out_may_alias_inputs")
  assert_true(jazz_rows[0].postconditions[0].contains("p_secp256k1"))

  // Negative controls: missing MoonBit or missing Jasmin adapter fails release check;
  // extern without @foreign-contract fails; malformed ffi_contracts_json fails fail-closed builder
  let only_mbt = LanguageAdapterRegistry::new()
  let _ = only_mbt.register(MoonBitLanguageAdapter::new())
  assert_true(verify_release_adapters(only_mbt).verdict == VerdictFailed)

  let only_jasmin = LanguageAdapterRegistry::new()
  let _ = only_jasmin.register(JasminLanguageAdapter::new())
  assert_true(verify_release_adapters(only_jasmin).verdict == VerdictFailed)

  let bad_extern =
    #|extern "c" fn ffi_unannotated(x : Int) -> Unit = "bad_sym"
  match reg.parse_contract_rows("moonbit", "bad.mbt", bad_extern, q07_test_tree()) {
    Err(MissingSemanticField(_)) => ()
    _ => fail("expected MissingSemanticField for extern fn lacking @foreign-contract")
  }
  match try_default_release_language_adapter_registry(ffi_contracts_json="{broken") {
    Err(InvalidJsonPayload(_)) => ()
    _ => fail("expected InvalidJsonPayload for malformed ffi_contracts_json")
  }
}

///|
test "Q07-04 & Q07-05: ContractRowIR identity & semantic fields, canonical JSON round-trip, deterministic digest, and fail-closed missing-field controls" {
  let row = make_contract_row_ir(
    id="row.k1.fp_mul",
    target="jasmin",
    module_path="libs/crypto_jasmin/jazz/x86_64/secp256k1_fp.jazz",
    symbol="sfj_k1_fp_mul",
    stable_goal_alias="sf.goal.k1.fp_mul",
    interface_digest=compute_interface_digest_canonical(
      "jasmin",
      "libs/crypto_jasmin/jazz/x86_64/secp256k1_fp.jazz",
      "sfj_k1_fp_mul",
      "export fn sfj_k1_fp_mul(reg u64 rp, reg u64 ap, reg u64 bp)",
      memory_footprint="read:ap[0..32],bp[0..32];write:rp[0..32]",
      alias_discipline="out_may_alias_inputs",
      representation_layout="u64[4]_le_canonical",
      foreign_contract_ref="fc.sfj_k1_fp_mul",
    ),
    source_digest=sha256_utf8_hex("body v1"),
    tree_oid=q07_test_tree(),
    scope="implementation",
    signature="export fn sfj_k1_fp_mul(reg u64 rp, reg u64 ap, reg u64 bp)",
    semantic_profile="jasmin-x86-64-sysv-amd64",
    preconditions=["canonical_limbs(ap)", "canonical_limbs(bp)"],
    postconditions=["rp == (ap * bp) mod p_k1"],
    invariants=["0 <= rp < p_k1"],
    effects=["mem:write:rp[0..32]"],
    memory_footprint="read:ap[0..32],bp[0..32];write:rp[0..32]",
    alias_discipline="out_may_alias_inputs",
    representation_layout="u64[4]_le_canonical",
    foreign_contract_ref="fc.sfj_k1_fp_mul",
    named_assumptions=["provisional-given:fc.sfj_k1_fp_mul"],
  )
  assert_true(validate_contract_row_ir(row) is Ok(_))
  let json1 = row.to_canonical_json()
  let decoded = match parse_contract_row_ir_json(json1) {
    Ok(r) => r
    Err(e) => fail("canonical JSON round-trip failed: " + e.to_string())
  }
  assert_eq(decoded, row)
  assert_eq(decoded.to_canonical_json(), json1)

  // Negative controls: Q07-04 identity fields
  match validate_contract_row_ir({ ..row, id: "" }) {
    Err(MissingIdentityField(_)) => ()
    _ => fail("expected MissingIdentityField for blank id")
  }
  match validate_contract_row_ir({ ..row, stable_goal_alias: "" }) {
    Err(MissingIdentityField(_)) => ()
    _ => fail("expected MissingIdentityField for blank stable_goal_alias")
  }
  match validate_contract_row_ir({ ..row, language: "moonbit" }) {
    Err(MissingIdentityField(_)) => ()
    _ => fail("expected MissingIdentityField for target != language")
  }
  match validate_contract_row_ir({ ..row, interface_digest: "short" }) {
    Err(InvalidDigestFormat(_)) => ()
    _ => fail("expected InvalidDigestFormat for invalid interface_digest")
  }
  match validate_contract_row_ir({ ..row, tree_oid: "not-a-git-oid" }) {
    Err(InvalidDigestFormat(_)) => ()
    _ => fail("expected InvalidDigestFormat for invalid tree_oid")
  }
  match
    validate_contract_row_ir({
      ..row,
      tree_oid: "0000000000000000000000000000000000000000",
    }) {
    Err(InvalidDigestFormat(_)) => ()
    _ => fail("expected InvalidDigestFormat for 40-zero placeholder tree_oid")
  }
  match
    validate_contract_row_ir({
      ..row,
      tree_oid: "0000000000000000000000000000000000000000000000000000000000000000",
    }) {
    Err(InvalidDigestFormat(_)) => ()
    _ => fail("expected InvalidDigestFormat for 64-zero placeholder tree_oid")
  }
  match
    validate_contract_row_ir({
      ..row,
      contract_digest: "0000000000000000000000000000000000000000000000000000000000000000",
    }) {
    Err(ContractDigestMismatch(..)) => ()
    _ => fail("expected ContractDigestMismatch for tampered contract_digest")
  }

  // Negative controls: Q07-05 semantic fields
  match validate_contract_row_ir({ ..row, scope: "bogus" }) {
    Err(MissingSemanticField(_)) => ()
    _ => fail("expected MissingSemanticField for invalid scope")
  }
  match validate_contract_row_ir({ ..row, semantic_profile: "" }) {
    Err(MissingSemanticField(_)) => ()
    _ => fail("expected MissingSemanticField for blank semantic_profile")
  }
  match validate_contract_row_ir({ ..row, named_assumptions_declared: false }) {
    Err(MissingSemanticField(_)) => ()
    _ => fail("expected MissingSemanticField for undeclared named_assumptions")
  }
  match validate_contract_row_ir({ ..row, postconditions: [], guarantees: [] }) {
    Err(MissingSemanticField(_)) => ()
    _ => fail("expected MissingSemanticField for empty postconditions")
  }
  match validate_contract_row_ir({ ..row, effects: [] }) {
    Err(MissingSemanticField(_)) => ()
    _ => fail("expected MissingSemanticField for empty effects")
  }
}

///|
test "Q07-06 & Q07-07: prover goal projection across all backends, native intake, and per-definition translation check negative controls" {
  let row = make_contract_row_ir(
    id="row.proj.check",
    target="moonbit",
    module_path="libs/formal_bridge/demo.mbt",
    symbol="safe_sub",
    stable_goal_alias="sf_goal_safe_sub",
    interface_digest=compute_interface_digest_canonical(
      "moonbit",
      "libs/formal_bridge/demo.mbt",
      "safe_sub",
      "pub fn safe_sub(a : Int, b : Int) -> Int",
    ),
    source_digest=sha256_utf8_hex("pub fn safe_sub(a : Int, b : Int) -> Int { a - b }"),
    tree_oid=q07_test_tree(),
    scope="implementation",
    signature="pub fn safe_sub(a : Int, b : Int) -> Int",
    semantic_profile="moonbit-1.0-rc2",
    preconditions=["a >= b", "b >= 0"],
    postconditions=["res == a - b", "res >= 0"],
    effects=["pure"],
  )

  // Project across ALL 7 backends and verify translation check on every single one
  let backends : Array[ProverBackendKind] = [
    ProverLean4,
    ProverMoonProve,
    ProverEasyCrypt,
    ProverQuint,
    ProverVeil,
    ProverMars,
    ProverCbmc,
  ]
  for b in backends {
    let proj = match project_contract_row_to_prover_goal(row, b) {
      Ok(g) => g
      Err(e) => fail("projection failed for " + b.as_str() + ": " + e.to_string())
    }
    let tr = verify_definition_translation(row, proj)
    assert_true(tr.verdict == VerdictPassed)
    assert_true(proj.to_canonical_json().contains(row.contract_digest))
  }

  // Native prover intake across MoonProve, MARS, Quint, Veil, EasyCrypt
  let native_backends : Array[(ProverBackendKind, String)] = [
    (ProverMoonProve, "pub fn k(x : Int) -> Bool where { proof_ensure: res => res }"),
    (ProverMars, "requirement R1: THE `k` SHALL PROVE `True` end"),
    (ProverQuint, "val inv_ok: bool = true"),
    (ProverVeil, "safety [inv_ok] true"),
    (ProverEasyCrypt, "lemma l_ok : hoare [ M.k : true ==> res = true ]."),
  ]
  for pair in native_backends {
    let (bk, syn) = pair
    let projected_row = match
      project_native_prover_goal_to_contract_row({
        backend: bk,
        id: "row.native." + bk.as_str(),
        target: "moonbit",
        module_path: "libs/demo/k.mbt",
        symbol: "k",
        stable_goal_alias: "sf_goal_native_" + bk.as_str(),
        tree_oid: q07_test_tree(),
        scope: "model",
        signature: "pub fn k(x : Int) -> Bool",
        semantic_profile: "silverfire-native-" + bk.as_str(),
        preconditions: ["x >= 0"],
        guarantees: ["res == true"],
        invariants: [],
        effects: ["pure"],
        named_assumptions: [],
        native_prover_syntax: syn,
      }) {
      Ok(r) => r
      Err(e) => fail("native intake failed for " + bk.as_str() + ": " + e.to_string())
    }
    let intake_json = projected_row.to_canonical_json()
    match validate_prover_intake_payload(intake_json) {
      Ok(validated) => assert_eq(validated.source_prover_syntax, syn)
      Err(e) => fail("validate_prover_intake_payload failed: " + e.to_string())
    }
  }

  // Negative controls for Q07-06 & Q07-07:
  // 1) Raw unprojected prover text rejected
  match validate_prover_intake_payload("theorem foo : True := trivial") {
    Err(UnprojectedRawProverOutput(_)) => ()
    _ => fail("expected UnprojectedRawProverOutput for raw Lean theorem")
  }
  // 2) Projected row missing translation_check rejected
  match validate_prover_intake_payload(row.to_canonical_json()) {
    Err(MissingTranslationCheck(_)) => ()
    _ => fail("expected MissingTranslationCheck when translation_check is absent")
  }
  // 3) verify_definition_translation catches dropped postcondition, missing check,
  //    stale contract_digest, and forged source_definition_digest
  let good_lean = match project_contract_row_to_prover_goal(row, ProverLean4) {
    Ok(g) => g
    Err(e) => fail(e.to_string())
  }
  assert_true(
    verify_definition_translation(row, { ..good_lean, translation_check: None }).verdict ==
    VerdictFailed,
  )
  assert_true(
    verify_definition_translation(
      row,
      { ..good_lean, postconditions: ["res == a - b"] },
    ).verdict ==
    VerdictFailed,
  )
  assert_true(
    verify_definition_translation(
      row,
      { ..good_lean, native_goal_syntax: "-- dropped clauses" },
    ).verdict ==
    VerdictFailed,
  )
  let forged_chk_base = match good_lean.translation_check {
    Some(c) => {
      ..c,
      source_definition_digest: sha256_utf8_hex("forged-source-def"),
    }
    None => fail("missing translation_check")
  }
  let forged_chk = {
    ..forged_chk_base,
    check_digest: compute_translation_check_digest(forged_chk_base),
  }
  assert_true(
    verify_definition_translation(
      row,
      { ..good_lean, translation_check: Some(forged_chk) },
    ).verdict ==
    VerdictFailed,
  )
}

///|
test "Q07-08: caller binding stays intact across body-only callee edits and rejects BodyDigest, name-only, and stale digests" {
  let reg = default_release_language_adapter_registry()
  let callee_v1_src =
    #|///|
    #|/// @contract-id row.callee.double
    #|/// @goal-alias sf.goal.callee.double
    #|/// @requires x >= 0
    #|/// @ensures res == x + x
    #|pub fn double_val(x : Int) -> Int {
    #|  x + x
    #|}
  let callee_v2_body_only_src =
    #|///|
    #|/// @contract-id row.callee.double
    #|/// @goal-alias sf.goal.callee.double
    #|/// @requires x >= 0
    #|/// @ensures res == x + x
    #|pub fn double_val(x : Int) -> Int {
    #|  let tmp = x * 2
    #|  tmp
    #|}
  let callee_v1 = match
    reg.parse_contract_rows("moonbit", "libs/demo/callee.mbt", callee_v1_src, q07_test_tree()) {
    Ok(rs) => rs[0]
    Err(e) => fail(e.to_string())
  }
  let callee_v2 = match
    reg.parse_contract_rows(
      "moonbit",
      "libs/demo/callee.mbt",
      callee_v2_body_only_src,
      q07_test_other_tree(),
    ) {
    Ok(rs) => rs[0]
    Err(e) => fail(e.to_string())
  }
  let body1 = match extract_moonbit_function_body_digest(callee_v1_src, "double_val") {
    Some(d) => d
    None => fail("missing body1 digest")
  }
  let body2 = match
    extract_moonbit_function_body_digest(callee_v2_body_only_src, "double_val") {
    Some(d) => d
    None => fail("missing body2 digest")
  }
  // Body digest & source_digest changed, while interface_digest & contract_digest stayed IDENTICAL!
  assert_true(body1 != body2)
  assert_true(callee_v1.source_digest != callee_v2.source_digest)
  assert_eq(callee_v1.interface_digest, callee_v2.interface_digest)
  assert_eq(callee_v1.contract_digest, callee_v2.contract_digest)

  let caller = make_contract_row_ir(
    id="row.caller.quad",
    target="moonbit",
    module_path="libs/demo/caller.mbt",
    symbol="quad_val",
    stable_goal_alias="sf.goal.caller.quad",
    interface_digest=compute_interface_digest_canonical(
      "moonbit",
      "libs/demo/caller.mbt",
      "quad_val",
      "pub fn quad_val(x : Int) -> Int",
    ),
    source_digest=sha256_utf8_hex("pub fn quad_val(x : Int) -> Int { double_val(double_val(x)) }"),
    tree_oid=q07_test_tree(),
    scope="implementation",
    signature="pub fn quad_val(x : Int) -> Int",
    semantic_profile="moonbit-1.0-rc2",
    preconditions=["x >= 0"],
    postconditions=["res == 4 * x"],
    effects=["pure"],
    dependencies=[
      {
        callee_row_id: callee_v1.id,
        digest_kind: CALLER_BINDING_KIND_INTERFACE_DIGEST,
        callee_interface_digest: callee_v1.interface_digest,
        callee_contract_digest: callee_v1.contract_digest,
      },
    ],
    uses=[callee_v1.id],
  )

  // Positive: binds to v1 AND stays intact against body-only edited v2!
  assert_true(bind_caller_to_interface_digest(caller, [callee_v1]).verdict == VerdictPassed)
  let known_bodies : Map[String, String] = Map([(callee_v2.id, body2)])
  assert_true(
    bind_caller_to_interface_digest(caller, [callee_v2], known_body_digests=known_bodies).verdict ==
    VerdictPassed,
  )

  // Negative control 1: BodyDigest digest_kind rejected
  let bad_body_kind = make_contract_row_ir(
    id=caller.id,
    target=caller.target,
    module_path=caller.module_path,
    symbol=caller.symbol,
    stable_goal_alias=caller.stable_goal_alias,
    interface_digest=caller.interface_digest,
    source_digest=caller.source_digest,
    tree_oid=caller.tree_oid,
    scope=caller.scope,
    signature=caller.signature,
    semantic_profile=caller.semantic_profile,
    preconditions=caller.preconditions,
    postconditions=caller.postconditions,
    effects=caller.effects,
    dependencies=[
      {
        callee_row_id: callee_v1.id,
        digest_kind: "BodyDigest",
        callee_interface_digest: body1,
        callee_contract_digest: callee_v1.contract_digest,
      },
    ],
    uses=[callee_v1.id],
  )
  let r_body_kind = bind_caller_to_interface_digest(bad_body_kind, [callee_v1])
  assert_true(r_body_kind.verdict == VerdictFailed)
  assert_true(r_body_kind.reasons[0].contains("body-digest-binding-forbidden"))

  // Negative control 2: sneaking BodyDigest value under digest_kind="interface_digest" rejected
  let sneaky_body_val = make_contract_row_ir(
    id=caller.id,
    target=caller.target,
    module_path=caller.module_path,
    symbol=caller.symbol,
    stable_goal_alias=caller.stable_goal_alias,
    interface_digest=caller.interface_digest,
    source_digest=caller.source_digest,
    tree_oid=caller.tree_oid,
    scope=caller.scope,
    signature=caller.signature,
    semantic_profile=caller.semantic_profile,
    preconditions=caller.preconditions,
    postconditions=caller.postconditions,
    effects=caller.effects,
    dependencies=[
      {
        callee_row_id: callee_v1.id,
        digest_kind: CALLER_BINDING_KIND_INTERFACE_DIGEST,
        callee_interface_digest: body1,
        callee_contract_digest: callee_v1.contract_digest,
      },
    ],
    uses=[callee_v1.id],
  )
  let r_sneaky = bind_caller_to_interface_digest(
    sneaky_body_val,
    [callee_v1],
    known_body_digests=Map([(callee_v1.id, body1)]),
  )
  assert_true(r_sneaky.verdict == VerdictFailed)
  assert_true(r_sneaky.reasons[0].contains("body-digest-binding-forbidden"))

  // Negative control 3: name-only unbound `uses` reference rejected
  let name_only = make_contract_row_ir(
    id=caller.id,
    target=caller.target,
    module_path=caller.module_path,
    symbol=caller.symbol,
    stable_goal_alias=caller.stable_goal_alias,
    interface_digest=caller.interface_digest,
    source_digest=caller.source_digest,
    tree_oid=caller.tree_oid,
    scope=caller.scope,
    signature=caller.signature,
    semantic_profile=caller.semantic_profile,
    preconditions=caller.preconditions,
    postconditions=caller.postconditions,
    effects=caller.effects,
    dependencies=[],
    uses=[callee_v1.id],
  )
  let r_name_only = bind_caller_to_interface_digest(name_only, [callee_v1])
  assert_true(r_name_only.verdict == VerdictFailed)
  assert_true(r_name_only.reasons[0].contains("unbound-name-only-reference"))

  // Negative control 4: callee signature change invalidates caller binding fail-closed
  let callee_sig_changed = make_contract_row_ir(
    id=callee_v1.id,
    target=callee_v1.target,
    module_path=callee_v1.module_path,
    symbol=callee_v1.symbol,
    stable_goal_alias=callee_v1.stable_goal_alias,
    interface_digest=compute_interface_digest_canonical(
      "moonbit",
      "libs/demo/callee.mbt",
      "double_val",
      "pub fn double_val(x : Int64) -> Int64",
    ),
    source_digest=callee_v1.source_digest,
    tree_oid=callee_v1.tree_oid,
    scope=callee_v1.scope,
    signature="pub fn double_val(x : Int64) -> Int64",
    semantic_profile=callee_v1.semantic_profile,
    preconditions=callee_v1.preconditions,
    postconditions=callee_v1.postconditions,
    effects=callee_v1.effects,
  )
  assert_true(
    bind_caller_to_interface_digest(caller, [callee_sig_changed]).verdict ==
    VerdictFailed,
  )
}

///|
test "Q07-09: strict fail-closed rejection of WhyML across JSON, raw syntax, backend target, adapters, and in-memory rows" {
  // 1) Raw WhyML theory payload
  match parse_contract_row_ir_json("theory Foo\n  use int.Int\nend") {
    Err(WhymlContractRowForbidden(_)) => ()
    _ => fail("expected WhymlContractRowForbidden for theory ... end")
  }
  // 2) JSON claiming format="whyml-contract-v1"
  match
    parse_contract_row_ir_json(
      "{\"schema\":\"silverfire-contract-ir/1\",\"format\":\"whyml-contract-v1\"}",
    ) {
    Err(WhymlContractRowForbidden(_)) => ()
    _ => fail("expected WhymlContractRowForbidden for whyml format JSON")
  }
  // 3) .mlw / why3 markers
  match parse_prover_backend_kind("whyml") {
    Err(WhymlContractRowForbidden(_)) => ()
    _ => fail("expected WhymlContractRowForbidden for whyml backend")
  }
  match parse_prover_backend_kind("why3") {
    Err(WhymlContractRowForbidden(_)) => ()
    _ => fail("expected WhymlContractRowForbidden for why3 backend")
  }
  // 4) Source file ending in .mlw rejected by MoonBit and Jasmin adapters
  let reg = default_release_language_adapter_registry()
  match reg.parse_contract_rows("moonbit", "bad/spec.mlw", "pub fn f() {}", q07_test_tree()) {
    Err(WhymlContractRowForbidden(_)) => ()
    _ => fail("expected WhymlContractRowForbidden for .mlw path")
  }
  // 5) In-memory ContractRowIR carrying WhyML token in dependencies rejected
  let bad_row = make_contract_row_ir(
    id="row.ok",
    target="moonbit",
    module_path="libs/demo/ok.mbt",
    symbol="ok",
    stable_goal_alias="sf.goal.ok",
    interface_digest=compute_interface_digest_canonical(
      "moonbit", "libs/demo/ok.mbt", "ok", "pub fn ok() -> Int",
    ),
    source_digest=sha256_utf8_hex("pub fn ok() -> Int { 1 }"),
    tree_oid=q07_test_tree(),
    scope="implementation",
    signature="pub fn ok() -> Int",
    semantic_profile="moonbit-1.0-rc2",
    preconditions=[],
    postconditions=["res == 1"],
    effects=["pure"],
    dependencies=[
      {
        callee_row_id: "dep.whyml.bad",
        digest_kind: CALLER_BINDING_KIND_INTERFACE_DIGEST,
        callee_interface_digest: sha256_utf8_hex("a"),
        callee_contract_digest: sha256_utf8_hex("b"),
      },
    ],
  )
  match validate_contract_row_ir(bad_row) {
    Err(WhymlContractRowForbidden(_)) => ()
    _ => fail("expected WhymlContractRowForbidden for WhyML token in dependency")
  }
}

///|
test "W3-07 (formal_bridge): qualified MoonBit Foo::a/Foo::b identity, validated @dep, strict Jasmin source/signature/ABI match, ambiguous annotation & inconsistent manifest rejection" {
  let reg = match
    try_default_release_language_adapter_registry(
      ffi_contracts_json=q07_test_ffi_contracts_json(),
    ) {
    Ok(r) => r
    Err(e) => fail("registry build failed: " + e.to_string())
  }
  let dig_a = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let dig_b = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

  // 1. Qualified MoonBit names Foo::a and Foo::b MUST keep distinct fully-qualified identities & aliases
  let mbt_qual =
    #|/// @ensures res >= 0
    #|pub fn Foo::a(x : Int) -> Int { x }
    #|
    #|/// @ensures res >= 1
    #|/// @semantic-profile moonbit-1.0-rc2
    #|pub fn Foo::b(x : Int) -> Int { x + 1 }
  let qual_rows = match
    reg.parse_contract_rows(
      "moonbit",
      "libs/demo/foo.mbt",
      mbt_qual,
      q07_test_tree(),
    ) {
    Ok(rs) => rs
    Err(e) => fail("qualified MoonBit parse failed: " + e.to_string())
  }
  assert_eq(qual_rows.length(), 2)
  assert_eq(qual_rows[0].semantic_profile, "moonbit-1.0-rc3")
  assert_eq(qual_rows[1].semantic_profile, "moonbit-1.0-rc2")
  assert_eq(qual_rows[0].symbol, "Foo::a")
  assert_eq(qual_rows[0].id, "row.moonbit.Foo::a")
  assert_eq(qual_rows[0].stable_goal_alias, "sf.goal.moonbit.Foo::a")
  assert_eq(qual_rows[1].symbol, "Foo::b")
  assert_eq(qual_rows[1].id, "row.moonbit.Foo::b")
  assert_eq(qual_rows[1].stable_goal_alias, "sf.goal.moonbit.Foo::b")

  // 2. @dep callee|a*64|b*64 populates dependencies and malformed @dep fails closed
  let mbt_dep = "/// @ensures res == 0\n/// @dep callee|" +
    dig_a +
    "|" +
    dig_b +
    "\npub fn caller() -> Int { 0 }\n"
  let dep_rows = match
    reg.parse_contract_rows(
      "moonbit",
      "libs/demo/caller.mbt",
      mbt_dep,
      q07_test_tree(),
    ) {
    Ok(rs) => rs
    Err(e) => fail("caller @dep parse failed: " + e.to_string())
  }
  assert_eq(dep_rows.length(), 1)
  assert_eq(dep_rows[0].dependencies.length(), 1)
  assert_eq(dep_rows[0].dependencies[0].callee_row_id, "callee")
  assert_eq(dep_rows[0].dependencies[0].callee_interface_digest, dig_a)
  assert_eq(dep_rows[0].dependencies[0].callee_contract_digest, dig_b)

  let mbt_bad_dep =
    #|/// @ensures res == 0
    #|/// @dep callee|not-a-sha256|short
    #|pub fn bad_caller() -> Int { 0 }
  assert_true(
    reg.parse_contract_rows(
      "moonbit",
      "libs/demo/bad_caller.mbt",
      mbt_bad_dep,
      q07_test_tree(),
    )
    is Err(_),
  )

  // 3. Ambiguous duplicate single-value annotation and duplicate explicit @goal-alias MUST fail closed
  let mbt_ambig =
    #|/// @contract-id row.one
    #|/// @contract-id row.two
    #|/// @ensures res == 0
    #|pub fn ambig() -> Int { 0 }
  assert_true(
    reg.parse_contract_rows(
      "moonbit",
      "libs/demo/ambig.mbt",
      mbt_ambig,
      q07_test_tree(),
    )
    is Err(_),
  )
  let mbt_dup_alias =
    #|/// @goal-alias sf.goal.dup
    #|/// @ensures res == 0
    #|pub fn f1() -> Int { 0 }
    #|/// @goal-alias sf.goal.dup
    #|/// @ensures res == 1
    #|pub fn f2() -> Int { 1 }
  assert_true(
    reg.parse_contract_rows(
      "moonbit",
      "libs/demo/dup_alias.mbt",
      mbt_dup_alias,
      q07_test_tree(),
    )
    is Err(_),
  )

  // 4. Jasmin export fn sfj_k1_fp_mul() { } with 0 params or wrong source path MUST NOT inherit fc.sfj_k1_fp_mul
  let bad_jazz = "export fn sfj_k1_fp_mul() { }\n"
  assert_true(
    reg.parse_contract_rows(
      "jasmin",
      "libs/demo/spoof.jazz",
      bad_jazz,
      q07_test_tree(),
    )
    is Err(_),
  )
  assert_true(
    reg.parse_contract_rows(
      "jasmin",
      "libs/crypto_jasmin/jazz/x86_64/secp256k1_fp.jazz",
      bad_jazz,
      q07_test_tree(),
    )
    is Err(_),
  )
  let good_sig_jazz = "export fn sfj_k1_fp_mul(reg u64 rp, reg u64 ap, reg u64 bp) { }\n"
  assert_true(
    reg.parse_contract_rows(
      "jasmin",
      "libs/demo/other.jazz",
      good_sig_jazz,
      q07_test_tree(),
    )
    is Err(_),
  )
  let ok_jazz_rows = match
    reg.parse_contract_rows(
      "jasmin",
      "libs/crypto_jasmin/jazz/x86_64/secp256k1_fp.jazz",
      good_sig_jazz,
      q07_test_tree(),
    ) {
    Ok(rs) => rs
    Err(e) => fail("honest Jasmin export failed: " + e.to_string())
  }
  assert_eq(ok_jazz_rows.length(), 1)
  assert_eq(ok_jazz_rows[0].foreign_contract_ref, "fc.sfj_k1_fp_mul")

  // 5. Inconsistent FFI manifest (duplicate symbol_name) MUST be rejected
  let dup_manifest =
    #|{"schema":"silverfire-ffi-contracts/1","boundaries":[
    #|  {"contract_name":"fc.dup1","symbol_name":"sfj_dup","jasmin_source":"a.jazz","target_arch":"x86-64","contract":{"abi_calling_convention":"sysv-amd64","representation_layout":"rp:ptr(u64[4])","alias_discipline":"out_may_alias_inputs","memory_footprint":"write:rp","result_contract":"return:void"},"status":"provisional-given"},
    #|  {"contract_name":"fc.dup2","symbol_name":"sfj_dup","jasmin_source":"b.jazz","target_arch":"x86-64","contract":{"abi_calling_convention":"sysv-amd64","representation_layout":"rp:ptr(u64[4])","alias_discipline":"out_may_alias_inputs","memory_footprint":"write:rp","result_contract":"return:void"},"status":"provisional-given"}
    #|]}
  assert_true(
    try_default_release_language_adapter_registry(
      ffi_contracts_json=dup_manifest,
    )
    is Err(_),
  )
}

///|
test "W3-08 (formal_bridge): rejects body digest relabeled as interface with refreshed hashes and weakened goals hiding required strings in comments, while retaining genuine body-only edit and WhyML controls" {
  let reg = try_default_release_language_adapter_registry().unwrap()
  let callee_v1_src =
    #|/// @contract-id row.w308.callee
    #|/// @requires x >= 0
    #|/// @ensures res >= x
    #|pub fn inc(x : Int) -> Int { x + 1 }
  let callee_v2_src =
    #|/// @contract-id row.w308.callee
    #|/// @requires x >= 0
    #|/// @ensures res >= x
    #|pub fn inc(x : Int) -> Int { let y = x + 2; y - 1 }
  let callee_v1 = reg.parse_contract_rows(
    "moonbit",
    "libs/demo/w308_callee.mbt",
    callee_v1_src,
    q07_test_tree(),
  ).unwrap()[0]
  let callee_v2 = reg.parse_contract_rows(
    "moonbit",
    "libs/demo/w308_callee.mbt",
    callee_v2_src,
    q07_test_tree(),
  ).unwrap()[0]
  assert_eq(callee_v1.interface_digest, callee_v2.interface_digest)
  assert_eq(callee_v1.contract_digest, callee_v2.contract_digest)

  // Attack A: Relabel body digest as interface_digest + refresh contract_digest & caller dep
  let fake_body_digest = sha256_utf8_hex("{ x + 1 }")
  let relabeled_callee = make_contract_row_ir(
    id=callee_v1.id,
    target=callee_v1.target,
    module_path=callee_v1.module_path,
    symbol=callee_v1.symbol,
    stable_goal_alias=callee_v1.stable_goal_alias,
    interface_digest=fake_body_digest,
    source_digest=callee_v1.source_digest,
    tree_oid=callee_v1.tree_oid,
    scope=callee_v1.scope,
    signature=callee_v1.signature,
    semantic_profile=callee_v1.semantic_profile,
    preconditions=callee_v1.preconditions,
    postconditions=callee_v1.postconditions,
    effects=callee_v1.effects,
    memory_footprint=callee_v1.memory_footprint,
    alias_discipline=callee_v1.alias_discipline,
    representation_layout=callee_v1.representation_layout,
    foreign_contract_ref=callee_v1.foreign_contract_ref,
  )
  assert_true(validate_contract_row_ir(relabeled_callee) is Err(_))
  let refreshed_caller = make_contract_row_ir(
    id="row.w308.caller",
    target="moonbit",
    module_path="libs/demo/w308_caller.mbt",
    symbol="call_inc",
    stable_goal_alias="sf.goal.moonbit.call_inc",
    interface_digest=compute_interface_digest_canonical(
      "moonbit", "libs/demo/w308_caller.mbt", "call_inc", "pub fn call_inc(x : Int) -> Int",
    ),
    source_digest=sha256_utf8_hex("pub fn call_inc(x : Int) -> Int { inc(x) }"),
    tree_oid=q07_test_tree(),
    scope="implementation",
    signature="pub fn call_inc(x : Int) -> Int",
    semantic_profile="moonbit-1.0-rc2",
    preconditions=["x >= 0"],
    postconditions=["res >= x"],
    effects=["pure"],
    dependencies=[
      {
        callee_row_id: relabeled_callee.id,
        digest_kind: CALLER_BINDING_KIND_INTERFACE_DIGEST,
        callee_interface_digest: relabeled_callee.interface_digest,
        callee_contract_digest: relabeled_callee.contract_digest,
      },
    ],
    uses=[relabeled_callee.id],
  )
  assert_true(
    bind_caller_to_interface_digest(refreshed_caller, [relabeled_callee]).verdict ==
    VerdictFailed,
  )

  // Honest caller stays valid across genuine body-only edit callee_v2
  let honest_caller = make_contract_row_ir(
    id="row.w308.caller_ok",
    target="moonbit",
    module_path="libs/demo/w308_caller.mbt",
    symbol="call_inc_ok",
    stable_goal_alias="sf.goal.moonbit.call_inc_ok",
    interface_digest=compute_interface_digest_canonical(
      "moonbit", "libs/demo/w308_caller.mbt", "call_inc_ok", "pub fn call_inc_ok(x : Int) -> Int",
    ),
    source_digest=sha256_utf8_hex("pub fn call_inc_ok(x : Int) -> Int { inc(x) }"),
    tree_oid=q07_test_tree(),
    scope="implementation",
    signature="pub fn call_inc_ok(x : Int) -> Int",
    semantic_profile="moonbit-1.0-rc2",
    preconditions=["x >= 0"],
    postconditions=["res >= x"],
    effects=["pure"],
    dependencies=[
      {
        callee_row_id: callee_v1.id,
        digest_kind: CALLER_BINDING_KIND_INTERFACE_DIGEST,
        callee_interface_digest: callee_v1.interface_digest,
        callee_contract_digest: callee_v1.contract_digest,
      },
    ],
    uses=[callee_v1.id],
  )
  assert_true(
    bind_caller_to_interface_digest(honest_caller, [callee_v2]).verdict ==
    VerdictPassed,
  )

  // Attack B: Weakened Lean4 goal hiding required strings ONLY in comments, with refreshed translation_check digests
  let honest_lean = project_contract_row_to_prover_goal(
    callee_v1,
    ProverLean4,
  ).unwrap()
  assert_true(
    verify_definition_translation(callee_v1, honest_lean).verdict ==
    VerdictPassed,
  )
  let weakened_lean_syntax = "-- " +
    callee_v1.stable_goal_alias +
    " x >= 0 res >= x\n/- res >= x -/\ntheorem " +
    callee_v1.stable_goal_alias +
    " : True := trivial"
  let orig_chk = honest_lean.translation_check.unwrap()
  let forged_chk_draft : DefinitionTranslationCheck = {
    ..orig_chk,
    projected_goal_digest: sha256_utf8_hex(weakened_lean_syntax),
    check_digest: "",
  }
  let forged_chk : DefinitionTranslationCheck = {
    ..forged_chk_draft,
    check_digest: compute_translation_check_digest(forged_chk_draft),
  }
  let weakened_lean : ProjectedProverGoal = {
    ..honest_lean,
    native_goal_syntax: weakened_lean_syntax,
    translation_check: Some(forged_chk),
  }
  assert_true(
    verify_definition_translation(callee_v1, weakened_lean).verdict ==
    VerdictFailed,
  )

  // Also reject EasyCrypt weakened goal hiding preconditions/postconditions inside (* ... *) comments
  let honest_ec = project_contract_row_to_prover_goal(
    callee_v1,
    ProverEasyCrypt,
  ).unwrap()
  assert_true(
    verify_definition_translation(callee_v1, honest_ec).verdict ==
    VerdictPassed,
  )
  let weak_ec_syn = "(* " +
    callee_v1.stable_goal_alias +
    " x >= 0 res >= x *)\nlemma " +
    callee_v1.stable_goal_alias +
    " : hoare [ M.inc : true ==> true ]."
  let ec_orig_chk = honest_ec.translation_check.unwrap()
  let ec_forged_draft : DefinitionTranslationCheck = {
    ..ec_orig_chk,
    projected_goal_digest: sha256_utf8_hex(weak_ec_syn),
    check_digest: "",
  }
  let ec_forged : DefinitionTranslationCheck = {
    ..ec_forged_draft,
    check_digest: compute_translation_check_digest(ec_forged_draft),
  }
  assert_true(
    verify_definition_translation(
      callee_v1,
      {
        ..honest_ec,
        native_goal_syntax: weak_ec_syn,
        translation_check: Some(ec_forged),
      },
    ).verdict ==
    VerdictFailed,
  )

  // Retain WhyML rejection control
  assert_true(
    parse_contract_row_ir_json("theory Bad\n  use int.Int\nend")
    is Err(WhymlContractRowForbidden(_)),
  )
}

///|
test "W3-07 r3 (formal_bridge): rejects conflicting source annotations on manifest-bound Jasmin FFI fields and accepts matching annotations" {
  let reg = try_default_release_language_adapter_registry(
    ffi_contracts_json=q07_test_ffi_contracts_json(),
  ).unwrap()
  let path = "libs/crypto_jasmin/jazz/x86_64/secp256k1_fp.jazz"
  let conflict_cases : Array[(String, String)] = [
    (
      "// @foreign-contract fc.UNRELATED\nexport fn sfj_k1_fp_mul(reg u64 rp, reg u64 ap, reg u64 bp) { }\n",
      "Q07[manifest-annotation-conflict]: @foreign-contract 'fc.UNRELATED' conflicts with manifest 'fc.sfj_k1_fp_mul'",
    ),
    (
      "// @abi win64\nexport fn sfj_k1_fp_mul(reg u64 rp, reg u64 ap, reg u64 bp) { }\n",
      "Q07[manifest-annotation-conflict]: @abi 'win64'",
    ),
    (
      "// @semantic-profile jasmin-arm64-aapcs64\nexport fn sfj_k1_fp_mul(reg u64 rp, reg u64 ap, reg u64 bp) { }\n",
      "Q07[manifest-annotation-conflict]: @semantic-profile",
    ),
    (
      "// @representation u32_be\nexport fn sfj_k1_fp_mul(reg u64 rp, reg u64 ap, reg u64 bp) { }\n",
      "Q07[manifest-annotation-conflict]: @representation",
    ),
    (
      "// @representation-layout u32_be\nexport fn sfj_k1_fp_mul(reg u64 rp, reg u64 ap, reg u64 bp) { }\n",
      "Q07[manifest-annotation-conflict]: @representation-layout",
    ),
    (
      "// @memory none\nexport fn sfj_k1_fp_mul(reg u64 rp, reg u64 ap, reg u64 bp) { }\n",
      "Q07[manifest-annotation-conflict]: @memory",
    ),
    (
      "// @memory-footprint none\nexport fn sfj_k1_fp_mul(reg u64 rp, reg u64 ap, reg u64 bp) { }\n",
      "Q07[manifest-annotation-conflict]: @memory-footprint",
    ),
    (
      "// @alias-discipline no_alias\nexport fn sfj_k1_fp_mul(reg u64 rp, reg u64 ap, reg u64 bp) { }\n",
      "Q07[manifest-annotation-conflict]: @alias-discipline",
    ),
  ]
  for pair in conflict_cases {
    let (src, expected_sub) = pair
    match reg.parse_contract_rows("jasmin", path, src, q07_test_tree()) {
      Ok(_) => fail("expected conflict error containing: " + expected_sub)
      Err(e) => assert_true(e.to_string().contains(expected_sub))
    }
  }
  // Matching @foreign-contract fc.sfj_k1_fp_mul passes cleanly!
  let matching_jazz =
    #|// @foreign-contract fc.sfj_k1_fp_mul
    #|export fn sfj_k1_fp_mul(reg u64 rp, reg u64 ap, reg u64 bp) { }
  let ok_rows = reg
    .parse_contract_rows("jasmin", path, matching_jazz, q07_test_tree())
    .unwrap()
  assert_eq(ok_rows.length(), 1)
  assert_eq(ok_rows[0].foreign_contract_ref, "fc.sfj_k1_fp_mul")
}
