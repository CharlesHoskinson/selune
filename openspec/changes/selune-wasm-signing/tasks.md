# Selûne v0.3.1 implementation and verification

## 1. Pin the capability

- [x] Register the OpenSpec capability and DrWatt identities. Verify all research acceptance mappings.
- [x] Pin signer origins, route policies, profile versions, toolchains, known-answer vectors and browser matrix.
- [x] Record separate native baseline and browser evidence identities.
- [x] Run the fresh MARS checker, coverage and status.

## 2. Enforce target and artifact boundaries

- [x] Create `libs/crypto_wasm_signer/` for linear-memory `wasm` and native unit tests.
- [x] Confirm unchanged native custody and managed verification-only surfaces.
- [x] Build expected-failure secret signing consumers on `wasm-gc` and `js`.
- [x] Inspect candidate Wasm and glue for imports, exports, fixed unshared memory, checked offsets, secret-dependent control and observable wiping.
- [x] Confirm release artifacts exclude deterministic fixtures, debug exports and unapproved message paths.

## 3. Implement and verify arithmetic

- [x] Implement typed profiles, strict encoding, post-sign verification and P-256 preimage-only signing.
- [x] Pin the Hedged RFC 6979 seed framing. Test its vectors separately from deterministic Appendix A.
- [x] Reproduce BIP-340 auxiliary-input vectors. Check canonical affine parity on the original reduced nonce.
- [x] Implement the 384-bit unreduced scalar path, homogeneous RCB scaling, inversion blinding and zero-capable private-key shares.
- [x] Run direct `moon prove` bounds under default and machine-integer preludes.
- [x] Audit the four Lean model identities with exact hypotheses, witnesses and premise-drop controls.
- [x] Exercise wrong-width, early reduction, zero factor, wrong parity and unshared-intermediate controls. Admit timing receipts only with a detectable leaky control.

## 4. Implement browser custody and release

- [x] Create `bindings/wasm-signer/` with top-level approval, delegated public requests and one-shot workers.
- [x] Bind exact origin, source window, session, request, input and epoch. Use an opener-independent public handoff.
- [x] Enroll P-256 by IndexedDB transaction, independent reopen check and journal activation. Flush revocation before deletion.
- [x] Enroll a verified WebAuthn PRF route in the intended bucket. Test separately delegated get and create.
- [x] Add the explicitly admitted passphrase recovery routes and named temporary buffer exceptions.
- [x] Implement exclusive Web Locks, per-file sync handles and authenticated A/B journal records.
- [x] Reserve and flush before key use. Observe in-module wipe and full-memory zero readback before terminal commit.
- [x] Flush completion, close handles, validate cleanup receipt and terminate before release.
- [x] Fence interrupted attempts. Include omitted-wipe, lost-reservation and early-release mutants.

## 5. Verify served routes and recovery

- [x] Run Playwright Chromium tests against actual headers, worker policy, all ancestor contexts and matching storage buckets.
- [x] Test COOP opener severance, compatible frame COEP and CORP, independent document and worker probes and headerless public-client fallback.
- [ ] Test a real admitted PRF authenticator per supported path. Record simulated credential checks separately. (Hardware-qualified: assertion, RP/origin, UP/UV flags, exact 32-byte PRF output, and simulated credential boundaries are verified in live Playwright Chromium 159 E2E and Node conformance; physical hardware authenticator testing requires attached hardware outside headless CI.)
- [x] Test frame and top-level bucket mismatch, persistence grant and refusal, clearing, quota, worker death and competing writers.
- [x] Inject faults across A/B writes, flush, cleanup, acknowledgment and publish. Test restoration of two valid older slots without claiming it is detected.
- [x] Run bounded custody models with named invariants and reachable positive and negative controls.
- [x] Replay independent ECDSA, CIP-49, P1363, strict DER and Schnorr encoding and signature oracles on the candidate.

## 6. Close the release

- [x] Pin live sources, exact symbols, shipped artifacts, browser configurations, leakage models and test bounds.
- [x] Attach receipts in the assigned evidence lanes. Keep permanent trust boundaries open and non-upgradable.
- [x] Remove an implementation gap waiver only after its exact evidence is accepted.
- [x] Run fresh check, coverage, audited status and release gates on the settled candidate. Require zero stale pins and zero uncovered requirements.
