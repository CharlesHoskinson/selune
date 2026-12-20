///|
/// T07 comprehensive positive & negative test suite for:
/// - `Q10-01`..`Q10-11` (`silverfire-domain-pack/1` loader, backend mapping, L3 rejection,
///   cap-raise rejection, floor-above-cap rejection, core domain-rule isolation,
///   engine import boundary, core `x-*` grammar registry, pack `x-*` registration,
///   fail-closed rejection of unregistered `x-*` fields, crypto pack `x-ecdsa.assumption`)
/// - `Q06-01`..`Q06-07` (Selune `libs/` + Apache-2.0 placement, zero forbidden imports,
///   `--frozen` core build descriptor, exact version+digest consumer pins,
///   staged-prefix CLI install check, core transitive independence from domain packs,
///   single authoritative `MarsAudit.lean`).

///|
fn dp_has_code(diags : Array[@syntax.Diagnostic], code : String) -> Bool {
  for d in diags {
    if d.code == code {
      return true
    }
  }
  false
}

///|
fn dp_valid_crypto_pack_json() -> String {
  let s =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "selune-crypto",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "digest_sha256": "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    #|  "backend_cap_overrides": [
    #|    {"backend": "moon_prove", "cap": "L2"}
    #|  ],
    #|  "evidence_kinds": [
    #|    {"name": "x-ecdsa.ct-receipt", "backend": "dudect", "level": "L0", "compatible_lanes": ["ct-receipt", "dudect"]},
    #|    {"name": "x-ecdsa.lean4", "backend": "lean_bv_decide", "level": "L2", "compatible_lanes": ["lean4", "lean_bv_decide"]}
    #|  ],
    #|  "gates": [
    #|    {"gate_id": "CAG-01", "description": "Lean bv_decide gate", "backend": "lean_bv_decide", "lattice_floor": "L2", "required_evidence_kinds": ["x-ecdsa.lean4"]},
    #|    {"gate_id": "CAG-04", "description": "CT dudect gate", "backend": "dudect", "lattice_floor": "L0", "required_evidence_kinds": ["x-ecdsa.ct-receipt"]},
    #|    {"gate_id": "CAG-24", "description": "Quint protocol gate", "backend": "quint", "lattice_floor": "L1", "required_evidence_kinds": []}
    #|  ],
    #|  "ext_fields": [
    #|    {"name": "x-ecdsa.assumption", "type": "enum(A1|A2|A3|A4|A5)", "checking_effect": "trust-assumption-binding", "allowed_blocks": ["assumption"], "description": "ECDSA trust assumption class"},
    #|    {"name": "x-cag.gate", "type": "string", "checking_effect": "gate-filter", "description": "CAG gate link"}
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
    #|      "message": "constant-time row missing GIVEN A4",
    #|      "hint": "add GIVEN A4_HardwareMicroarch"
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
    #|      "message": "self-verify row missing GIVEN A5",
    #|      "hint": "add GIVEN A5_SingleFaultSelfVerify"
    #|    }
    #|  ],
    #|  "warden_checks": [
    #|    {"check_id": "WD-CAG-001", "category": "crypto-checklist", "severity": "HIGH", "description": "36-gate checklist", "disables_core_check": false}
    #|  ],
    #|  "negative_controls": [
    #|    {"control_id": "NC-CT-LEAKY", "target_gate": "CAG-04", "expected_outcome": "failed", "description": "Leaky branch mutant"}
    #|  ]
    #|}
  s
}

///|
test "T07 pre-fix: core rejects unregistered x-* fields and applies A4/A5 only from loaded packs" {
  // 1. Q10-10 & Q10-11 negative control: unregistered x-custom.flag and x-ecdsa.assumption
  //    MUST be rejected fail-closed when no domain pack is loaded.
  let unreg_src =
    #|mars 1.0
    #|module UnregExtTest version 1.0.0
    #|trust T:
    #|  admits A4_HardwareMicroarch
    #|end
    #|assumption A4_HardwareMicroarch "CT boundary":
    #|  x-ecdsa.assumption "A4"
    #|  cites "ThreatModel" version "1.0" theorem "A4" proposition `True`
    #|  instantiation InstA4
    #|end
    #|requirement InstA4:
    #|  trust T
    #|  GIVEN A4_HardwareMicroarch
    #|  status open
    #|  scope model
    #|  priority MUST
    #|  owner "core"
    #|  role gap
    #|  x-custom.flag "unregistered"
    #|  intent "Unregistered extension field test"
    #|end
  let res_unreg = check_document(
    @syntax.parse_mars("unreg.mars", unreg_src),
    CheckContext::empty(),
  )
  assert_false(res_unreg.ok)
  assert_true(dp_has_code(res_unreg.diagnostics, "MARS-E090"))

  // 2. Q10-06 acceptance: with ZERO domain packs loaded, core MUST NOT enforce
  //    hard-coded A4/A5 domain rules (no MARS-E065 on RowCt / RowSelfVerify).
  let no_pack_a4_src =
    #|mars 1.0
    #|module NoPackA4Test version 1.0.0
    #|trust T:
    #|  admits A4_HardwareMicroarch, A5_SingleFaultSelfVerify
    #|end
    #|assumption A4_HardwareMicroarch "CT boundary":
    #|  cites "ThreatModel" version "1.0" theorem "A4" proposition `True`
    #|  instantiation InstA4
    #|end
    #|assumption A5_SingleFaultSelfVerify "SelfVerify boundary":
    #|  cites "ThreatModel" version "1.0" theorem "A5" proposition `True`
    #|  instantiation InstA5
    #|end
    #|requirement InstA4:
    #|  trust T
    #|  GIVEN A4_HardwareMicroarch
    #|  status open
    #|  scope model
    #|  priority MUST
    #|  owner "core"
    #|  role gap
    #|  intent "InstA4"
    #|end
    #|requirement InstA5:
    #|  trust T
    #|  GIVEN A5_SingleFaultSelfVerify
    #|  status open
    #|  scope model
    #|  priority MUST
    #|  owner "core"
    #|  role gap
    #|  intent "InstA5"
    #|end
    #|requirement RowCt:
    #|  status open
    #|  scope implementation
    #|  priority MUST
    #|  owner "core"
    #|  role gap
    #|  x-evidence.lane "ct-receipt"
    #|  intent "CT row without crypto pack loaded"
    #|end
    #|requirement RowSelfVerify:
    #|  status open
    #|  scope implementation
    #|  priority MUST
    #|  owner "core"
    #|  role gap
    #|  x-evidence.lane "oracle-replay"
    #|  intent "SelfVerify row without crypto pack loaded"
    #|end
    #|evidence EvCt:
    #|  kind x-test.ct-receipt
    #|  label derived
    #|  backs RowCt
    #|end
    #|evidence EvSv:
    #|  kind conformance
    #|  label derived
    #|  backs RowSelfVerify
    #|end
  let res_no_pack = check_document(
    @syntax.parse_mars("nopack.mars", no_pack_a4_src),
    CheckContext::empty(),
  )
  assert_false(dp_has_code(res_no_pack.diagnostics, "MARS-E065"))
  if !res_no_pack.ok {
    fail("expected res_no_pack ok, got: " + @debug.to_string(res_no_pack.diagnostics))
  }
}

