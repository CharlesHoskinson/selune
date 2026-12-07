# Selûne — Dependency Graph & Infrastructure Architecture

This document provides the exact, code-verified **module & toolchain dependency graph** (derived from `moon.mod`, `moon.pkg`, `moon.work`, bridges, and specs) and the **production infrastructure architecture** for **Selûne**, the agentic programming platform wrapping **MoonBit 1.0 RC1**.

---

## 1. ASCII Dependency Graph

### 1.1 MoonBit Module & Bridge Dependency DAG

```text
+=========================================================================================+
|                         SELÛNE — MODULE & BRIDGE DEPENDENCY GRAPH                       |
|                  (Exact DAG verified from moon.mod / moon.work / bridges)               |
+=========================================================================================+

  [EXTERNAL TOOLCHAIN & SYSTEM LAYER — pinned in toolchain.lock]
  +---------------------+  +----------------------+  +------------------+  +--------------+
  | MoonBit 1.0 RC1     |  | Git (Authoritative)  |  | Bubblewrap 0.13  |  | SQLite 3.54  |
  | moonc/moon/moon ide |  | worktree/merge-tree  |  | --unshare-all    |  | WAL + Shards |
  | moon prove + Why3   |  | CAS update-ref/hooks |  | --unshare-net    |  | Evidence DB  |
  +----------+----------+  +----------+-----------+  +--------+---------+  +------+-------+
             |                        |                       |                   |
  +----------+----------+  +----------+-----------+  +--------+---------+  +------+-------+
  | Z3 5.3.3 / CVC5 1.4 |  | Quint 0.35 + Veil 2  |  | Clang 23.1.3 +   |  | Node 26.13 + |
  | SMT Backends        |  | + Lean 4.35.0 Kernel |  | Tree-sitter 0.26 |  | Python 3.14  |
  +---------------------+  +----------------------+  +------------------+  +--------------+
                                          |
  [FOUNDATION LAYER — MoonBit 1.0 RC1 Standard Packages]
                  moonbitlang/core (1.0.0-rc1)    moonbitlang/x@0.5.9
                                    \                /
  -----------------------------------\--------------/--------------------------------------
  [TIER 1: ZERO-INTERNAL-DEP CORE LIBRARIES]
  -----------------------------------------------------------------------------------------
  +------------------+  +------------------+  +------------------+  +---------------------+
  | libs/toolchain   |  | libs/syntax      |  | libs/identity    |  | libs/crypto_ffi     |
  | agentic_toolchain|  | agentic_syntax   |  | agentic_identity |  | agentic_crypto_ffi  |
  | + moon_runner.py |  | + mbt_ts_bridge.c|  | + cli/ (SHA-256) |  | + csrc/mbcrypto.c   |
  +------------------+  |   -> vendor/ts   |  +------------------+  |   (native C FFI)    |
                        +------------------+                        +---------------------+

  +------------------+  +------------------+  +------------------+  +---------------------+
  | libs/facts       |  | libs/edit        |  | libs/evidence    |  | libs/runtime        |
  | agentic_facts    |  | agentic_edit     |  | agentic_evidence |  | agentic_runtime     |
  | + fact_store.py  |  | + cmd/           |  | (DSSE/SLSA/10st) |  | (Outcome/Cause/Exit |
  | + index_ws.py    |  | + edit_engine.py |  +--------+---------+  |  Scope/STM/Clock)   |
  +--------+---------+  +------------------+           |            | +- host_proc (C)    |
           |                                           |            | +- async_rt (exp)   |
           |                                           |            +----------+----------+
           v                                           v                       |
  -----------------------------------------------------|-----------------------|-----------
  [TIER 2: COMPOSED CORE LIBRARIES (moon.work local deps)]                     |
  -----------------------------------------------------|-----------------------|-----------
  +------------------+                        +--------+---------+             |
  | libs/export      |                        | libs/cache       |             v
  | agentic_export   |                        | agentic_cache    |  +---------------------+
  | + cmd/emit_ogs   |                        | (Drift-Failing   |  | libs/queue          |
  | + exporters.py   |                        |  Evidence Cache) |  | agentic_queue       |
  | (OGS/Cypher/SCIP)|                        +--------+---------+  | +- proofs/ (Why3)   |
  +------------------+                                 |            | +- git_e2e/ (CAS)   |
                                                       v            +----------+----------+
  +------------------+  +------------------+  +--------+---------+             |
  | libs/cells       |  | libs/policy      |  | libs/validate    |             v
  | agentic_cells    |  | agentic_policy   |  | agentic_validate |  +---------------------+
  | + cells_ctl.py   |  | + policy_engine  |  | (deps: evidence, |  | libs/sim            |
  | + verify_gates   |  | + mut_sample/    |  |  cache + bwrap)  |  | agentic_sim + cmd/  |
  | (6-Phase GC/Lock)|  +------------------+  +------------------+  | (deps: runtime,     |
  +------------------+                                              |  queue; 1M DST)     |
                                                                    +---------------------+

  +------------------+  +------------------+  +------------------+  +---------------------+
  | libs/context     |  | libs/knowledge   |  | libs/mars        |  | libs/telemetry      |
  | agentic_context  |  | agentic_knowledge|  | agentic_mars     |  | agentic_telemetry   |
  | + context_engine |  | + wiki.mbt (SIM/ |  | (Native MARS 1.0 |  +----------+----------+
  | (Packs/Canaries) |  |   llm-wiki, OPT) |  |  Oblig. Compiler)|             |
  +------------------+  | + graphify_adapt |  +------------------+             v
                        | (FAIL-OPEN ONLY) |                         +---------+---------+
                        +--------+---------+                         |                   |
                                 . (fail-open, zero commit-path dep) |                   |
                                 v                                   |                   |
  -------------------------------.-----------------------------------|-------------------|-
  [TIER 3: GATEWAY, PLUGINS, KNOWLEDGE & FORMAL VERIFICATION]        |                   |
  -------------------------------.-----------------------------------|-------------------|-
  +------------------------------+------+     +----------------------+---+  +-------------+
  | libs/cli (agentic_cli + bin/agentic)|<----| libs/mcp (agentic_mcp)   |  | plugins/    |
  | + bin/selune (incl. `selune wiki`)  |     | + agentic-mcp.mjs        |  | - skill     |
  | (depends on libs/telemetry)         |     | (Stateless MCP 2026-07;  |  | - mcp-plug  |
  +------------------+------------------+     |  SEP-2549 `agentic_wiki_*`|  | - wasm-gst  |
                     |                        |  read-only tools)        |  | - editor-ide|
                     |  orchestrates via      +--------------------------+  +-------------+
                     |  typed JSON schemas
                     v
  +---------------------------------------------------------------------------------------+
  | schemas/          (Draft 2020-12 v1 + fact_store.sql + OGS 1.1.0 YAML)                |
  | spec/ & mars-next/(commit_queue + cell_lifecycle .qnt/.lean; libs/mars + SELUNE.mars) |
  | llm-wiki/         (Compiled KB + SIM.md + tools/{lint,sim}.py — fail-open overlay)    |
  | mars-site/        (Three.js Celestial Proof Orrery — index.html + verify_mars_site.py)|
  | games/selunecraft/(HTML Website & Launcher: index.html, play.sh, assets/logo+icon)    |
  | benchmark/        (Paired A-G Runner + Bootstrap CI + e2e_beta_verify.py -> reports/) |
  +---------------------------------------------------------------------------------------+
```

