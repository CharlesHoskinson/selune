///|
/// Whitebox tests for `B5` (declaration-aware & receipt-bound `code_pin`) and `C7`
/// (evidence lattice enforcement: lane enum, evidence-kind compatibility, unwaived
/// implementation MUST rows, `x-*.sha256` freshness, `L0`-`L3` closure tags,
/// `witness`/`drop` control ID resolution, and `GIVEN A4`/`GIVEN A5`).

///|
fn ag_has_code(diags : Array[@syntax.Diagnostic], code : String) -> Bool {
  for d in diags {
    if d.code == code {
      return true
    }
  }
  false
}

///|
fn ag_has_msg_substr(diags : Array[@syntax.Diagnostic], sub : String) -> Bool {
  for d in diags {
    if d.message.contains(sub) {
      return true
    }
  }
  false
}

///|
test "B5: declaration-aware code_pin rejects comments/strings and ambiguous bare methods" {
  let mbt_src =
    #|// CIP-49 verification profile comment
    #|let _doc = "CIP-49 fn fake_in_string() struct FakeStruct"
    #|
    #|pub struct FpSecp256k1 { val : Int }
    #|pub struct FnSecp256k1 { val : Int }
    #|
    #|pub fn FpSecp256k1::inv_ct(self : FpSecp256k1) -> FpSecp256k1 { self }
    #|pub fn FnSecp256k1::inv_ct(self : FnSecp256k1) -> FnSecp256k1 { self }
    #|pub fn unique_kernel(x : Int) -> Int { x + 1 }
    #|pub fn FpSecp256k1::only_fp(self : FpSecp256k1) -> Int { self.val }
  // 1. Comment/prose-only symbol "CIP-49" MUST NOT match
  assert_eq(verify_source_symbol_in_file("verify.mbt", mbt_src, "CIP-49"), NotFound)
  assert_false(source_contains_symbol(mbt_src, "CIP-49"))
  // 2. Declaration inside string literal MUST NOT match
  assert_eq(verify_source_symbol_in_file("verify.mbt", mbt_src, "fake_in_string"), NotFound)
  assert_eq(verify_source_symbol_in_file("verify.mbt", mbt_src, "FakeStruct"), NotFound)
  // 3. Ambiguous bare method `inv_ct` MUST be rejected as Ambiguous
  match verify_source_symbol_in_file("secp256k1.mbt", mbt_src, "inv_ct") {
    Ambiguous(cands) => {
      assert_eq(cands.length(), 2)
      assert_true(cands.contains("FpSecp256k1::inv_ct"))
      assert_true(cands.contains("FnSecp256k1::inv_ct"))
    }
    other => fail("expected Ambiguous for bare inv_ct, got: " + @debug.to_string(other))
  }
  assert_false(source_contains_symbol(mbt_src, "inv_ct"))
  // 4. Qualified `Type::method` disambiguates cleanly
  assert_eq(
    verify_source_symbol_in_file("secp256k1.mbt", mbt_src, "FpSecp256k1::inv_ct"),
    Matched("FpSecp256k1::inv_ct"),
  )
  // 5. Unique bare function, struct, and unique method match cleanly
  assert_eq(
    verify_source_symbol_in_file("secp256k1.mbt", mbt_src, "unique_kernel"),
    Matched("unique_kernel"),
  )
  assert_eq(
    verify_source_symbol_in_file("secp256k1.mbt", mbt_src, "FpSecp256k1"),
    Matched("FpSecp256k1"),
  )
  assert_eq(
    verify_source_symbol_in_file("secp256k1.mbt", mbt_src, "only_fp"),
    Matched("FpSecp256k1::only_fp"),
  )

  // 6. C, Lean, and JS declarations match real declarations and ignore comments
  let c_src =
    #|/* uint32_t fake_c_comment(void); */
    #|static uint32_t real_c_fn(uint64_t x) { return (uint32_t)x; }
  assert_eq(verify_source_symbol_in_file("mbcrypto.c", c_src, "fake_c_comment"), NotFound)
  assert_eq(verify_source_symbol_in_file("mbcrypto.c", c_src, "real_c_fn"), Matched("real_c_fn"))

  let lean_src =
    #|-- theorem comment_thm : True := trivial
    #|namespace Escrow
    #|theorem fundedWitness : True := trivial
    #|end Escrow
  assert_eq(verify_source_symbol_in_file("Escrow.lean", lean_src, "comment_thm"), NotFound)
  assert_true(lean_file_declares_symbol(lean_src, "Escrow.fundedWitness"))
  assert_false(lean_file_declares_symbol(lean_src, "SF-NOPE"))

  let js_src =
    #|// function commentJs() {}
    #|export const templateBlob = `function hiddenInTemplate() {}`;
    #|export function realJsExport() { return 1; }
  assert_eq(verify_source_symbol_in_file("app.js", js_src, "commentJs"), NotFound)
  assert_eq(verify_source_symbol_in_file("app.js", js_src, "hiddenInTemplate"), NotFound)
  assert_eq(verify_source_symbol_in_file("app.js", js_src, "realJsExport"), Matched("realJsExport"))
}

