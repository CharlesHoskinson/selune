# `spec/commit_queue.qnt` <-> `libs/queue` 1:1 Conformance Contract

Authoritative model: `spec/commit_queue.qnt` (module `commit_queue`).
Verified with `quint 0.35.0` + Veil 2.0 + Lean 4.35.0: `quint typecheck`, `quint test` (positive + F01 batch-history regression + 6 negative bug controls), `quint run --max-samples 10000` (0 violations, 8/8 witnesses >0%), Veil 2.0 exhaustive explicit-state model checking, and Lean 4.35.0 `ProofAudit` across all 5 global safety invariants plus `all_invariants` / `inv_all` (0 `sorry`, 3 standard axioms `[propext, Classical.choice, Quot.sound]`, 0 SMT trust).

## 1. Bounded Domain (for Quint MBT Trace Replay)

- `CANDS = {1, 2, 3}` (maps cleanly to candidate IDs `"cand:1"`, `"cand:2"`, `"cand:3"` or `Int` 1..3)
- `DEFS = {1, 2}` (maps cleanly to logical def IDs `"def:pkg/fn/1"`, `"def:pkg/fn/2"` or `Int` 1..2; initial version = `1`, `0` = unread)
- `HOTSPOTS = {1}` (hotspot `"hotspot:1"` or `Int` 1; `0` = unleased)
- `MAX_SPEC_DEPTH = 3` (`SPEC_DEPTHS = {1, 2, 3}` for speculative batches `A`, `A+B`, `A+B+C`)
- Read/write `shape` encoding (`1..4`):
  - `1`: read `{1}`, write `{1}`
  - `2`: read `{2}`, write `{2}`
  - `3`: read `{1, 2}`, write `{1}`
  - `4`: read `{1, 2}`, write `{2}`

## 2. Frozen State Variables (Observable `QueueStateProjection`)

Every ITF trace state contains these exact top-level fields:

| Quint `var` | Type | Initial Value | Semantics |
|---|---|---|---|
| `headRev` | `int` | `0` | Current accepted head revision |
| `history` | `List[int]` | `[0]` | Monotonic list of accepted revisions |
| `prevHistoryLen` | `int` | `1` | Length of `history` before last step |
| `headVersions` | `int -> int` | `{1: 1, 2: 1}` | Current version of each def at `headRev` |
| `revWholeProgramOk` | `int -> bool` | `{0: true}` | Whole-program check result per accepted rev |
| `candidates` | `int -> Candidate` | `{1..3: Idle}` | Per-candidate state (fields below) |
| `queue` | `List[int]` | `[]` | Ordered speculative merge queue of `Queued` cand IDs |
| `specResults` | `int -> SpecOutcome` | `{1..3: SpecPending}` | Speculative batch outcome per prefix length `1..3` |
| `leases` | `int -> int` | `{1: 0}` | `hotspotId -> holderCandId` (`0` = unleased) |
| `acceptedCommits` | `List[CommitRecord]` | `[]` | Append-only audit log of committed candidates |
| `committedSet` | `Set[int]` | `{0}` | Set of all accepted revision IDs |
| `committedCandIds` | `Set[int]` | `{}` | Set of all committed candidate IDs |
| `cancelledCands` | `Set[int]` | `{}` | Set of all cancelled candidate IDs (terminal) |
| `supersededRevs` | `Set[int]` | `{}` | Revisions whose evidence was superseded by a landed revert |

### Enum & Record Shapes

- `CandStatus`: `Idle | Proposed | Validated | Queued | Committed | Failed | Cancelled`
- `SpecOutcome`: `SpecPending | SpecPass | SpecFail`
- `Candidate`:
  - `status: CandStatus`
  - `baseRev: int`
  - `readSet: int -> int` (domain `DEFS`, `0` = unread, `>=1` = seen version)
  - `writeDefs: Set[int]`
  - `needsLease: Set[int]`
  - `generation: int` (`0` when `Idle`, `1` on propose, `+1` per replay)
  - `closureDigest: int` = `candId * 1000000 + baseRev * 10000 + gen * 1000 + readSet[1] * 100 + readSet[2] * 10 + (if 1 in writeDefs then 2 else 0) + (if 2 in writeDefs then 1 else 0)`
  - `evidenceValid: bool`
  - `evidenceClosure: int` (`0` when invalid/none, else exact `closureDigest`)
  - `aloneValid: bool`
  - `isRevert: bool`
  - `revertTargetRev: int` (`0` if not a revert)
