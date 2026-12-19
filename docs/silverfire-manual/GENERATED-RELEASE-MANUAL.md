# Silverfire v1.0.0 Platform Gates — Generated Release Manual

> Generated deterministically by Silverfire manual generator (`Q14-16`) from resolved source anchors and verified `ReceiptV2` bytes on tree `48f29a350e97422f970f8ea41545cc1a38c01d8a` (`1.0.0`). Do not hand-edit counts, verdicts, or levels.

## Verified Source Anchors

<!-- sf-anchor id="ANCHOR-Q09-REGISTRY" path="libs/warden/q09_registry.mbt" line="118" symbol="WardenCheckRegistry" sha256="0f614b65eb86f50c10ea95eb2d825d937357eb17d2a4be0a02fa8391bbbb76ea" -->
- **`ANCHOR-Q09-REGISTRY`**: Unified Warden check registry (Q09-01..Q09-08) — [`libs/warden/q09_registry.mbt:118`](../../libs/warden/q09_registry.mbt#L118-L118) (`WardenCheckRegistry`)
<!-- sf-anchor id="ANCHOR-Q09-PROOF" path="libs/warden/proofs/kernel.mbt" line="16" symbol="q09_pack_can_disable_check" sha256="51a698087eb7c4ec579ac51876ae9906d53f5183ad9cd54d1628daabce2003b8" -->
- **`ANCHOR-Q09-PROOF`**: Dual-prelude proved core-check disable immunity kernel (Q09-02) — [`libs/warden/proofs/kernel.mbt:16`](../../libs/warden/proofs/kernel.mbt#L16-L16) (`q09_pack_can_disable_check`)
<!-- sf-anchor id="ANCHOR-Q06-INTERFACE" path="libs/runtime/replay_verifier.mbt" line="43" symbol="ReplayVerifier" sha256="15af9ec7680cb3d8e915401540854730aba6d05edc92e21b44267df82c0d7c38" -->
- **`ANCHOR-Q06-INTERFACE`**: Core ReplayVerifier interface outside DBOS (Q06-09) — [`libs/runtime/replay_verifier.mbt:43`](../../libs/runtime/replay_verifier.mbt#L43-L43) (`ReplayVerifier`)
<!-- sf-anchor id="ANCHOR-Q06-DBOS" path="libs/adapter/dbos/dbos_replay.mbt" line="33" symbol="DbosReplayAdapter" sha256="d482eab699586c4e309c3398c7441ae8c5b56307dfecb505bcbc093944dcb967" -->
- **`ANCHOR-Q06-DBOS`**: In-tree DBOS ReplayVerifier adapter under libs/adapter/dbos (Q06-08, Q06-09) — [`libs/adapter/dbos/dbos_replay.mbt:33`](../../libs/adapter/dbos/dbos_replay.mbt#L33-L33) (`DbosReplayAdapter`)
<!-- sf-anchor id="ANCHOR-Q14-MANUAL" path="libs/validate/manual_gate.mbt" line="217" symbol="generate_release_manual" sha256="9c7b349d7eaaea00608a1bf9a4c7f435554102705aff6a33296788ee9d1bd465" -->
- **`ANCHOR-Q14-MANUAL`**: Pure MoonBit manual generator from resolved anchors and verified Receipts (Q14-16..Q14-18) — [`libs/validate/manual_gate.mbt:217`](../../libs/validate/manual_gate.mbt#L217-L217) (`generate_release_manual`)
<!-- sf-anchor id="ANCHOR-Q14-SPEC-GATE" path="libs/validate/spec_gate.mbt" line="275" symbol="check_spec_gate_ledger_layout" sha256="62c24529e1a92294c0d5018ba0ca99ec3f7d30ea9d6af13ef689564182a0ed11" -->
- **`ANCHOR-Q14-SPEC-GATE`**: Change-root ledger spec gate rejecting openspec/specs and obligations.delta.mars (Q14-23..Q14-27) — [`libs/validate/spec_gate.mbt:275`](../../libs/validate/spec_gate.mbt#L275-L275) (`check_spec_gate_ledger_layout`)
<!-- sf-anchor id="ANCHOR-Q14-PROOF" path="libs/validate/proofs/kernel.mbt" line="88" symbol="q14_ledger_layout_admissible" sha256="34d7ba2babce9b8738cbdeca67bc8bdec33e9f01ee429521d1505637620f6c1c" -->
- **`ANCHOR-Q14-PROOF`**: Dual-prelude proved change-root ledger layout kernel (Q14-24) — [`libs/validate/proofs/kernel.mbt:88`](../../libs/validate/proofs/kernel.mbt#L88-L88) (`q14_ledger_layout_admissible`)

## Receipt-Backed Metrics, Verdicts, and Evidence Levels

<!-- sf-metric id="METRIC-DUAL-PRELUDE-PROOFS" key="x-sf.goals_proved" value="19" verdict="proved" level="L2" tree="48f29a350e97422f970f8ea41545cc1a38c01d8a" receipt_sha256="fa073eb5937aa89328ad85ae92f48a5378afb00418f651ff2ed52e89000bfbf7" raw_bytes_sha256="fb0915b640dab2a3ba60313cd506d8ea544896e0ee93a1fc4d0fdf6bc0d632a0" -->
- **`METRIC-DUAL-PRELUDE-PROOFS`** (Dual-prelude proved goals across libs/warden/proofs (7), libs/validate/proofs (4), and libs/cli/proofs (8)): count=`19`, verdict=`proved`, level=`L2`, receipt=`fa073eb5937aa89328ad85ae92f48a5378afb00418f651ff2ed52e89000bfbf7`
