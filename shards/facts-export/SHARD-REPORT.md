# Shard Report: `facts-export`

**Role**: Ontology, Typed Fact Store, Sharded Object Store, and OGS 1.1.0 / Neo4j / SCIP Export Developer
**Date**: 2026-11-28
**Toolchain**: MoonBit 1.0 RC1 (`moonc v1.0.0-rc1+3c0520448`, `moon 0.1.20261126`, `moonbitlang/x@0.5.9`), `sqlite3 3.54.0`, `jsonschema 4.26.0` (Draft 2020-12), `PyYAML 6.0.4`

---

## 1. Deliverables & Artifact Paths

### Authoritative Versioned Schemas & SQLite DDL (`schemas/`)
- `/home/hoskinson/moonbit-agentic-platform/schemas/moonbit-source-facts.v1.schema.json` (`sha256:8d70d5b2d026bff28f6233d35474abf577f124dff3d9e76adb0d6ab1d1c30de9`) — Authoritative Draft 2020-12 schema for `moonbit-source-facts/1`: exact 13 entities, 12 relationships (explicitly forbidding unqualified `PROVES`/`proves`/`verifies`), 8 non-merged provenance classes, canonical identifier patterns, and embedded `x-ontology-spec` single source of truth.
- `/home/hoskinson/moonbit-agentic-platform/schemas/moonbit-graph-manifest.v1.schema.json` (`sha256:c5d5ed2d11290ee595075af0f6665f00b5af52f0764d455a7d1df800aa7e88f0`) — `moonbit-graph-manifest/1` schema supporting content-addressed package shard maps, optional `knowledge_layer`, HMAC-SHA256/Ed25519 signatures, and candidate overlay metadata.
- `/home/hoskinson/moonbit-agentic-platform/schemas/moonbit-evidence.v1.schema.json` (`sha256:ae4c454b8eb8f84fe8e423b6625728561ffb01972c99762fff29786fb0c7f239`) — `moonbit-evidence/1` schema with exact 10-value status vocabulary, conditional `cacheable: false` rule for `timeout`/`tool-error`/`cancelled`, and optional in-toto/SLSA attestation envelope.
- `/home/hoskinson/moonbit-agentic-platform/schemas/moonbit-context-pack.v1.schema.json` (`sha256:52f6924d00411e07c38d3605eb50363761dbf7bcdc91a6f0d9ef6f54f9b7c236`) — `moonbit-context-pack/1` schema enforcing all 17 required fields, `untrusted: true` on non-code knowledge, `grants_permissions: false` on flagged items, honest gap records, and expansion handles.
- `/home/hoskinson/moonbit-agentic-platform/schemas/fact_store.sql` (`sha256:6a19889bc9c8816009d5e1c441b2289bdd234eb1e59dc5d08dc6765e7f0b24f2`) — Strict SQLite DDL enforcing exact 13 entity types, 12 relationships, 8 distinct provenance classes (`UNIQUE (revision, rel_type, from_id, to_id, provenance)`), single-revision edges (`CHECK (from_revision = revision AND to_revision = revision)` + composite foreign keys + `BEFORE INSERT`/`BEFORE UPDATE` triggers), immutable non-upgradable evidence records (no status upgrade, no delete, no un-supersede), `(revision, toolchain_digest) -> manifest_digest` index, structural sharing (`manifest_shards`), and TTL candidate overlays.
- `/home/hoskinson/moonbit-agentic-platform/schemas/vendor/ogs-1.1.0.schema.json` (`sha256:c8fc0021c86b944a3090e7c5e084409970274fdabea79c8b715976fc09da78eb`) — Pinned official Neo4j OGS 1.1.0 JSON Schema fetched from `https://neo4j.com/docs/ontology-graph-spec/1.1.0/schema.json` (plus `neo4j/ontology-graph-spec` `rules.adoc` & `scip-code/scip` `scip.proto`).
- `/home/hoskinson/moonbit-agentic-platform/schemas/generate_ogs.py` & `/home/hoskinson/moonbit-agentic-platform/schemas/moonbit-agentic.ogs.yaml` (`sha256:757dfd6e19ba9a201f5b78e9308aaa0894d5ce64e1db476bbf06f7263e97eeb7`) — Generated OGS 1.1.0 YAML (13 nodes, 14 relationship bindings covering all 12 relationship types, all custom metadata strictly under `extensions.custom.moonbit-agentic`).
- `/home/hoskinson/moonbit-agentic-platform/schemas/validate_all.py` — Automated Draft 2020-12 schema validator, OGS 1.1.0 schema + `rules.adoc` semantic validator, and SQLite DDL constraint/trigger test suite.