- `CommitRecord` (per-member provenance attached to the single accepted batch-tip revision `rev = headRev + 1`):
  - `candId`, `rev`, `closureDigest`, `evidenceValid`, `evidenceClosure`, `readSet`, `headVersionsAtCommit`, `wholeProgramPassed` (`true` iff this member's own prefix explicitly observed `SpecPass`), `prefixSpecOutcome` (`SpecOutcome` observed for prefix `1..pos` at publish time), `batchTipPassed` (`bool`: accepted batch tip passed whole-program check), `aloneValid`

## 3. Frozen Actions & `mbt::nondetPicks`

`quint run --mbt --out-itf` emits `mbt::actionTaken` with exact values and normalized `mbt::nondetPicks`:

| `mbt::actionTaken` | Required `mbt::nondetPicks` | Transition |
|---|---|---|
| `init` | (none) | Initialize empty repo at `headRev = 0` |
| `stepPropose` | `candId: int`, `shape: int`, `requireHotspot: bool`, `aloneOk: bool` | Propose candidate from `Idle` -> `Proposed` |
| `stepProposeRevert` | `candId: int`, `shape: int`, `targetRev: int` | Propose ordinary revert candidate targeting accepted `targetRev > 0` |
| `stepAcquireLease` | `candId: int`, `hotspot: int` | Acquire unleased hotspot for active candidate needing it |
| `stepReleaseLease` | `candId: int`, `hotspot: int` | Release/expire hotspot lease (resets `specResults` if queued) |
| `stepValidate` | `candId: int` | Validate `Proposed` candidate (`aloneValid` -> `Validated` + closure-bound evidence; else `Failed` + release leases) |
| `stepEnqueue` | `candId: int` | Enqueue `Validated` candidate whose evidence & read-set match `headVersions` |
| `stepReplay` | `candId: int`, `replayOk: bool` | On read-set conflict (`Proposed|Validated`), replay onto `headRev` (increments `generation`, recomputes `closureDigest`, **invalidates** prior evidence) or mark `Failed` |
| `stepEvalSpecBatch` | `prefixLen: int`, `wholeProgramOk: bool` | Record `SpecPass` iff `prefixAdmissible && wholeProgramOk`, else `SpecFail` |
| `stepPublishBatch` | `prefixLen: int` | Atomically publish passing prefix `queue[0..prefixLen)`, advancing `headRev` & `history` ONCE to the validated batch-tip revision (`headRev + 1`), setting `revWholeProgramOk[tipRev] = true`, appending per-member provenance `CommitRecord`s (`wholeProgramPassed = (specResults[pos] == SpecPass)`, `prefixSpecOutcome = specResults[pos]`, `batchTipPassed = true`), updating `headVersions`/`supersededRevs`, releasing leases, resetting `specResults` |
| `stepBisectBatch` | `prefixLen: int` | On `SpecFail`: if `prefixLen == 1`, evict head (`Failed` if read-set+leases ok, else `Proposed`); if `prefixLen > 1`, bisect at `mid = prefixLen / 2`, eject `queue[mid..prefixLen)` to `Proposed` (invalidating evidence), keep `specResults[1..mid]` |
| `stepCancel` | `candId: int` | Cancel `Proposed|Validated|Queued` candidate, remove from `queue`, release leases, invalidate evidence, record in `cancelledCands` |

## 4. Mapping Strategy for `libs/queue`

`libs/queue` can keep rich string IDs (`"rev:0"`, `"cand:1"`, `"def:1"`, `"hs:1"`, SHA-256 digests) internally AND provide:
1. A clean deterministic `QueueStateProjection` struct projecting the live `CommitQueue` state into the exact fields above (with optional integer projection or canonical mapping for MBT conformance), and
2. Either direct `CommitQueue::step(...)` methods matching the 11 actions above OR thin constructors/methods (`propose`, `propose_revert`, `acquire_lease`, `release_lease`, `validate`, `enqueue`, `replay`, `eval_spec_batch`, `publish_batch`, `bisect_batch`, `cancel`) that `libs/sim` drives identically for both Quint ITF trace conformance and 1,000,000-schedule DST!