///|
test "B5: checker rejects comment symbol, ambiguous inv_ct, and stale receipt re-pin" {
  let sha_src = "1111111111111111111111111111111111111111111111111111111111111111"
  let sha_old = "2222222222222222222222222222222222222222222222222222222222222222"
  let sha_rec = "3333333333333333333333333333333333333333333333333333333333333333"
  let src_txt =
    #|// CIP-49 comment
    #|pub fn FpSecp256k1::inv_ct(x : Int) -> Int { x }
    #|pub fn FnSecp256k1::inv_ct(x : Int) -> Int { x }

  // 1. Prose symbol "CIP-49" -> MARS-E056
  let m_cip =
    $|mars 1.0
    $|module B5Test version 1.0.0
    $|requirement R1:
    $|  status open
    $|  scope implementation
    $|  priority MUST
    $|  code_pin "libs/secp256k1.mbt" sha256 "\{sha_src}" symbol "CIP-49"
    $|  intent "checks CIP-49"
    $|end
  let doc1 = @syntax.parse_mars("b5.mars", m_cip)
  let ctx1 : CheckContext = {
    ..CheckContext::empty(),
    check_fresh: true,
    file_digests: [{ path: "libs/secp256k1.mbt", actual_sha256: sha_src, exists: true }],
    code_pin_files: [{ path: "libs/secp256k1.mbt", exists: true, content: src_txt }],
  }
  let r1 = check_document(doc1, ctx1)
  assert_false(r1.ok)
  assert_true(ag_has_code(r1.diagnostics, "MARS-E056"))

  // 2. Ambiguous bare "inv_ct" -> MARS-E056 mentioning Type::method ambiguity
  let m_ambig =
    $|mars 1.0
    $|module B5Test version 1.0.0
    $|requirement R1:
    $|  status open
    $|  scope implementation
    $|  priority MUST
    $|  code_pin "libs/secp256k1.mbt" sha256 "\{sha_src}" symbol "inv_ct"
    $|  intent "ct inv"
    $|end
  let doc2 = @syntax.parse_mars("b5.mars", m_ambig)
  let r2 = check_document(doc2, ctx1)
  assert_false(r2.ok)
  assert_true(ag_has_code(r2.diagnostics, "MARS-E056"))
  assert_true(ag_has_msg_substr(r2.diagnostics, "ambiguous"))

  // 3. Hash-only re-pin without regenerating receipt -> MARS-E052
  let m_repin =
    $|mars 1.0
    $|module B5Test version 1.0.0
    $|requirement R1:
    $|  status open
    $|  scope implementation
    $|  priority MUST
    $|  code_pin "libs/secp256k1.mbt" sha256 "\{sha_src}" symbol "FpSecp256k1::inv_ct"
    $|  x-evidence.lane "oracle-replay"
    $|  intent "ct inv"
    $|end
    $|evidence EvTest:
    $|  kind conformance
    $|  label derived
    $|  file "receipts/test.json" sha256 "\{sha_rec}"
    $|  backs R1
    $|end
  let doc3 = @syntax.parse_mars("b5.mars", m_repin)
  let ctx3_stale : CheckContext = {
    ..ctx1,
    file_digests: [
      { path: "libs/secp256k1.mbt", actual_sha256: sha_src, exists: true },
      { path: "receipts/test.json", actual_sha256: sha_rec, exists: true },
    ],
    receipt_infos: [
      {
        path: "receipts/test.json",
        exists: true,
        source_digest: "",
        computed_source_digest: "",
        canonical_source_files: [],
        candidate_digest: "",
        computed_candidate_digest: "",
        candidate_files: [],
        production_sources: [("libs/secp256k1.mbt", sha_old)],
        positive_ids: [],
        negative_ids: [],
        consumer_row: "",
        uses_any_bindings: [],
        uses_any_bindings_errors: [],
        q02_receipt: None,
      },
    ],
  }
  let r3_stale = check_document(doc3, ctx3_stale)
  assert_false(r3_stale.ok)
  assert_true(ag_has_code(r3_stale.diagnostics, "MARS-E052"))
  assert_true(ag_has_msg_substr(r3_stale.diagnostics, "hash-only re-pinning"))

  // Matching receipt production_sources passes cleanly
  let ctx3_ok : CheckContext = {
    ..ctx3_stale,
    receipt_infos: [
      {
        ..ctx3_stale.receipt_infos[0],
        production_sources: [("libs/secp256k1.mbt", sha_src)],
      },
    ],
  }
  let r3_ok = check_document(doc3, ctx3_ok)
  if !r3_ok.ok {
    fail("r3_ok failed: " + @debug.to_string(r3_ok.diagnostics))
  }
}

