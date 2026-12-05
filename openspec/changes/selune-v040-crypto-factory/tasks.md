# Crypto factory implementation tasks

## 1. Runtime and proof admission

- [ ] Define each supported target's fixed-limb ABI and pin emitted layout and scalar/SIMD parity test cases. Cover wipe-before-reuse and failed-release controls. SCR-003/005/006.
- [ ] Pin machine-width and bounded-parser goal manifests with default and machine-integer runs. Verify negative controls for a missing goal and a malformed short input. SCR-011/012.
- [ ] Admit Lean refinement only through exact code and theorem binding, audited assumptions and premise controls. Exercise model-only and stale-pin refusal. SCR-013.
- [ ] Specify and qualify bounded proof verification, session-bound threshold nonce state and authenticated suite policy. Run registered acceptance and invalid-state/profile controls. SCR-019/020/021.

## 2. Matched benchmark rollout

- [ ] Implement and qualify the blinded native profile, including locked workspace, entropy failure and wipe controls. CFP-003.
- [ ] Run x86-64 and ARM64 benchmarks in both modes with pinned work boundaries and vector parity. Observe actual OpenSSL dispatch and loaded library SHA-256. CFP-001/002.
- [ ] Verify production artifact exclusion for benchmark-only switches. CFP-020.
- [ ] Require all four timing receipts and sensitivity controls before enabling the candidate profile or publishing hardened results. CFP-004.

## 3. Factory rollout and Cardano handoff

- [ ] Implement manifest generation, per-family controls, admission and stage receipts on top of the v0.3.2 gates. Reject stale pins and omitted controls. CFP-005/006.
- [ ] Qualify Ed25519 pilot and BLS12-381 profiles through all applicable stages. Keep strict RFC 8032, ZIP-215 and Cardano consensus profiles separate. CFP-007/008.
- [ ] Draft and exercise ML-DSA and ML-KEM manifests with parameter-specific qualification suites. Keep any profile disabled until applicable stages pass. CFP-009/010.
- [ ] Publish profile and artifact identities to the Cardano change for CL-REQ-040 through CL-REQ-049. Verify the shared acceptance boundary and pinned ABI semantics without adding duplicate consensus requirements. CFP-021.

## 4. Supplementary evidence after the base gate

- [ ] Expand point-loop safety and qualify supported targets. Keep explicit bounds and fallback evidence. CFP-011.
- [ ] Bind source and emitted artifact to each functional equivalence result. Run altered-artifact and arithmetic controls. CFP-012.
- [ ] Monitor upstream compiler preservation and evaluate a separate exact proposition if admitted. Check registered linear-Wasm exports and preserve the permanent trust boundary records. CFP-013/014.

- [ ] Freeze the permanent boundary inventory and reject any candidate change to its recorded policy. CFP-022.

## 5. Decide or disclose platform gaps

- [ ] Obtain the queue tag ruling and escrow target milestone. Discharge each exact proof obligation or carry it as OWED. CFP-015/016.
- [ ] Audit public LedgerFlow posting routes and discharge each outstanding machine-integer goal or carry it as OWED. CFP-017.
- [ ] Record authorized live fleet and independent sandbox and client conformance work if run. Preserve the distinct virtual and limited-scope results. CFP-018/019.
- [ ] Exercise sandbox refusal and publish missing scope as OWED. CFP-019.
- [ ] Exercise independent MCP client refusal and publish missing scope as OWED. CFP-023.

## 6. Candidate gate

- [ ] Validate each requirements digest, coverage row and scoped status with the live checker. Audit actual Lean proof credit separately.
- [ ] Verify the applicable CAG inventory, hardened and negative controls, exact shipment receipts, publication drift and enabled profile manifest. Publish the pending decisions and permanent boundaries with the candidate.
