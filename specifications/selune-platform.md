# Selune Platform Specification

This specification provides the narrative rationale, design boundaries, and formal traceability anchors for the Selune MoonBit Agentic Programming Platform (`SEL-001` through `SEL-012`). Authoritative single-line EARS requirements and runnable checks live in [`../requirements.json`](../requirements.json).

## SEL-001 Reproducible Toolchain

Selune pins the MoonBit 1.0 RC1 toolchain, core standard library, `moonbitlang/x@0.5.9`, syntax repositories, Why3 1.7.2, SMT solvers (`z3 5.3.3`, `cvc5 1.4.2`), Quint `0.35.0`, Lean `4.35.0`, Veil `2.0`, and Graphify `0.9.121` in `toolchain.lock` under canonical digest `tc:sha256:87efd65580f2458f820b11e4438c47e16b0360236e11422cca2c0b9b32313a41`. Running `moon check` and `moon info` with `LC_ALL=C TZ=UTC` produces byte-identical diagnostics and `.mbti` interface files across repeated clean builds (Milestone M0).

## SEL-002 Content-Addressed Identity

Every MoonBit definition receives a stable `LogicalDefId` (`def:<pkg>/<kind>/<name>`) paired with an `InterfaceDigest` (`if:sha256:<hex>`) hashed from `.mbti` signatures, visibility, and package trait coherence, plus an alpha-normalized `BodyDigest` (`body:sha256:<hex>`). Body-only edits preserve `InterfaceDigest` so unchanged dependents reuse cached evidence, while every signature, visibility, or trait-implementation change alters `InterfaceDigest` (Milestone M1).

## SEL-003 Structured Semantic Edit Replay

Agents submit typed `EditPlan` records (`Rename`, `ReplaceBody`, `ChangeSignature`, `ExtractFunction`, `AddDependency`, `RemoveDependency`, `ReplaceFileRegion`) carrying an explicit read set of `(LogicalDefId, Digest)` pairs. On head movement, `libs/edit` replays operations semantically using `moon ide rename` and syntax anchors, resolving concurrent renames and caller updates where raw 3-way Git text patches conflict while failing closed on genuine semantic clashes (Milestone M2).

## SEL-004 Sandboxed Validation and Non-Upgraded Evidence