///|
test "C7: all 6 ledger mutations and bogus witness/drop IDs fail closed; clean lattice computes L0-L3" {
  let sha_in = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let sha_rec = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  let sha_bad = "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
  let sha_src = "dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd"

  let clean_src =
    $|mars 1.0
    $|module LatticeTest version 1.0.0
    $|trust NonUpgradableAssumptions:
    $|  admits A4_HardwareMicroarch, A5_SingleFaultSelfVerify
    $|end
    $|assumption A4_HardwareMicroarch "CT boundary":
    $|  x-evidence.lane "NonUpgradableEvidence"
    $|  x-evidence.upgradable "false"
    $|  x-ecdsa.assumption "A4"
    $|  cites "ThreatModel" version "1.0" theorem "A4" proposition `True`
    $|  instantiation InstA4
    $|end
    $|assumption A5_SingleFaultSelfVerify "Self-verify boundary":
    $|  x-evidence.lane "NonUpgradableEvidence"
    $|  x-evidence.upgradable "false"
    $|  x-ecdsa.assumption "A5"
    $|  cites "ThreatModel" version "1.0" theorem "A5" proposition `True`
    $|  instantiation InstA5
    $|end
    $|requirement InstA4:
    $|  trust NonUpgradableAssumptions
    $|  GIVEN A4_HardwareMicroarch
    $|  status open
    $|  scope model
    $|  priority MUST
    $|  owner "assurance"
    $|  role gap
    $|  x-evidence.lane "NonUpgradableEvidence"
    $|  intent "A4 boundary"
    $|end
    $|requirement InstA5:
    $|  trust NonUpgradableAssumptions
    $|  GIVEN A5_SingleFaultSelfVerify
    $|  status open
    $|  scope model
    $|  priority MUST
    $|  owner "assurance"
    $|  role gap
    $|  x-evidence.lane "NonUpgradableEvidence"
    $|  intent "A5 boundary"
    $|end
    $|requirement RowOracle:
    $|  status open
    $|  scope implementation
    $|  priority MUST
    $|  owner "assurance"
    $|  role gap
    $|  x-evidence.lane "oracle-replay"
    $|  intent "oracle replay"
    $|end
    $|requirement RowLean:
    $|  status signature
    $|  scope model
    $|  priority MUST
    $|  x-evidence.lane "lean4"
    $|  subject x : `Nat`
    $|  THE `p` SHALL PROVE `x + 1 > x`
    $|  conclusion `x + 1 > x`
    $|end
    $|requirement RowCt:
    $|  trust NonUpgradableAssumptions
    $|  GIVEN A4_HardwareMicroarch
    $|  status open
    $|  scope implementation
    $|  priority MUST
    $|  owner "assurance"
    $|  role gap
    $|  x-evidence.lane "ct-receipt"
    $|  intent "constant-time"
    $|end
    $|requirement RowSelfVerify:
    $|  trust NonUpgradableAssumptions
    $|  GIVEN A5_SingleFaultSelfVerify
    $|  status open
    $|  scope implementation
    $|  priority MUST
    $|  owner "assurance"
    $|  role gap
    $|  x-evidence.lane "oracle-replay"
    $|  intent "self-verify fault catch"
    $|end
    $|requirement RowBv:
    $|  status stubbed
    $|  scope implementation
    $|  priority MUST
    $|  code_pin "fe9.mbt" sha256 "\{sha_src}" symbol "fe9_mul"
    $|  x-evidence.lane "lean_bv_decide"
    $|  subject a : `BitVec 64`
    $|  WHERE ha : `a < (1#64 <<< 29)`
    $|  THE `fe9_mul` SHALL PROVE `(a * a) < (1#64 <<< 58)`
    $|  proof lean_bv_decide `SF-BV-FE9-LIMB29-BOUND` receipt "receipts/impl.json" sha256 "\{sha_rec}"
    $|  witness `SF-BV-FE9-LIMB29-BOUND`
    $|  drop ha `SF-BV-NEG-FE9-LIMB31-OVERFLOW`
    $|end
    $|evidence EvOracle:
    $|  kind conformance
    $|  label derived
    $|  trace "corpus.json"
    $|  x-input.sha256 "\{sha_in}"
    $|  x-receipt.default-receipt "receipts/impl.json"
    $|  x-receipt.default-receipt-sha256 "\{sha_rec}"
    $|  backs RowOracle, RowSelfVerify
    $|end
    $|evidence EvLean:
    $|  kind x-ecdsa.lean4
    $|  label derived
    $|  backs RowLean
    $|end
    $|evidence EvCt:
    $|  kind x-ecdsa.ct-receipt
    $|  label derived
    $|  backs RowCt
    $|end

  let crypto_test_pack_json =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "test-crypto-c7",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "evidence_kinds": [
    #|    {"name": "x-ecdsa.lean4", "backend": "lean_bv_decide", "level": "L2", "compatible_lanes": ["lean4", "lean_bv_decide"]},
    #|    {"name": "x-ecdsa.ct-receipt", "backend": "dudect", "level": "L0", "compatible_lanes": ["ct-receipt", "dudect"]}
    #|  ],
    #|  "ext_fields": [
    #|    {"name": "x-ecdsa.assumption", "type": "enum(A1|A2|A3|A4|A5)", "checking_effect": "trust-assumption-binding", "allowed_blocks": ["assumption"]}
    #|  ],
    #|  "trust_assumption_rules": [
    #|    {
    #|      "rule_id": "CRYPTO-A4-CT",
    #|      "assumption_tag": "A4",
    #|      "ext_field": "x-ecdsa.assumption",
    #|      "ext_value": "A4",
    #|      "id_prefixes": ["A4"],
    #|      "id_substrings": ["HardwareMicroarch"],
    #|      "target_lanes": ["ct-receipt", "dudect"],
    #|      "diagnostic_code": "MARS-E065",
    #|      "message": "constant-time row is missing required GIVEN dependency on A4 hardware microarchitectural assumption",
    #|      "hint": "add trust NonUpgradableAssumptions and GIVEN A4_HardwareMicroarch"
    #|    },
    #|    {
    #|      "rule_id": "CRYPTO-A5-SELFVERIFY",
    #|      "assumption_tag": "A5",
    #|      "ext_field": "x-ecdsa.assumption",
    #|      "ext_value": "A5",
    #|      "id_prefixes": ["A5"],
    #|      "id_substrings": ["SingleFaultSelfVerify"],
    #|      "target_id_substrings": ["SelfVerify", "FaultInjection"],
    #|      "diagnostic_code": "MARS-E065",
    #|      "message": "self-verify / fault-injection row is missing required GIVEN dependency on A5 single-fault assumption",
    #|      "hint": "add trust NonUpgradableAssumptions and GIVEN A5_SingleFaultSelfVerify"
    #|    }
    #|  ]
    #|}
  let crypto_pack = match parse_and_validate_domain_pack_json(crypto_test_pack_json) {
    Ok(pk) => pk
    Err(e) => fail("crypto_test_pack_json failed: " + e)
  }

  let base_ctx : CheckContext = {
    ..CheckContext::empty(),
    check_fresh: true,
    loaded_packs: [crypto_pack],
    file_digests: [
      { path: "corpus.json", actual_sha256: sha_in, exists: true },
      { path: "receipts/impl.json", actual_sha256: sha_rec, exists: true },
      { path: "fe9.mbt", actual_sha256: sha_src, exists: true },
    ],
    code_pin_files: [
      { path: "fe9.mbt", exists: true, content: "pub fn fe9_mul(a : Int) -> Int { a }\n" },
    ],
    receipt_infos: [
      {
        path: "receipts/impl.json",
        exists: true,
        source_digest: "",
        computed_source_digest: "",
        canonical_source_files: [],
        candidate_digest: "",
        computed_candidate_digest: "",
        candidate_files: [],
        production_sources: [],
        positive_ids: [("SF-BV-FE9-LIMB29-BOUND", "proved")],
        negative_ids: [("SF-BV-NEG-FE9-LIMB31-OVERFLOW", "refuted")],
        consumer_row: "",
        uses_any_bindings: [],
        uses_any_bindings_errors: [],
        q02_receipt: None,
      },
    ],
  }

  // Clean ledger MUST pass and enforce Q02 non-upgradable lattice (all unclosed rows stay L0)
  let clean_res = check_document(@syntax.parse_mars("clean.mars", clean_src), base_ctx)
  if !clean_res.ok {
    fail("clean_res failed: " + @debug.to_string(clean_res.diagnostics))
  }
  let lvl_by_id : Map[String, String] = Map([])
  for r in clean_res.rows {
    lvl_by_id[r.id] = r.evidence_level
  }
  assert_eq(lvl_by_id.get("InstA4"), Some("L0"))
  assert_eq(lvl_by_id.get("RowOracle"), Some("L0"))
  assert_eq(lvl_by_id.get("RowCt"), Some("L0"))
  assert_eq(lvl_by_id.get("RowLean"), Some("L0"))
  assert_eq(lvl_by_id.get("RowBv"), Some("L0"))

  // Audited RowBv (`lean_bv_decide`) caps at L2 under Q02-31/Q02-53 (NEVER L3!)
  let aud_res = check_document(
    @syntax.parse_mars("clean.mars", clean_src),
    { ..base_ctx, audited_rows: ["RowBv"] },
  )
  assert_true(aud_res.ok)
  let mut bv_lvl = ""
  for r in aud_res.rows {
    if r.id == "RowBv" {
      bv_lvl = r.evidence_level
    }
  }
  assert_eq(bv_lvl, "L2")

  // Mutation 1: Delete EvOracle -> RowOracle & RowSelfVerify have no backing evidence (MARS-E063)
  let mut1_src = clean_src.replace(
    old="backs RowOracle, RowSelfVerify",
    new="backs RowSelfVerify",
  )
  let r_m1 = check_document(@syntax.parse_mars("m1.mars", mut1_src), base_ctx)
  assert_false(r_m1.ok)
  assert_true(ag_has_code(r_m1.diagnostics, "MARS-E063"))

  // Mutation 2: Add Lean-lane row RowLean to conformance evidence backs -> MARS-E062
  let mut2_src = clean_src.replace(
    old="backs RowOracle, RowSelfVerify",
    new="backs RowOracle, RowSelfVerify, RowLean",
  )
  let r_m2 = check_document(@syntax.parse_mars("m2.mars", mut2_src), base_ctx)
  assert_false(r_m2.ok)
  assert_true(ag_has_code(r_m2.diagnostics, "MARS-E062"))

  // Mutation 3: Add CT row RowCt to model-check evidence -> MARS-E062
  let mut3_src = clean_src +
    "\nevidence EvQ:\n  kind model-check\n  label derived\n  backs RowCt\nend\n"
  let r_m3 = check_document(@syntax.parse_mars("m3.mars", mut3_src), base_ctx)
  assert_false(r_m3.ok)
  assert_true(ag_has_code(r_m3.diagnostics, "MARS-E062"))

  // Mutation 4a: Change RowOracle lane from oracle-replay to lean4 (mismatch with conformance) -> MARS-E062
  let mut4a_src = clean_src.replace(
    old="requirement RowOracle:\n  status open\n  scope implementation\n  priority MUST\n  owner \"assurance\"\n  role gap\n  x-evidence.lane \"oracle-replay\"",
    new="requirement RowOracle:\n  status open\n  scope implementation\n  priority MUST\n  owner \"assurance\"\n  role gap\n  x-evidence.lane \"lean4\"",
  )
  let r_m4a = check_document(@syntax.parse_mars("m4a.mars", mut4a_src), base_ctx)
  assert_false(r_m4a.ok)
  assert_true(ag_has_code(r_m4a.diagnostics, "MARS-E062"))

  // Mutation 4b: Undeclared lane enum value -> MARS-E061
  let mut4b_src = clean_src.replace(
    old="x-evidence.lane \"oracle-replay\"",
    new="x-evidence.lane \"handwave-prose\"",
  )
  let r_m4b = check_document(@syntax.parse_mars("m4b.mars", mut4b_src), base_ctx)
  assert_false(r_m4b.ok)
  assert_true(ag_has_code(r_m4b.diagnostics, "MARS-E061"))

  // Mutation 5a: Strip GIVEN A4_HardwareMicroarch from CT row -> MARS-E065
  let mut5a_src = clean_src.replace(
    old="requirement RowCt:\n  trust NonUpgradableAssumptions\n  GIVEN A4_HardwareMicroarch",
    new="requirement RowCt:",
  )
  let r_m5a = check_document(@syntax.parse_mars("m5a.mars", mut5a_src), base_ctx)
  assert_false(r_m5a.ok)
  assert_true(ag_has_code(r_m5a.diagnostics, "MARS-E065"))

  // Mutation 5b: Strip GIVEN A5_SingleFaultSelfVerify from SelfVerify row -> MARS-E065
  let mut5b_src = clean_src.replace(
    old="requirement RowSelfVerify:\n  trust NonUpgradableAssumptions\n  GIVEN A5_SingleFaultSelfVerify",
    new="requirement RowSelfVerify:",
  )
  let r_m5b = check_document(@syntax.parse_mars("m5b.mars", mut5b_src), base_ctx)
  assert_false(r_m5b.ok)
  assert_true(ag_has_code(r_m5b.diagnostics, "MARS-E065"))

  // Mutation 6a: Corrupt x-input.sha256 -> MARS-E052
  let mut6a_src = clean_src.replace(
    old="x-input.sha256 \"" + sha_in + "\"",
    new="x-input.sha256 \"" + sha_bad + "\"",
  )
  let r_m6a = check_document(@syntax.parse_mars("m6a.mars", mut6a_src), base_ctx)
  assert_false(r_m6a.ok)
  assert_true(ag_has_code(r_m6a.diagnostics, "MARS-E052"))

  // Mutation 6b: Corrupt x-receipt.default-receipt-sha256 -> MARS-E052
  let mut6b_src = clean_src.replace(
    old="x-receipt.default-receipt-sha256 \"" + sha_rec + "\"",
    new="x-receipt.default-receipt-sha256 \"" + sha_bad + "\"",
  )
  let r_m6b = check_document(@syntax.parse_mars("m6b.mars", mut6b_src), base_ctx)
  assert_false(r_m6b.ok)
  assert_true(ag_has_code(r_m6b.diagnostics, "MARS-E052"))

  // Bogus witness ID `SF-NOPE` -> MARS-E064
  let mut_w_src = clean_src.replace(
    old="witness `SF-BV-FE9-LIMB29-BOUND`",
    new="witness `SF-NOPE`",
  )
  let r_mw = check_document(@syntax.parse_mars("mw.mars", mut_w_src), base_ctx)
  assert_false(r_mw.ok)
  assert_true(ag_has_code(r_mw.diagnostics, "MARS-E064"))

  // Bogus drop ID `SF-BV-NO-SUCH-CONTROL` -> MARS-E064
  let mut_d_src = clean_src.replace(
    old="drop ha `SF-BV-NEG-FE9-LIMB31-OVERFLOW`",
    new="drop ha `SF-BV-NO-SUCH-CONTROL`",
  )
  let r_md = check_document(@syntax.parse_mars("md.mars", mut_d_src), base_ctx)
  assert_false(r_md.ok)
  assert_true(ag_has_code(r_md.diagnostics, "MARS-E064"))
}

///|
test "Bridge 1: Rust code_pin declaration extractor positive and negative controls" {
  let rs_src =
    #|// fn fake_line_comment() {}
    #|/* outer /* nested fn fake_nested_comment() {} */ still comment struct FakeNested; */
    #|pub const DOC_STR: &str = "pub fn fake_in_string() {} struct FakeStr;";
    #|pub const RAW_STR: &str = r#"pub fn fake_in_raw() { let x = "nested"; } enum FakeRaw { A }"#;
    #|pub const BYTE_RAW: &[u8] = br##"fn fake_in_braw() {} "# still inside"##;
    #|pub static GLOBAL_TAG: u64 = 7;
    #|pub static mut MUT_COUNTER: u64 = 0;
    #|pub type LimbWord = u64;
    #|pub mod inner_mod {
    #|    pub fn mod_helper() -> u64 { 1 }
    #|}
    #|
    #|pub trait RingOp {
    #|    fn baz(&self) -> u64;
    #|}
    #|
    #|#[derive(Clone, Copy)]
    #|pub struct Foo {
    #|    pub val: u64,
    #|}
    #|
    #|pub struct Bar<F>(pub F);
    #|pub enum ProofMode { Fast, Strict }
    #|
    #|pub(crate) const fn ct_mask_u64(x: u64) -> u64 {
    #|    let brace_ch = '{';
    #|    let _ = brace_ch;
    #|    fn local_hidden_helper() -> u64 { 0 }
    #|    x ^ local_hidden_helper()
    #|}
    #|
    #|pub(super) async unsafe fn async_kernel<'a>(x: &'a u64) -> u64 {
    #|    *x
    #|}
    #|
    #|#[no_mangle]
    #|pub(in crate::crypto) default unsafe extern "C" fn ffi_export_ct(a: u64) -> u64 {
    #|    a
    #|}
    #|
    #|impl Foo {
    #|    pub fn bar(&self) -> u64 { self.val }
    #|    pub const fn shared_step(&self) -> u64 { self.val }
    #|}
    #|
    #|impl<F: Copy + Fn(u64) -> u64>
    #|    RingOp for crate::field::Bar<F>
    #|where
    #|    F: Sized,
    #|{
    #|    fn baz(&self) -> u64 { 42 }
    #|}
    #|
    #|impl<'a, F> Bar<F> {
    #|    pub fn shared_step(&'a self) -> u64 { 99 }
    #|}

  // Positive: qualifiers, visibility prefixes, types, const/static/type/mod
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "ct_mask_u64"), Matched("ct_mask_u64"))
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "async_kernel"), Matched("async_kernel"))
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "ffi_export_ct"), Matched("ffi_export_ct"))
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "Foo"), Matched("Foo"))
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "Bar"), Matched("Bar"))
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "ProofMode"), Matched("ProofMode"))
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "RingOp"), Matched("RingOp"))
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "LimbWord"), Matched("LimbWord"))
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "DOC_STR"), Matched("DOC_STR"))
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "GLOBAL_TAG"), Matched("GLOBAL_TAG"))
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "MUT_COUNTER"), Matched("MUT_COUNTER"))
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "inner_mod"), Matched("inner_mod"))
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "inner_mod::mod_helper"), Matched("inner_mod::mod_helper"))

  // Positive: impl Foo { pub fn bar } and impl<F> Trait for Bar<F> { fn baz }
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "Foo::bar"), Matched("Foo::bar"))
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "bar"), Matched("Foo::bar"))
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "Bar::baz"), Matched("Bar::baz"))
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "baz"), Matched("Bar::baz"))
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "Foo::shared_step"), Matched("Foo::shared_step"))
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "Bar::shared_step"), Matched("Bar::shared_step"))

  // Negative: symbols only inside comments, nested block comments, strings, raw strings, or local fn bodies
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "fake_line_comment"), NotFound)
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "fake_nested_comment"), NotFound)
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "FakeNested"), NotFound)
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "fake_in_string"), NotFound)
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "FakeStr"), NotFound)
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "fake_in_raw"), NotFound)
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "FakeRaw"), NotFound)
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "fake_in_braw"), NotFound)
  assert_eq(verify_source_symbol_in_file("src/field.rs", rs_src, "local_hidden_helper"), NotFound)

  // Negative: ambiguous bare method across two impl blocks -> Ambiguous
  match verify_source_symbol_in_file("src/field.rs", rs_src, "shared_step") {
    Ambiguous(cands) => {
      assert_eq(cands.length(), 2)
      assert_true(cands.contains("Foo::shared_step"))
      assert_true(cands.contains("Bar::shared_step"))
    }
    other => fail("expected Ambiguous for Rust bare shared_step, got: " + @debug.to_string(other))
  }
}

