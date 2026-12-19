///|
/// Multicore cryptographic verification domain-pack descriptor (`silverfire-domain-pack/1`)
/// for `libs/silverfire_mt` (`Q10-11`). Preserves 100% `WD-ABI-001`, `WD-CAG-004`,
/// and `WD-MANIFEST-001` invariants (zero `FixedArray` or `.unsafe_*` exports).

///|
pub const SFMT_CRYPTO_DOMAIN_PACK_SCHEMA : String = "silverfire-domain-pack/1"

///|
pub const SFMT_CRYPTO_DOMAIN_PACK_NAME : String = "selune-crypto-mt"

///|
pub const SFMT_CRYPTO_ECDSA_ASSUMPTION_FIELD : String = "x-ecdsa.assumption"

///|
/// Emit the `silverfire-domain-pack/1` JSON record registering multicore ECDSA/Schnorr
/// verification gates, `x-ecdsa.assumption`, and `WD-ABI-001` / `WD-MANIFEST-001` checks.
pub fn sfmt_crypto_domain_pack_json() -> String {
  let s =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "selune-crypto-mt",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "evidence_kinds": [
    #|    {
    #|      "name": "x-ecdsa.mt-parity",
    #|      "backend": "differential-test",
    #|      "level": "L0",
    #|      "compatible_lanes": ["sim-parity", "oracle-replay"]
    #|    },
    #|    {
    #|      "name": "x-ecdsa.mt-cbmc",
    #|      "backend": "cbmc",
    #|      "level": "L1",
    #|      "compatible_lanes": ["cbmc"]
    #|    }
    #|  ],
    #|  "gates": [
    #|    {
    #|      "gate_id": "CAG-MT-01",
    #|      "description": "SFMT isolated-heap clone3 worker deterministic serial parity gate",
    #|      "backend": "differential-test",
    #|      "lattice_floor": "L0",
    #|      "required_evidence_kinds": ["x-ecdsa.mt-parity"]
    #|    },
    #|    {
    #|      "gate_id": "CAG-MT-02",
    #|      "description": "CBMC verification of sfmt_pool.c framing and bounds",
    #|      "backend": "cbmc",
    #|      "lattice_floor": "L1",
    #|      "required_evidence_kinds": ["x-ecdsa.mt-cbmc"]
    #|    }
    #|  ],
    #|  "ext_fields": [
    #|    {
    #|      "name": "x-ecdsa.assumption",
    #|      "type": "enum(A1|A2|A3|A4|A5)",
    #|      "checking_effect": "trust-assumption-binding",
    #|      "allowed_blocks": ["assumption"],
    #|      "description": "Registers ECDSA assumption class A1..A5 for multicore crypto verification (Q10-11)"
    #|    }
    #|  ],
    #|  "trust_assumption_rules": [
    #|    {
    #|      "rule_id": "CRYPTO-MT-A5-FAULT",
    #|      "assumption_tag": "A5",
    #|      "ext_field": "x-ecdsa.assumption",
    #|      "ext_value": "A5",
    #|      "id_prefixes": ["A5"],
    #|      "id_substrings": ["SingleFaultSelfVerify"],
    #|      "target_id_substrings": ["SelfVerify", "FaultInjection"],
    #|      "diagnostic_code": "MARS-E065",
    #|      "message": "multicore self-verify / fault-injection row requires GIVEN A5 single-fault assumption",
    #|      "hint": "add GIVEN A5_SingleFaultSelfVerify"
    #|    }
    #|  ],
    #|  "warden_checks": [
    #|    {
    #|      "check_id": "WD-ABI-001",
    #|      "category": "crypto-abi",
    #|      "severity": "HIGH",
    #|      "description": "SF_ABI_VERSION and SFMT header parity",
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
    #|      "control_id": "NC-MT-FORGED-VERDICT",
    #|      "target_gate": "CAG-MT-01",
    #|      "expected_outcome": "failed",
    #|      "description": "Forged worker OK verdict rejected by FullReverify/SpotCheckEvery host policy"
    #|    }
    #|  ]
    #|}
  s
}
