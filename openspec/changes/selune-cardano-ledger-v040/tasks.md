# Implementation and release tasks

## M1 — Pin the specification and conformance oracle

- [ ] Bind CL-REQ-001–006 and every other imported EARS statement to the exact registry identity.
- [ ] Pin the upstream closures and build the vector generator and nonempty era/version/network/target matrix. Pin CAG applicability and all exclusions. Record the Dijkstra pre-activation source and protocol pins.
- [ ] Verify the manifest and repeat fixture generation. Require a changed or missing input to fail preflight.
- [ ] Assign proof scopes and evidence owners for CL-REQ-060–067. Start read-only Warden ticks at five-minute intervals.
- [ ] Exit with reproducible inputs, complete fresh requirement coverage and an accepted evidence assignment.

## M2 — Replace the showcase wire format

- [ ] Implement CL-REQ-010–017 with era/version dispatch, bounded decoding and raw byte spans.
- [ ] Compare canonical output and all required hash preimages against the pinned encoder.
- [ ] Exit after every declared wire branch matches and every configured limit has a boundary and over-limit test.

## M3 — Complete the serial ledger and epoch engine

- [ ] Implement CL-REQ-020–029 with ordered serial rules, typed failures, governance, translation and block checks.
- [ ] Compare every reward restart cursor and varied pulse size. Prove the scoped conservation and threshold kernels.
- [ ] Exercise phase-2 settlement with reference verdicts. Run named transition mutants with reachable counterexamples.
- [ ] Exit when serial states and failures match exactly and the declared proofs and controls pass.

## M4 — Integrate Plutus, Silverfire and Safe Multicore

- [ ] Qualify the existing Flat and CEK pipeline under CL-REQ-030–034 and CL-REQ-038.
- [ ] Implement the public worker job and canonical commit contracts in CL-REQ-035–037.
- [ ] Consume factory operation, custody, ABI, CAG and implementation evidence for CL-REQ-040–049. Qualify Cardano profile statuses and activation.
- [ ] Compare worker counts 1 through 16 under varied scheduling and injected worker failures. Require four named concurrency mutants to fail their invariants within the stated model bound.
- [ ] Exit after M3 and factory handoff readiness. Require exact serial and parallel state and receipt parity, V1/V2/V3 parity and five-language interface qualification on candidate artifacts.

## M5 — Demonstrate differential and live replay parity

- [ ] Execute CL-REQ-050–057 across the declared era/version/network/target inventory.
- [ ] Compare accepted state, rejected predicate bytes, checkpoint resumes and branch rollbacks.
- [ ] Exercise installed era activation points. Record fixture-only rows and exclude them from live claims.
- [ ] Exit with zero unresolved differences and one admissible receipt for every required matrix cell.

## M6 — Freeze the release candidate

- [ ] Pin the release tree, binaries, toolchain, upstream pins, snapshots, block intervals and receipt bytes.
- [ ] Rebind M4 receipts to shipped artifacts. Re-run the L2 and L3 evidence against M6 code pins and artifacts. Verify fresh MARS source and code pins and decisive controls (CL-REQ-060–065).
- [ ] Verify all applicable artifact-bound CAG gates under CL-REQ-046.
- [ ] Pass Warden and close the Tier T3 review under CL-REQ-066–067.
- [ ] Exit with all required proof and run results in their scoped accepted states and zero open deterministic hard blocks.

## Dependency order

M1 enables M2. M2 enables M3 and preliminary M4 work. M4 exit waits for M3 serial parity and a qualified CFP-021 factory handoff. M5 waits for integrated M4. M6 waits for M5, reruns qualification against shipped M6 artifacts and verifies the formal, CAG and audit gates.