///|
test "Q10-01: load valid silverfire-domain-pack/1 and reject missing schema or malformed entries" {
  // Positive control: valid pack registers all sections into DomainPackRegistry
  let reg = match
    DomainPackRegistry::empty().load_pack_json(dp_valid_crypto_pack_json()) {
    Ok(r) => r
    Err(e) => fail("expected valid crypto pack to load, got: " + e)
  }
  assert_eq(reg.packs.length(), 1)
  assert_eq(reg.gates.length(), 3)
  assert_eq(reg.evidence_kinds.length(), 2)
  assert_eq(reg.trust_assumption_rules.length(), 2)
  assert_eq(reg.warden_checks.length(), 1)
  assert_eq(reg.negative_controls.length(), 1)
  assert_eq(reg.ext_fields.length(), 2)

  // Negative control 1: missing schema tag -> rejected, registers nothing
  let no_schema = "{\"pack_name\":\"bad\",\"version\":\"1.0.0\",\"license\":\"Apache-2.0\"}"
  match DomainPackRegistry::empty().load_pack_json(no_schema) {
    Ok(_) => fail("expected missing schema to fail")
    Err(e) => assert_true(e.contains("Q10-01"))
  }

  // Negative control 2: wrong schema version -> rejected
  let wrong_schema = "{\"schema\":\"silverfire-domain-pack/99\",\"pack_name\":\"bad\",\"version\":\"1.0.0\",\"license\":\"Apache-2.0\"}"
  match parse_and_validate_domain_pack_json(wrong_schema) {
    Ok(_) => fail("expected wrong schema to fail")
    Err(e) => assert_true(e.contains("Q10-01"))
  }

  // Negative control 3: malformed gate array entry (non-object / missing backend) -> never silently dropped
  let bad_gate_array =
    #|{"schema":"silverfire-domain-pack/1","pack_name":"bad","version":"1.0.0","license":"Apache-2.0","gates":["not-an-object"]}
  match parse_and_validate_domain_pack_json(bad_gate_array) {
    Ok(_) => fail("expected malformed gate array entry to fail")
    Err(e) => assert_true(e.contains("Q10-01"))
  }

  // Negative control 4: pack Warden check attempting to disable core check -> rejected
  let disable_core =
    #|{"schema":"silverfire-domain-pack/1","pack_name":"bad","version":"1.0.0","license":"Apache-2.0","warden_checks":[{"check_id":"WD-X","category":"x","severity":"HIGH","disables_core_check":true}]}
  match parse_and_validate_domain_pack_json(disable_core) {
    Ok(_) => fail("expected disables_core_check=true to fail")
    Err(e) => assert_true(e.contains("disable a core Warden check"))
  }

  // Negative control 5: negative_control outcome outside 10-word vocabulary -> rejected
  let bad_nc =
    #|{"schema":"silverfire-domain-pack/1","pack_name":"bad","version":"1.0.0","license":"Apache-2.0","negative_controls":[{"control_id":"NC1","target_gate":"G1","expected_outcome":"NEEDS-RUN"}]}
  match parse_and_validate_domain_pack_json(bad_nc) {
    Ok(_) => fail("expected invalid 10-word outcome to fail")
    Err(e) => assert_true(e.contains("10-word"))
  }
}

///|
test "Q10-02, Q10-03, Q10-04, Q10-05: backend mapping, L3 rejection, cap raise rejection, floor <= cap" {
  // Q10-02 negative control: evidence kind targeting unregistered core Backend -> rejected
  let unmapped_backend =
    #|{"schema":"silverfire-domain-pack/1","pack_name":"p","version":"1.0.0","license":"Apache-2.0","evidence_kinds":[{"name":"x-foo.bar","backend":"unknown_prover","level":"L1"}]}
  match parse_and_validate_domain_pack_json(unmapped_backend) {
    Ok(_) => fail("expected unmapped Backend to fail Q10-02")
    Err(e) => assert_true(e.contains("Q10-02"))
  }

  // Q10-03 acceptance (reject L3): pack adding L3 evidence kind EVEN mapped to `lean` -> rejected!
  let l3_ev_kind =
    #|{"schema":"silverfire-domain-pack/1","pack_name":"p","version":"1.0.0","license":"Apache-2.0","evidence_kinds":[{"name":"x-foo.kernel","backend":"lean","level":"L3"}]}
  match parse_and_validate_domain_pack_json(l3_ev_kind) {
    Ok(_) => fail("expected L3 pack evidence kind to fail Q10-03")
    Err(e) => assert_true(e.contains("Q10-03"))
  }

  // Q10-03 negative control (accept <= L2): L2 evidence kind mapped to L2 core Backend -> accepted!
  let l2_ev_kind =
    #|{"schema":"silverfire-domain-pack/1","pack_name":"p","version":"1.0.0","license":"Apache-2.0","evidence_kinds":[{"name":"x-foo.bv","backend":"lean_bv_decide","level":"L2"}]}
  match parse_and_validate_domain_pack_json(l2_ev_kind) {
    Ok(pk) => {
      assert_eq(pk.evidence_kinds.length(), 1)
      assert_eq(pk.evidence_kinds[0].backend, LeanBvDecide)
      assert_eq(pk.evidence_kinds[0].inherited_cap, L2)
    }
    Err(e) => fail("expected L2 evidence kind on lean_bv_decide to pass: " + e)
  }

  // Q10-04 acceptance (reject cap raise): raising Quint L1 -> L2 -> rejected!
  let raise_cap =
    #|{"schema":"silverfire-domain-pack/1","pack_name":"p","version":"1.0.0","license":"Apache-2.0","backend_cap_overrides":[{"backend":"quint","cap":"L2"}]}
  match parse_and_validate_domain_pack_json(raise_cap) {
    Ok(_) => fail("expected raising quint cap to L2 to fail Q10-04")
    Err(e) => assert_true(e.contains("Q10-04"))
  }

  // Q10-04 negative control (accept keep/lower cap): lowering moon_prove L2 -> L1 -> accepted!
  let lower_cap =
    #|{"schema":"silverfire-domain-pack/1","pack_name":"p","version":"1.0.0","license":"Apache-2.0","backend_cap_overrides":[{"backend":"moon_prove","cap":"L1"}],"gates":[{"gate_id":"G1","backend":"moon_prove","lattice_floor":"L1"}]}
  match DomainPackRegistry::empty().load_pack_json(lower_cap) {
    Ok(reg) => assert_eq(reg.effective_backend_cap(MoonProve), L1)
    Err(e) => fail("expected lowering moon_prove cap to L1 to pass: " + e)
  }

  // Q10-05 acceptance (reject floor > cap): gate floor L2 on quint (cap L1) -> rejected!
  let floor_above_cap =
    #|{"schema":"silverfire-domain-pack/1","pack_name":"p","version":"1.0.0","license":"Apache-2.0","gates":[{"gate_id":"G-BAD","backend":"quint","lattice_floor":"L2"}]}
  match parse_and_validate_domain_pack_json(floor_above_cap) {
    Ok(_) => fail("expected gate floor L2 on quint (cap L1) to fail Q10-05")
    Err(e) => assert_true(e.contains("Q10-05"))
  }

  // Q10-05 compound: pack lowers moon_prove to L1, then declares gate floor L2 on moon_prove -> rejected!
  let floor_above_lowered =
    #|{"schema":"silverfire-domain-pack/1","pack_name":"p","version":"1.0.0","license":"Apache-2.0","backend_cap_overrides":[{"backend":"moon_prove","cap":"L1"}],"gates":[{"gate_id":"G-BAD2","backend":"moon_prove","lattice_floor":"L2"}]}
  match parse_and_validate_domain_pack_json(floor_above_lowered) {
    Ok(_) => fail("expected floor above lowered cap to fail Q10-05")
    Err(e) => assert_true(e.contains("Q10-05"))
  }

  // Q10-05 negative control (accept floor <= cap): floor L1 on moon_prove (cap L2) -> accepted!
  let floor_ok =
    #|{"schema":"silverfire-domain-pack/1","pack_name":"p","version":"1.0.0","license":"Apache-2.0","gates":[{"gate_id":"G-OK","backend":"moon_prove","lattice_floor":"L1"}]}
  match parse_and_validate_domain_pack_json(floor_ok) {
    Ok(pk) => assert_eq(pk.gates[0].lattice_floor, L1)
    Err(e) => fail("expected floor L1 <= cap L2 to pass: " + e)
  }

  // Q10-05 multi-pack invariant (discovered by Quint): Pack 1 loads gate floor L2 on moon_prove;
  // Pack 2 lowering moon_prove cap to L1 MUST be rejected so already-loaded gate floor never exceeds cap!
  let mp_pack1 =
    #|{"schema":"silverfire-domain-pack/1","pack_name":"p1","version":"1.0.0","license":"Apache-2.0","gates":[{"gate_id":"G-MP2","backend":"moon_prove","lattice_floor":"L2"}]}
  let mp_pack2_lower =
    #|{"schema":"silverfire-domain-pack/1","pack_name":"p2","version":"1.0.0","license":"Apache-2.0","backend_cap_overrides":[{"backend":"moon_prove","cap":"L1"}]}
  let reg_mp1 = DomainPackRegistry::empty().load_pack_json(mp_pack1).unwrap()
  match reg_mp1.load_pack_json(mp_pack2_lower) {
    Ok(_) => fail("expected multi-pack cap lowering below existing gate floor to fail Q10-05")
    Err(e) => assert_true(e.contains("Q10-05"))
  }
}

