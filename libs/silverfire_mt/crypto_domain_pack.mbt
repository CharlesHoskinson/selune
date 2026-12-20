///|
/// Multicore cryptographic verification domain-pack descriptor (`silverfire-domain-pack/1`)
/// for `libs/silverfire_mt` (`Q10-11`, `Q14-07`). Preserves 100% `WD-ABI-001`,
/// `WD-CAG-004`, and `WD-MANIFEST-001` invariants (zero `FixedArray` or `.unsafe_*` exports).

///|
pub const SFMT_CRYPTO_DOMAIN_PACK_SCHEMA : String = "silverfire-domain-pack/1"

///|
pub const SFMT_CRYPTO_DOMAIN_PACK_NAME : String = "selune-crypto-mt"

///|
pub const SFMT_CRYPTO_ECDSA_ASSUMPTION_FIELD : String = "x-ecdsa.assumption"

///|
/// Canonical 6-stage crypto pipeline stage checkpoints (`Q14-07`):
/// `stage-1`, `stage-2`, `stage-3`, `stage-4a`, `stage-4b`, `stage-5`, `stage-6`.
pub fn sfmt_crypto_pipeline_stage_ids() -> Array[String] {
  [
    "stage-1", "stage-2", "stage-3", "stage-4a", "stage-4b", "stage-5", "stage-6",
  ]
}

///|
/// Emit the `silverfire-domain-pack/1` JSON record registering multicore ECDSA/Schnorr
/// verification gates, the complete 6-stage crypto pipeline wireup (`Q14-07`),
/// `x-ecdsa.assumption`, and `WD-ABI-001` / `WD-MANIFEST-001` checks.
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
    #|    },
    #|    {
    #|      "name": "x-ecdsa.mt-stage3-prove",
    #|      "backend": "moon_prove",
    #|      "level": "L2",
    #|      "compatible_lanes": ["moon-prove"]
    #|    },
    #|    {
    #|      "name": "x-ecdsa.mt-stage5-ec",
    #|      "backend": "easycrypt",
    #|      "level": "L2",
    #|      "compatible_lanes": ["easycrypt", "jasmin2ec"]
    #|    },
    #|    {
    #|      "name": "x-ecdsa.mt-stage6-bench",
    #|      "backend": "benchmark",
    #|      "level": "L0",
    #|      "compatible_lanes": ["dual-host-scaling", "benchmark"]
    #|    }
    #|  ],
    #|  "gates": [
    #|    {
    #|      "gate_id": "CAG-MT-01",
    #|      "description": "Stage 1: SFMT isolated-heap clone3 worker deterministic serial parity prototype gate",
    #|      "backend": "differential-test",
    #|      "lattice_floor": "L0",
    #|      "required_evidence_kinds": ["x-ecdsa.mt-parity"]
    #|    },
    #|    {
    #|      "gate_id": "CAG-MT-02",
    #|      "description": "Stage 2: CBMC verification of sfmt_pool.c framing and bounds",
    #|      "backend": "cbmc",
    #|      "lattice_floor": "L1",
    #|      "required_evidence_kinds": ["x-ecdsa.mt-cbmc"]
    #|    },
    #|    {
    #|      "gate_id": "CAG-MT-03",
    #|      "description": "Stage 3: Dual-prelude MoonBit specification and invariant proof gate",
    #|      "backend": "moon_prove",
    #|      "lattice_floor": "L2",
    #|      "required_evidence_kinds": ["x-ecdsa.mt-stage3-prove"]
    #|    },
    #|    {
    #|      "gate_id": "CAG-MT-04A",
    #|      "description": "Stage 4a: Hill-climb functional correctness gate (no speed comparison)",
    #|      "backend": "moon_prove",
    #|      "lattice_floor": "L2",
    #|      "required_evidence_kinds": ["x-ecdsa.mt-stage3-prove"]
    #|    },
    #|    {
    #|      "gate_id": "CAG-MT-04B",
    #|      "description": "Stage 4b: ABBA performance selection gate preserving Stage 4a soundness",
    #|      "backend": "benchmark",
    #|      "lattice_floor": "L0",
    #|      "required_evidence_kinds": ["x-ecdsa.mt-stage6-bench"]
    #|    },
    #|    {
    #|      "gate_id": "CAG-MT-05",
    #|      "description": "Stage 5: Jasmin x86-64 lowering and EasyCrypt functional equivalence gate",
    #|      "backend": "easycrypt",
    #|      "lattice_floor": "L2",
    #|      "required_evidence_kinds": ["x-ecdsa.mt-stage5-ec"]
    #|    },
    #|    {
    #|      "gate_id": "CAG-MT-06",
    #|      "description": "Stage 6: Budgeted rewrite search and multicore scaling verification gate",
    #|      "backend": "benchmark",
    #|      "lattice_floor": "L0",
    #|      "required_evidence_kinds": ["x-ecdsa.mt-stage6-bench"]
    #|    }
    #|  ],
    #|  "pipeline_stages": [
    #|    {
    #|      "stage_id": "stage-1",
    #|      "gate_id": "CAG-MT-01",
    #|      "backend": "differential-test",
    #|      "lattice_floor": "L0",
    #|      "parent_stage": "run-open",
    #|      "required": true
    #|    },
    #|    {
    #|      "stage_id": "stage-2",
    #|      "gate_id": "CAG-MT-02",
    #|      "backend": "cbmc",
    #|      "lattice_floor": "L1",
    #|      "parent_stage": "stage-1",
    #|      "required": true
    #|    },
    #|    {
    #|      "stage_id": "stage-3",
    #|      "gate_id": "CAG-MT-03",
    #|      "backend": "moon_prove",
    #|      "lattice_floor": "L2",
    #|      "parent_stage": "stage-2",
    #|      "required": true
    #|    },
    #|    {
    #|      "stage_id": "stage-4a",
    #|      "gate_id": "CAG-MT-04A",
    #|      "backend": "moon_prove",
    #|      "lattice_floor": "L2",
    #|      "parent_stage": "stage-3",
    #|      "required": true
    #|    },
    #|    {
    #|      "stage_id": "stage-4b",
    #|      "gate_id": "CAG-MT-04B",
    #|      "backend": "benchmark",
    #|      "lattice_floor": "L0",
    #|      "parent_stage": "stage-4a",
    #|      "required": true
    #|    },
    #|    {
    #|      "stage_id": "stage-5",
    #|      "gate_id": "CAG-MT-05",
    #|      "backend": "easycrypt",
    #|      "lattice_floor": "L2",
    #|      "parent_stage": "stage-4b",
    #|      "required": true
    #|    },
    #|    {
    #|      "stage_id": "stage-6",
    #|      "gate_id": "CAG-MT-06",
    #|      "backend": "benchmark",
    #|      "lattice_floor": "L0",
    #|      "parent_stage": "stage-5",
    #|      "required": true
    #|    }
    #|  ],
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
    #|    },
    #|    {
    #|      "control_id": "NC-MT-OMIT-STAGE-4B",
    #|      "target_gate": "CAG-MT-04B",
    #|      "expected_outcome": "failed",
    #|      "description": "Crypto pack release chain omitting stage-4b is rejected by Q14-07 incomplete-stage-chain check"
    #|    },
    #|    {
    #|      "control_id": "NC-MT-OMIT-STAGE-6",
    #|      "target_gate": "CAG-MT-06",
    #|      "expected_outcome": "failed",
    #|      "description": "Crypto pack release chain omitting stage-6 is rejected by Q14-07 incomplete-stage-chain check"
    #|    }
    #|  ]
    #|}
  s
}
