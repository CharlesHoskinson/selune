# Selune v0.3.0 Master Execution Plan (15 Disjoint Cells + Dreamscape KG + Sol Audits)

## Program Goals

| Goal | Title | Owner | Acceptance Criteria |
| --- | --- | --- | --- |
| `G0` | Shared Infrastructure, Unified KG, Wiki & Frozen Interfaces | Coordinator (`cell-00`) | `openspec/changes/selune-v030/` imported; unified Dreamscape KG `ws-selune-v030` hydrated in `/mnt/ai-scratch` (79 reqs, 6 capabilities, 141 MARS rows, 15 cells, 6 goals, 0 isolates); `llm-wiki/` updated and `wiki lint` PASS; plan staged & checkpointed on Dreamscape RAM drive; Phase-0 frozen interface packages compile; all 15 cell briefs lint clean (`brief_lint.py`). |
| `G1` | Wave 1: Foundation, PKI, Vocabulary & Proof Infrastructure | Cells `01, 05, 06, 07, 08, 14, 15` | `libs/crypto_core` (4-target wide arithmetic), `libs/crypto_codec` (canonical codec & transcripts), `libs/crypto_ffi` + `libs/crypto_custody` (scoped views & opaque key provider), `libs/ramdisk/pki` (strict DER + PureEdDSA + vault signer), `libs/protocol_vocab` (`ALG-001..ALG-010`, checked composition, projection, trace checker, observation & replacement), `libs/ramdisk/proofs` + Dreamscape Quint model, and `libs/mars` + `proofs/crypto` per-goal proof receipts all build and pass unit/differential/formal tests. |
| `G2` | Wave 2: Tenant Runtime, Execution Engines, Service & CLI Migration | Cells `02, 03, 04, 09, 10, 11, 12, 13` | `libs/ramdisk/tenant_store` (scoped tenants, quotas, atomic KG ingest+hydrate, pinned readers), `libs/ramdisk/service` (`SO_PEERCRED`, PoP, holder transfer, monotonic revocation, version-negotiated wire), `libs/ramdisk/cmd` (native vault CLI, shadow v0.2.0->v0.3.0 migration & atomic cutover), `libs/crypto_jobs` (encrypted-artifact registry), `libs/crypto_sessions` (concurrent threshold signing + recovery), `libs/crypto_vm` (metered Wasm), `libs/crypto_execution` (ordered coordinator, UTXO + account profiles, speculation gate), and `libs/crypto_store` + `libs/sim` (SHA-256 SMT + WAL SQLite + deterministic replay) all pass. |
| `G3` | Codex Sol Wave Audits (`GPT-6.2-Sol high`) | Sol (`w1:p1F`) | Independent adversarial review by Codex Sol (`GPT-6.2-Sol high`) covering Wave 1 foundation/PKI/vocabulary and Wave 2 runtime/execution/migration; every significant finding tracked in KG + `GOALS.json` and resolved before release candidate cut. |
| `G4` | Integrated Acceptance, MARS Closure & Dreamscape KG Promotion | Coordinator + Cells | Integrated cross-capability scenarios (`Tasks 6.1-6.3`): old-holder transfer fencing with unresolved provider work, concurrent graph publication + mount-loss SSD fallback, 4-target parity, `moon prove` default + machine-int receipts, Quint exercises + negative mutants, `verify-mars.sh`, and promoted Dreamscape KG generation. |
| `G5` | Final Sol Release Audit, Wiki/SIM Sync & v0.3.0 Release Cut | Coordinator + Sol | Clean-tree final verification receipts, final Sol audit verdict, `llm-wiki/` + SIM sync, scratch cleanup with GiB freed report, zero AI attribution, and `v0.3.0` release publication. |

## Shared Knowledge Infrastructure (Mandatory for All 15 Agents)

Every cell worker operates against the EXACT same knowledge base, ontology, wiki, and token-saving discipline:

1. **Unified Dreamscape KG (`ws-selune-v030`, RAM projection on `/mnt/ai-scratch`):**
   - Ontology JSON: `openspec/changes/selune-v030/selune-v030-kg-ontology.json`
   - Query command: `./bin/selune dreamscape kg query --workspace ws-selune-v030 --kind <neighborhood|path|class|entities> ... --json`
   - Historical research KG (read-only): `ws-selune-crypto` (Gen 5, `362` nodes, `652` edges on `/mnt/ai-scratch`)
2. **Shared LLM Wiki & SIM Memory (`llm-wiki/`):**
   - Index: `llm-wiki/wiki/index.md`
   - v0.3.0 Source Summary: `llm-wiki/wiki/sources/selune-v030-spec.md`
   - SIM Memory (read before changing workflow/proof/manifest paths): `llm-wiki/SIM.md`
3. **Staged Plan & Checklist on Dreamscape Drive:**
   - Durable copy: `openspec/changes/selune-v030/PLAN-15-CELLS.md` and `openspec/changes/selune-v030/GOALS.json`
   - RAM-staged + checkpointed copy: `/mnt/ai-scratch/workspaces/selune-v030-plan`
4. **Token Optimization (`tokenoptimizer`):**
   - Every cell brief follows `brief-template.md`, names `tokenoptimizer`, passes `brief_lint.py`, reads targeted `rg`/windowed excerpts (never whole >20 KB files), uses LSP for callers/types, caps builds in `systemd-run --user --scope`, uses literal-path or `"${VAR:?}"` `rm` targets, and returns <= 5 lines plus output artifact path.
5. **Audits (`GPT-6.2-Sol high`):**
   - All audits route through Codex Sol (`GPT-6.2-Sol high` in pane `w1:p1F`, verifying model/effort in pane footer before every prompt).