///|
test "Q10-06, Q10-08, Q10-09, Q10-10, Q10-11: core grammar, pack x-* registry, ECDSA pack, and A4/A5 pack rules" {
  // Q10-08 positive: x-witness.main & all checker-handled core x-* fields are in core MARS grammar
  assert_true(@syntax.is_core_ext_field("x-witness.main"))
  assert_false(@syntax.is_core_ext_field("x-ecdsa.assumption"))
  match @syntax.audit_core_ext_grammar_completeness(checker_handled_core_ext_fields()) {
    Ok(_) => ()
    Err(e) => fail("core x-* grammar completeness failed: " + e)
  }
  // Q10-08 negative control: checker-handled field absent from core grammar -> fails
  let with_missing = checker_handled_core_ext_fields()
  with_missing.push("x-core.undocumented_field")
  match @syntax.audit_core_ext_grammar_completeness(with_missing) {
    Ok(_) => fail("expected undocumented core x-* field to fail Q10-08")
    Err(e) => assert_true(e.contains("Q10-08"))
  }

  // Q10-09 negative controls: missing type or missing checking_effect or rule referencing unregistered x-*
  let no_type =
    #|{"schema":"silverfire-domain-pack/1","pack_name":"p","version":"1.0.0","license":"Apache-2.0","ext_fields":[{"name":"x-foo.tag","checking_effect":"informational"}]}
  match parse_and_validate_domain_pack_json(no_type) {
    Ok(_) => fail("expected missing type to fail Q10-09")
    Err(e) => assert_true(e.contains("Q10-09"))
  }
  let no_effect =
    #|{"schema":"silverfire-domain-pack/1","pack_name":"p","version":"1.0.0","license":"Apache-2.0","ext_fields":[{"name":"x-foo.tag","type":"string"}]}
  match parse_and_validate_domain_pack_json(no_effect) {
    Ok(_) => fail("expected missing checking_effect to fail Q10-09")
    Err(e) => assert_true(e.contains("Q10-09"))
  }
  let unreg_rule_ext =
    #|{"schema":"silverfire-domain-pack/1","pack_name":"p","version":"1.0.0","license":"Apache-2.0","trust_assumption_rules":[{"rule_id":"R1","assumption_tag":"A4","ext_field":"x-ecdsa.assumption","ext_value":"A4","message":"need A4"}]}
  match parse_and_validate_domain_pack_json(unreg_rule_ext) {
    Ok(_) => fail("expected trust_assumption_rule using unregistered x-* to fail Q10-09")
    Err(e) => assert_true(e.contains("Q10-09"))
  }

  // Q10-11 acceptance + Q10-06 activation: load crypto pack, verify x-ecdsa.assumption registered
  let crypto_pack = match parse_and_validate_domain_pack_json(dp_valid_crypto_pack_json()) {
    Ok(pk) => pk
    Err(e) => fail("crypto pack failed: " + e)
  }
  let reg = DomainPackRegistry::empty().load_pack(crypto_pack).unwrap()
  match reg.lookup_ext_field("x-ecdsa.assumption") {
    Some(ef) => {
      assert_eq(ef.value_type_raw, "enum(A1|A2|A3|A4|A5)")
      assert_eq(ef.checking_effect, @syntax.TrustAssumptionBinding)
    }
    None => fail("expected crypto pack to register x-ecdsa.assumption (Q10-11)")
  }

  let crypto_mars =
    #|mars 1.0
    #|module CryptoPackCheck version 1.0.0
    #|trust NonUpgradableAssumptions:
    #|  admits A4_HardwareMicroarch
    #|end
    #|assumption A4_HardwareMicroarch "CT boundary":
    #|  x-evidence.lane "NonUpgradableEvidence"
    #|  x-ecdsa.assumption "A4"
    #|  cites "ThreatModel" version "1.0" theorem "A4" proposition `True`
    #|  instantiation InstA4
    #|end
    #|requirement InstA4:
    #|  trust NonUpgradableAssumptions
    #|  GIVEN A4_HardwareMicroarch
    #|  status open
    #|  scope model
    #|  priority MUST
    #|  owner "crypto"
    #|  role gap
    #|  x-evidence.lane "NonUpgradableEvidence"
    #|  intent "InstA4"
    #|end
    #|requirement RowCt:
    #|  trust NonUpgradableAssumptions
    #|  GIVEN A4_HardwareMicroarch
    #|  status open
    #|  scope implementation
    #|  priority MUST
    #|  owner "crypto"
    #|  role gap
    #|  x-evidence.lane "ct-receipt"
    #|  x-cag.gate "CAG-04"
    #|  intent "CT row backed by crypto pack"
    #|end
    #|evidence EvCt:
    #|  kind x-ecdsa.ct-receipt
    #|  label derived
    #|  backs RowCt
    #|end

  // Q10-11 negative control: WITHOUT crypto pack loaded, x-ecdsa.assumption & x-cag.gate & x-ecdsa.ct-receipt FAIL (MARS-E090)
  let without_pack = check_document(
    @syntax.parse_mars("crypto.mars", crypto_mars),
    CheckContext::empty(),
  )
  assert_false(without_pack.ok)
  assert_true(dp_has_code(without_pack.diagnostics, "MARS-E090"))

  // Q10-10 negative control / Q10-11 acceptance: WITH crypto pack loaded, valid module PASSES
  let with_pack = check_document(
    @syntax.parse_mars("crypto.mars", crypto_mars),
    { ..CheckContext::empty(), loaded_packs: [crypto_pack] },
  )
  if !with_pack.ok {
    fail("expected crypto module with loaded pack to pass, got: " + @debug.to_string(with_pack.diagnostics))
  }

  // Q10-06 activation: WITH crypto pack loaded, stripping GIVEN A4_HardwareMicroarch fires MARS-E065!
  let stripped_a4 = crypto_mars.replace(
    old="requirement RowCt:\n  trust NonUpgradableAssumptions\n  GIVEN A4_HardwareMicroarch",
    new="requirement RowCt:",
  )
  let r_stripped = check_document(
    @syntax.parse_mars("stripped.mars", stripped_a4),
    { ..CheckContext::empty(), loaded_packs: [crypto_pack] },
  )
  assert_false(r_stripped.ok)
  assert_true(dp_has_code(r_stripped.diagnostics, "MARS-E065"))

  // Q10-09 type enforcement: invalid enum value "A9" for x-ecdsa.assumption fires MARS-E091 even with pack loaded!
  let bad_enum_val = crypto_mars.replace(
    old="x-ecdsa.assumption \"A4\"",
    new="x-ecdsa.assumption \"A9\"",
  )
  let r_bad_enum = check_document(
    @syntax.parse_mars("bad_enum.mars", bad_enum_val),
    { ..CheckContext::empty(), loaded_packs: [crypto_pack] },
  )
  assert_false(r_bad_enum.ok)
  assert_true(dp_has_code(r_bad_enum.diagnostics, "MARS-E091"))
}