///|
test "Bridge 1: MARS checker enforces Rust code_pin MARS-E056 for comments and ambiguous methods" {
  let sha_rs = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let rs_src =
    #|// fn ghost_symbol() {}
    #|pub const MSG: &str = "fn string_ghost() {}";
    #|pub struct ImplA;
    #|pub struct ImplB;
    #|impl ImplA { pub fn eval(&self) -> u64 { 1 } }
    #|impl ImplB { pub fn eval(&self) -> u64 { 2 } }
  let base_ctx : CheckContext = {
    ..CheckContext::empty(),
    check_fresh: true,
    file_digests: [{ path: "crates/zk/src/eval.rs", actual_sha256: sha_rs, exists: true }],
    code_pin_files: [{ path: "crates/zk/src/eval.rs", exists: true, content: rs_src }],
  }

  // 1. Comment-only symbol -> MARS-E056
  let m_comment =
    $|mars 1.0
    $|module RustBridgeTest version 1.0.0
    $|requirement R1:
    $|  status open
    $|  scope implementation
    $|  priority MUST
    $|  code_pin "crates/zk/src/eval.rs" sha256 "\{sha_rs}" symbol "ghost_symbol"
    $|  intent "reject comment symbol"
    $|end
  let r_comment = check_document(@syntax.parse_mars("rs_c.mars", m_comment), base_ctx)
  assert_false(r_comment.ok)
  assert_true(ag_has_code(r_comment.diagnostics, "MARS-E056"))

  // 2. Ambiguous bare method `eval` across ImplA and ImplB -> MARS-E056
  let m_ambig =
    $|mars 1.0
    $|module RustBridgeTest version 1.0.0
    $|requirement R1:
    $|  status open
    $|  scope implementation
    $|  priority MUST
    $|  code_pin "crates/zk/src/eval.rs" sha256 "\{sha_rs}" symbol "eval"
    $|  intent "reject ambiguous Rust method"
    $|end
  let r_ambig = check_document(@syntax.parse_mars("rs_a.mars", m_ambig), base_ctx)
  assert_false(r_ambig.ok)
  assert_true(ag_has_code(r_ambig.diagnostics, "MARS-E056"))
  assert_true(ag_has_msg_substr(r_ambig.diagnostics, "ambiguous"))

  // 3. Qualified `ImplA::eval` -> passes MARS-E056
  let m_ok =
    $|mars 1.0
    $|module RustBridgeTest version 1.0.0
    $|requirement R1:
    $|  status open
    $|  scope implementation
    $|  priority MUST
    $|  code_pin "crates/zk/src/eval.rs" sha256 "\{sha_rs}" symbol "ImplA::eval"
    $|  intent "qualified Rust impl method"
    $|end
  let r_ok = check_document(@syntax.parse_mars("rs_ok.mars", m_ok), base_ctx)
  assert_false(ag_has_code(r_ok.diagnostics, "MARS-E056"))
}