### Typed Fact Store & Sharded Object Store (`libs/facts/` — `hoskinson/agentic_facts`)
- Pure MoonBit 1.0 RC1 module (`moon.mod`, `moon.pkg`, `ontology.mbt`, `records.mbt`, `store.mbt`, `facts_test.mbt`, `pkg.generated.mbti` `sha256:f86d91e275014cc121ee54485281c93a060b363ba3117b079464c38afc1c20ef`):
  - Exact 13 entities, 12 relationships, 8 non-merged provenance classes, 10 evidence statuses (zero upgrades).
  - Canonical UTF-8 SHA-256 & HMAC-SHA256 digesting via `moonbitlang/x/crypto` + `moonbitlang/core/encoding/utf8`.
  - `ShardedObjectStore`: structural sharing (editing 1 package writes 1 new shard + 1 new manifest, reusing untouched shards), ephemeral candidate overlays with TTL expiry and safe orphan GC, strict ingestion checks (rejects cross-revision edges, merged provenance/confidence scores, unqualified `proves`/`PROVES`, tampered manifest digests/HMAC signatures, forward-incompatible `v2` schema versions), and bounded dependency traversal queries.
- Host SQLite & Disk Object Store bridge:
  - `/home/hoskinson/moonbit-agentic-platform/libs/facts/tools/fact_store.py` — Full disk-backed content-addressed object store (`shards/<sha256>.json`, `manifests/<sha256>.json`, `overlays/<cand>/`, `index.sqlite`) + CLI (`init`, `write-shard`, `publish`, `find`, `deps`, `gc-overlays`).
  - `/home/hoskinson/moonbit-agentic-platform/libs/facts/tools/index_workspace.py` — Read-only MoonBit 1.0 RC1 workspace indexer reading `moon.mod`, `moon.pkg`, `pkg.generated.mbti`, and `.mbt` files into schema-valid shards, manifests, Cypher, and SCIP.
  - `/home/hoskinson/moonbit-agentic-platform/libs/facts/tools/test_fact_store.py` — End-to-end object store tests.

### Optional Exporters (`libs/export/` — `hoskinson/agentic_export`)
- Pure MoonBit 1.0 RC1 module (`moon.work`, `moon.mod`, `moon.pkg`, `ogs.mbt`, `cypher.mbt`, `scip.mbt`, `export_test.mbt`, `cmd/emit_ogs/`, `pkg.generated.mbti` `sha256:61c63f8a2010130c0f0d1ad8b8442da0b2be3f89b0ce0f0683ed485a67f6a6fe`):
  - OGS 1.1.0 YAML generator directly from `@facts` ontology types (`cmd/emit_ogs` validated against official OGS 1.1.0 JSON Schema + `rules.adoc`: 0 errors!).
  - Disposable Neo4j Cypher projection generator (out of commit path, preserves single-revision scope and distinct provenance classes, rejects cross-revision edges).
  - SCIP Index exporter (official `scip.proto` symbol grammar, `Kind` enum codes, `SymbolRole` bitsets, authoritative-code provenance filtering excluding `llm_inferred` from compiler code references, canonical JSON, and pure MoonBit Proto3 wire-format `.scip` binary encoder).
- Host exporter bridge & test suite:
  - `/home/hoskinson/moonbit-agentic-platform/libs/export/tools/exporters.py`
  - `/home/hoskinson/moonbit-agentic-platform/libs/export/tools/test_exporters.py` (includes independent proto3 wire decoder verification).

---

## 2. Commands Run & Verification Results

| Check | Command | Result |
|---|---|---|
| OGS 1.1.0 generation (from schema) | `uv run --with jsonschema --with pyyaml python3 schemas/generate_ogs.py` | **PASS** (13 nodes, 14 relationship bindings) |
| Schemas + OGS 1.1.0 + SQLite DDL | `uv run --with jsonschema --with pyyaml python3 schemas/validate_all.py` | **PASS** (`json_schemas=18`, `ogs_1_1_0=5`, `sqlite_ddl=9`) |
| `libs/facts` MoonBit check & tests | `moon fmt && moon check --deny-warn && moon test` (`wasm`, `native`, `js`) + `moon info` | **PASS** (0 warnings/errors; **6/6** on wasm, **6/6** on native, **6/6** on js) |
| `libs/export` MoonBit check & tests | `moon fmt && moon check --deny-warn && moon test` (`wasm`, `native`, `js`) + `moon info` | **PASS** (0 warnings/errors; **9/9** on wasm, **9/9** on native, **9/9** on js) |
| MoonBit-emitted OGS 1.1.0 validation | `moon run cmd/emit_ogs` validated via official OGS 1.1.0 JSON Schema + `rules.adoc` | **PASS** (`nodes=13`, `rels=14`, 0 schema errors, 0 rule errors) |
| SQLite Object Store & Overlay tests | `python3 libs/facts/tools/test_fact_store.py` | **PASS** (structural sharing, overlays+GC, strict rejections, HMAC, v2 reject) |
| Neo4j Cypher & SCIP Proto3 tests | `python3 libs/export/tools/test_exporters.py` | **PASS** (Cypher + SCIP JSON + Proto3 wire-decode verified) |
| Live E2E on `beta-app/ledgerflow` | `libs/facts/tools/index_workspace.py` (2 runs) + Draft 2020-12 validation of all emitted shards & manifest | **PASS** (6/6 packages indexed, 118 entities, 171 edges, `man:sha256:af16952a...`, rebuild wrote **0** new shards with byte-identical manifest, SCIP 5 docs / 14,206 B `.scip`, Cypher 157,157 B) |

