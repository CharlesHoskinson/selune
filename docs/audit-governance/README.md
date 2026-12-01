# Audit Governance, Knowledge Graph & Crypto/Multicore Ontology

This directory holds Selune's bounded risk-tiered audit governance protocol, its `graphify` knowledge graph, and its Dreamscape-compatible typed ontology for the 3-family Cryptographic + Safe Multicore audit.

## Inventory & Verified Counts (`audit-governance-v2-2026-12-01`)

| Artifact | Path | Counts / Scope |
|---|---|---|
| Dreamscape Typed Ontology | `docs/audit-governance/audit-ontology.json` | **15 classes · 22 typed relations · 142 nodes · 406 edges** (`0` dangling endpoints, `0` duplicate IDs, `0` domain/range violations, `0` orphans) |
| `graphify` Knowledge Graph | `docs/audit-governance/graphify-out/graph.json` | **116 nodes · 275 edges · 11 communities · 7 hyperedges** (`0` dangling endpoints, `0` duplicate IDs/pairs, `0` self-loops, `0` orphans) |
| Interactive Graph Export | `docs/audit-governance/graphify-out/graph.html` | Regenerated `vis-network` HTML graph covering all 116 nodes and 11 communities |
| Graph Audit Report | `docs/audit-governance/graphify-out/GRAPH_REPORT.md` | Community counts, top 12 god nodes, 7 hyperedges, and cross-domain bridges |
| Ontology Reference | `docs/audit-governance/ONTOLOGY.md` | Full class/relation tables, corpus index, and `bounded-audit` wiring |
| Bounded Audit Protocol | `docs/audit-governance/BOUNDED-AUDIT-PROTOCOL.md` | Risk tiers `T0`-`T3`, 3-class Round 2+ admissibility, RRI, blinded arbitration, Lyapunov hard stop |
| Primary Research Corpus | `docs/audit-governance/papers/` | 9 archived papers & standards pinned by `papers/MANIFEST.sha256` |

## Ingested Selune v0.3.0 & Silverfire Coverage

- **Crypto Hard-Gate Assurance Checklist (`docs/crypto-assurance/crypto-hard-gate-checklist.json`):** All **8 domains (`D1`-`D8`)** and **36 hard gates (`CAG-01`..`CAG-36`; 33 `HardBlock`, 3 `Required`; 72 adversarial attack prompts)** wired directly to `tier:T3`, `NonWaivableCondition` nodes, and concrete target artifacts.
- **Silverfire Optimized Crypto Stack (`C8`):** `libs/crypto_codec/{sha256.mbt,hmac.mbt}` (4.84x leaf SHA-256), `libs/crypto_field/{fe9.mbt,mont.mbt,secp256k1.mbt,p256.mbt}` (9x29 zero-alloc, FIPS 186-4 zero-mul Solinas, Binary GCD `inv_public`), `libs/crypto_curve/{fast_secp256k1.mbt,fast_p256.mbt}` (Jacobian `3M+4S`/`3M+5S`, GLV, 16x16 L1 CT Comb), `libs/crypto_ecdsa/verify.mbt` (Z-inversion-free $X \equiv r Z^2$), `openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json` (51x-57x hillclimb; `secp256k1` verify `94.17 us` / `0.598x` OpenSSL, CT sign `155.80 us` / `0.902x` OpenSSL), and `openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json` (`N=20,000` / 19,000 cropped, `Admitted`, `max |t|=3.525 <= 4.5`, `0` flagged `udiv/sdiv`).
- **Safe Multicore Core USP (`C9`):** `libs/silverfire_mt/` (`posix_spawn`+`exec` verify-only `selune-mcw`, 302 LOC C TCB `sfmt_pool.c`, `nm` zero-secret gate), `libs/silverfire_mt_web/` (`node:worker_threads`/Web Workers, zero `SharedArrayBuffer`), `libs/crypto_execution/mt_dispatch.mbt`, `libs/cardano_ledger/conway_multicore.mbt` (bit-identical 4-epoch SMT `final_root` across `W=1..16`), `libs/crypto_ffi/` (`mmap` + `PROT_NONE` + `mlock` + `MADV_DONTFORK`/`MADV_DONTDUMP` + `explicit_bzero` + `fork()` `SIGSEGV` canary), `models/quint/silverfire_multicore.qnt` (6/6 invariants, 6/6 mutants killed), and `openspec/changes/selune-v030/verification/multicore/obligations.mars` (24 declarations, 0 diagnostics).
- **Exposition, Diagram Studio & Formal Implementation-Proof Lanes (`C10`):** `skills/halmos/` (Twin-Agent + 51,640-word corpus + pure-MoonBit `lint_mbt/`), `skills/humanizer/` (in-repo, zero Python), `libs/silverfire_cat/` + `site/verify_mbt/` (1:1 HTML band reflow + G1-G6 Playwright gate), planned `libs/formal_bridge/` architecture (`docs/formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md`: `LeanBvDecide`, `LlvmCtSmt`, `CBMC`, `BINSEC/Rel`, `CryptoLine`, `SAW`), and `libs/mars/` implementation-proof lanes.

## Verification Commands

```bash
jq empty docs/audit-governance/audit-ontology.json docs/audit-governance/graphify-out/graph.json docs/audit-governance/graphify-out/.graphify_labels.json docs/audit-governance/graphify-out/manifest.json
graphify diagnose multigraph --graph docs/audit-governance/graphify-out/graph.json --json
graphify path "CAG-23: Native ScopedSecretBuffer Guarded Arena (mmap + PROT_NONE + mlock + MADV_DONTFORK/DONTDUMP)" "Non-Waivable Deterministic Hard Blocks" --graph docs/audit-governance/graphify-out/graph.json --undirected
```