///|
test "Rust declaration checks for non-ident impl ambiguity, auto C block comment, lexical edge cases" {
  // 1. `impl Enc for [u8; 32] { fn encode }` + top-level `fn encode` -> Ambiguous (MARS-E056)
  let rs_anon_impl =
    #|pub trait Enc { fn encode(&self) -> u64; }
    #|pub fn encode(x: u64) -> u64 { x }
    #|impl Enc for [u8; 32] {
    #|    fn encode(&self) -> u64 { 1 }
    #|}
    #|impl Enc for (u8, u8) {
    #|    fn encode(&self) -> u64 { 2 }
    #|}
    #|impl<T> Enc for <T as Iterator>::Item {
    #|    fn encode(&self) -> u64 { 3 }
    #|}
  match verify_source_symbol_in_file("src/enc.rs", rs_anon_impl, "encode") {
    Ambiguous(cands) => {
      assert_true(cands.length() >= 4)
      assert_true(cands.contains("encode"))
      assert_true(cands.contains("<impl>::encode"))
      assert_true(cands.contains("<impl#2>::encode"))
      assert_true(cands.contains("<impl#3>::encode"))
    }
    other => fail("expected Ambiguous for non-ident impl encode, got: " + @debug.to_string(other))
  }
  // Also enforce MARS-E056 through full checker on `[u8; 32]` impl + top-level `fn encode`
  let sha_enc = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  let m_enc =
    $|mars 1.0
    $|module EncAmbig version 1.0.0
    $|requirement R1:
    $|  status open
    $|  scope implementation
    $|  priority MUST
    $|  code_pin "src/enc.rs" sha256 "\{sha_enc}" symbol "encode"
    $|  intent "reject ambiguous encode with non-ident impl"
    $|end
  let enc_ctx : CheckContext = {
    ..CheckContext::empty(),
    check_fresh: true,
    file_digests: [{ path: "src/enc.rs", actual_sha256: sha_enc, exists: true }],
    code_pin_files: [{ path: "src/enc.rs", exists: true, content: rs_anon_impl }],
  }
  let r_enc = check_document(@syntax.parse_mars("enc.mars", m_enc), enc_ctx)
  assert_false(r_enc.ok)
  assert_true(ag_has_code(r_enc.diagnostics, "MARS-E056"))
  assert_true(ag_has_msg_substr(r_enc.diagnostics, "ambiguous"))

  // 2. `"auto"` mode preserves base non-nested C `/* /* */` comment behavior
  let c_auto = "/* a /* b */ int real_c_fn(void) { return 0; }"
  assert_eq(verify_source_symbol(c_auto, "real_c_fn"), Matched("real_c_fn"))
  // While `.rs` mode strictly nests `/* a /* b */ fn still_commented() {} */`
  let rs_nested = "/* a /* b */ pub fn still_commented() {} */ pub fn after_nested() {}"
  assert_eq(verify_source_symbol_in_file("nest.rs", rs_nested, "still_commented"), NotFound)
  assert_eq(verify_source_symbol_in_file("nest.rs", rs_nested, "after_nested"), Matched("after_nested"))

  // 3. unterminated raw string consumes remainder (fail-closed NotFound)
  let rs_unterm =
    #|pub fn before_unterm() -> u64 { 1 }
    #|pub const BROKEN: &str = r#"
    #|pub fn after_unterm() -> u64 { 2 }
  assert_eq(verify_source_symbol_in_file("unterm.rs", rs_unterm, "before_unterm"), Matched("before_unterm"))
  assert_eq(verify_source_symbol_in_file("unterm.rs", rs_unterm, "after_unterm"), NotFound)

  // 4. escaped byte quote `b'\''`, raw identifier `r#match`, macro body, and trait default body
  let rs_edge =
    #|pub const BYTE_Q: u8 = b'\'';
    #|pub const BYTE_OPEN: u8 = b'{';
    #|pub fn after_byte_quote() -> u64 { 1 }
    #|pub fn r#match(x: u64) -> u64 { x }
    #|macro_rules! gen_stub {
    #|    () => {
    #|        pub fn inside_macro_body() -> u64 { 0 }
    #|    };
    #|}
    #|pub trait WithDefault {
    #|    fn trait_default_method(&self) -> u64 {
    #|        fn inner_trait_helper() -> u64 { 0 }
    #|        inner_trait_helper()
    #|    }
    #|}
    #|pub fn after_macro_and_trait() -> u64 { 2 }
  assert_eq(verify_source_symbol_in_file("edge.rs", rs_edge, "BYTE_Q"), Matched("BYTE_Q"))
  assert_eq(verify_source_symbol_in_file("edge.rs", rs_edge, "after_byte_quote"), Matched("after_byte_quote"))
  assert_eq(verify_source_symbol_in_file("edge.rs", rs_edge, "r#match"), Matched("r#match"))
  assert_eq(verify_source_symbol_in_file("edge.rs", rs_edge, "gen_stub"), Matched("gen_stub"))
  let dup = "impl Display for X { fn fmt(&self) {} } impl Debug for X { fn fmt(&self) {} }"
  assert_true(verify_source_symbol_in_file("edge.rs", dup, "X::fmt") is Ambiguous(_))
  assert_true(verify_source_symbol_in_file("edge.rs", dup, "fmt") is Ambiguous(_))
  assert_eq(verify_source_symbol_in_file("edge.rs", rs_edge, "inside_macro_body"), NotFound)
  assert_eq(verify_source_symbol_in_file("edge.rs", rs_edge, "WithDefault"), Matched("WithDefault"))
  assert_eq(verify_source_symbol_in_file("edge.rs", rs_edge, "trait_default_method"), NotFound)
  assert_eq(verify_source_symbol_in_file("edge.rs", rs_edge, "inner_trait_helper"), NotFound)
  assert_eq(verify_source_symbol_in_file("edge.rs", rs_edge, "after_macro_and_trait"), Matched("after_macro_and_trait"))
}
