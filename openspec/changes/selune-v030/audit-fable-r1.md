Overall Verdict: REQUEST_CHANGES

Candidate `cand-v030-r1` reproduces its receipts exactly, and its proof kernels, Quint models and ledger accounting are honest. It does not satisfy the v0.3.0 specification: 30 release blockers follow, most of them reproduced by a failing or wrongly-passing run in a scratch copy.

Evidence tags: **[run]** = I ran it; **[reader-run]** = a reader agent reproduced it in a scratch copy and I re-read the cited lines; **[read]** = I traced it in code. Paths are relative to the repository root; `rd/` = `libs/ramdisk/`.

## 1. Bundle Verification

| Check | Result |
|---|---|
| `HEAD` | `2a311f8bb1904beffb6f1d38f74d22098f45881b` — matches |
| `TREE` | `c00b18b38bb9fbaf6c3c8f46de141be1253f4c56` — matches |
| `DIFF_SHA256` (`3a383ba..2a311f8`) | `02b633ca11d987ca5cc8404be0ff321509e6b68c428cdccc0db88f4d88adfc41` — matches |
| Receipt commit `3b25e8b` tree | `30891a0e5226e0c35aea14fe30765e36ac2a4ced` — matches all three receipts |
| `3b25e8b..2a311f8` | 10 files: wiki, `GOALS.json`, `tasks.md`, KG ontology, ledger additions, receipts. No source change, so the receipts cover the candidate's code. |
| Clean tree | `git status --porcelain` empty at start, after every live run, and at end |
| Zero Python | 0 `.py` among the 195 changed files (178 added, 16 modified, 1 deleted) and 0 in the new packages |
| Invariant 1 | `git diff 3a383ba..2a311f8 -- games/selunecraft/held_out_tests/` is empty |
| Ledger diff | `obligations.mars`: 46 lines added, 0 removed, no status edit; 141 of 141 requirement rows are `status open` |

Live checks I re-executed (outside the tree, or into git-ignored `_build`):

- **`moon prove`:** `./bin/selune prove --machine-int proofs/crypto` is `proved`, 15 of 15 goals; the default prelude is `proved`, 15 of 15. `libs/ramdisk/proofs` is `proved`, 63 of 63 (machine-int) and 33 of 33 (default). All four counts equal the receipt, and a fresh `--target-dir` run gave the same counts.
- **Prover non-vacuity** (scratch copy of `proofs/crypto`): removing the `Int64.max` guard from `advance_ticket_fence` leaves the default prelude `proved` and makes machine-int end in `timeout` on 1 goal. Weakening the body of `charge_gas_exact` gives `timeout` on 2 goals under both preludes. The prover is live and the machine-int prelude checks overflow.
- **MARS check:** `./bin/selune mars check openspec/changes/selune-v030/obligations.mars --fresh` `passed` (`rows=150 diagnostics=0 stale_sources=0`).
- **Quint exercise:** `verify-mars.sh --exercise` `passed`, coverage 79/79. The exercise JSON is byte-identical to line 7 of the Quint receipt. Each of the 9 mutants ends in `counterexample` for its expected invariant.
- **Tests:** `moon test` on 10 portable modules × 4 targets (40 runs, scratch target dirs) all `passed`, every total equal to the receipt.
- **KG and plan:** `dreamscape kg query --workspace ws-selune-v030` reports `generation: 3`. The staged plan at `/mnt/ai-scratch/workspaces/selune-v030-plan` has the same content as the repository for every shared file; it lacks `verification/dreamscape` and keeps its receipts in a top-level `receipts` folder.

## 2. Release Blockers

RB-01 (daemon half), RB-02, RB-26 and RB-30 are blocked because committed code implements a model or a stub while the matching task is checked, not because host-only evidence is missing.

### Dreamscape integration (capabilities 1 and 2)

