///|
test "impl proof lanes: all 6 lanes parse, validate with fresh pins, and respect audit-gated closure" {
  let sha1 = "1111111111111111111111111111111111111111111111111111111111111111"
  let sha2 = "2222222222222222222222222222222222222222222222222222222222222222"
  let sha3 = "3333333333333333333333333333333333333333333333333333333333333333"
  let sha4 = "4444444444444444444444444444444444444444444444444444444444444444"
  let sha5 = "5555555555555555555555555555555555555555555555555555555555555555"
  let sha6 = "6666666666666666666666666666666666666666666666666666666666666666"

  for lane in [
    "lean_bv_decide",
    "llvm_ct_smt",
    "cbmc",
    "binsec_rel",
    "cryptoline",
    "saw",
  ] {
    assert_true(is_impl_proof_lane(lane))
    assert_true(is_known_proof_lane(lane))
    assert_eq(proof_lane_tier(lane), "impl-formal")
  }
  assert_false(is_impl_proof_lane("lean"))
  assert_false(is_impl_proof_lane("veil"))
  assert_false(is_impl_proof_lane("unknown_tool"))
  assert_eq(proof_lane_tier("lean"), "kernel-algebra")
  assert_eq(proof_lane_tier("veil"), "model-bounded")
  assert_eq(proof_lane_tier("unknown_tool"), "unknown")

  let src =
    #|mars 1.0
    #|module ImplLanesAll version 1.0.0
    #|
    #|requirement R_Bv:
    #|  status stubbed
    #|  scope implementation
    #|  priority MUST
    #|  subject x : `BitVec 64`
    #|  THE `bv_add_carry` SHALL PROVE `bv_add_carry x < 2^64`
    #|  proof lean_bv_decide `BvProofs.add_carry_ok` receipt "receipts/bv.json" sha256 "1111111111111111111111111111111111111111111111111111111111111111"
    #|  witness `BvProofs.w_bv`
    #|end
    #|
    #|requirement R_LlvmCt:
    #|  status stubbed
    #|  scope implementation
    #|  priority MUST
    #|  subject s : `Nat`
    #|  THE `llvm_ct_check` SHALL PROVE `llvm_ct_check s = true`
    #|  proof llvm_ct_smt `ct_select_i64` from "receipts/llvm_ct.json" sha256 "2222222222222222222222222222222222222222222222222222222222222222"
    #|  witness `CtProofs.w_ct`
    #|end
    #|
    #|requirement R_Cbmc:
    #|  status stubbed
    #|  scope implementation
    #|  priority MUST
    #|  subject n : `Nat`
    #|  THE `mbcrypto_bounds` SHALL PROVE `mbcrypto_bounds n <= 256`
    #|  proof cbmc "receipts/cbmc_hmac.json" sha256 "3333333333333333333333333333333333333333333333333333333333333333" symbol "mbcrypto_hmac_sha256"
    #|  witness `CbmcProofs.w_cbmc`
    #|end
    #|
    #|requirement R_Binsec:
    #|  status stubbed
    #|  scope implementation
    #|  priority MUST
    #|  subject b : `Nat`
    #|  THE `binsec_rel_ct` SHALL PROVE `binsec_rel_ct b = true`
    #|  proof binsec_rel "receipts/binsec_rel.json" sha256 "4444444444444444444444444444444444444444444444444444444444444444" target `elf_ct_select`
    #|  witness `BinsecProofs.w_bin`
    #|end
    #|
    #|requirement R_Cryptoline:
    #|  status stubbed
    #|  scope implementation
    #|  priority MUST
    #|  subject a : `Nat`
    #|  THE `fe_mul_limbs` SHALL PROVE `fe_mul_limbs a < prime_p`
    #|  proof cryptoline `fe_mul_256.cl` receipt "receipts/cryptoline_fe.json" sha256 "5555555555555555555555555555555555555555555555555555555555555555"
    #|  witness `ClProofs.w_cl`
    #|end
    #|
    #|requirement R_Saw:
    #|  status stubbed
    #|  scope implementation
    #|  priority MUST
    #|  subject k : `Nat`
    #|  THE `saw_equiv` SHALL PROVE `saw_equiv k = true`
    #|  proof saw "receipts/saw_ecdsa.json" sha256 "6666666666666666666666666666666666666666666666666666666666666666"
    #|  witness `SawProofs.w_saw`
    #|end
    #|
    #|evidence EvSawPinned:
    #|  kind saw
    #|  label derived
    #|  tool saw
    #|  file "receipts/saw_ecdsa.json" sha256 "6666666666666666666666666666666666666666666666666666666666666666"
    #|  backs R_Saw
    #|end
    #|

  let doc = @syntax.parse_mars("impl_lanes.mars", src)
  assert_eq(doc.diagnostics.length(), 0)

  let digests : Array[ExternalFileDigest] = [
    { path: "receipts/bv.json", actual_sha256: sha1, exists: true },
    { path: "receipts/llvm_ct.json", actual_sha256: sha2, exists: true },
    { path: "receipts/cbmc_hmac.json", actual_sha256: sha3, exists: true },
    { path: "receipts/binsec_rel.json", actual_sha256: sha4, exists: true },
    { path: "receipts/cryptoline_fe.json", actual_sha256: sha5, exists: true },
    { path: "receipts/saw_ecdsa.json", actual_sha256: sha6, exists: true },
  ]

  // Without audit: all 6 fully bound rows are valid (0 diagnostics) and MUST stay "not-audited" / "L0" (Q02-05, M1 non-upgradability!)
  let ctx_unaudited : CheckContext = {
    ..CheckContext::empty(),
    check_fresh: true,
    file_digests: digests,
  }
  let res_unaudited = check_document(doc, ctx_unaudited)
  assert_true(res_unaudited.ok)
  assert_eq(res_unaudited.diagnostics.length(), 0)
  for r in res_unaudited.rows {
    if r.kind == "requirement" {
      assert_eq(r.closure, "not-audited")
      assert_eq(r.evidence_level, "L0")
      assert_true(is_impl_proof_lane(r.proof_kind))
    }
  }

  // With audit: all 6 rows close to "implementation-proved"
  let ctx_audited : CheckContext = {
    ..ctx_unaudited,
    audited_rows: [
      "R_Bv",
      "R_LlvmCt",
      "R_Cbmc",
      "R_Binsec",
      "R_Cryptoline",
      "R_Saw",
    ],
  }
  let res_audited = check_document(doc, ctx_audited)
  assert_true(res_audited.ok)
  assert_eq(res_audited.diagnostics.length(), 0)
  let expected_lanes : Array[(String, String)] = [
    ("R_Bv", "lean_bv_decide"),
    ("R_LlvmCt", "llvm_ct_smt"),
    ("R_Cbmc", "cbmc"),
    ("R_Binsec", "binsec_rel"),
    ("R_Cryptoline", "cryptoline"),
    ("R_Saw", "saw"),
  ]
  for pair in expected_lanes {
    let mut matched = false
    for r in res_audited.rows {
      if r.id == pair.0 {
        assert_eq(r.proof_kind, pair.1)
        assert_eq(r.closure, "implementation-proved")
        matched = true
      }
    }
    assert_true(matched)
  }
}

