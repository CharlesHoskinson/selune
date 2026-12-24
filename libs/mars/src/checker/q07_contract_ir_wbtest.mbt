///|
/// Silverfire v1.0.0 Q07 Host Language Adapters & Contract Row IR checker test suite
/// (`libs/mars/src/checker/q07_contract_ir_wbtest.mbt`, `Q07-01`..`Q07-09`).
/// Covers positive + negative executable controls for every requirement and verifies
/// 40/64-zero placeholder tree OID rejection and byte-identical digest computation.

///|
fn q07_mars_test_tree() -> String {
  "d19410648be51ab5395216f3a8ff531c1844ebdb"
}

///|
fn q07_mars_test_other_tree() -> String {
  "1111111122222222333333334444444455555555"
}

///|
fn q07_mars_test_ffi_json() -> String {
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
test "Q07-01 (checker): pure MoonBit control plane check accepts declared stubs and rejects Python/Rust/undeclared C" {
  let ok_rep = q07_check_control_plane_moonbit_only(
    [
      ("libs/mars/moon.mod", "name = \"hoskinson/agentic_mars\""),
      ("libs/mars/cmd/moon.pkg", "options(\"native-stub\": [ \"proc_stub.c\" ])"),
      ("libs/mars/cmd/proc_stub.c", "int stub() { return 0; }"),
      ("libs/mars/src/checker/q07_contract_ir.mbt", "pub fn x() -> Unit { () }"),
    ],
    ["libs/mars"],
  )
  assert_true(ok_rep.verdict == Passed)
  assert_eq(ok_rep.violations.length(), 0)

  let py_rep = q07_check_control_plane_moonbit_only(
    [
      ("libs/mars/moon.mod", "name = \"hoskinson/agentic_mars\""),
      ("libs/mars/src/checker/q07_contract_ir.mbt", "pub fn x() -> Unit { () }"),
      ("libs/mars/src/checker/rogue.py", "print(1)"),
    ],
    ["libs/mars"],
  )
  assert_true(py_rep.verdict == Failed)
  assert_true(py_rep.violations.length() > 0)

  let c_rep = q07_check_control_plane_moonbit_only(
    [
      ("libs/mars/moon.mod", "name = \"hoskinson/agentic_mars\""),
      ("libs/mars/src/checker/q07_contract_ir.mbt", "pub fn x() -> Unit { () }"),
      ("libs/mars/src/checker/undeclared.c", "int bad() { return 1; }"),
    ],
    ["libs/mars"],
  )
  assert_true(c_rep.verdict == Failed)
}

///|
priv struct Q07MarsCustomAdaAdapter {
  ver : String
}

///|
impl Q07LanguageAdapter for Q07MarsCustomAdaAdapter with adapter_id(self) {
  "custom-ada-adapter/" + self.ver
}

///|
impl Q07LanguageAdapter for Q07MarsCustomAdaAdapter with target_language(_self) {
  "ada"
}

///|
impl Q07LanguageAdapter for Q07MarsCustomAdaAdapter with supported_extensions(_self) {
  [".ads", ".adb"]
}

///|
impl Q07LanguageAdapter for Q07MarsCustomAdaAdapter with compute_interface_digest(
  _self,
  source_path,
  symbol,
  signature,
) {
  Ok(
    q07_compute_interface_digest_canonical("ada", source_path, symbol, signature),
  )
}

///|
impl Q07LanguageAdapter for Q07MarsCustomAdaAdapter with parse_contract_rows(
  _self,
  source_path,
  source_text,
  tree_oid,
) {
  let sig = "function Inc(X : Natural) return Positive"
  let row = q07_make_contract_row_ir(
    id="row.ada.inc",
    target="ada",
    module_path=source_path,
    symbol="Inc",
    stable_goal_alias="sf.goal.ada.inc",
    interface_digest=q07_compute_interface_digest_canonical(
      "ada", source_path, "Inc", sig,
    ),
    source_digest=t08_sha256_utf8_hex(source_text),
    tree_oid~,
    scope="implementation",
    signature=sig,
    semantic_profile="spark-ada-2022",
    preconditions=["X < Natural'Last"],
    postconditions=["Result = X + 1"],
    effects=["pure"],
  )
  Ok([row])
}

///|
impl Q07LanguageAdapter for Q07MarsCustomAdaAdapter with emit_contract_row_ir(
  _self,
  row,
) {
  match q07_validate_contract_row_ir(row) {
    Ok(_) => Ok(row.to_canonical_json())
    Err(e) => Err(e)
  }
}

///|
impl Q07LanguageAdapter for Q07MarsCustomAdaAdapter with project_prover_goal(
  _self,
  row,
  backend,
) {
  q07_project_contract_row_to_prover_goal(row, backend)
}

///|
impl Q07LanguageAdapter for Q07MarsCustomAdaAdapter with check_definition_translation(
  _self,
  row,
  projected,
) {
  q07_verify_definition_translation(row, projected)
}

///|
impl Q07LanguageAdapter for Q07MarsCustomAdaAdapter with self_check(self) {
  Ok({
    adapter_id: Q07LanguageAdapter::adapter_id(self),
    target_language: "ada",
    verdict: Passed,
    rows_checked: 1,
    detail: "ada custom adapter ok",
  })
}

///|
test "Q07-02 & Q07-03 (checker): uniform LanguageAdapter boundary, release MoonBit+Jasmin adapters, and negative controls" {
  let reg = match
    q07_default_release_language_adapter_registry(
      ffi_contracts_json=q07_mars_test_ffi_json(),
    ) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  let rel = q07_verify_release_adapters(reg)
  assert_true(rel.verdict == Passed)
  assert_true(rel.has_moonbit && rel.moonbit_self_check_ok)
  assert_true(rel.has_jasmin && rel.jasmin_self_check_ok)

  // Plug in a third language without editing core orchestrators
  let ada : Q07MarsCustomAdaAdapter = { ver: "1" }
  assert_true(reg.register(ada) is Ok(_))
  let ada_rows = match
    reg.parse_contract_rows("ada", "demo/inc.ads", "package Inc is end;", q07_mars_test_tree()) {
    Ok(rs) => rs
    Err(e) => fail(e.to_string())
  }
  assert_eq(ada_rows.length(), 1)
  assert_eq(ada_rows[0].target, "ada")

  // Negative controls: unregistered language, duplicate adapter, boundary coupling, missing release adapter
  match reg.parse_contract_rows("fortran", "a.f90", "", q07_mars_test_tree()) {
    Err(AdapterNotRegistered(_)) => ()
    _ => fail("expected AdapterNotRegistered")
  }
  let ada_dup : Q07MarsCustomAdaAdapter = { ver: "2" }
  match reg.register(ada_dup) {
    Err(DuplicateLanguageAdapter(_)) => ()
    _ => fail("expected DuplicateLanguageAdapter")
  }
  let good_boundary = q07_audit_language_adapter_boundary([
    (
      "libs/mars/src/checker/orch.mbt",
      "pub fn run(reg : Q07LanguageAdapterRegistry, t : String) { reg.has_adapter(t) }",
    ),
  ])
  assert_true(good_boundary.verdict == Passed)
  let bad_boundary = q07_audit_language_adapter_boundary([
    (
      "libs/mars/src/checker/bad.mbt",
      "pub fn run(t : String) { if t == \"jasmin\" { parse_jasmin_direct() } }",
    ),
  ])
  assert_true(bad_boundary.verdict == Failed)

  let incomplete = Q07LanguageAdapterRegistry::new()
  let _ = incomplete.register(Q07MoonBitLanguageAdapter::new())
  assert_true(q07_verify_release_adapters(incomplete).verdict == Failed)
}

///|
test "Q07-04 & Q07-05 (checker): ContractRowIR identity/semantic validation, JSON round-trip, and zero-tree-OID rejection" {
  let row = q07_make_contract_row_ir(
    id="row.k1.fp_mul",
    target="jasmin",
    module_path="libs/crypto_jasmin/jazz/x86_64/secp256k1_fp.jazz",
    symbol="sfj_k1_fp_mul",
    stable_goal_alias="sf.goal.k1.fp_mul",
    interface_digest=q07_compute_interface_digest_canonical(
      "jasmin",
      "libs/crypto_jasmin/jazz/x86_64/secp256k1_fp.jazz",
      "sfj_k1_fp_mul",
      "export fn sfj_k1_fp_mul(reg u64 rp, reg u64 ap, reg u64 bp)",
      memory_footprint="read:ap[0..32],bp[0..32];write:rp[0..32]",
      alias_discipline="out_may_alias_inputs",
      representation_layout="u64[4]_le_canonical",
      foreign_contract_ref="fc.sfj_k1_fp_mul",
    ),
    source_digest=t08_sha256_utf8_hex("jasmin body"),
    tree_oid=q07_mars_test_tree(),
    scope="implementation",
    signature="export fn sfj_k1_fp_mul(reg u64 rp, reg u64 ap, reg u64 bp)",
    semantic_profile="jasmin-x86-64-sysv-amd64",
    preconditions=["canonical(ap)", "canonical(bp)"],
    postconditions=["rp == (ap * bp) mod p"],
    effects=["mem:write:rp[0..32]"],
    memory_footprint="read:ap[0..32],bp[0..32];write:rp[0..32]",
    alias_discipline="out_may_alias_inputs",
    representation_layout="u64[4]_le_canonical",
    foreign_contract_ref="fc.sfj_k1_fp_mul",
    named_assumptions=["provisional-given:fc.sfj_k1_fp_mul"],
  )
  assert_true(q07_validate_contract_row_ir(row) is Ok(_))
  let canon = row.to_canonical_json()
  let decoded = match q07_parse_contract_row_ir_json(canon) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  assert_eq(decoded, row)

  // Negative controls: 40-zero & 64-zero placeholder tree OIDs MUST FAIL
  match
    q07_validate_contract_row_ir({
      ..row,
      tree_oid: "0000000000000000000000000000000000000000",
    }) {
    Err(InvalidDigestFormat(_)) => ()
    _ => fail("expected 40-zero placeholder tree_oid rejection")
  }
  match
    q07_validate_contract_row_ir({
      ..row,
      tree_oid: "0000000000000000000000000000000000000000000000000000000000000000",
    }) {
    Err(InvalidDigestFormat(_)) => ()
    _ => fail("expected 64-zero placeholder tree_oid rejection")
  }
  match q07_validate_contract_row_ir({ ..row, stable_goal_alias: "" }) {
    Err(MissingIdentityField(_)) => ()
    _ => fail("expected MissingIdentityField for blank stable_goal_alias")
  }
  match q07_validate_contract_row_ir({ ..row, semantic_profile: "" }) {
    Err(MissingSemanticField(_)) => ()
    _ => fail("expected MissingSemanticField for blank semantic_profile")
  }
  match q07_validate_contract_row_ir({ ..row, named_assumptions_declared: false }) {
    Err(MissingSemanticField(_)) => ()
    _ => fail("expected MissingSemanticField for undeclared named_assumptions")
  }
  match
    q07_validate_contract_row_ir({
      ..row,
      contract_digest: "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
    }) {
    Err(ContractDigestMismatch(..)) => ()
    _ => fail("expected ContractDigestMismatch")
  }
}

///|
test "Q07-06, Q07-07, Q07-08, Q07-09 (checker): projection, translation check, interface-digest caller binding, and WhyML rejection" {
  let callee_v1 = q07_make_contract_row_ir(
    id="row.callee.add",
    target="moonbit",
    module_path="libs/demo/add.mbt",
    symbol="safe_add",
    stable_goal_alias="sf_goal_safe_add",
    interface_digest=q07_compute_interface_digest_canonical(
      "moonbit",
      "libs/demo/add.mbt",
      "safe_add",
      "pub fn safe_add(a : Int, b : Int) -> Int",
    ),
    source_digest=t08_sha256_utf8_hex("pub fn safe_add(a : Int, b : Int) -> Int { a + b }"),
    tree_oid=q07_mars_test_tree(),
    scope="implementation",
    signature="pub fn safe_add(a : Int, b : Int) -> Int",
    semantic_profile="moonbit-1.0-rc2",
    preconditions=["a >= 0", "b >= 0"],
    postconditions=["res == a + b"],
    effects=["pure"],
  )
  // Body-only edit changes source_digest & tree_oid while keeping interface_digest & contract_digest identical
  let callee_v2 = q07_make_contract_row_ir(
    id="row.callee.add",
    target="moonbit",
    module_path="libs/demo/add.mbt",
    symbol="safe_add",
    stable_goal_alias="sf_goal_safe_add",
    interface_digest=callee_v1.interface_digest,
    source_digest=t08_sha256_utf8_hex("pub fn safe_add(a : Int, b : Int) -> Int { let r = a + b; r }"),
    tree_oid=q07_mars_test_other_tree(),
    scope="implementation",
    signature="pub fn safe_add(a : Int, b : Int) -> Int",
    semantic_profile="moonbit-1.0-rc2",
    preconditions=["a >= 0", "b >= 0"],
    postconditions=["res == a + b"],
    effects=["pure"],
  )
  assert_eq(callee_v1.contract_digest, callee_v2.contract_digest)

  // Q07-06 & Q07-07: Project & round-trip ProjectedProverGoal JSON + verify translation
  let backends : Array[Q07ProverBackendKind] = [
    Q07ProverLean4,
    Q07ProverMoonProve,
    Q07ProverEasyCrypt,
    Q07ProverQuint,
    Q07ProverVeil,
    Q07ProverMars,
    Q07ProverCbmc,
  ]
  for bk in backends {
    let proj = match q07_project_contract_row_to_prover_goal(callee_v1, bk) {
      Ok(g) => g
      Err(e) => fail(e.to_string())
    }
    let decoded_proj = match
      q07_parse_projected_prover_goal_json(proj.to_canonical_json()) {
      Ok(g) => g
      Err(e) => fail("projected goal round-trip failed: " + e.to_string())
    }
    assert_eq(decoded_proj, proj)
    assert_true(
      q07_verify_definition_translation(callee_v1, decoded_proj).verdict == Passed,
    )
  }

  // Q07-06/07 Negative controls: raw prover text, missing translation_check, dropped postcondition
  match q07_validate_prover_intake_payload("lemma bad : True := trivial") {
    Err(UnprojectedRawProverOutput(_)) => ()
    _ => fail("expected UnprojectedRawProverOutput")
  }
  let lean_proj = match
    q07_project_contract_row_to_prover_goal(callee_v1, Q07ProverLean4) {
    Ok(g) => g
    Err(e) => fail(e.to_string())
  }
  assert_true(
    q07_verify_definition_translation(callee_v1, { ..lean_proj, translation_check: None }).verdict ==
    Failed,
  )
  assert_true(
    q07_verify_definition_translation(
      callee_v1,
      { ..lean_proj, native_goal_syntax: "-- dropped postcondition" },
    ).verdict ==
    Failed,
  )

  // Q07-08: Caller binding survives body-only edit and rejects BodyDigest & name-only refs
  let caller = q07_make_contract_row_ir(
    id="row.caller.sum3",
    target="moonbit",
    module_path="libs/demo/sum3.mbt",
    symbol="sum3",
    stable_goal_alias="sf_goal_sum3",
    interface_digest=q07_compute_interface_digest_canonical(
      "moonbit",
      "libs/demo/sum3.mbt",
      "sum3",
      "pub fn sum3(a : Int, b : Int, c : Int) -> Int",
    ),
    source_digest=t08_sha256_utf8_hex("pub fn sum3(...) { ... }"),
    tree_oid=q07_mars_test_tree(),
    scope="implementation",
    signature="pub fn sum3(a : Int, b : Int, c : Int) -> Int",
    semantic_profile="moonbit-1.0-rc2",
    preconditions=["a >= 0", "b >= 0", "c >= 0"],
    postconditions=["res == a + b + c"],
    effects=["pure"],
    dependencies=[
      {
        callee_row_id: callee_v1.id,
        digest_kind: Q07_CALLER_BINDING_KIND_INTERFACE_DIGEST,
        callee_interface_digest: callee_v1.interface_digest,
        callee_contract_digest: callee_v1.contract_digest,
      },
    ],
    uses=[callee_v1.id],
  )
  assert_true(q07_bind_caller_to_interface_digest(caller, [callee_v1]).verdict == Passed)
  assert_true(q07_bind_caller_to_interface_digest(caller, [callee_v2]).verdict == Passed)

  // BodyDigest binding rejected
  let body_caller = q07_make_contract_row_ir(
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
        callee_interface_digest: callee_v1.source_digest,
        callee_contract_digest: callee_v1.contract_digest,
      },
    ],
    uses=[callee_v1.id],
  )
  let r_body = q07_bind_caller_to_interface_digest(body_caller, [callee_v1])
  assert_true(r_body.verdict == Failed)
  assert_true(r_body.reasons[0].contains("body-digest-binding-forbidden"))

  // Q07-09: WhyML rejected fail-closed
  match q07_parse_contract_row_ir_json("theory Bad\n  use int.Int\nend") {
    Err(WhymlContractRowForbidden(_)) => ()
    _ => fail("expected WhymlContractRowForbidden")
  }
  match q07_parse_prover_backend_kind("whyml") {
    Err(WhymlContractRowForbidden(_)) => ()
    _ => fail("expected WhymlContractRowForbidden for whyml backend")
  }
}