**RB-01 — critical — the service admits certificates without chain validation, and no executable links the v0.3.0 authority.** `rd/service/service.mbt:659-749`; `rd/cmd/moon.pkg:5-10`; `rd/v030_integration/moon.pkg:5-16`. [read]
- `DreamscapeService::enroll_cert` stores a caller-built `EnrolledCert` (scope, limits, `is_revoker`, `is_approval_leaf`) with `INSERT OR REPLACE`. `service` does not import `pki`.
- Outside `pki` itself, `verify_certificate_chain` is called only from the integration test. Every call site of `enroll_cert`, `unix_peercred` and `dispatch_wire_request_frame` is in a `*_wbtest.mbt` file.
- The only executable, `rd/cmd`, imports the v0.2 root package and `proofs`. DMT-004, DMT-007 and DMT-031 therefore hold on no admission path, while tasks 2.2, 2.3 and 3.3 are checked.
- Fix: `enroll_cert` takes the DER chain and the pinned `VerifierTrustContext`, calls `@pki.verify_certificate_chain`, derives every scope field itself, uses plain `INSERT`, and refuses a non-root whose issuer is not enrolled. Add the daemon entry (accept, `unix_peercred` on the accepted fd, negotiate, challenge, dispatch), or reopen those tasks and state library-only scope in `tasks.md` and `MARS.md`.

**RB-02 — critical — the v0.2.0 → v0.3.0 migration and cutover is an in-memory model.** `rd/migration/moon.pkg:5-8`; `rd/migration/shadow_cutover.mbt:243-249, 1932-1947, 1971-2025, 2026-2047`; `rd/migration/v02_snapshot.mbt:698`. [read]
- The package has no file or SQLite access; `DurableTreeStore` is two `Map[String, String]`. The only source of a legacy tree is `build_canonical_four_workspace_fixture()`.
- "Legacy HMAC and lease refused after cutover" is a `match` on the enum variant the caller passes; no HMAC or lease is verified. The `X509SessionLeaf` arm trusts caller Booleans `pop_verified`, `lease_fresh`, `revoked`.
- Outside `migration/`, only the integration test references `MigrationEngine` or `V030Active`, so the real legacy owner-ack and lease paths keep their authority. DMT-021 and DMT-029 are unmet; task 3.4 is checked.
- Fix: run the cutover against the real state tree (read, shadow-write, fsync, rename the marker), and make every legacy mutation entry in the root package and `cmd` refuse once the marker says v0.3.0. Keep this code as the model and label it so.

**RB-03 — critical — the DMT-030 vault signer returns a hash of public values as an "Ed25519 signature".** `rd/migration/vault_cli_workflow.mbt:380-452, 457-483`. [read]
- `VaultSignerAdapter::sign` returns `sha256("ed25519-sig-r|"+handle+"|"+pubkey+"|"+purpose+"|"+sha256(tbs))` joined with a second hash of the same public values. No private key enters.
- `verify_vault_signature_locally` recomputes the string, so anyone can produce a valid "Master signature" for any TBS. The struct comment says private keys stay in the isolated signer.
- Fix: route the CLI workflow through `@pki.VaultSigner` with PureEdDSA and `ed25519_verify_strict`; delete the hash construction.

**RB-04 — high — the certificate-to-service capability projection is unsound and incomplete, and Task 6.1 passes only with injected authority.** `rd/pki/scope.mbt:1363-1402` (line 1386); `rd/pki/x509.mbt:1487`; `rd/v030_integration/integration.mbt:19-21, 31, 65-66, 77, 80`; `rd/v030_integration/integration_wbtest.mbt:508-527`. [run]
- A certificate holding only `flush:delete` projects to `CAP_FLUSH`, which the service maps to `flush:write` (`rd/service/pop.mbt:386`). Probe output: `del_only_projection=256 CAP_FLUSH=256`.
- No certificate can yield service bits 2 and 13–19 (`unreachable_service_bits=[2, 13, 14, 15, 16, 17, 18, 19]`). That covers all five owner-approval operations, `plan:approve` and `sign:recover`.
- `to_contract_scope` unions the masks of all rules, so a leaf with `recall` on workspace A and `checkpoint` on workspace B gets both on both [reader-run].
- The bridge ORs `extra_service_caps` into the scope and accepts `is_revoker`, `is_approval_leaf`, `namespace_override` and `extra_caps` from its caller.
- Deleting the incoming holder's `extra_service_caps` (line 526) makes Task 6.1 fail at line 864 with `3 != 5`: `sign:recover` is denied for the real certificate.
- Fix: define one total mapping from PKI bits to service bits (separate `flush:delete`; add the missing operations or remove them from the service); authorize per rule with `cap_authorizes_concrete`; delete the widening parameters; make Task 6.1 pass on certificate-derived scope alone.

