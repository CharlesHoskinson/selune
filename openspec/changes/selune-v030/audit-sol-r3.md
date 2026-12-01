Overall Verdict: REQUEST_CHANGES

## Candidate Verification

- Evidence HEAD `216644a65d9b1c856cfb956a4b31484a1922ad47`, tree `0574bca6a107486c2bc1d7674efdc0f188ced97b`. The R3 receipts name implementation commit `2beab4419b4473e259750e678391454d892f9efe`, tree `85a5390defd2ce1df139c389faafd0c3e592c6c4`.
- Independent `git diff d00c92d..216644a` SHA-256 was `9fe38c10799c458c9fb5f5d55618036e82d811fe021da9a60f5bf46f6baf8a20`. All 96 numstat rows matched `INDEX-r3.tsv`. The delta adds or changes zero Python files. The reviewed production, proof and release paths contain no tracked Python files. The SelûneCraft held-out subtree remained `3713c57f8dd7ed987e57f92f06094628ef6e260c`.
- The three tracked clean-tree receipts each report `GIT_DIRTY false` and `VERDICT PASS`. Their SHA-256 values matched the ledger pins at `openspec/changes/selune-v030/obligations.mars:1949,1957,1965`. These were respectively `985faa9af889f8f5ddcb752f1b505a2e137703cf6f6716e4bbb6ca189f7db10d`, `fb2a96c14e3e8a553b767ab9d2edfe1980de081d8db5129d90a6c7a2a49e4e59` and `3ab1e08e582e5d27359c10ce942821f800b2559c98ad89990626d0639743d0da`.
- Rebuilt `./bin/selune` in scratch. For both packages and preludes, ran `prove --derive-policy` separately from `prove --emit-receipt`. All eight outputs matched the tracked JSON files byte for byte. Verified the tracked receipts using the freshly derived policies. The gate accepted 33 default and 63 machine-int RAM-disk leaves and 15 crypto leaves per prelude. The wrong-prelude control returned exit 1 with `PreludeDigestMismatch` and `PreludePolicyMismatch`. The 63-leaf count fixes the R2 ledger discrepancy. The independent policy's scope remains a blocker below.
- `mars check obligations.mars --fresh` reported 150 rows, zero diagnostics and zero stale sources. `verify-mars.sh --exercise` passed with 79/79 source coverage, three model witnesses and nine distinct mutants with expected violations. All six direct Dreamscape Quint scenario tests passed. The tracked signing projection typechecked.
- Native proof CLI tests filtered on `sol_v030_02_*` passed 2/2, including the real caller/dependency path and negative controls. All four `v030_cli_*` whitebox tests passed. The protocol vocabulary suite passed 20/20 on each of native, Wasm, Wasm GC and JS.
- Independently used the rebuilt public Dreamscape executable with an isolated external Ed25519 test signer. `--vault-cmd` forwarded provider exit 75 as `VAULT_LOCKED`, then initialized successfully after unlock. A separate process reported the same anchor fingerprint. The service directory had no `custody.salt`. Two `tenant bootstrap` processes using `DREAMSCAPE_VAULT_CMD` returned the same intent, receipt and genesis hash. The second reported `idempotent_replay=true`. Reader enrollment succeeded.
- The live query for `ws-selune-v030` returned one AuditGate entity at generation 5 through `ssd_authoritative_fallback`. A separate immutable SQLite read verified the RAM projection at generation 5 and ontology version 5, with 296 nodes, 624 edges and graph digest `857c9ae600790937b8c6ddedda5de47733d366f8222aeef10d11d7a8ec6d5bd6`. The isolated CLI run exercised fallback and the SQLite read verified RAM contents.
- Git porcelain status was empty before and after verification. The supplied research directory has no Git working tree. Both source directories remained read-only. Scratch cleanup removed the review's temporary directory and about 0.92 GiB of files.

## Round-2 Residual Closure Matrix