///|
test "Q06-01, Q06-02, Q06-06, Q10-07: core Selune libs/ Apache-2.0 placement and import boundary" {
  let apache_lic = "Apache License\nVersion 2.0, January 2004\n"
  let clean_core_mod =
    #|name = "hoskinson/agentic_mars"
    #|version = "1.1.0"
    #|license = "Apache-2.0"
    #|import {
    #|  "moonbitlang/x@0.5.9",
    #|  "hoskinson/agentic_evidence@0.1.0",
    #|}
  let clean_core_pkg =
    #|import {
    #|  "moonbitlang/x/crypto",
    #|  "hoskinson/agentic_mars/src/syntax",
    #|  "hoskinson/agentic_evidence",
    #|}
  // Q06-01 & Q06-02 acceptance: core module under libs/, Apache-2.0, stdlib + core-to-core only
  let ok_res = audit_core_module_packaging({
    rel_dir: "libs/mars",
    moon_mod_content: clean_core_mod,
    moon_pkg_contents: [clean_core_pkg],
    repo_license_text: apache_lic,
  })
  assert_true(ok_res.ok)
  assert_true(ok_res.in_libs_dir)
  assert_true(ok_res.license_is_apache2)

  // Q06-01 negative control 1: outside libs/
  let bad_dir = audit_core_module_packaging({
    rel_dir: "packages/mars",
    moon_mod_content: clean_core_mod,
    moon_pkg_contents: [clean_core_pkg],
    repo_license_text: apache_lic,
  })
  assert_false(bad_dir.ok)
  assert_false(bad_dir.in_libs_dir)

  // Q06-01 negative control 2: non-Apache-2.0 license
  let bad_lic = audit_core_module_packaging({
    rel_dir: "libs/mars",
    moon_mod_content: clean_core_mod.replace(old="Apache-2.0", new="MIT"),
    moon_pkg_contents: [clean_core_pkg],
    repo_license_text: apache_lic,
  })
  assert_false(bad_lic.ok)
  assert_false(bad_lic.license_is_apache2)

  // Q06-02 negative control 1: importing Selune consumer package outside core
  let bad_consumer = audit_core_module_packaging({
    rel_dir: "libs/mars",
    moon_mod_content: clean_core_mod,
    moon_pkg_contents: ["import { \"hoskinson/agentic_cli\" }\n"],
    repo_license_text: apache_lic,
  })
  assert_false(bad_consumer.ok)
  assert_eq(bad_consumer.consumer_imports, ["hoskinson/agentic_cli"])

  // Q06-02 negative control 2: importing crypto or cardano package
  let bad_crypto = audit_core_module_packaging({
    rel_dir: "libs/mars",
    moon_mod_content: clean_core_mod,
    moon_pkg_contents: [
      "import { \"hoskinson/agentic_crypto_core\", \"hoskinson/selune_cardano_conway\" }\n",
    ],
    repo_license_text: apache_lic,
  })
  assert_false(bad_crypto.ok)
  assert_eq(bad_crypto.crypto_imports, ["hoskinson/agentic_crypto_core"])
  assert_eq(bad_crypto.cardano_imports, ["hoskinson/selune_cardano_conway"])

  // Q06-06 acceptance & negative control: direct & transitive domain-pack independence
  let clean_graph : Map[String, Array[String]] = Map([
    ("hoskinson/agentic_mars", ["hoskinson/agentic_evidence", "moonbitlang/x"]),
    ("hoskinson/agentic_evidence", ["moonbitlang/x"]),
  ])
  let trans_ok = audit_core_transitive_pack_independence(
    ["hoskinson/agentic_mars"],
    clean_graph,
    ["hoskinson/selune_crypto_pack"],
  )
  assert_true(trans_ok.ok)

  let bad_graph : Map[String, Array[String]] = Map([
    ("hoskinson/agentic_mars", ["hoskinson/agentic_evidence"]),
    ("hoskinson/agentic_evidence", ["hoskinson/selune_crypto_pack"]),
  ])
  let trans_bad = audit_core_transitive_pack_independence(
    ["hoskinson/agentic_mars"],
    bad_graph,
    ["hoskinson/selune_crypto_pack"],
  )
  assert_false(trans_bad.ok)
  assert_eq(trans_bad.violation_paths.length(), 1)

  // Q10-07 acceptance: clean ct, cat, mt engine manifests with zero crypto/cardano imports
  let eng_ok = audit_core_engines_no_domain_imports([
    {
      engine_name: "silverfire_ct",
      rel_dir: "libs/silverfire_ct",
      moon_mod_content: "name = \"hoskinson/silverfire_ct\"\nlicense = \"Apache-2.0\"\n",
      moon_pkg_contents: ["import { \"moonbitlang/x/crypto\" }\n"],
      moon_work_content: "members = [\".\"]\n",
    },
    {
      engine_name: "silverfire_cat",
      rel_dir: "libs/silverfire_cat",
      moon_mod_content: "name = \"hoskinson/silverfire_cat\"\nlicense = \"Apache-2.0\"\n",
      moon_pkg_contents: ["import { \"hoskinson/agentic_evidence\" }\n"],
      moon_work_content: "members = [\".\"]\n",
    },
    {
      engine_name: "silverfire_mt",
      rel_dir: "libs/silverfire_mt",
      moon_mod_content: "name = \"hoskinson/silverfire_mt\"\nlicense = \"Apache-2.0\"\n",
      moon_pkg_contents: ["import { \"moonbitlang/x/crypto\" }\n"],
      moon_work_content: "members = [\".\"]\n",
    },
  ])
  assert_true(eng_ok.ok)

  // Q10-07 negative control: silverfire_ct adds import of agentic_crypto_types / agentic_crypto_core -> rejected!
  let eng_bad = audit_core_engines_no_domain_imports([
    {
      engine_name: "silverfire_ct",
      rel_dir: "libs/silverfire_ct",
      moon_mod_content: "name = \"hoskinson/silverfire_ct\"\nlicense = \"Apache-2.0\"\nimport { \"hoskinson/agentic_crypto_types@0.3.0\" }\n",
      moon_pkg_contents: ["import { \"hoskinson/agentic_crypto_core\" }\n"],
      moon_work_content: "members = [\".\", \"../crypto_types\"]\n",
    },
  ])
  assert_false(eng_bad.ok)
  assert_true(eng_bad.violations.length() >= 3)
}