**RB-05 — high — the provider half of DMT-024 scenario 2 (Task 6.1) cannot fail, and `sign:recover` is not bound to its reservation.** `rd/v030_integration/moon.pkg:5-16`; `rd/v030_integration/integration_wbtest.mbt:662-675, 722-726`; `rd/service/service.mbt:2501-2507, 3068-3119, 3156`. [reader-run]
- The spec control is "Exercise SCR-035, SCR-037 and sign.recover in the same trace". The package imports no `crypto_custody` or `crypto_sessions`.
- The test inserts the reservation itself through `create_provider_reservation`, an unauthenticated `INSERT OR REPLACE`. The table is referenced at lines 214, 2507, 2550 and 3156, none inside `commit_holder_transfer` (2583-3067), so "still reserved" holds whatever the transfer does.
- `reservation_id` is a separate argument compared with nothing in the signed body: a request signed with args `["res-A"]` reconciled `res-B`.
- The status test (3111) runs before `BEGIN IMMEDIATE` (3120), and the `UPDATE` (3156) has no status guard.
- The "SMT guard agrees" assertion passes `not_revoked = false`, which is false for any epochs.
- Fix: drive a real pending signing intent through the custody and session providers in the trace; take the reservation id from the signed target or args and compare `intent_digest_hex`; use `UPDATE ... WHERE status='reserved'` with `changes()==1`; create reservations by `INSERT` from an authenticated path.

**RB-06 — high — no PKI identity can pass `tenant_store`; Task 6.2 uses hand-built identities, and tenant-store writes check no lease or holder.** `rd/tenant_store/tenant_store.mbt:397, 1695-1707, 2001-2014`; `rd/tenant_store/types.mbt:252-263, 295-307`; `rd/v030_integration/integration_wbtest.mbt:956-957, 1008-1013, 1049-1075`. [reader-run]
- PKI instance ids are 16 bytes (32 hex); `TenantStore::open` needs 64 hex. The certified namespace is `tenant:<t>/<w>`; the store expects `<t>/<w>`. A verified chain passed through `tenant_caller_from_verified_pki` gets `INSTANCE_MISMATCH`, then `NAMESPACE_SCOPE_DENIED`.
- The test titled "PKI-scoped" builds every caller as a literal record with `cert_der_sha256 = sha256("cert-"+tag)`.
- `kg_ingest_hydrate` and `checkpoint_workspace` call only `authorize_tenant_caller`. The test's writer is not the bootstrap holder, holds no lease, and publishes two generations.
- Mount loss is a probe flag; the generation-1 readers' files stay on disk.
- Fix: use one instance-id and namespace encoding across `pki`, `service`, `migration` and `tenant_store`; drive Task 6.2 from `verify_certificate_chain`; require a verified lease and the holder epoch inside the publishing transaction (DMT-016, DMT-017, DMT-024).

### X.509 authority (capability 1)

**RB-07 — high — a 6-byte DER input aborts the process.** `rd/pki/der.mbt:180-185`; `rd/pki/hash.mbt:278-279`. [reader-run]
- Input `30 84 7f ff ff ff`: `self.pos + content_len > self.end` wraps in 32-bit `Int`, the check passes, and `slice_bytes` calls `FixedArray::make` with a negative length (SIGABRT).
- It is reached from `verify_certificate_chain`, `parse_ed25519_spki_der` and `apply_planned_rotation`. DMT-004 requires rejection.
- Fix: test `content_len > self.end - self.pos`; cap length octets at 2; make `slice_bytes` refuse negative or out-of-range arguments; add the vector as a test.

**RB-08 — high — `renew_session` reissues a seat with any scope the CA holds, to an unproven key.** `rd/pki/enrollment.mbt:493, 542, 588-601`. [reader-run]
- The only scope check is attenuation against the issuer CA; the prior leaf's scope is not stored. The fresh key is checked for curve validity only.
- A reader seat was renewed into checkpoint and holder-transfer authority on another workspace with tenant quotas, and the prior record stayed active. This breaks DMT-006 and DMT-023.
- Fix: store the issued scope in `IssuanceRecord`; require the renewed scope to attenuate within it; require a renewal-domain signature by the fresh key; deactivate the prior record.

**RB-09 — high — Master signer isolation is a label the caller writes, and all authority state is heap-only.** `rd/pki/vault.mbt:112-118, 142-158, 429-448`; `rd/pki/bootstrap.mbt:103-134, 324-328`; `rd/pki/moon.pkg`. [reader-run]
- `caller_allowed_for_role(Owner(_), Master)` is true for any string in a `pub(all)` enum. A handle built from public values plus `Owner("mallory-not-the-owner")` obtained a Master signature that verifies under the pinned key.
- `TrustStore` and `EnrollmentRegistry` have no load or save (the package imports no I/O). The DMT-001 crash, race and restart controls run on one live object and cannot fail; consumed tickets and used serials are lost at exit.
- Fix: the signer authenticates the caller (peer credential or vault-side authorization) against the pinned owner policy; persist intent, anchors, epochs, tickets and serials atomically; test with a real reopen and two processes.