`libs/validate` executes candidate `moon check`, `moon test`, and `moon prove` runs inside Bubblewrap (`bwrap --unshare-all --unshare-net`) with read-only repository mounts and ephemeral scratch targets. `libs/evidence` and `libs/cache` record immutable `moonbit-evidence/1` records and DSSE/SLSA attestations under the strict 10-value status vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`) with zero silent upgrades and seeded cache-hit verification sampling (Milestone M3).

## SEL-005 Global Commit-Queue Safety Invariants

`libs/queue` enforces all five global commit invariants: (1) no accepted revision fails the whole-program check, (2) every committed candidate's read set matched the head at commit, (3) evidence used for a commit matches that candidate's exact closure, (4) no accepted commit is lost, and (5) a cancelled candidate never publishes. These invariants are exhaustively model-checked across 4,149,597 concrete states in Veil 2.0 (`spec/commit_queue.qnt`, single batch-tip CAS advance, 0 violations), proved for unbounded parameters and unbounded steps in Lean 4.35.0 (`spec/commit_queue_proofs.lean`, 7/7 theorems including `inv_all` and `all_invariants`, 0 `sorry`, 0 SMT trust), backed by 4/4 `moon prove` goals in `libs/queue/proofs/kernel.mbt`, and stress-tested across 1,000,000 deterministic simulation schedules (`libs/sim`, 26.3M invariant checks, 34/34 Quint ITF traces, 0 violations, Milestone M4).

## SEL-006 Worktree Cell Isolation and GC Convergence

`libs/cells` runs each candidate inside a detached, locked Git worktree cell cloned off a bare hub (`hub.git`), isolated with private per-cell `GIT_OBJECT_DIRECTORY`, `bwrap --unshare-pid --unshare-net --clearenv` narrow mounts, exclusive SQLite validation slots, 4-valued cgroup observation, atomic collector lease-version fencing, and a `reference-transaction` hook. Candidate landing converges in the object store via `git merge-tree --write-tree` and atomic CAS `git update-ref`, while a single mark-and-sweep collector enforces the 6-state lifecycle (`Created -> Running -> Submitted | Abandoned -> Sealed -> Reclaimed`) without touching hand-made unmanaged worktrees. All safety invariants are checked across 7,287,947 post-hardening Veil 2.0 states (`spec/cell_lifecycle.qnt`, 0 violations), proved unconditionally in Lean 4.35.0 (`spec/cell_lifecycle_proofs.lean`, 11/11 theorems, 0 `sorry`), and verified across 15/15 live host gates (`verify_gates.py`).

## SEL-007 Integrity Gates and Weakening Detection

`libs/policy` classifies `*_test.mbt`, `*_wbtest.mbt`, `*.mbtp`, `spec/*.qnt`, `*.qnt`, `__snapshot__/*`, `held_out_tests/*`, and package manifests (`moon.pkg`, `moon.mod`) as protected obligation surfaces. Any unauthorized test deletion, `#skip`, assertion loss, broadened `inspect`/`debug_inspect`/`json_inspect` snapshot, added `proof_axiomatized`, disabled `proof_enabled`, weakened `proof_require`/`proof_ensure` contract, tautological `Eq`/`Compare` operator-overloading cheat, or weakened `@quickcheck` count is automatically rejected (17/17 attacks blocked, 100%). Legitimate protected-path updates require an HMAC-SHA256 signed spec-only reviewer authorization token verified fail-closed against an explicitly supervisor-provisioned keyring (`saw_implementation_diff == false`), paired with compiler-resolved test inventory (`moon test --outline --frozen`) and hermetic `bwrap`-sandboxed scoped MoonBit mutation testing (13/13 killed, 0 tool errors, Milestone M5).

## SEL-008 Held-Out Test Isolation

Held-out acceptance tests under `held_out_tests/` form a strictly isolated trust boundary. Both `libs/policy` and `libs/context` guarantee that held-out test paths never enter any `moonbit-context-pack/1` bundle or expansion store and are unconditionally blocked from candidate modification.

## SEL-009 Context Packs and Canary Scanning

`libs/context` assembles deterministic, content-addressed `moonbit-context-pack/1` manifests conforming strictly to Draft 2020-12 `schemas/moonbit-context-pack.v1.schema.json`. It uses cache-aware layout (`shared_prefix` first, task-specific sections last), staged retrieval bounded by `max_depth`, `max_entities`, and one strict deterministic total `token_budget` across the entire serialized pack and expansions, honest gap lists (`excluded`, `unsupported`, `flagged`), and pack-bound (`pack_id` + `payload_digest`) `expand_pack` handles. Pre-assembly scanning catches 10/10 prompt-injection canaries (quarantining flagged bodies out of authoritative sections into delimited untrusted channels with `grants_permissions: false`) and redacts 12/12 secret canaries with 0/8 false positives on platform content digests (Milestone M6).

## SEL-010 Fail-Open Non-Code Knowledge Layer

`libs/knowledge` integrates Graphify `0.9.121` strictly over non-code documentation and configuration files (`.md`, `.yaml`, `.yml`, `.json`, `.toml`, `.txt`, `.rst`), refusing all `.mbt`, `.mbti`, `.mbtp`, `.qnt`, and symlink-resolved `held_out_tests/` inputs. Extracted concepts link to compiler-resolved `LogicalDefId`s via `DESCRIBES` edges strictly labeled `provenance: "llm_inferred"`, cached in an object store keyed by `(doc_hash, model, prompt_version)`. When the knowledge layer is missing, stale, or corrupt, queries fail open to compiler facts with zero impact on commit correctness (Architecture Sec 12 & Sec 22).

## SEL-011 Typed Fact Store and Graph Export

`libs/facts` and `libs/export` persist compiler-resolved entities (13 entity types, 12 relation types, 8 distinct non-merged provenance classes) in SQLite with structural per-package shard sharing, TTL-bounded candidate overlays, OGS 1.1.0 validated graph documents, Neo4j Cypher projections, and SCIP indexes.

## SEL-012 Audited Crypto FFI and Stateless Agent Interface

`libs/crypto_ffi` isolates keyed secret operations in a pure C library (`libmbcrypto`) with volatile zeroization and native MoonBit C-FFI bindings, while `libs/cli` (`agentic`, atomic Git CAS + `bwrap` + Draft 2020-12 conformance) and `libs/mcp` (hardened MCP 2026-07-28 stdio and stateless HTTP) expose the complete Section 17 agent command surface, verified end-to-end against `beta-app/ledgerflow` (including 6/6 live `moon prove` goals under both default and `prelude_proof_machine_int` with 0 timeouts, totaling 10/10 live `moon prove` goals with `libs/queue`, and an 810-trial paired benchmark separating `Measured Live`, `Sensitivity Model`, and `Not Measured Offline` metrics in Milestone M8).