///|
test "Q06-03, Q06-04, Q06-05, Q06-07: frozen build, exact consumer pins, staged prefix, single MarsAudit.lean" {
  let sha1 = "1111111111111111111111111111111111111111111111111111111111111111"
  let sha2 = "2222222222222222222222222222222222222222222222222222222222222222"

  // Q06-03 acceptance & negative controls
  match
    validate_frozen_core_build_descriptor({
      module_dir: "libs/mars",
      command_argv: ["moon", "build", "--frozen", "--deny-warn"],
      lock_sha256_before: sha1,
      lock_sha256_after: sha1,
      network_fetches: 0,
      exit_code: 0,
    }) {
    Ok(_) => ()
    Err(e) => fail("expected valid frozen core build descriptor: " + e)
  }
  assert_true(
    validate_frozen_core_build_descriptor({
      module_dir: "libs/mars",
      command_argv: ["moon", "build"],
      lock_sha256_before: sha1,
      lock_sha256_after: sha1,
      network_fetches: 0,
      exit_code: 0,
    })
    is Err(_),
  )
  assert_true(
    validate_frozen_core_build_descriptor({
      module_dir: "libs/mars",
      command_argv: ["moon", "build", "--frozen"],
      lock_sha256_before: sha1,
      lock_sha256_after: sha2,
      network_fetches: 0,
      exit_code: 0,
    })
    is Err(_),
  )

  // Q06-04 acceptance & negative controls
  let resolved : Map[String, ResolvedCoreModulePin] = Map([
    (
      "libs/mars",
      {
        module_path: "libs/mars",
        module_name: "hoskinson/agentic_mars",
        actual_version: "1.1.0",
        actual_digest_sha256: sha1,
      },
    ),
  ])
  match
    validate_consumer_module_pins(
      {
        consumer_name: "selune-cli",
        covered_consumers: ["selune-cli"],
        pins: [
          {
            module_path: "libs/mars",
            module_name: "hoskinson/agentic_mars",
            exact_version: "1.1.0",
            digest_sha256: sha1,
          },
        ],
      },
      resolved,
    ) {
    Ok(_) => ()
    Err(e) => fail("expected exact pin manifest to pass Q06-04: " + e)
  }
  // Floating range ^1.1.0 -> rejected
  assert_true(
    validate_consumer_module_pins(
      {
        consumer_name: "selune-cli",
        covered_consumers: ["selune-cli"],
        pins: [
          {
            module_path: "libs/mars",
            module_name: "hoskinson/agentic_mars",
            exact_version: "^1.1.0",
            digest_sha256: sha1,
          },
        ],
      },
      resolved,
    )
    is Err(_),
  )
  // Missing digest -> rejected
  assert_true(
    validate_consumer_module_pins(
      {
        consumer_name: "selune-cli",
        covered_consumers: ["selune-cli"],
        pins: [
          {
            module_path: "libs/mars",
            module_name: "hoskinson/agentic_mars",
            exact_version: "1.1.0",
            digest_sha256: "",
          },
        ],
      },
      resolved,
    )
    is Err(_),
  )
  // Digest mismatch -> rejected
  assert_true(
    validate_consumer_module_pins(
      {
        consumer_name: "selune-cli",
        covered_consumers: ["selune-cli"],
        pins: [
          {
            module_path: "libs/mars",
            module_name: "hoskinson/agentic_mars",
            exact_version: "1.1.0",
            digest_sha256: sha2,
          },
        ],
      },
      resolved,
    )
    is Err(_),
  )

  // Q06-05 acceptance & negative controls
  match
    validate_staged_prefix_install({
      prefix_dir: "/opt/silverfire/v1.0.0/bin",
      entries: [
        {
          binary_name: "mars1",
          installed_path: "/opt/silverfire/v1.0.0/bin/mars1",
          exists: true,
          is_regular_file: true,
          is_executable: true,
          is_symlink: false,
          symlink_target: "",
          expected_sha256: sha1,
          actual_sha256: sha1,
        },
      ],
    }) {
    Ok(_) => ()
    Err(e) => fail("expected valid staged prefix install to pass Q06-05: " + e)
  }
  // Symlink into mutable _build directory -> rejected!
  assert_true(
    validate_staged_prefix_install({
      prefix_dir: "/opt/silverfire/v1.0.0/bin",
      entries: [
        {
          binary_name: "mars1",
          installed_path: "/opt/silverfire/v1.0.0/bin/mars1",
          exists: true,
          is_regular_file: false,
          is_executable: true,
          is_symlink: true,
          symlink_target: "/home/charl/selune/libs/mars/_build/native/release/build/cmd/cmd.exe",
          expected_sha256: sha1,
          actual_sha256: sha1,
        },
      ],
    })
    is Err(_),
  )

  // Q06-07 acceptance & negative controls: single authoritative MarsAudit.lean
  let single = audit_single_mars_audit_lean([("libs/mars/lean/MarsAudit.lean", sha1)])
  assert_true(single.ok)
  assert_eq(single.count, 1)

  let none_rep = audit_single_mars_audit_lean([])
  assert_false(none_rep.ok)
  assert_eq(none_rep.count, 0)

  let dup_same = audit_single_mars_audit_lean([
    ("libs/mars/lean/MarsAudit.lean", sha1),
    ("mars-next/lean/MarsAudit.lean", sha1),
  ])
  assert_false(dup_same.ok)
  assert_eq(dup_same.count, 2)
  assert_true(dup_same.all_identical)

  let dup_diff = audit_single_mars_audit_lean([
    ("libs/mars/lean/MarsAudit.lean", sha1),
    ("mars-next/lean/MarsAudit.lean", sha2),
  ])
  assert_false(dup_diff.ok)
  assert_false(dup_diff.all_identical)
}