### Service (capability 2)

**RB-10 — high — revocation fails open in three places.** `rd/service/service.mbt:487-495, 966-968, 994-1013`. [reader-run]
- `open` re-creates a missing high-water witness from the database with no rollback flag. Restore an older database, delete the witness, and a revoked session gets a lease (`rollback_detected=false`).
- The chain walk ends with "not revoked" at an issuer that is not enrolled (`None => break`).
- `is_revoked_entry` returns `rc == 100`, so BUSY or IOERR reads as not revoked.
- These break DMT-014 and DMT-015. Fix: create the witness only for a new database; deny when a non-empty issuer is missing; deny unless the step returns `SQLITE_DONE`.

**RB-11 — high — approvals and revocations are not confined to the signer's tenant.** `rd/service/service.mbt:3313-3334, 1411-1436, 1518-1538, 609-613`. [reader-run]
- An approval leaf of tenant `evil` approved `kg:reset` on `pfm/pfm`, and it executed.
- A Tenant CA of `evil` revoked a `pfm` session; its short `next_update` then made every tenant fail with `REVOCATION_VIEW_STALE`.
- These break DMT-009 and DMT-010. Fix: require `target_within_cert_scope` for the approver and for each revocation target (Master excepted); apply the stale-view denial per issuer chain.

**RB-12 — high — the publication guard does not recheck the approver, expiries or quotas.** `rd/service/service.mbt:3782-3794, 4186-4264`. [reader-run]
- The guard's approval step rechecks the live plan and target revision and consumes the approval. It does not look up the approver certificate or any expiry; the quota test is at admission only.
- Stage `kg:reset` with a valid approval, revoke the approver, commit: `Ok(Executed gen=2)`. `design.md:5` requires revocation, approval and resource limits at publication.
- Fix: repeat approver validity and revocation, approval and request expiry, requester validity, and the byte and inode ceilings inside the commit transaction.

**RB-13 — high — every admitted verb applies the same state change, so a reader can void owner approvals.** `rd/service/service.mbt:4422-4439, 4523-4560, 1943-2214`. [reader-run]
- `apply_workspace_effect_tx` sets `generation`, `target_revision_hex` and `effect_count` for any verb; `args_cbor` is never interpreted.
- A reader seat's `context:recall` moved generation 1 → 2. A previously signed owner approval then failed with `APPROVAL_TARGET_REVISION_CHANGED`.
- `issue_recall_lease` verifies no signature, no challenge and no delivery record (DMT-016).
- Fix: route by verb; non-mutating verbs change nothing; issue a lease only from an admitted, signed `context:recall`.

**RB-14 — high — the acceptance tests do not assert the MUST denials.** `rd/service/service.mbt:3588, 2770-2778`; `rd/service/service_wbtest.mbt`. [run]
- With the `ARGS_DIGEST_MISMATCH` check disabled, 13 of 13 `service` + `v030_integration` tests still `passed`. With the holder-transfer signature result ignored, 13 of 13 still `passed`.
- The reader's single-line mutation runs found 41 surviving checks in all, among them the approval signature (3355-3359), the revocation batch signature (1438-1441), request expiry (3597), capability (3610) and scope (3619). Its eight control mutations were each killed.
- DMT-007 says "Change one signed field at a time." Fix: one negative test per check, asserting the specific `error_code` and unchanged `generation` and `effect_count`.

### Tenant store (capability 2)

**RB-15 — critical — a repeat bootstrap rebinds an existing tenant's uid, limits and mount, and can write into another tenant's mount.** `rd/tenant_store/tenant_store.mbt:938-975, 1113-1143, 1437, 1566-1572`. [reader-run]
- The durable row is `INSERT OR IGNORE`; the in-memory registries are overwritten from the request. The slot's tenant is compared only with the request's own tenant field.
- A tenant-alpha CA with `CAP_TENANT_BOOTSTRAP` set uid 6666, limits of 10^12 bytes and tenant-beta's mount path. `kg_gen0.sqlite` for tenant-alpha then existed inside tenant-beta's mount. This breaks DMT-010, DMT-011 and DMT-025.
- Fix: for an existing tenant, load the durable row and refuse any difference; take mount slots from a provisioned registry and refuse a path or `(dev, mnt)` bound to another tenant; check `caller.principal_uid`; attenuate limits within `caller.scope.limits`.