///|
test "W3-07 (checker): qualified MoonBit Foo::a/Foo::b identity, validated @dep, strict Jasmin source/signature/ABI match, ambiguous annotation & inconsistent manifest rejection" {
  let reg = match
    q07_default_release_language_adapter_registry(
      ffi_contracts_json=q07_mars_test_ffi_json(),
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
      q07_mars_test_tree(),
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

  // 2. @dep callee|a*64|b*64 MUST populate dependencies and malformed @dep MUST fail closed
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
      q07_mars_test_tree(),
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
      q07_mars_test_tree(),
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
      q07_mars_test_tree(),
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
      q07_mars_test_tree(),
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
      q07_mars_test_tree(),
    )
    is Err(_),
  )
  // Even at the exact right source path, wrong parameter arity/signature MUST fail closed
  assert_true(
    reg.parse_contract_rows(
      "jasmin",
      "libs/crypto_jasmin/jazz/x86_64/secp256k1_fp.jazz",
      bad_jazz,
      q07_mars_test_tree(),
    )
    is Err(_),
  )
  // Even with right signature, wrong source path MUST fail closed
  let good_sig_jazz = "export fn sfj_k1_fp_mul(reg u64 rp, reg u64 ap, reg u64 bp) { }\n"
  assert_true(
    reg.parse_contract_rows(
      "jasmin",
      "libs/demo/other.jazz",
      good_sig_jazz,
      q07_mars_test_tree(),
    )
    is Err(_),
  )
  // Exact right source path + matching 3 reg u64 params + void return succeeds and binds fc.sfj_k1_fp_mul
  let ok_jazz_rows = match
    reg.parse_contract_rows(
      "jasmin",
      "libs/crypto_jasmin/jazz/x86_64/secp256k1_fp.jazz",
      good_sig_jazz,
      q07_mars_test_tree(),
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
    q07_default_release_language_adapter_registry(
      ffi_contracts_json=dup_manifest,
    )
    is Err(_),
  )
}