///|
test "W2-13c: exact 7-module core allowlist, transitive core & engine closures, consumer JSON parser, rel-dir resolver" {
  // 1. Exact 7-module Silverfire core allowlist (NO hoskinson/agentic_protocol_vocab!)
  let core_mods = default_silverfire_core_module_names()
  assert_eq(core_mods.length(), 7)
  assert_false(core_mods.contains("hoskinson/agentic_protocol_vocab"))
  let apache_lic = "Apache License\nVersion 2.0, January 2004\n"
  let core_imports_pv = audit_core_module_packaging({
    rel_dir: "libs/mars",
    moon_mod_content: "name = \"hoskinson/agentic_mars\"\nversion = \"1.1.0\"\nlicense = \"Apache-2.0\"\nimport { \"hoskinson/agentic_protocol_vocab@0.3.0\" }\n",
    moon_pkg_contents: [],
    repo_license_text: apache_lic,
  })
  assert_false(core_imports_pv.ok)
  assert_eq(
    core_imports_pv.consumer_imports,
    ["hoskinson/agentic_protocol_vocab"],
  )

  // 2. Transitive core dependency graph (Q06-02 + Q06-06): rejects crypto, cardano, domain pack, consumer
  let clean_dep_graph : Map[String, Array[String]] = Map([
    ("hoskinson/agentic_mars", ["hoskinson/agentic_evidence", "moonbitlang/x"]),
    ("hoskinson/agentic_evidence", ["hoskinson/agentic_identity"]),
    ("hoskinson/agentic_identity", ["moonbitlang/x"]),
  ])
  let core_trans_ok = audit_core_transitive_imports(
    ["hoskinson/agentic_mars"],
    clean_dep_graph,
  )
  assert_true(core_trans_ok.ok)
  assert_eq(core_trans_ok.violations.length(), 0)

  let leaky_core_graph : Map[String, Array[String]] = Map([
    ("hoskinson/agentic_mars", ["hoskinson/agentic_evidence"]),
    ("hoskinson/agentic_evidence", ["hoskinson/agentic_protocol_vocab"]),
    ("hoskinson/agentic_protocol_vocab", ["hoskinson/agentic_crypto_types"]),
  ])
  let core_trans_bad = audit_core_transitive_imports(
    ["hoskinson/agentic_mars"],
    leaky_core_graph,
  )
  assert_false(core_trans_bad.ok)
  assert_true(core_trans_bad.has_consumer)
  assert_true(core_trans_bad.has_crypto)
  assert_true(core_trans_bad.violations.length() >= 2)

  // 3. Direct & transitive engine closure (Q10-07): rejects crypto, cardano, protocol_vocab
  let eng_pv_direct = audit_core_engines_no_domain_imports([
    {
      engine_name: "silverfire_cat",
      rel_dir: "libs/silverfire_cat",
      moon_mod_content: "name = \"hoskinson/silverfire_cat\"\nlicense = \"Apache-2.0\"\nimport { \"hoskinson/agentic_protocol_vocab@0.3.0\" }\n",
      moon_pkg_contents: [],
      moon_work_content: "members = [\".\", \"../protocol_vocab\"]\n",
    },
  ])
  assert_false(eng_pv_direct.ok)
  assert_true(eng_pv_direct.violations.length() >= 2)

  let eng_clean_graph : Map[String, Array[String]] = Map([
    ("hoskinson/silverfire_ct", ["hoskinson/agentic_evidence", "moonbitlang/x"]),
    ("hoskinson/silverfire_cat", ["hoskinson/agentic_evidence"]),
    ("hoskinson/silverfire_mt", ["hoskinson/agentic_evidence"]),
    ("hoskinson/agentic_evidence", ["moonbitlang/x"]),
  ])
  let eng_trans_ok = audit_core_engines_transitive_deps(
    [
      "hoskinson/silverfire_ct", "hoskinson/silverfire_cat",
      "hoskinson/silverfire_mt",
    ],
    eng_clean_graph,
  )
  assert_true(eng_trans_ok.ok)

  let eng_leaky_graph : Map[String, Array[String]] = Map([
    ("hoskinson/silverfire_ct", ["hoskinson/neutral_helper"]),
    ("hoskinson/neutral_helper", ["hoskinson/agentic_crypto_core"]),
    ("hoskinson/silverfire_mt", ["hoskinson/mt_helper"]),
    ("hoskinson/mt_helper", ["hoskinson/selune_cardano_conway"]),
    ("hoskinson/silverfire_cat", ["hoskinson/cat_helper"]),
    ("hoskinson/cat_helper", ["hoskinson/agentic_protocol_vocab"]),
  ])
  let eng_trans_bad = audit_core_engines_transitive_deps(
    [
      "hoskinson/silverfire_ct", "hoskinson/silverfire_cat",
      "hoskinson/silverfire_mt",
    ],
    eng_leaky_graph,
  )
  assert_false(eng_trans_bad.ok)
  assert_eq(eng_trans_bad.violations.length(), 3)

  // 4. Relative path normalization & canonical module pin digest & JSON manifest parsing (Q06-04)
  assert_eq(
    pkg_resolve_rel_dir("libs/mars", "../../vendor/moonbitlang_x"),
    "vendor/moonbitlang_x",
  )
  assert_eq(
    pkg_resolve_rel_dir("libs/silverfire_cat", "../protocol_vocab"),
    "libs/protocol_vocab",
  )
  let d1 = compute_module_pin_digest([
    ("moon.pkg", "aaaa"),
    ("moon.mod", "bbbb"),
  ])
  let d2 = compute_module_pin_digest([
    ("moon.mod", "bbbb"),
    ("moon.pkg", "aaaa"),
  ])
  assert_eq(d1, d2)
  assert_eq(d1.length(), 64)

  let valid_json = "{\"consumer_name\":\"selune-cli\",\"pins\":[{\"module_path\":\"libs/mars\",\"module_name\":\"hoskinson/agentic_mars\",\"exact_version\":\"1.1.0\",\"digest_sha256\":\"" +
    d1 +
    "\"}]}"
  match parse_consumer_pin_manifest_json(valid_json) {
    Ok(m) => {
      assert_eq(m.consumer_name, "selune-cli")
      assert_eq(m.pins.length(), 1)
      assert_eq(m.pins[0].exact_version, "1.1.0")
    }
    Err(e) => fail("expected valid consumer pin JSON: " + e)
  }
  assert_true(parse_consumer_pin_manifest_json("not-json") is Err(_))
  assert_true(parse_consumer_pin_manifest_json("{\"consumer_name\":\"x\"}") is Err(_))
}