---

## 3. Disk Hygiene & Open Notes

- **Deliverable footprint**: `schemas/` 216 KiB, `libs/facts/` 15 MiB (incl. `_build/`), `libs/export/` 26 MiB (incl. `_build/`).
- **Temp cleanup**: Deleted `/mnt/ai-scratch/mbt-work/facts-export` (1.3 MiB freed) and Python `__pycache__` directories.
- **Bug caught & fixed during live E2E**: SQLite `INSERT OR REPLACE INTO manifests` triggered `ON DELETE RESTRICT` via `revision_index` FK on idempotent re-publish; replaced with `ON CONFLICT(manifest_digest) DO NOTHING` / `ON CONFLICT(revision, toolchain_digest) DO UPDATE` in `libs/facts/tools/fact_store.py`.
- **Open integration notes**:
  - `libs/facts/tools/fact_store.py` (`--store ... init|write-shard|publish|find|deps|gc-overlays` and `validate-json FILE [--schema ID] [--require-jsonschema]`), `libs/facts/tools/schema_codecs.py`, `libs/facts/tools/index_workspace.py`, and `libs/export/tools/exporters.py` are ready for `@cli-mcp-plugins` (`agentic publish`, `find`, `deps`, `export-ogs`, `export-scip`) and `@beta-bench-verify`.
  - Pure MoonBit modules `hoskinson/agentic_facts` and `hoskinson/agentic_export` compile cleanly across `wasm`, `native`, and `js` with generated `pkg.generated.mbti` files.

---

## 4. Iteration 2 Addendum (Astra Audit Wave A — `P1-04` / C11 & `P0-07` / C08)

- **`P1-04` / C11 (Concurrent Object Writes & SQLite Atomicity)** in `libs/facts/tools/fact_store.py`:
  - Added `atomic_write_bytes(...)` using `tempfile.NamedTemporaryFile(dir=dest.parent, delete=False)` + `flush` + `os.fsync` + `os.replace` + parent-directory `fsync` for shard blobs, manifest blobs, and candidate overlay files so concurrent writers of identical digests never share a staging inode or collide.
  - Switched SQLite to explicit `isolation_level=None` + `PRAGMA busy_timeout = 30000` + busy-safe WAL/DDL init + `_tx_immediate()` (`BEGIN IMMEDIATE` with bounded jittered busy-retry & clean `ROLLBACK`).
  - Replaced `SELECT`-then-`INSERT` in `write_shard` with atomic idempotent `INSERT INTO shards ... ON CONFLICT(shard_digest) DO NOTHING` (healing crashes between blob installation and DB commit cleanly), and wrapped `publish_manifest`, `ingest_shard_into_query_store`, `create_candidate_overlay`, `expire_and_gc_overlays`, and `record_evidence` in `_tx_immediate()`.
  - Verified with 8-process `multiprocessing` (`spawn`) concurrent stress test (5 rounds x 8 processes writing identical shards + manifest simultaneously: 0 races, 0 errors, 0 `.tmp` leftovers) and an explicit crash-between-file-and-DB recovery test for both shard and manifest blobs.
- **`P0-07` / C08 (Reusable Draft 2020-12 Serializers & Validators)** in `libs/facts/tools/schema_codecs.py` (re-exported by `libs/facts/tools/fact_store.py`):
  - Added canonical builders, serializers, and validators covering all 4 v1 schemas (`build_entity_record`, `build_edge_record`, `build_fact_shard`, `serialize_fact_shard`, `build_graph_manifest`, `serialize_graph_manifest`, `build_evidence_record`, `serialize_evidence_record`, `build_context_pack`, `serialize_context_pack`, `validate_schema`, `validate_fact_shard_schema`, `validate_graph_manifest_schema`, `validate_evidence_schema`, `validate_context_pack_schema`) plus CLI `fact_store.py validate-json`.
  - Enforces full Draft 2020-12 structural compliance both via pure-stdlib mirror checks (zero external deps) AND `jsonschema.Draft202012Validator` automatically when installed (`--require-jsonschema` / `require_jsonschema=True`), rejecting every C08 regression (stray `body` on `DefinitionVersion`, ad-hoc `ProofObligation` fields, file-path `evidence.subject.definitions`, non-enum `method`, wrong `ContextPack.task` shape / extra fields).
  - Re-verified: `schemas/validate_all.py` (18 JSON Schema + 5 OGS 1.1.0 + 9 SQLite DDL), `test_fact_store.py` (11 core + 2 multiprocess/crash + 8 C08 codec tests under both stdlib `python3` and `uv --with jsonschema`), `test_exporters.py` (PASS), live `index_workspace.py` + `validate-json --require-jsonschema` on `beta-app/ledgerflow` (6/6 shards + 1 manifest PASS), `libs/facts` `moon test --frozen --deny-warn` (6/6 on wasm, native, js), and `libs/export` `moon test --frozen --deny-warn` (9/9 on wasm, native, js). Scratch cleaned.

