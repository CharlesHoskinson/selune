---
title: Selûne v0.3.1 ("Silverfire Crucible") Unified Ontology and Graphify Index
type: source
date: 2026-12-02
source_file: docs/architecture/README.md
source_url: local
tags: selune-v031, silverfire-crucible, ontology, graphify, architecture, warden, quint, ct-receipts
sources: docs/architecture/README.md; docs/architecture/selune-ontology.json; graphify-out/GRAPH_REPORT.md
last_updated: 2026-12-02
---

## Summary

`docs/architecture/README.md` and `docs/architecture/selune-ontology.json` (`ontology_version: 7`, anchored at commit `5b90d0172312`) define the canonical machine-readable platform ontology for **Selûne v0.3.1 ("Silverfire Crucible")**, cross-linked directly to the full-codebase structural knowledge graph in `graphify-out/GRAPH_REPORT.md` and `graphify-out/graph.json`. Together they index all 10 architectural planes, 48 MoonBit libraries, Jasmin and ARMv8-A hybrid kernels, guarded vault and custody hardening controls, adversarial glue Quint specifications, permanent Warden formalism gates, 4/4 dual-host CT receipts, and the Diataxis documentation corpus.

## Key Claims

- **Full-codebase Graphify knowledge graph (measured)**: `graphify-out/graph.json` and `graphify-out/GRAPH_REPORT.md` index `618` first-party files (`~1,511,962` words) into `14,010` nodes, `21,738` edges, and `679` labeled communities (`0` dangling endpoints, `0` missing endpoints, `0` self-loops, `0` collapsed edges, measured via `diagnose_extraction`).
- **Unified `v7` typed platform ontology (verified)**: `docs/architecture/selune-ontology.json` (`source_id: "selune://v0.3.1/platform-ontology"`) encodes `16` classes, `26` domain/range-checked relations, `207` unique nodes, and `620` typed edges with `207/207` on-disk `file_path` entries verified (`0` dangling edges, `0` self-loops, `0` type mismatches, verified).
- **Hardening controls and adversarial Quint models (proved / tested / model-checked)**: Indexes `spec/CustodyWalAnchor.qnt` (`5/5` tests; safe PASS plus lagging-anchor and partial-write truncate counterexamples), `spec/VaultSplitFfiProtocol.qnt` (`4/4` tests; bound-handle safe PASS plus 2 to 3 step unbound-nonce key-extraction refutation), permanent Warden gates (`WD-API-001`, `WD-ERR-001`, `WD-ARENA-001`, and `WD-DRIFT-001` across `4/4` mirrors), the `libs/crypto_execution/coordinator.mbt` `advance_monotonic_counter_checked` saturation guard, and C FFI `wipe_byte_array` (`mbcrypto_mbt_wipe_byte_array`) with deleted `ScopedSecretBuffer::read_bytes`.
- **Release verification metrics (measured / tested)**: Captures `1,174/1,174` native tests (tested), `606/606` Warden-verified MARS 1.0 `code_pin` and receipt pins across `7/7` active ledgers (measured), `36/36` CAG hard gates (`31/31` receipts, verified), and `4/4` `Admitted` dual-host `dudect` CT receipts pinned at `bf99c7a7` (`max |t| <= 4.284 < 4.5`, `114` `objdump` CT symbols / `31` zero-branch kernels, `0` leaks, measured).

## Key Quotes

- This directory holds the canonical machine-readable typed platform ontology for Selûne v0.3.1 ("Silverfire Crucible") (`selune-ontology.json`, `ontology_version: 7`, `source_id: "selune://v0.3.1/platform-ontology"`), superseding the v0.3.0 program ontology.

## Connections

- Cross-links `graphify-out/GRAPH_REPORT.md`, `docs/architecture/selune-ontology.json`, [[diataxis-framework]], [[FormalMethodsGlueGapAndNegativeInvariants]], [[SeluneWarden]], [[SilverfireCrypto]], [[WorkstreamStatus]], and [[overview]].
- Supersedes the v0.3.0 program ontology tracked in [[selune-v030-spec]].

## Contradictions

- None recorded; all counts and CT source digests (`bf99c7a7`) are read directly from committed `HEAD=5b90d01` artifacts on disk.