| ID | Status | Evidence |
| --- | --- | --- |
| SOL-V030-01 | OPEN | External signer selection, the locked-provider denial and deterministic bootstrap retry pass. The targeted suite also passed changed-origin denial and the injected prepublication failure check. The public KG path still permits inconsistent publication under concurrent writers. See `libs/ramdisk/cmd/v030_authority_cli.mbt:730–763,1718–1747`, `libs/ramdisk/cmd/v030_authority_cli_wbtest.mbt:379–409,876–887` and `libs/ramdisk/cmd/main.mbt:8496–8522,8618–8651`. |
| SOL-V030-02 | OPEN | The producer now records positive Why3 leaf verdicts, independent compiler emission and real import evidence in the tested fixture. The strict gate still accepts root coverage without independently establishing the complete split-leaf set. See `libs/mars/cmd/proof_receipt_cli.mbt:1730–1741,1961–2018` and `libs/mars/src/proof_receipts.mbt:347–350,803–881`. |
| SOL-V030-03 | OPEN | The verifier now checks the claim digest, pinned WhyML and expected goal labels. Its purported contract check compares a separate evidence array against the policy. The proof goal record supplies no contract digest or equivalent verified binding. See `libs/protocol_vocab/replacement.mbt:575–615,629–661` and `libs/crypto_types/contracts.mbt:295–315,319–383`. |

## Remaining Release Blockers

### SOL-V030-01 — Concurrent public KG ingest can publish different graphs for one generation

Two ordinary ingests can each back up the same current SSD database and compute the same next generation on separate staged databases. The generation check compares two copies of the staged generation value. The workspace registry lock covers registry access only. It ends before the live SSD and RAM renames. No generation recheck or common publication lock spans those renames. See `libs/ramdisk/cmd/main.mbt:1306–1324,8496–8522,8618–8643` and `libs/ramdisk/kg_ontology.mbt:4573–4581`.

If the final SSD rename comes from one writer and the final RAM rename from the other, both commands can return success with the same generation and different digests. The final RAM check covers file type, device and mode. The reader's generation and digest checks then reject the mismatched RAM projection and use SSD fallback. DMT-027 also requires successful publication of a matching pair. The passing prepublication injection check establishes that the previous generation survives that specific failure. See `libs/ramdisk/cmd/main.mbt:8607–8651,8954–8983` and `openspec/changes/selune-v030/specs/dreamscape-tenant-runtime/spec.md:151–159`.

Serialize publishers per workspace or reject a stale base generation. Publish one reader-visible generation reference to both verified storage objects. Add coverage for overlapping successful writers and a failure at the publication boundary.

### SOL-V030-02 — Independent policy does not establish all required leaf verdicts

The fresh RAM-disk machine-int receipt contains 63 positive leaves. Its independently derived policy contains 33 expected declaration roots. The matcher accepts an exact root or any descendant of that root. Its coverage loop requires at least one matching record and checks the supplied matches. The count check compares the receipt against its own summary. Neither predicate establishes that every leaf of a split root is present. Imported contract references also populate expected IDs from declaration roots, then apply the same matching rule. See `libs/mars/cmd/proof_receipt_cli.mbt:1416–1425,1727–1741`, `libs/mars/src/proof_receipts.mbt:347–350,803–881,1031–1042,1227–1249` and `openspec/changes/selune-v030/specs/crypto-assurance/spec.md:19–27`.

Derive the complete leaf inventory from pinned Why3 tasks independently of receipt verdicts. Check exact per-contract membership, including imports, and add a split-leaf completeness control. The observed 63/63 proof run is positive solver evidence. The policy still needs to establish that a later receipt covers the same complete inventory.

### SOL-V030-03 — Claim contract digests are still detached from the checked receipt

The statement digest includes the interpretation, observation policy, admitted context IDs, laws, assumptions, bound, simulator relation and privacy premise. The gate compares this digest with the verifier's expected digest. The receipt supplies goal IDs and verdicts, plus its WhyML digest. The per-goal loop then obtains the contract digest from `ce.goal_contracts`, which is an evidence field outside the receipt. No proof goal supplies that digest, and the gate does not require the checked MARS receipt or its verifier-pinned identity. The current check establishes agreement between evidence and policy metadata and leaves the exact proof contract unverified. See `libs/protocol_vocab/replacement.mbt:363–387,575–615,629–661`, `libs/crypto_types/contracts.mbt:295–315` and `openspec/changes/selune-v030/specs/algebraic-protocol-vocabulary/spec.md:112–125`.

Consume a validated proof artifact whose goal records carry normalized contract digests, or consume a verifier-owned attestation that binds those exact goal contracts to the verified receipt and claim statement. Require the joined binding before returning `ClaimAccepted`.

## Non-Blocking Notes

The additional native MARS suite passed 43/44 tests. Its generic commit-queue example self-test required top-level fixture files omitted from the scratch archive. A direct read-only `mars check --fresh` on that example passed with 10 rows, zero diagnostics and zero stale sources. This was separate from the passing v0.3.0 ledger, exercise and proof CLI checks.
