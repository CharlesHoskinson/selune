# Implementation and release tasks

## M1 — Pin the specification and conformance oracle

- [ ] Bind CL-REQ-001–009 and every other imported EARS statement (67 total; `CL-REQ-019` unassigned) to the exact registry identity.
- [ ] Pin the upstream closures (including Plutus, node, Cardano base cryptography and native libraries under `CL-REQ-007`), build the vector generator and nonempty era/version/network/target matrix per advertised claim (`CL-REQ-052`, `CL-REQ-058`), and enforce source disagreement blocking (`CL-REQ-008`). Pin CAG applicability and all exclusions. Read the pinned Cardano base VRF implementation and vectors before recording the numeric proof length and standard or batch-compatible selection (`CL-REQ-044`). Record the Dijkstra pre-activation source, protocol pins and any missing live eligibility.
- [ ] Verify the manifest and repeat fixture generation. Require a changed or missing input to fail preflight.
- [ ] Assign proof scopes and evidence owners for CL-REQ-060–067. Start read-only Warden ticks at five-minute intervals.
- [ ] Exit with reproducible inputs, complete fresh requirement coverage and an accepted evidence assignment.

## M2 — Replace the showcase wire format

- [ ] Implement CL-REQ-010–018 with era/version dispatch, bounded decoding, raw byte spans and protocol-valid decoder envelope admission (`CL-REQ-018`).
- [ ] Compare canonical output and all required hash preimages against the pinned encoder.
- [ ] Exit after every declared wire branch matches, every protocol-valid object in scope is admitted and every configured limit has a boundary and over-limit test.

## M3 — Complete the serial ledger and epoch engine

- [ ] Implement CL-REQ-020–029 and CL-REQ-068 with ordered serial rules, typed failures, governance, era boundary translation (`CL-REQ-029`) and block predicate application (`CL-REQ-068`).
- [ ] Compare every reward restart cursor and varied pulse size. Prove the scoped conservation and threshold kernels.
- [ ] Exercise phase-2 settlement with reference verdicts. Run named transition mutants with reachable counterexamples.
- [ ] Exit when serial states and failures match exactly and the declared proofs and controls pass.

## M4 — Integrate Plutus, Silverfire and Safe Multicore

- [ ] Qualify the existing Flat and CEK pipeline under CL-REQ-030–034 and CL-REQ-038.
- [ ] Implement the public worker job, canonical commit, canonical pre-state preservation, authorized serial recovery and withdrawn-work typed cancellation contracts in CL-REQ-035–037 and CL-REQ-039.
- [ ] Consume factory operation, custody, ABI, CAG and implementation evidence for CL-REQ-040–049, enforcing factory receipt blocking (`CL-REQ-009`), M1-pinned VRF profiles (`CL-REQ-044`) and per-target guarded custody with Linux `MADV_DONTFORK` or equivalent non-Linux/typed-unsupported handling (`CL-REQ-047`). Qualify Cardano profile statuses and activation.
- [ ] Compare worker counts 1 through 16 under varied scheduling and injected worker failures. Require four named concurrency mutants to fail their invariants within the stated model bound.
- [ ] Exit after M3 and factory handoff readiness. Require exact serial and parallel state and receipt parity, V1/V2/V3 parity and five-language interface qualification on candidate artifacts.

## M5 — Demonstrate differential and live replay parity

- [ ] Execute CL-REQ-050–059 across the nonempty M1 era/version/network/target inventory.
- [ ] Compare accepted state using field-sensitive consensus state projection controls with recorded derived/index/cache exclusions (`CL-REQ-059`), rejected predicate bytes, checkpoint resumes and branch rollbacks.
- [ ] Exercise installed era activation points for eligible live intervals (`CL-REQ-052`). Keep fixture-only Dijkstra evidence inside its separately declared pre-activation scope and fail any advertised scope with zero admissible cells (`CL-REQ-058`).
- [ ] Exit with zero unresolved differences, passing field-sensitivity controls and one admissible receipt for every required matrix cell.

## M6 — Freeze the release candidate

- [ ] Pin the release tree, binaries, toolchain, upstream pins, snapshots, block intervals and receipt bytes.
- [ ] Rebind M4 receipts to shipped artifacts, blocking claims on any missing, stale or mismatched factory receipt (`CL-REQ-009`). Re-run the L2 and L3 evidence against M6 code pins and artifacts. Verify fresh MARS source and code pins, decisive controls, theorem-cone axiom audits and separate compiler-trust reviews (CL-REQ-060–065).
- [ ] Verify all applicable artifact-bound CAG gates under CL-REQ-046 and the nonempty M1 parity matrix under CL-REQ-058.
- [ ] Pass Warden and close the Tier T3 review under CL-REQ-066–067.
- [ ] Exit with all required proof and run results in their scoped accepted states and zero open deterministic hard blocks.

## Dependency order

M1 enables M2. M2 enables M3 and preliminary M4 work. M4 exit waits for M3 serial parity and a qualified CFP-021 factory handoff. M5 waits for integrated M4. M6 waits for M5, reruns qualification against shipped M6 artifacts and verifies the formal, CAG and audit gates.
