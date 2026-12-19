///|
/// Selune Crypto Domain Pack (`silverfire-domain-pack/1`) registration owned by
/// the crypto/CT domain layer (`Q10-11`), keeping `libs/mars` core completely
/// decoupled from cryptography.

///|
pub const SELUNE_CRYPTO_DOMAIN_PACK_SCHEMA : String = "silverfire-domain-pack/1"

///|
pub const SELUNE_CRYPTO_DOMAIN_PACK_NAME : String = "selune-crypto"

///|
pub const SELUNE_CRYPTO_DOMAIN_PACK_VERSION : String = "1.0.0"

///|
pub const SELUNE_CRYPTO_ECDSA_ASSUMPTION_FIELD : String = "x-ecdsa.assumption"

///|
pub const SELUNE_CRYPTO_ECDSA_ASSUMPTION_TYPE : String = "enum(A1|A2|A3|A4|A5)"

///|
pub const SELUNE_CRYPTO_ECDSA_ASSUMPTION_EFFECT : String = "trust-assumption-binding"

///|
/// Return the canonical `silverfire-domain-pack/1` JSON descriptor for the Selune
/// cryptographic domain pack (`Q10-11`), registering `x-ecdsa.assumption`,
/// `A4`/`A5` TrustAssumption rules, CAG gates, crypto evidence kinds (`<= L2`),
/// crypto Warden checks, and negative controls.
pub fn selune_crypto_domain_pack_json() -> String {
  let s =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "selune-crypto",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "evidence_kinds": [
    #|    {
    #|      "name": "x-ecdsa.ct-receipt",
    #|      "backend": "dudect",
    #|      "level": "L0",
    #|      "compatible_lanes": ["ct-receipt", "dudect"]
    #|    },
    #|    {
    #|      "name": "x-ecdsa.dudect",
    #|      "backend": "dudect",
    #|      "level": "L0",
    #|      "compatible_lanes": ["ct-receipt", "dudect"]
    #|    },
    #|    {
    #|      "name": "x-ecdsa.lean4",
    #|      "backend": "lean_bv_decide",
    #|      "level": "L2",
    #|      "compatible_lanes": ["lean4", "lean_bv_decide"]
    #|    },
    #|    {
    #|      "name": "x-ecdsa.llvm-ct",
    #|      "backend": "llvm_ct_smt",
    #|      "level": "L1",
    #|      "compatible_lanes": ["llvm-ct-smt", "llvm_ct_smt"]
    #|    },
    #|    {
    #|      "name": "x-ecdsa.cbmc",
    #|      "backend": "cbmc",
    #|      "level": "L1",
    #|      "compatible_lanes": ["cbmc"]
    #|    },
    #|    {
    #|      "name": "x-ecdsa.cryptoline",
    #|      "backend": "cryptoline",
    #|      "level": "L1",
    #|      "compatible_lanes": ["cryptoline"]
    #|    },
    #|    {
    #|      "name": "x-ecdsa.binsec-rel",
    #|      "backend": "binsec_rel",
    #|      "level": "L1",
    #|      "compatible_lanes": ["binsec", "binsec_rel"]
    #|    },
    #|    {
    #|      "name": "x-ecdsa.saw",
    #|      "backend": "saw",
    #|      "level": "L1",
    #|      "compatible_lanes": ["saw"]
    #|    },
    #|    {
    #|      "name": "x-ecdsa.mt-parity",
    #|      "backend": "differential-test",
    #|      "level": "L0",
    #|      "compatible_lanes": ["sim-parity", "oracle-replay"]
    #|    }
    #|  ],
    #|  "gates": [
    #|    {
    #|      "gate_id": "CAG-01",
    #|      "description": "Constant-time field and curve bitvector equivalence (Lean bv_decide)",
    #|      "backend": "lean_bv_decide",
    #|      "lattice_floor": "L2",
    #|      "required_evidence_kinds": ["x-ecdsa.lean4"]
    #|    },
    #|    {
    #|      "gate_id": "CAG-04",
    #|      "description": "Empirical dudect Welch t-test and linked objdump constant-time gate",
    #|      "backend": "dudect",
    #|      "lattice_floor": "L0",
    #|      "required_evidence_kinds": ["x-ecdsa.ct-receipt", "x-ecdsa.dudect"]
    #|    },
    #|    {
    #|      "gate_id": "CAG-05",
    #|      "description": "LLVM-IR relational constant-time SMT check",
    #|      "backend": "llvm_ct_smt",
    #|      "lattice_floor": "L1",
    #|      "required_evidence_kinds": ["x-ecdsa.llvm-ct"]
    #|    },
    #|    {
    #|      "gate_id": "CAG-12",
    #|      "description": "CBMC memory and arithmetic safety for native crypto C shims",
    #|      "backend": "cbmc",
    #|      "lattice_floor": "L1",
    #|      "required_evidence_kinds": ["x-ecdsa.cbmc"]
    #|    },
    #|    {
    #|      "gate_id": "CAG-18",
    #|      "description": "Multicore isolated worker deterministic serial parity gate",
    #|      "backend": "differential-test",
    #|      "lattice_floor": "L0",
    #|      "required_evidence_kinds": ["x-ecdsa.mt-parity"]
    #|    },
    #|    {
    #|      "gate_id": "CAG-24",
    #|      "description": "Quint bounded protocol exploration for custody and multicore state machines",
    #|      "backend": "quint",
    #|      "lattice_floor": "L1",
    #|      "required_evidence_kinds": []
    #|    },
    #|    {
    #|      "gate_id": "CAG-36",
    #|      "description": "Post-signing self-verify and single-fault detection test gate",
    #|      "backend": "unit-test",
    #|      "lattice_floor": "L0",
    #|      "required_evidence_kinds": []
    #|    }
    #|  ],
    #|  "ext_fields": [
    #|    {
    #|      "name": "x-ecdsa.assumption",
    #|      "type": "enum(A1|A2|A3|A4|A5)",
    #|      "checking_effect": "trust-assumption-binding",
    #|      "allowed_blocks": ["assumption"],
    #|      "description": "Binds a cryptographic TrustAssumption block to ECDSA/CT assumption classes A1..A5 (Q10-11)"
    #|    },
    #|    {
    #|      "name": "x-cag.gate",
    #|      "type": "string",
    #|      "checking_effect": "gate-filter",
    #|      "allowed_blocks": ["requirement", "statement", "evidence"],
    #|      "description": "Maps a cryptographic obligation to a CAG-01..CAG-36 hard gate"
    #|    },
    #|    {
    #|      "name": "x-ecdsa.targets",
    #|      "type": "string",
    #|      "checking_effect": "informational",
    #|      "allowed_blocks": ["requirement", "statement", "evidence"],
    #|      "description": "Target compilation backends covered by a crypto obligation"
    #|    },
    #|    {
    #|      "name": "x-ecdsa.crypto_q2",
    #|      "type": "string",
    #|      "checking_effect": "informational",
    #|      "allowed_blocks": ["requirement", "statement"],
    #|      "description": "Crypto assurance cross-reference tag"
    #|    },
    #|    {
    #|      "name": "x-curve-params.sha256",
    #|      "type": "sha256",
    #|      "checking_effect": "pin-digest",
    #|      "allowed_blocks": ["requirement", "statement", "evidence"],
    #|      "description": "SHA-256 pin of elliptic-curve parameter vector fixture"
    #|    },
    #|    {
    #|      "name": "x-safegcd.fallback",
    #|      "type": "string",
    #|      "checking_effect": "informational",
    #|      "allowed_blocks": ["requirement", "statement"],
    #|      "description": "SafeGCD30 constant-time inversion fallback annotation"
    #|    }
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
    #|  ],
    #|  "warden_checks": [
    #|    {
    #|      "check_id": "WD-CAG-001",
    #|      "category": "crypto-checklist",
    #|      "severity": "HIGH",
    #|      "description": "36-gate cryptographic assurance checklist JSON presence and schema",
    #|      "disables_core_check": false
    #|    },
    #|    {
    #|      "check_id": "WD-CAG-004",
    #|      "category": "crypto-api-safety",
    #|      "severity": "HIGH",
    #|      "description": "Zero unchecked raw FixedArray or .unsafe_get/.unsafe_set in public crypto API",
    #|      "disables_core_check": false
    #|    },
    #|    {
    #|      "check_id": "WD-ABI-001",
    #|      "category": "crypto-abi",
    #|      "severity": "HIGH",
    #|      "description": "SF_ABI_VERSION and SFMT binary framing header parity",
    #|      "disables_core_check": false
    #|    },
    #|    {
    #|      "check_id": "WD-MANIFEST-001",
    #|      "category": "crypto-manifest",
    #|      "severity": "HIGH",
    #|      "description": "Versioned primitive manifest inventory completeness",
    #|      "disables_core_check": false
    #|    }
    #|  ],
    #|  "negative_controls": [
    #|    {
    #|      "control_id": "NC-CT-LEAKY-BRANCH",
    #|      "target_gate": "CAG-04",
    #|      "expected_outcome": "failed",
    #|      "description": "Secret-dependent branch mutant must fail dudect Welch t-test and objdump scan"
    #|    },
    #|    {
    #|      "control_id": "NC-BV-BROKEN-MASK",
    #|      "target_gate": "CAG-01",
    #|      "expected_outcome": "disproved",
    #|      "description": "Broken ct_select mask mutant must be disproved by lean_bv_decide"
    #|    },
    #|    {
    #|      "control_id": "NC-MT-FAULT-SLOT",
    #|      "target_gate": "CAG-18",
    #|      "expected_outcome": "failed",
    #|      "description": "Forged worker verdict slot must fail host spot-check / serial parity"
    #|    }
    #|  ]
    #|}
  s
}
