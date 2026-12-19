# Selune Warden Check Catalog (Generated)

> Generated directly from `WardenCheckRegistry` (`selune.warden.check-catalog.v1`). Do not edit by hand; regenerate with `./bin/selune warden catalog --write` and verify with `./bin/selune warden catalog --check`.

- **Schema:** `selune.warden.check-catalog.v1`
- **Registered packs:** `core`, `crypto`, `selune-product`, `silverfire`
- **Total registered checks:** `63`

| ID | Pack | Core | Optional | Severity | Scope | Hold Action | Handler Version | Native | Fixture |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `WD-ABI-001` | `crypto` | no | no | `HIGH` | `crypto` | `hold_gate` | `1.0.0` | yes | `libs/warden/wbtest.mbt::abi_parity` |
| `WD-API-001` | `crypto` | no | yes | `HIGH` | `crypto` | `hold_gate` | `1.0.0` | yes | `libs/warden/v032_wbtest.mbt::negative_crypto_api` |
| `WD-ARENA-001` | `crypto` | no | yes | `HIGH` | `crypto` | `hold_gate` | `1.0.0` | yes | `libs/warden/v032_wbtest.mbt::secret_workspace_stack_escape` |
| `WD-ATTR-001` | `core` | yes | no | `CRITICAL` | `run` | `halt_all_dispatch` | `1.0.0` | yes | `libs/warden/wbtest.mbt::attribution_trailer_blocking` |
| `WD-ATTR-002` | `core` | yes | no | `HIGH` | `path` | `hold_gate` | `1.0.0` | yes | `libs/warden/wbtest.mbt::attribution_word_boundary` |
| `WD-BENCH-001` | `selune-product` | no | yes | `HIGH` | `product` | `hold_gate` | `1.0.0` | yes | `libs/warden/v032_wbtest.mbt::benchmark_metric_lock` |
| `WD-BOUNDARY-001` | `selune-product` | no | yes | `HIGH` | `product` | `hold_gate` | `1.0.0` | yes | `libs/warden/v032_wbtest.mbt::permanent_boundaries` |
| `WD-CAG-001` | `crypto` | no | no | `HIGH` | `crypto` | `hold_gate` | `1.0.0` | yes | `libs/warden/wbtest.mbt::crypto_checklist_json` |
| `WD-CAG-002` | `crypto` | no | no | `HIGH` | `crypto` | `hold_gate` | `1.0.0` | yes | `libs/warden/wbtest.mbt::crypto_checklist_md` |
| `WD-CAG-003` | `crypto` | no | no | `HIGH` | `crypto` | `hold_gate` | `1.0.0` | yes | `libs/warden/wbtest.mbt::crypto_checklist_completeness` |
| `WD-CAG-004` | `crypto` | no | no | `HIGH` | `crypto` | `hold_gate` | `1.0.0` | yes | `libs/warden/wbtest.mbt::crypto_unsafe_api` |
| `WD-CAG-005` | `crypto` | no | no | `HIGH` | `crypto` | `hold_gate` | `1.0.0` | yes | `libs/warden/wbtest.mbt::checklist_receipt_presence` |
| `WD-CAG-006` | `crypto` | no | yes | `HIGH` | `crypto` | `hold_gate` | `1.0.0` | yes | `libs/warden/v032_wbtest.mbt::rfc6979_ct_hygiene` |
| `WD-CAT-001` | `core` | yes | no | `HIGH` | `run` | `hold_gate` | `1.0.0` | yes | `libs/warden/q09_registry_wbtest.mbt::q09_04_catalog_drift` |
| `WD-COLLECT-001` | `core` | yes | no | `HIGH` | `host` | `hold_gate` | `1.0.0` | yes | `libs/warden/wbtest.mbt::collection_integrity` |
| `WD-COLLECT-002` | `core` | yes | no | `HIGH` | `host` | `hold_gate` | `1.0.0` | yes | `libs/warden/wbtest.mbt::collection_integrity` |
| `WD-COLLECT-003` | `core` | yes | no | `HIGH` | `host` | `hold_gate` | `1.0.0` | yes | `libs/warden/wbtest.mbt::collection_integrity` |
| `WD-COORD-001` | `core` | yes | no | `HIGH` | `run` | `hold_gate` | `1.0.0` | yes | `libs/warden/v033_coord_wbtest.mbt::coord_idle_saturation` |
| `WD-COORD-002` | `core` | yes | no | `HIGH` | `run` | `hold_gate` | `1.0.0` | yes | `libs/warden/v033_coord_wbtest.mbt::coord_solo_drift` |
| `WD-COORD-003` | `core` | yes | no | `CRITICAL` | `run` | `halt_all_dispatch` | `1.0.0` | yes | `libs/warden/v033_coord_wbtest.mbt::coord_tick0_arming` |
| `WD-COORD-004` | `core` | yes | no | `CRITICAL` | `cell` | `halt_all_dispatch` | `1.0.0` | yes | `libs/warden/v033_coord_wbtest.mbt::coord_write_overlap` |
| `WD-COORD-005` | `core` | yes | no | `HIGH` | `run` | `hold_gate` | `1.0.0` | yes | `libs/warden/v033_coord_wbtest.mbt::coord_dag_cycle` |
| `WD-COORD-006` | `core` | yes | no | `HIGH` | `run` | `hold_gate` | `1.0.0` | yes | `libs/warden/v033_coord_wbtest.mbt::coord_formal_tools` |
| `WD-COORD-007` | `core` | yes | no | `CRITICAL` | `run` | `halt_all_dispatch` | `1.0.0` | yes | `libs/warden/v033_coord_wbtest.mbt::coord_evidence_upgrade` |
| `WD-COORD-008` | `core` | yes | no | `HIGH` | `cell` | `hold_gate` | `1.0.0` | yes | `libs/warden/v033_coord_wbtest.mbt::coord_hang_heartbeat` |
| `WD-COORD-DISK` | `core` | yes | no | `CRITICAL` | `host` | `halt_all_dispatch` | `1.0.0` | yes | `libs/warden/v033_coord_wbtest.mbt::coord_disk_budget` |
| `WD-COORD-RAM` | `core` | yes | no | `HIGH` | `host` | `hold_gate` | `1.0.0` | yes | `libs/warden/v033_coord_wbtest.mbt::coord_ram_budget` |
| `WD-DOC-001` | `selune-product` | no | yes | `HIGH` | `product` | `hold_gate` | `1.0.0` | yes | `libs/warden/v032_wbtest.mbt::release_doc_integrity` |
| `WD-DRIFT-001` | `core` | yes | no | `HIGH` | `path` | `hold_gate` | `1.0.0` | yes | `libs/warden/v032_wbtest.mbt::proof_mirror_drift` |
| `WD-ERR-001` | `crypto` | no | yes | `HIGH` | `crypto` | `hold_gate` | `1.0.0` | yes | `libs/warden/v032_wbtest.mbt::error_discard_and_shell_loops` |
| `WD-GIT-001` | `core` | yes | no | `MEDIUM` | `run` | `hold_strict_gate` | `1.0.0` | yes | `libs/warden/wbtest.mbt::stale_branches` |
| `WD-HOST-SCRATCH` | `core` | yes | no | `HIGH` | `host` | `hold_gate` | `1.0.0` | yes | `libs/warden/wbtest.mbt::host_safety_scratch` |
| `WD-HOST-SHM` | `core` | yes | no | `MEDIUM` | `host` | `hold_strict_gate` | `1.0.0` | yes | `libs/warden/wbtest.mbt::host_safety_shm` |
| `WD-HOST-STOP` | `core` | yes | no | `CRITICAL` | `host` | `halt_all_dispatch` | `1.0.0` | yes | `libs/warden/wbtest.mbt::host_safety_stop` |
| `WD-HOST-TMP` | `core` | yes | no | `MEDIUM` | `host` | `hold_strict_gate` | `1.0.0` | yes | `libs/warden/wbtest.mbt::host_safety_tmp` |
| `WD-HOST-WT` | `core` | yes | no | `MEDIUM` | `host` | `hold_strict_gate` | `1.0.0` | yes | `libs/warden/wbtest.mbt::host_safety_worktrees` |
| `WD-KG-001` | `selune-product` | no | yes | `HIGH` | `product` | `hold_gate` | `1.0.0` | yes | `libs/warden/v032_wbtest.mbt::graph_and_ontology_integrity` |
| `WD-MANIFEST-001` | `crypto` | no | no | `HIGH` | `crypto` | `hold_gate` | `1.0.0` | yes | `libs/warden/v032_wbtest.mbt::primitive_manifests` |
| `WD-MARS-001` | `core` | yes | no | `HIGH` | `path` | `hold_gate` | `1.0.0` | yes | `libs/warden/wbtest.mbt::mars_code_pin_missing` |
| `WD-MARS-002` | `core` | yes | no | `HIGH` | `path` | `hold_gate` | `1.0.0` | yes | `libs/warden/wbtest.mbt::mars_code_pin_stale` |
| `WD-MARS-003` | `core` | yes | no | `HIGH` | `path` | `hold_gate` | `1.0.0` | yes | `libs/warden/wbtest.mbt::mars_vacuity_drop` |
| `WD-MBTI-001` | `core` | yes | no | `MEDIUM` | `path` | `hold_strict_gate` | `1.0.0` | yes | `libs/warden/wbtest.mbt::mbti_staleness` |
| `WD-PY-001` | `selune-product` | no | yes | `HIGH` | `product` | `hold_gate` | `1.0.0` | yes | `libs/warden/wbtest.mbt::zero_python_hygiene` |
| `WD-QUINT-001` | `selune-product` | no | yes | `HIGH` | `product` | `hold_gate` | `1.0.0` | yes | `libs/warden/v032_wbtest.mbt::quint_controls_receipt` |
| `WD-RCPT-001` | `core` | yes | no | `HIGH` | `run` | `hold_gate` | `1.0.0` | yes | `libs/warden/wbtest.mbt::receipt_integrity` |
| `WD-SCQA-001` | `selune-product` | no | yes | `HIGH` | `product` | `hold_gate` | `1.0.0` | yes | `libs/warden/v032_wbtest.mbt::selunecraft_qa_gate` |
| `WD-SF-001` | `silverfire` | no | yes | `HIGH` | `silverfire` | `unknown_l0_overlay` | `overlay-only` | no | `libs/warden/q09_registry_wbtest.mbt::q09_06_unbacked_overlay` |
| `WD-SF-002` | `silverfire` | no | yes | `HIGH` | `silverfire` | `unknown_l0_overlay` | `overlay-only` | no | `libs/warden/q09_registry_wbtest.mbt::q09_06_unbacked_overlay` |
| `WD-SF-003` | `silverfire` | no | yes | `HIGH` | `silverfire` | `unknown_l0_overlay` | `overlay-only` | no | `libs/warden/q09_registry_wbtest.mbt::q09_06_unbacked_overlay` |
| `WD-SF-004` | `silverfire` | no | no | `CRITICAL` | `silverfire` | `halt_all_dispatch` | `1.0.0` | yes | `libs/warden/q09_registry_wbtest.mbt::q09_05_native_wdsf_004` |
| `WD-SF-005` | `silverfire` | no | yes | `HIGH` | `silverfire` | `unknown_l0_overlay` | `overlay-only` | no | `libs/warden/q09_registry_wbtest.mbt::q09_06_unbacked_overlay` |
| `WD-SF-006` | `silverfire` | no | yes | `HIGH` | `silverfire` | `unknown_l0_overlay` | `overlay-only` | no | `libs/warden/q09_registry_wbtest.mbt::q09_06_unbacked_overlay` |
| `WD-SF-007` | `silverfire` | no | no | `HIGH` | `silverfire` | `hold_gate` | `1.0.0` | yes | `libs/warden/q09_registry_wbtest.mbt::q09_05_native_wdsf_007` |
| `WD-SF-008` | `silverfire` | no | no | `HIGH` | `silverfire` | `hold_gate` | `1.0.0` | yes | `libs/warden/q09_registry_wbtest.mbt::q09_05_native_wdsf_008` |
| `WD-SF-009` | `silverfire` | no | no | `HIGH` | `silverfire` | `hold_gate` | `1.0.0` | yes | `libs/warden/q09_registry_wbtest.mbt::q09_05_native_wdsf_009` |
| `WD-SF-010` | `silverfire` | no | yes | `HIGH` | `silverfire` | `unknown_l0_overlay` | `overlay-only` | no | `libs/warden/q09_registry_wbtest.mbt::q09_06_unbacked_overlay` |
| `WD-SF-011` | `silverfire` | no | yes | `HIGH` | `silverfire` | `unknown_l0_overlay` | `overlay-only` | no | `libs/warden/q09_registry_wbtest.mbt::q09_06_unbacked_overlay` |
| `WD-SF-012` | `silverfire` | no | no | `CRITICAL` | `silverfire` | `halt_all_dispatch` | `1.0.0` | yes | `libs/warden/q09_registry_wbtest.mbt::q09_05_native_wdsf_012` |
| `WD-SF-013` | `silverfire` | no | yes | `CRITICAL` | `silverfire` | `unknown_l0_overlay` | `overlay-only` | no | `libs/warden/q09_registry_wbtest.mbt::q09_06_unbacked_overlay` |
| `WD-SF-014` | `silverfire` | no | yes | `HIGH` | `silverfire` | `unknown_l0_overlay` | `overlay-only` | no | `libs/warden/q09_registry_wbtest.mbt::q09_06_unbacked_overlay` |
| `WD-SF-015` | `silverfire` | no | no | `CRITICAL` | `silverfire` | `halt_all_dispatch` | `1.0.0` | yes | `libs/warden/q09_registry_wbtest.mbt::q09_05_native_wdsf_015` |
| `WD-SF-016` | `silverfire` | no | yes | `HIGH` | `silverfire` | `unknown_l0_overlay` | `overlay-only` | no | `libs/warden/q09_registry_wbtest.mbt::q09_06_unbacked_overlay` |
| `WD-STALE-001` | `core` | yes | no | `MEDIUM` | `path` | `hold_strict_gate` | `1.0.0` | yes | `libs/warden/wbtest.mbt::mtime_staleness` |