///|
test "impl proof lanes negative controls: missing/stale pins, bad lane, empty path, model scope, non-upgradable lattice" {
  let good_sha = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let bad_sha = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

  let src_valid =
    #|mars 1.0
    #|module ImplNegPin version 1.0.0
    #|requirement R_Cbmc:
    #|  status stubbed
    #|  scope implementation
    #|  priority MUST
    #|  subject x : `Nat`
    #|  THE `bounds` SHALL PROVE `bounds x <= 256`
    #|  proof cbmc `check_bounds` receipt "receipts/cbmc.json" sha256 "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    #|  witness `Cbmc.w1`
    #|end
    #|
  let doc_valid = @syntax.parse_mars("neg_pin.mars", src_valid)
  assert_eq(doc_valid.diagnostics.length(), 0)

  // 1. Missing pinned artifact fails closed with MARS-E051
  let ctx_missing : CheckContext = {
    ..CheckContext::empty(),
    check_fresh: true,
    file_digests: [{ path: "receipts/cbmc.json", actual_sha256: "", exists: false }],
  }
  let res_missing = check_document(doc_valid, ctx_missing)
  assert_false(res_missing.ok)
  assert_true(has_code(res_missing.diagnostics, "MARS-E051"))

  // 2. Stale SHA-256 hash fails closed with MARS-E052
  let ctx_stale : CheckContext = {
    ..CheckContext::empty(),
    check_fresh: true,
    file_digests: [{ path: "receipts/cbmc.json", actual_sha256: bad_sha, exists: true }],
  }
  let res_stale = check_document(doc_valid, ctx_stale)
  assert_false(res_stale.ok)
  assert_true(has_code(res_stale.diagnostics, "MARS-E052"))

  // 3. Unknown / bad proof lane rejected by parser (E_PARSE_PROOF)
  let src_bad_lane =
    #|mars 1.0
    #|module BadLane version 1.0.0
    #|requirement R1:
    #|  status stubbed
    #|  scope implementation
    #|  priority MUST
    #|  subject x : `Nat`
    #|  THE `f` SHALL PROVE `f x = true`
    #|  proof magic_oracle `foo` receipt "receipts/x.json" sha256 "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    #|  witness `W.w1`
    #|end
    #|
  let doc_bad_lane = @syntax.parse_mars("bad_lane.mars", src_bad_lane)
  assert_true(has_code(doc_bad_lane.diagnostics, "E_PARSE_PROOF"))

  // 4. Empty artifact path rejected by parser (E_PARSE_PROOF)
  let src_empty_path =
    #|mars 1.0
    #|module EmptyPath version 1.0.0
    #|requirement R1:
    #|  status stubbed
    #|  scope implementation
    #|  priority MUST
    #|  subject x : `Nat`
    #|  THE `f` SHALL PROVE `f x = true`
    #|  proof saw `foo` receipt "" sha256 "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    #|  witness `W.w1`
    #|end
    #|
  let doc_empty_path = @syntax.parse_mars("empty_path.mars", src_empty_path)
  assert_true(has_code(doc_empty_path.diagnostics, "E_PARSE_PROOF"))

  // 5. Implementation-proof lane on `scope model` fails with MARS-E059
  let src_model_scope =
    #|mars 1.0
    #|module BadScope version 1.0.0
    #|requirement R1:
    #|  status stubbed
    #|  scope model
    #|  priority MUST
    #|  subject x : `Nat`
    #|  THE `f` SHALL PROVE `f x = true`
    #|  proof binsec_rel `ct_fn` receipt "receipts/binsec.json" sha256 "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    #|  witness `W.w1`
    #|end
    #|
  let res_model_scope = check_document(
    @syntax.parse_mars("bad_scope.mars", src_model_scope),
    {
      ..CheckContext::empty(),
      check_fresh: true,
      file_digests: [{ path: "receipts/binsec.json", actual_sha256: good_sha, exists: true }],
    },
  )
  assert_false(res_model_scope.ok)
  assert_true(has_code(res_model_scope.diagnostics, "MARS-E059"))

  // 6. Non-upgradable lattice: NonUpgradableEvidence row cannot bind proof OR be backed by impl-proof evidence (MARS-E060)
  let src_non_upgradable =
    #|mars 1.0
    #|module NonUpgradableGuard version 1.0.0
    #|requirement R_Hardness:
    #|  status stubbed
    #|  scope implementation
    #|  priority MUST
    #|  x-evidence.lane "NonUpgradableEvidence"
    #|  x-evidence.upgradable "false"
    #|  subject x : `Nat`
    #|  THE `ecdlp` SHALL PROVE `ecdlp x = true`
    #|  proof lean_bv_decide `fake_ecdlp` receipt "receipts/bv.json" sha256 "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    #|  witness `W.w1`
    #|end
    #|evidence EvUpgradeAttempt:
    #|  kind cryptoline
    #|  label derived
    #|  file "receipts/bv.json" sha256 "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    #|  backs R_Hardness
    #|end
    #|
  let res_nu = check_document(
    @syntax.parse_mars("non_upg.mars", src_non_upgradable),
    {
      ..CheckContext::empty(),
      check_fresh: true,
      file_digests: [{ path: "receipts/bv.json", actual_sha256: good_sha, exists: true }],
    },
  )
  assert_false(res_nu.ok)
  assert_true(has_code(res_nu.diagnostics, "MARS-E060"))

  // 7. Unpinned implementation-proof evidence block fails with MARS-E058
  let src_unpinned_ev =
    #|mars 1.0
    #|module UnpinnedEv version 1.0.0
    #|requirement R1:
    #|  status open
    #|  scope implementation
    #|  priority MUST
    #|  intent "Check CT via LLVM SMT."
    #|end
    #|evidence EvNoPin:
    #|  kind llvm_ct_smt
    #|  label derived
    #|  tool llvm-ct-smt
    #|  backs R1
    #|end
    #|
  let res_unpinned = check_document(
    @syntax.parse_mars("unpinned.mars", src_unpinned_ev),
    CheckContext::empty(),
  )
  assert_false(res_unpinned.ok)
  assert_true(has_code(res_unpinned.diagnostics, "MARS-E058"))
}