### 1.2 Beta Application (`beta-app/ledgerflow`) Internal Package DAG

```text
                +-----------------------+      +-----------------------------+
                | packages/clock        |      | packages/ledger/kernel      |
                | (0 internal deps)     |      | (proof_enabled=true,        |
                +--+----+----+----+-----+      |  kernel_spec.mbtp, 6/6 Z3)  |
                   |    |    |    |            +--------------+--------------+
      +------------+    |    |    |                           |
      v                 |    |    |                           v
  +---+------------+    |    |    |            +--------------+--------------+
  | packages/auth  |    |    |    |            | packages/ledger             |
  | (x/crypto,     |    |    |    |            | (Double-entry + QuickCheck) |
  |  clock)        |    |    |    |            +--------------+--------------+
  +---+----+----+--+    |    |    |                           |
      |    |    |       |    |    |                           |
      |    |    v       v    |    |                           |
      |    |  +--------------+--+ |                           |
      |    |  | packages/       | |                           |
      |    |  | ratelimit       | |                           |
      |    |  +--------+--------+ |                           |
      |    |           |          |                           |
      |    v           v          v                           v
      |  +----------------------------------------------------+------------+
      |  |                         packages/api                            |
      |  +-----------------------------+-----------------------------------+
      |                                |
      |     +--------------------------+--------------------------+
      v     v                                                     v
  +---+-----+---------------+                     +---------------+-------------------+
  | packages/cli (exec)     |                     | held_out_tests/ (SEPARATE MODULE) |
  | End-to-end demo binary  |                     | hoskinson/ledgerflow_held_out     |
  +-------------------------+                     | Isolated outside Context Packs!   |
                                                  +-----------------------------------+
```