## 15 Disjoint Parallel Cells

No two cells share any write path. Shared interfaces (`libs/crypto_types/`, `specs/crypto/`, `openspec/changes/selune-v030/obligations.mars` root merges) are owned solely by the Coordinator (`cell-00`).

| Cell | Name | Wave | Exclusive Write Set | Primary Capabilities & Requirements |
| --- | --- | --- | --- | --- |
| `cell-01` | `ds-pki-vault` | Wave 1 | `libs/ramdisk/pki/` | `DMT-001..006`, `DMT-019`, `DMT-023`, `DMT-030` (DER, PureEdDSA, attenuation, Coordinator CA, vault signer) |
| `cell-02` | `ds-tenant-store` | Wave 2 | `libs/ramdisk/tenant_store/`, `libs/ramdisk/lease_broker.mbt`, `libs/ramdisk/k15_facts_handoff.mbt` | `DMT-010..013`, `DMT-016`, `DMT-025..028` (tenant confinement, ceilings, projections, read grants, KG ingest+hydrate, pinned readers) |
| `cell-03` | `ds-service` | Wave 2 | `libs/ramdisk/service/` | `DMT-007..009`, `DMT-014..015`, `DMT-017..018`, `DMT-020`, `DMT-024`, `DMT-031` (`SO_PEERCRED`, PoP, holder transfer, monotonic revocation, wire v-negotiation) |
| `cell-04` | `ds-cli-migration` | Wave 2 | `libs/ramdisk/cmd/`, `libs/ramdisk/privilege.mbt`, `libs/ramdisk/README.md` | `DMT-021..022`, `DMT-029..030` (native vault CLI, shadow v0.2.0->v0.3.0 migration, atomic cutover, direct-CLI boundary) |
| `cell-05` | `ds-assurance` | Wave 1 | `libs/ramdisk/proofs/`, `libs/ramdisk/obligations.mars`, `openspec/changes/selune-v030/verification/dreamscape/` | 7 `moon prove` kernels (default + machine-int) + Dreamscape multi-tenant Quint model & negative mutants (`DMT-*Model`) |
| `cell-06` | `crypto-scalar` | Wave 1 | `libs/crypto_core/` | `SCR-002`, `SCR-004`, `SCR-008` (portable widening mul/adc/sbb, 4-target differential oracle, timing/CT evidence hooks) |
| `cell-07` | `crypto-codec` | Wave 1 | `libs/crypto_codec/` | `SCR-007`, `SCR-008`, `SCR-017` (canonical binary codec, versioned domain-separated transcripts, strict rejection of alternate encodings) |
| `cell-08` | `crypto-custody` | Wave 1 | `libs/crypto_ffi/`, `libs/crypto_custody/` | `SCR-001`, `SCR-016`, `SCR-022`, `SCR-035` (opaque key handles, scoped foreign byte views, key-provider isolation, secret-provider pool isolation) |
| `cell-09` | `crypto-jobs` | Wave 2 | `libs/crypto_jobs/` | `SCR-036`, `seal.admit`, `seal.reserve` (independent jobs, encrypted-artifact registry, alias contention, restart & key-reimport nonce history) |
| `cell-10` | `crypto-sessions` | Wave 2 | `libs/crypto_sessions/` | `SCR-037`, `sign.bind`, `sign.recover`, `pilot.*` (named distributed signing sessions, concurrent sessions, delayed packages, journal recovery) |
| `cell-11` | `crypto-vm` | Wave 2 | `libs/crypto_vm/` | `SCR-007`, `SCR-009` (metered Wasm validator & interpreter, exact gas/memory/stack/host-call/output limits, trap-without-commit) |
| `cell-12` | `crypto-execution` | Wave 2 | `libs/crypto_execution/` | `SCR-024..031`, `SCR-033..034`, `SCR-038` (typed stage boundaries, ordered coordinator, weighted credits, ticket fencing, UTXO + account profiles, speculation gate) |
| `cell-13` | `crypto-store-sim` | Wave 2 | `libs/crypto_store/`, `libs/sim/` | `SCR-014`, `SCR-015`, `SCR-018`, `SCR-032` (SHA-256 depth-256 SMT + SQLite WAL/FULL atomic commits, crash replay, typed-effect versioned DST replay) |
| `cell-14` | `protocol-vocab` | Wave 1 | `libs/protocol_vocab/` | `ALG-001..010` (checked `Seq`/`Tensor`, explicit use policy, resolved effects, bounded role projection, EARS/Quint emitters, operational interpretation, current-view admission, rooted trace checker, claim-scoped observations, contextual replacement) |
| `cell-15` | `crypto-proof-mars` | Wave 1 | `libs/mars/`, `proofs/crypto/`, `specs/crypto/` | `SCR-010`, `SCR-023` (per-goal `moon prove` receipt verification, digest-bound release provenance, MARS 1.0 v0.3.0 proof receipt checks & model bindings) |

## Heartbeat Loop & Coordinator Discipline

- **5-minute heartbeat cron:** Inspects `GOALS.json`, `tasks.md`, active subagent progress, Dreamscape RAM disk headroom (`/mnt/ai-scratch`), disk governor status (`/run/user/1000/disk-governor/STOP`), and MARS open-row counts.
- **Work-conserving dispatch:** Never park more than 2 workers while unblocked work exists; pull independent Wave 2 work forward as soon as its upstream Wave 1 cell passes.
- **Liveness rule:** Any worker with no progress for 30 minutes is treated as hung, terminated cleanly, and re-dispatched.