**RB-16 — high — the session ceiling is never enforced, and quotas reset.** `rd/tenant_store/confinement_quotas.mbt:837-851, 983-986`; `rd/tenant_store/tenant_store.mbt:589-649, 1575-1585, 2731, 2835-2842`. [reader-run]
- The quota is charged to a free `session_id` argument that is never compared with `caller.session_id`; `caller.scope.limits` is not read. A leaf limited to 1 pinned generation held 3.
- Pinning once under tenant-beta's session id locked tenant-beta out with `CROSS_TENANT_DENIED`, also after release.
- Bootstrap writes before the reserve and discards a denial (`Err(_) => ()`): limits of 1 byte still produced a 151,552-byte generation. Usage is 0 after every reopen.
- These break DMT-011 and DMT-028. Fix: key the ledger by `(tenant, caller.session_id)`; register certificate limits before the first reserve; reserve before any write and fail on denial; rebuild usage on open.

### Cryptographic foundation and custody (capability 3)

**RB-17 — critical — nonce custody is not durable; the same key and nonce can seal two messages.** `libs/crypto_custody/provider.mbt:1175-1199, 1255-1262, 181-183`; `libs/crypto_custody/journal.mbt:174-191, 230-346, 665-911`; `libs/crypto_custody/moon.pkg`. [reader-run]
- The step commented "Durable pre-dispatch journal write" pushes to in-memory arrays. The package has no I/O; the only exit is `export_journal_snapshot()` after the output exists.
- Run: snapshot, seal `m1` under nonce N, restore the snapshot, seal `m2` under N. Both succeed.
- The snapshot has no count, checksum or end marker: a file cut to header + KEY restores, and the same request id runs again.
- Nonces are compared as raw strings, so upper-case hex of the same bytes is a new nonce.
- These break SCR-015, SCR-022 and SCR-035. Fix: a mandatory durable sink called fail-closed after `record_pending` and after the outcome; frame the snapshot (count plus hash, reject duplicates); validate and normalize nonce hex.

**RB-18 — high — the provider does not bind intent, and its "PKCS#11" backend is in-process HMAC.** `libs/crypto_custody/provider.mbt:201-254, 528-557, 932-966, 978-1096`. [reader-run]
- `request.intent_digest` is compared only with an earlier journal entry, never with the payload. A request whose intent is "pay 1 coin to alice" signed "pay 1000000 coins to mallory" and journaled the first as resolved.
- Every operation on every backend is `hmac_sha256_internal(slot.secret, ...)`. The PKCS#11 path differs only in the tag `PKCS11_CKM_EDDSA`, and the public `set_session_state(Online)` skips login.
- `create_key(policy, b"")` yields a key computable from public ids.
- These break SCR-022. Fix: recompute the intent digest over `(op, key, epoch, nonce, payload)` and reject on difference; name the backend as a simulation or call a real token; make the session and fault setters test-only; require a 32-byte seed.

### Execution engines (capability 4)

**RB-19 — high — a 40-byte module aborts the Wasm validator.** `libs/crypto_vm/wasm_decode.mbt:599, 609-612`. [reader-run]
- `local_types.length() + count > max_locals_per_func` wraps for `count = 0x7FFFFFFF`; the loop then allocates until the runtime aborts. Body bytes: `01 FF FF FF FF 07 7F 0B`.
- This breaks SCR-009, and SCR-007 uses the same validator. Fix: test `count > max - local_types.length()`; add tests at 255, 256, 257 and `0x7FFFFFFF`.

**RB-20 — high — the consensus package gate does not traverse imported sibling packages.** `libs/crypto_vm/capability_gate.mbt:425-439, 627, 676-712`. [reader-run]
- An import passes when a manifest exists, but only `moon.mod` dependencies are enqueued. Root `app/root` importing same-module `app/util` with `extern "C"` returned `Ok` with `checked_packages=[app/root]`.
- SCR-007 names the transitive graph. Fix: traverse `imports` as edges; treat an import whose manifest was not visited as a violation.