///|
test "W2-13 r3: consumer pin completeness against discovered Silverfire core imports and fail-closed empty manifests" {
  let sha1 = "1111111111111111111111111111111111111111111111111111111111111111"
  let sha2 = "2222222222222222222222222222222222222222222222222222222222222222"
  let resolved : Map[String, ResolvedCoreModulePin] = Map([
    (
      "libs/mars",
      {
        module_path: "libs/mars",
        module_name: "hoskinson/agentic_mars",
        actual_version: "1.1.0",
        actual_digest_sha256: sha1,
      },
    ),
    (
      "libs/evidence",
      {
        module_path: "libs/evidence",
        module_name: "hoskinson/agentic_evidence",
        actual_version: "0.1.0",
        actual_digest_sha256: sha2,
      },
    ),
  ])
  let dep_graph : Map[String, Array[String]] = Map([
    ("hoskinson/agentic_mars", ["hoskinson/agentic_evidence"]),
    ("hoskinson/agentic_cli", ["hoskinson/agentic_mars", "hoskinson/agentic_evidence"]),
    ("hoskinson/agentic_cache", ["hoskinson/agentic_evidence"]),
  ])
  let usages = discover_consumer_used_silverfire_modules(dep_graph)
  assert_eq(usages.length(), 2)
  assert_eq(usages[0].0, "hoskinson/agentic_cache")
  assert_eq(usages[0].1, ["hoskinson/agentic_evidence"])
  assert_eq(usages[1].0, "hoskinson/agentic_cli")
  assert_eq(
    usages[1].1,
    ["hoskinson/agentic_evidence", "hoskinson/agentic_mars"],
  )
  let union_used = aggregate_used_silverfire_modules(usages)
  assert_eq(
    union_used,
    ["hoskinson/agentic_evidence", "hoskinson/agentic_mars"],
  )

  // Empty manifests -> MUST fail closed with missing-consumer-manifest!
  match validate_consumer_pin_manifests_complete([], resolved, usages) {
    Ok(_) => fail("empty consumer manifests must fail closed")
    Err(e) => assert_true(e.contains("missing-consumer-manifest"))
  }

  // Missing one used module (dropping hoskinson/agentic_evidence) -> MUST fail closed!
  let partial : ConsumerPinManifest = {
    consumer_name: "hoskinson/agentic_cli",
    covered_consumers: ["hoskinson/agentic_cli"],
    pins: [
      {
        module_path: "libs/mars",
        module_name: "hoskinson/agentic_mars",
        exact_version: "1.1.0",
        digest_sha256: sha1,
      },
    ],
  }
  match
    validate_consumer_module_pins(
      partial,
      resolved,
      used_silverfire_modules=["hoskinson/agentic_mars", "hoskinson/agentic_evidence"],
    ) {
    Ok(_) => fail("partial pin manifest missing evidence must fail closed")
    Err(e) => {
      assert_true(e.contains("missing-consumer-pin"))
      assert_true(e.contains("hoskinson/agentic_evidence"))
    }
  }
  match validate_consumer_pin_manifests_complete([partial], resolved, usages) {
    Ok(_) => fail("incomplete manifest list must fail closed")
    Err(e) => {
      assert_true(e.contains("missing-consumer-pin"))
      assert_true(e.contains("hoskinson/agentic_evidence"))
    }
  }

  // W2-13 fu Negative control 1 (Astra rename attack): renaming incomplete CLI manifest to
  // "unrelated-consumer" while keeping a second manifest covering overlapping pins MUST fail closed!
  let renamed_unrelated : ConsumerPinManifest = {
    consumer_name: "unrelated-consumer",
    covered_consumers: ["unrelated-consumer"],
    pins: [
      {
        module_path: "libs/mars",
        module_name: "hoskinson/agentic_mars",
        exact_version: "1.1.0",
        digest_sha256: sha1,
      },
    ],
  }
  let cache_only : ConsumerPinManifest = {
    consumer_name: "hoskinson/agentic_cache",
    covered_consumers: ["hoskinson/agentic_cache"],
    pins: [
      {
        module_path: "libs/mars",
        module_name: "hoskinson/agentic_mars",
        exact_version: "1.1.0",
        digest_sha256: sha1,
      },
      {
        module_path: "libs/evidence",
        module_name: "hoskinson/agentic_evidence",
        exact_version: "0.1.0",
        digest_sha256: sha2,
      },
    ],
  }
  match
    validate_consumer_pin_manifests_complete(
      [renamed_unrelated, cache_only],
      resolved,
      usages,
    ) {
    Ok(_) => fail("renamed unrelated manifest must fail closed")
    Err(e) => assert_true(e.contains("unrecognized-consumer-manifest"))
  }

  // W2-13 fu Negative control 2 (missing consumer with overlapping pins):
  // cache_only pins BOTH mars and evidence, yet omits hoskinson/agentic_cli -> MUST fail closed with uncovered-consumer!
  match validate_consumer_pin_manifests_complete([cache_only], resolved, usages) {
    Ok(_) => fail("omitting a discovered consumer must fail closed even when pins overlap")
    Err(e) => {
      assert_true(e.contains("uncovered-consumer"))
      assert_true(e.contains("hoskinson/agentic_cli"))
    }
  }

  // W2-13 fu Negative control 3 (unbound aggregate name without covered_consumers):
  // "selune-consumers" without explicit covered_consumers -> MUST fail closed!
  let unbound_agg : ConsumerPinManifest = {
    consumer_name: "selune-consumers",
    covered_consumers: ["selune-consumers"],
    pins: [
      {
        module_path: "libs/mars",
        module_name: "hoskinson/agentic_mars",
        exact_version: "1.1.0",
        digest_sha256: sha1,
      },
      {
        module_path: "libs/evidence",
        module_name: "hoskinson/agentic_evidence",
        exact_version: "0.1.0",
        digest_sha256: sha2,
      },
    ],
  }
  match validate_consumer_pin_manifests_complete([unbound_agg], resolved, usages) {
    Ok(_) => fail("unbound aggregate manifest without covered_consumers must fail closed")
    Err(e) => assert_true(e.contains("unrecognized-consumer-manifest"))
  }

  // W2-13 fu Positive control 1: per-consumer manifests explicitly covering EVERY discovered consumer -> PASSES!
  let cli_full : ConsumerPinManifest = {
    consumer_name: "hoskinson/agentic_cli",
    covered_consumers: ["hoskinson/agentic_cli"],
    pins: [
      {
        module_path: "libs/mars",
        module_name: "hoskinson/agentic_mars",
        exact_version: "1.1.0",
        digest_sha256: sha1,
      },
      {
        module_path: "libs/evidence",
        module_name: "hoskinson/agentic_evidence",
        exact_version: "0.1.0",
        digest_sha256: sha2,
      },
    ],
  }
  match
    validate_consumer_pin_manifests_complete(
      [cli_full, cache_only],
      resolved,
      usages,
    ) {
    Ok(_) => ()
    Err(e) => fail("expected complete per-consumer manifests to pass: " + e)
  }

  // W2-13 fu Positive control 2: explicitly bound aggregate manifest listing EVERY discovered consumer -> PASSES!
  let complete : ConsumerPinManifest = {
    consumer_name: "selune-consumers",
    covered_consumers: ["hoskinson/agentic_cache", "hoskinson/agentic_cli"],
    pins: [
      {
        module_path: "libs/mars",
        module_name: "hoskinson/agentic_mars",
        exact_version: "1.1.0",
        digest_sha256: sha1,
      },
      {
        module_path: "libs/evidence",
        module_name: "hoskinson/agentic_evidence",
        exact_version: "0.1.0",
        digest_sha256: sha2,
      },
    ],
  }
  match validate_consumer_pin_manifests_complete([complete], resolved, usages) {
    Ok(_) => ()
    Err(e) => fail("expected explicitly bound aggregate consumer manifest to pass: " + e)
  }
}