---

## 2. Infrastructure Architecture

### 2.1 System Topology & Trust Boundaries (ASCII Blueprint)

```text
+=========================================================================================+
|                  SELÛNE — INFRASTRUCTURE & TRUST-BOUNDARY ARCHITECTURE                  |
+=========================================================================================+

  [AGENT FLEET: 10 .. 1,000+ CONCURRENT WAYFARER AGENTS (Claude / Codex / Gemini / IDE)]
      |                     |                      |                       |
      v                     v                      v                       v
  +-------------------------------------------------------------------------------------+
  |  LAYER 0: STATELESS ACCESS PLANE ("Gates of the Moon")                              |
  |  +-----------------------------------+   +---------------------------------------+  |
  |  | Stateless MCP Replicas (N >= 2)   |   | Unified CLI, Plugins & Interactive UI |  |
  |  | libs/mcp/bin/agentic-mcp.mjs      |   | bin/selune (`wiki`, `mars`, `play`)   |  |
  |  | HTTP Streamable + Stdio (2026-07) |   | libs/cli/bin/agentic | plugins/*      |  |
  |  | SEP-2549 `agentic_wiki_*` (RO)    |   | site/ | mars-site/ | games/selunecraft|  |
  |  +-----------------+-----------------+   +-------------------+-------------------+  |
  +--------------------|-----------------------------------------|----------------------+
                       +--------------------+--------------------+
                                            |
                                            v
  +=====================================================================================+
  |  LAYER 1: DETERMINISTIC READ & CONTEXT PLANE ("Eye of Selûne")                      |
  |  +------------------------+  +--------------------------+  +---------------------+  |
  |  | Compiler Semantic Core |  | Content-Addressed Store  |  | Context Pack Engine |  |
  |  | moon info (.mbti)      |->| SQLite WAL (facts DB)    |->| Ranked Minimal Pack |  |
  |  | moon ide (refs/def)    |  | Immutable Fact Shards    |  | Held-Out Isolation  |  |
  |  | Tree-sitter C Bridge   |  | HMAC-SHA256 Manifests    |  | Injection/Secret    |  |
  |  | Unison Def/Iface Hash  |  | (schemas/fact_store.sql) |  | Quarantine Canaries |  |
  |  +------------------------+  +------------+-------------+  +----------+----------+  |
  |                                           .                           .             |
  | - - - - - - - - - - - - - - - - - - - - - . - - - - - - - - - - - - - . - - - - - - |
  |  OPTIONAL NON-AUTHORITATIVE OVERLAYS (Dotted = Fail-Open, ZERO Commit-Path Dep)     |
  |  [llm-wiki/ + SIM (libs/knowledge/wiki.mbt, llm-wiki/tools/{lint,sim}.py, SIM.md)]  |
  |  [Graphify 0.9.121 (OPT-IN doc/ADR edges)]   [OGS 1.1.0 / Cypher / SCIP Exporters]  |
  +=====================================================================================+
                                            |
                                            v
  +=====================================================================================+
  |  LAYER 2: ISOLATED EXECUTION PLANE ("Tears of Selûne" — Worktree Cells)             |
  |                                                                                     |
  |   +---------------------------+  +---------------------------+                      |
  |   | CELL #1 (refs/cells/c1)   |  | CELL #N (refs/cells/cN)   |                      |
  |   | git worktree (locked)     |  | git worktree (locked)     |   +---------------+  |
  |   | bwrap --unshare-all       |  | bwrap --unshare-all       |   | Single-       |  |
  |   | bwrap --unshare-net       |  | bwrap --unshare-net       |<->| Collector GC  |  |
  |   | Semantic Edit OpLog (7op) |  | Semantic Edit OpLog (7op) |   | 6-Phase Lunar |  |
  |   | [X] Direct main push VETO |  | [X] Direct main push VETO |   | Lifecycle FSM |  |
  |   +-------------+-------------+  +-------------+-------------+   +---------------+  |
  +-----------------|------------------------------|------------------------------------+
                    +---------------+--------------+
                                    | Submit(CandidateTree + OpLog + ReadSet)
                                    v
  +=====================================================================================+
  |  LAYER 3: CONVERGENCE, VERIFICATION & COMMIT PLANE ("The Silver Path")              |
  |                                                                                     |
  |  +-------------------------------------------------------------------------------+  |
  |  | Effect-Inspired Runtime & Speculative Commit Queue (libs/runtime, libs/queue) |  |
  |  | Flat Cause[E] · Exit-Aware Scope · TxRef STM · TestClock · Lease/Fence Tokens |  |
  |  | Speculative Batches -> git merge-tree --write-tree (Zero working-tree locks!) |  |
  |  | On read-set / textual conflict -> Semantic Replay Engine (libs/edit)          |  |
  |  +---------------------------------------+---------------------------------------+  |
  |                                          |                                          |
  |           +------------------------------+------------------------------+           |
  |           v                              v                              v           |
  |  +------------------+         +---------------------+        +-------------------+  |
  |  | Hermetic Sandbox |         | Anti-Cheat Policy   |        | Persistent Cache  |  |
  |  | (libs/validate)  |         | Gate (libs/policy)  |        | (libs/cache)      |  |
  |  | moon check/test  |         | Zero test-weakening |        | Key = (Toolchain, |  |
  |  | moon prove (Z3 / |         | Mutant-kill check   |        |  IfaceDigest,     |  |
  |  |  CVC5 via Why3)  |         | Held-out test suite |        |  PolicyDigest)    |  |
  |  | DSSE/SLSA+SARIF  |         | Fail-closed veto    |        | >=1% Drift Audit  |  |
  |  +--------+---------+         +----------+----------+        +---------+---------+  |
  |           +------------------------------+------------------------------+           |
  |                                          | ALL GATES GREEN (Verified Evidence)      |
  |                                          v                                          |
  |  +-------------------------------------------------------------------------------+  |
  |  | AUTHORITATIVE GIT HUB (Single Writer / Queue-Authorized Role)                 |  |
  |  | reference-transaction Hook enforces CELL_ROLE=queue -> Atomic CAS update-ref  |  |
  |  | refs/heads/master advances monotonically; failed batches bisect/quarantine    |  |
  |  +-------------------------------------------------------------------------------+  |
  +=====================================================================================+
                                            ^
                                            | Offline / CI Formal Verification Loop
  +=====================================================================================+
  |  LAYER 4: FORMAL ASSURANCE, MARS & DST PLANE ("Silver Fire")                        |
  |  +----------------------------+  +------------------------+  +-------------------+  |
  |  | Deterministic Simulation   |  | MARS 1.0 & Quint 0.35  |  | Veil 2.0 + Lean 4 |  |
  |  | libs/sim (1M schedules,    |  | libs/mars + mars-next/ |  | Machine-Checked   |  |
  |  |  seeded faults, fleet load)|  | spec/*.qnt + SELUNE    |  | Inductive Proofs  |  |
  |  | ITF Trace Conformance      |  | mars-site/ (3D Orrery) |  | ProofAudit.lean   |  |
  |  +----------------------------+  +------------------------+  +-------------------+  |
  +=====================================================================================+
```