**RB-21 — critical — the artifact registry wraps the provider's long-lived AEAD key to every recipient.** `libs/crypto_jobs/provider.mbt:879-885, 938`; `libs/crypto_jobs/registry.mbt:387-401`. [reader-run]
- The payload is sealed with `raw_key`, and `raw_cek_bytes = Bytes::from_array(raw_key)` is wrapped per recipient.
- A recipient of artifact 1 unwrapped the provider key and decrypted artifact 2 (`plaintext_matches=true`), although `export_secret` is denied.
- This breaks SCR-036 and SCR-022. Fix: a fresh CEK per artifact; wrap only that; test that a recipient of A cannot open B.

**RB-22 — critical — the threshold session authenticates nothing, and its "signature" is a hash.** `libs/crypto_sessions/session.mbt:196-309, 492-571`; `libs/crypto_sessions/digest.mbt:458-498`; `libs/crypto_sessions/types.mbt:134-151`; `libs/crypto_sessions/provider.mbt:851-899`. [reader-run]
- The sender is the self-declared route field, checked against the roster only. `receive_share` checks binding fields and string size. `finalize_internal` hashes the receipts.
- An outsider's forged commitments and shares for `alice` and `bob` produced a `ThresholdSignature` with suite `FrostEd25519`.
- Restoring an older journal snapshot issued a second share for one nonce.
- This breaks SCR-037; `design.md` requires authenticated transport and a real provider journal. Fix: implement key shares, share verification and aggregate verification with a keyed authenticator per message, or rename the profile, suite and types as a state-machine prototype; write the journal ahead and refuse older snapshots.

**RB-23 — critical — the coordinator applies a worker-supplied effect verbatim.** `libs/crypto_execution/coordinator.mbt:955-989, 1009-1017`; `libs/crypto_execution/types.mbt:478, 503, 532`. [reader-run]
- `validate_attempt_against_staged` checks only the versions the reply lists. The reply types are `pub(all)`.
- A reply with `observed_versions: []`, `gas: 0` and a write minting 1,000,000 to `mallory` was reused, sealed and published: `root_equals_serial=false`.
- This breaks SCR-024, SCR-025 and SCR-027. Fix: make `SpeculativeAttempt` package-abstract; at the cursor require `observed_versions` to cover declared reads and writes, and `effect.writes` to stay within declared writes.

**RB-24 — high — the executed payload is bound to nothing signed, and the "signature" is an unkeyed public hash.** `libs/crypto_execution/precheck.mbt:10-28, 73-108`; `libs/crypto_execution/profiles.mbt:415`. [reader-run]
- The tag and `payload_digest` cover `payload_bytes`; `payload: raw.payload` is copied unchecked. Swapping the payload gave the same `payload_digest`, `block_id` and `receipt_root` with a different `state_root`.
- `compute_tx_signature_tag` is a public SHA-256 of public fields, and ownership is `owner != tx.sender()` on a self-declared string.
- This breaks SCR-026 and SCR-032. Fix: derive the signed bytes from the full `TxPayload`, gas limit and declared sets inside `public_precheck`; verify a real signature under the sender's registered key.

**RB-25 — high — Int64 wraparound mints value and evades the block gas cap.** `libs/crypto_execution/profiles.mbt:121-136, 423, 456-458, 816-817`. [reader-run]
- Input 100 with outputs `[2^63-1, 2^63-1, 97]` and fee 5 is `Applied`. `base_gas = -50` followed by 60 fits a cap of 20.
- The serial fold shares the code, so parity cannot see it. This breaks SCR-029 and SCR-038. Fix: checked addition everywhere; reject negative gas components.

**RB-26 — medium — four SCR controls compare a model with itself.** `libs/crypto_execution/replay.mbt:403-408, 761-793`; `libs/sim/v030_replay.mbt:1094-1875`; `libs/sim/moon.pkg`; `libs/crypto_execution/publication.mbt:34-75`. [read]
- `ParallelPrecheck` shares one match arm with `Serial` (SCR-033).
- The speculation gate's "measured benefit" is a closed formula over each transaction's self-declared `work_units` (SCR-034).
- `libs/sim` does not import `crypto_execution`; `v030_replay` injects faults into a node model written inside the simulator (SCR-015).
- `BlockWriter` is in-memory with a public fault flag (SCR-032).
- Fix: implement the mode or remove it from the gate and tests; feed measured numbers; drive `Coordinator`, `BlockWriter` and `StateStore` from the simulator and pin one trace digest.

### Algebraic protocol vocabulary (capability 5)