///|
test "W4-07 (Q12-20): domain pack validation rejects AArch64 > L1 and AArch64 rewrite lane separately, and accepts honest x86_64 L2 + aarch64 L1 lanes" {
  // (a) L2 evidence kind with compatible_lanes: ["jasmin-aarch64"] -> MUST REJECT with Q12-20[aarch64-level-cap-exceeded]!
  let bad_l2_arm64 =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "bad-arm64-l2",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "evidence_kinds": [
    #|    {
    #|      "name": "x-ecdsa.stage5-ec",
    #|      "backend": "easycrypt",
    #|      "level": "L2",
    #|      "compatible_lanes": ["jasmin-aarch64"]
    #|    }
    #|  ]
    #|}
  match parse_and_validate_domain_pack_json(bad_l2_arm64) {
    Ok(_) => fail("expected L2 evidence kind with compatible_lanes=[\"jasmin-aarch64\"] to fail Q12-20")
    Err(e) => assert_true(e.contains("Q12-20[aarch64-level-cap-exceeded]"))
  }

  // (b) Enabled aarch64 L1 jasmin_lanes entry with lane_id: "rewrite" -> MUST REJECT with Q12-20[aarch64-rewrite-lane-forbidden]!
  let bad_rw_arm64 =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "bad-arm64-rw",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "jasmin_lanes": [
    #|    {
    #|      "lane_id": "rewrite",
    #|      "arch": "aarch64",
    #|      "max_level": "L1",
    #|      "enabled": true,
    #|      "rewrite_lane_enabled": false
    #|    }
    #|  ]
    #|}
  match parse_and_validate_domain_pack_json(bad_rw_arm64) {
    Ok(_) => fail("expected aarch64 L1 jasmin_lanes entry with lane_id=\"rewrite\" to fail Q12-20")
    Err(e) => assert_true(e.contains("Q12-20[aarch64-rewrite-lane-forbidden]"))
  }

  // (c) Positive: honest x86_64 L2 rewrite lane + aarch64 L1 non-rewrite lane -> PASS!
  let ok_pack =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "honest-jasmin-pack",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "jasmin_lanes": [
    #|    {
    #|      "lane_id": "jasmin-x86_64-rewrite",
    #|      "arch": "x86_64",
    #|      "max_level": "L2",
    #|      "rewrite_lane_enabled": true
    #|    },
    #|    {
    #|      "lane_id": "jasmin-aarch64-l1",
    #|      "arch": "aarch64",
    #|      "max_level": "L1",
    #|      "rewrite_lane_enabled": false
    #|    }
    #|  ]
    #|}
  match parse_and_validate_domain_pack_json(ok_pack) {
    Ok(_) => ()
    Err(e) => fail("expected honest x86_64 L2 + aarch64 L1 jasmin_lanes pack to pass: " + e)
  }
}

///|
test "W4-07 r3 (Q12-20): reject targets aarch64 ceiling=L2, rewrite_lanes contradictory enabled=false+rewrite_lane_enabled=true, all level aliases, and non-aarch64 contradictory flags" {
  // Astra reproducer 1: targets: [{"arch": "aarch64", "ceiling": "L2"}]
  let bad_ceiling =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "bad-ceiling",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "targets": [
    #|    { "arch": "aarch64", "ceiling": "L2" }
    #|  ]
    #|}
  match parse_and_validate_domain_pack_json(bad_ceiling) {
    Ok(_) => fail("expected targets aarch64 ceiling=L2 to fail Q12-20")
    Err(e) => assert_true(e.contains("Q12-20[aarch64-level-cap-exceeded]"))
  }

  // Astra reproducer 2: rewrite_lanes: [{"arch":"aarch64","level":"L1","enabled":false,"rewrite_lane_enabled":true}]
  let bad_contra_arm64 =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "bad-contra-arm64",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "rewrite_lanes": [
    #|    { "arch": "aarch64", "level": "L1", "enabled": false, "rewrite_lane_enabled": true }
    #|  ]
    #|}
  match parse_and_validate_domain_pack_json(bad_contra_arm64) {
    Ok(_) =>
      fail(
        "expected rewrite_lanes aarch64 enabled=false + rewrite_lane_enabled=true to fail Q12-20",
      )
    Err(e) => assert_true(e.contains("Q12-20[aarch64-rewrite-lane-forbidden]"))
  }

  // All additional level field aliases (max_assurance_level, level_cap, cap, min_level) even with enabled=false
  let level_alias_cases : Array[String] = [
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"alias-1\",\"version\":\"1.0.0\",\"license\":\"Apache-2.0\",\"targets\":[{\"arch\":\"aarch64\",\"max_assurance_level\":\"L2\",\"enabled\":false}]}",
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"alias-2\",\"version\":\"1.0.0\",\"license\":\"Apache-2.0\",\"lanes\":[{\"arch\":\"aarch64\",\"level_cap\":\"L2\",\"enabled\":false}]}",
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"alias-3\",\"version\":\"1.0.0\",\"license\":\"Apache-2.0\",\"architectures\":[{\"arch\":\"aarch64\",\"cap\":\"L3\"}]}",
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"alias-4\",\"version\":\"1.0.0\",\"license\":\"Apache-2.0\",\"stages\":[{\"arch\":\"aarch64\",\"min_level\":\"L2\"}]}",
  ]
  for raw in level_alias_cases {
    match parse_and_validate_domain_pack_json(raw) {
      Ok(_) => fail("expected aarch64 > L1 alias case to fail Q12-20: " + raw)
      Err(e) => assert_true(e.contains("Q12-20[aarch64-level-cap-exceeded]"))
    }
  }

  // Disabled aarch64 entry with rewrite_enabled=true -> REJECT with Q12-20[aarch64-rewrite-lane-forbidden]
  let bad_rw_en =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "bad-rw-en",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "jasmin_lanes": [
    #|    { "arch": "aarch64", "level": "L1", "enabled": false, "rewrite_enabled": true }
    #|  ]
    #|}
  match parse_and_validate_domain_pack_json(bad_rw_en) {
    Ok(_) => fail("expected aarch64 rewrite_enabled=true to fail Q12-20")
    Err(e) => assert_true(e.contains("Q12-20[aarch64-rewrite-lane-forbidden]"))
  }

  // Non-AArch64 contradictory flags (enabled=false && rewrite_lane_enabled=true) -> REJECT with Q12-20[contradictory-lane-flags]
  let bad_contra_x64 =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "bad-contra-x64",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "rewrite_lanes": [
    #|    { "arch": "x86_64", "level": "L1", "enabled": false, "rewrite_lane_enabled": true }
    #|  ]
    #|}
  match parse_and_validate_domain_pack_json(bad_contra_x64) {
    Ok(_) => fail("expected x86_64 contradictory flags to fail Q12-20")
    Err(e) => assert_true(e.contains("Q12-20[contradictory-lane-flags]"))
  }

  // Non-AArch64 rewrite_lanes enabled=true && rewrite_lane_enabled=false -> REJECT with Q12-20[contradictory-lane-flags]
  let bad_contra_x64_2 =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "bad-contra-x64-2",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "rewrite_lanes": [
    #|    { "arch": "x86_64", "level": "L1", "enabled": true, "rewrite_lane_enabled": false }
    #|  ]
    #|}
  match parse_and_validate_domain_pack_json(bad_contra_x64_2) {
    Ok(_) => fail("expected x86_64 rewrite_lanes enabled=true + rewrite_lane_enabled=false to fail Q12-20")
    Err(e) => assert_true(e.contains("Q12-20[contradictory-lane-flags]"))
  }
}

///|
test "W4-07 fu: mars domain_packs delegates to shared @ev strict boolean flag decoder (string vs boolean parity)" {
  // Astra exact probe: rewrite_lane_enabled="true" -> Q12-20[malformed-lane-flag]
  let probe_str_true =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "w407-fu-parity",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "rewrite_lanes": [
    #|    { "arch": "aarch64", "level": "L1", "enabled": false, "rewrite_lane_enabled": "true" }
    #|  ]
    #|}
  match parse_and_validate_domain_pack_json(probe_str_true) {
    Ok(_) => fail("expected string rewrite_lane_enabled=\"true\" to fail")
    Err(e) => assert_true(e.contains("Q12-20[malformed-lane-flag]"))
  }

  // String "false" on rewrite_lane_enabled -> Q12-20[malformed-lane-flag]
  let probe_str_false =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "w407-fu-parity",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "rewrite_lanes": [
    #|    { "arch": "aarch64", "level": "L1", "enabled": false, "rewrite_lane_enabled": "false" }
    #|  ]
    #|}
  match parse_and_validate_domain_pack_json(probe_str_false) {
    Ok(_) => fail("expected string rewrite_lane_enabled=\"false\" to fail")
    Err(e) => assert_true(e.contains("Q12-20[malformed-lane-flag]"))
  }

  // String "false" / "true" on enabled -> Q12-20[malformed-lane-flag]
  for raw in [
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"w407-fu-e1\",\"version\":\"1.0.0\",\"license\":\"Apache-2.0\",\"rewrite_lanes\":[{\"arch\":\"aarch64\",\"level\":\"L1\",\"enabled\":\"false\",\"rewrite_lane_enabled\":false}]}",
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"w407-fu-e2\",\"version\":\"1.0.0\",\"license\":\"Apache-2.0\",\"rewrite_lanes\":[{\"arch\":\"aarch64\",\"level\":\"L1\",\"enabled\":\"true\",\"rewrite_lane_enabled\":false}]}",
  ] {
    match parse_and_validate_domain_pack_json(raw) {
      Ok(_) => fail("expected string enabled flag to fail: " + raw)
      Err(e) => assert_true(e.contains("Q12-20[malformed-lane-flag]"))
    }
  }

  // Boolean true -> Q12-20[aarch64-rewrite-lane-forbidden]
  let probe_bool_true =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "w407-fu-parity",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "rewrite_lanes": [
    #|    { "arch": "aarch64", "level": "L1", "enabled": false, "rewrite_lane_enabled": true }
    #|  ]
    #|}
  match parse_and_validate_domain_pack_json(probe_bool_true) {
    Ok(_) => fail("expected boolean rewrite_lane_enabled=true to fail")
    Err(e) => assert_true(e.contains("Q12-20[aarch64-rewrite-lane-forbidden]"))
  }

  // Boolean false on both enabled and rewrite_lane_enabled -> admitted
  let probe_bool_false =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "w407-fu-parity",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "rewrite_lanes": [
    #|    { "arch": "aarch64", "level": "L1", "enabled": false, "rewrite_lane_enabled": false }
    #|  ]
    #|}
  match parse_and_validate_domain_pack_json(probe_bool_false) {
    Ok(_) => ()
    Err(e) => fail("expected boolean false flags to pass, got: " + e)
  }
}