## Descriptions

- **`WD-ABI-001`** (Cross-surface Silverfire ABI parity drift): Checks SF_ABI_VERSION and SFMT_MAGIC across C, C++, MoonBit, Rust, TS, and Haskell surfaces.
- **`WD-API-001`** (Forbidden negative crypto API exposure): Rejects disallowed raw-secret or unsafe signing entrypoints in crypto packages.
- **`WD-ARENA-001`** (Secret workspace stack escape): Detects secret signing workspace structs escaping guarded arena allocation.
- **`WD-ATTR-001`** (AI co-author trailer leak): Detects automated co-author trailers carrying bot or tool identity across the repository.
- **`WD-ATTR-002`** (Model or vendor attribution token in deliverable): Detects standalone word-boundary model or vendor attribution tokens in deliverable files.
- **`WD-BENCH-001`** (Benchmark receipt provenance or lock drift): Verifies rc-metrics-lock and benchmark receipt Merkle/commit bindings.
- **`WD-BOUNDARY-001`** (Permanent boundary or native L2 ceiling breach): Enforces permanent non-upgradable boundaries and native <= L2 assurance ceiling.
- **`WD-CAG-001`** (Crypto hard-gate checklist JSON missing): Requires docs/crypto-assurance/crypto-hard-gate-checklist.json.
- **`WD-CAG-002`** (Crypto hard-gate checklist Markdown missing): Requires docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md.
- **`WD-CAG-003`** (Crypto hard-gate checklist incomplete): Requires all 36 gates CAG-01 through CAG-36 in the crypto checklist.
- **`WD-CAG-004`** (Raw crypto array API encapsulation leak): Rejects public crypto entrypoints taking raw FixedArray parameters or exposing unchecked indexing.
- **`WD-CAG-005`** (Crypto checklist referenced receipt missing): Ensures every receipt path cited in the crypto checklist exists and parses as valid JSON.
- **`WD-CAG-006`** (RFC 6979 constant-time hygiene violation): Guards constant-time RFC 6979 nonce generation against secret-dependent branches.
- **`WD-CAT-001`** (Committed check catalog drift): Fails when committed Markdown or JSON check catalogs diverge from freshly generated registry output.
- **`WD-COLLECT-001`** (Repository walk truncated or errored): Fail-closed guard when filesystem enumeration hits depth, count, or I/O limits.
- **`WD-COLLECT-002`** (File read truncated or failed during tick): Fail-closed guard when audited source or receipt files cannot be read completely.
- **`WD-COLLECT-003`** (Host probe failure during tick): Fail-closed guard when git or OS telemetry probes fail.
- **`WD-COORD-001`** (Coordinator idle-cell saturation violation): Flags more than 2 idle worker cells while unblocked tasks remain in the queue.
- **`WD-COORD-002`** (Coordinator solo-implementor drift): Flags direct product edits made by the coordinator outside its orchestration role.
- **`WD-COORD-003`** (Coordinator Tick-0 Warden or gameplan violation): Flags missing, malformed, or unarmed Tick-0 coordinator gameplan state.
- **`WD-COORD-004`** (Coordinator disjoint write-ownership violation): Flags overlapping cell write grants or writes targeting frozen paths.
- **`WD-COORD-005`** (Coordinator task dependency DAG violation): Flags cycles or dangling dependency edges in the coordinator task graph.
- **`WD-COORD-006`** (Coordinator unscheduled formal tool): Flags installed formal verification tools absent from task schedules.
- **`WD-COORD-007`** (Coordinator non-upgradable evidence lattice violation): Flags any task claiming an assurance tier or verdict stronger than observed evidence.
- **`WD-COORD-008`** (Coordinator worker hang or heartbeat staleness): Flags hung workers (>= 1800s without progress) or stale heartbeats (>= 300s).
- **`WD-COORD-DISK`** (Coordinator host disk safety violation): Flags coordinator gameplan disk-stop flag or insufficient free disk space.
- **`WD-COORD-RAM`** (Coordinator host RAM budget violation): Flags active cell memory allocations exceeding safe host RAM headroom.
- **`WD-DOC-001`** (Published manual link or fragment drift): Verifies tracked targets, heading slugs, and line-range fragments in docs/silverfire-manual/.
- **`WD-DRIFT-001`** (Formal proof-mirror semantic or digest drift): Detects missing proof-scope declarations or body-token/SHA-256 drift between production and proof kernels.
- **`WD-ERR-001`** (Crypto error discard or unchecked loop): Detects silent error discards on cryptographic or custody validation paths.
- **`WD-GIT-001`** (Stale local git branches): Detects uncleaned non-primary local git branches outside active worktrees.
- **`WD-HOST-SCRATCH`** (Host RAM-scratch utilization or probe violation): Enforces SELUNE_WARDEN_SCRATCH_DIR utilization < 80% and valid statvfs probe.
- **`WD-HOST-SHM`** (Host /dev/shm usage above ceiling): Flags /dev/shm usage exceeding 1024 MiB.
- **`WD-HOST-STOP`** (Host disk-governor STOP flag active): Unconditionally halts dispatch and fails gates when disk-governor STOP flag exists.
- **`WD-HOST-TMP`** (Host /tmp usage above ceiling): Flags /tmp usage exceeding 1024 MiB.
- **`WD-HOST-WT`** (Git worktree count above ceiling): Flags repository git worktree counts exceeding 20.
- **`WD-KG-001`** (Knowledge graph or ontology integrity violation): Checks tracked graphify size bounds and ontology schema consistency.
- **`WD-MANIFEST-001`** (Crypto primitive manifest or invariant drift): Verifies primitive manifests, pinned production digests, and declared invariant coverage.
- **`WD-MARS-001`** (Missing MARS code_pin target): Flags MARS code_pin entries pointing to non-existent repository files.
- **`WD-MARS-002`** (Stale MARS code_pin SHA-256 digest): Flags MARS code_pin digests that differ from live file SHA-256 bytes.
- **`WD-MARS-003`** (MARS stubbed row missing premise drop control): Flags stubbed MARS rows having more WHERE premises than drop controls.
- **`WD-MBTI-001`** (Stale pkg.generated.mbti interface): Flags MoonBit packages whose non-test .mbt files are newer than pkg.generated.mbti.
- **`WD-PY-001`** (Non-ignored Python file in repository): Enforces zero-Python hygiene outside explicitly exempted paths.
- **`WD-QUINT-001`** (Quint controls receipt stale or incomplete): Verifies Quint witness/mutant control receipt bindings across changed protocol paths.
- **`WD-RCPT-001`** (OpenSpec receipt missing or invalid JSON): Flags missing, empty, or structurally invalid JSON receipt files under openspec/changes/*/receipts/.
- **`WD-SCQA-001`** (SeluneCraft complete QA gate violation): Verifies SeluneCraft QA receipts, script digests, CI wiring, and tree bindings.
- **`WD-SF-001`** (Assurance plan completeness overlay): Overlay check verifying requirement tier, owner, due gate, and kernel dependency edges.
- **`WD-SF-002`** (EARS identity and OpenSpec binding overlay): Overlay check verifying DrWatt EARS identity, byte-identical spec text, anchors, and MARS coverage.
- **`WD-SF-003`** (Executable positive and negative controls overlay): Overlay check verifying shipped-path positive controls and fault-injecting negative controls.
- **`WD-SF-004`** (Receipt binds current tree and verified bytes): Native gate handler verifying decoded ReceiptV2 raw bytes, self-digest, attachments, reads, clean tree, and tree OID.
- **`WD-SF-005`** (Reached Quint witnesses and strict mutants overlay): Overlay check verifying Quint witness reachability and strict single-fault mutant kills.
- **`WD-SF-006`** (One invariant per covers claim overlay): Overlay check ensuring each model row covers exactly one requirement invariant.
- **`WD-SF-007`** (Kernels proved under both preludes): Native gate handler verifying moon-prove ReceiptV2 bytes prove non-zero goals under both default and machine-int preludes.
- **`WD-SF-008`** (Production imports and calls proved kernel): Native gate handler verifying ReceiptV2 bytes attesting live production call sites for proved kernels.
- **`WD-SF-009`** (Non-vacuous statements and needed premises): Native gate handler verifying ReceiptV2 witness/drop controls and TrustCatalog closure.
- **`WD-SF-010`** (Native, crypto, and FFI boundary lanes overlay): Overlay check tracking native, crypto, and FFI boundary lane assignments.
- **`WD-SF-011`** (Veil reachable invariant model proofs overlay): Overlay check verifying model rows bind to Veil holds% reachable-induction proofs.
- **`WD-SF-012`** (Lean trust budget on credited proofs): Native gate handler verifying ReceiptV2 per-goal axioms contain only standard Lean axioms (propext, Classical.choice, Quot.sound).
- **`WD-SF-013`** (Implementation refinement link overlay): Overlay check verifying implementation rows carry a real step and refusal refinement link.
- **`WD-SF-014`** (Isolated proof audit and unchanged upstream pins overlay): Overlay check verifying isolated proof registration and unchanged upstream pins.
- **`WD-SF-015`** (Report does not upgrade verdict or evidence tier): Native gate handler verifying claimed verdict and level never upgrade observed ReceiptV2 evidence.
- **`WD-SF-016`** (Production-path bug-hunt overlay): Overlay check tracking pre-freeze production-path bug-hunt coverage.
- **`WD-STALE-001`** (Derived interface or mirror artifact missing): Flags absent expected derived .mbti or proof-mirror files.