**RB-27 — high — the ALG-010 proof gate is skipped when an optional field is `None`.** `libs/protocol_vocab/replacement.mbt:144-156, 237-254`. [reader-run]
- A `SecureEmulation` claim with evidence `{proof_id: "just-a-name", receipt: None}` returns `ClaimAccepted`. So does one whose receipt holds a `disproved` goal when `required_prelude` is `None` (the `_ => ()` arm).
- The claim digest omits the evidence, so both digests are equal. This upgrades a non-proved outcome (repository Invariant 2).
- Fix: for `SecureEmulation` and `PrivacyTransfer` require all three fields and `is_strictly_proved`; take the prelude and candidate digest from the verifier; put the evidence into the digest.

**RB-28 — high — seal admission never reserves, the shipped profile cannot admit an independent pair, and a one-use authority can be spent twice.** `libs/protocol_vocab/composition.mbt:772-785, 962-969, 1160-1192`; `libs/protocol_vocab/pilot.mbt:441-449`; `libs/protocol_vocab/protocol_vocab_wbtest.mbt:308-328, 420`. [reader-run]
- `admit_protocol` has no `reserve_nonce` call: two jobs on one physical nonce were both admitted.
- With `build_seal_profile()`, two seals on different nonces raise `DuplicateOneUseAuthority("nonce-auth")`. The positive test builds a private two-primitive registry.
- `Seq(Copy(base), Tensor(Seq(Convert, spend), Seq(Convert, spend)))` is admitted.
- These break ALG-002, ALG-003, seal.admit and seal.reserve. Fix: reserve atomically inside `admit_protocol`; derive one-use identity per instance; track authority ids as a multiset on each path.

**RB-29 — medium — projection and agreement checks are partial.** `libs/protocol_vocab/projection.mbt:123-158, 412-466`; `libs/protocol_vocab/semantics.mbt:1177-1223`; `libs/protocol_vocab/protocol_vocab_wbtest.mbt:1950-1960`. [reader-run for the first item, read for the rest]
- The uninformed-branch check records a role's first action and does not search past it. A role that does `x` on both branches and then `y` or `z` is accepted (ALG-004).
- `compute_revision_binding` takes only the `BoundedSession`. Registry and profile revisions are free strings in that session, so the EARS and Quint digests are not bound to the checked term, registry or profile (ALG-005).
- `compare_admission_with_serial_reference` computes its reference with the same `admit_prepared`, and the test passes one closure as both sides, so `SerialParityOk` cannot fail (ALG-006, ALG-007).
- Fix: compare the role's whole local behaviour up to notification; bind `description_digest` and the registry and profile digests into the artifact digest; use an independent serial evaluation and add a diverging case.

### Proof receipts (capability 6)

**RB-30 — medium — SCR-010 has a validator and no producer.** `libs/mars/src/proof_receipts.mbt:88-105, 501`; `libs/mars/cmd/moon.pkg`; `libs/crypto_types/contracts.mbt:319-340`; `openspec/changes/selune-v030/verification/receipts/v030-moon-prove.receipt.txt`. [read]
- No code builds a `ProofReceipt` from `moon prove` output (nothing references the `.proof.json` or `.mlw` files). `libs/mars/cmd` imports `src/syntax`, `src/checker` and `src/emit`, not the package holding the validator. `./bin/selune prove` emits no receipt.
- The release's own prove receipt holds aggregate counts only: no goal ids, Why3 digest, prelude digest or tool versions.
- `is_strictly_proved`, which RB-27's gate calls, has no expected goal set, so one proved sibling goal passes. Task 4.5 is checked.
- Fix: generate the receipt from the real run (goal ids, spans, digests, versions), validate it in `mars check`, add the expected goal set, and commit that receipt in place of the text log.

## 3. Non-Blocking Notes / Disclosed Open Scope

Found sound (not exhaustive):

- **Proof kernels:** contracts are non-trivial (quantified loop invariants, two-step lemmas), carry no axioms or assumptions, and are `proved` under both preludes.
- **Ledger honesty:** all 141 rows are `status open`; the three new evidence blocks carry `label measured` and name no Lean result; task 6.3 is unchecked. I found no over-claim.
- **PKI:** DER strictness apart from RB-07, chain and role order, exact `pathLen`, keyUsage, EKU, Name Constraints, pairwise attenuation, quorum and rotation; RFC 8032 vectors, `S < L`, canonical and small-order checks.
- **Crypto foundation:** limb and U256 arithmetic identical on four targets; canonical codec, varint, strict UTF-8 and injective transcripts; SHA-256 padding boundaries; scoped views, C bounds, generation handles and zeroization; depth-256 SMT proofs; SQLite WAL with `synchronous=FULL` set, read back and enforced.
- **Execution:** Wasm typing, metering before effect, ceilings, integer semantics, and trap rollback with root-unchanged assertions; ticket fencing; idempotent publication; ChaCha20-Poly1305, X25519, Ed25519 and HKDF against RFC vectors.
- **Service and store:** request signature, peer credential, challenge replay and connection binding, single-use approval, and the holder fence at commit each kill their mutation; single-generation pinning; verified same-generation SSD fallback; id and path confinement.
- **Vocabulary:** `Seq` boundary typing; the trace checker never accepts an unsupported step; nothing claims checker soundness or completeness.