---

## 3. Infrastructure Planes & Operational Properties

| Plane | Components | Statefulness & Scaling | Failure & Security Posture |
|---|---|---|---|
| **Access Plane** | `libs/mcp/bin/agentic-mcp.mjs` (incl. read-only `agentic_wiki_*`), `libs/cli/bin/agentic`, `bin/selune` (incl. `./bin/selune wiki`), `plugins/*` | **Strictly stateless** (`N >= 2` HTTP replicas behind any L7 LB + stdio for local IDEs); SEP-2549 sorted tool catalog | No sticky sessions; Origin validation, auth & per-repo allowlists; read-only wiki tools reject path traversal |
| **Read & Context Plane** | `libs/toolchain`, `libs/syntax`, `libs/identity`, `libs/facts`, `libs/context` | Read-heavy SQLite WAL + immutable content-addressed shard blobs (sharded by package & `InterfaceDigest`) | HMAC-signed manifests; held-out test packages excluded by module boundary; prompt-injection & secret canaries quarantined (`grants_permissions=false`) |
| **Optional Knowledge & Context Overlay** | `llm-wiki/` + `SIM` ([`llm-wiki/wiki/index.md`](../llm-wiki/wiki/index.md), [`llm-wiki/SIM.md`](../llm-wiki/SIM.md), pure-MoonBit `llm-wiki/tools/wiki-tool`, [`docs/WIKI-LLM-WORKFLOW.md`](WIKI-LLM-WORKFLOW.md)), `libs/knowledge` (`wiki.mbt` + Graphify `0.9.121`), `libs/export` (OGS 1.1.0, Cypher, SCIP) | Compiled index-first Markdown knowledge base (zero vector DB) + SIM root-cause ledger; **Graphify is opt-in only**; **Neo4j/OGS omitted from hot path** (sensitivity model in [`reports/BENCHMARK-REPORT.md`](../reports/BENCHMARK-REPORT.md)) | **Fail-open, zero commit-path dependency (Core Principle #5)** — missing, stale, or corrupt wiki/overlay degrades cleanly to authoritative compiler facts; primary source always wins |
| **Isolated Execution Plane** | `libs/cells`, `libs/edit`, `bwrap` (Linux) / `sandbox-exec` (macOS) | Ephemeral locked `git worktree` + private `GIT_OBJECT_DIRECTORY` per agent cell (`refs/cells/<id>`), bounded by collector-fenced 6-phase lunar GC | `bwrap --unshare-all --unshare-net`; supervisor-owned object import & CAS landing; live-lease cells cannot be reclaimed; positive empty-cgroup confirmation required; **OS switch** (`HostOS`, `libs/cells/mac_sandbox.mbt`): macOS uses `/usr/bin/sandbox-exec` Seatbelt profiles + `/usr/bin/env -i` with the same hermetic audit (`verify_sandbox_argv_hermetic`) |
| **Convergence & Verification Plane** | `libs/runtime`, `libs/queue`, `libs/validate`, `libs/evidence`, `libs/cache`, `libs/policy`, `libs/crypto_ffi` | Speculative batching via object-store `git merge-tree --write-tree` + exclusive validation slots; horizontal sandbox workers | **Fail-closed** on policy weakening, drift (`CacheDriftError`), sandbox escape (14/14 blocked), timeout (`non-servable`), or mismatched candidate digest |
| **Formal Assurance & MARS Plane** | `libs/mars`, `mars-next/`, `libs/sim`, `spec/*.qnt`, `spec/*_proofs.lean`, `spec/SELUNE.mars`, `moon prove` | Offline & CI verification: 1M seeded DST schedules (`libs/sim/dst-report.json`), Quint + Veil 2.0 bounded MC (15.94M cell states under `mcStateBound` + 4.06M queue states), Lean 4.35.0 kernel proofs ([`spec/commit_queue_proofs.lean`](../spec/commit_queue_proofs.lean), [`spec/cell_lifecycle_proofs.lean`](../spec/cell_lifecycle_proofs.lean)), Why3 + Z3/CVC5 | Standard axioms only (`propext`, `Classical.choice`, `Quot.sound`); zero `sorry` in audited proofs; tracked in [`spec/SELUNE.mars`](../spec/SELUNE.mars) |
| **Interactive Showcases & Sites** | [`mars-site/index.html`](../mars-site/index.html) (Three.js Celestial Proof Orrery), [`games/selunecraft/index.html`](../games/selunecraft/index.html) + [`games/selunecraft/play.sh`](../games/selunecraft/play.sh) (`assets/selunecraft-{logo,icon}.png`), `site/` | Zero-install Tier 0 static HTML/Wasm-GC/WebGL2/Three.js applications with zero external CDN dependencies | Verified offline in headless Chromium via pure-MoonBit JS verifiers (`./bin/selune verify-site`, `./bin/selune verify-mars-site`, `games/selunecraft/web/verify_mbt`); graceful WebGL2 fallback |

---

## 4. Resource Envelope & Deployment Profiles

1. **Single-Workstation Developer / Swarm Host (Verified on `muninn` — ARM64, 20 cores, 120 GiB unified RAM)**:
   - Shared `TMPDIR` & ephemeral scratch on RAM disk (`/mnt/ai-scratch`, tmpfs) with disk-governor guardrails; persistent SQLite fact store, Git hub, and deliverables on SSD.
   - Heavy build, proof, and sandbox runs executed inside cgroup memory caps (`systemd-run --user --scope -p MemoryMax=8G..24G -p MemorySwapMax=2G`).
   - Measured vs simulated metrics:
     - **Measured live on host**: 1,000 concurrent worktree cells provisioned cleanly (`./bin/selune cells verify-gates`, 16/16 gates); SelûneCraft v2 browser voxel engine (`49/49` chunks / `75,775` quads, 9 render passes, 23/23 ElevenLabs audio cues decoded in Chromium WebGL2).
     - **Simulated / sensitivity-modeled**: `libs/sim/fleet-load-report.json` discrete-event virtual-clock fleet simulation (`39,448` / `26,720` commits/hr at 1,000 simulated agents, 0 invariant violations) and [`reports/BENCHMARK-REPORT.md`](../reports/BENCHMARK-REPORT.md) paired retrieval & cost sensitivity model (see per-metric provenance table in that report).
2. **Distributed Multi-Node Fleet (100–1,000+ Agents)**:
   - **Stateless MCP Pool**: Horizontally scaled Node 26 replicas behind HTTP load balancer.
   - **Authoritative Git Hub + Single-Writer Commit Queue**: Dedicated NVMe host running `libs/queue` + `libs/cells` hub + single-collector GC + `reference-transaction` hook.
   - **Ephemeral Sandbox Worker Pool**: Linux `bwrap`/microVM workers mounting read-only MoonBit toolchain (`toolchain.lock`) and returning signed DSSE/SLSA evidence envelopes to shared SQLite/object cache.
   - **Verification CI Workers**: Dedicated Lean 4 / Veil / Quint / Why3 + Z3/CVC5 runners verifying spec and kernel-proof invariants before release cuts.
