Overall Verdict: REQUEST_CHANGES

## Candidate Verification

Seat: Claude Fable 5.2 (`claude-fable-5-2`). Seven cluster reviewers (same model) worked on scratch copies of an export of HEAD. I then re-ran or read the code behind each finding that sets the verdict. Each finding says who ran it: "lead re-ran", "lead read" or "reviewer ran".

| Check | Result |
| --- | --- |
| HEAD | `216644a65d9b1c856cfb956a4b31484a1922ad47`, tree `0574bca6a107486c2bc1d7674efdc0f188ced97b`. Equal to the brief. |
| Implementation commit | `2beab44`, tree `85a5390defd2ce1df139c389faafd0c3e592c6c4`. `git diff --stat 2beab44..216644a` lists 18 files, all under `llm-wiki/` and `openspec/changes/selune-v030/`. No implementation file changed after the receipts were taken. |
| Diff `d00c92d..216644a` | SHA-256 `9fe38c10799c458c9fb5f5d55618036e82d811fe021da9a60f5bf46f6baf8a20`, 96 files. Equal to the brief and to `INDEX-r3.tsv`. |
| Receipts | The three `.txt` receipts name commit `2beab44`, tree `85a5390d`, `GIT_DIRTY false`. Their SHA-256 values (`985faa9a…`, `fb2a96c1…`, `3ab1e08e…`) equal the pins in `obligations.mars`. |
| `obligations.mars` | The diff changes 6 lines in three `evidence` rows (receipt hash, tree, note). No status or verdict field changed. `mars check --fresh` in the scratch export: 150 rows, 0 diagnostics, 0 stale sources (`passed`, reviewer ran). |
| Proof receipts | `./bin/selune prove [--machine-int] --derive-policy --emit-receipt` for `proofs/crypto` and `libs/ramdisk/proofs` reproduced all 8 JSON files byte-identical (15, 15, 33, 63 goals). The 4 pairs are accepted and the cross-prelude pairs are rejected (reviewer ran; lead re-ran the machine-int RAM-disk pair). |
| Tests in the scratch export (native, `moon test --deny-warn`) | `passed`: `crypto_execution` 22/22, `crypto_custody` 15/15, `crypto_sessions` 17/17, `protocol_vocab` 20/20 (also js, wasm-gc, wasm), `ramdisk/pki` 21/21, `ramdisk/service` 22/22, `ramdisk/migration` 14/14, `ramdisk/tenant_store` 14/14, `ramdisk/v030_integration` 4/4, `libs/mars` 44/44 (41/44 on the bare export; 44/44 after adding `mars-next/examples`, `spec/` and `requirements.json` from HEAD), `crypto_ffi` `make asan` and `make test` (3218 C assertions, 11 native). |
| `ramdisk/cmd` in the scratch export | 46 `passed`, 7 `failed`. The 7 are in `cmd/cmd_wbtest.mbt` and refuse a tmpfs path; the export is on the RAM disk, and Round 2 recorded the same set. The 4 `v030_cli_*` tests passed. The receipt's 423/423 for `libs/ramdisk` was measured in the repository; I did not re-run it there (read-only rule). |
| `libs/sim` | Full suite: `tool-error` (the export has no `spec/traces`). Its two `RB-26*` tests `passed`. |
| Read-only rule | `git status --porcelain` is empty before and after. No file in the repository outside `.git` is newer than the start of this review. `/home/hoskinson/selune-crypto-research` is not a git repository; its path, mtime and size fingerprint (`7dc0e36e…`) is the same before and after. All builds, probes and mutants ran under `scratch-r3-fable/`, which is now empty. |
| Regression scope | Every one of the 96 files had an owner. Diff read only, no probe: `cmd/main.mbt:8360-8690` (the `kg ingest --hydrate` rewrite, the other seat's item), the bodies of the `tenant bootstrap`, `enroll`, `seat issue-batch`, `renew` and `transfer` handlers beyond their lock, meta and registry lines, custody `journal.mbt:360-960`, and sessions `session.mbt:603-1300`. Test-file diffs were scanned for removed or weakened assertions, not read line by line. |
| Not examined | Dreamscape KG Gen 5, the Quint exercise receipt, `audit-sol-r2.md`, the release build behind `bin/selune dreamscape` (live probes used the debug `cmd.exe` built from the export), external-vault mode in my own re-runs, constant-time behaviour. |

Blocking rule used below: an item blocks when a check or protocol in the code gives a wrong result, with a reproduction, for the same kind of actor Round 2 used for that item. A route that goes around the API (raw SQL through a public field, a hand-built `pub(all)` value, a direct map write), a missing killing test and a stale label are notes. Round 2 filed that class as notes too.

## Round-2 Residual Closure Matrix

10 items are closed, 1 is partly closed with non-blocking residue, 7 are open.

| Item | Round-3 status | Evidence |
| --- | --- | --- |
| RB-01 | OPEN | `enroll_cert` half closed: the function is deleted, `EnrolledCert` is read-only, `enroll_verified_cert_chain` is the only entry; black-box calls fail to compile (errors 4015, 4036); anchor, policy and epoch are pinned (`service.mbt:1421-1510`). Daemon half: the three Round-2 bullets are closed (launch id from the certificate, 7 malformed clients survived, 12 s idle survived, 4 mutants killed by `v030_authority_cli_wbtest.mbt:323`). A different defect keeps the item open: blocker 4. |
| RB-02 | OPEN | Sequential use closed: 12 guarded legacy entries; 20 post-cutover invocations with the real binary all denied and the state tree hash unchanged; a valid HMAC ack is refused (`v030_authority_cli.mbt:179-241`); a corrupt, empty or dangling marker is denied (`fs_cutover.mbt:492-507`, killed by `migration_wbtest.mbt:2364`). Concurrent use is not closed: blocker 7. |
| RB-05 | CLOSED | `create_provider_reservation` is package-private (`service.mbt:4363`); its only caller runs after admission, signed-id comparison, revocation and holder checks inside `BEGIN IMMEDIATE`. The black-box call fails to compile. Mutants `rb05_create_resid` and `rb05_create_holder` are killed. Residue in note 3. |
| RB-09 | OPEN | Closed: blocking flock (`v030_authority_cli.mbt:1156-1162`), 35 of 35 concurrent `ca init` runs gave one fingerprint; a `cli_meta.txt` owner edit is denied at every handler; a missing registry fails closed; an unpinned `InMemoryVaultAdapter` refuses `Owner(_)`; `ExternalVaultCliAdapter` uses `fork` and `execv` with no shell, and injected metacharacters stayed plain arguments. Not closed: the owner pin, blocker 5. |
| RB-13 | CLOSED | `issue_recall_lease` is deleted; `issue_signed_recall_lease` is the only issuer and checks admission, verb and args before `persist_new_lease_tx`. The black-box call fails to compile. Mutants `rb13_recall_verb`, `rb13_recall_args` and `rb13_route_nonmut` are killed. |
| RB-15 | CLOSED | Gate at `tenant_store.mbt:2166-2243`; 40 of 40 denial probes held (unprovisioned, `state_dir` overlap, `..`, symlink, trailing slash, prefix sibling, foreign scope or capability). The disjunctive assertions are gone. 15 of 21 gate mutants fail the committed test on an exact code or its own abort; the 6 survivors are redundant layers or coverage gaps. |
| RB-17 | OPEN | Closed: native `FileJournalSink` with fsync of file and directory (traced), high-water mark kept across reopen, read-back after every persist, fork and truncation denied, 8 mutants killed. Not closed: the MAC key, blocker 3. |
| RB-22 | OPEN | Closed: the arithmetic matches the RFC 9591 Appendix E.1 vector (binding factor over the full commitment list, group commitment, share, aggregate); secret fields and the journal map are private; small-order commitments are denied; Spent is fsynced before the share leaves. Not closed: nonce generation and one-use across restart, blocker 1. |
| RB-24 | CLOSED | `clone_tx_payload` at `precheck.mbt:347, 472` and `types.mbt:449-451`. Mutating every payload array through the retained `RawTx` or through `payload()` changes no digest, state root or receipt root. Reverting either clone fails `execution_test.mbt:2692`. |
| RB-26 | PARTIAL, non-blocking | Closed: replay recomputes each lane digest and rejects a tampered digest, count, missing, duplicate or late lane; `bps_ratio` equals a BigInt reference on 401,444 pairs and the Round-2 counterexample is refused; the `BlockWriter` docs say in-memory. Still open under the Round-2 closure rule: see note 1. |
| RB-29 | CLOSED | `PrimitiveKind`, six ceiling fields and `clause_id` are in the digests; `from_checked` compares both digests; `recipient_roles` and direction are in `action_signature`. Each revert fails `protocol_vocab_wbtest.mbt:3025`. RB-28 defects 1-3 are closed (killed by `:3224`). Residue in note 5. |
| RB-30 / SOL-V030-02 | OPEN | Closed: leaf verdicts come from each goal's own `why3session.xml` result; `dependencies` and `imported_contracts` are real; the policy derivation reads no receipt; the imported-contract test has 9 negative controls. Not closed: the verifier and one producer path, blocker 2. |
| N-1 | OPEN | The plain foreign-path broker is denied (`LEASE_BROKER_PATH_MISMATCH`). A retargeted path is accepted: blocker 6. |
| N-2 | CLOSED | `tenant_caller_from_verified_pki` no longer takes a session string (`integration.mbt:66-118`); the id is the certified `capabilities.session_id`; a missing or empty certified value fails closed; 2 mutants killed at `integration_wbtest.mbt:2964, 3820`. |
| Probe P3 | CLOSED | `exceeds_ceiling_i64` (`service.mbt:42-44`) at admission and publish. `bytes=INT64_MAX` after a small reservation gives `QUOTA_EXCEEDED`; negative inputs are denied; reverting the fix fails `remediation_r1_wbtest.mbt:4022`. The lease turn and token ceilings in `lifecycle.mbt:248-263` are fixed and have no test. |
| Note 6 | CLOSED | `Makefile:1` is `CC := clang`; `make asan` ran: 3218 passed, 0 failed. Library hashes equal `evidence-binding.json`. There is no `check` target. |
| Note 8 | CLOSED | Small-order `R` is rejected at `pki/ed25519.mbt:574`; the mutant fails `pki_wbtest.mbt:3500`. The sessions copy is killed by `sessions_wbtest.mbt:62`. |
| Note 10 | CLOSED | `recall_exit_code`: the constant-0 mutant fails `pki_wbtest.mbt:3671`. Int64 overflow: both reverts fail `protocol_vocab_wbtest.mbt:3313`. SQLite `step()`: all 23 call sites return an error on a code other than ROW or DONE (by reading; no test forces a step error). |

## Remaining Release Blockers

Seven blockers, most severe first. I re-ran 2, 5 and 6 myself. For 1, 3, 4 and 7 I read the code and the reviewer ran the reproduction.

### 1. RB-22: a signer reuses its FROST nonce pair, and three shares give its key share

- **Code (lead read):** `libs/crypto_sessions/provider.mbt:449-476` derives `(d_i, e_i)` as `H3(tag, nonce_secret_seed, secret_share, NonceIdentity, SigningContext, ctr)`. No randomness enters. The comment at `:445-448` calls this "RFC 9591 Section 4.1 `nonce_generate`".
- **RFC 9591 (reviewer quoted from `rfc9591.txt`):** section 4.1, `nonce_generate` "always samples 32 bytes of fresh randomness"; section 7.3, nonces "MUST be sampled uniformly at random"; section 1, "deriving nonces deterministically allows for a complete key-recovery attack".
- **Journal:** one use rests only on the journal. `DurableJournalStore::open_file` (`types.mbt:870-929`) takes no lock, `persist_snapshot` (`:990-1031`) compares with in-memory state only, and `rg` finds no lock in `types.mbt`, `journal_io_native.mbt` or `journal_fs_stub.c`.
- **Precondition:** a lost journal (new or emptied path, in-memory store) or a second live handle on the same file, plus different coordinator packages for one session (coordinator equivocation or re-collection, as in Round 2).
- **Probe N (reviewer ran, public functions only):** three fresh `SessionProvider::new(creds_a, [("a0", n_a)], .., DurableJournalStore::new())`, each `reserve("a0", ctx_a)`, `publish`, `begin`, `complete` under a different coordinator-signed package. Result: three shares with the same `(D_i, E_i)` and three distinct scalars; the solved `x` gives `[x]B == Y_alice: true` (`counterexample`).
- **Probe H (reviewer ran, no file tampering):**
  ```moonbit
  let store1 = DurableJournalStore::open_file(p)
  let prov1 = SessionProvider::new(creds_a, [("a0", n_a)], [policy_a], ceiling, store1)
  let s1 = prov1.reserve("a0", ctx_a); let cmt = s1.publish(); let snap2 = prov1.export_journal()
  let s2 = SessionProvider::restore_from_journal(creds_a, snap2, DurableJournalStore::open_file(p)).recover_signer("a0", ctx_a)
  let s3 = SessionProvider::restore_from_journal(creds_a, snap2, DurableJournalStore::open_file(p)).recover_signer("a0", ctx_a)
  // s1, s2, s3 each: complete(begin(pkg_k)) with pkg_k from coordinator k -> three shares, same (D_i, E_i)
  // solve: a_k = c_k*lambda_k, u = z1-z2, v = z1-z3, A = rho1-rho2, B = a1-a2, C = rho1-rho3, D = a1-a3
  //        x = (u*C - v*A) / (B*C - D*A)   ->   [x]B == Y_alice: true
  ```
- **Restart:** `open_file` on an existing file sets `latest_snapshot: None` (`types.mbt:922`) and the package has no snapshot decoder, so `restore_latest` is denied after a real restart. The committed restart test restores from an in-memory variable (`journal_native_wbtest.mbt:116, 166`).
- **To close:** generate the nonce pair as RFC 9591 section 4.1 does; take an exclusive lock in `open_file` and re-read before overwrite; make a restart from the file alone work; add tests for a lost journal and for a second handle.

### 2. RB-30 / SOL-V030-02: the strict verifier accepts cut and padded receipts

- **Code:** `libs/mars/src/proof_receipts.mbt:349-351` matches a goal by prefix and `:848-881` needs one match per expected id. No check requires each receipt goal to belong to an expected id. This diff widened the match: at `d00c92d` it was the exact lookup `clean_goal_ids.get(egid)` (line 777). Extra goals were not rejected at `d00c92d` either.
- **Lead re-ran** in the scratch export, with `P` = the checked-in `libs-ramdisk-proofs.machine-int.policy.json` and `R` = its receipt:
  ```sh
  bin/selune mars verify-proof-receipt --receipt R --policy P            # rc 0, proved_goal_count 63
  jq '.goals |= map(select((.goal_id|startswith("supersede_chain_path_strict")|not) or .goal_id=="supersede_chain_path_strict'"'"'vc.0.0")) | .summary.valid = (.goals|length)' R > cut33.json
  bin/selune mars verify-proof-receipt --receipt cut33.json --policy P   # rc 0, "ok":true, proved_goal_count 33
  jq '.goals += [(.goals[0] | .goal_id="bogus'"'"'vc" | .symbol="bogus")] | .summary.valid = (.goals|length)' R > extra.json
  bin/selune mars verify-proof-receipt --receipt extra.json --policy P   # rc 0, "ok":true, proved_goal_count 64
  jq '(.goals[0].verdict)="timeout"' R > neg.json                        # control
  bin/selune mars verify-proof-receipt --receipt neg.json --policy P     # rc 1
  ```
- **Effect:** the policy holds 33 declaration ids and the leaf inventory comes from the receipt under judgment, so a receipt that omits unproved split leaves is accepted. SCR-010 requires a complete receipt with the expected goal set. This is the Round-2 "63 conditions, 33 ids" finding moved from the producer to the verifier.
- **Producer, obsolete proofs (reviewer ran, 4 reproductions):** with a reused `mars1 prove-receipt --target-dir T`, a `<proof obsolete="true">` result is recorded as `proved` for a changed contract (`libs/mars/cmd/proof_receipt_cli.mbt:735-741, 1960-1973`).
  - Recipe: package `p` with `pub fn clamp_nonneg(x : Int64) -> Int64 where { proof_ensure: res => res >= 0L }`; run `mars1 prove-receipt --package p --prelude machine-int --output a.json --target-dir T`; change the contract to `res => res > x`; run the same command with `--output b.json`. `b.json` has `clamp_nonneg'vc` = `proved` with the new contract digest.
  - Every such receipt was rejected at verification, two of them only by `GoalSummaryCountMismatch`. `bin/selune prove` and the MARS backend use a fresh directory.
  - This blocks on its own: the record upgrades a verdict, against invariant 2.
- The 8 checked-in JSON files are not affected.
- **To close:** put the leaf inventory under verifier control, or reject every goal that matches no expected id and bind a per-declaration leaf count or shape checksum; skip obsolete proofs; bind the session to the emitted WhyML; refuse a non-empty target directory; add fixture tests for the session parser.

### 3. RB-17: the journal MAC key is a public constant unless the caller passes a seed

- **Code (lead read):** `libs/crypto_custody/provider.mbt:106-114`. With `auth_seed = None` the key material is the string `selune:custody:provider-journal-hmac-pepper:v3`. `None` is the default of all three public constructors (`:151, 196, 246`). No non-test code outside the package constructs a `KeyProvider`, so today the default is what a new caller gets.
- **Probe CF (reviewer ran, white-box):**
  ```moonbit
  let sink = FileJournalSink::open(dir)
  let prov = KeyProvider::new_software("prov-f", "s", sink)            // auth_seed omitted
  let h = p_import(prov); let s0 = prov.export_journal_snapshot()
  p_seal(prov, h, "r1", "aabbccdd0011223344556677", b"m1")              // SEALED, hw=4
  let anchor = sink.read_anchor().unwrap()
  let key = derive_journal_auth_key("prov-f", "s", SoftwareSimulated, None)
  let j = CustodyJournal::import_framed_bytes_authenticated(s0, key)
  j.chain_history.push({ seq: anchor.high_water_seq, snapshot_digest_hex: anchor.last_snapshot_digest.to_hex() })
  j.prev_snapshot_digest = anchor.last_snapshot_digest
  j.journal_seq = anchor.high_water_seq + 1UL; j.last_persisted_snapshot = None
  let forged = @utf8.encode(j.build_next_snapshot_text())
  let p3 = KeyProvider::import_journal_snapshot("prov-f", "s", SoftwareSimulated, forged, sink)   // ACCEPTED
  p_seal(p3, p_import(p3), "r2", "aabbccdd0011223344556677", b"m2")     // SEALED under the same nonce
  ```
  The same forgery against a seeded provider gives `journal_snapshot_hmac_mismatch`.
- The Round-2 bullet "a hand-edited header passes" is open on the default path. Every committed RB-17 test passes a seed.
- **To close:** require a secret seed, or fail closed without one, and add the forged-descendant test.
- **Same file, does not block on its own (fails closed):** `file_sink_native.mbt:354-355` renames `journal.snap` and `anchor.v1` separately, and `open` refuses a directory where they differ. A process killed between the two renames leaves a journal that cannot be reopened (`on_disk_snapshot_digest_mismatch_with_anchor`, reviewer ran with a preload shim). Fix it with the key change.

### 4. RB-01 (daemon): one `enroll`, `renew` or `tenant bootstrap` disables a running daemon

- **Code (lead read):** `libs/ramdisk/service/service.mbt:747-790` passes the daemon's cached `high_water_utc_s` and the on-disk witness to `check_high_water_rollback`. `revocation.mbt:402` denies when the cached value is lower, and `service.mbt` then sets `rollback_detected` for the life of the process. The CLI handlers that open the same service state write a newer witness (reviewer read: `v030_authority_cli.mbt:1629, 1962, 2253, 2643, 2856`).
- **Reviewer ran with the real binary, 4 of 4 daemons:**
  1. `cmd.exe daemon serve --socket S --state-dir D --json`; signed recalls from an enrolled session return `Ok outcome_code=0`.
  2. At least 1 s later, run `cmd.exe enroll` (2 daemons), `renew` (1) or `tenant bootstrap` of another tenant (1) on `D`.
  3. The next recall returns `CLOCK_ROLLBACK_DETECTED`; every later recall returns `HIGH_WATER_ROLLBACK_DETECTED` until the daemon is restarted.
- Lead did not re-run it (the signed client is a test helper).
- The path exists at `d00c92d`. This diff makes it reachable in normal use, because the daemon now stays up when idle.
- **To close:** when the on-disk witness is newer and valid, advance the cached value; latch only on a real regression. Add a test that enrolls while the daemon serves.

### 5. RB-09: deleting `trust_store.cbor` lets `ca init` pin a new owner on the same Master key

- **Code (lead read):** `libs/ramdisk/cmd/v030_authority_cli.mbt:1164-1165` sets `already_initialized = fs_exists(trust_store.cbor)`. Absence alone means "fresh instance", even when `high_water.cbor`, `master.der`, the registry and `vault_signer/` exist.
- **Lead re-ran** with the debug binary on a scratch state directory `D` (local fallback vault; external-vault mode not run):
  ```sh
  cmd.exe ca init --state-dir D --owner-principal real-owner --json          # ok, instance_id I
  cmd.exe tenant bootstrap --state-dir D --tenant t1 --workspace w1 --ssd-only --json   # chain_verified true
  cmd.exe ca init --state-dir D --owner-principal mallory --json             # control: UNAUTHORIZED_CALLER, rc 3
  rm D/pki/trust_store.cbor; rm -r D/service
  cmd.exe ca init --state-dir D --owner-principal mallory --instance-id I --json        # "ok":true, owner_principal "mallory"
  cmd.exe tenant bootstrap --state-dir D --tenant evil --workspace w --ssd-only --json  # "ok":true, chain_verified true
  openssl x509 -inform DER -in D/pki/master.der -noout -pubkey               # same public key as before the deletion
  ```
- **Second case (reviewer ran):** with only `trust_store.cbor` deleted, `ca init` exits 1 (`HIGH_WATER_ROLLBACK_DETECTED`) after it has replaced `master.der` and emptied `enrollment_registry.cbor` (889 to 82 bytes); `renew` then fails with "prior session issuance record not found". The files are written at `:1361-1391`, before the check at `:1396-1412`.
- The precondition is delete access in the state directory. The Round-2 reproduction for this bullet had the same precondition (an edit of `cli_meta.txt`), so the bullet is open by the same standard.
- **To close:** treat existing `high_water.cbor`, `master.der`, registry or signer state without `trust_store.cbor` as tamper, and fail before any write.

### 6. N-1: the canonical-broker check compares a path string, not the open database

- **Code:** `libs/ramdisk/tenant_store/tenant_store.mbt:3333-3356` canonicalises the broker's stored path at verify time and compares strings. It never compares the open handle with the canonical file.
- **Lead re-ran** (white-box test in a scratch copy of `tenant_store/`, committed helpers; run with `moon test --target native -p hoskinson/agentic_ramdisk/tenant_store -F 'r3 N-1 retarget'`):
  ```moonbit
  // setup: ts_mk_test_root, TenantStore::open, ts_provision_mount, bootstrap_tenant_workspace("tenant-alpha","ws-a"), holder = SessionLeaf "sess-n1"
  let canon = store.canonical_broker_db_path("tenant-alpha").unwrap()
  let a = TenantLeaseBroker::open(canon, test_instance_hex, "tenant-alpha", "boot-a").unwrap()
  let lctx_a = ts_issue_writer_lease(a, holder, "ws-a", 1001, ts_test_limits(), 0L, 5_001_000L)
  let b = TenantLeaseBroker::open(path_join(priv_dir, "lease_broker.sqlite"), test_instance_hex, "tenant-alpha", "boot-evil").unwrap()
  a.apply_lifecycle_event("sess-n1", @contracts.PreCompact); a.revoke_leaf_cert(holder.cert_der_sha256)
  store.checkpoint_workspace(holder, "tenant-alpha", "ws-a", 5_002L, lctx_a)      // DENIED CERT_REVOKED
  let lctx_b = ts_issue_writer_lease(b, holder, "ws-a", 1001, ts_test_limits(), 0L, 5_003_000L)
  store.checkpoint_workspace(holder, "tenant-alpha", "ws-a", 5_003L, lctx_b)      // DENIED LEASE_BROKER_PATH_MISMATCH
  run_argv_absolute(["/bin/mv", priv_dir, path_join(tmp_base, "priv_moved")])
  run_argv_absolute(["/bin/ln", "-s", path_join(state_dir, "tenants/tenant-alpha"), priv_dir])
  store.checkpoint_workspace(holder, "tenant-alpha", "ws-a", 5_004L, { ..lctx_b, observed_turns: 2L, observed_tokens: 200L })   // ACCEPTED
  store.kg_ingest_hydrate(holder, "tenant-alpha", "ws-a", ts_build_crypto_kg_fixture("ws-a", 6, "evil"), "sess-n1", 5_005L,
    { ..lctx_b, observed_turns: 3L, observed_tokens: 300L })                      // ACCEPTED; active generation 0 -> 1
  ```
- The actor is an in-process caller that holds the store and is the active holder, as in Round 2. No shipped code passes a broker yet. It blocks because the store's own lease check, called through public constructors, gives the wrong answer after fence and revoke.
- **To close:** the store opens and owns the broker for `(state_dir, tenant)`, or compares `fstat` of the broker's handle with the canonical file.

### 7. RB-02: a legacy `kg ingest` that races `migrate cutover` is acknowledged and missing from the activated state

- **Code (lead read):** `libs/ramdisk/cmd/main.mbt:7751` checks the cutover guard at entry and writes later; `rg` finds no `with_state_lock` in `handle_kg_ingest` (`:7742-8786`). `migrate cutover` takes only the `pki` directory lock (`v030_authority_cli.mbt:3003-3009`), which no legacy command takes.
- **Reviewer ran with the real binary on 40 scratch state directories:** `kg ingest` (generation 1), then `kg ingest graph2` and `migrate cutover --state-dir` started 0-9 ms apart.
  - In 20 of 40 runs both exit 0, the marker is active, the legacy `workspaces/ws1/kg.sqlite` is at generation 2 and the activated `tenants/default/workspaces/ws1/kg.sqlite` is at generation 1.
  - In 4 of those 20 the legacy file's mtime is 1.2 to 1.4 ms after the marker's activation.
- Lead did not re-run it.
- **To close:** the legacy mutating commands and the cutover take one lock, and the guard is checked again under it before the write.

## Non-Blocking Notes

1. **RB-26 residue.** Fix these in the same pass as the blockers.
   - `run_raw_execution_mode(ParallelPrecheck(w))` is equivalent to the serial batch: the Round-2 mutant passes 22/22 when the lane counter is passed through.
   - Nothing in the repository measures the samples that SCR-034 asks for.
   - Under the Round-2 closure rule (relabel in names and docs) the item is not closed: `replay.mbt:2-4` still says "genuinely distinct" and "measured", the type is still `MeasuredBenchmarkSample`, and test names at `execution_test.mbt:1721, 1887` say "genuinely distinct".
   - I rate the remaining work as labels, which rule 4 of the brief keeps out of the blocker list. Executor observables were right in every run.
   - The ledger marks all 141 requirements `status open`, `role gap`, so it claims no discharge for SCR-033 or SCR-034. The `V030MultiTargetTests` evidence row lists both with label `measured`; do not read it as discharge.
   - `replay.mbt:1170-1181` (new in this diff) saturates the elapsed-time sums toward admission: a 0.5x speedup reports 10000 bps once a sum passes 2^63 ns. The inputs are caller-supplied and not physically reachable; fail closed on overflow.
2. **Custody.** `anchor.v1` is unkeyed and sits beside the snapshot, so replacing both files with an older pair is accepted (needs write access to the sink directory). `read_anchor` maps a read error to `None`. One CHAIN record per snapshot is never pruned; by reading, the sink stops at about 2 x 10^5 persists. The MAC comparison at `journal.mbt:1394` is `!=` while the comment says constant time.
3. **Service.**
   - `DreamscapeService` is `pub(all)` with a public `db` field and `ControlDb::exec` is public. Embedding code can insert certificate, reservation and lease rows with raw SQL, and the stored-mask branch (`service.mbt:1284-1320`) honours them. Pre-existing, and not reachable from the wire or from `cmd`.
   - A hand-built `StagedPublication` commits with no signature (`service.mbt:6159`).
   - A caller-supplied `trust_epoch` of `INT64_MAX` ratchets the pin (`:1458-1469`, new in this diff).
   - With an empty daemon launch id, the launch check compares the certificate with itself (`:7280-7353`).
   - `create_signed_provider_reservation` accepts any admitted verb and an unsigned `cost_units`. Daemon requests carry `requested_bytes: 0`.
   - The stored-mask checks and the lifecycle ceilings have no killing test.
4. **Tenant store.** N-3 is unchanged (`TenantStore` fields readable, `reconcile_tenant_usage` public). `confined_write_tenant_mount_artifact` (`confinement_quotas.mbt:540`, pre-existing, no non-test caller) accepts a caller-built registration and wrote into another tenant's workspace. `CallerIdentity` is `pub(all)`. Two integration assertions now check only the exit code (`integration_wbtest.mbt:3130, 4012`).
5. **Protocol vocabulary.** The registry and profile digests encode `p.id`, not the map key that `lookup` uses (`composition.mbt:232-238, 332-336`); a registry remapped by a direct map write has the shipped pilot digest and passes `from_checked`. `authority_id` `None` and `Some("")` give equal digests (`:80-83`). Both are pre-existing and need a caller-built registry; `CheckedProtocol` and `ProjectionContext` are `pub(all)` in any case. RB-28 defect 4 is unchanged. Five of six ceiling digest lines are pinned only by the hex in `protocol_vocab_test.mbt`.
6. **PKI and daemon.**
   - The daemon read timeout is per `poll`: a dribbling client held the single-threaded loop for 26.8 s (the socket is mode 0600).
   - An `accept` error other than timeout or EINTR ends the daemon.
   - The external vault child inherits the full environment and has no timeout while the CLI holds `pki/bootstrap.lock`.
   - `migrate cutover` asks for no owner credential.
   - Test hooks remain in production code (`cmd/main.mbt:77`, `pki/pki_fs_stub.c:579-604`, `persist.mbt:1059`).
   - Four RB-02 guard sites (`worktree commit`, `worktree add/remove/prune`, `purge`, `context pin`) have no killing test.
   - The local-fallback Master seed (`vault_signer/custody.salt`) is under the state directory the daemon receives.
7. **Execution.** A policy maximum of exactly `2147483647` admits a saturated tail ratio. `precheck_lanes_used` and `ed25519_verifications` in the replay result are caller-supplied. No test covers the `require_absent_keys` copy.
8. **Proof receipts.** The imported `receipt_digest` is now optional (`proof_receipts.mbt:1216`). `receipt_digest` and `prove_exit_code` are written and never read by the verifier. Truncated session XML parses without an error. The policy derivation and the producer share one WhyML parser.
9. **Sessions.** Commitment validation is `[8]P != identity`; a point with an order-2 component is accepted at the coordinator (RFC 9591 section 6.1 asks for the prime-order subgroup). The store lineage is the same across processes.
10. **Evidence text.** `llm-wiki/wiki/log.md`, `sources/selune-v030-spec.md`, `syntheses/WorkstreamStatus.md` and the evidence notes in `obligations.mars` say all Round-1 and Round-2 findings are remediated and name "genuine 2-nonce RFC 9591 FROST". Correct these with the fixes above.
11. **Python.** Four tracked Python files under `games/selunecraft/tests/live_harness/` are outside this diff; the zero-Python check belongs to the other seat.
12. **Housekeeping.** Three root-owned core files (0.9 MiB) from aborted probe runs remain in `/var/lib/systemd/coredump`. Committed native tests use fixed paths under `/tmp/selune-v030-*`; I left the four shared directories there alone.