Notes:

1. The proof kernels are standalone models. The nine new `multitenant_prove.mbt` kernels have no production caller; the only calls are in `integration_wbtest.mbt:678, 723, 1154, 1203` with literal arguments. Their `*Model` rows are correctly open.
2. Quint results are bounded simulation, not proof. No mutant violates `invQuotaAndIsolation`, and its `masterSignCalls == 0` conjunct is constant (`dreamscape_multitenant.qnt:76, 846-849`; no action changes the variable). `deterministicLimit`, `boundedWorkers` and `shareAfterSpend` also have no killing mutant. The five Dreamscape mutants each change one flag on line 800.
3. `GOALS.json` says `mars_rows_total: 146`; the checker reports 150. `MARS.md` still describes two witnesses and four mutants; the ledger now has three and nine.
4. The three receipts share one `TIMESTAMP_UTC` to the second, and no generator script is committed. All totals I re-ran reproduced.
5. `verify-mars.sh` uses the `mars1` on `PATH`, installed from another repository commit. The candidate's own binary gives the same result.
6. `libs/crypto_ffi/evidence-binding.json:3-18` names `libmbcrypto.a/.so`, clang and `-O2`. The package links `mbcrypto_stub.c` (`moon.pkg:11`), built by the system `cc`. The source is the same, but the 3,218 C assertions run on a different object, and no repository target runs the sanitizer build the file claims.
7. The SCR-002 gate reads its pass threshold from the receipt it judges and has no caller (`libs/crypto_core/ct_evidence.mbt:566-583`). No target is claimed as admitted. Fix it before any admission.
8. The two Ed25519 verifiers differ: `rd/pki/ed25519.mbt:574-578` rejects a small-order R; `rd/service/crypto_ed25519.mbt:632-636` does not. A third copy is in `libs/crypto_jobs`.
9. Test and fault hooks are part of production signatures (`fault`, `mount_probe`, `crash_point`, `set_fault_mode`, `inject_next_fault`, `sqlite_inject_process_loss`).
10. Smaller reader findings that I did not re-read and do not block on:
    - `ValidatedModule` is `pub(all)`.
    - The trace checker reports the wrong index for a step-sequence error (`libs/protocol_vocab/trace.mbt:210-219`).
    - Int64 overflow in history-distribution comparison (`observation.mbt:368`).
    - `register_workspace` is `INSERT OR REPLACE` and can lower the holder epoch.
    - `TenantStore.revoked_certs` is process-local.
    - SQLite bind results are discarded in several places.
    - `recall_exit_code` is the constant 0 (`rd/pki/enrollment.mbt:945`).
11. Four Python files exist under `games/selunecraft/tests/live_harness/`. They are outside this diff.
12. Legitimately open and not blocking: all Lean kernel proofs, target timing evidence (SCR-002), release provenance (SCR-023, task 6.3), and production-host cross-UID and transport checks.

Not examined or not re-run:

- `libs/crypto_jobs/admission.mbt`; most of `rd/migration/vault_cli_workflow.mbt` beyond lines 380-483; `QuintFixtureProfile`; `rd/tenant_store/projections_grants.mbt:378-1070`.
- `csrc/test_mbcrypto.c` was not re-run. The `libs/ramdisk` native 362-test total, `libs/sim` 71 and the `libs/mars/src` totals were not re-run.

Housekeeping: every scratch copy, build directory and reader report under `/mnt/ai-scratch/mbt-cells/audit-check-seat-b-r1/` is deleted (256 KiB at the end; the build directories were removed earlier). Eight `/tmp/selune-v030-integ/task6*` directories predate this review and were left alone. A reader's two abort reproductions for RB-07 may have left core files in systemd-coredump, which an agent cannot remove.