///|
test "W3-08 (checker): rejects body digest relabeled as interface with refreshed hashes and weakened goals hiding required strings in comments, while retaining genuine body-only edit and WhyML controls" {
  // 1. Body digest relabeled as interface_digest with refreshed contract_digest & refreshed caller dependency
  let reg = q07_default_release_language_adapter_registry().unwrap()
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
    q07_mars_test_tree(),
  ).unwrap()[0]
  let callee_v2 = reg.parse_contract_rows(
    "moonbit",
    "libs/demo/w308_callee.mbt",
    callee_v2_src,
    q07_mars_test_tree(),
  ).unwrap()[0]
  // Genuine body-only edit keeps identical interface_digest and contract_digest
  assert_eq(callee_v1.interface_digest, callee_v2.interface_digest)
  assert_eq(callee_v1.contract_digest, callee_v2.contract_digest)
  assert_true(callee_v1.source_digest != callee_v2.source_digest)

  // Attack A: Relabel callee body/source digest as interface_digest and refresh contract_digest + caller dep
  let fake_body_digest = t08_sha256_utf8_hex("{ x + 1 }")
  let relabeled_callee = q07_make_contract_row_ir(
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
  assert_true(q07_validate_contract_row_ir(relabeled_callee) is Err(_))
  let refreshed_caller = q07_make_contract_row_ir(
    id="row.w308.caller",
    target="moonbit",
    module_path="libs/demo/w308_caller.mbt",
    symbol="call_inc",
    stable_goal_alias="sf.goal.moonbit.call_inc",
    interface_digest=q07_compute_interface_digest_canonical(
      "moonbit", "libs/demo/w308_caller.mbt", "call_inc", "pub fn call_inc(x : Int) -> Int",
    ),
    source_digest=t08_sha256_utf8_hex("pub fn call_inc(x : Int) -> Int { inc(x) }"),
    tree_oid=q07_mars_test_tree(),
    scope="implementation",
    signature="pub fn call_inc(x : Int) -> Int",
    semantic_profile="moonbit-1.0-rc2",
    preconditions=["x >= 0"],
    postconditions=["res >= x"],
    effects=["pure"],
    dependencies=[
      {
        callee_row_id: relabeled_callee.id,
        digest_kind: Q07_CALLER_BINDING_KIND_INTERFACE_DIGEST,
        callee_interface_digest: relabeled_callee.interface_digest,
        callee_contract_digest: relabeled_callee.contract_digest,
      },
    ],
    uses=[relabeled_callee.id],
  )
  let bind_relabeled = q07_bind_caller_to_interface_digest(
    refreshed_caller,
    [relabeled_callee],
  )
  assert_true(bind_relabeled.verdict == Failed)

  // Honest caller bound to callee_v1 stays valid across genuine body-only edit callee_v2
  let honest_caller = q07_make_contract_row_ir(
    id="row.w308.caller_ok",
    target="moonbit",
    module_path="libs/demo/w308_caller.mbt",
    symbol="call_inc_ok",
    stable_goal_alias="sf.goal.moonbit.call_inc_ok",
    interface_digest=q07_compute_interface_digest_canonical(
      "moonbit", "libs/demo/w308_caller.mbt", "call_inc_ok", "pub fn call_inc_ok(x : Int) -> Int",
    ),
    source_digest=t08_sha256_utf8_hex("pub fn call_inc_ok(x : Int) -> Int { inc(x) }"),
    tree_oid=q07_mars_test_tree(),
    scope="implementation",
    signature="pub fn call_inc_ok(x : Int) -> Int",
    semantic_profile="moonbit-1.0-rc2",
    preconditions=["x >= 0"],
    postconditions=["res >= x"],
    effects=["pure"],
    dependencies=[
      {
        callee_row_id: callee_v1.id,
        digest_kind: Q07_CALLER_BINDING_KIND_INTERFACE_DIGEST,
        callee_interface_digest: callee_v1.interface_digest,
        callee_contract_digest: callee_v1.contract_digest,
      },
    ],
    uses=[callee_v1.id],
  )
  assert_true(
    q07_bind_caller_to_interface_digest(honest_caller, [callee_v2]).verdict ==
    Passed,
  )

  // Attack B: Weakened Lean4 goal hiding required strings ONLY in comments, with refreshed translation_check digests
  let honest_lean = q07_project_contract_row_to_prover_goal(
    callee_v1,
    Q07ProverLean4,
  ).unwrap()
  assert_true(
    q07_verify_definition_translation(callee_v1, honest_lean).verdict == Passed,
  )
  let weakened_lean_syntax = "-- " +
    callee_v1.stable_goal_alias +
    " x >= 0 res >= x\n/- res >= x -/\ntheorem " +
    callee_v1.stable_goal_alias +
    " : True := trivial"
  let orig_chk = honest_lean.translation_check.unwrap()
  let forged_chk_draft : Q07DefinitionTranslationCheck = {
    ..orig_chk,
    projected_goal_digest: t08_sha256_utf8_hex(weakened_lean_syntax),
    check_digest: "",
  }
  let forged_chk : Q07DefinitionTranslationCheck = {
    ..forged_chk_draft,
    check_digest: q07_compute_translation_check_digest(forged_chk_draft),
  }
  let weakened_lean : Q07ProjectedProverGoal = {
    ..honest_lean,
    native_goal_syntax: weakened_lean_syntax,
    translation_check: Some(forged_chk),
  }
  let tr_weak = q07_verify_definition_translation(callee_v1, weakened_lean)
  assert_true(tr_weak.verdict == Failed)

  // Also reject EasyCrypt weakened goal hiding preconditions/postconditions inside (* ... *) comments
  let honest_ec = q07_project_contract_row_to_prover_goal(
    callee_v1,
    Q07ProverEasyCrypt,
  ).unwrap()
  assert_true(
    q07_verify_definition_translation(callee_v1, honest_ec).verdict == Passed,
  )
  let weak_ec_syn = "(* " +
    callee_v1.stable_goal_alias +
    " x >= 0 res >= x *)\nlemma " +
    callee_v1.stable_goal_alias +
    " : hoare [ M.inc : true ==> true ]."
  let ec_orig_chk = honest_ec.translation_check.unwrap()
  let ec_forged_draft : Q07DefinitionTranslationCheck = {
    ..ec_orig_chk,
    projected_goal_digest: t08_sha256_utf8_hex(weak_ec_syn),
    check_digest: "",
  }
  let ec_forged : Q07DefinitionTranslationCheck = {
    ..ec_forged_draft,
    check_digest: q07_compute_translation_check_digest(ec_forged_draft),
  }
  assert_true(
    q07_verify_definition_translation(
      callee_v1,
      {
        ..honest_ec,
        native_goal_syntax: weak_ec_syn,
        translation_check: Some(ec_forged),
      },
    ).verdict ==
    Failed,
  )

  // Retain WhyML rejection control
  assert_true(
    q07_parse_contract_row_ir_json("theory Bad\n  use int.Int\nend")
    is Err(WhymlContractRowForbidden(_)),
  )
}

///|
test "W3-07 r3 (mars): rejects conflicting source annotations on manifest-bound Jasmin FFI fields and accepts matching annotations" {
  let reg = q07_default_release_language_adapter_registry(
    ffi_contracts_json=q07_mars_test_ffi_json(),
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
    match reg.parse_contract_rows("jasmin", path, src, q07_mars_test_tree()) {
      Ok(_) => fail("expected conflict error containing: " + expected_sub)
      Err(e) => assert_true(e.to_string().contains(expected_sub))
    }
  }
  // Matching @foreign-contract fc.sfj_k1_fp_mul passes cleanly!
  let matching_jazz =
    #|// @foreign-contract fc.sfj_k1_fp_mul
    #|export fn sfj_k1_fp_mul(reg u64 rp, reg u64 ap, reg u64 bp) { }
  let ok_rows = reg
    .parse_contract_rows("jasmin", path, matching_jazz, q07_mars_test_tree())
    .unwrap()
  assert_eq(ok_rows.length(), 1)
  assert_eq(ok_rows[0].foreign_contract_ref, "fc.sfj_k1_fp_mul")
}
